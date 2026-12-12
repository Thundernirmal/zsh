# ZSH-090: rich panel rows do not wrap long values

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: broken layout in help output at common widths |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `_ui_panel_kv` users, most visibly `upkg --help` |
| Evidence | Captured in Rex panes at 80 and 64 columns |

## Summary

`_ui_panel_kv` prints `│ label: value` on one line regardless of terminal width. The `upkg --help` usage value is 96 characters, so at 80 columns the terminal wraps it and the continuation starts at column 0 without the `│` gutter.

## Affected code and documentation

- `_ui_panel_kv` in `55-ui-helpers.zsh:729`.
- `_upkg_usage` in `lib/functions-upkg.zsh:8` and other long panel values.

## Trigger and reproduction

Run `upkg --help` in an 80-column terminal.

Observed: the row `│ Usage: upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-r` is followed by the unprefixed line `un] [--parallel]`.

## Current behavior and impact

Help panels, the main reference surface, break mid-word at the most common terminal width.

## Root cause

The panel helper never measures the value against the terminal width.

## Fix goal and expected behavior

Values longer than the available width wrap at word boundaries, with continuation lines carrying the gutter and an indent aligned to the value.

## Implementation constraints

Use the existing cell-width helpers (`_ui_term_width_reply` and the width tables) so CJK and combining text measure correctly. Plain mode stays unchanged. Panel values must still be sanitized before measuring.

## Acceptance criteria

- [ ] At 80 and 64 columns, `upkg --help` has no line wider than the terminal and every continuation keeps the gutter.
- [ ] Short values render byte-identically to today.

## Validation plan

Add `scripts/test-ui-pty.py` or `test-functions.zsh` cases for a long value at 64 columns, then run `zsh scripts/run-tests.zsh`.

## References

`_ui_is_rich_terminal` enables rich mode from 60 columns.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 80×24 and 64×30).

- Reproduced `upkg --help` at 80 columns: `│ Usage: upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-r` wraps mid-word to column 0 as `un] [--parallel]` with no `│ ` gutter. At 64 columns, five rows wrap without the gutter.
- Confirmed `_ui_panel_kv` in `55-ui-helpers.zsh:729` prints label and value on one line without width checking. (Minor clarification: the `Usage` value itself is 87 characters; the full rendered row including `│ Usage: ` is 96 cells.)

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 3): fixed. New `_ui_wrap_reply` (`55-ui-helpers.zsh`) breaks text at spaces by terminal cells, splitting a word wider than a line. In rich mode, `_ui_panel_kv` wraps a value only when it is wider than the room after the gutter and label. Continuation lines carry the gutter and start under the value, or two cells in when the label leaves under 20 cells. Short values take the old path byte for byte; plain output never wraps. `_ui_panel_kv` now keeps `REPLY` and `reply` local, as the old prefix helper did.
  - Verified live: `upkg --help` at 80 and 64 columns keeps every continuation under its value with the `│` gutter.
  - Tests in `scripts/test-functions.zsh` cover wrapping (spaces, a narrower first line, split words, CJK, collapsed runs), a long rich value within 40 columns with gutter continuations, byte-identical short values, and unwrapped plain values. The narrow scan-error test now rejoins the wrapped error.
  - GUIDE.md *Terminal output modes* describes panel wrapping.
- 2026-12-12 (phase 3 review): a subagent review of 3255f25 found the issue fixed with no blocking regressions. The full suite passed with 2,827 ok in a real Rex terminal and piped. Visual checks ran in fresh Rex windows with a clean environment, against the parent commit's output.
  - Confirmed: at 80 and 64 columns, no `upkg --help` line exceeds the terminal and continuations keep the gutter. Short values are byte-identical to the parent in the rich, ASCII, and NO_COLOR tiers.
  - Follow-up: `_ui_panel_kv` skips measuring when twice the label and value length fits 56 cells, since rich mode guarantees 60 columns and no character is wider than two cells. This restores the parent's cost for short rows and avoids a `tput` fork per call when `COLUMNS` is unset.
  - Accepted: a long CJK value with no spaces costs about 12 ms per call; a word splits on the first line when a very long label leaves under 20 cells; a wide character in a one-cell room adds empty lines; SGR or tab characters inside a value are not measured (no caller passes them).
- 2026-12-12 (PR #54): **Approved.** The narrow help fixtures check wrapping and the continuation gutter.
