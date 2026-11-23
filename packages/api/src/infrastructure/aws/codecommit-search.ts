import {
  CodeCommitClient,
  GetBlobCommand,
  GetBranchCommand,
  GetFolderCommand,
  GetRepositoryCommand,
  ListBranchesCommand,
  ListRepositoriesCommand,
} from '@aws-sdk/client-codecommit';
import { randomUUID } from 'node:crypto';
import { cachedCredentials } from './credential-cache.js';
import { t, CardInputError } from '../dashboard-cards/types.js';

export type CodeSearchKind = 'repository' | 'branch' | 'folder' | 'file' | 'content';

export interface CodeSearchHit {
  repository: string;
  kind: CodeSearchKind;
  /** File / folder path, or the branch name. */
  path: string;
  branches: string[];
  /** `content` hits: 1-based line and its text. */
  line?: number;
  text?: string;
}

export interface CodeSearchPage {
  hits: CodeSearchHit[];
  cursor: string | null;
  repositoriesDone: number;
  repositoriesTotal: number;
  /** The repository being searched now. */
  repository?: string;
  /** Repositories, folders or files that couldn't be read (no permission…). */
  skipped: number;
}

/** What to search and how; every field is optional in the request. */
export interface CodeSearchOptions {
  /** Every branch, or only each repository's default branch. */
  branches: 'all' | 'default';
  /** Also read file contents. */
  contents: boolean;
  /** Which names to match. */
  targets: { repository: boolean; branch: boolean; folder: boolean; file: boolean };
  matchCase: boolean;
  wholeWord: boolean;
  /** Only files with these extensions ("ts", "json"). */
  extensions: string[];
  /** Folder / file names, or paths, to leave out ("node_modules", "src/gen"). */
  exclude: string[];
  /** Only these repositories (exact names). */
  repositories: string[];
}

export const CODE_SEARCH_MIN_QUERY = 3;
const FIRST_PAGE_MS = 1500;
const PAGE_MS = 3000;
const PAGE_MAX_HITS = 300;
/** AWS calls of the queue at once (plus each repository's GetBranch calls). */
const POOL_SIZE = 24;
const BRANCH_CONCURRENCY = 6;
const MAX_BLOB_BYTES = 1024 * 1024;
const MAX_LINES_PER_FILE = 5;
const MAX_LINE_LENGTH = 220;
const SESSION_TTL_MS = 10 * 60_000;
const MAX_SESSIONS = 6;
const MAX_CACHED_TREES = 50_000;
const MAX_CACHED_TEXT = 64 * 1024 * 1024;

const BINARY_EXTENSION =
  /\.(png|jpe?g|gif|ico|webp|bmp|tiff?|pdf|zip|gz|tgz|bz2|xz|7z|rar|tar|jar|war|ear|class|exe|dll|so|dylib|bin|o|a|woff2?|ttf|otf|eot|mp[34]|mov|avi|wav|ogg|psd|sketch|pyc)$/i;

interface Tree {
  files: { name: string; blobId: string }[];
  folders: { name: string; treeId?: string }[];
}

/** One step of the search queue. */
type Work =
  | { t: 'repository'; repository: string }
  | { t: 'folder'; repository: string; commitId: string; branches: string[]; path: string; treeId?: string }
  | { t: 'blob'; repository: string; branches: string[]; path: string; blobId: string };

interface Session {
  profile: string;
  region: string;
  query: string;
  pattern: RegExp;
  options: CodeSearchOptions;
  repositories: string[];
  queue: Work[];
  /** Steps queued or running per repository. */
  pending: Map<string, number>;
  done: number;
  /** The repository of the last step started. */
  current?: string;
  skipped: number;
  lastUsed: number;
  /** A page is running. */
  busy: boolean;
}

const sessions = new Map<string, Session>();
const trees = new Map<string, Tree>();
/** Folders being fetched right now, so a second ask waits for the same answer. */
const inflight = new Map<string, Promise<Tree>>();
/** BlobId -> text; null = binary or too large. */
const blobs = new Map<string, string | null>();
let cachedText = 0;

function remember<V>(cache: Map<string, V>, key: string, value: V, limit: number): void {
  cache.set(key, value);
  if (cache.size > limit) cache.delete(cache.keys().next().value as string);
}

