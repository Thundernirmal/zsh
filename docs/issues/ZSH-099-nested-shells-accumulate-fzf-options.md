# ZSH-099: nested shells pile up copies of the managed fzf options

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: stale presentation overrides current settings and fixes in every nested shell, and the environment grows on each nesting; pickers still open |
| Audit date | 2026-12-12 |
| Audited baseline | `d8e0e10` on `docs/terminal-review-issues` (the behavior predates this branch) |
| Affected surface | Every fzf picker and widget, and `zi`, in a shell started from another configured shell (`exec zsh`, `zsh`, tmux panes, editor terminals) |
| Evidence | Reproduced in a fresh Rex tab with fzf 0.75.0; found while verifying ZSH-086 |

## Summary

`40-fzf.zsh` and `30-zoxide.zsh` record the existing `FZF_*_OPTS` and `_ZO_FZF_OPTS` values when a shell starts, treating them as the user's own options, and then export the managed options with those values appended. Both are exported, so a nested shell inherits the parent's full managed value and records all of it as user options. Each nesting level adds another full copy. Because fzf honours the last occurrence of an option, the oldest copy wins: in a nested shell, presentation from an earlier configuration overrides the current one.

## Affected code and documentation

- `40-fzf.zsh:18-27`: the one-time capture of `FZF_DEFAULT_OPTS`, `FZF_CTRL_T_OPTS`, `FZF_CTRL_R_OPTS`, `FZF_ALT_C_OPTS`, and the three completion variables, guarded by the unexported `_FZF_USER_OPTS_CAPTURED`.
- `40-fzf.zsh` `_fzf_export_config`: appends `_FZF_INHERITED_*` after the managed layer.
- `30-zoxide.zsh:2-5`: the capture of `_ZO_FZF_OPTS` into `_ZSH_ZOXIDE_INHERITED_FZF_OPTS`. `_zsh_zoxide_refresh_fzf_opts` appends it after the managed layer.
- GUIDE.md *Zoxide and fzf* (the paragraph on how inherited options are captured once and appended after managed presentation).

## Trigger and reproduction

1. Open a new terminal tab whose environment has no fzf variables (a fresh Rex tab).
2. Run `echo ${#FZF_DEFAULT_OPTS} ${#_ZO_FZF_OPTS}`. Observed: `822 1295`.
3. Run `exec zsh`, then repeat step 2. Observed: `1645 3488`.
4. Run `exec zsh` again. Observed: `2468 6467`.

In the long-lived review pane, after about eight `exec zsh` runs, `_ZO_FZF_OPTS` was 33,663 characters. It held eight `--preview=` options, and the last was the `zi` preview from before ZSH-086, so the ZSH-086 fix did not show there.

## Current behavior and impact

- A nested shell shows picker presentation from whichever configuration first exported the variables: theme, glyphs, layout, preview width, footers, and bindings. Changing `ztheme`, `ZSH_FZF_LAYOUT`, or upgrading the repository has no visible effect in nested shells until a fresh terminal is opened.
- The exported values grow linearly with nesting depth, and every child process inherits them.
- tmux makes this common: its server keeps the environment of the shell that started it, so every new pane is a nested shell.

## Root cause

The capture assumes any value present at startup came from the user. The managed value this configuration exports is indistinguishable from a user value in the child, and the capture guard is not exported, so each child recaptures.

## Fix goal and expected behavior

- A shell started from a configured shell records only the user's own options, not the parent's managed layer. Option lengths stay constant across any number of `exec zsh` runs.
- User options set before the first shell (in `~/.zshrc` before `init.zsh`, or in the parent environment) are still appended after the managed layer, as GUIDE.md documents.
- User options appended to an inherited managed value in a parent shell (`export FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS --foo"`) still reach the child.
- `NO_COLOR` and `ZSH_FZF_EXTRA_OPTS` keep their positions.

## Implementation constraints

- Keep the startup path pure Zsh: no subprocesses or hashing tools.
- Keep the exported environment small: adding a full second copy of each managed value is not acceptable.
- Preserve the capture-once semantics within one shell (re-sourcing modules must not recapture).
- Update GUIDE.md where it describes inherited options.

## Acceptance criteria

- [ ] Option lengths are identical in a first shell and in shells nested one and two levels deep.
- [ ] A user option exported before the first shell appears once, after the managed layer, at every nesting level.
- [ ] A user option appended in a parent shell after startup reaches the child once.
- [ ] A regression test in `scripts/test-init.zsh` starts nested shells and asserts the lengths and option order.

## Validation plan

Add the nested-shell regression above and run `zsh scripts/run-tests.zsh`. Check live in a fresh Rex tab that repeated `exec zsh` keeps both lengths constant and that `zi` shows the current preview. A subagent reviews the phase.

## References

- ZSH-086 (its fix was hidden by this defect in nested shells).
- fzf(1): later options override earlier ones.

## Work log

- 2026-12-12: found while verifying ZSH-086 in phase 2; queued for phase 3.
- 2026-12-12 (phase 3): fixed.
  - New helpers in `25-theme.zsh`: `_zsh_theme_fzf_export_layered` builds and exports a managed variable, then records an exported `_ZSH_FZF_MARK_<NAME>` marker. The marker holds the total length, the user part's offset and length, and 16-character head and tail guards. `_zsh_theme_fzf_user_opts_reply` recovers the user part from an inherited value that still matches its marker, plus anything appended since; any other value is taken whole, as before.
  - `40-fzf.zsh` captures the seven `FZF_*_OPTS` through the helper and exports all of them through the layered exporter. The rollback list includes the markers.
  - `30-zoxide.zsh` captures `_ZO_FZF_OPTS` the same way. Before 40-fzf has captured, it reads the user part of `FZF_DEFAULT_OPTS` through the helper rather than the raw value, which was a second way copies piled up.
  - Verified live in fresh Rex tabs: lengths stay 822, 769, and 1,295 across repeated `exec zsh`. An option appended in a parent shell reaches the child once (+9) and stays once on further nesting.
  - New `test_fzf_nested_shell_options` in `scripts/test-init.zsh` runs three nested shells with user options. It checks equal lengths, each user option appearing once after the managed layer, and a parent-appended option arriving once. Without the fix the nested lengths double (837 to 1,660).
  - GUIDE.md *Zoxide and fzf* describes the marker.
- 2026-12-12 (phase 3 review): a subagent review of 3255f25 found the issue fixed with no blocking regressions. The full suite passed with 2,827 ok in a real Rex terminal and piped. Visual checks ran in fresh Rex windows with a clean environment, against the parent commit's output.
  - Confirmed: lengths stay constant across `exec zsh` and nested `zsh`. User, appended, and overwritten options each appear once. `ZSH_FZF_EXTRA_OPTS` changes replace rather than stack, `NO_COLOR` adds its options once, re-sourcing changes nothing, and pickers render in nested shells.
  - Follow-up: `ztheme`'s rollback list (`state_names`) now saves and restores the eight `_ZSH_FZF_MARK_*` markers, so a failed refresh cannot leave a value with a mismatched marker. `test_custom_theme_atomicity` covers this and fails without the fix.
  - Follow-up: GUIDE.md notes that a `~/.zshrc` line appending to the inherited value still adds one copy per nesting level; set such options idempotently or via `ZSH_FZF_EXTRA_OPTS`.
  - Accepted: a corrupt oversized marker number prints a zsh truncation warning, and a locale change between parent and child takes the whole value once.
- 2026-12-12 (PR #54): **Approved.** Nested shell tests cover stable option lengths, user flags and appended options.
