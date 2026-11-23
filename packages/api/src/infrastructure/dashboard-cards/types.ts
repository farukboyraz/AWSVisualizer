export interface Text {
  en: string;
  tr: string;
}

export const t = (en: string, tr: string): Text => ({ en, tr });

/** Note = free text, no AWS call. */
export type CardKind = 'metric' | 'action' | 'link' | 'note';

export type ParamType =
  | 'text'
  | 'textarea'
  | 'select'
  | 'combo'
  | 'dynamoSearch';

export interface ParamSpec {
  key: string;
  label: Text;
  type: ParamType;
  required?: boolean;
  /** `card`: fixed when the card is made. */
  scope?: 'card' | 'run';
  hint?: Text;
  placeholder?: string;
  maxLength?: number;
  /** Checked on save, preview and run (JavaScript regex source). */
  pattern?: string;
  patternMessage?: Text;
  choices?: { value: string; label: Text }[];
  /** Option source id (combo / dynamoQuery). */
  source?: string;
  /** Params the source needs: the field waits until they are filled and reloads its choices when they change. */
  dependsOn?: string[];
  /** Only shown (and validated) when another param has one of these values. */
  visibleWhen?: { key: string; in: string[] };
  /** Default for new cards. */
  defaultValue?: string;
  /** Filled from an option source when empty (run params: when the run sheet opens). */
  prefill?: { source: string; use: 'value' | 'detail' };
}

export interface CardContext {
  profile: string;
  region: string;
  params: Record<string, string>;
}

export interface MetricResult {
  value: number;
  /** Shown after the number ("objects", "messages"). */
  unit: Text;
  /** Extra lines under the number. */
  details?: Text[];
  /** The count stopped early - `value` is a lower bound. */
  truncated?: boolean;
  /** AWS's own figure, refreshed by AWS on its own schedule. */
  approximate?: boolean;
}

export interface ActionResult {
  message: Text;
  /** Where the result can be seen in the app. */
  link?: LinkTarget;
}

/** A screen of the app: a service, optionally one resource and one tab. */
export interface LinkTarget {
  service: string;
  resource?: string;
  tab?: string;
  /** S3: the folder to open in the bucket. */
  prefix?: string;
  /** DynamoDB: the card's query JSON. */
  query?: string;
  /** Lists with a filter field: text to filter by. */
  filter?: string;
  /** S3: a file to open (any depth). */
  key?: string;
  /** CodeCommit: a "Search everywhere" to run as soon as the screen opens. */
  codeSearch?: CodeSearchLink;
}

/** CodeCommit "Search everywhere" parameters a card opens with. */
export interface CodeSearchLink {
  query: string;
  repositories?: string[];
  fileTypes?: string[];
  exclude?: string;
  contents?: boolean;
  defaultBranchOnly?: boolean;
  matchCase?: boolean;
  wholeWord?: boolean;
}

/** Data shown under the editor for the current selection. */
export interface Preview {
  title: Text;
  columns: Text[];
  rows: string[][];
  /** Rows exist beyond the ones shown. */
  more?: boolean;
  /** Shown when `rows` is empty. */
  emptyMessage: Text;
  note?: Text;
}

export interface OptionItem {
  value: string;
  label: string;
  detail?: string;
  /** Extra data for special fields (DynamoDB key schema). */
  meta?: unknown;
}

/** Fills a dropdown. */
export type OptionSource = (ctx: { profile: string; region: string; deps: Record<string, string> }) => Promise<OptionItem[]>;

export interface CardTemplate {
  /** `<service>.<name>`, stable. */
  id: string;
  kind: CardKind;
  name: Text;
  description: Text;
  /** SF Symbol for the card. */
  icon: string;
  params: ParamSpec[];
  /** What the confirm dialog says an action will do (placeholders: {param}). */
  confirm?: Text;
  /** Read-only look at what the card works on. */
  preview?: (ctx: CardContext) => Promise<Preview>;
  value?: (ctx: CardContext) => Promise<MetricResult>;
  run?: (ctx: CardContext) => Promise<ActionResult>;
  /** Link cards: where they go. */
  link?: (ctx: CardContext) => LinkTarget;
}

/** One service's templates and option sources (one file per service). */
export interface ServiceCards {
  service: string;
  templates: CardTemplate[];
  options?: Record<string, OptionSource>;
}

export class CardInputError extends Error {
  constructor(readonly text: Text) {
    super(text.en);
    this.name = 'CardInputError';
  }
}
