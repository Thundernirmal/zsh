# ZSH-096: ztheme show misaligns its header, and list and current ignore rich mode

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: visual defect |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `ztheme show`, `ztheme list`, `ztheme current` |
| Evidence | Captured in a 113-column Rex pane |

## Summary

In rich mode, `ztheme show` prefixes each role row with a 2-cell colour swatch, but prints the `Role        Value` header without the same offset, so both header labels sit two columns left of their data. `ztheme list` and `ztheme current` print plain text even in a rich terminal.

## Affected code and documentation

- `functions/ztheme:182` (header) and `:188-192` (swatch rows).
- `_ztheme_list` at `functions/ztheme:126-140` and the current renderer.
- GUIDE.md:268-270.

## Trigger and reproduction

Run `ztheme show nord` and `ztheme list` in a rich terminal.

Observed:

```text
Role        Value
  base        #2e3440
```

and `terminal [ui fzf default]` with no title or panel.

## Current behavior and impact

The table header does not line up with its columns, and the theme commands look unlike the rest of the UI.

## Root cause

The header ignores the swatch width, and these subcommands never adopted the panel helpers.

## Fix goal and expected behavior

The header aligns with the role and value columns in both modes. Optionally, list and current use the shared title and panel styling in rich mode.

## Implementation constraints

`ztheme` is session-only and must stay atomic and side-effect-free. `export` output must stay plain and safe to paste. Keep plain output stable for scripts.

## Acceptance criteria

- [ ] Rich `ztheme show` places `Role` above the role names and `Value` above the hex values.
- [ ] Plain `ztheme show` is unchanged.

## Validation plan

Update `scripts/test-theme.zsh`, then run `zsh scripts/run-tests.zsh`.

## References

GUIDE.md *Terminal output modes*.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `ztheme show nord`, `ztheme show terminal`, `ztheme list`, and `ztheme current` in rich mode:
  - Both `ztheme show nord` and `ztheme show terminal` print `Role        Value` two columns left of the 2-cell swatch-prefixed data rows (`  base        #2e3440`, `  base        default`).
  - `ztheme list` and `ztheme current` render plain unstyled text with no title or panel gutter.
- Confirmed `functions/ztheme:126-144`, `:146-173`, `:182`, and `:188-192`.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 3): fixed. Rich `ztheme show` offsets its `Role  Value` header by the two-cell swatch. Rich `ztheme list` and `ztheme current` use the shared title (palette icon U+F03D8, `◐` Unicode fallback) and panel rows. Plain output of all three is unchanged, and `export` is untouched.
  - Verified live at 100 columns.
  - New `test_ztheme_rich_rendering` in `scripts/test-theme.zsh` checks the header columns against the data rows and the styled list and current; it fails without the fix. The plain-output assertions pass unchanged.
  - GUIDE.md *Theme discovery and session switching* describes rich output.
- 2026-12-12 (phase 3 review): a subagent review of 3255f25 found the issue fixed with no blocking regressions. The full suite passed with 2,827 ok in a real Rex terminal and piped. Visual checks ran in fresh Rex windows with a clean environment, against the parent commit's output.
  - Confirmed: the header lines up at columns 3 and 15 in `show nord` and `show terminal`; plain output is the same as the parent. Accepted: rich `show` keeps no title, which the issue allows.
- 2026-12-12 (PR #54): **Approved.** The rich header aligns with the role and value columns, with plain output preserved.
