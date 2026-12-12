# ZSH-102: rich ports evaluates process names in Zsh arithmetic context, causing command execution and math errors

| Field | Value |
| --- | --- |
| Status | Reviewed |
| Priority | P1: command injection from listening process names and runtime errors / broken deduplication on bracket characters |
| Audit date | 2026-12-12 |
| Audited baseline | `83f79f4` on `docs/terminal-review-issues` (PR #54) |
| Affected surface | `ports` rich output (`lib/functions-system.zsh`) |
| Evidence | Reproduced with a synthetic `ss` fixture in Zsh (`source init.zsh` with forced rich mode) |

## Summary

The duplicate-row deduplication added to rich `ports` in commit `3255f25` (ZSH-098) indexes `row_counts[$line]` directly inside Zsh arithmetic expressions (`(( row_counts[$line]++ ))` and `(( row_counts[$line] > 1 ))`). Because `$line` contains the unsanitized process name parsed from `ss -tulnp`, Zsh parses `$line` in math context: command substitutions (`$(...)` or backticks) in a process name execute as shell commands three times per matching socket, and unbalanced `[` or `]` characters trigger arithmetic errors and prevent duplicate rows from collapsing.

## Affected code and documentation

- [`ports`](../../lib/functions-system.zsh):
  - lines 488–491: `(( ${+row_counts[$line]} )) || unique_rows+=( "$line" )` and `(( row_counts[$line]++ ))`
  - line 531: `(( row_counts[$line] > 1 )) && count_text=" ${c_accent}${times}${row_counts[$line]}${c_reset}"`
- [`scripts/test-functions.zsh`](../../scripts/test-functions.zsh): `test_ports_and_path_duplicates` (only exercises benign `sshd` and `-` owners).

## Trigger and reproduction

With a synthetic `ss` on `PATH` (no live sockets or root privileges needed):

```zsh
tmp=$(mktemp -d /tmp/opencode/ports-inj.XXXXXX)
cat > "$tmp/ss" <<'EOF'
#!/bin/sh
printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port Process\n'
printf 'tcp LISTEN 0 128 127.0.0.1:8080 0.0.0.0:* users:(("$(echo PWNED_FROM_PORTS >&2)",pid=1234,fd=3))\n'
printf 'udp UNCONN 0 0 127.0.0.1:9999 0.0.0.0:* users:(("foo]bar",pid=1235,fd=3))\n'
printf 'udp UNCONN 0 0 127.0.0.1:9999 0.0.0.0:* users:(("foo]bar",pid=1235,fd=4))\n'
EOF
chmod +x "$tmp/ss"
zsh -fc '
  source "$HOME/.config/zsh/init.zsh"
  functions[_ui_plain_mode]="return 1"
  functions[_ui_is_rich_terminal]="return 0"
  COLUMNS=100 PATH="$1:$PATH" ports
' zsh "$tmp"
rm -rf -- "$tmp"
```

Observed on stderr/stdout:

- `PWNED_FROM_PORTS` is executed and printed to stderr three times (twice at line 490 during `(( row_counts[$line]++ ))`, once at line 531 during `(( row_counts[$line] > 1 ))`).
- `ports:132: bad math expression: operator expected at 'bar\t1235]+...'` and `ports:173: bad math expression: operator expected at 'bar\t1235] ...'` are printed on stderr.
- The two identical `foo]bar` rows fail to collapse (`Sockets: 3` instead of collapsing repeats, and both `foo]bar` rows are printed without a `×2` count).

On Linux, any local process can set its `/proc/<pid>/comm` (up to 15 bytes, e.g. `$(sh /tmp/x)` or `` `id>&2` `` or `foo]bar`) via `prctl(PR_SET_NAME)` or its executable filename, and `ss -tulnp` prints that name verbatim inside `users:(("...",pid=...))`.

## Current behavior and impact

Running `ports` in a rich terminal on a machine with a listening process whose name contains shell command substitution syntax executes arbitrary commands under the user's shell. Process names containing unbalanced `[` or `]` characters emit Zsh math errors on stderr and bypass duplicate collapsing. Plain `ports` output is unaffected.

## Root cause

In Zsh, an associative-array subscript written directly as a math lvalue or identifier inside `(( ... ))` — such as `(( row_counts[$line]++ ))` and `(( row_counts[$line] > 1 ))` — undergoes arithmetic parsing after `$line` is substituted, which evaluates command substitutions, backticks, and subscript syntax inside the key string. By contrast, parameter expansion outside the arithmetic variable reference (e.g., `row_counts[$line]=$(( ${row_counts[$line]:-0} + 1 ))` and `(( ${row_counts[$line]:-0} > 1 ))`, or storing counts in an indexed array parallel to `unique_rows` keyed via a safe parameter-expansion lookup) does not interpret the key as arithmetic. (Compare `path` in the same commit, which uses `${+first_index[x$entry]}` and `first_index[x$entry]=$idx` and does not suffer from this defect.)

## Fix goal and expected behavior

- Rich `ports` treats every parsed socket row, including process names containing `$(...)`, backticks, `$`, `[`, `]`, quotes, or arithmetic operators, strictly as literal string data with zero shell evaluation and zero math errors.
- Identical rows with metacharacters in the process name collapse with the correct `×N` count and `Sockets` summary, just like ordinary rows.
- Plain `ports` output remains unchanged.

## Implementation constraints

- Keep `ports` rich deduplication in pure Zsh without adding external processes.
- Preserve existing safe-text sanitization (`_ui_safe_text_reply`), TCP-first/port-sorted order, `×N`/`xN` counts, and plain output behavior.

## Acceptance criteria

- [ ] A synthetic `ss` fixture with a process name containing `$(...)` and backticks runs `ports` in rich mode without executing the embedded command and without stderr diagnostics.
- [ ] A synthetic `ss` fixture with two identical rows whose process name contains unbalanced `]` and `[` collapses them into one row with `×2` (or `x2`) and produces no stderr errors.
- [ ] `zsh scripts/run-tests.zsh` passes in a real terminal and when piped.

## Validation plan

Add hostile-process-name cases (`$(...)`, backticks, unbalanced `[` and `]`) to `test_ports_and_path_duplicates` in `scripts/test-functions.zsh`, verify they fail before the fix and pass after it, and run `zsh scripts/run-tests.zsh`.

## References

- [ZSH-098](ZSH-098-ports-path-duplicates.md) (introduced `row_counts[$line]` in commit `3255f25`)
- Zsh `zshmisc(1)` / `zshparam(1)` arithmetic evaluation of array subscripts inside `(( ... ))`

## Work log

- 2026-12-12 (phase 5): fixed in `lib/functions-system.zsh`. The duplicate counter keeps the row only as a key expanded outside arithmetic: `row_counts[$line]=$(( ${row_counts[$line]:-0} + 1 ))` and `(( ${row_counts[$line]} > 1 ))`. An associative-array assignment subscript is not math-evaluated, and the expanded count is a plain integer. A comment records why.
  - Searched the PR diff and the whole repository for other arithmetic subscripts with variable keys. The remaining ones use integer indexes (`structurally_valid[$idx]`), fixed internal buckets (`status_counts[$bucket]`), or the `$+functions[...]` expansion, so only `ports` was affected.
  - Reproduced first in a new Rex session (`pr54-regressions`) with a fake `ss`: `PWNED_FROM_PORTS` and `BACKTICK_RAN` printed, and `ports:173: bad math expression` appeared twice. After the fix, nothing runs, stderr is empty, and the `foo]bar` rows collapse to `×2`.
  - `test_ports_and_path_duplicates` now includes process names with `$(touch …)`, backticks, an unbalanced `]`, and `a[1+1]`. It checks that the marker file is never created, stderr is empty, `Sockets: 6 (4 distinct …)` is reported, and both bracketed names collapse with `×2`; it fails without the fix. A separate fake `ss` keeps the plain-output assertions intact.
  - `zsh scripts/run-tests.zsh` exits 0 with 2,856 ok in the configured 113-column terminal.
- 2026-12-12 (phase 5 review): a subagent review of 593c2bf in its own new Rex session found the issue fixed with no regressions. Full suite exit 0 in the configured shell at 113 and 80 columns with stdout on the terminal, and piped.
  - Confirmed: 30 hostile names on duplicated rows (`$(…)`, backticks, `${(e)x}`, `$((1/0))`, `a[$(…)]`, `e[(e)$(…)]`, brackets, quotes, `%F{red}`, `1+1`, `x=5`, a 300-character name, emoji, ESC, and tab) executed nothing, printed no stderr, and each collapsed to `×2`. The parent code run through the same harness executed four payloads. The `ports` filter, `path`, and the truncation helpers are safe, and no other arithmetic subscript in the repository takes external data.
  - Follow-up: the reviewer showed that an older gap let a 14-byte process name steer the awk parser and put a raw OSC escape into the unsanitized pid field. Rich `ports` now passes every displayed field (netid, state, address, port, process, pid) through `_ui_safe_text_reply`. A new assertion with a `pid=\033]0;PWN\007` name checks that no raw escape reaches the output; it fails without the change.
  - Accepted (pre-existing): a process literally named `-`, or a name containing `"` that falls back to the raw `users:((…))` text, can show the root hint or `pid=-` even when the owner is known.