function rememberBlob(blobId: string, text: string | null): void {
  blobs.set(blobId, text);
  cachedText += text?.length ?? 0;
  while (cachedText > MAX_CACHED_TEXT) {
    const oldest = blobs.keys().next().value as string;
    cachedText -= blobs.get(oldest)?.length ?? 0;
    blobs.delete(oldest);
  }
}

const texts = (raw: unknown): string[] => (Array.isArray(raw) ? raw.filter((x): x is string => typeof x === 'string') : []);

export function readCodeSearchOptions(raw: any): CodeSearchOptions {
  const on = (value: unknown) => value !== false;
  return {
    branches: raw?.branches === 'default' ? 'default' : 'all',
    contents: raw?.contents === true,
    targets: { repository: on(raw?.targets?.repository), branch: on(raw?.targets?.branch), folder: on(raw?.targets?.folder), file: on(raw?.targets?.file) },
    matchCase: raw?.matchCase === true,
    wholeWord: raw?.wholeWord === true,
    extensions: texts(raw?.extensions).map((x) => x.trim().toLowerCase().replace(/^\*?\./, '')).filter(Boolean),
    exclude: texts(raw?.exclude).map((x) => x.trim().toLowerCase().replace(/^\/+|\/+$/g, '')).filter(Boolean),
    repositories: texts(raw?.repositories).map((x) => x.trim()).filter(Boolean),
  };
}

/** The query as a pattern: literal text, with the case / whole-word options. */
export function codeSearchPattern(query: string, options: Pick<CodeSearchOptions, 'matchCase' | 'wholeWord'>): RegExp {
  const literal = query.replace(/[.*+?^${}()|[\]\\/]/g, '\\$&');
  const source = options.wholeWord ? `(?<![\\p{L}\\p{N}_])${literal}(?![\\p{L}\\p{N}_])` : literal;
  return new RegExp(source, options.matchCase ? 'u' : 'iu');
}

function isExcluded(options: CodeSearchOptions, path: string, name: string): boolean {
  if (!options.exclude.length) return false;
  const lowerPath = path.toLowerCase();
  const lowerName = name.toLowerCase();
  return options.exclude.some((x) => (x.includes('/') ? lowerPath === x || lowerPath.startsWith(`${x}/`) : lowerName === x));
}

function hasWantedExtension(options: CodeSearchOptions, name: string): boolean {
  if (!options.extensions.length) return true;
  const lower = name.toLowerCase();
  return options.extensions.some((x) => lower.endsWith(`.${x}`) || lower === x);
}

/** A name matches by itself; a query with "/" is matched against the whole path. */
const matchesEntry = (session: Session, path: string, name: string) => session.pattern.test(session.query.includes('/') ? path : name);

const join = (parent: string, name: string) => (parent === '/' || parent === '' ? name : `${parent}/${name}`);

async function pool<T>(items: T[], size: number, work: (item: T) => Promise<void>): Promise<void> {
  let next = 0;
  const worker = async () => {
    while (next < items.length) await work(items[next++]);
  };
  await Promise.all(Array.from({ length: Math.min(size, items.length) }, worker));
}

async function listAllRepositories(client: CodeCommitClient): Promise<string[]> {
  const names: string[] = [];
  let nextToken: string | undefined;
  do {
    const page = await client.send(new ListRepositoriesCommand({ nextToken }));
    for (const r of page.repositories || []) if (r.repositoryName) names.push(r.repositoryName);
    nextToken = page.nextToken;
  } while (nextToken);
  return names.sort((a, b) => a.localeCompare(b));
}

function enqueue(session: Session, work: Work): void {
  session.queue.push(work);
  session.pending.set(work.repository, (session.pending.get(work.repository) ?? 0) + 1);
}

function finished(session: Session, repository: string): void {
  const left = (session.pending.get(repository) ?? 1) - 1;
  if (left > 0) {
    session.pending.set(repository, left);
  } else {
    session.pending.delete(repository);
    session.done++;
  }
}

