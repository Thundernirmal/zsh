# ZSH-NNN: Specific failure that you can see

| Field | Value |
| --- | --- |
| Status | Open |
| Priority | P1 or P2. Give the reason in the impact section. |
| Audit date | YYYY-MM-DD |
| Audited baseline | Commit SHA |
| Affected surface | Commands, startup path or integration |
| Evidence | Test fixture, check with the real tool, or inspection of the source |

## Summary

Describe the failure. Tell the reader why a repair is necessary.

## Affected code and documentation

Make links to the source files, the function names, the related test suites and the user documentation. If you give line numbers, use those of the baseline.

## Trigger and reproduction

Give the prerequisites, the limits of the isolation, the steps and the results. Give the exact input, exit status and output. Tell the reader if the reproduction can run now, or if it is only a proposal for a test. Do not use real credentials or package operations that remove data.

## Current behavior and impact

Describe the output, the changes to files or the shell, the exit status, the affected users and the effect. Give the conditions and the limits of the evidence. Do not write that data loss or a security problem occurred if you did not see it.

## Root cause

Explain the incorrect assumption in the code and the steps that cause the failure.

## Fix goal and expected behavior

Describe the necessary result after the repair:

- The behavior after success and after a failure
- The side effects and the exit status
- The state that must not change

Keep the necessary results separate from the optional details of the implementation.

## Implementation constraints

List the requirements that the repair must keep: portability, guards, lazy loading, safety limits, compatibility, dependencies and documentation rules.

## Acceptance criteria

- [ ] Add success conditions that you can measure.
- [ ] Add conditions for errors, for cancellation and for the state that must not change.
- [ ] Add a condition that prevents the initial failure.

## Validation plan

Name the related tests and their assertions. Include `zsh scripts/run-tests.zsh`. Describe optional checks with the real tools in isolation, and the review by a subagent.

## References

Make links to the official documentation and the manual pages. If necessary, also make a link to the source of the tool. Add the related issues and the related rules of this repository.
