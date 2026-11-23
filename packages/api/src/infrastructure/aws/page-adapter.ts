import type { ResourcePage, PageSummary, PageAction } from '../../domain/entities/index.js';
import type { OptionSource } from '../dashboard-cards/types.js';

/** One ResourcePage service as the shared routes see it. */
export interface PageServiceAdapter {
  list(profile: string, region: string): Promise<PageSummary[]>;
  detail(profile: string, region: string, id: string): Promise<ResourcePage>;
  action?(profile: string, region: string, id: string, action: string, params: Record<string, string>): Promise<void>;
  /** List-level "New ..." forms (the app shows a + button per form). */
  createForms?: PageAction[];
  create?(profile: string, region: string, form: string, params: Record<string, string>): Promise<string | void>;
  /** Dropdown sources for `combo` fields (read-only AWS calls). */
  options?: Record<string, OptionSource>;
  addTag?(profile: string, region: string, id: string, arn: string, key: string, value: string): Promise<void>;
  removeTag?(profile: string, region: string, id: string, arn: string, key: string): Promise<void>;
  countable?(row: PageSummary): boolean;
  /** No dashboard count (account-level services whose rows aren't resources). */
  uncounted?: boolean;
}

/** Splits `kind:rest` ids. */
export function splitId(id: string): [string, string] {
  const i = id.indexOf(':');
  return i < 0 ? ['', id] : [id.slice(0, i), id.slice(i + 1)];
}

/** For services that list a single resource type. */
export function singleKind(kind: string, inner: PageServiceAdapter): PageServiceAdapter {
  const strip = (id: string): string => {
    const [k, rest] = splitId(id);
    if (k !== kind || !rest) throw Object.assign(new Error(`Unknown id: ${id} (expected ${kind}:…)`), { $metadata: { httpStatusCode: 400 } });
    return rest;
  };
  return {
    ...inner,
    async list(profile, region) {
      return (await inner.list(profile, region)).map((row) => ({ ...row, id: `${kind}:${row.id}` }));
    },
    async detail(profile, region, id) {
      const page = await inner.detail(profile, region, strip(id));
      return { ...page, id: `${kind}:${page.id}` };
    },
    action: inner.action && ((profile, region, id, action, params) => inner.action!(profile, region, strip(id), action, params)),
    create:
      inner.create &&
      (async (profile, region, form, params) => {
        const id = await inner.create!(profile, region, form, params);
        return id ? `${kind}:${id}` : undefined;
      }),
    addTag: inner.addTag && ((profile, region, id, arn, key, value) => inner.addTag!(profile, region, strip(id), arn, key, value)),
    removeTag: inner.removeTag && ((profile, region, id, arn, key) => inner.removeTag!(profile, region, strip(id), arn, key)),
  };
}