/** The repository's name and branch names against the query. */
async function openRepository(client: CodeCommitClient, session: Session, repository: string, hits: CodeSearchHit[]): Promise<void> {
  const { options } = session;
  if (options.targets.repository && session.pattern.test(repository)) hits.push({ repository, kind: 'repository', path: '', branches: [] });
  const names: string[] = [];
  if (options.branches === 'default') {
    const metadata = await client.send(new GetRepositoryCommand({ repositoryName: repository }));
    if (metadata.repositoryMetadata?.defaultBranch) names.push(metadata.repositoryMetadata.defaultBranch);
  } else {
    let nextToken: string | undefined;
    do {
      const page = await client.send(new ListBranchesCommand({ repositoryName: repository, nextToken }));
      names.push(...(page.branches || []));
      nextToken = page.nextToken;
    } while (nextToken);
  }

  const byCommit = new Map<string, string[]>();
  await pool(names, BRANCH_CONCURRENCY, async (branchName) => {
    if (options.targets.branch && session.pattern.test(branchName)) hits.push({ repository, kind: 'branch', path: branchName, branches: [branchName] });
    try {
      const branch = await client.send(new GetBranchCommand({ repositoryName: repository, branchName }));
      const commitId = branch.branch?.commitId;
      if (commitId) byCommit.set(commitId, [...(byCommit.get(commitId) ?? []), branchName]);
    } catch {
      session.skipped++;
    }
  });
  for (const [commitId, branches] of byCommit) enqueue(session, { t: 'folder', repository, commitId, branches, path: '/' });
}

async function readTree(client: CodeCommitClient, session: Session, work: Extract<Work, { t: 'folder' }>): Promise<Tree> {
  const key = `${session.profile}|${session.region}|${work.repository}|${work.treeId ?? `commit:${work.commitId}`}`;
  const cached = trees.get(key);
  if (cached) return cached;
  const running = inflight.get(key);
  if (running) return running;
  const fetch = client
    .send(new GetFolderCommand({ repositoryName: work.repository, folderPath: work.path, commitSpecifier: work.commitId }))
    .then((response) => {
      const tree: Tree = {
        files: (response.files || []).filter((f) => f.relativePath && f.blobId).map((f) => ({ name: f.relativePath!, blobId: f.blobId! })),
        folders: (response.subFolders || []).filter((f) => f.relativePath).map((f) => ({ name: f.relativePath!, treeId: f.treeId })),
      };
      remember(trees, key, tree, MAX_CACHED_TREES);
      return tree;
    })
    .finally(() => inflight.delete(key));
  inflight.set(key, fetch);
  return fetch;
}

async function readBlob(client: CodeCommitClient, repository: string, blobId: string): Promise<string | null> {
  const cached = blobs.get(blobId);
  if (cached !== undefined) return cached;
  const response = await client.send(new GetBlobCommand({ repositoryName: repository, blobId }));
  const bytes = response.content ?? new Uint8Array();
  const isBinary = bytes.length > MAX_BLOB_BYTES || bytes.subarray(0, 8000).includes(0);
  const text = isBinary ? null : Buffer.from(bytes).toString('utf-8');
  rememberBlob(blobId, text);
  return text;
}

/** The matching lines of a text, each shortened around the match. */
export function matchingLines(text: string, pattern: RegExp): { line: number; text: string }[] {
  const found: { line: number; text: string }[] = [];
  if (!pattern.test(text)) return found;
  const lines = text.split('\n');
  for (let i = 0; i < lines.length && found.length < MAX_LINES_PER_FILE; i++) {
    const at = lines[i].search(pattern);
    if (at === -1) continue;
    const start = Math.max(0, at - 60);
    const part = lines[i].slice(start, start + MAX_LINE_LENGTH).trim();
    found.push({ line: i + 1, text: (start > 0 ? '…' : '') + part + (start + MAX_LINE_LENGTH < lines[i].length ? '…' : '') });
  }
  return found;
}

