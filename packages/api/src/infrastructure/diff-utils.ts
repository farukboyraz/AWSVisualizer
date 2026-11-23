import { structuredPatch } from 'diff';
import type { CodeCommitFileDiff, CodeCommitDiffLine } from '../domain/entities/index.js';

/** `fullFile: true` = the whole file as context (one hunk covering every line). */
export function buildFileDiff(path: string, changeType: 'A' | 'M' | 'D', beforeText: string, afterText: string, fullFile = false): CodeCommitFileDiff {
  const context = fullFile ? Math.max(beforeText.split('\n').length, afterText.split('\n').length) + 1 : 3;
  const patch = structuredPatch(path, path, beforeText, afterText, undefined, undefined, { context });
  let additions = 0;
  let deletions = 0;
  const hunks = patch.hunks.map((hunk) => {
    const lines: CodeCommitDiffLine[] = hunk.lines.map((line) => {
      if (line.startsWith('+')) {
        additions++;
        return { type: 'add', text: line.slice(1) };
      }
      if (line.startsWith('-')) {
        deletions++;
        return { type: 'del', text: line.slice(1) };
      }
      return { type: 'context', text: line.slice(1) };
    });
    return {
      header: `@@ -${hunk.oldStart},${hunk.oldLines} +${hunk.newStart},${hunk.newLines} @@`,
      lines,
    };
  });

  return { path, changeType, binary: false, additions, deletions, hunks };
}
