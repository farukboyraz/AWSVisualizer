import { existsSync, readdirSync } from 'fs';
import { homedir } from 'os';
import { join } from 'path';

let cachedPath: string | undefined;

/** Folders where pip, pipx and Homebrew put command-line tools such as git-remote-codecommit and aws. */
function userToolDirs(): string[] {
  const home = homedir();
  const pythonRoot = join(home, 'Library', 'Python');
  const pythonBins = existsSync(pythonRoot)
    ? readdirSync(pythonRoot).sort().reverse().map((version) => join(pythonRoot, version, 'bin'))
    : [];
  return [join(home, '.local', 'bin'), ...pythonBins, '/opt/homebrew/bin', '/usr/local/bin'];
}

/** The sidecar's PATH followed by the user tool folders that exist, without duplicates. */
export function toolPath(): string {
  if (cachedPath !== undefined) return cachedPath;
  const inherited = (process.env.PATH || '/usr/bin:/bin:/usr/sbin:/sbin').split(':').filter(Boolean);
  const extra = userToolDirs().filter((dir) => existsSync(dir));
  cachedPath = [...new Set([...inherited, ...extra])].join(':');
  return cachedPath;
}

/** The environment for running git and the AWS CLI, with `toolPath()` as PATH. */
export function toolEnv(): NodeJS.ProcessEnv {
  return { ...process.env, PATH: toolPath() };
}
