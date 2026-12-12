# ZSH-092: the upkg dashboard shows Nix as a plain ASCII table and says "1 updates"

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: inconsistent rich output; results are correct |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `upkg` outdated and plan dashboard, Nix section and summary |
| Evidence | Live read-only `upkg --parallel` and `upkg --only nix` in a 113-column Rex pane |

## Summary

In the rich dashboard, the Nix section always renders npkg's plain-mode table, with `-------` underlines and no colour or gutter, while standalone `npkg outdated` has a rich table. The summary badge also reads `[1 updates]` for a count of one.

## Affected code and documentation

- `_upkg_run_outdated_nix` in `lib/functions-upkg-backends.zsh:843`, which runs `npkg outdated >"$capture_dir/stdout"`.
- The npkg plain and rich branches in `lib/functions-nix.zsh:928` and `:1000-1020`.
- The summary badge in `lib/functions-upkg.zsh:620`.

## Trigger and reproduction

Run `upkg --only nix` in a rich terminal; it is read-only.

Observed: a `Package / Installed / Available / Status` header with `-------` rules under the Nix section, then `󰍹 Summary [3 ok] [1 updates]` in the multi-manager run.

## Current behavior and impact

The one table in the dashboard looks like a different tool, and the badge is ungrammatical.

## Root cause

Redirecting npkg's stdout to a file makes `_ui_plain_mode` true inside npkg, so it chooses its plain renderer. The badge interpolates the count without pluralizing.

## Fix goal and expected behavior

The Nix section matches the dashboard's rich style when upkg itself is rich, and the badge pluralizes (`1 update`, `2 updates`). Plain and piped upkg output stays plain.

## Implementation constraints

Keep the stdout and stderr separation and the result globals that `_upkg_run_outdated_nix` reads, as well as `--parallel` capture. One option is to pass the caller's output mode explicitly to npkg instead of inferring it from the redirected stdout. Do not change the documented `change available` semantics (GUIDE.md:911-916).

## Acceptance criteria

- [ ] `upkg --only nix` in a rich terminal shows the rich Nix table, sequentially and with `--parallel`.
- [ ] `upkg --only nix | cat` still shows the plain table.
- [ ] Summary badges read `1 update` and `N updates`.

## Validation plan

Update `scripts/test-upkg.zsh` rich-mode fixtures and the parallel tests, then run `zsh scripts/run-tests.zsh`.

## References

GUIDE.md *Nix profile manager: npkg*.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `upkg --only nix` in a rich terminal: the Nix section printed `npkg outdated`'s plain ASCII table (`-------` underlines, no gutter/badges) because `_upkg_run_outdated_nix` (`lib/functions-upkg-backends.zsh:843`) redirects stdout to `"$capture_dir/stdout"`, and the summary printed `󰍹 Summary [0 ok] [1 updates]`.
- Note for implementation: `lib/functions-upkg.zsh:623` (`_ui_badge "${status_counts[matches]} matches" info`) has the same singular/plural issue (`1 matches`) and should be pluralized alongside `updates`.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 4): fixed.
  - `_ui_is_rich_terminal` accepts a dynamically scoped `_UI_FORCE_RICH` in place of the TTY check only; TERM, NO_COLOR, UTF-8, and width checks still apply.
  - When upkg itself is rich (`_UPKG_THEME_MODE`), `_upkg_run_outdated_nix` runs `npkg outdated` in an anonymous function with local `_UI_FORCE_RICH=1 _NPKG_OUTDATED_EMBEDDED=1`. Its stdout and stderr captures and result globals are unchanged.
  - Embedded, npkg replaces its standalone title and `Command` row with a `Checked: N package(s)` row under upkg's Nix section heading.
  - The summary badges pluralize: `1 update`/`N updates` and `1 match`/`N matches`.
  - Plain and piped upkg keep the plain table. `change available` semantics are unchanged.
  - Verified live: `upkg --only nix` and `upkg --parallel --only nix,npm` both show the rich table and `[1 update]`.
  - New tests in `scripts/test-upkg.zsh` check that the rich bridge renders the table without `-------` or the standalone title, that the plain bridge keeps `-------`, and the `[1 update]` badge. They fail without the fix.
  - GUIDE.md documents the embedded table.
- 2026-12-12 (phase 4 review): a subagent review of dd2b9cb and a7c2cf9 found the issue fixed with no medium or high regressions. The full suite passed with 2,848 ok in a real Rex terminal and piped. Visual checks ran in a clean shell loading the review worktree.
  - Confirmed: rich tables in sequential and `--parallel` runs, the plain piped table, standalone `npkg outdated` unchanged, plural badges for 0, 1, 2, 10, and 11, and `_UI_FORCE_RICH` neither exported nor left set after the call.
  - Follow-up: embedded, npkg drops its unprefixed `Checking N package(s) for changes...` line, which repeated the `Checked` row under the section heading.
- 2026-12-12 (PR #54): **Approved.** The Nix fixtures cover rich and piped dashboards, parallel capture and singular counts.
