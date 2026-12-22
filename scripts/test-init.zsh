#!/usr/bin/env zsh

set -u

repo_dir=${0:A:h:h}
zsh_bin=${commands[zsh]:-$(command -v zsh)}
[[ -n $zsh_bin ]] || { print -u2 -- 'fatal: zsh is unavailable'; exit 1; }
tmp_home=$(mktemp -d) || { print -u2 -- 'fatal: mktemp failed for tmp_home'; exit 1; }
[ -n "$tmp_home" ] || { print -u2 -- 'fatal: mktemp returned empty tmp_home'; exit 1; }

cleanup() {
  command rm -rf "$tmp_home"
}

trap cleanup EXIT INT TERM

assert_status() {
  local actual=$1
  local expected=$2
  local label=$3

  if [[ $actual != "$expected" ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "expected status: $expected"
    print -u2 -- "actual status: $actual"
    return 1
  fi

  print -- "ok: $label"
}

assert_no_output() {
  local file=$1
  local label=$2

  if [[ -s $file ]]; then
    print -u2 -- "not ok: $label"
    command cat "$file" >&2
    return 1
  fi

  print -- "ok: $label"
}

assert_equals() {
  local actual=$1
  local expected=$2
  local label=$3

  if [[ $actual != "$expected" ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "expected: $expected"
    print -u2 -- "actual: $actual"
    return 1
  fi

  print -- "ok: $label"
}

assert_contains() {
  local haystack=$1
  local needle=$2
  local label=$3

  if [[ $haystack != *"$needle"* ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "missing: $needle"
    print -u2 -- "$haystack"
    return 1
  fi

  print -- "ok: $label"
}

assert_not_contains() {
  local haystack=$1
  local needle=$2
  local label=$3

  if [[ $haystack == *"$needle"* ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "unexpected: $needle"
    print -u2 -- "$haystack"
    return 1
  fi

  print -- "ok: $label"
}

assert_matching_lines() {
  local haystack=$1
  local needle=$2
  local expected=$3
  local label=$4
  local actual

  actual=$(print -r -- "$haystack" | command grep -F -c -- "$needle")
  if [[ $actual != "$expected" ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "expected occurrences: $expected"
    print -u2 -- "actual occurrences: $actual"
    print -u2 -- "needle: $needle"
    print -u2 -- "$haystack"
    return 1
  fi

  print -- "ok: $label"
}

file_contents() {
  local file=$1
  [[ -f $file ]] && print -r -- "$(<"$file")"
}

test_runner_signal_exit() {
  local fixture_root="$tmp_home/runner-signal"
  local fakebin="$fixture_root/fakebin"
  local call_log="$fixture_root/zsh-calls"
  local output_file="$fixture_root/output"
  local cmd_status call_count

  command mkdir -p -- "$fixture_root/scripts" "$fixture_root/lib" "$fixture_root/functions" "$fakebin" || return 1
  command cp -- "$repo_dir/scripts/run-tests.zsh" "$fixture_root/scripts/run-tests.zsh" || return 1
  command touch -- "$fixture_root/init.zsh" "$fixture_root/lib/fixture.zsh" \
    "$fixture_root/functions/ztheme" "$fixture_root/functions/_fbr_format_entry" || return 1
  print -r -- '#!/bin/sh
printf "%s\n" "$*" >> "$RUNNER_SIGNAL_CALL_LOG"
kill -INT "$PPID"
exit 0' >"$fakebin/zsh"
  command chmod +x -- "$fakebin/zsh"

  RUNNER_SIGNAL_CALL_LOG=$call_log PATH="$fakebin:$PATH" \
    "$zsh_bin" "$fixture_root/scripts/run-tests.zsh" >"$output_file" 2>&1
  cmd_status=$?

  if [[ $cmd_status != 130 ]]; then
    command cat -- "$output_file" >&2
    print -u2 -r -- "runner calls: $(file_contents "$call_log")"
  fi
  assert_status "$cmd_status" 130 'ordered test runner preserves SIGINT status' || return 1
  call_count=$(command wc -l <"$call_log")
  assert_equals "${call_count//[[:space:]]/}" 1 'ordered test runner stops after SIGINT' || return 1
}

test_runner_syntax_loop() {
  local runner_content good_file bad_file rc
  runner_content=$(<"$repo_dir/scripts/run-tests.zsh")
  assert_contains "$runner_content" 'for _zsh_syntax_file in' 'syntax gate checks files in a loop' || return 1
  assert_contains "$runner_content" 'zsh -n "$_zsh_syntax_file"' 'syntax gate checks one file per invocation' || return 1
  assert_contains "$runner_content" './scripts/*.zsh' 'syntax gate covers test scripts' || return 1
  assert_not_contains "$runner_content" 'zsh -n ./*.zsh ./lib/*.zsh' 'syntax gate no longer batches files in one invocation' || return 1

  good_file="$tmp_home/syntax-good.zsh"
  bad_file="$tmp_home/syntax-bad.zsh"
  print -r -- 'print -r -- ok' >"$good_file"
  print -r -- 'if then' >"$bad_file"
  "$zsh_bin" -n "$good_file" "$bad_file" >/dev/null 2>&1; rc=$?
  assert_status "$rc" 0 'multi-file zsh -n only checks the first file' || return 1
  "$zsh_bin" -n "$bad_file" >/dev/null 2>&1; rc=$?
  assert_status "$rc" 1 'single-file zsh -n rejects the malformed file' || return 1
}

run_init_case() {
  local label=$1
  local setup=${2-}
  local command_text cmd_status stdout_file stderr_file

  stdout_file=$(mktemp) || { print -u2 -- 'fatal: mktemp failed for stdout_file'; return 1; }
  stderr_file=$(mktemp) || { print -u2 -- 'fatal: mktemp failed for stderr_file'; command rm -f "$stdout_file"; return 1; }

  command_text=$setup
  if [[ -n $command_text ]]; then
    command_text+=$'\n'
  fi
  command_text+='source "$HOME/.config/zsh/init.zsh"'

  HOME="$tmp_home" zsh -fc "$command_text" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?

  assert_status "$cmd_status" 0 "$label exits cleanly" || {
    command cat "$stderr_file" >&2
    command rm -f "$stdout_file" "$stderr_file"
    return 1
  }
  assert_no_output "$stdout_file" "$label keeps stdout clean" || {
    command rm -f "$stdout_file" "$stderr_file"
    return 1
  }
  assert_no_output "$stderr_file" "$label keeps stderr clean" || {
    command rm -f "$stdout_file" "$stderr_file"
    return 1
  }

  command rm -f "$stdout_file" "$stderr_file"
}

prepare_fzf_fakebin() {
  local fakebin=$1
  local version=${2:-0.68.0}
  local version_status=${3:-0}
  local integration_mode=${4:-ok}
  local include_fzf=${5:-1}
  local tool

  command mkdir -p -- "$fakebin" || return 1
  for tool in zsh chmod mkdir mktemp mv rm ls grep diff; do
    local tool_path=${commands[$tool]:-}
    [[ -n $tool_path ]] || tool_path=$(command -v "$tool")
    [[ -n $tool_path ]] || {
      print -u2 -r -- "fatal: test fixture requires $tool"
      return 1
    }
    command ln -s -- "$tool_path" "$fakebin/$tool" || return 1
  done

  print -r -- '#!/bin/sh
if [ "$*" = "init zsh" ]; then
  printf "%s\n" \
    "__zoxide_z_complete() { typeset -g ZOXIDE_COMPLETED=yes; }" \
    "__zoxide_zi() { typeset -g ZOXIDE_PICKER_CALLED=1; }" \
    "z() { :; }" \
    "zi() { __zoxide_zi \"\$@\"; }"
  exit 0
fi
exit 0' > "$fakebin/zoxide"
  command chmod +x "$fakebin/zoxide"

  print -r -- '#!/bin/sh
exit 0' > "$fakebin/nix"
  command chmod +x "$fakebin/nix"
  print -r -- '#!/bin/sh
exit 0' > "$fakebin/jq"
  command chmod +x "$fakebin/jq"

  (( include_fzf )) || return 0

  print -r -- "$version" > "$fakebin/fzf.version"
  print -r -- "$version_status" > "$fakebin/fzf.version-status"
  print -r -- "$integration_mode" > "$fakebin/fzf.integration-mode"
  print -r -- '#!/bin/sh
printf "%s:%s\n" "$0" "$1" >> "${FZF_TEST_LOG:-/dev/null}"

case "$1" in
  --version)
    IFS= read -r version < "$0.version"
    IFS= read -r version_status < "$0.version-status"
    [ "$version_status" -eq 0 ] || exit "$version_status"
    printf "%s\n" "$version"
    ;;
  --zsh)
    IFS= read -r integration_mode < "$0.integration-mode"
    case "$integration_mode" in
      fail)
        printf "%s\n" "simulated fzf --zsh failure" >&2
        exit 7
        ;;
      empty)
        exit 0
        ;;
      invalid)
        printf "%s\n" "if ("
        exit 0
        ;;
      runtime-fail)
        printf "%s\n" "fzf-file-widget() { :; }" "zle -N fzf-file-widget" "bindkey -M emacs ^T fzf-file-widget" "false"
        exit 0
        ;;
      *)
        printf "%s\n" \
          "typeset -g FZF_TEST_EVALUATED=1" \
          "fzf-file-widget() { print -r -- file-widget >> \"\$FZF_TEST_WIDGET_LOG\"; }" \
          "fzf-cd-widget() { print -r -- cd-widget >> \"\$FZF_TEST_WIDGET_LOG\"; }" \
          "fzf-history-widget() { print -r -- history-widget >> \"\$FZF_TEST_WIDGET_LOG\"; }" \
          "__fzf_comprun() { print -r -- completion >> \"\$FZF_TEST_WIDGET_LOG\"; command fzf \"\$@\"; }" \
          "_fzf_complete() { :; }"
        ;;
    esac
    ;;
  *)
    printf "%s:%s\n" "$0" "picker:$*" >> "${FZF_TEST_LOG:-/dev/null}"
    exit 91
    ;;
esac' > "$fakebin/fzf"
  command chmod +x "$fakebin/fzf"
}

run_fzf_startup_case() {
  local version=$1
  local version_status=$2
  local integration_mode=$3
  local include_fzf=$4
  local case_dir script_file stdout_file stderr_file log_file widget_log

  case_dir=$(mktemp -d "$tmp_home/fzf-startup.XXXXXX") || return 1
  script_file="$case_dir/startup.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"
  widget_log="$case_dir/widget.log"
  : > "$log_file"
  : > "$widget_log"

  prepare_fzf_fakebin "$case_dir/bin" "$version" "$version_status" "$integration_mode" "$include_fzf" || return 1
  print -r -- 'unset FZF_DEFAULT_OPTS FZF_CTRL_T_OPTS FZF_ALT_C_OPTS FZF_CTRL_R_OPTS FZF_COMPLETION_OPTS FZF_COMPLETION_PATH_OPTS FZF_COMPLETION_DIR_OPTS
source "$HOME/.config/zsh/init.zsh"
[[ ${FZF_DEFAULT_OPTS-} == *selected-bg* ]] && selected_bg=1 || selected_bg=0
print -r -- "state=${_FZF_STATE:-unset} found=${_FZF_FOUND:-unset} evaluated=${FZF_TEST_EVALUATED:-0}"
print -r -- "opts=${+FZF_DEFAULT_OPTS}${+FZF_CTRL_T_OPTS}${+FZF_ALT_C_OPTS}${+FZF_CTRL_R_OPTS}${+FZF_COMPLETION_OPTS}${+FZF_COMPLETION_PATH_OPTS}${+FZF_COMPLETION_DIR_OPTS} zoxide=${+_ZO_FZF_OPTS} selected-bg=$selected_bg"
print -r -- "generated=${+functions[fzf-file-widget]}${+functions[fzf-cd-widget]}${+functions[fzf-history-widget]}${+functions[__fzf_comprun]}${+functions[_fzf_complete]}"
print -r -- "defined=${+functions[fkill]}${+functions[fbr]}${+functions[zhelp]}${+functions[npkg]}${+functions[zi]}"' > "$script_file"

  HOME="$tmp_home" \
    XDG_CACHE_HOME="$case_dir/cache" \
    PATH="$case_dir/bin" \
    NO_COLOR= \
    TERM=xterm-256color \
    COLORTERM=truecolor \
    FZF_TEST_LOG="$log_file" \
    FZF_TEST_WIDGET_LOG="$widget_log" \
    "$zsh_bin" -dfi "$script_file" >"$stdout_file" 2>"$stderr_file"
  typeset -g FZF_CASE_STATUS=$?
  typeset -g FZF_CASE_STDOUT="$(file_contents "$stdout_file")"
  typeset -g FZF_CASE_STDERR="$(file_contents "$stderr_file")"
  typeset -g FZF_CASE_LOG="$(file_contents "$log_file")"
  typeset -g FZF_CASE_DIR=$case_dir
}

test_glob_policy() {
  local fixture_dir="$tmp_home/glob-fixture"
  local fakebin="$tmp_home/glob-fakebin"
  local glob_log="$tmp_home/glob-stub.log"
  local ordinary_file="$tmp_home/glob-ordinary.out"
  local recursive_file="$tmp_home/glob-recursive.out"
  local explicit_file="$tmp_home/glob-explicit.out"
  local stdout_file="$tmp_home/glob.stdout"
  local stderr_file="$tmp_home/glob.stderr"
  local cmd_status output

  command mkdir -p -- "$fixture_dir/.git" "$fixture_dir/tree" "$fakebin" || return 1
  : > "$fixture_dir/visible"
  : > "$fixture_dir/.hidden"
  : > "$fixture_dir/.git/config"
  : > "$fixture_dir/tree/child"

  print -r -- '#!/bin/sh
printf "%s\n" "$@" > "$GLOB_STUB_LOG"' > "$fakebin/rm"
  command chmod +x "$fakebin/rm"

  HOME="$tmp_home" \
    PATH="$fakebin:$PATH" \
    GLOB_FIXTURE_DIR="$fixture_dir" \
    GLOB_ORDINARY_FILE="$ordinary_file" \
    GLOB_RECURSIVE_FILE="$recursive_file" \
    GLOB_EXPLICIT_FILE="$explicit_file" \
    GLOB_STUB_LOG="$glob_log" \
    zsh -fc '
      setopt GLOB_DOTS
      source "$HOME/.config/zsh/init.zsh"
      cd "$GLOB_FIXTURE_DIR" || exit 1
      print -rl -- * > "$GLOB_ORDINARY_FILE"
      print -rl -- **/* > "$GLOB_RECURSIVE_FILE"
      print -rl -- *(D) > "$GLOB_EXPLICIT_FILE"
      eval "rm -rf *"
    ' >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?

  assert_status "$cmd_status" 0 'glob policy fixture exits cleanly' || {
    command cat "$stderr_file" >&2
    return 1
  }
  assert_no_output "$stdout_file" 'glob policy fixture keeps stdout clean' || return 1
  assert_no_output "$stderr_file" 'glob policy fixture keeps stderr clean' || return 1

  output=$(<"$ordinary_file")
  assert_equals "$output" $'tree\nvisible' 'ordinary glob excludes hidden entries after an inherited GLOB_DOTS setting' || return 1

  output=$(<"$recursive_file")
  assert_equals "$output" $'tree\ntree/child\nvisible' 'recursive ordinary glob excludes hidden entries' || return 1

  output=$(<"$explicit_file")
  assert_equals "$output" $'.git\n.hidden\ntree\nvisible' 'explicit (D) glob includes hidden entries' || return 1

  output=$(<"$glob_log")
  assert_equals "$output" $'-rf\ntree\nvisible' 'native destructive command receives visible matches only' || return 1

  [[ -e "$fixture_dir/visible" && -e "$fixture_dir/.hidden" && -d "$fixture_dir/.git" ]] || {
    print -u2 -- 'not ok: destructive-command fixture never removes real files'
    return 1
  }
  print -- 'ok: destructive-command fixture never removes real files'
}

test_benchmark_keeps_real_history() {
  local bench_home="$tmp_home/bench-home" bench_repo cmd_status

  bench_repo="$bench_home/.config/zsh"
  command mkdir -p -- "$bench_repo" || return 1
  command cp -R -- "$repo_dir"/*.zsh "$repo_dir/lib" "$repo_dir/functions" "$repo_dir/scripts" "$bench_repo/" || return 1

  env -u ZSH_HISTFILE -u XDG_CACHE_HOME HOME="$bench_home" ZSH_BENCHMARK_WARMUPS=0 \
    "$zsh_bin" "$bench_repo/scripts/benchmark-startup.zsh" 5 >/dev/null 2>&1
  cmd_status=$?
  assert_status "$cmd_status" 0 'startup benchmark completes in a private home' || return 1
  [[ ! -e $bench_home/.zsh_history ]] || {
    print -u2 -- 'not ok: startup benchmark leaves the real history file alone'
    return 1
  }
  print -- 'ok: startup benchmark leaves the real history file alone'
}

test_batcat_backs_the_bcat_alias() {
  local stub_bin="$tmp_home/batcat-bin" output

  command mkdir -p -- "$stub_bin" || return 1
  print -r -- '#!/bin/sh' > "$stub_bin/batcat"
  command chmod +x -- "$stub_bin/batcat"
  print -r -- '#!/bin/sh
printf "viewer %s\n" "$*"' > "$stub_bin/batcat"
  output=$(HOME="$tmp_home" PATH="$stub_bin" "$zsh_bin" -fc 'source "$HOME/.config/zsh/init.zsh"; eval "bcat note.txt"' 2>&1)
  assert_equals "$output" 'viewer --style=numbers --paging=never note.txt' 'the bcat alias uses batcat when only that name exists' || return 1

  output=$(PATH="$stub_bin:/usr/bin:/bin" /bin/sh "$repo_dir/scripts/check-deps.sh" 2>&1)
  assert_contains "$output" 'ok: bat/batcat' 'the dependency checker accepts batcat' || return 1
}

test_bcat_alias_flags() {
  local stub_bin="$tmp_home/cat-flags-bin" spec args expected output

  command mkdir -p -- "$stub_bin" || return 1
  print -r -- '#!/bin/sh
printf "viewer %s\n" "$*"' > "$stub_bin/bat"
  print -r -- '#!/bin/sh
printf "real %s\n" "$*"' > "$stub_bin/cat"
  command chmod +x -- "$stub_bin/bat" "$stub_bin/cat"

  for spec in \
    'real:-v note.txt' 'real:-e note.txt' 'real:-E note.txt' 'real:-T note.txt' 'real:-b note.txt' 'real:-t note.txt' \
    'real:-s note.txt' 'real:-vet note.txt' 'real:-nE note.txt' 'real:--show-ends note.txt' 'real:note.txt -v' \
    'viewer:note.txt' 'viewer:-n note.txt' 'viewer:-A note.txt' 'viewer:-pp note.txt' 'viewer:-l json note.txt' \
    'viewer:--show-all note.txt' 'viewer:-- -v'; do
    args=${spec#*:}
    if [[ ${spec%%:*} == real ]]; then
      expected="real $args"
    else
      expected="viewer --style=numbers --paging=never $args"
    fi
    output=$(HOME="$tmp_home" PATH="$stub_bin" CAT_ARGS="$args" "$zsh_bin" -fc 'source "$HOME/.config/zsh/init.zsh"; eval "bcat $CAT_ARGS"' 2>&1)
    assert_equals "$output" "$expected" "bcat $args goes to ${spec%%:*}" || return 1
  done

  # cat itself must stay vanilla even when bat is installed.
  output=$(HOME="$tmp_home" PATH="$stub_bin" "$zsh_bin" -fc 'source "$HOME/.config/zsh/init.zsh"; (( ${+aliases[cat]} || ${+functions[cat]} )) && print redefined; eval "cat note.txt"' 2>&1)
  assert_equals "$output" 'real note.txt' 'cat is not redefined when bat is present' || return 1
}

test_extended_glob_stays_off() {
  local fixture_dir="$tmp_home/extended-glob-fixture"
  local output

  command mkdir -p -- "$fixture_dir/tree" || return 1
  : > "$fixture_dir/tree/a.js"

  output=$(HOME="$tmp_home" EXTENDED_GLOB_FIXTURE="$fixture_dir" zsh -fc '
    source "$HOME/.config/zsh/init.zsh"
    cd "$EXTENDED_GLOB_FIXTURE" || exit 1
    [[ -o extendedglob ]] && print -r -- on || print -r -- off
    eval "print -r -- nixpkgs#bat HEAD^ https://example.com/page#frag"
    print -rl -- **/*.js *(/) tree/*(.m-1)
  ' 2>&1)
  assert_equals "$output" $'off\nnixpkgs#bat HEAD^ https://example.com/page#frag\ntree/a.js\ntree\ntree/a.js' \
    'EXTENDED_GLOB stays off while documented globs keep working' || return 1

  output=$(HOME="$tmp_home" zsh -fc '
    setopt EXTENDED_GLOB
    source "$HOME/.config/zsh/init.zsh"
    [[ -o extendedglob ]] && print -r -- on || print -r -- off
  ' 2>&1)
  assert_equals "$output" on 'an EXTENDED_GLOB choice made before startup is left alone' || return 1
}

test_fzf_startup_gate() {
  local expected case_spec version version_status integration_mode found label
  local -a fields blocked_cases integration_cases supported_cases

  run_fzf_startup_case 'unused' 0 ok 0 || return 1
  expected='zsh config: fzf 0.68.0 or newer is required (found: missing). Upgrade fzf and restart the shell.'
  assert_status "$FZF_CASE_STATUS" 0 'missing fzf leaves normal interactive startup usable' || return 1
  assert_contains "$FZF_CASE_STDOUT" 'state=blocked found=missing evaluated=0' 'missing fzf records a blocked session state' || return 1
  assert_contains "$FZF_CASE_STDOUT" 'opts=0000000 zoxide=1 selected-bg=0' 'missing fzf exports no fzf integration options' || return 1
  assert_contains "$FZF_CASE_STDOUT" 'generated=00000' 'missing fzf evaluates no generated integration' || return 1
  assert_contains "$FZF_CASE_STDOUT" 'defined=11111' 'missing fzf preserves repository picker functions' || return 1
  assert_equals "$FZF_CASE_STDERR" "$expected" 'missing fzf prints exactly one normal-startup diagnostic' || return 1
  assert_equals "$FZF_CASE_LOG" '' 'missing fzf invokes no binary' || return 1
  command rm -rf -- "$FZF_CASE_DIR"

  blocked_cases=(
    'version command failure|0.68.0|7|ok|version check failed'
    'malformed version|not-a-version|0|ok|unparseable version'
    'prerelease version|0.69.0-beta|0|ok|0.69.0-beta'
    'below-minimum version|0.67.9|0|ok|0.67.9'
  )

  for case_spec in "${blocked_cases[@]}"; do
    fields=( "${(@s:|:)case_spec}" )
    label=${fields[1]}
    version=${fields[2]}
    version_status=${fields[3]}
    integration_mode=${fields[4]}
    found=${fields[5]}
    run_fzf_startup_case "$version" "$version_status" "$integration_mode" 1 || return 1
    expected="zsh config: fzf 0.68.0 or newer is required (found: ${found}). Upgrade fzf and restart the shell."

    assert_status "$FZF_CASE_STATUS" 0 "$label leaves normal interactive startup usable" || return 1
    assert_contains "$FZF_CASE_STDOUT" "state=blocked found=${found} evaluated=0" "$label records the expected block reason" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'opts=0000000 zoxide=1 selected-bg=0' "$label exports no fzf integration options" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'generated=00000' "$label prevents generated integration evaluation" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'defined=11111' "$label preserves repository picker functions" || return 1
    assert_equals "$FZF_CASE_STDERR" "$expected" "$label prints exactly one actionable diagnostic" || return 1
    assert_matching_lines "$FZF_CASE_LOG" ':--version' 1 "$label runs one version probe" || return 1
    assert_not_contains "$FZF_CASE_LOG" ':--zsh' "$label never requests generated integration" || return 1
    command rm -rf -- "$FZF_CASE_DIR"
  done

  integration_cases=(
    'failed integration|fail|integration generation failed'
    'empty integration|empty|empty integration output'
    'invalid integration|invalid|invalid integration output'
    'failing integration initialization|runtime-fail|integration initialization failed'
  )

  for case_spec in "${integration_cases[@]}"; do
    fields=( "${(@s:|:)case_spec}" )
    label=${fields[1]}
    integration_mode=${fields[2]}
    found=${fields[3]}
    run_fzf_startup_case 0.68.0 0 "$integration_mode" 1 || return 1
    expected="zsh config: fzf 0.68.0 or newer is required (found: ${found}). Upgrade fzf and restart the shell."

    assert_status "$FZF_CASE_STATUS" 0 "$label leaves unrelated shell config usable" || return 1
    assert_contains "$FZF_CASE_STDOUT" "state=blocked found=${found} evaluated=0" "$label hard-blocks the fuzzy subsystem" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'opts=0000000 zoxide=1 selected-bg=0' "$label exports no fzf integration options" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'generated=00000' "$label does not partially initialize generated features" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'defined=11111' "$label preserves repository picker functions" || return 1
    assert_equals "$FZF_CASE_STDERR" "$expected" "$label prints exactly one actionable diagnostic" || return 1
    assert_matching_lines "$FZF_CASE_LOG" ':--version' 1 "$label runs one version probe" || return 1
    assert_matching_lines "$FZF_CASE_LOG" ':--zsh' 1 "$label captures one integration attempt" || return 1
    command rm -rf -- "$FZF_CASE_DIR"
  done

  supported_cases=(
    'inclusive boundary|0.68.0'
    'omitted patch boundary|0.68'
    'newer minor|0.80.2'
    'newer major|1.0.0'
  )

  for case_spec in "${supported_cases[@]}"; do
    fields=( "${(@s:|:)case_spec}" )
    label=${fields[1]}
    version=${fields[2]}
    run_fzf_startup_case "$version" 0 ok 1 || return 1

    assert_status "$FZF_CASE_STATUS" 0 "$label initializes successfully" || return 1
    assert_contains "$FZF_CASE_STDOUT" "state=ready found=${version} evaluated=1" "$label records a ready session and evaluates integration" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'opts=1111111 zoxide=1 selected-bg=1' "$label retains global, widget, completion, and zoxide options" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'generated=11111' "$label retains generated widgets and completion" || return 1
    assert_contains "$FZF_CASE_STDOUT" 'defined=11111' "$label retains every repository picker function" || return 1
    assert_equals "$FZF_CASE_STDERR" '' "$label startup stays quiet" || return 1
    assert_matching_lines "$FZF_CASE_LOG" ':--version' 1 "$label runs one version probe" || return 1
    assert_matching_lines "$FZF_CASE_LOG" ':--zsh' 1 "$label requests generated integration once" || return 1
    command rm -rf -- "$FZF_CASE_DIR"
  done
}

test_fzf_persistent_startup_cache() {
  local case_dir cache_root script_file stdout_file stderr_file log_file process_log
  local output cmd_status phase cache_file
  local -a cache_files

  case_dir=$(mktemp -d "$tmp_home/fzf-persistent-cache.XXXXXX") || return 1
  cache_root="$case_dir/cache"
  script_file="$case_dir/startup.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"
  process_log="$case_dir/process.log"
  : > "$log_file"
  : > "$process_log"

  prepare_fzf_fakebin "$case_dir/bin" 0.70.0 0 ok 1 || return 1
  command rm -f -- "$case_dir/bin/zsh"
  print -r -- '#!/bin/sh
printf "zsh:%s\n" "$*" >> "${FZF_TEST_PROCESS_LOG:-/dev/null}"
exec "$FZF_TEST_REAL_ZSH" "$@"' > "$case_dir/bin/zsh"
  command chmod +x "$case_dir/bin/zsh"

  print -r -- 'source "$HOME/.config/zsh/init.zsh"
print -r -- "state=$_FZF_STATE found=$_FZF_FOUND evaluated=${FZF_TEST_EVALUATED:-0} opts=${+FZF_DEFAULT_OPTS}"' > "$script_file"

  for phase in cold warm; do
    HOME="$tmp_home" \
      XDG_CACHE_HOME="$cache_root" \
      PATH="$case_dir/bin" \
      FZF_TEST_LOG="$log_file" \
      FZF_TEST_PROCESS_LOG="$process_log" \
      FZF_TEST_REAL_ZSH="$zsh_bin" \
      "$zsh_bin" -dfi "$script_file" >"$stdout_file" 2>"$stderr_file"
    cmd_status=$?
    output=$(file_contents "$stdout_file")

    assert_status "$cmd_status" 0 "$phase persistent-cache startup exits cleanly" || return 1
    assert_contains "$output" 'state=ready found=0.70.0 evaluated=1 opts=1' "$phase persistent-cache startup retains the full integration" || return 1
    assert_no_output "$stderr_file" "$phase persistent-cache startup stays quiet" || return 1
  done

  assert_matching_lines "$(file_contents "$log_file")" ':--version' 1 'warm startup reuses the cached version result' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--zsh' 1 'warm startup does not regenerate fzf integration' || return 1
  assert_matching_lines "$(file_contents "$process_log")" '/zsh/fzf/.integration.' 1 'warm startup does not repeat fzf syntax validation' || return 1

  cache_files=( "$cache_root"/zsh/fzf/integration-*.zsh(N) )
  assert_equals "${#cache_files[@]}" 1 'cold startup creates one persistent integration cache file' || return 1
  cache_file=${cache_files[1]}

  command chmod 666 -- "$cache_file"
  HOME="$tmp_home" \
    XDG_CACHE_HOME="$cache_root" \
    PATH="$case_dir/bin" \
    FZF_TEST_LOG="$log_file" \
    FZF_TEST_PROCESS_LOG="$process_log" \
    FZF_TEST_REAL_ZSH="$zsh_bin" \
    "$zsh_bin" -dfi "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  assert_status "$cmd_status" 0 'unsafe persistent cache is replaced cleanly' || return 1
  assert_contains "$output" 'state=ready found=0.70.0 evaluated=1 opts=1' 'unsafe cache replacement retains the full integration' || return 1
  assert_no_output "$stderr_file" 'unsafe persistent cache replacement stays quiet' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--version' 2 'group-writable cache forces version revalidation' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--zsh' 2 'group-writable cache forces integration regeneration' || return 1

  print -r -- '# changed binary identity' >> "$case_dir/bin/fzf"
  print -r -- '# stale' > "$cache_root/zsh/fzf/integration-1-stale.zsh"
  command touch -d '40 days ago' -- "$cache_root/zsh/fzf/integration-1-stale.zsh"
  HOME="$tmp_home" \
    XDG_CACHE_HOME="$cache_root" \
    PATH="$case_dir/bin" \
    FZF_TEST_LOG="$log_file" \
    FZF_TEST_PROCESS_LOG="$process_log" \
    FZF_TEST_REAL_ZSH="$zsh_bin" \
    "$zsh_bin" -dfi "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  assert_status "$cmd_status" 0 'changed fzf binary rebuilds the persistent cache cleanly' || return 1
  assert_contains "$output" 'state=ready found=0.70.0 evaluated=1 opts=1' 'changed binary cache rebuild retains the full integration' || return 1
  assert_no_output "$stderr_file" 'changed fzf binary cache rebuild stays quiet' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--version' 3 'changed fzf binary invalidates the cached version result' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--zsh' 3 'changed fzf binary invalidates generated integration' || return 1
  assert_matching_lines "$(file_contents "$process_log")" '/zsh/fzf/.integration.' 3 'only cold and invalidated fzf caches receive syntax validation' || return 1
  [[ ! -e $cache_root/zsh/fzf/integration-1-stale.zsh ]]
  assert_status "$?" 0 'fzf cache publication prunes stale integrations' || return 1

  command rm -rf -- "$case_dir"
}

test_fzf_quiet_startup_modes() {
  local case_dir stdout_file stderr_file log_file cmd_status

  case_dir=$(mktemp -d "$tmp_home/fzf-quiet.XXXXXX") || return 1
  prepare_fzf_fakebin "$case_dir/bin" 0.67.9 0 ok 1 || return 1
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"

  : > "$log_file"
  HOME="$tmp_home" PATH="$case_dir/bin" FZF_TEST_LOG="$log_file" \
    "$zsh_bin" -dfc 'source "$HOME/.config/zsh/init.zsh"' >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  assert_status "$cmd_status" 0 'non-interactive fzf-blocked sourcing exits cleanly' || return 1
  assert_no_output "$stdout_file" 'non-interactive fzf-blocked sourcing keeps stdout clean' || return 1
  assert_no_output "$stderr_file" 'non-interactive fzf-blocked sourcing keeps stderr clean' || return 1
  assert_equals "$(file_contents "$log_file")" '' 'non-interactive sourcing does not inspect fzf' || return 1

  : > "$log_file"
  HOME="$tmp_home" PATH="$case_dir/bin" FZF_TEST_LOG="$log_file" \
    "$zsh_bin" -dfic 'source "$HOME/.config/zsh/init.zsh"' >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  assert_status "$cmd_status" 0 'zsh -i -c fzf-blocked sourcing exits cleanly' || return 1
  assert_no_output "$stdout_file" 'zsh -i -c fzf-blocked sourcing keeps stdout clean' || return 1
  assert_no_output "$stderr_file" 'zsh -i -c fzf-blocked sourcing keeps stderr and ZLE warnings clean' || return 1
  assert_equals "$(file_contents "$log_file")" '' 'zsh -i -c does not inspect or initialize fzf' || return 1

  command rm -rf -- "$case_dir"
}

test_fzf_runtime_guards() {
  local case_dir script_file stdout_file stderr_file log_file widget_log
  local explicit_plain automatic_plain output diagnostics cmd_status

  case_dir=$(mktemp -d "$tmp_home/fzf-runtime.XXXXXX") || return 1
  prepare_fzf_fakebin "$case_dir/bin" 0.67.9 0 ok 1 || return 1
  script_file="$case_dir/runtime.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"
  widget_log="$case_dir/widget.log"
  explicit_plain="$case_dir/explicit-plain"
  automatic_plain="$case_dir/automatic-plain"
  : > "$log_file"
  : > "$widget_log"

  print -r -- 'unset FZF_DEFAULT_OPTS FZF_CTRL_T_OPTS FZF_ALT_C_OPTS FZF_CTRL_R_OPTS
# A framework can already have sourced the identical zoxide completion.
__zoxide_z_complete() { typeset -g ZOXIDE_COMPLETED=yes; }
source "$HOME/.config/zsh/init.zsh"
zhelp --plain --all > "$FZF_TEST_EXPLICIT_PLAIN"
explicit_rc=$?
TERM=dumb zhelp --all > "$FZF_TEST_AUTOMATIC_PLAIN"
automatic_rc=$?
print -r -- plain-finished >> "$FZF_TEST_LOG"
fkill >/dev/null
fkill_rc=$?
fbr >/dev/null
fbr_rc=$?
npkg find >/dev/null
npkg_rc=$?
_zsh_help_palette "" 1 >/dev/null
help_rc=$?
zi >/dev/null
zi_rc=$?
words=( z local ); CURRENT=2
__zoxide_z_complete
normal=${ZOXIDE_COMPLETED-no}
unset ZOXIDE_COMPLETED
words=( z query "" ); CURRENT=3
__zoxide_z_complete
print -r -- "complete=$normal,$?,${ZOXIDE_COMPLETED-no}"
print -r -- "plain=$explicit_rc,$automatic_rc guarded=$fkill_rc,$fbr_rc,$npkg_rc,$help_rc,$zi_rc opts=${+FZF_DEFAULT_OPTS}"' > "$script_file"

  HOME="$tmp_home" \
    PATH="$case_dir/bin" \
    FZF_TEST_LOG="$log_file" \
    FZF_TEST_WIDGET_LOG="$widget_log" \
    FZF_TEST_EXPLICIT_PLAIN="$explicit_plain" \
    FZF_TEST_AUTOMATIC_PLAIN="$automatic_plain" \
    "$zsh_bin" -dfc 'source "$1"' zsh "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  diagnostics=$(file_contents "$stderr_file")

  assert_status "$cmd_status" 0 'blocked runtime guard fixture completes' || return 1
  assert_contains "$output" 'complete=yes,1,no' 'zoxide guards Space-Tab but leaves local directory Tab alone' || return 1
  assert_contains "$output" 'plain=0,0 guarded=1,1,1,1,1 opts=0' 'plain modes work while every direct fuzzy entry point fails closed' || return 1
  assert_contains "$(file_contents "$explicit_plain")" 'Command        Category' 'zhelp --plain works without invoking blocked fzf' || return 1
  assert_contains "$(file_contents "$automatic_plain")" 'Command        Category' 'zhelp automatic plain mode works without invoking blocked fzf' || return 1
  assert_matching_lines "$diagnostics" 'zsh config: fzf 0.68.0 or newer is required (found: 0.67.9).' 6 'every blocked explicit picker reports the shared diagnostic' || return 1
  assert_equals "$(file_contents "$log_file")" $'plain-finished\n'"$case_dir/bin/fzf:--version" 'plain help never probes fzf and guarded pickers share one cached version probe' || return 1
  assert_equals "$(file_contents "$widget_log")" '' 'blocked direct entry points never reach a picker implementation' || return 1

  command rm -rf -- "$case_dir"
}

test_fzf_path_cache() {
  local case_dir ready_bin blocked_bin script_file stdout_file stderr_file log_file output diagnostics cmd_status

  case_dir=$(mktemp -d "$tmp_home/fzf-cache.XXXXXX") || return 1
  ready_bin="$case_dir/ready-bin"
  blocked_bin="$case_dir/blocked-bin"
  prepare_fzf_fakebin "$ready_bin" 0.68.0 0 ok 1 || return 1
  prepare_fzf_fakebin "$blocked_bin" 0.67.9 0 ok 1 || return 1
  script_file="$case_dir/cache.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"
  : > "$log_file"

  print -r -- 'source "$HOME/.config/zsh/init.zsh"
_fzf_require_ready; ready_one=$?
_fzf_require_ready; ready_two=$?
PATH="$FZF_TEST_BLOCKED_BIN"
_fzf_require_ready; blocked_one=$?
_fzf_require_ready; blocked_two=$?
PATH="$FZF_TEST_READY_BIN"
_fzf_require_ready; ready_again=$?
print -r -- "states=$ready_one,$ready_two,$blocked_one,$blocked_two,$ready_again final=$_FZF_STATE found=$_FZF_FOUND"' > "$script_file"

  HOME="$tmp_home" \
    XDG_CACHE_HOME="$case_dir/cache" \
    PATH="$ready_bin" \
    FZF_TEST_READY_BIN="$ready_bin" \
    FZF_TEST_BLOCKED_BIN="$blocked_bin" \
    FZF_TEST_LOG="$log_file" \
    "$zsh_bin" -dfc 'source "$1"' zsh "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  diagnostics=$(file_contents "$stderr_file")

  assert_status "$cmd_status" 0 'path-keyed fzf cache fixture completes' || return 1
  assert_contains "$output" 'states=0,0,1,1,0 final=ready found=0.68.0' 'PATH changes validate a new binary and reuse each path result' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--version' 2 'each resolved fzf path is version-probed exactly once' || return 1
  assert_matching_lines "$(file_contents "$log_file")" "$ready_bin/fzf:--version" 1 'supported path result is reused after switching back' || return 1
  assert_matching_lines "$(file_contents "$log_file")" "$blocked_bin/fzf:--version" 1 'blocked path result is cached after its first probe' || return 1
  assert_matching_lines "$diagnostics" 'found: 0.67.9' 2 'blocked calls can reuse the cached actionable diagnostic' || return 1

  command rm -rf -- "$case_dir"
}

# ZSH-085: an alias or function named fzf must not replace the executable path.
test_fzf_wrapper_names() {
  local case_dir ready_bin empty_bin script_file stdout_file stderr_file output cmd_status

  case_dir=$(mktemp -d "$tmp_home/fzf-wrapper.XXXXXX") || return 1
  ready_bin="$case_dir/ready-bin"
  empty_bin="$case_dir/empty-bin"
  prepare_fzf_fakebin "$ready_bin" 0.68.0 0 ok 1 || return 1
  command mkdir -p -- "$empty_bin" || return 1
  script_file="$case_dir/wrapper.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"

  print -r -- 'source "$HOME/.config/zsh/init.zsh"
alias fzf="fzf --height 40%"
_fzf_validate; alias_rc=$?
alias_path=$_FZF_CHECKED_PATH
_fzf_is_ready_cached; alias_cached=$?
unalias fzf
fzf() { command fzf "$@"; }
_FZF_VERSION_STATE_BY_PATH=() _FZF_VERSION_FOUND_BY_PATH=()
_fzf_require_ready; function_rc=$?
function_path=$_FZF_CHECKED_PATH
unfunction fzf
alias zsh="zsh -x"
_FZF_INTEGRATION_STATE_BY_PATH=()
command rm -rf -- "$XDG_CACHE_HOME"
_fzf_initialize_zsh; zsh_alias_rc=$?
unalias zsh
alias fzf="fzf --height 40%"
PATH="$FZF_TEST_EMPTY_BIN"
_fzf_validate; missing_rc=$?
print -r -- "alias=$alias_rc,$alias_cached function=$function_rc zsh_alias=$zsh_alias_rc missing=$missing_rc,$_FZF_FOUND"
print -r -- "alias_path=$alias_path"
print -r -- "function_path=$function_path"' > "$script_file"

  HOME="$tmp_home" \
    XDG_CACHE_HOME="$case_dir/cache" \
    PATH="$ready_bin" \
    FZF_TEST_EMPTY_BIN="$empty_bin" \
    FZF_TEST_LOG="$case_dir/fzf.log" \
    "$zsh_bin" -dfc 'source "$1"' zsh "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")

  assert_status "$cmd_status" 0 'fzf wrapper-name fixture completes' || return 1
  assert_contains "$output" 'alias=0,0 function=0 zsh_alias=0 missing=1,missing' 'an fzf or zsh alias or function keeps pickers ready; a missing binary still reports missing' || return 1
  assert_contains "$output" "alias_path=$ready_bin/fzf" 'an fzf alias resolves to the executable' || return 1
  assert_contains "$output" "function_path=$ready_bin/fzf" 'an fzf function resolves to the executable' || return 1

  command rm -rf -- "$case_dir"
}

# ZSH-099: exported managed options must not pile up in nested shells.
test_fzf_nested_shell_options() {
  local case_dir ready_bin script_file stdout_file stderr_file output cmd_status
  local -a lines

  case_dir=$(mktemp -d "$tmp_home/fzf-nested.XXXXXX") || return 1
  ready_bin="$case_dir/ready-bin"
  prepare_fzf_fakebin "$ready_bin" 0.70.0 0 ok 1 || return 1
  script_file="$case_dir/nested.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"

  print -r -- 'source "$HOME/.config/zsh/init.zsh"
_fzf_require_ready >/dev/null 2>&1 || print -r -- "not ready"
local -a default_words zoxide_words
default_words=( ${(z)FZF_DEFAULT_OPTS} )
zoxide_words=( ${(z)_ZO_FZF_OPTS} )
print -r -- "${#FZF_DEFAULT_OPTS} ${#FZF_CTRL_T_OPTS} ${#FZF_COMPLETION_DIR_OPTS} ${#_ZO_FZF_OPTS} user=${#${(@M)default_words:#--user-default}},${#${(@M)zoxide_words:#--user-default}} zoxide=${#${(@M)zoxide_words:#--user-zoxide}} appended=${#${(@M)default_words:#--appended}} last=${default_words[-1]}"
if (( ${NESTED_DEPTH:-0} < 2 )); then
  (( NESTED_DEPTH == 1 )) && export FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS --appended"
  NESTED_DEPTH=$(( ${NESTED_DEPTH:-0} + 1 )) "$NESTED_ZSH" -dfc "source ${(q)0}"
fi' > "$script_file"

  HOME="$tmp_home" \
    XDG_CACHE_HOME="$case_dir/cache" \
    PATH="$ready_bin" \
    NESTED_ZSH="$zsh_bin" \
    NO_COLOR= \
    FZF_DEFAULT_OPTS=--user-default \
    _ZO_FZF_OPTS=--user-zoxide \
    "$zsh_bin" -dfc 'source "$1"' zsh "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  lines=( "${(@f)output}" )

  assert_status "$cmd_status" 0 'nested-shell fzf fixture completes' || return 1
  assert_equals "${#lines}" 3 'nested-shell fixture reports three shell levels' || { print -u2 -r -- "$output"; return 1; }
  assert_equals "${lines[2]%% user=*}" "${lines[1]%% user=*}" 'a nested shell exports managed fzf options of the same length' || return 1
  assert_contains "${lines[1]}" 'user=1,1 zoxide=1 appended=0 last=--user-default' 'the first shell layers user options once after managed options' || return 1
  assert_contains "${lines[2]}" 'user=1,1 zoxide=1 appended=0 last=--user-default' 'a nested shell keeps each user option once' || return 1
  assert_contains "${lines[3]}" 'user=1,1 zoxide=1 appended=1 last=--appended' 'an option appended in a parent shell reaches the child once, after the user layer' || return 1

  command rm -rf -- "$case_dir"
}

test_fzf_generated_guards() {
  local case_dir ready_bin blocked_bin script_file stdout_file stderr_file log_file widget_log
  local output diagnostics cmd_status

  case_dir=$(mktemp -d "$tmp_home/fzf-generated.XXXXXX") || return 1
  ready_bin="$case_dir/ready-bin"
  blocked_bin="$case_dir/blocked-bin"
  prepare_fzf_fakebin "$ready_bin" 0.68.0 0 ok 1 || return 1
  prepare_fzf_fakebin "$blocked_bin" 0.67.9 0 ok 1 || return 1
  script_file="$case_dir/generated.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"
  widget_log="$case_dir/widget.log"
  : > "$log_file"
  : > "$widget_log"

  print -r -- 'source "$HOME/.config/zsh/init.zsh"
PATH="$FZF_TEST_BLOCKED_BIN"
fzf-file-widget; file_rc=$?
fzf-cd-widget; cd_rc=$?
fzf-history-widget; history_rc=$?
__fzf_comprun test; completion_rc=$?
print -r -- "generated-guards=$file_rc,$cd_rc,$history_rc,$completion_rc"' > "$script_file"

  HOME="$tmp_home" \
    XDG_CACHE_HOME="$case_dir/cache" \
    PATH="$ready_bin" \
    FZF_TEST_BLOCKED_BIN="$blocked_bin" \
    FZF_TEST_LOG="$log_file" \
    FZF_TEST_WIDGET_LOG="$widget_log" \
    "$zsh_bin" -dfi "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  diagnostics=$(file_contents "$stderr_file")

  assert_status "$cmd_status" 0 'generated entry-point guard fixture completes' || return 1
  assert_contains "$output" 'generated-guards=1,1,1,1' 'generated keybinding and completion paths fail before a blocked picker' || return 1
  assert_equals "$(file_contents "$widget_log")" '' 'blocked generated paths never reach their generated implementations' || return 1
  assert_matching_lines "$(file_contents "$log_file")" "$ready_bin/fzf:--version" 1 'generated integration starts from one supported version check' || return 1
  assert_matching_lines "$(file_contents "$log_file")" "$ready_bin/fzf:--zsh" 1 'supported startup retains generated integration' || return 1
  assert_matching_lines "$(file_contents "$log_file")" "$blocked_bin/fzf:--version" 1 'generated entry points validate a replacement PATH binary once' || return 1
  assert_not_contains "$(file_contents "$log_file")" 'picker:' 'generated entry points never launch the blocked picker' || return 1
  assert_matching_lines "$diagnostics" 'found: 0.67.9' 4 'each generated blocked invocation returns the shared diagnostic' || return 1

  command rm -rf -- "$case_dir"
}

test_fzf_theme_option_refresh() {
  local case_dir script_file stdout_file stderr_file log_file widget_log
  local output diagnostics cmd_status

  case_dir=$(mktemp -d "$tmp_home/fzf-theme-options.XXXXXX") || return 1
  script_file="$case_dir/options.zsh"
  stdout_file="$case_dir/stdout"
  stderr_file="$case_dir/stderr"
  log_file="$case_dir/fzf.log"
  widget_log="$case_dir/widget.log"
  : > "$log_file"
  : > "$widget_log"
  prepare_fzf_fakebin "$case_dir/bin" 0.70.0 0 ok 1 || return 1

  print -r -- 'export FZF_DEFAULT_OPTS="--user-default"
export FZF_CTRL_T_OPTS="--user-files"
export FZF_CTRL_R_OPTS="--user-history"
export FZF_ALT_C_OPTS="--user-dirs"
export FZF_COMPLETION_OPTS="--user-completion"
export FZF_COMPLETION_PATH_OPTS="--user-paths"
export FZF_COMPLETION_DIR_OPTS="--user-dir-completion"
export _ZO_FZF_OPTS="--user-zoxide"
typeset -g ZSH_FZF_EXTRA_OPTS="--tabstop=4"
source "$HOME/.config/zsh/init.zsh"

structured=0
[[ $FZF_DEFAULT_OPTS == *--style=default* && $FZF_DEFAULT_OPTS == *--border=rounded* && $FZF_DEFAULT_OPTS == *--input-border=bottom* && $FZF_DEFAULT_OPTS == *--footer-border=top* && $FZF_DEFAULT_OPTS == *current-bg* && $FZF_DEFAULT_OPTS == *footer-border* ]] && structured=1
contexts=0
[[ $FZF_CTRL_T_OPTS == *Files* && $FZF_CTRL_R_OPTS == *History* && $FZF_ALT_C_OPTS == *Directories* ]] && contexts=1
completion=0
[[ $FZF_COMPLETION_OPTS == *Completions* && $FZF_COMPLETION_PATH_OPTS == *Paths* && $FZF_COMPLETION_DIR_OPTS == *Directories* ]] && completion=1
preserved=0
[[ $FZF_DEFAULT_OPTS == *--user-default* && $FZF_DEFAULT_OPTS == *--tabstop=4* && $FZF_CTRL_T_OPTS == *--user-files* && $FZF_COMPLETION_PATH_OPTS == *--user-paths* && $_ZO_FZF_OPTS == *--user-zoxide* ]] && preserved=1
zoxide_layers=0
[[ $_ZO_FZF_OPTS == *--exact* && $_ZO_FZF_OPTS == *--no-sort* && $_ZO_FZF_OPTS == *--exit-0* && $_ZO_FZF_OPTS == *--preview=* && $_ZO_FZF_OPTS == *--user-default*--tabstop=4*--user-zoxide* ]] && zoxide_layers=1

first_default=$FZF_DEFAULT_OPTS
ZSH_UI_THEME=nord
ZSH_FZF_LAYOUT=roomy
_zsh_theme_resolve_settings
_fzf_require_ready
refreshed=0
[[ $FZF_DEFAULT_OPTS != "$first_default" && $FZF_DEFAULT_OPTS == *--style=default* && $FZF_DEFAULT_OPTS == *--padding=1,2* && $FZF_DEFAULT_OPTS == *b48ead* ]] && refreshed=1

typeset -gA ZSH_UI_CUSTOM_COLORS
for role in "${_ZSH_UI_THEME_ROLES[@]}"; do
  ZSH_UI_CUSTOM_COLORS[$role]=101010
done
ZSH_UI_CUSTOM_COLORS[accent]=abcdef
ZSH_UI_THEME=custom
ZSH_FZF_LAYOUT=compact
_zsh_theme_resolve_settings
_fzf_require_ready
first_custom=$FZF_DEFAULT_OPTS
ZSH_UI_CUSTOM_COLORS[accent]=112233
_zsh_theme_resolve_settings
_fzf_require_ready
custom_refreshed=0
[[ $FZF_DEFAULT_OPTS != "$first_custom" && $FZF_DEFAULT_OPTS == *112233* && $_ZO_FZF_OPTS == *112233* ]] && custom_refreshed=1

NO_COLOR=1
_fzf_require_ready
nocolor=0
[[ $FZF_DEFAULT_OPTS == *--no-color\ --color=bw,footer:-1 && $FZF_CTRL_T_OPTS == *--no-color\ --color=bw,footer:-1 && $FZF_CTRL_R_OPTS == *--no-color\ --color=bw,footer:-1 && $FZF_ALT_C_OPTS == *--no-color\ --color=bw,footer:-1 && $FZF_COMPLETION_OPTS == *--no-color\ --color=bw,footer:-1 && $FZF_COMPLETION_PATH_OPTS == *--no-color\ --color=bw,footer:-1 && $FZF_COMPLETION_DIR_OPTS == *--no-color\ --color=bw,footer:-1 && $_ZO_FZF_OPTS == *--no-color\ --color=bw,footer:-1 ]] && nocolor=1
preview_plain=0
[[ $FZF_CTRL_T_OPTS == *--color=never* && $FZF_CTRL_T_OPTS != *--color=always* ]] && preview_plain=1
preview_keys=0
[[ $FZF_CTRL_R_OPTS == *ctrl-p:toggle-preview* && $FZF_CTRL_R_OPTS != *"?:toggle-preview"* ]] && preview_keys=1

source "$HOME/.config/zsh/40-fzf.zsh"
duplicates=0
[[ $FZF_DEFAULT_OPTS == *--user-default*--user-default* || $FZF_COMPLETION_PATH_OPTS == *--user-paths*--user-paths* || $_ZO_FZF_OPTS == *--user-zoxide*--user-zoxide* ]] && duplicates=1
print -r -- "structured=$structured contexts=$contexts completion=$completion preserved=$preserved zoxide_layers=$zoxide_layers refreshed=$refreshed custom_refreshed=$custom_refreshed nocolor=$nocolor preview_plain=$preview_plain preview_keys=$preview_keys duplicates=$duplicates"' > "$script_file"

  HOME="$tmp_home" \
    XDG_CACHE_HOME="$case_dir/cache" \
    PATH="$case_dir/bin" \
    NO_COLOR= \
    TERM=xterm-256color \
    COLORTERM=truecolor \
    FZF_TEST_LOG="$log_file" \
    FZF_TEST_WIDGET_LOG="$widget_log" \
    "$zsh_bin" -dfi "$script_file" >"$stdout_file" 2>"$stderr_file"
  cmd_status=$?
  output=$(file_contents "$stdout_file")
  diagnostics=$(file_contents "$stderr_file")

  assert_status "$cmd_status" 0 'theme-aware fzf option fixture completes' || return 1
  assert_equals "$output" 'structured=1 contexts=1 completion=1 preserved=1 zoxide_layers=1 refreshed=1 custom_refreshed=1 nocolor=1 preview_plain=1 preview_keys=1 duplicates=0' 'fzf options refresh by signature while preserving each user layer once' || return 1
  assert_equals "$diagnostics" '' 'theme-aware fzf option refresh stays quiet' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--version' 1 'theme/layout/no-color refresh does not repeat version validation' || return 1
  assert_matching_lines "$(file_contents "$log_file")" ':--zsh' 1 'theme/layout/no-color refresh does not regenerate integration' || return 1

  command rm -rf -- "$case_dir"
}

prepare_dependency_fakebin() {
  local fakebin=$1
  local version=$2
  local version_status=$3
  local include_fzf=$4
  local tool

  prepare_fzf_fakebin "$fakebin" "$version" "$version_status" ok "$include_fzf" || return 1
  for tool in git curl ss lsd; do
    print -r -- '#!/bin/sh
exit 0' > "$fakebin/$tool"
    command chmod +x "$fakebin/$tool"
  done
}

run_dependency_case() {
  local version=$1
  local version_status=$2
  local include_fzf=$3
  local case_dir output_file

  case_dir=$(mktemp -d "$tmp_home/fzf-deps.XXXXXX") || return 1
  output_file="$case_dir/output"
  prepare_dependency_fakebin "$case_dir/bin" "$version" "$version_status" "$include_fzf" || return 1
  PATH="$case_dir/bin" /bin/sh "$repo_dir/scripts/check-deps.sh" > "$output_file" 2>&1
  typeset -g FZF_DEP_STATUS=$?
  typeset -g FZF_DEP_OUTPUT="$(file_contents "$output_file")"
  typeset -g FZF_DEP_DIR=$case_dir
}

test_checkupdates_dependency_checker() {
  local case_dir output tool
  case_dir=$(mktemp -d "$tmp_home/arch-deps.XXXXXX") || return 1
  prepare_dependency_fakebin "$case_dir/bin" 0.74.0 0 1 || return 1
  for tool in pacman checkupdates; do
    print -r -- '#!/bin/sh
exit 99' > "$case_dir/bin/$tool"
    command chmod +x "$case_dir/bin/$tool"
  done
  output=$(PATH="$case_dir/bin" /bin/sh "$repo_dir/scripts/check-deps.sh")
  assert_status "$?" 0 'missing fakeroot remains optional' || return 1
  assert_contains "$output" 'missing optional: fakeroot' 'checker names the checkupdates prerequisite' || return 1
  assert_contains "$output" 'pacman-contrib fakeroot' 'checker gives complete Arch setup guidance' || return 1
  command rm "$case_dir/bin/checkupdates"
  output=$(PATH="$case_dir/bin" /bin/sh "$repo_dir/scripts/check-deps.sh")
  assert_not_contains "$output" 'missing optional: fakeroot' 'fakeroot check is conditional on checkupdates' || return 1
  command rm -rf -- "$case_dir"
}

test_fzf_dependency_checker() {
  local case_spec label version version_status include_fzf expected
  local -a fields blocked_cases supported_cases

  blocked_cases=(
    'missing|unused|0|0|missing required: fzf (minimum 0.68.0)'
    'version failure|0.68.0|7|1|unsupported required: fzf version check failed (minimum 0.68.0)'
    'malformed|not-a-version|0|1|unsupported required: fzf has an unparseable version (minimum 0.68.0)'
    'prerelease|0.69.0-beta|0|1|unsupported required: fzf 0.69.0-beta is a prerelease (minimum 0.68.0)'
    'below minimum|0.67.9|0|1|unsupported required: fzf 0.67.9 (minimum 0.68.0)'
  )

  for case_spec in "${blocked_cases[@]}"; do
    fields=( "${(@s:|:)case_spec}" )
    label=${fields[1]}
    version=${fields[2]}
    version_status=${fields[3]}
    include_fzf=${fields[4]}
    expected=${fields[5]}
    run_dependency_case "$version" "$version_status" "$include_fzf" || return 1
    assert_status "$FZF_DEP_STATUS" 1 "dependency checker rejects $label fzf" || return 1
    assert_contains "$FZF_DEP_OUTPUT" "$expected" "dependency checker reports $label with the minimum" || return 1
    assert_contains "$FZF_DEP_OUTPUT" 'https://github.com/junegunn/fzf#installation' "dependency checker gives $label an upstream-compatible hint" || return 1
    command rm -rf -- "$FZF_DEP_DIR"
  done

  supported_cases=(
    'inclusive boundary|0.68.0'
    'omitted patch boundary|0.68'
    'newer minor|0.80.2'
    'newer major|1.0.0'
  )

  for case_spec in "${supported_cases[@]}"; do
    fields=( "${(@s:|:)case_spec}" )
    label=${fields[1]}
    version=${fields[2]}
    run_dependency_case "$version" 0 1 || return 1
    assert_status "$FZF_DEP_STATUS" 0 "dependency checker accepts $label fzf" || return 1
    assert_contains "$FZF_DEP_OUTPUT" "ok: fzf ${version} (minimum 0.68.0)" "dependency checker reports installed and minimum versions for $label" || return 1
    assert_contains "$FZF_DEP_OUTPUT" 'missing optional: secret-tool' "dependency checker reports optional cgm support for $label" || return 1
    command rm -rf -- "$FZF_DEP_DIR"
  done
}

test_owned_module_settings() {
  HOME="$tmp_home" "$zsh_bin" -fc '
    source "$1/10-history.zsh"
    [[ $HISTSIZE == 100000 && $SAVEHIST == 100000 && $HISTFILE == "$HOME/.zsh_history" ]] || exit 11
    [[ -o appendhistory && -o sharehistory && -o histignorealldups && -o histfindnodups ]] || exit 12
    [[ -o histignorespace && -o histreduceblanks ]] || exit 13
    ZSH_HISTFILE=$HOME/state/history source "$1/10-history.zsh"
    [[ $HISTFILE == "$HOME/state/history" ]] || exit 23

    source "$1/50-completion.zsh"
    local -a values
    zstyle -a ":completion:*" matcher-list values || exit 14
    [[ "${(j: :)values}" == "m:{a-zA-Z}={A-Za-z}" ]] || exit 15
    zstyle -t ":completion:*" squeeze-slashes || exit 16
    zstyle -s ":completion:*:*:*:*:processes" command process_command || exit 17
    [[ $process_command == *"ps -u"* && $process_command == *"-o pid,user,comm,cmd"* ]] || exit 18

    source "$1/70-globals.zsh"
    (( ! ${+galiases[G]} && ! ${+galiases[L]} && ! ${+galiases[NUL]} )) || exit 19

    ZSH_GLOBAL_ALIASES=1 source "$1/70-globals.zsh"
    [[ ${(v)galiases[G]} == "| grep" ]] || exit 20
    [[ ${(v)galiases[L]} == "| less" ]] || exit 21
    [[ ${(v)galiases[NUL]} == ">/dev/null 2>&1" ]] || exit 22
  ' zsh "$repo_dir"
  assert_status "$?" 0 'history, completion, and global-alias modules retain their owned settings' || return 1
}

test_global_alias_opt_in() {
  HOME="$tmp_home" "$zsh_bin" -fc '
    source "$1/70-globals.zsh"
    (( ! ${+galiases[H]} )) || exit 31
    [[ $(echo H) == H ]] || exit 32

    ZSH_GLOBAL_ALIASES=1 source "$1/70-globals.zsh"
    [[ ${(v)galiases[H]} == "| head" ]] || exit 33
    [[ $(echo '"'"'H'"'"') == H ]] || exit 34
  ' zsh "$repo_dir"
  assert_status "$?" 0 'global aliases stay off by default and quoting keeps tokens literal' || return 1
}

test_lazy_helpers_ignore_aliases() {
  local stderr_file="$tmp_home/lazy-aliases.stderr" output

  output=$(HOME="$tmp_home" ZSH_GLOBAL_ALIASES=1 "$zsh_bin" -fc '
    source "$1/25-theme.zsh"
    source "$1/55-ui-helpers.zsh"
    source "$1/60-functions.zsh"
    source "$1/65-help.zsh"
    source "$1/66-compdefs.zsh"
    source "$1/70-globals.zsh"
    source "$1/80-tips.zsh"
    alias local=false grep=false
    (( ${+galiases[G]} )) || exit 41
    zhelp --plain --all >/dev/null || exit 42
    (( ${+_ZSH_HELP_SUMMARY[G]} && ${+_ZSH_HELP_SUMMARY[NUL]} && ${+_ZSH_HELP_SUMMARY[zhelp]} )) || exit 43
    tips >/dev/null || exit 44
    _zsh_functions_load all || exit 45
    (( $+functions[ft] && $+functions[zdoctor] )) || exit 46
    print -r -- loaded
  ' zsh "$repo_dir" 2>"$stderr_file")
  assert_status "$?" 0 'lazy helpers load without expanding user or global aliases' || return 1
  [[ $output == loaded && ! -s $stderr_file ]] || {
    print -u2 -- 'not ok: lazy helpers stay quiet with aliases enabled'
    command cat -- "$stderr_file" >&2
    return 1
  }
  print -- 'ok: lazy helpers stay quiet with aliases enabled'
}

test_zoxide_init_outcomes() {
  local fakebin="$tmp_home/zoxide-outcomes"
  local mode stdout_file="$tmp_home/zoxide.stdout" stderr_file="$tmp_home/zoxide.stderr" output

  command mkdir -p -- "$fakebin"
  print -r -- '#!/bin/sh
case "$ZOXIDE_TEST_MODE" in
  success) printf "%s\n" "z() { :; }" "__zoxide_zi() { :; }" "zi() { __zoxide_zi \"\$@\"; }" ;;
  fail) printf "%s\n" "generation failed" >&2; exit 7 ;;
  empty) exit 0 ;;
  malformed) printf "%s\n" "if (" ;;
  runtime) printf "%s\n" "z() { :; }" "chpwd_functions+=(half-installed)" "false" ;;
esac' >"$fakebin/zoxide"
  command chmod +x -- "$fakebin/zoxide"

  for mode in success fail empty malformed runtime; do
    ZOXIDE_TEST_MODE=$mode XDG_CACHE_HOME="$tmp_home/zoxide-$mode-cache" \
      PATH="$fakebin:${zsh_bin:h}" "$zsh_bin" -fc '
      source "$1/25-theme.zsh"
      unset _ZO_FZF_OPTS
      precmd_functions=(kept-precmd)
      chpwd_functions=(kept-chpwd)
      source "$1/30-zoxide.zsh"
      print -r -- "z=$+functions[z] zi=$+functions[zi] precmd=${(j:,:)precmd_functions} chpwd=${(j:,:)chpwd_functions} registry=$_ZSH_THEME_REGISTRY_LOADED zo=${+_ZO_FZF_OPTS}"
    ' zsh "$repo_dir" >"$stdout_file" 2>"$stderr_file"
    assert_status "$?" 0 "zoxide $mode fixture sources deterministically" || return 1
    output=$(<"$stdout_file")
    if [[ $mode == success ]]; then
      assert_equals "$output" 'z=1 zi=1 precmd=kept-precmd chpwd=kept-chpwd registry=0 zo=0' 'successful command-mode zoxide init defers finder chrome' || return 1
    else
      assert_equals "$output" 'z=0 zi=0 precmd=kept-precmd chpwd=kept-chpwd registry=0 zo=0' "zoxide $mode leaves no partial integration" || return 1
    fi
    assert_no_output "$stderr_file" "non-interactive zoxide $mode startup stays quiet" || return 1
  done

  local hook_state phase expected expected_hooks
  for mode in success fail empty malformed runtime; do
    for hook_state in absent empty populated; do
      case $hook_state in
        absent) expected_hooks='precmd_set=0 chpwd_set=0 precmd= chpwd=' ;;
        empty) expected_hooks='precmd_set=1 chpwd_set=1 precmd= chpwd=' ;;
        populated) expected_hooks='precmd_set=1 chpwd_set=1 precmd=kept-precmd chpwd=kept-chpwd' ;;
      esac
      if [[ $mode == success ]]; then
        expected="z=1 zi=1 nounset=on $expected_hooks"
      else
        expected="z=0 zi=0 nounset=on $expected_hooks"
      fi
      for phase in cold warm; do
        ZOXIDE_TEST_MODE=$mode XDG_CACHE_HOME="$tmp_home/zoxide-strict-$mode-$hook_state-cache" \
          PATH="$fakebin:${zsh_bin:h}" "$zsh_bin" -fuc '
          source "$1/25-theme.zsh"
          case $2 in
            absent) unset precmd_functions chpwd_functions ;;
            empty) precmd_functions=(); chpwd_functions=() ;;
            populated) precmd_functions=(kept-precmd); chpwd_functions=(kept-chpwd) ;;
          esac
          source "$1/30-zoxide.zsh"
          print -r -- "z=$+functions[z] zi=$+functions[zi] nounset=$options[nounset] precmd_set=${+precmd_functions} chpwd_set=${+chpwd_functions} precmd=${precmd_functions[*]-} chpwd=${chpwd_functions[*]-}"
        ' zsh "$repo_dir" "$hook_state" >"$stdout_file" 2>"$stderr_file"
        assert_status "$?" 0 "strict zoxide $mode with $hook_state hooks sources on $phase startup" || return 1
        output=$(<"$stdout_file")
        assert_equals "$output" "$expected" "strict zoxide $mode preserves $hook_state hooks and NO_UNSET on $phase startup" || return 1
        assert_no_output "$stderr_file" "strict zoxide $mode with $hook_state hooks stays quiet on $phase startup" || return 1
      done
    done
  done
}

test_zoxide_persistent_startup_cache() {
  local case_dir="$tmp_home/zoxide-persistent-cache"
  local fakebin="$case_dir/bin" cache_root="$case_dir/cache"
  local log_file="$case_dir/invocations" stdout_file="$case_dir/stdout" output phase
  local -a cache_files

  command mkdir -p -- "$fakebin"
  print -r -- '#!/bin/sh
printf "%s\n" "$*" >> "$ZOXIDE_TEST_LOG"
printf "%s\n" "z() { :; }" "__zoxide_zi() { :; }" "zi() { __zoxide_zi \"\$@\"; }"' >"$fakebin/zoxide"
  command chmod +x -- "$fakebin/zoxide"

  for phase in cold warm; do
    ZOXIDE_TEST_LOG="$log_file" XDG_CACHE_HOME="$cache_root" \
      PATH="$fakebin:${zsh_bin:h}" "$zsh_bin" -fc '
        source "$1/25-theme.zsh"
        source "$1/30-zoxide.zsh"
        print -r -- "z=$+functions[z] zi=$+functions[zi]"
      ' zsh "$repo_dir" >"$stdout_file" 2>/dev/null
    assert_status "$?" 0 "$phase zoxide cache startup exits cleanly" || return 1
    output=$(<"$stdout_file")
    assert_equals "$output" 'z=1 zi=1' "$phase zoxide cache startup retains integration" || return 1
  done

  assert_matching_lines "$(file_contents "$log_file")" 'init zsh' 1 'warm startup does not regenerate zoxide integration' || return 1
  cache_files=( "$cache_root"/zsh/zoxide/init-*.zsh(N) )
  assert_equals "${#cache_files[@]}" 1 'cold startup creates one validated zoxide cache file' || return 1

  # zoxide bakes _ZO_ECHO and _ZO_RESOLVE_SYMLINKS into its generated code.
  for phase in echo resolve; do
    ZOXIDE_TEST_LOG="$log_file" XDG_CACHE_HOME="$cache_root" \
      _ZO_ECHO=$([[ $phase == echo ]] && print 1) _ZO_RESOLVE_SYMLINKS=$([[ $phase == resolve ]] && print 1) \
      PATH="$fakebin:${zsh_bin:h}" "$zsh_bin" -fc '
        source "$1/25-theme.zsh"
        source "$1/30-zoxide.zsh"
      ' zsh "$repo_dir" >/dev/null 2>&1
    assert_status "$?" 0 "zoxide $phase setting startup exits cleanly" || return 1
  done
  assert_matching_lines "$(file_contents "$log_file")" 'init zsh' 3 'zoxide init settings select separate caches' || return 1
  cache_files=( "$cache_root"/zsh/zoxide/init-*.zsh(N) )
  assert_equals "${#cache_files[@]}" 3 'each zoxide init setting combination has its own cache file' || return 1

  # Publishing a new cache prunes only integrations older than 30 days.
  print -r -- '# stale' >"$cache_root/zsh/zoxide/init-1-stale.zsh"
  print -r -- '# recent' >"$cache_root/zsh/zoxide/init-1-recent.zsh"
  command touch -d '40 days ago' -- "$cache_root/zsh/zoxide/init-1-stale.zsh"
  ZOXIDE_TEST_LOG="$log_file" XDG_CACHE_HOME="$cache_root" _ZO_ECHO=1 _ZO_RESOLVE_SYMLINKS=1 \
    PATH="$fakebin:${zsh_bin:h}" "$zsh_bin" -fc '
      source "$1/25-theme.zsh"
      source "$1/30-zoxide.zsh"
    ' zsh "$repo_dir" >/dev/null 2>&1
  assert_status "$?" 0 'zoxide cache publication with stale files exits cleanly' || return 1
  [[ ! -e $cache_root/zsh/zoxide/init-1-stale.zsh && -e $cache_root/zsh/zoxide/init-1-recent.zsh ]]
  assert_status "$?" 0 'zoxide cache publication prunes only stale integrations' || return 1
  cache_files=( "$cache_root"/zsh/zoxide/init-*.zsh(N) )
  assert_equals "${#cache_files[@]}" 5 'zoxide cache pruning keeps current and recent integrations' || return 1
}

test_fzf_partial_integration_rollback() {
  local root="$tmp_home/fzf-partial" output
  command mkdir -p -- "$root"
  print -r -- 'fzf-file-widget() { print replaced; }
fzf-cd-widget() { :; }
__fzf_comprun() { :; }
zle -N fzf-file-widget
zle -N fzf-cd-widget
bindkey -M emacs "^T" fzf-file-widget
bindkey -M viins "^X" fzf-cd-widget
bindkey -N fixture_new_map
unfunction _fzf_saved_fixture
zle -D fzf-completion
fzf_default_completion=changed
export FZF_DEFAULT_OPTS=changed
false' > "$root/partial.zsh"
  output=$("$zsh_bin" -dfi -c '
    source "$1/40-fzf.zsh"
    fzf-file-widget() { print original; }
    zle -N fzf-file-widget
    _fzf_saved_fixture() { :; }
    zle -A expand-or-complete fzf-completion
    bindkey -M emacs "^Y" fzf-phantom-widget
    before_emacs=$(bindkey -M emacs "^T")
    before_viins=$(bindkey -M viins "^X")
    before_alias=$(bindkey -lL)
    export FZF_DEFAULT_OPTS=original-options
    _fzf_activate_integration_file "$2" /fixture/fzf 0.70.0
    rc=$?
    [[ $(bindkey -M emacs "^T") == "$before_emacs" && $(bindkey -M viins "^X") == "$before_viins" ]] || exit 10
    [[ $(bindkey -lL) == "$before_alias" ]] || exit 11
    [[ $widgets[fzf-file-widget] == user:fzf-file-widget && ! ${+widgets[fzf-cd-widget]} -eq 1 ]] || exit 12
    [[ $+functions[_fzf_saved_fixture] == 1 && $widgets[fzf-completion] == builtin ]] || exit 13
    print -r -- "rc=$rc original=$(fzf-file-widget) cd=$+functions[fzf-cd-widget] completion=$+functions[__fzf_comprun] opts=$FZF_DEFAULT_OPTS default=${+fzf_default_completion}"
  ' zsh "$repo_dir" "$root/partial.zsh" 2>/dev/null)
  assert_status "$?" 0 'partial fzf rollback restores widgets, keymaps and aliases' || return 1
  assert_equals "$output" 'rc=1 original=original cd=0 completion=0 opts=original-options default=0' 'partial fzf rollback restores functions and option presence' || return 1
}

test_fzf_phantom_widget_activation() {
  local root="$tmp_home/fzf-phantom" output
  command mkdir -p -- "$root"
  print -r -- '_FZF_CACHE_LOADED_SCHEMA=$_FZF_CACHE_SCHEMA
_FZF_CACHE_LOADED_VERSION=0.70.0
_FZF_CACHE_LOADED_STATUS=0
fzf-file-widget() { :; }
zle -N fzf-file-widget' > "$root/success.zsh"
  output=$("$zsh_bin" -dfi -c '
    source "$1/40-fzf.zsh"
    bindkey -M emacs "^T" fzf-file-widget
    zle -D fzf-file-widget 2>/dev/null
    _fzf_wrap_generated_entry_points() { :; }
    _fzf_export_config() { return 0; }
    _fzf_activate_integration_file "$2" /fixture/fzf 0.70.0 || exit 10
    [[ $widgets[fzf-file-widget] == user:fzf-file-widget ]] || exit 11
    print -r -- "state=$_FZF_STATE binding=$(bindkey -M emacs "^T")"
  ' zsh "$repo_dir" "$root/success.zsh" 2>"$root/stderr")
  assert_status "$?" 0 'phantom fzf widget does not abort successful activation' || return 1
  assert_contains "$output" 'state=ready' 'phantom activation reaches ready state' || return 1
  assert_equals "$(file_contents "$root/stderr")" '' 'phantom activation emits no widget errors' || return 1
}

test_zoxide_rejected_cache_directory() {
  local case_dir="$tmp_home/zoxide-rejected-cache"
  local fakebin="$case_dir/bin" cache_root="$case_dir/cache" shared="$case_dir/shared"
  local fallback="$case_dir/fallback" output mode
  local -a leftovers
  command mkdir -p -- "$fakebin" "$cache_root/zsh" "$shared" "$fallback"
  command ln -s -- "$shared" "$cache_root/zsh/zoxide"
  print -r -- '#!/bin/sh
printf "%s\n" "z() { :; }" "__zoxide_zi() { :; }" "zi() { __zoxide_zi \"\$@\"; }"
[ "$ZOXIDE_TEST_MODE" = runtime ] && printf "%s\n" "return 1"
exit 0' > "$fakebin/zoxide"
  command chmod +x -- "$fakebin/zoxide"
  for mode in success runtime; do
    output=$(ZOXIDE_TEST_MODE=$mode XDG_CACHE_HOME="$cache_root" TMPDIR="$fallback" \
      PATH="$fakebin:${zsh_bin:h}" "$zsh_bin" -fc '
        source "$1/30-zoxide.zsh"
        _zsh_zoxide_cache_file_for_path "${commands[zoxide]:A}"
        [[ -e $REPLY ]] || print missing
        print -r -- "z=$+functions[z]"
        # A rejected directory must never be used for failure cleanup either.
        print -r -- sentinel >| "$REPLY"
        source "$1/30-zoxide.zsh"
        print -r -- "sentinel=$(<$REPLY)"
      ' zsh "$repo_dir" 2>/dev/null)
    assert_status "$?" 0 "$mode rejected cache fixture completes" || return 1
    assert_contains "$output" missing "$mode does not publish in rejected directory" || return 1
    if [[ $mode == success ]]; then
      assert_contains "$output" 'z=1' 'private fallback initializes valid integration' || return 1
    else
      assert_contains "$output" 'z=0' 'failed private fallback rolls back integration' || return 1
    fi
    assert_contains "$output" 'sentinel=sentinel' "$mode leaves rejected cache files untouched" || return 1
    leftovers=( "$fallback"/*(N) )
    assert_equals "${#leftovers}" 0 "$mode removes fallback files" || return 1
    command rm -f -- "$shared"/*(N)
  done
}

main() {
  local -a high_risk_aliases
  local high_risk_alias_setup

  command mkdir -p "$tmp_home/.config" || { print -u2 -- 'fatal: mkdir failed for temp HOME'; return 1; }
  ln -s "$repo_dir" "$tmp_home/.config/zsh" || { print -u2 -- 'fatal: failed to link repo into temp HOME'; return 1; }

  high_risk_aliases=(
    'alias gcount="git shortlog --summary --numbered"'
    'alias gitcount="git shortlog --summary --numbered"'
    'alias gst="git status"'
    'alias grt="cd repo-root"'
  )
  high_risk_alias_setup=$(printf '%s\n' "${high_risk_aliases[@]}")

  run_init_case 'clean init smoke test' || return 1
  run_init_case 'high-risk alias init smoke test' "$high_risk_alias_setup" || return 1
  test_runner_signal_exit || return 1
  test_runner_syntax_loop || return 1
  test_global_alias_opt_in || return 1
  test_lazy_helpers_ignore_aliases || return 1
  test_owned_module_settings || return 1
  test_zoxide_init_outcomes || return 1
  test_zoxide_persistent_startup_cache || return 1
  test_zoxide_rejected_cache_directory || return 1
  test_glob_policy || return 1
  test_extended_glob_stays_off || return 1
  test_batcat_backs_the_bcat_alias || return 1
  test_bcat_alias_flags || return 1
  test_benchmark_keeps_real_history || return 1
  test_fzf_startup_gate || return 1
  test_fzf_persistent_startup_cache || return 1
  test_fzf_quiet_startup_modes || return 1
  test_fzf_runtime_guards || return 1
  test_fzf_partial_integration_rollback || return 1
  test_fzf_phantom_widget_activation || return 1
  test_fzf_path_cache || return 1
  test_fzf_wrapper_names || return 1
  test_fzf_nested_shell_options || return 1
  test_fzf_generated_guards || return 1
  test_fzf_theme_option_refresh || return 1
  test_fzf_dependency_checker || return 1
  test_checkupdates_dependency_checker || return 1
}

main "$@"
