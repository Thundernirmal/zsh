# ZSH-100: fbr repeats the branch and subject when Ctrl-P hides the preview

| Field | Value |
| --- | --- |
| Status | Fixed |
| Priority | P2, duplicate text in the branch picker |
| Audit date | 2026-12-12 |
| Audited baseline | `e746a2b` |
| Affected surface | `fbr` with a side preview |
| Evidence | Rex at 113 columns with fzf 0.75.0 and a disposable Git PTY fixture |

## Summary

Hiding the preview exposed the full search text beside each formatted row.

## Affected code and documentation

[`_fbr_ref_rows`](../../lib/functions-git.zsh) and [`_fbr_format_entry`](../../functions/_fbr_format_entry) build the rows described in the [guide](../../GUIDE.md#fkill-and-fbr).

## Trigger and reproduction

At 113 columns, run `fbr` in a Git repository, press Ctrl-P once, then Esc to cancel. The test repository showed `[WT] qa-topic  0 seconds ago  PTY commit                qa-topic PTY commit`.

## Current behavior and impact

The repeated text made the expanded list harder to scan. Selection still used the canonical ref.

## Root cause

fzf searches both display and search fields. The padding only covered the split pane, and Ctrl-P widened the list without rebuilding the rows.

## Fix goal and expected behavior

Keep the split layout readable and the search text out of sight with the preview open or closed.

## Implementation constraints

Preserve full-text filtering, worktree badges, preview identity and selection.

## Acceptance criteria

- [x] Toggling the preview shows one copy of the branch and subject.
- [x] A query still matches words beyond the visible cut.
- [x] Esc preserves the checkout and Enter activates the selected ref or worktree.

## Validation plan

Run [the fzf PTY suite](../../scripts/test-fzf-pty.py), check Ctrl-P in Rex, and run `zsh scripts/run-tests.zsh`.

## References

[ZSH-087](ZSH-087-fbr-column-overflow.md) introduced the search field.

## Work log

- 2026-12-12 (PR #54): Fixed by padding to the expanded list width after fitting the subject to the split pane. The PTY check caught duplicated text before the change and passed afterward. In Rex, `fbr audited` still matched a truncated subject and Ctrl-P showed each result once.
