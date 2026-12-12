# ZSH-098: ports and path repeat identical entries without grouping or marking

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: readability; no incorrect data |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `ports`, `path` rich output |
| Evidence | Captured in a 113-column Rex pane |

## Summary

`ports` printed 95 socket rows, many of them identical. `SO_REUSEPORT` listeners, for example, produced eight identical `[udp] [UNCONN] [::] :41641` rows and eight identical rows for one process. `path` lists repeated PATH entries without marking them: `~/.local/bin` appeared three times and `/usr/local/bin` twice.

## Affected code and documentation

- `ports` in `lib/functions-system.zsh:358`, sorted without deduplication at `:474`.
- `path` in `lib/functions-system.zsh:683`.
- `init.zsh` does not set `typeset -U path`; PATH composition lives in the user's `~/.zshrc`.

## Trigger and reproduction

Run `ports` and `path` in a rich terminal on a host with reuse-port listeners and a duplicated PATH.

## Current behavior and impact

The useful rows are buried, and PATH duplicates, which slow command lookup and hide shadowing problems, go unnoticed.

## Root cause

Both renderers print one row per input record.

## Fix goal and expected behavior

`ports` collapses identical rows with a count (for example `×8`). `path` marks later duplicates, for example dimmed with `(duplicate of #1)`. Plain output stays faithful to the raw records.

## Implementation constraints

Keep `ports` filtering semantics and the root-only owner hint. `path` must preserve empty components, which are a documented behavior. Do not modify PATH.

## Acceptance criteria

- [ ] Identical socket rows render once with a count in rich mode.
- [ ] Duplicate PATH entries are visibly marked in rich mode.
- [ ] Plain output is unchanged.

## Validation plan

Add fixtures to `scripts/test-functions.zsh` with a stubbed `ss`, then run `zsh scripts/run-tests.zsh`.

## References

GUIDE.md *Function reference*, `ports` and `path`.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `ports` in a rich terminal: printed 8 identical `[udp] [UNCONN] [::] :41641 - pid=-` rows and 8 identical `[udp] [UNCONN] 0.0.0.0%wlo1 :48557 rex pid=43758` rows.
- Reproduced `path` in a rich terminal: listed `/home/nirmal/.local/bin` three times (#1, #5, #7) and `/usr/local/bin` twice (#6, #14) without marking duplicates.
- Confirmed `lib/functions-system.zsh:358, 474, 683`.
- Note for implementation: when collapsing duplicate rows in rich `ports`, keep the `Sockets:` summary accurate (e.g., total sockets and unique rows if they differ).

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 3): fixed. Rich `ports` collapses identical parsed rows in first-seen order with a `×N` count (`xN` in ASCII), reserving width for the count. `Sockets` reports the total and the distinct rows when they differ, for example `98 (64 distinct; repeats shown as ×N)`. Rich `path` dims a later repeat and marks it `(duplicate of #N)`, comparing raw entries so empty components still show as `.`. Plain output of both is unchanged, and PATH is never modified.
  - Verified live: `ports` collapsed 98 sockets into 64 rows; `path` marked repeated entries.
  - New `test_ports_and_path_duplicates` in `scripts/test-functions.zsh`; it fails without the fix.
  - GUIDE.md describes both.
- 2026-12-12 (phase 3 review): a subagent review of 3255f25 found the issue fixed with no blocking regressions. The full suite passed with 2,827 ok in a real Rex terminal and piped. Visual checks ran in fresh Rex windows with a clean environment, against the parent commit's output.
  - Confirmed: 99 sockets collapse to 65 rows; plain `ports` has the same line count as `ss -tulnp`. Duplicate notes fit at 80 and 60 columns. Accepted: an empty PATH entry and a literal `.`, or `/usr/bin` and `/usr/bin/`, count as different entries.
- 2026-12-12 (PR #54): **Approved.** The socket and PATH fixtures distinguish repeated entries in rich mode and preserve plain output.
