# ZSH-094: upkg --only and --skip completion offers managers that are not installed

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: completion noise; the commands reject or skip such managers later |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `upkg --only` and `--skip` completion |
| Evidence | Tab completion captured on a Fedora host with dnf, flatpak, nix, and npm |

## Summary

Manager-list completion offers every registry ID (`apt dnf pacman paru brew flatpak nix npm`) with the same `package manager` description, so it does not distinguish detected managers from absent ones.

## Affected code and documentation

- `_zsh_upkg_managers` in `66-compdefs.zsh:89-98`.
- `_ZSH_UPKG_MANAGERS` in `lib/upkg-registry.zsh:2`.
- GUIDE.md:367 (Tab never runs Nix or a package manager).

## Trigger and reproduction

Type `upkg --only ` and press Tab.

Observed: `flatpak  pacman  brew  paru  npm  nix  dnf  apt  -- package manager` on a host without apt, pacman, paru, or brew.

## Current behavior and impact

Users are steered toward managers that `upkg managers` would never list.

## Root cause

Completion reads only the static registry and adds no availability information.

## Fix goal and expected behavior

Detected and alternate managers are offered first, or are the only candidates, with descriptions that mark them (`active`, `available via --only`). Absent managers are hidden or described as not detected.

## Implementation constraints

Tab must stay cheap and must not launch package managers. Command presence checks that do not execute anything are acceptable. Keep the registry as the single source of IDs.

## Acceptance criteria

- [ ] On a host without apt, `upkg --only <Tab>` does not present apt as available.
- [ ] Completion runs no manager executable.

## Validation plan

Extend `scripts/test-completions.zsh` with PATH-stubbed managers, then run `zsh scripts/run-tests.zsh`.

## References

`upkg managers` output semantics.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal).

- Reproduced `upkg --only <Tab>` interactively: offered `flatpak  pacman  brew  paru  npm  nix  dnf  apt  -- package manager`, while `upkg managers` on this host detects only `dnf`, `flatpak`, `nix`, and `npm`.
- Confirmed `_zsh_upkg_managers` (`66-compdefs.zsh:89-98`) iterates `_ZSH_UPKG_MANAGERS` unconditionally without checking command presence.
- Note for implementation: mirror `upkg managers` active-vs-alternate rules (e.g., `pacman` as alternate when `paru` is present) using presence-only checks without executing any package manager.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 4): fixed. The new `_zsh_upkg_detect_reply` in `lib/upkg-registry.zsh` is the single presence-only detector, returning `id:active` or `id:alternate` in upkg's order using only `command -v`. `_upkg_detect_managers` builds its arrays from it.
  - Completion (`_zsh_upkg_managers` in `66-compdefs.zsh`) offers only detected managers, described as `active` or `available via --only`. When nothing is detected it shows `no supported package managers detected`.
  - Completion still loads neither the upkg domain nor the clock and runs no manager executable; the existing drift test passes.
  - Verified live: `upkg --only <Tab>` on this host offers `flatpak npm nix dnf -- active`.
  - `scripts/test-completions.zsh` now uses a fake PATH with paru, pacman, dnf, and npm, and an empty PATH; it fails without the fix.
  - GUIDE.md *Completion* is updated.
- 2026-12-12 (phase 4 review): a subagent review of dd2b9cb and a7c2cf9 found the issue fixed with no medium or high regressions. The full suite passed with 2,848 ok in a real Rex terminal and piped. Visual checks ran in a clean shell loading the review worktree.
  - Confirmed: only detected managers are offered for `--only`, `--skip=`, and `--only dnf,`, with alternates marked; stubs prove nothing executes. `_upkg_detect_managers` matches the previous implementation in 10 PATH combinations.
- 2026-12-12 (PR #54): **Approved.** Completion uses detected managers and does not run their executables.
