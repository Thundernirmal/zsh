# ZSH-089: picker footer hints are cut off in split and narrow layouts

| Field | Value |
| --- | --- |
| Status | Open (Verified) |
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
