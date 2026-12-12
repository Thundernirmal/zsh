# ZSH-084: the test runner fails when run from a terminal

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P1: the required verification command fails locally and stops every later suite |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `scripts/run-tests.zsh`, `scripts/test-functions.zsh` |
| Evidence | Run in a Rex terminal pane (`TERM=xterm-rex`, zsh 5.9.2) and again with stdout piped |

## Summary

`zsh scripts/run-tests.zsh` exits 1 when stdout is a terminal, which is how a contributor normally runs it. The assertion `_ui_color_reply matches _ui_color in plain mode` compares a value computed with stdout on the terminal against a command substitution, whose stdout is always a pipe. CI has no terminal, so it passes there. Because the runner stops at the first failure, no suite after `test-functions.zsh` runs locally.

## Affected code and documentation

- `scripts/test-functions.zsh:717`, the Q3 block added in `df878a6`.
- `_ui_is_rich_terminal`, `_ui_color_reply`, and `_ui_color` in `55-ui-helpers.zsh:53-100`.
- AGENTS.md *Verification*, which requires this runner after every edit.

## Trigger and reproduction

```zsh
cd ~/.config/zsh
zsh scripts/run-tests.zsh            # in an interactive terminal of 60+ columns with a UTF-8 locale
zsh scripts/run-tests.zsh | cat      # the same suite with stdout piped
```

Observed: the first command prints `not ok: _ui_color_reply matches _ui_color in plain mode`, with `expected:` and `actual:` lines that look identical (one holds an invisible SGR sequence), and exits 1. The second command passes all 2760 checks and exits 0.

## Current behavior and impact

Contributors who follow the verification contract see a red run on a clean `master` and lose coverage for every later suite. The failure message looks like an empty-versus-empty comparison, which is hard to diagnose.

## Root cause

`_ui_color_reply accent` runs in the test shell, where `[[ -t 1 ]]` is true, so REPLY gets an escape sequence. `$(_ui_color accent)` runs with stdout on a pipe, so `_ui_is_rich_terminal` returns false and it prints nothing. The test assumes plain mode but never forces it.

## Fix goal and expected behavior

The Q3 assertions compare the reply and printing forms under the same, explicit output mode, so the result does not depend on whether stdout is a terminal.

## Implementation constraints

Keep the coverage: plain mode, `NO_COLOR`, and ASCII glyph equivalence of `_ui_panel_prefix_reply` and `_ui_color_reply`. Do not weaken `_ui_is_rich_terminal`. Changes are confined to tests.

## Acceptance criteria

- [ ] `zsh scripts/run-tests.zsh` passes when stdout is a terminal and when it is piped.
- [ ] The Q3 block forces its mode, for example by stubbing `_ui_is_rich_terminal` or redirecting both forms identically.
- [ ] A rich-mode comparison exists that captures both forms the same way.

## Validation plan

Run `zsh scripts/test-functions.zsh` in a real terminal and piped, then run `zsh scripts/run-tests.zsh` both ways.

## References

`df878a6` (perf(ui): optimize rich rendering and fix audited UX issues).

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `zsh scripts/test-functions.zsh` directly in a Rex terminal pane: exited `1` at `not ok: _ui_color_reply matches _ui_color in plain mode` with visually empty `expected:` and `actual:` lines, while `zsh scripts/test-functions.zsh | tail -n 5` exited `0`.
- Confirmed root cause and an additional nuance: earlier tests in `scripts/test-functions.zsh:297` leave `functions[_ui_plain_mode]='return 0'` stubbed, which is why `_ui_panel_prefix_reply` (line 711, checks `_ui_plain_mode`) passes while `_ui_color_reply` (line 716, calls `_ui_is_rich_terminal` directly) still observes `[[ -t 1 ]]` as true. Both helpers should be tested under explicit, consistent rich and plain stubs.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 1): fixed. The Q3 block in `scripts/test-functions.zsh` now stubs `_ui_plain_mode` and `_ui_is_rich_terminal` explicitly for a plain pass and a rich pass, compares each reply form with its printing form under the same mode, and restores the previous stubs. New rich-mode assertions check that the panel gutter and SGR are emitted. Verified: `zsh scripts/test-functions.zsh` exits 0 in a real Rex terminal and when piped (362 checks); the full runner passes in a real terminal (2769 checks).
- 2026-12-12 (phase 1 review): a subagent reviewed commit `3384101` from a detached worktree and found the issue fixed with no regressions. The suite passes in a real Rex terminal (exit 0, 2769 checks) and when piped. The old test still fails in that terminal. A deliberately broken `_ui_color` is caught by the rich pass. Remaining limit, older than this fix: `$(...)` strips trailing newlines, so the comparison cannot tell `print -r` from `print -nr`.
- 2026-12-12 (PR #54): **Approved.** The runner exercises both output modes and compares the rich variants under the same conditions.
