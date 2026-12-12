# ZSH-085: an alias or function named fzf blocks every picker

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P1: a common user customization disables every fzf workflow with a misleading diagnostic |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `_fzf_validate`, `_fzf_is_ready_cached`, `_fzf_initialize_zsh`, and so every picker (`zhelp`, `fbr`, `fkill`, `zi`, `ff --pick`, `ft --pick`, fzf widgets) |
| Evidence | Reproduced in a fresh interactive shell with fzf 0.75.0 |

## Summary

`40-fzf.zsh` resolves the fzf executable with `$(command -v fzf)`. For an alias, `command -v` prints the alias definition, and for a function it prints only the name. That text is then made absolute with `:A` and run as a program. The version check fails and fzf is recorded as blocked, so every picker refuses to start and reports an fzf version problem.

## Affected code and documentation

- `40-fzf.zsh:211` (`_fzf_validate`), `:265` (`_fzf_is_ready_cached`), and `:557` (`_fzf_initialize_zsh`).
- AGENTS.md *Edit Rules*, which keeps `command -v` for presence checks inside functions. Here it is used to resolve a path, not just to test presence.

## Trigger and reproduction

```zsh
zsh -ic 'alias fzf="fzf --height 40%"; _fzf_validate; echo rc=$? state=$_FZF_STATE found=$_FZF_FOUND path=$_FZF_CHECKED_PATH'
```

Observed: `rc=1 state=blocked found=version check failed path=/home/<user>/.config/zsh/alias fzf='fzf --height 40%'`. Defining `fzf() { command fzf "$@"; }` instead resolves the path to `$PWD/fzf`.

## Current behavior and impact

Users who alias or wrap fzf, which fzf's own documentation encourages for default flags, lose every picker. They then see `fzf 0.68.0 or newer is required (found: version check failed)` even though a supported binary is installed.

## Root cause

`command -v` reports how the shell would interpret a word, not where the executable lives. The startup path uses `$commands[fzf]` and works, but every later re-validation uses `command -v`.

## Fix goal and expected behavior

Resolve the executable path with a path-only lookup that ignores aliases and functions, such as `whence -p fzf`. Keep a mid-session PATH search, so stale hash entries and the tests' PATH-stubbed fakes keep working.

## Implementation constraints

Keep validation per executable path and cached. Preserve the missing-fzf diagnostic. `whence -p` performs a path search like `command -v`, so it fits the AGENTS.md rule against relying on a stale `$commands` hash. The same pattern at `40-fzf.zsh:624` (`zsh_path`) should be reviewed.

## Acceptance criteria

- [ ] With an alias or a function named `fzf`, every picker opens and `_FZF_CHECKED_PATH` is the real binary.
- [ ] A missing fzf still reports `missing`.
- [ ] A regression test defines both an alias and a function named `fzf` before validation.

## Validation plan

Extend `scripts/test-init.zsh` or the fzf suites with alias and function fixtures, then run `zsh scripts/run-tests.zsh`.

## References

zsh manual, `whence -p` and `command -v`.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal).

- Reproduced both fixtures in fresh interactive shells:
  - `alias fzf="fzf --height 40%"` produced `rc=1 state=blocked found=version check failed path=/home/nirmal/.config/zsh/alias fzf='fzf --height 40%'`.
  - `fzf() { command fzf "$@"; }` produced `rc=1 state=blocked found=version check failed path=/home/nirmal/.config/zsh/fzf`.
- Confirmed all cited call sites in `40-fzf.zsh:211`, `:265`, `:557`, and the analogous `zsh_path=$(command -v zsh 2>/dev/null)` at `:624`. Using `whence -p` preserves PATH lookup semantics while ignoring aliases and functions.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 1): fixed. `40-fzf.zsh` resolves fzf (lines 211, 265, 557) and the validation zsh (line 624) with `builtin whence -p`, a PATH search that ignores aliases and functions. New `test_fzf_wrapper_names` in `scripts/test-init.zsh` covers an alias, a function, and a missing binary behind an alias. Before the fix it reports `alias=1,1 function=1 missing=1,version check failed`; after, `alias=0,0 function=0 missing=1,missing`. GUIDE.md *Zoxide and fzf* notes that wrappers are ignored during resolution.
- 2026-12-12 (phase 1 review): a subagent reviewed `3384101` in live shells with an alias, a function, and a missing binary, and found the issue fixed with no regressions. `whence -p` and `command -v` agree on stale hashes, explicit `hash` entries, relative PATH entries, and missing binaries; only aliases and functions now differ, as intended. Follow-ups in the phase 1 review commit:
  - zdoctor (`lib/functions-system.zsh`) no longer counts an fzf alias as the binary. Before, it reported `fzf version is unparseable` instead of `required tool missing: fzf`. Covered by `test_fzf_wrapper_is_not_the_binary` in `scripts/test-doctor.zsh`.
  - `test_fzf_wrapper_names` now also covers a `zsh` alias during integration validation (line 624). Without the fix it fails.
  - GUIDE.md now says a wrapper's flags do not reach the pickers, and points to `ZSH_FZF_EXTRA_OPTS`.
- 2026-12-12 (PR #54): **Approved.** With an fzf alias, validation resolved `/usr/bin/fzf` and both `fbr` and `zhelp` opened. The fixtures also cover functions and a missing binary.
