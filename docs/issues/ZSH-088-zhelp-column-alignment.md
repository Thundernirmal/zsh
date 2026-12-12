# ZSH-088: zhelp names of eight or more characters misalign the columns

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: visible rendering defect in the main discovery picker |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `zhelp` picker |
| Evidence | Captured in an 80-column Rex pane with fzf 0.75.0 |

## Summary

zhelp rows join id, category, and summary with tabs, and fzf expands tabs to its default 8-column tab stop. Any id of 8 or more characters pushes its category and summary one tab stop right, so the columns stop lining up.

## Affected code and documentation

- `lib/help-catalogue.zsh:243` (row construction) and `:250-259` (fzf arguments, with no `--tabstop` and no padding).
- Ids affected at this baseline: `bigfiles`, `gitcount`, `fanprofile`, `cgm-status`, `cgm-check`, `upkg-plan`, `npkg-remove`.

## Trigger and reproduction

Run `zhelp` and type `upkg`.

Observed:

```text
󰘳 upkg-plan       Packages        Inventory available updates
│ upkg    Packages        Check, search, upgrade, and clean detected
│ ↳managers
```

## Current behavior and impact

The table loses its column structure wherever long ids appear, which makes scanning categories harder.

## Root cause

The display columns rely on tab expansion instead of explicit padding.

## Fix goal and expected behavior

Id and category columns align for every catalogue entry, using a width computed from the longest visible id.

## Implementation constraints

Keep the usage, example, and status fields hidden and addressable (`--with-nth`, `--nth`, `--accept-nth=5`, preview `{4} {5} {6}`). Searching must still match names and summaries. Coordinate with the zsh-web extractor only if the registration format changes; the row format itself is not extracted.

## Acceptance criteria

- [ ] In an 80-column picker, `upkg-plan`, `upkg`, `bigfiles`, and `..` rows all start their category in the same column.
- [ ] Accepting a row still inserts the example.
- [ ] A test covers alignment for an id of 8 or more characters.

## Validation plan

Add an assertion in `scripts/test-help.zsh` or a PTY check, then run `zsh scripts/run-tests.zsh`.

## References

Related: ZSH-087.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 80×24 and 113×38).

- Reproduced `zhelp` filtered to `upkg` at both 80 and 113 columns: `upkg-plan` shifts `Packages` one 8-column tab stop right compared to `upkg`.
- Confirmed `lib/help-catalogue.zsh:243, 250-259` and the exact 8+-character id list in `lib/command-registry.zsh`.
- Note for implementation: category names also cross the 8-column tab stop (`Git`/`Meta`/`Files`/`Search`/`System` at 3–6 chars vs `Packages`/`Security`/`Navigation` at 8–10 chars), so both the id and category columns should be explicitly padded to keep summaries aligned across categories.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 2): fixed. `_zsh_help_palette` (`lib/help-catalogue.zsh`) builds one visible field: the id padded to the longest id, the category padded to the longest category, then the summary, separated by two spaces. Usage, example, and status stay in fields 4–6 for the preview and `--accept-nth=5`. `--freeze-left` and the multi-field `--with-nth` are gone. Search coverage is unchanged: the old `--nth=1,2,3,4` never reached usage, because fzf applies `--nth` to the `--with-nth` output. Checked with `fzf --filter`. New test in `scripts/test-help.zsh` asserts that every row's summary starts in the same column; it fails without the fix. Verified live in Rex (Git, Navigation, Search, and Packages rows align).
- 2026-12-12 (phase 2 review): a subagent reviewed `dd091f1` from a detached worktree, in fresh Rex windows that loaded the worktree's config at 113, 100, 80, 64, 50, 40, and 36 columns. The suite passed in a real terminal (exit 0, 2786 checks) and when piped. Verdict: fixed. At 113 columns `upkg-plan`, `npkg-remove`, `fkill`, `..`, and `croot` rows align. The preview shows the usage line, and Enter queues the example without running it.
- 2026-12-12 (PR #54): **Approved.** The palette aligns the category after short and long command names and retains the example field.
