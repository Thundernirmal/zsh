# ZSH-093: upkg search cuts descriptions and versions in the middle

| Field | Value |
| --- | --- |
| Status | Open (Verified) |
| Priority | P2: readability of search results |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `upkg search` rich table |
| Evidence | Live read-only `upkg search ripgrep --parallel` in a 113-column Rex pane |

## Summary

Search cells use middle truncation (`head...tail`). That suits paths but mangles prose descriptions and version strings, and the version column is too narrow for common Nix versions.

## Affected code and documentation

- `_upkg_search_cell_reply` in `lib/functions-upkg.zsh:1015-1022` (`_ui_truncate_marker_reply`).
- Column widths in `_upkg_format_search_rows`, `lib/functions-upkg.zsh:1068-1088`.

## Trigger and reproduction

Run `upkg search ripgrep` at 113 columns.

Observed rows:

```text
│ nix       bat-extras.batgrep             2024.0...5-02-22 Quickly search throug...t files using ripgrep
│ nix       yaziPlugins.yafg               0-unst...6-10-05 Fuzzy find and grep p...ipgrep and fzf search
```

## Current behavior and impact

Descriptions lose their middle words, and versions such as `2024.05.02-22` or `0-unstable-2026-10-05` become unrecognisable.

## Root cause

One truncation style is used for every column.

## Fix goal and expected behavior

Descriptions truncate at the end, preferably at a word boundary. Versions get enough width for date-style versions, or truncate so the leading part stays readable. Package names keep a style that preserves distinguishing suffixes.

## Implementation constraints

Keep cell-width correctness for wide and combining characters and the safe-text sanitization. Plain output stays tab-separated and untruncated.

## Acceptance criteria

- [ ] At 100+ columns, descriptions end with `...` rather than containing one mid-text.
- [ ] `0-unstable-2026-10-05` and `2024.05.02-22` versions are either shown whole or truncated at the end.
- [ ] Existing CJK truncation tests still pass.

## Validation plan

Update search formatting cases in `scripts/test-upkg.zsh`, then run `zsh scripts/run-tests.zsh`.

## References

GUIDE.md *Package manager: upkg*, search paragraph.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `upkg search ripgrep --only nix` at 113 columns: versions and descriptions are middle-truncated (`2024.0...5-02-22`, `0-unst...6-10-05`, `Quickly search throug...t files using ripgrep`, `Fuzzy find and grep p...ipgrep and fzf search`).
- Confirmed `_upkg_search_cell_reply` (`lib/functions-upkg.zsh:1015-1022`) and column widths (`:1068-1088`).
- Clarifications correcting two details in the report:
  1. `bat-extras.batgrep`'s untruncated version in plain output is `2024.08.24-unstable-2025-02-22` (30 chars), not `2024.05.02-22` (13 chars, which fits within 16 cells) — the middle truncation itself obscured the version string.
  2. Plain `upkg search` output (`lib/functions-upkg.zsh:1057-1066`) is fixed-width space-padded columns (`printf '%-8s %-36s %-18s %s\n'`), not tab-separated; only the internal `rows` array uses tabs. Plain output should stay space-padded and untruncated.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
