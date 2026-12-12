# ZSH-089: picker footer hints are cut off in split and narrow layouts

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: users lose the Esc and wrap hints; no functional failure |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `fbr`, `ft --pick`, `zhelp` footers |
| Evidence | Captured in Rex panes at 113 and 64 columns |

## Summary

Footer hints are fixed strings sized for a full-width list. When the preview sits beside the list (100+ columns) or the terminal is between 60 and about 70 columns, where rich mode still applies, fzf truncates the footer and drops the trailing `Esc close` hint.

## Affected code and documentation

- Footer strings at `lib/functions-git.zsh:213` (fbr), `lib/functions-files.zsh:713` (ft --pick), and `lib/help-catalogue.zsh:246` (zhelp).
- `_zsh_theme_fzf_context_args` in `25-theme.zsh:353`.

## Trigger and reproduction

Open each picker at 113 columns, then at 64.

Observed at 113 columns: `Enter worktree/checkout  Ctrl-P preview  Ctrl-/ wr··` (fbr) and `Enter open at line  Ctrl-P preview  Ctrl-/ wrap  E··` (ft --pick). At 64 columns: `Enter edit example  Ctrl-P preview  Ctrl-/ wrap  Esc c··` (zhelp). Shorter footers such as zi's and fkill's fit.

## Current behavior and impact

The documented way out of a picker is hidden exactly where space is tight.

## Root cause

One footer string is used for every layout, regardless of the available list width.

## Fix goal and expected behavior

The footer always shows at least the primary action and `Esc close`. Lower-priority hints drop out first, or a compact form is used.

## Implementation constraints

Keep the hints identical in meaning across pickers and keep `NO_COLOR` footer handling. Footer text may appear in GUIDE.md and tests; update both together.

## Acceptance criteria

- [ ] At 113 (split) and 64 columns, every picker footer ends with a visible `Esc close`.
- [ ] Full-width layouts keep the complete hint text.

## Validation plan

PTY assertions in `scripts/test-fzf-pty.py` at both widths, then `zsh scripts/run-tests.zsh`.

## References

GUIDE.md *Zoxide and fzf* key-hint descriptions.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38 and 64×30).

- Reproduced footer truncation across all three named pickers:
  - At 113 columns (split layout): `fbr` (`... Ctrl-/ wr··`), `ft --pick` (`... Ctrl-/ wrap  E··`), and `zhelp` (`... Ctrl-/ wrap  E··` — `zhelp` truncates in split layout as well as at 64 columns).
  - At 64 columns: `fbr` (`... Ctrl-/ wrap  ··`), `ft --pick` (`... Ctrl-/ wrap  Esc c··`), and `zhelp` (`... Ctrl-/ wrap  Esc c··`).
- Note for implementation: also audit `40-fzf.zsh:95, 110` (Ctrl+T / Ctrl+R, 52 chars) and `lib/functions-files.zsh:557` (`ff --pick`, 50 chars) at the 100-column split boundary and at 60 columns, where they can hit the same cutoff.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 2): fixed. New `_zsh_theme_fzf_fit_footer_reply` (`25-theme.zsh`) fits a footer to the list width. It drops the hints just before `Esc close` until the line fits, so the primary action and `Esc close` always stay. `_zsh_theme_fzf_context_args` applies it to every picker; preview-less widgets (Ctrl-R, Alt-C, completion) pass `0` so they measure the full width. `_fzf_picker_multi_args` fits its live `transform-footer` template too, dropping `Tab mark` before the selection count. The fzf and zoxide option signatures now include `COLUMNS`, so the next launch after a resize refits.
  - Verified live in Rex: at 113 columns fbr, ft --pick, and zhelp show `… Ctrl-P preview  Esc close`; ff --pick and Ctrl-T keep all four hints; at 64 columns every footer ends in `Esc close`; fkill at 100 columns drops `Tab mark` and keeps counting as items are marked (cancelled with Esc).
  - Tests: `scripts/test-theme.zsh` covers fitting at 113, 80, and 40 columns, preview-less measurement, the context arguments, and the multi-select footer in both narrow and wide form. GUIDE.md describes the fitting and the refit-on-reopen behaviour.
- 2026-12-12 (phase 2 review): a subagent reviewed `dd091f1` from a detached worktree, in fresh Rex windows that loaded the worktree's config at 113, 100, 80, 64, 50, 40, and 36 columns. The suite passed in a real terminal (exit 0, 2786 checks) and when piped. Verdict: fixed at the acceptance widths (113 and 64). Two low-severity problems were found and fixed in the phase 2 review commit:
  - Below about 43 columns the action-plus-Esc pair overflowed and fzf cut `Esc close`. The fitter now falls back to `Esc close` alone. Multi-select footers drop `Tab mark`, then the action, keeping `Selected N  Esc close` in both the starting and live forms.
  - The footer room was one cell short, because it reused the row width, which reserves a pointer cell. So Ctrl-T dropped `Ctrl-/ wrap` at 113 columns; the earlier log entry wrongly said it kept all four hints. Footers now get one more cell. Tests cover the 52-cell split-layout footer and the narrow multi-select footer. Checked live: fbr at 40 columns shows `Esc close`; fkill at 100 columns keeps `Tab mark` and counts marks (cancelled with Esc); Ctrl-T in a clean tab keeps all four hints.
- 2026-12-12 (PR #54): **Approved.** The compact picker footers retain `Esc close` as hints are dropped.
