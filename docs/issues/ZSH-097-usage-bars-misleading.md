# ZSH-097: dusage and bigfiles bars misstate small values, and bigfiles shows absolute paths

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: misleading visual cue; numbers are correct |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `dusage`, `bigfiles` rich output |
| Evidence | Captured in Rex panes at 113 and 64 columns |

## Summary

`_ui_bar` forces at least one filled cell for any non-zero value, so an entry printed as `0%` still shows a filled bar cell. In bigfiles, bars are scaled to the total of every scanned file, so the listed files usually all show one cell and the bars carry no information. bigfiles also prints absolute, middle-truncated paths when the user asked for `.`.

## Affected code and documentation

- `_ui_bar` in `55-ui-helpers.zsh:593-597`.
- dusage percent in `lib/functions-files.zsh:1058`.
- bigfiles target resolution `target=${target:A}` at `lib/functions-files.zsh:1140` and its bar call at `:1266`.

## Trigger and reproduction

In this repository, run `dusage . 6` and `bigfiles . 5` at 113 columns.

Observed: `GUIDE.md  88KiB  0% █░░░░░░░░░░░░░░░`. For bigfiles, every row shows `█░░░░░░░░░░░░░░░`, with paths such as `/home/<user>/.config/zsh/.git/objects/p...8a067c986a0d4deeaf76f83858ccc2f317.pack`.

## Current behavior and impact

The bar contradicts the percentage next to it, the bigfiles bars cannot be compared, and the long absolute prefix wastes the path column.

## Root cause

The minimum-one-cell rule uses a different rounding from the percentage text, the bigfiles denominator is the grand total, and the target is made absolute before rows are rendered.

## Fix goal and expected behavior

Bars and percentages agree. bigfiles bars are scaled to a meaningful reference, such as the largest listed file, and the choice is stated in the header. Paths display relative to the target as typed, as `ff` does.

## Implementation constraints

Keep partial-scan reporting, signal handling, the ranked fast path, and plain-output format. Path display must keep safe-text sanitization.

## Acceptance criteria

- [ ] No row shows `0%` alongside a filled cell, or the percentage reports `<1%`.
- [ ] bigfiles bars differ visibly for files of clearly different sizes.
- [ ] `bigfiles .` lists `./…` or plain relative paths.

## Validation plan

Update the disk-scanner tests in `scripts/test-functions.zsh`, then run `zsh scripts/run-tests.zsh`.

## References

GUIDE.md *Function reference*, disk scanners.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `dusage . 6`: `GUIDE.md  88KiB   0% █░░░░░░░░░░░░░░░`, `docs  68KiB   0% █░░░░░░░░░░░░░░░`, and `62-cgm.zsh  24KiB   0% █░░░░░░░░░░░░░░░` display `0%` alongside a filled cell.
- Reproduced `bigfiles . 5`: all five rows (840KiB down to 88KiB) show identical `█░░░░░░░░░░░░░░░` bars and full `/home/nirmal/.config/zsh/...` paths.
- Confirmed `_ui_bar` (`55-ui-helpers.zsh:593-597`) and `lib/functions-files.zsh:1058, 1140, 1266`.
- Note for implementation: `target=${target:A}` at `lib/functions-files.zsh:1140` currently doubles as leading-dash protection for `find` (tested in `scripts/test-functions.zsh:163`). Preserve leading-dash safety (e.g., `./`-prefixing like `ff`, or stripping the canonical target prefix for display) while keeping plain-output compatibility explicit.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 3): fixed.
  - dusage reports a non-zero entry under 1% as `<1%`, matching the bar's one-cell minimum.
  - bigfiles scales bars to the largest listed file and says so in a `Bars` panel row.
  - Rich bigfiles shows paths relative to the target as typed: `bigfiles .` gives `sub/file`, `bigfiles lib` gives `lib/file`. Paths outside the canonical target stay absolute.
  - Unchanged: the scan still uses `${target:A}`, which keeps leading-dash protection for find; plain bigfiles keeps absolute paths for scripts.
  - Verified live: `dusage . 6`, `bigfiles . 5`, and `bigfiles lib 3` at 113 columns, with bars of 16, 3, 2, 2, and 1 cells.
  - New `test_usage_bars_and_relative_paths` in `scripts/test-functions.zsh` covers each of these with real files; it fails without the fix.
  - GUIDE.md describes the bars and paths.
- 2026-12-12 (phase 3 review): a subagent review of 3255f25 found the issue fixed with no blocking regressions. The full suite passed with 2,827 ok in a real Rex terminal and piped. Visual checks ran in fresh Rex windows with a clean environment, against the parent commit's output.
  - Confirmed: `<1%`, scaled bars, relative and absolute paths, and leading-dash targets (`-dash`, `./-dash`). Accepted: a typed `lib//` gives a `lib//file` label, and the `Bars` row shows for a single file.
- 2026-12-12 (PR #54): **Approved.** The small-share label matches the bar. In Rex, `bigfiles .` showed relative names and distinct bars.
