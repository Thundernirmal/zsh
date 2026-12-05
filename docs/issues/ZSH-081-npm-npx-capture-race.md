# ZSH-081: npm npx cache cleanup can read its capture before zsh finishes writing it

| Field | Value |
| --- | --- |
| Status | Open |
| Priority | P2: rare misclassification of a cleanup result; also makes `scripts/test-upkg.zsh` flaky |
| Audit date | 2026-12-05 |
| Audited baseline | `29db570` (code unchanged on `audit/e2e-ux-performance`) |
| Affected surface | `upkg clean` npm backend |
| Evidence | Reproduced fixture and standalone zsh reproduction |

## Summary

`_upkg_run_npm_npx_cache_command` tees `npm cache npx <action>` output to the terminal and to private capture files through zsh multios, then reads the files immediately. zsh can return from the command before the multios copier has finished writing, so the capture is sometimes empty. The npm backend then misjudges whether `npm cache npx` is supported or which keys it listed.

## Affected code and documentation

- `lib/functions-upkg-backends.zsh`: `_upkg_run_npm_npx_cache_command` (the `command npm cache npx "$action" >&$stdout_fd >"$stdout_file" 2>&$stderr_fd 2>"$stderr_file"` line and the reads after it), `_upkg_npm_npx_cache_unsupported`, and the npm cleanup step that consumes `_UPKG_NPM_NPX_*`.
- `scripts/test-upkg.zsh`: assertions `npm removes the npx cache before verifying its content cache` and `unsupported npx cleanup plus verified npm cache is partial`.
- GUIDE.md *Package manager: upkg* describes the npm cleanup result states.

## Trigger and reproduction

Standalone reproduction (zsh 5.9.2, Fedora, idle machine):

```zsh
setopt multios; integer fd miss=0 i; f=$(mktemp)
exec {fd}>/dev/null
for ((i=0;i<2000;i++)); do
  command sh -c 'echo unsupported >&2; exit 1' 2>&$fd 2>"$f"
  [[ $(<"$f") == unsupported ]] || (( miss++ ))
done
print "misses: $miss / 2000"   # observed: 3 / 2000
```

In the suite, with equal serial runs on an idle machine, `scripts/test-upkg.zsh` failed 2 of 30 times at `29db570` and 0 of 30 at the audit branch head; under concurrent load both revisions fail more often. Every observed failure was one of the two npm assertions above.

## Current behavior and impact

When the stderr capture is empty, an unsupported `npm cache npx` is reported as an ordinary listing failure instead of `npx cache cleanup is unsupported`, and the upgrade hint is lost. When the stdout capture is empty, listed npx keys are not removed and the run reports no entries. Output on the terminal is unaffected. No data is removed incorrectly: the race only loses information.

## Root cause

zsh implements multios with a forked copier process. The function assumes the capture files are complete once the command returns; zsh does not guarantee that ordering for external commands.

## Fix goal and expected behavior

The capture read after the command always contains everything the command wrote, while the terminal still shows npm's output. Exit status and result classification are unchanged.

## Implementation constraints

- Keep the npm output visible to the user.
- No new external dependency; `tee` is acceptable only if guarded and portable.
- Preserve temporary-file privacy and cleanup on every path.

## Acceptance criteria

- [ ] The standalone loop above reports 0 misses with the replacement capture technique over at least 20,000 iterations.
- [ ] Unsupported-npx and listed-key cases still classify correctly.
- [ ] `scripts/test-upkg.zsh` passes 50 consecutive serial runs, and 20 runs under parallel CPU load.

## Validation plan

Targeted runs of `scripts/test-upkg.zsh` in a loop, plus `zsh scripts/run-tests.zsh`.

## References

- zsh manual, *Redirection*, MULTIOS.
- Found during Phase 3/4 review of `audit/e2e-ux-performance`.
