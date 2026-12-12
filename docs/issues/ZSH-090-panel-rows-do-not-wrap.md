# ZSH-090: rich panel rows do not wrap long values

| Field | Value |
| --- | --- |
| Status | Open (Verified) |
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
