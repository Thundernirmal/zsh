# ZSH-101: scripts/test-theme.zsh fails in a real configured terminal

| Field | Value |
| --- | --- |
| Status | Reviewed |
| Priority | P1: the required verification runner `zsh scripts/run-tests.zsh` fails locally in a normal configured terminal and stops every later suite |
| Audit date | 2026-12-12 |
| Audited baseline | `83f79f4` on `docs/terminal-review-issues` (PR #54) |
| Affected surface | `scripts/test-theme.zsh`, `scripts/run-tests.zsh` |
| Evidence | Reproduced in a fresh Rex terminal session at 113×38 and at 80×38 after sourcing `init.zsh` |

## Summary

Two new tests added in PR #54 make `scripts/test-theme.zsh` (and therefore `zsh scripts/run-tests.zsh`) fail when run from a real configured terminal:

1. `test_picker_width_fitting` fails in any terminal whose width is not 80 columns because setting `COLUMNS=0` inside `run_theme_case` refreshes `COLUMNS` from the controlling TTY via `TIOCGWINSZ`.
2. `test_custom_theme_atomicity` fails whenever the caller's shell has already sourced `init.zsh` (even at 80 columns) because `scripts/test-theme.zsh` unsets `FZF_*_OPTS` but does not unset the newly exported `_ZSH_FZF_MARK_*` variables.

## Affected code and documentation

- [`scripts/test-theme.zsh`](../../scripts/test-theme.zsh):
  - lines 6–7 and line 34 (`run_theme_case`): unsets `FZF_*_OPTS` without unsetting `_ZSH_FZF_MARK_*` (and `_ZO_FZF_OPTS`).
  - line 39 (`run_theme_case`): invokes `"$zsh_bin" -dfc "$command_text"` with the caller's controlling TTY still attached.
  - lines 308–340 (`test_picker_width_fitting`): tests `compact:0:1` by setting `COLUMNS=0` and expecting the 80-column fallback width (`71`).
  - lines 453–474 (`test_custom_theme_atomicity`): asserts `${+_ZSH_FZF_MARK_FZF_CTRL_T_OPTS}` is `0` after a failed refresh rollback.
- [`scripts/run-tests.zsh`](../../scripts/run-tests.zsh): runs `zsh ./scripts/test-theme.zsh` at line 42 under `ERR_EXIT`, stopping all remaining suites on failure.

## Trigger and reproduction

### Case 1: non-80-column terminal (e.g., Rex at 113 columns)

```zsh
cd ~/.config/zsh
tput cols                  # 113
zsh scripts/test-theme.zsh
```

Observed:

```text
not ok: list width follows COLUMNS, layout padding, and the preview split
expected: 71 55 90 44 51 104 45 56 20
actual:   51 55 90 44 51 104 45 56 20
```

Exit status is `1`. The same failure occurs in `zsh scripts/run-tests.zsh` (stopping at `test-theme.zsh`) and even when piping stdout while the controlling TTY remains attached.

### Case 2: configured shell at 80 columns

```zsh
cd ~/.config/zsh
source "$HOME/.config/zsh/init.zsh"
stty cols 80
zsh scripts/test-theme.zsh
```

Observed:

```text
not ok: failed custom switch restores palette, options, markers, presence, and signatures
expected: failure=1 active=111111 opts=original mark=old-mark,0 ctrl-t=0 signature=old count=1 ui=custom
actual:   failure=1 active=111111 opts=original mark=old-mark,1 ctrl-t=0 signature=old count=1 ui=custom
```

Exit status is `1`.

## Current behavior and impact

Contributors running the required verification command (`zsh scripts/run-tests.zsh`) from an ordinary interactive shell with this configuration loaded hit a failure in `scripts/test-theme.zsh` before `test-functions.zsh` and all subsequent suites can run. The failures only stay hidden when run detached from a TTY in a clean environment (such as CI) or in an unconfigured 80-column terminal.

## Root cause

1. In Zsh, `COLUMNS` is a special parameter tied to the terminal size. Assigning `COLUMNS=0` while a controlling TTY is reachable causes Zsh to query `TIOCGWINSZ` and overwrite `COLUMNS` with the real terminal width (`113`) rather than keeping `0`. `_zsh_theme_fzf_list_width_reply 1` then computes the 113-column split width (`51`) instead of falling back to 80 columns (`71`). Even redirecting stdin (`</dev/null`) does not prevent Zsh from querying the TTY while stderr or `/dev/tty` is attached.
2. PR #54 introduced eight exported `_ZSH_FZF_MARK_*` environment variables (`_ZSH_FZF_MARK_FZF_DEFAULT_OPTS`, `_ZSH_FZF_MARK_FZF_CTRL_T_OPTS`, `_ZSH_FZF_MARK_FZF_ALT_C_OPTS`, `_ZSH_FZF_MARK_FZF_CTRL_R_OPTS`, `_ZSH_FZF_MARK_FZF_COMPLETION_OPTS`, `_ZSH_FZF_MARK_FZF_COMPLETION_PATH_OPTS`, `_ZSH_FZF_MARK_FZF_COMPLETION_DIR_OPTS`, `_ZSH_FZF_MARK__ZO_FZF_OPTS`) and extended `test_custom_theme_atomicity` to assert rollback of `_ZSH_FZF_MARK_FZF_CTRL_T_OPTS` presence (`0`). Because `scripts/test-theme.zsh` only unsets `FZF_*_OPTS`, an interactive shell that already sourced `init.zsh` leaks `_ZSH_FZF_MARK_FZF_CTRL_T_OPTS` into the fixture, so rollback restores it to present (`1`).

## Fix goal and expected behavior

- `scripts/test-theme.zsh` and `zsh scripts/run-tests.zsh` pass identically in a non-80-column terminal, an 80-column terminal, a shell that has already sourced `init.zsh`, and a piped/non-TTY environment.
- `test_picker_width_fitting` genuinely tests `_zsh_theme_fzf_list_width_reply`'s `COLUMNS=0` / unset fallback without depending on the caller's TTY dimensions.
- `scripts/test-theme.zsh` isolates itself from inherited `_ZSH_FZF_MARK_*` (and `_ZO_FZF_OPTS`) variables just as it isolates `FZF_*_OPTS`.

## Implementation constraints

- Keep changes confined to test isolation/fixtures unless a real runtime defect is found; do not weaken `_zsh_theme_fzf_list_width_reply` or `ztheme` rollback assertions.
- Preserve portability (do not require non-standard tools beyond what `scripts/run-tests.zsh` already uses, e.g., unset `COLUMNS` / non-special local `COLUMNS=0` inside a function or detach from `/dev/tty` for the `COLUMNS=0` case).

## Acceptance criteria

- [ ] `zsh scripts/test-theme.zsh` passes in a real terminal at 113 columns (and other non-80 widths) both with and without `init.zsh` sourced in the parent shell.
- [ ] `zsh scripts/test-theme.zsh` passes when `_ZSH_FZF_MARK_FZF_CTRL_T_OPTS` and all other `_ZSH_FZF_MARK_*` variables are exported in the caller's environment.
- [ ] `test_picker_width_fitting` still verifies the non-positive/unset `COLUMNS` fallback to 80 columns (`71`).
- [ ] `zsh scripts/run-tests.zsh` exits 0 in a real configured 113-column terminal and when piped.

## Validation plan

Run `zsh scripts/test-theme.zsh` and `zsh scripts/run-tests.zsh` directly inside a real Rex terminal at 113 columns after sourcing `init.zsh`, at 80 columns after sourcing `init.zsh`, and piped without a TTY.

## References

- [ZSH-084](ZSH-084-tty-dependent-test-failure.md) (previous TTY-dependent test failure)
- [ZSH-087](ZSH-087-fbr-column-overflow.md) and [ZSH-089](ZSH-089-picker-footer-truncation.md) (`test_picker_width_fitting` added in `dd091f1`)
- [ZSH-099](ZSH-099-nested-shells-accumulate-fzf-options.md) (exported `_ZSH_FZF_MARK_*` markers and rollback test added in `dd2b9cb`)

## Work log

- 2026-12-12 (phase 5): fixed in `scripts/test-theme.zsh` only; runtime code is unchanged.
  - The suite and each `run_theme_case` fixture now unset `_ZO_FZF_OPTS` and every `_ZSH_FZF_MARK_*` (`unset -m`), as they already did for `FZF_*_OPTS`, so markers a configured parent shell exports no longer leak into the rollback fixture.
  - `test_picker_width_fitting` runs its width cases under `local -h COLUMNS`, a hidden-special local that zsh does not refresh from `TIOCGWINSZ`. `COLUMNS=0` therefore still exercises the 80-column fallback (`71`) with a terminal attached; verified in a real terminal at 113 columns, where the special `COLUMNS=0` reads back as 113.
  - Reproduced both cases first in a new Rex session (`pr54-regressions`), in a configured shell with all eight markers exported: `actual: 51 …` at 113 columns and `mark=old-mark,1` at 80 columns.
  - After the fix, `zsh scripts/test-theme.zsh` passes at 113 and 80 columns in that configured shell and piped. `zsh scripts/run-tests.zsh` exits 0 with 2,856 ok at 113 columns, both with stdout on the terminal and through `tee`.
- 2026-12-12 (phase 5 review): a subagent review of 593c2bf in its own new Rex session found the issue fixed with no regressions. Full suite exit 0 in the configured shell at 113 and 80 columns with stdout on the terminal, and piped.
  - Confirmed: the hidden local is `scalar-local-hide` and the width helper sees `0` through dynamic scope; `test-theme` passes at 64, 80, 113, and 200 columns with markers exported and in a clean 113-column PTY; no other suite depends on the caller's markers or width. Accepted: the unset-`COLUMNS` case is not asserted separately; it takes the same code path as `0`.
