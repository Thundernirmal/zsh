# ZSH-082: owned-query signal test counts a process that is still exiting

| Field | Value |
| --- | --- |
| Status | Open |
| Priority | P2: flaky regression test; possible but unconfirmed product race |
| Audit date | 2026-12-05 |
| Audited baseline | `29db570` (test and supervisor unchanged on `audit/e2e-ux-performance`) |
| Affected surface | `scripts/test-package-audit.zsh`, `lib/query-supervisor.zsh` / owned-query cancellation |
| Evidence | Reproduced under parallel load by the Phase 3 reviewer |

## Summary

The "Signals target only the wrapper PID" block in `scripts/test-package-audit.zsh` sometimes records `rc=143 … running=1` instead of `running=0`. It has been seen on `29db570` (1 failure in 6 parallel runs) and on a branch commit under load; serial reruns pass.

## Affected code and documentation

- `scripts/test-package-audit.zsh`: the block that writes `$case_dir/result` with `rc=$rc unrelated=$alive running=$running leftovers=…`.
- The fixture backend's TERM trap starts a late `sleep 30 &` and appends its PID to `$AUDIT_OWNED_PIDS`.
- `lib/query-supervisor.zsh` and `_zsh_stop_owned_jobs` in `lib/functions-common.zsh`.

## Trigger and reproduction

Run several copies of `zsh scripts/test-package-audit.zsh` in parallel (the reviewer used 6 copies of the `29db570` file) and look for the owned-signals case reporting `running=1`.

## Current behavior and impact

The test fails intermittently on loaded machines and CI runners, which hides real regressions behind reruns. Whether a real owned process survives cancellation is not established.

## Root cause

Unconfirmed. Two candidates:

1. **Test race:** the harness reads `/proc/<pid>/stat` as soon as the query returns and counts every non-zombie PID as running. A process that has been signalled but not yet scheduled to exit is counted.
2. **Product race:** the supervisor returns before every owned descendant (including one forked from a TERM trap) has exited.

## Fix goal and expected behavior

Decide which candidate holds. If (1), the test waits for each owned PID to exit within a bounded deadline before counting. If (2), cancellation does not return until owned descendants are gone, or documents and tests the bound.

## Implementation constraints

Preserve the "signal only the wrapper PID" contract, the unrelated-process guarantee, and the absence of terminal or process-group signals.

## Acceptance criteria

- [ ] Root cause recorded, with evidence.
- [ ] 6 parallel copies pass 20 consecutive times.
- [ ] A late trap-spawned child is still detected if it truly survives.

## Validation plan

Parallel-load loop of `scripts/test-package-audit.zsh`, plus `zsh scripts/run-tests.zsh`.

## References

Phase 3/4 review notes on `audit/e2e-ux-performance`.
