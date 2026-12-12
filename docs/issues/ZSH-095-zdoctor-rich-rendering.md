# ZSH-095: zdoctor's rich output uses an ASCII icon and unstyled rows

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: visual inconsistency; diagnostics are correct |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `zdoctor` |
| Evidence | Captured in a 113-column Rex pane with Nerd glyphs resolved |

## Summary

In rich mode zdoctor's title shows `*` even when glyphs resolve to `nerd`, because it passes `'*'` as both the icon and the fallback. Its report rows print as bare `ok:`, `warning:`, `fail:`, and `note:` lines, with no gutter or role colour, unlike every other rich command.

## Affected code and documentation

- `lib/functions-system.zsh:805` (title line).
- `_zdoctor_report` in `lib/functions-system.zsh:809-823`.
- GUIDE.md *zdoctor*.

## Trigger and reproduction

Run `zdoctor` in a rich terminal.

Observed: the title `* Doctor  shared zsh config`, followed by rows such as `ok: required tool: fzf 0.75.0 (minimum 0.68.0)` and `ok: glyphs resolve to nerd (ZSH_UI_GLYPHS=auto)`.

## Current behavior and impact

The health check looks like the one command that ignores the shared UI, and warnings or failures are not visually distinct from passes.

## Root cause

The title call passes no Nerd icon, and the report helper prints plain text in every mode.

## Fix goal and expected behavior

The title uses a Nerd icon with the `*` fallback. In rich mode, rows use the panel gutter and status roles (success, warning, danger, muted) with a visible status word, so meaning does not depend on colour. Plain output stays byte-identical.

## Implementation constraints

Keep exit-status semantics, the plain `ok:`, `warning:`, and `fail:` text that tests and scripts may grep, and the nested-helper cleanup.

## Acceptance criteria

- [ ] Rich `zdoctor` shows a Nerd title icon when the glyph tier is `nerd`.
- [ ] Rich rows carry the gutter and a status role.
- [ ] Plain and piped output is unchanged.

## Validation plan

Update `scripts/test-doctor.zsh` rich-mode assertions, then run `zsh scripts/run-tests.zsh`.

## References

`_ui_title_line` in `55-ui-helpers.zsh:637`.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `zdoctor` in a rich terminal with `nerd` glyphs resolved: title renders `* Doctor  shared zsh config`, and all `ok:` and `note:` lines print without a `│ ` gutter or status role colour.
- Confirmed `lib/functions-system.zsh:805` (`_ui_title_line 'Doctor' 'shared zsh config' accent '*' '*'`) and `_zdoctor_report` (`:809-823`).
- Note for implementation: `note:` lines are currently direct `print -r --` calls outside `_zdoctor_report` (`lib/functions-system.zsh:924, 956, 959, 979`, etc.), so route them through the same rich/plain helper, and ensure the chosen Nerd title icon also has a Unicode fallback in `_ui_unicode_icon` (`55-ui-helpers.zsh:114-135`).

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 3): fixed. The zdoctor title uses the Nerd stethoscope (U+F04D9), with a `✚` Unicode fallback in `_ui_unicode_icon` and `*` in ASCII mode. `_zdoctor_report` prints through `_ui_panel_kv`, so rich rows get the gutter, a status-coloured word (success, warning, danger, muted), and wrapping. Plain rows stay `<word>: <text>`. A new `note` level replaces the five direct `note:` prints.
  - Verified live at 100 columns: every row has the gutter, with green `ok` and muted `note`.
  - New `test_rich_rendering` in `scripts/test-doctor.zsh` checks the Nerd title, the gutter on every row, coloured words, and unchanged plain rows; it fails without the fix. Existing zdoctor tests pass unchanged.
  - GUIDE.md describes the row format in both modes.
- 2026-12-12 (phase 3 review): a subagent review of 3255f25 found the issue fixed with no blocking regressions. The full suite passed with 2,827 ok in a real Rex terminal and piped. Visual checks ran in fresh Rex windows with a clean environment, against the parent commit's output.
  - Confirmed: icons in all three tiers, status colours, unchanged plain output, and exit status 1 on failure.
- 2026-12-12 (PR #54): **Approved.** Rich diagnostics use the panel gutter and status styling. The plain output fixture remains intact.
