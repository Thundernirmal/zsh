# ZSH-083: unknown-option errors differ between helpers

| Field | Value |
| --- | --- |
| Status | Open |
| Priority | P2: consistency, no functional failure |
| Audit date | 2026-12-05 |
| Audited baseline | `aa0b55f` on `audit/e2e-ux-performance` |
| Affected surface | `extract`, `ff`, `ft`, `fkill`, `zdoctor`, `tips` |
| Evidence | Source inspection and captured output |

## Summary

`upkg`, `ztheme`, and `zhelp` answer an unknown option with the shared `_ui_usage_error` shape: one error line, one usage line, and `Run '<cmd> --help' for the full reference.` `extract`, `ff`, `ft`, `zdoctor`, and `tips` print 5–9 lines of reference text instead, and `fkill` reports `invalid signal` with no help pointer. This was item 1 of P2.1 in the E2E UX audit and was deferred.

## Affected code and documentation

- `lib/functions-files.zsh` (`extract`, `ff`, `ft`), `lib/functions-system.zsh` (`fkill`, `zdoctor`), `lib/tips-catalogue.zsh` (`tips`).
- `_ui_usage_error` in `55-ui-helpers.zsh`.
- GUIDE.md *Function reference* paragraph on usage errors; `scripts/test-command-ux.zsh` and `scripts/test-functions.zsh` usage assertions.

## Trigger and reproduction

```zsh
for c in upkg extract ff ft fkill zdoctor tips; do $c --bogus; print "rc=$?"; done
```

Observed at `aa0b55f`: every command returns 1. `upkg` prints 3 lines; `extract`, `ff`, and `ft` print 5; `tips` 6; `zdoctor` 9; `fkill` 2 lines with no `--help` pointer.

## Current behavior and impact

Users see different error shapes for the same mistake, and the longer forms push the actual error off a small terminal.

## Root cause

These helpers predate `_ui_usage_error` and keep their own usage printers.

## Fix goal and expected behavior

Unknown options use `_ui_usage_error` (error, one-line usage, `--help` pointer, typo suggestion where available) and keep exit status 1. `--help` output is unchanged.

## Implementation constraints

Keep exit codes and the command-name error prefix. Update tests that pin the current text, and update GUIDE.md and website-visible help in the same change.

## Acceptance criteria

- [ ] Each listed helper prints the shared three-line shape for an unknown option.
- [ ] `fkill` distinguishes an unknown option from an invalid signal.
- [ ] Exit status stays 1; `--help` is byte-identical.

## Validation plan

`scripts/test-command-ux.zsh`, `scripts/test-functions.zsh`, then `zsh scripts/run-tests.zsh`; zsh-web sync review for changed help text.

## References

E2E UX audit plan, P2.1 item 1.
