# ZSH-091: ff lists files inside .git by default

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: noisy results; no data risk |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `ff`, `ff --pick` |
| Evidence | Captured in a Rex pane with fd installed |

## Summary

`ff` includes hidden entries by default, which is documented. With the fd backend this also walks the repository's `.git` directory, because fd treats `.git` as an ordinary hidden directory once `--hidden` is set. Git internals then outrank real files.

## Affected code and documentation

- `ff` in `lib/functions-files.zsh:509-516` (fd arguments) and `:525-534` (find fallback).
- GUIDE.md:579 and Gotcha 5 (`ff` includes hidden entries by design).

## Trigger and reproduction

In this repository, run `ff --pick fzf`.

Observed, with the first two results from `.git`:

```text
./.git/logs/refs/heads/codex/fix-zdoctor-blocked-fzf
./.git/logs/refs/remotes/origin/codex/fix-zdoctor-··
./40-fzf.zsh
./scripts/test-fzf-pty.py
```

## Current behavior and impact

Name searches in any Git work tree return reflog, ref, and object paths. These are rarely what a user wants, and opening them in an editor via `--pick` is unhelpful.

## Root cause

fd only skips `.git` through ignore rules or an explicit exclude; `--hidden` alone exposes it. The find fallback has no such rule either.

## Fix goal and expected behavior

Default searches exclude `.git` directories on every backend. `--no-ignore`, or a dedicated flag, can include them when explicitly requested. Other hidden entries remain included.

## Implementation constraints

Keep backend parity (fd, fdfind, find), the relative-path rules, and leading-dash protection. Document the exclusion in GUIDE.md and add a tip only if a new flag is user-facing.

## Acceptance criteria

- [ ] `ff fzf` in a Git work tree lists no path under `.git/` with fd or with find.
- [ ] Hidden files outside `.git` are still found.
- [ ] The documented opt-in includes `.git` again.

## Validation plan

Extend the ff backend tests in `scripts/test-functions.zsh` with a `.git` fixture, then run `zsh scripts/run-tests.zsh`.

## References

fd manual, `--hidden` and `--exclude`.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal).

- Reproduced with `fd` (`ff --pick fzf`): `./.git/logs/refs/heads/codex/fix-zdoctor-blocked-fzf` and `./.git/logs/refs/remotes/origin/codex/fix-zdoctor-··` appear above `./40-fzf.zsh`.
- Reproduced with the `find` fallback (isolated `PATH` containing only `find`): `ff fzf` likewise returns `./.git/logs/refs/...` ahead of `./40-fzf.zsh`.
- Confirmed `lib/functions-files.zsh:509-516, 525-534` and `GUIDE.md:579` / Gotcha 5.

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 4): fixed in `lib/functions-files.zsh`. With fd/fdfind, `ff` passes `--exclude .git` unless `--no-ignore` is given. The find fallback with hidden entries prunes `-name .git -type d` except the requested root, so `ff HEAD .git` still searches inside it. `--no-ignore` brings `.git` back on both backends, and its find-fallback note now says so. Hidden files outside `.git` are still found. Relative-path rules and leading-dash protection are unchanged.
  - Verified in this repository: `ff fzf` lists `./40-fzf.zsh` first, with no `.git` path, using both fd and a find-only PATH. `ff --no-ignore fzf` includes the two `.git/logs` paths again.
  - New `test_ff_skips_git_directory` in `scripts/test-functions.zsh` covers both backends: the default, hidden files outside `.git`, `--no-ignore`, and `.git` as the search path. It fails without the fix.
  - `ff --help`, GUIDE.md (the `ff` paragraph and Gotcha 5), and the `ff --no-ignore` tip are updated. The combined tip was over 80 characters, so the `ft` part is now its own tip.
- 2026-12-12 (phase 4 review): a subagent review of dd2b9cb and a7c2cf9 found the issue fixed with no medium or high regressions. The full suite passed with 2,848 ok in a real Rex terminal and piped. Visual checks ran in a clean shell loading the review worktree.
  - Confirmed: fd and find-only backends, `--no-ignore`, `.git` as the search path, leading-dash paths, `--no-hidden`, and `ff --pick` with no `.git` rows.
  - Follow-up: fd now uses `--exclude .git/`, so like find it skips only `.git` directories and still lists a `.git` file (worktrees, submodules); tests cover both backends. The find note for `--no-ignore` now says it stops skipping `.git` directories.
  - Accepted: a find-fallback search root containing glob characters is matched as a pattern by `-path`, as the existing hidden-root branch already did.
- 2026-12-12 (PR #54): **Approved.** Both search backends skip Git directories by default and retain the `--no-ignore` opt-in.