async function runStep(client: CodeCommitClient, session: Session, work: Work, hits: CodeSearchHit[]): Promise<void> {
  const { options } = session;
  if (work.t === 'repository') return openRepository(client, session, work.repository, hits);
  const { repository, branches } = work;
  if (work.t === 'blob') {
    const text = await readBlob(client, repository, work.blobId);
    if (text === null) return;
    for (const match of matchingLines(text, session.pattern)) hits.push({ repository, kind: 'content', path: work.path, branches, ...match });
    return;
  }
  const tree = await readTree(client, session, work);
  for (const sub of tree.folders) {
    const path = join(work.path, sub.name);
    if (isExcluded(options, path, sub.name)) continue;
    if (options.targets.folder && matchesEntry(session, path, sub.name)) hits.push({ repository, kind: 'folder', path, branches });
    enqueue(session, { t: 'folder', repository, commitId: work.commitId, branches, path, treeId: sub.treeId });
  }
  for (const file of tree.files) {
    const path = join(work.path, file.name);
    if (isExcluded(options, path, file.name) || !hasWantedExtension(options, file.name)) continue;
    if (options.targets.file && matchesEntry(session, path, file.name)) hits.push({ repository, kind: 'file', path, branches });
    if (options.contents && !BINARY_EXTENSION.test(file.name)) enqueue(session, { t: 'blob', repository, branches, path, blobId: file.blobId });
  }
}

/** Runs the queue with `POOL_SIZE` steps at once until the page's time or hits run out. */
async function runPage(id: string, session: Session, budgetMs: number): Promise<CodeSearchPage> {
  const client = new CodeCommitClient({ region: session.region, credentials: cachedCredentials(session.profile) });
  const deadline = Date.now() + budgetMs;
  const hits: CodeSearchHit[] = [];
  session.busy = true;

  await new Promise<void>((resolve) => {
    let running = 0;
    const pump = () => {
      while (running < POOL_SIZE && session.queue.length && Date.now() < deadline && hits.length < PAGE_MAX_HITS) {
        const work = session.queue.shift()!;
        session.current = work.repository;
        running++;
        runStep(client, session, work, hits)
          .catch(() => {
            session.skipped++;
          })
          .finally(() => {
            running--;
            finished(session, work.repository);
            pump();
          });
      }
      if (running === 0) resolve();
    };
    pump();
  });

  session.busy = false;
  session.lastUsed = Date.now();
  const done = session.queue.length === 0;
  if (done) sessions.delete(id);
  return {
    hits,
    cursor: done ? null : id,
    repositoriesDone: session.done,
    repositoriesTotal: session.repositories.length,
    repository: done ? undefined : session.current,
    skipped: session.skipped,
  };
}

export async function startCodeSearch(profile: string, region: string, rawQuery: unknown, rawOptions: unknown): Promise<CodeSearchPage> {
  const query = typeof rawQuery === 'string' ? rawQuery.trim() : '';
  if (query.length < CODE_SEARCH_MIN_QUERY) {
    throw new CardInputError(t(`Type at least ${CODE_SEARCH_MIN_QUERY} characters`, `En az ${CODE_SEARCH_MIN_QUERY} karakter yazın`));
  }
  const options = readCodeSearchOptions(rawOptions);
  if (!options.contents && !Object.values(options.targets).some(Boolean)) {
    throw new CardInputError(t('Choose at least one thing to search', 'Aranacak en az bir şey seçin'));
  }
  const now = Date.now();
  for (const [id, s] of sessions) if (now - s.lastUsed > SESSION_TTL_MS) sessions.delete(id);
  while (sessions.size >= MAX_SESSIONS) sessions.delete(sessions.keys().next().value as string);

  const client = new CodeCommitClient({ region, credentials: cachedCredentials(profile) });
  const wanted = new Set(options.repositories);
  const repositories = (await listAllRepositories(client)).filter((name) => !wanted.size || wanted.has(name));
  const session: Session = {
    profile, region, query, pattern: codeSearchPattern(query, options), options, repositories,
    queue: [], pending: new Map(), done: 0, skipped: 0, lastUsed: now, busy: false,
  };
  for (const repository of repositories) enqueue(session, { t: 'repository', repository });
  const id = randomUUID();
  sessions.set(id, session);
  return runPage(id, session, FIRST_PAGE_MS);
}

export async function continueCodeSearch(cursor: unknown): Promise<CodeSearchPage> {
  const session = typeof cursor === 'string' ? sessions.get(cursor) : undefined;
  if (session?.busy) throw new CardInputError(t('This search is still working on the previous page', 'Bu arama önceki sayfa üzerinde çalışıyor'));
  if (!session) throw new CardInputError(t('This search has expired, start it again', 'Bu aramanın süresi doldu, yeniden başlatın'));
  return runPage(cursor as string, session, PAGE_MS);
}
