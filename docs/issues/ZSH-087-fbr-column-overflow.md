# ZSH-087: fbr fixed-width columns overflow the list and hide commit subjects

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: visible rendering defect; branch selection still works |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `fbr` |
| Evidence | Captured in Rex panes at 113 and 64 columns with fzf 0.75.0 |

## Summary

Every fbr row is the branch padded to 32 cells, a tab, the relative date padded to 14 cells, a tab, then the subject. Those widths do not adapt to the list pane. In the split layout (about 55 columns) and in a 64-column terminal, the subject never shows and the date is clipped (`6 minutes ag`). fzf's `··` truncation mark lands at a different column on each row, and on some rows it replaces the right border.

## Affected code and documentation

- `_fbr_ref_rows` in `lib/functions-git.zsh:150-151`, which passes the fixed widths `32 14`.
- `functions/_fbr_format_entry:11-30` (padding).
- The fbr fzf arguments in `lib/functions-git.zsh:216-226` (`--delimiter=$'\t'`, `--with-nth=1,2,3`, `--freeze-left=1`).

## Trigger and reproduction

Run `fbr` in a repository with several branches, first in a 113-column terminal and then at 64 columns.

Observed at 113 columns: rows such as `master                                  6 minutes ag┃` and `audit/e2e-ux-performance                15 minutes··┃`, with no subject. At 64 columns: `origin/master   9 minutes ago    ··`, where the `··` sits over the right border, and `17 minutes ago··  │` on the next row.

## Current behavior and impact

The commit subject, the most useful detail for recognising a branch, is never visible in the default layouts. The broken border makes the picker look corrupt.

## Root cause

The widths are constants chosen for a full-width list. With tab-separated display fields and `--freeze-left`, fzf's truncation places the ellipsis inconsistently once a row overflows.

## Fix goal and expected behavior

Rows fit the list pane. The branch and date columns shrink at narrow widths, and the subject uses whatever space remains. No `··` mark touches the border, and the date is never cut mid-word.

## Implementation constraints

Selection must keep using the hidden canonical ref field (`--accept-nth=5`), and the worktree badge must survive. Consider building the visible text as one space-padded field, keeping tabs only around the hidden fields. Row widths must be computed before fzf starts, so derive the list width from `COLUMNS` and the preview layout (`_zsh_theme_fzf_preview_window`).

## Acceptance criteria

- [ ] At 113 columns (split layout) a subject is visible on each row and no border cell is overwritten.
- [ ] At 64 columns the date is not clipped and the border stays intact.
- [ ] Selecting a row still activates the right worktree or branch.

## Validation plan

The existing fbr PTY coverage at 50–120 columns checks row visibility, filtering, and resizing, but not subject visibility or border integrity, which is why this passes CI. Add width-specific PTY assertions for both in `scripts/test-fzf-pty.py`, update the `_fbr_format_entry` tests, then run `zsh scripts/run-tests.zsh`.

## References

Related: ZSH-088, which has the same tab-column root cause in zhelp.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38 and 64×30).

- Reproduced `fbr` at 113 columns (split layout): commit subjects are completely hidden, relative dates are clipped (`27 minutes a`, `35 minutes··`), and truncation markers overwrite the center divider border (`┃o·`, `··`).
- Reproduced `fbr` at 64 columns: `··` overwrites the right frame border on multiple rows (`origin/master ... 31 minutes ago   ··`, `backup/audit-e2e-pre-rewrite ... 7 days ago       e·`).
- Confirmed fixed `32 14` widths and tab-delimited display args in `lib/functions-git.zsh:150-151, 216-226` and `functions/_fbr_format_entry:11-30`.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 2): fixed. New `_zsh_theme_fzf_list_width_reply` (`25-theme.zsh`) computes the usable row width from `COLUMNS`, the layout's padding, the border, the right-hand preview split at 100+ columns, and the pointer and gutter. `_fbr_ref_rows` collects rows first, then sizes the columns: the relative date keeps its full width, the branch takes up to half of what is left, and the subject fills the rest. `_fbr_format_entry` builds field 1 as the visible text, padded to exactly the row width, with the subject cut at its end with an ellipsis. Field 2 is search text holding the whole branch and subject; it sits past the list edge (`--no-hscroll`, empty `--ellipsis`), so words that were cut still match. The canonical ref stays in field 5 for `--accept-nth=5`, and the `[WT]` badge keeps its colour. `--freeze-left` is gone.
  - Rejected along the way: freezing a branch-and-date lead field and letting fzf cut the subject. fzf's scroll marker overwrote the gap after the date, and cut branch names stopped matching (caught by `scripts/test-fzf-pty.py` with `qa-topic`).
  - Verified live in Rex at 64, 80, 100, and 113 columns (compact) and at 113 (roomy, minimal): the date is never cut, no marker touches the border, and queries for cut text (`e2e-ux`, `audited`) find their rows.
  - Tests: `scripts/test-functions.zsh` covers row filling, end cuts, the dropped subject, and the search field; `scripts/test-theme.zsh` covers the list-width arithmetic. The PTY suite passes (120 checks, including every fbr layout and width).
- 2026-12-12 (phase 2 review): a subagent reviewed `dd091f1` from a detached worktree, in fresh Rex windows that loaded the worktree's config at 113, 100, 80, 64, 50, 40, and 36 columns. The suite passed in a real terminal (exit 0, 2786 checks) and when piped. Verdict: fixed. The date is never cut, no marker touches the border, and the search field never shows. Queries for cut text (`audited`, `e2e-ux`, the end of a cut subject, the middle of a cut branch) find their rows. Enter still creates a tracking branch for a remote and enters a worktree. CJK names and empty subjects stay aligned.
  - Performance: `_fbr_ref_rows` with 601 refs went from about 0.41 s to about 0.62 s because of the two passes. Accepted.
  - Follow-up in the phase 2 review commit: the `[WT]` badge stays whole when a branch name is cut. Before, the cut ate the badge's space (`[WT]...ranch`). GUIDE.md no longer says the worktree path is shown in the row; it is a hidden field, which was already true before this cycle.
  - Not changed: subjects cut inside fbr use `...` rather than `…`, because rows are built in a command substitution, which counts as plain mode. Branch cuts already worked this way. Width-specific PTY assertions were not added to `scripts/test-fzf-pty.py`; the rendering is covered by unit tests and checked live.
- 2026-12-12 (PR #54): **Approved.** The split view keeps the date and subject visible. The separate Ctrl-P regression is fixed in [ZSH-100](ZSH-100-fbr-preview-toggle.md).
