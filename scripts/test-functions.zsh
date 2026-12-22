#!/usr/bin/env zsh

set -u

# These checks read non-ASCII text. Use a UTF-8 locale if the caller has none.
[[ ${(L)${LC_ALL:-${LC_CTYPE:-${LANG:-}}}} == *utf(-|)8* ]] || export LC_ALL=C.UTF-8

repo_dir=${0:A:h:h}
tmp_dir=$(mktemp -d) || { print -u2 -- 'fatal: mktemp failed'; exit 1; }
[ -n "$tmp_dir" ] || { print -u2 -- 'fatal: mktemp returned an empty path'; exit 1; }

cleanup() {
  command rm -rf -- "$tmp_dir"
}

trap cleanup EXIT INT TERM

assert_status() {
  local actual=$1 expected=$2 label=$3

  if [[ $actual != "$expected" ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "expected status: $expected"
    print -u2 -- "actual status: $actual"
    return 1
  fi

  print -- "ok: $label"
}

assert_contains() {
  local haystack=$1 needle=$2 label=$3

  if [[ $haystack != *$needle* ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "missing: $needle"
    print -u2 -- "output: $haystack"
    return 1
  fi

  print -- "ok: $label"
}

assert_not_contains() {
  local haystack=$1 needle=$2 label=$3

  if [[ $haystack == *$needle* ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "unexpected: $needle"
    print -u2 -- "output: $haystack"
    return 1
  fi

  print -- "ok: $label"
}

# REPLY is $1 without SGR colour sequences.
strip_sgr_reply() {
  setopt localoptions extendedglob
  REPLY=${(S)1//$'\e'\[[0-9;]#m/}
}

assert_equals() {
  local actual=$1 expected=$2 label=$3

  if [[ $actual != "$expected" ]]; then
    print -u2 -- "not ok: $label"
    print -u2 -- "expected: $expected"
    print -u2 -- "actual: $actual"
    return 1
  fi

  print -- "ok: $label"
}

assert_safe_output_file() {
  emulate -L zsh
  setopt MULTIBYTE

  local file=$1 label=$2
  local content char
  integer index code

  content=$(<"$file")
  for (( index = 1; index <= ${#content}; index++ )); do
    char=${content[$index]}
    printf -v code '%d' "'$char"

    if (( (code >= 0 && code <= 9) || (code >= 11 && code <= 31) || code == 127 || (code >= 128 && code <= 159) )); then
      print -u2 -- "not ok: $label"
      printf 'unsafe codepoint: U+%04X\n' "$code" >&2
      return 1
    fi
  done

  print -- "ok: $label"
}

assert_missing_arg_usage() {
  local command_name=$1 expected_usage=$2
  local stdout_file="$tmp_dir/${command_name}.missing.stdout"
  local stderr_file="$tmp_dir/${command_name}.missing.stderr"
  local output rc

  "$command_name" >"$stdout_file" 2>"$stderr_file"
  rc=$?
  assert_status "$rc" 1 "$command_name rejects a missing argument under NOUNSET" || return 1
  assert_equals "$(<"$stdout_file")" '' "$command_name keeps missing-argument errors off stdout" || return 1
  output=$(<"$stderr_file")
  assert_contains "$output" "$expected_usage" "$command_name prints usage under NOUNSET" || return 1
}

test_missing_arguments() {
  assert_missing_arg_usage extract 'Usage: extract [--keep] [--destination <dir>] <file>' || return 1
  assert_missing_arg_usage mkcd 'Usage: mkcd <directory>' || return 1
  assert_missing_arg_usage ff 'Usage: ff [--pick] [--hidden|--no-hidden] [--no-ignore] [--follow|--no-follow] <pattern> [path]' || return 1
  assert_missing_arg_usage ft 'Usage: ft [--pick] [--hidden] [--no-ignore] [--follow] [--fixed-strings] [--ignore-case] [--word-regexp] <pattern> [path]' || return 1
  assert_missing_arg_usage headers 'Usage: headers <url>' || return 1
  assert_missing_arg_usage peek 'Usage: peek <file>' || return 1
}

test_local_emulation_and_leading_dash_operands() {
  local command_name archive_name tool original_dir=$PWD
  local fixture_dir="$tmp_dir/leading-operands"
  local fakebin="$tmp_dir/leading-fakebin"
  local gunzip_log="$tmp_dir/gunzip-args"
  local old_path=$PATH output
  local EXTRACT_TEST_LOG=$gunzip_log

  for command_name in extract mkcd ff ft fkill headers peek croot gitcount; do
    assert_contains "${functions[$command_name]}" 'emulate -L zsh' "$command_name isolates caller shell options" || return 1
    (
      setopt KSH_ARRAYS SH_WORD_SPLIT NO_UNSET
      builtin cd -- "$tmp_dir" || exit 2
      "$command_name" >/dev/null 2>&1
    )
    assert_status "$?" 1 "$command_name remains stable under hostile caller options" || return 1
  done

  command mkdir -p -- "$fixture_dir" "$fakebin"
  builtin cd -- "$fixture_dir" || return 1
  mkcd -created || {
    builtin cd -- "$original_dir"
    return 1
  }
  assert_equals "$PWD" "$fixture_dir/-created" 'mkcd accepts a leading-dash directory name' || {
    builtin cd -- "$original_dir"
    return 1
  }

  builtin cd -- "$fixture_dir" || return 1
  mkcd - && assert_equals "$PWD" "$fixture_dir/-" 'mkcd enters a directory named - rather than the previous directory' || {
    builtin cd -- "$original_dir"
    return 1
  }
  builtin cd -- "$fixture_dir" || return 1
  mkcd +1 && assert_equals "$PWD" "$fixture_dir/+1" 'mkcd enters a directory named +1 rather than a directory stack entry' || {
    builtin cd -- "$original_dir"
    return 1
  }
  builtin cd -- "$fixture_dir" || return 1
  command mkdir -p -- "$fixture_dir/elsewhere/sibling"
  CDPATH="$fixture_dir/elsewhere" mkcd sibling && assert_equals "$PWD" "$fixture_dir/sibling" 'mkcd enters the directory it created even when CDPATH has the same name' || {
    builtin cd -- "$original_dir"
    return 1
  }

  builtin cd -- "$fixture_dir" || return 1
  command mkdir -- -scan
  print -r -- data > -scan/file.txt
  output=$(bigfiles -scan 1) || return 1
  assert_contains "$output" 'file.txt' 'bigfiles canonicalizes a leading-dash target before find' || return 1

  builtin cd -- "$fixture_dir" || return 1
  local -a archive_names=(
    -archive.tar.bz2 -archive.tar.gz -archive.tar.xz -archive.tar.zst
    -archive.bz2 -archive.rar -archive.gz -archive.tar -archive.zip
    -archive.Z -archive.7z
  )
  for tool in tar bunzip2 unrar gunzip unzip uncompress 7z; do
    print -r -- '#!/bin/sh
last=
for argument in "$@"; do last=$argument; done
printf "%s\n" "$last" > "$EXTRACT_TEST_LOG"' >"$fakebin/$tool"
    command chmod +x -- "$fakebin/$tool"
  done
  PATH="$fakebin:$old_path"
  export EXTRACT_TEST_LOG
  rehash
  for archive_name in "${archive_names[@]}"; do
    : >"./$archive_name"
    extract -- "$archive_name" || {
      PATH=$old_path
      rehash
      builtin cd -- "$original_dir"
      return 1
    }
    assert_equals "$(<"$gunzip_log")" "$fixture_dir/$archive_name" "extract safely normalizes $archive_name" || return 1
  done
  PATH=$old_path
  rehash
  builtin cd -- "$original_dir"
}

test_usage_temp_cleanup() {
  local fixture_dir="$tmp_dir/usage-cleanup"
  local fakebin="$tmp_dir/usage-cleanup-bin"
  local old_path=$PATH old_tmpdir=${TMPDIR-} output rc
  integer had_tmpdir=${+TMPDIR}
  local -a leftovers

  command mkdir -p -- "$fixture_dir/entry" "$fakebin"
  print -r -- '#!/bin/sh
exit 7' >"$fakebin/du"
  print -r -- '#!/bin/sh
exit 7' >"$fakebin/find"
  command chmod +x -- "$fakebin/du" "$fakebin/find"
  PATH="$fakebin:$old_path"
  TMPDIR=$tmp_dir
  rehash

  output=$(dusage "$fixture_dir" 5 2>&1)
  rc=$?
  assert_status "$rc" 7 'dusage preserves a failed scan status' || return 1
  leftovers=( "$tmp_dir"/dusage.*(N) )
  assert_equals "${#leftovers[@]}" 0 'dusage removes every temporary file after scan failure' || return 1

  output=$(bigfiles "$fixture_dir" 5 2>&1)
  rc=$?
  assert_status "$rc" 7 'bigfiles preserves a failed find status' || return 1
  leftovers=( "$tmp_dir"/bigfiles.*(N) )
  assert_equals "${#leftovers[@]}" 0 'bigfiles removes every temporary file after scan failure' || return 1

  PATH=$old_path
  rehash
  if (( had_tmpdir )); then
    TMPDIR=$old_tmpdir
  else
    unset TMPDIR
  fi
}

test_usage_partial_scan() {
  local fixture_dir="$tmp_dir/usage-partial"
  local fakebin="$tmp_dir/usage-partial-bin"
  local old_path=$PATH output stdout_part stderr_part rc
  local stdout_file="$tmp_dir/usage-partial.stdout" stderr_file="$tmp_dir/usage-partial.stderr"
  local -a leftovers

  command mkdir -p -- "$fixture_dir/entry" "$fixture_dir/tree" "$fakebin"
  print -r -- 'data' >"$fixture_dir/tree/file.txt"

  # dusage: fake du emits one valid record then fails.
  print -r -- "#!/bin/sh
printf '4\t$fixture_dir/entry\0'
exit 1" >"$fakebin/du"
  command chmod +x -- "$fakebin/du"
  PATH="$fakebin:$old_path"
  rehash

  dusage "$fixture_dir" 5 >"$stdout_file" 2>"$stderr_file"; rc=$?
  output=$(<"$stdout_file"); stderr_part=$(<"$stderr_file")
  assert_status "$rc" 1 'dusage returns failure on a partial scan' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$output" 'entry' 'dusage preserves partial results' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$stderr_part" 'incomplete scan' 'dusage reports an incomplete scan on stderr' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$stderr_part" 'du exit 1' 'dusage names the failed scan tool' || { PATH=$old_path; rehash; return 1; }
  leftovers=( "$tmp_dir"/dusage.*(N) )
  assert_equals "${#leftovers[@]}" 0 'dusage cleans up after a partial scan' || { PATH=$old_path; rehash; return 1; }

  # bigfiles: real find with failing du still preserves partial results.
  bigfiles "$fixture_dir/tree" 5 >"$stdout_file" 2>"$stderr_file"; rc=$?
  output=$(<"$stdout_file"); stderr_part=$(<"$stderr_file")
  assert_status "$rc" 1 'bigfiles returns failure when du is incomplete' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$stderr_part" 'incomplete scan' 'bigfiles reports du failure on stderr' || { PATH=$old_path; rehash; return 1; }

  command rm -f -- "$fakebin/du"
  print -r -- "#!/bin/sh
printf '%s\0' \"$fixture_dir/tree/file.txt\"
exit 1" >"$fakebin/find"
  command chmod +x -- "$fakebin/find"
  rehash

  bigfiles "$fixture_dir/tree" 5 >"$stdout_file" 2>"$stderr_file"; rc=$?
  output=$(<"$stdout_file"); stderr_part=$(<"$stderr_file")
  assert_status "$rc" 1 'bigfiles returns failure when find is incomplete' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$output" 'file.txt' 'bigfiles preserves results when find is incomplete' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$stderr_part" 'find exit 1' 'bigfiles names the failed find scan' || { PATH=$old_path; rehash; return 1; }
  leftovers=( "$tmp_dir"/bigfiles.*(N) )
  assert_equals "${#leftovers[@]}" 0 'bigfiles cleans up after a partial find scan' || { PATH=$old_path; rehash; return 1; }

  command rm -f -- "$fakebin/find" "$fakebin/du"
  print -r -- "#!/bin/sh
printf '4\t$fixture_dir/entry\0'
exit 1" >"$fakebin/du"
  command chmod +x -- "$fakebin/du"
  rehash

  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  functions[_ui_term_height]='print -r -- 30'
  dusage "$fixture_dir" 5 >"$stdout_file" 2>"$stderr_file"; rc=$?
  output=$(<"$stdout_file"); stderr_part=$(<"$stderr_file")
  functions[_ui_plain_mode]='return 0'
  unset 'functions[_ui_term_width_reply]' 'functions[_ui_term_height]'
  source "$repo_dir/55-ui-helpers.zsh"
  functions[_ui_plain_mode]='return 0'
  assert_status "$rc" 1 'dusage rich mode returns failure on a partial scan' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$output" 'incomplete scan' 'dusage rich output carries the partial state' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$output" '(incomplete scan)' 'dusage rich footer marks the partial state' || { PATH=$old_path; rehash; return 1; }
  assert_contains "$stderr_part" 'incomplete scan' 'dusage rich mode keeps the stderr diagnostic' || { PATH=$old_path; rehash; return 1; }

  PATH=$old_path
  rehash
}

test_usage_signal_cleanup() {
  emulate -L zsh
  setopt localtraps

  if ! zmodload zsh/zselect 2>/dev/null; then
    print -- 'ok: usage signal cleanup skipped without zsh/zselect'
    return 0
  fi

  local fixture_dir="$tmp_dir/usage-signal"
  local fakebin="$tmp_dir/usage-signal-bin"
  local old_path=$PATH old_tmpdir=${TMPDIR-}
  local started="$tmp_dir/usage-signal-started"
  local release="$tmp_dir/usage-signal-release"
  local status_file="$tmp_dir/usage-signal-status"
  local worker_pid rc
  integer had_tmpdir=${+TMPDIR} ticks
  local -a leftovers

  command mkdir -p -- "$fixture_dir/entry" "$fakebin"
  print -r -- '#!/bin/sh
: > "$USAGE_SIGNAL_STARTED"
while [ ! -e "$USAGE_SIGNAL_RELEASE" ]; do :; done
exit 0' >"$fakebin/du"
  command chmod +x -- "$fakebin/du"

  PATH="$fakebin:$old_path"
  TMPDIR=$tmp_dir
  export USAGE_SIGNAL_STARTED=$started USAGE_SIGNAL_RELEASE=$release
  rehash

  (dusage "$fixture_dir" 5 >/dev/null 2>&1; rc=$?; print -r -- "$rc" >"$status_file"; exit $rc) &
  worker_pid=$!
  ticks=0
  while [[ ! -e $started ]] && (( ticks < 100 )); do
    zselect -t 1
    (( ticks++ ))
  done
  [[ -e $started ]] || return 1
  kill -INT "$worker_pid"
  : >"$release"
  wait "$worker_pid" 2>/dev/null
  rc=$?
  assert_status "$rc" 130 'dusage preserves SIGINT status' || return 1
  assert_equals "$(<"$status_file")" 130 'dusage returns SIGINT status from its function body' || return 1
  leftovers=( "$tmp_dir"/dusage.*(N) )
  assert_equals "${#leftovers[@]}" 0 'dusage removes temporary files after SIGINT' || return 1

  command rm -f -- "$started" "$release" "$status_file"
  (dusage "$fixture_dir" 5 >/dev/null 2>&1; rc=$?; print -r -- "$rc" >"$status_file"; exit $rc) &
  worker_pid=$!
  ticks=0
  while [[ ! -e $started ]] && (( ticks < 100 )); do
    zselect -t 1
    (( ticks++ ))
  done
  [[ -e $started ]] || return 1
  kill -HUP "$worker_pid"
  : >"$release"
  wait "$worker_pid" 2>/dev/null
  rc=$?
  assert_status "$rc" 129 'dusage preserves SIGHUP status' || return 1
  assert_equals "$(<"$status_file")" 129 'dusage returns SIGHUP status from its function body' || return 1
  leftovers=( "$tmp_dir"/dusage.*(N) )
  assert_equals "${#leftovers[@]}" 0 'dusage removes temporary files after SIGHUP' || return 1

  command rm -f -- "$started" "$release" "$status_file" "$fakebin/du"
  print -r -- '#!/bin/sh
: > "$USAGE_SIGNAL_STARTED"
while [ ! -e "$USAGE_SIGNAL_RELEASE" ]; do :; done
exit 0' >"$fakebin/find"
  command chmod +x -- "$fakebin/find"
  rehash

  (bigfiles "$fixture_dir" 5 >/dev/null 2>&1; rc=$?; print -r -- "$rc" >"$status_file"; exit $rc) &
  worker_pid=$!
  ticks=0
  while [[ ! -e $started ]] && (( ticks < 100 )); do
    zselect -t 1
    (( ticks++ ))
  done
  [[ -e $started ]] || return 1
  kill -TERM "$worker_pid"
  : >"$release"
  wait "$worker_pid" 2>/dev/null
  rc=$?
  assert_status "$rc" 143 'bigfiles preserves SIGTERM status' || return 1
  assert_equals "$(<"$status_file")" 143 'bigfiles returns SIGTERM status from its function body' || return 1
  leftovers=( "$tmp_dir"/bigfiles.*(N) )
  assert_equals "${#leftovers[@]}" 0 'bigfiles removes temporary files after SIGTERM' || return 1

  PATH=$old_path
  rehash
  if (( had_tmpdir )); then
    TMPDIR=$old_tmpdir
  else
    unset TMPDIR
  fi
  unset USAGE_SIGNAL_STARTED USAGE_SIGNAL_RELEASE
}

test_dusage_oversized_operand_set() {
  emulate -L zsh

  local fixture_dir="$tmp_dir/dusage-oversized"
  local path_segment='segment-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx-'
  local file_component='operand-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx-'
  integer depth index rc aggregate_bytes arg_max operand_count operand_bytes

  command mkdir -p -- "$fixture_dir"
  for (( depth = 1; depth <= 14; depth++ )); do
    fixture_dir+="/${path_segment}${depth}"
    command mkdir -- "$fixture_dir" || return 1
  done
  arg_max=$(command getconf ARG_MAX) || return 1
  operand_bytes=$(( ${#fixture_dir} + ${#file_component} + 4 ))
  operand_count=$(( arg_max / operand_bytes + 2 ))

  for (( index = 1; index <= operand_count; index++ )); do
    print -rn -- "$fixture_dir/${file_component}${index}"$'\0'
  done | command xargs -0 touch -- || return 1

  aggregate_bytes=$(( operand_count * operand_bytes ))
  (( aggregate_bytes > arg_max )) || return 1

  dusage "$fixture_dir" 1 >/dev/null
  rc=$?
  assert_status "$rc" 0 'dusage completes with an operand set larger than ARG_MAX' || return 1
}

test_path_empty_entries() {
  local output_file="$tmp_dir/path-output"
  local old_path=$PATH entry
  local -a actual

  PATH=:/bin::/usr/bin:
  path >"$output_file"
  PATH=$old_path

  while IFS= read -r entry; do
    actual+=("$entry")
  done <"$output_file"

  assert_equals "${#actual[@]}" 5 'path preserves every PATH component' || return 1
  assert_equals "${actual[1]}" '' 'path preserves a leading current-directory component' || return 1
  assert_equals "${actual[2]}" '/bin' 'path preserves the first named component' || return 1
  assert_equals "${actual[3]}" '' 'path preserves an interior current-directory component' || return 1
  assert_equals "${actual[4]}" '/usr/bin' 'path preserves the second named component' || return 1
  assert_equals "${actual[5]}" '' 'path preserves a trailing current-directory component' || return 1
}

test_control_character_paths() {
  local fixture_dir="$tmp_dir/"$'target-\e-λ'
  local plain_dusage="$tmp_dir/dusage-plain.out"
  local plain_bigfiles="$tmp_dir/bigfiles-plain.out"
  local plain_path="$tmp_dir/path-plain.out"
  local rich_dusage="$tmp_dir/dusage-rich.out"
  local rich_bigfiles="$tmp_dir/bigfiles-rich.out"
  local rich_path="$tmp_dir/path-rich.out"
  local stripped="$tmp_dir/rich-stripped.out"
  local filename output old_path=$PATH safe truncated
  integer token_index
  local -a filenames safe_tokens safe_labels
  local -a output_lines

  command mkdir -p -- "$fixture_dir"
  filenames=(
    $'esc-\e[31m-red.txt'
    $'bel-\a-ring.txt'
    $'backspace-\b-hide.txt'
    $'del-\x7f-delete.txt'
    $'newline-\n-row.txt'
    $'carriage-\r-return.txt'
    $'tab-\t-column.txt'
    $'form-\f-feed.txt'
    $'vertical-\v-tab.txt'
    $'other-\x01-control.txt'
    $'c1-\u0085-control.txt'
    'unicode-λ-雪.txt'
  )

  for filename in "${filenames[@]}"; do
    print -r -- 'fixture data' >"$fixture_dir/$filename"
  done

  dusage "$fixture_dir" 50 >"$plain_dusage"
  assert_status "$?" 0 'dusage renders hostile plain paths successfully' || return 1
  output=$(<"$plain_dusage")
  output_lines=( "${(f)output}" )
  assert_equals "${#output_lines[@]}" "${#filenames[@]}" 'dusage keeps every hostile filename on one plain output row' || return 1
  assert_safe_output_file "$plain_dusage" 'dusage plain output contains no active control data' || return 1

  bigfiles "$fixture_dir" 50 >"$plain_bigfiles"
  assert_status "$?" 0 'bigfiles renders hostile plain paths successfully' || return 1
  output=$(<"$plain_bigfiles")
  output_lines=( "${(f)output}" )
  assert_equals "${#output_lines[@]}" "${#filenames[@]}" 'bigfiles keeps every hostile filename on one plain output row' || return 1
  assert_safe_output_file "$plain_bigfiles" 'bigfiles plain output contains no active control data' || return 1

  output="$(<"$plain_dusage")"$'\n'"$(<"$plain_bigfiles")"
  safe_tokens=( '\e' '\a' '\b' '\x7f' '\n' '\r' '\t' '\f' '\v' '\x01' '\x85' 'unicode-λ-雪.txt' 'target-\e-λ' )
  safe_labels=( ESC BEL backspace DEL newline 'carriage return' tab 'form feed' 'vertical tab' 'other C0' C1 Unicode 'hostile target' )
  for (( token_index = 1; token_index <= ${#safe_tokens[@]}; token_index++ )); do
    assert_contains "$output" "${safe_tokens[$token_index]}" "filesystem output preserves ${safe_labels[$token_index]} safely" || return 1
  done

  PATH="$fixture_dir:$tmp_dir/"$'path-\a-entry'":/bin"
  path >"$plain_path"
  PATH=$old_path
  output=$(<"$plain_path")
  assert_contains "$output" 'target-\e-λ' 'path sanitizes its hostile target entry' || return 1
  assert_contains "$output" 'path-\a-entry' 'path renders BEL as a visible escape' || return 1
  assert_safe_output_file "$plain_path" 'path plain output contains no active control data' || return 1

  safe=$(_ui_safe_text $'plain λ 雪')
  assert_equals "$safe" 'plain λ 雪' 'safe-text helper preserves ordinary Unicode' || return 1
  safe=$(_ui_safe_text $'123456\eABCDEFGHIJKLMNO')
  truncated=$(_ui_safe_truncate_reply 17 "$safe"; print -r -- "$REPLY")
  assert_equals "$truncated" '123456...IJKLMNO' 'safe truncation never splits a short visible escape' || return 1
  safe=$(_ui_safe_text $'1234\x7fABCDEFGHIJKLMNO')
  truncated=$(_ui_safe_truncate_reply 17 "$safe"; print -r -- "$REPLY")
  assert_equals "$truncated" '1234...IJKLMNO' 'safe truncation never splits a hexadecimal escape' || return 1
  assert_not_contains "$truncated" '\x...' 'safe truncation emits no partial hexadecimal escape' || return 1

  (
    functions[_ui_plain_mode]='return 1'
    functions[_ui_term_width_reply]='REPLY=60'
    functions[_ui_term_height]='print -r -- 100'
    functions[_ui_color]='printf "\e[35m"'
    functions[_ui_reset]='printf "\e[0m"'
    functions[_ui_bold]=':'
    functions[_ui_icon]='print -nr -- "$2"'
    dusage "$fixture_dir" 50
  ) >"$rich_dusage"
  assert_status "$?" 0 'dusage renders hostile rich paths successfully' || return 1

  (
    functions[_ui_plain_mode]='return 1'
    functions[_ui_term_width_reply]='REPLY=60'
    functions[_ui_term_height]='print -r -- 100'
    functions[_ui_color]='printf "\e[35m"'
    functions[_ui_reset]='printf "\e[0m"'
    functions[_ui_bold]=':'
    functions[_ui_icon]='print -nr -- "$2"'
    bigfiles "$fixture_dir" 50
  ) >"$rich_bigfiles"
  assert_status "$?" 0 'bigfiles renders hostile rich paths successfully' || return 1

  (
    functions[_ui_plain_mode]='return 1'
    functions[_ui_term_width_reply]='REPLY=60'
    functions[_ui_color]='printf "\e[35m"'
    functions[_ui_reset]='printf "\e[0m"'
    functions[_ui_bold]=':'
    functions[_ui_icon]='print -nr -- "$2"'
    PATH="$fixture_dir:$tmp_dir/"$'path-\a-entry'":/bin"
    path
  ) >"$rich_path"
  assert_status "$?" 0 'path renders hostile rich entries successfully' || return 1

  for filename in "$rich_dusage" "$rich_bigfiles" "$rich_path"; do
    output=$(<"$filename")
    assert_contains "$output" $'\e[35m' "${filename:t} contains the expected UI styling" || return 1
    assert_not_contains "$output" $'\e[31m' "${filename:t} does not activate filename-provided styling" || return 1
    command sed $'s/\033\\[35m//g; s/\033\\[0m//g' "$filename" >"$stripped"
    assert_safe_output_file "$stripped" "${filename:t} is safe after expected UI styling is removed" || return 1
  done
}

test_sanitizer_ascii_fast_path() (
  local locale value char escaped expected long=''
  integer code calls=0
  # All byte-range controls, plus printable Unicode and invalid UTF-8.
  for locale in C.UTF-8; do
    local LC_ALL=$locale
    for (( code=0; code<=159; code++ )); do
      builtin printf -v escaped '\\u%04x' "$code"
      builtin printf -v char '%b' "$escaped"
      case $code in
        7) expected='\a';; 8) expected='\b';; 9) expected='\t';;
        10) expected='\n';; 11) expected='\v';; 12) expected='\f';;
        13) expected='\r';; 27) expected='\e';;
        *)
          if (( code < 32 || code == 127 || (code >= 128 && code <= 159) )); then
            builtin printf -v expected '\\x%02x' "$code"
          else expected=$char
          fi ;;
      esac
      _ui_safe_text_reply "a${char}b"
      [[ $REPLY == "a${expected}b" ]] || {
        print -u2 -- "not ok: sanitizer control $code in $locale"
        return 1
      }
    done
  done
  LC_ALL=C.UTF-8
  for value in '' 'short ASCII ~' 'é雪😀' $'e\u0301' $'a\xffb'; do
    _ui_safe_text_reply "$value"
    [[ $REPLY == "$value" ]] || return 1
  done
  printf() { (( calls++ )); builtin printf "$@"; }
  for locale in C C.UTF-8; do
    LC_ALL=$locale
    for value in '' 'short' "${(l:4096::x:)long}"; do
      _ui_safe_text_reply "$value"
      [[ $REPLY == "$value" ]] || return 1
    done
  done
  (( calls == 0 )) || return 1
  _ui_safe_text_reply '雪'
  (( calls > 0 )) || return 1
  print -- 'ok: sanitizer ASCII skips character conversion; controls, Unicode, and invalid bytes retain output'
)

test_display_width() {
  local width padded truncated

  _ui_display_width 'hello'
  assert_equals "$REPLY" 5 'narrow text measures one cell per character' || return 1
  _ui_display_width 'a雪b'
  assert_equals "$REPLY" 4 'wide CJK characters measure two cells' || return 1
  _ui_display_width $'e\u0301'
  assert_equals "$REPLY" 1 'combining marks add no cells' || return 1
  _ui_display_width $'क\u094D'
  assert_equals "$REPLY" 1 'Devanagari nonspacing marks add no cells' || return 1
  _ui_display_width $'x\U0001E944'
  assert_equals "$REPLY" 1 'supplementary-plane combining marks add no cells' || return 1
  _ui_display_width '\n'
  assert_equals "$REPLY" 2 'sanitized visible escapes measure their shown cells' || return 1

  _ui_truncate_reply 5 $'abcd雪\u0301'
  assert_not_contains "$REPLY" $'.\u0301' 'truncation does not attach orphan marks to the marker' || return 1

  _ui_char_width 0x41
  assert_equals "$REPLY" 1 'ASCII measures one cell' || return 1
  _ui_char_width 0x4E00
  assert_equals "$REPLY" 2 'CJK Unified Ideographs measure two cells' || return 1
  _ui_char_width 0x0301
  assert_equals "$REPLY" 0 'combining code points measure zero cells' || return 1
  assert_not_contains "${functions[_ui_display_width]}" 'command ' 'cell measurement spawns no subprocesses' || return 1
  assert_not_contains "${functions[_ui_char_width]}" 'command ' 'cell lookup invokes no external command' || return 1

  _ui_pad_reply left 6 'a雪'
  padded=$REPLY
  assert_equals "$padded" 'a雪   ' 'padding aligns by cells rather than characters' || return 1
  _ui_display_width "$padded"
  assert_equals "$REPLY" 6 'padded CJK rows fill the requested cells' || return 1

  truncated=$(_ui_safe_truncate_reply 6 'ab雪cd'; print -r -- "$REPLY")
  assert_equals "$truncated" 'ab雪cd' 'fitting CJK text is left whole' || return 1
  truncated=$(_ui_safe_truncate_reply 5 'ab雪cd'; print -r -- "$REPLY")
  assert_equals "$truncated" 'a...d' 'CJK truncation keeps whole cells around the marker' || return 1
  _ui_display_width "$truncated"
  assert_equals "$REPLY" 5 'truncated CJK rows fit the requested cells' || return 1
  truncated=$(_ui_safe_truncate_reply 3 $'e\u0301x'; print -r -- "$REPLY")
  assert_equals "$truncated" $'e\u0301x' 'combining sequences survive truncation' || return 1

  # Q4: the in-shell reply form uses the TTY marker that captured calls cannot see.
  _ui_safe_truncate_reply 10 'abcdefghijklmnopqrstu'
  assert_equals "$REPLY" 'abc...rstu' '_ui_safe_truncate_reply cuts ASCII around the marker' || return 1
  _ui_safe_truncate_marker_reply '...' 5 'ab雪cd'
  assert_equals "$REPLY" 'a...d' '_ui_safe_truncate_marker_reply cuts CJK on whole cells' || return 1
  (( ! $+functions[_ui_safe_truncate] && ! $+functions[_ui_safe_truncate_impl] ))
  assert_status "$?" 0 'only the reply forms of safe truncation are defined' || return 1

  # Q7: _ui_pad_reply ASCII fast path (left and right alignment).
  _ui_pad_reply left 6 'abc'
  assert_equals "$REPLY" 'abc   ' '_ui_pad_reply ASCII fast path left-pads' || return 1
  _ui_pad_reply right 6 'abc'
  assert_equals "$REPLY" '   abc' '_ui_pad_reply ASCII fast path right-pads' || return 1

  # Q6: invalid UTF-8 and truncated trailing multibyte sequences.
  _ui_display_width $'\xff'
  assert_equals "$REPLY" 1 'single invalid UTF-8 byte measures 1 cell' || return 1
  _ui_display_width $'a\xffb'
  assert_equals "$REPLY" 3 'embedded invalid UTF-8 byte measures 1 cell' || return 1
  _ui_display_width $'\xe6\xbc'
  assert_equals "$REPLY" 1 'truncated trailing multibyte sequence measures 1 cell' || return 1
  _ui_display_width $'漢\xe6\xbc'
  assert_equals "$REPLY" 3 'CJK plus truncated trailing multibyte measures 3 cells' || return 1

  # Q5: verify hardcoded CJK/Hangul fast-path blocks match lib/ui-width-data.zsh.
  if (( ! ${_ZSH_UI_WIDTH_DATA_LOADED:-0} )); then
    source "$repo_dir/lib/ui-width-data.zsh" || return 1
  fi
  local fast_start fast_end idx covered
  for fast_start fast_end in $(( 0x3250 )) $(( 0xA48C )) $(( 0xAC00 )) $(( 0xD7A3 )); do
    for (( idx = 1; idx <= ${#_ZSH_UI_ZERO_START[@]}; idx++ )); do
      if (( _ZSH_UI_ZERO_END[idx] >= fast_start && _ZSH_UI_ZERO_START[idx] <= fast_end )); then
        print -u2 -- "not ok: fast-path wide block $fast_start..$fast_end overlaps zero-width table"
        return 1
      fi
    done
    covered=0
    for (( idx = 1; idx <= ${#_ZSH_UI_WIDE_START[@]}; idx++ )); do
      if (( _ZSH_UI_WIDE_START[idx] <= fast_start && _ZSH_UI_WIDE_END[idx] >= fast_end )); then
        covered=1
        break
      fi
    done
    assert_equals "$covered" 1 "fast-path wide block $fast_start..$fast_end is covered by ui-width-data.zsh" || return 1
  done

  # Q3: _ui_panel_prefix_reply and _ui_color_reply match _ui_panel_prefix and _ui_color in plain/NO_COLOR/ascii modes.
  # Both output modes are stubbed explicitly: the reply forms run in this shell,
  # where stdout may be a terminal, while $(...) always sees a pipe (ZSH-084).
  local saved_plain=${functions[_ui_plain_mode]} saved_rich=${functions[_ui_is_rich_terminal]} rich_reply
  functions[_ui_plain_mode]='return 0'
  functions[_ui_is_rich_terminal]='return 1'
  _ui_panel_prefix_reply
  assert_equals "$REPLY" "$(_ui_panel_prefix)" '_ui_panel_prefix_reply matches _ui_panel_prefix in plain mode' || return 1
  assert_equals "$REPLY" '' '_ui_panel_prefix_reply is empty in plain mode' || return 1
  _ui_panel_prefix
  assert_status "$?" 0 '_ui_panel_prefix exits 0 in plain mode' || return 1
  _ui_color_reply accent
  assert_equals "$REPLY" "$(_ui_color accent)" '_ui_color_reply matches _ui_color in plain mode' || return 1
  assert_equals "$REPLY" '' '_ui_color_reply is empty in plain mode' || return 1
  _ui_color accent
  assert_status "$?" 0 '_ui_color exits 0 in plain mode' || return 1

  # Theme startup caches depth=none when the caller exports NO_COLOR.
  local NO_COLOR='' _ZSH_UI_COLOR_DEPTH=ansi
  functions[_ui_plain_mode]='return 1'
  functions[_ui_is_rich_terminal]='return 0'
  _ui_panel_prefix_reply
  rich_reply=$REPLY
  assert_equals "$rich_reply" "$(_ui_panel_prefix)" '_ui_panel_prefix_reply matches _ui_panel_prefix in rich mode' || return 1
  [[ $rich_reply == *'│ '* || $rich_reply == *'| '* ]]; assert_status "$?" 0 '_ui_panel_prefix_reply draws the gutter in rich mode' || return 1
  _ui_color_reply accent
  rich_reply=$REPLY
  assert_equals "$rich_reply" "$(_ui_color accent)" '_ui_color_reply matches _ui_color in rich mode' || return 1
  if (( $+functions[_zsh_theme_sgr] )); then
    assert_contains "$rich_reply" $'\e[' '_ui_color_reply emits SGR in rich mode' || return 1
  fi
  functions[_ui_plain_mode]=$saved_plain
  functions[_ui_is_rich_terminal]=$saved_rich

  NO_COLOR=1 _ui_panel_prefix_reply
  assert_equals "$REPLY" '' '_ui_panel_prefix_reply is empty under NO_COLOR' || return 1
  NO_COLOR=1 _ui_color_reply accent
  assert_equals "$REPLY" '' '_ui_color_reply is empty under NO_COLOR' || return 1
}

# ZSH-090: rich panel values wrap at spaces, keeping the gutter.
test_panel_wrapping() {
  local saved_plain=${functions[_ui_plain_mode]} saved_rich=${functions[_ui_is_rich_terminal]}
  local output line expected short_value='short value' prefix label_color value_color reset
  local -a lines
  integer widest=0 continuation_ok=1 index

  _ui_wrap_reply 10 10 'aaa bbb ccc ddd'
  assert_equals "${(j:|:)reply}" 'aaa bbb|ccc ddd' 'wrapping breaks at spaces within the width' || return 1
  _ui_wrap_reply 3 10 'ab cd ef'
  assert_equals "${(j:|:)reply}" 'ab|cd ef' 'the first line can be narrower than later lines' || return 1
  _ui_wrap_reply 4 4 'abcdefghij'
  assert_equals "${(j:|:)reply}" 'abcd|efgh|ij' 'a word wider than a line is split by cells' || return 1
  _ui_wrap_reply 4 4 '雪雪雪'
  assert_equals "${(j:|:)reply}" '雪雪|雪' 'wide characters count as two cells when wrapping' || return 1
  _ui_wrap_reply 20 20 'fits   here'
  assert_equals "${(j:|:)reply}" 'fits here' 'runs of spaces collapse when wrapping' || return 1

  functions[_ui_plain_mode]='return 1'
  functions[_ui_is_rich_terminal]='return 0'
  output=$(COLUMNS=40 _ui_panel_kv Usage 'upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-run]')
  lines=( "${(@f)output}" )
  for line in "${lines[@]}"; do
    strip_sgr_reply "$line"
    _ui_display_width "$REPLY"
    (( REPLY > widest )) && widest=$REPLY
  done
  for (( index = 2; index <= ${#lines}; index++ )); do
    strip_sgr_reply "${lines[index]}"
    line=$REPLY
    [[ $line == ('│ '|'| ')'       '[^' ']* ]] || continuation_ok=0
  done
  (( ${#lines} > 1 && widest <= 40 ))
  assert_status "$?" 0 'a long rich panel value wraps within the terminal width' || { functions[_ui_plain_mode]=$saved_plain; functions[_ui_is_rich_terminal]=$saved_rich; return 1; }
  assert_equals "$continuation_ok" 1 'wrapped lines keep the gutter and start under the value' || { functions[_ui_plain_mode]=$saved_plain; functions[_ui_is_rich_terminal]=$saved_rich; return 1; }

  _ui_panel_prefix_reply; prefix=$REPLY
  _ui_color_reply muted; label_color=$REPLY
  _ui_color_reply text; value_color=$REPLY
  _ui_reset_reply; reset=$REPLY
  expected="${prefix}${label_color}Label${reset}: ${value_color}${short_value}${reset}"
  output=$(COLUMNS=40 _ui_panel_kv Label "$short_value")
  functions[_ui_plain_mode]=$saved_plain
  functions[_ui_is_rich_terminal]=$saved_rich
  assert_equals "$output" "$expected" 'a short rich panel value renders exactly as before' || return 1

  output=$(COLUMNS=40 _ui_panel_kv Usage 'upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-run]')
  assert_equals "$output" 'Usage: upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-run]' 'plain panel values never wrap' || return 1
}

test_human_bytes() {
  local output

  output=$(_ui_human_bytes 0)
  assert_equals "$output" '0B' 'zero bytes stay unqualified' || return 1
  output=$(_ui_human_bytes 1023)
  assert_equals "$output" '1023B' 'byte counts below one KiB stay whole' || return 1
  output=$(_ui_human_bytes 1024)
  assert_equals "$output" '1.0KiB' 'one KiB keeps one decimal place' || return 1
  output=$(_ui_human_bytes 1536)
  assert_equals "$output" '1.5KiB' 'fractional KiB values keep their tenth' || return 1
  output=$(_ui_human_bytes 10240)
  assert_equals "$output" '10KiB' 'two-digit values drop the decimal place' || return 1
  output=$(_ui_human_kib 1048576)
  assert_equals "$output" '1.0GiB' 'KiB input converts through the byte formatter' || return 1

  # Regression: `bytes * 10` used to wrap near the signed 64-bit ceiling and
  # render negative text instead of the rounded unit value.
  output=$(_ui_human_bytes 999999999999999999)
  assert_equals "$output" '888PiB' 'large byte counts never overflow into negative text' || return 1
  output=$(_ui_human_bytes 9223372036854775807)
  assert_equals "$output" '8192PiB' 'the signed 64-bit ceiling formats without wrapping' || return 1

  # Q7: direct _reply variants.
  _ui_human_bytes_reply 1536
  assert_equals "$REPLY" '1.5KiB' '_ui_human_bytes_reply formats fractional KiB' || return 1
  _ui_human_kib_reply 1048576
  assert_equals "$REPLY" '1.0GiB' '_ui_human_kib_reply formats GiB' || return 1
}

test_alias_probes_are_quiet() {
  local fakebin="$tmp_dir/fakebin"
  local stdout_file="$tmp_dir/aliases.stdout"
  local stderr_file="$tmp_dir/aliases.stderr"
  local invocation_log="$tmp_dir/aliases.invocations"
  local output zsh_bin=${commands[zsh]}

  command mkdir -p -- "$fakebin"

  print -r -- '#!/bin/sh
printf "%s\n" ls >> "$ALIAS_PROBE_LOG"
printf "%s\n" "unsupported ls option" >&2
exit 2' >"$fakebin/ls"
  print -r -- '#!/bin/sh
printf "%s\n" grep >> "$ALIAS_PROBE_LOG"
exit 1' >"$fakebin/grep"
  print -r -- '#!/bin/sh
printf "%s\n" diff >> "$ALIAS_PROBE_LOG"
printf "%s\n" "unsupported diff option" >&2
exit 2' >"$fakebin/diff"
  command chmod +x "$fakebin/ls" "$fakebin/grep" "$fakebin/diff"

  ALIAS_PROBE_LOG=$invocation_log PATH="$fakebin" "$zsh_bin" -fc "source ${(q)repo_dir}/20-aliases.zsh" >"$stdout_file" 2>"$stderr_file"
  assert_status "$?" 0 'alias fallback probes complete when color flags are unsupported' || return 1

  output=$(<"$stdout_file")
  assert_equals "$output" '' 'alias fallback probes keep stdout quiet' || return 1
  output=$(<"$stderr_file")
  assert_equals "$output" '' 'alias fallback probes keep stderr quiet' || return 1
  [[ ! -e $invocation_log ]] || output=$(<"$invocation_log")
  assert_equals "${output:-}" '' 'alias setup starts no capability-probe subprocesses' || return 1
}

test_small_helper_success_paths() {
  emulate -L zsh

  local fixture_dir="$tmp_dir/small-helper-success"
  local fakebin="$tmp_dir/small-helper-bin"
  local old_path=$PATH output original_dir=$PWD

  command mkdir -p -- "$fixture_dir/repo/nested/path" "$fakebin"
  print -r -- 'needle' >"$fixture_dir/preview.txt"

  output=$(peek "$fixture_dir/preview.txt") || return 1
  assert_equals "$output" 'needle' 'peek prints a readable file through its fallback' || return 1

  # peek stops at line 200 on both backends and says so only when lines remain.
  local sed_only="$tmp_dir/peek-sed-only" bat_stub="$tmp_dir/peek-bat-stub"
  command mkdir -p -- "$sed_only" "$bat_stub"
  command ln -sf -- "${commands[sed]}" "$sed_only/sed"
  print -r -- '#!/bin/sh
printf "%s\n" "$@"' >"$bat_stub/bat"
  command chmod +x -- "$bat_stub/bat"
  print -rl -- {1..250} >"$fixture_dir/long.txt"
  print -rl -- {1..200} >"$fixture_dir/exact.txt"
  output=$(PATH=$sed_only peek "$fixture_dir/long.txt" 2>"$fixture_dir/peek.err") || return 1
  assert_equals "${#${(f)output}}" 200 'peek fallback stops at line 200' || return 1
  assert_contains "$(<"$fixture_dir/peek.err")" 'first 200 lines' 'peek says when a file is longer than the preview' || return 1
  # The hint names bcat only when this shell actually defines it.
  output=$(unalias bcat 2>/dev/null; unfunction bcat 2>/dev/null; PATH=$sed_only peek "$fixture_dir/long.txt" 2>&1 >/dev/null) || return 1
  assert_equals "$output" 'peek: showing the first 200 lines; use cat for the whole file' 'peek hint omits bcat when it is undefined' || return 1
  output=$(alias bcat=_zsh_bcat; PATH=$sed_only peek "$fixture_dir/long.txt" 2>&1 >/dev/null) || return 1
  assert_equals "$output" 'peek: showing the first 200 lines; use cat or bcat for the whole file' 'peek hint mentions bcat when the alias exists' || return 1
  output=$(unalias bcat 2>/dev/null; bcat() { :; }; PATH=$sed_only peek "$fixture_dir/long.txt" 2>&1 >/dev/null) || return 1
  assert_equals "$output" 'peek: showing the first 200 lines; use cat or bcat for the whole file' 'peek hint mentions bcat when a function provides it' || return 1
  output=$(PATH=$sed_only peek "$fixture_dir/exact.txt" 2>"$fixture_dir/peek.err") || return 1
  assert_equals "${#${(f)output}}" 200 'peek fallback shows a file of exactly 200 lines' || return 1
  assert_equals "$(<"$fixture_dir/peek.err")" '' 'peek stays quiet when nothing was cut' || return 1
  output=$(PATH="$bat_stub:$sed_only" peek "$fixture_dir/exact.txt" 2>/dev/null) || return 1
  assert_contains "$output" '--line-range=:200' 'peek limits bat to the same 200 lines' || return 1
  command mv -- "$bat_stub/bat" "$bat_stub/batcat"
  output=$(PATH="$bat_stub:$sed_only" peek "$fixture_dir/exact.txt" 2>/dev/null) || return 1
  assert_contains "$output" '--line-range=:200' 'peek uses batcat when only that name exists' || return 1

  print -r -- '#!/bin/sh
printf "%s\n" "HTTP/1.1 204 No Content"' >"$fakebin/curl"
  command chmod +x -- "$fakebin/curl"
  output=$(PATH="$fakebin:$old_path" headers 'https://example.invalid/path') || return 1
  assert_contains "$output" '204 No Content' 'headers follows its successful curl path' || return 1

  command git init -q "$fixture_dir/repo" || return 1
  print -r -- one >"$fixture_dir/repo/file"
  command git -C "$fixture_dir/repo" add file || return 1
  command git -C "$fixture_dir/repo" -c user.name=One -c user.email=one@example.invalid commit -qm one || return 1
  print -r -- two >>"$fixture_dir/repo/file"
  command git -C "$fixture_dir/repo" add file || return 1
  command git -C "$fixture_dir/repo" -c user.name=Two -c user.email=two@example.invalid commit -qm two || return 1

  builtin cd -- "$fixture_dir/repo" || return 1
  output=$(gitcount) || return 1
  assert_contains "$output" 'One' 'gitcount reports the first contributor' || return 1
  assert_contains "$output" 'Two' 'gitcount reports the second contributor' || return 1
  builtin cd -- "$fixture_dir/repo/nested/path" || return 1
  croot || return 1
  assert_equals "$PWD" "$fixture_dir/repo" 'croot enters the repository root from a nested directory' || return 1
  builtin cd -- "$original_dir" || return 1

  print -r -- '#!/bin/sh
if [ "$1" = "--color=auto" ]; then
  printf "%s\n" "clean match"
else
  printf "\033[31mforced match\033[0m\n"
fi' >"$fakebin/rg"
  command chmod +x -- "$fakebin/rg"
  PATH="$fakebin:$old_path"
  rehash
  output=$(ft needle "$fixture_dir") || return 1
  PATH=$old_path
  rehash
  assert_equals "$output" 'clean match' 'ft keeps redirected ripgrep output free of ANSI escapes' || return 1

  print -r -- '#!/bin/sh
[ "$*" = "--http1.1 -fsSL --connect-timeout 5 --max-time 15 -- https://wttr.in" ] || exit 8
printf "%s\n" "Clear 20 C"' >"$fakebin/curl"
  command chmod +x -- "$fakebin/curl"
  output=$(PATH="$fakebin:$old_path" "$commands[zsh]" -fc "source ${(q)repo_dir}/60-functions.zsh; weather") || return 1
  assert_equals "$output" 'Clear 20 C' 'weather helper reaches its HTTPS forecast endpoint' || return 1

  local fanprofile_body=${functions[fanprofile]}
  local platform_fixture="$fixture_dir/platform-profile"
  local choices_fixture="$fixture_dir/platform-choices"
  print -r -- balanced >"$platform_fixture"
  print -r -- 'low-power balanced performance' >"$choices_fixture"
  fanprofile_body=${fanprofile_body//\/sys\/firmware\/acpi\/platform_profile_choices/$choices_fixture}
  fanprofile_body=${fanprofile_body//\/sys\/firmware\/acpi\/platform_profile/$platform_fixture}
  functions[_test_fanprofile]=$fanprofile_body
  output=$(_test_fanprofile) || return 1
  unfunction _test_fanprofile
  assert_equals "$output" 'balanced (platform_profile)' 'fanprofile reports a readable platform profile' || return 1
}

test_fkill_signals() {
  local input expected pair

  for pair in '15:TERM:15' '-15:TERM:15' 'TERM:TERM:15' 'SIGTERM:TERM:15'; do
    input=${pair%%:*}
    expected=${pair#*:}
    _fkill_normalize_signal "$input" || return 1
    assert_equals "$REPLY:$reply[1]" "$expected" "fkill normalizes $input" || return 1
  done

  typeset -gi FZF_REQUIRE_CALLED=0
  functions[_zsh_require_fzf]='(( FZF_REQUIRE_CALLED++ )); return 1'
  fkill SIG >/dev/null 2>"$tmp_dir/fkill-invalid.err"
  assert_status "$?" 1 'fkill rejects an empty normalized signal' || return 1
  assert_equals "$FZF_REQUIRE_CALLED" 0 'fkill rejects invalid signals before opening fzf' || return 1

  assert_contains "${functions[fkill]}" "signal='15'" 'fkill defaults to SIGTERM' || return 1
  assert_contains "${functions[fkill]}" '--accept-nth=1' 'fkill asks fzf to return PIDs directly' || return 1
  assert_contains "${functions[fkill]}" '_fzf_picker_multi_args kill' 'fkill uses the shared live multi-selection footer' || return 1
  assert_not_contains "${functions[fkill]}" '_fzf_pointer' 'fkill no longer duplicates pointer presentation' || return 1
  assert_not_contains "${functions[fkill]}" 'SIG${signal}' 'fkill never renders a duplicated SIG prefix' || return 1
  assert_contains "${functions[fkill]}" '--with-nth=1,2,3,4' 'fkill shows PID, owner, elapsed time, and command' || return 1
  assert_not_contains "${functions[fkill]}" '--with-nth=2..' 'fkill no longer hides process identity' || return 1
  assert_contains "${functions[fkill]}" '_fzf_picker_preview_args Process' 'fkill previews full process details' || return 1
  assert_contains "${functions[fkill]}" '--all' 'fkill offers an explicit all-users mode' || return 1
  assert_contains "${functions[fkill]}" 'ps_args=(-u "$current_user"' 'fkill defaults to the current user' || return 1
  assert_contains "${functions[fkill]}" 'signal_number == 9' 'fkill reviews SIGKILL before sending' || return 1
  assert_contains "${functions[fkill]}" 'failed to send SIG' 'fkill reports per-target outcomes' || return 1
  assert_not_contains "${functions[fkill]}" 'sudo' 'fkill never escalates privileges implicitly' || return 1
  assert_not_contains "${functions[fkill]}" 'su ' 'fkill never shells out to su' || return 1
}

test_fkill_scope_and_review() {
  local output rc formatted
  local -a fzf_calls

  functions[_zsh_require_fzf]='return 0'

  output=$(fkill --all BADSIGNAL 2>&1); rc=$?
  assert_status "$rc" 1 'fkill --all still rejects an invalid signal' || return 1
  assert_contains "$output" 'invalid signal' 'fkill --all reports the bad signal, not the flag' || return 1

  output=$(fkill --all 15 2>&1); rc=$?
  assert_status "$rc" 1 'fkill --all parses the flag and reaches the terminal gate' || return 1
  assert_contains "$output" 'an interactive terminal is required' 'fkill --all does not treat the flag as a signal' || return 1

  output=$(fkill -a 2>&1); rc=$?
  assert_status "$rc" 1 'fkill -a defaults to SIGTERM and reaches the terminal gate' || return 1

  output=$(fkill 15 --all 2>&1); rc=$?
  assert_status "$rc" 1 'fkill accepts the flag after the signal' || return 1
  assert_contains "$output" 'an interactive terminal is required' 'trailing --all is not a signal' || return 1

  output=$(fkill 15 9 2>&1); rc=$?
  assert_status "$rc" 1 'fkill rejects multiple signals' || return 1
  assert_contains "$output" 'too many arguments' 'fkill explains the extra signal' || return 1

  formatted=$(printf '%s\n' '  111 alice 00:01 sleep 100' | command awk '
    {
      pid = $1
      user = $2
      etime = $3
      $1 = $2 = $3 = ""
      sub(/^ +/, "")
      print pid "\t" user "\t" etime "\t" $0
    }')
  assert_equals "$formatted" $'111\talice\t00:01\tsleep 100' 'fkill formats PID, owner, elapsed, and command' || return 1

  functions[_zsh_require_fzf]='(( FZF_REQUIRE_CALLED++ )); return 1'
}

test_fbr_worktree_navigation() {
  local fixture_repo="$tmp_dir/fbr-repo"
  local remote_repo="$tmp_dir/fbr-remote.git"
  local worktree_dir="$tmp_dir/fbr worktree"
  local original_dir=$PWD branch current_branch first_row formatter_body projected second_row worktree_path
  integer private_fpath_count=0
  local -A worktree_paths

  assert_equals "${(V)functions[_fbr_format_entry]}" 'builtin autoload -XU' 'fbr formatter starts as a deferred repo-local autoload' || return 1
  _fbr_format_entry short '5 days ago' 'A subject' '' '' '' 16 12 refs/heads/short
  first_row=$REPLY
  assert_equals "$first_row" $'short             5 days ago    A subject\tshort A subject\tshort\t\trefs/heads/short' 'fbr pads branch and relative-date columns and adds whole-text search' || return 1
  formatter_body=${functions[_fbr_format_entry]}
  assert_not_contains "${(V)formatter_body}" 'builtin autoload -XU' 'first fbr formatting call loads the deferred implementation' || return 1

  _fbr_format_entry short '5 days ago' 'A subject' '' '' '' 16 12 refs/heads/short
  second_row=$REPLY
  assert_equals "$second_row" "$first_row" 'repeated fbr formatting stays deterministic' || return 1

  source "$repo_dir/60-functions.zsh"
  assert_equals "${functions[_fbr_format_entry]}" "$formatter_body" 're-sourcing preserves the loaded fbr formatter' || return 1
  for worktree_path in "${fpath[@]}"; do
    [[ $worktree_path == "$repo_dir/functions" ]] && (( private_fpath_count++ ))
  done
  assert_equals "$private_fpath_count" 1 're-sourcing keeps one trusted functions path' || return 1

  _fbr_format_entry worktree-test '21 hours ago' $'Tabbed\tsubject' '/tmp/work tree' '' '' 16 12 refs/heads/worktree-test
  assert_equals "$REPLY" $'[WT] work...test  21 hours ago  Tabbed\\tsubject\tworktree-test Tabbed\\tsubject\tworktree-test\t/tmp/work tree\trefs/heads/worktree-test' 'fbr aligns and sanitizes worktree rows while preserving the raw branch' || return 1
  _fbr_format_entry long-name now subject '' '<' '>' 8 4 refs/heads/long-name '' '' refs/heads/long-name
  assert_equals "$REPLY" $'<*> l...me  now   subject\tlong-name subject\tlong-name\t\trefs/heads/long-name' 'fbr colors only the current marker and keeps the full searchable branch and ref' || return 1
  _fbr_format_entry long-name now subject '' '' '' 4 4 refs/heads/long-name '' '' refs/heads/long-name
  assert_equals "${REPLY%%$'\t'*}" '* lo  now   subject' 'fbr keeps the current marker in a narrow plain list' || return 1

  _fbr_format_entry 'unicode-λ-雪' 'now' $'control-\e[31m' '' '' '' 18 8 refs/heads/unicode-λ-雪
  assert_equals "$REPLY" $'unicode-λ-雪        now       control-\\e[31m\tunicode-λ-雪 control-\\e[31m\tunicode-λ-雪\t\trefs/heads/unicode-λ-雪' 'fbr pads CJK rows by terminal cells while sanitizing controls byte-for-byte' || return 1
  _fbr_format_entry '1234567890' '1234567890' subject '' '' '' 5 4 refs/heads/1234567890
  assert_equals "$REPLY" $'1...0  1234  subject\t1234567890 subject\t1234567890\t\trefs/heads/1234567890' 'fbr preserves width-boundary truncation byte-for-byte' || return 1
  # ZSH-087: with a row width the visible field fills the row exactly, the
  # subject is cut at its end, and the search field keeps every word.
  _fbr_format_entry 'feature/long-branch-name' '3 days ago' 'Subject words that run past the edge' '' '' '' 12 10 refs/heads/feature/long-branch-name 40
  assert_equals "${REPLY%%$'\t'*}" 'feat...-name  3 days ago  Subject wor...' 'fbr fills the row to its width and cuts the subject at its end' || return 1
  assert_equals "${${REPLY#*$'\t'}%%$'\t'*}" 'feature/long-branch-name Subject words that run past the edge' 'fbr keeps cut branch and subject words searchable' || return 1
  _fbr_format_entry short now subject '' '' '' 12 10 refs/heads/short 28
  local expected_row
  printf -v expected_row '%-12s  %-14s' short now
  assert_equals "${REPLY%%$'\t'*}" "$expected_row" 'fbr drops a subject with under eight cells of room and pads the row' || return 1

  local invalid_ref
  for invalid_ref in '' short refs/tags/short refs/heads/ $'refs/heads/bad\tref'; do
    REPLY=stale
    _fbr_format_entry short now subject '' '' '' 16 12 "$invalid_ref" 2>/dev/null
    assert_status "$?" 1 'fbr formatter rejects missing or noncanonical identity' || return 1
    assert_equals "$REPLY" '' 'rejected formatter identity leaves no stale row' || return 1
  done
  _fbr_format_entry origin/topic now subject '' '' '' 16 12 refs/remotes/origin/topic || return 1
  assert_equals "${REPLY##*$'\t'}" refs/remotes/origin/topic 'remote display label retains canonical selection identity' || return 1

  assert_contains "${functions[fbr]}" '--accept-nth=5' 'fbr asks fzf to return the branch field directly' || return 1
  assert_contains "${functions[fbr]}" "git log --oneline --decorate --color=always -20 {5}" 'fbr relies on fzf quoting the undecorated branch preview field' || return 1
  assert_contains "${functions[fbr]}" '_fzf_picker_preview_args Log' 'fbr uses the shared responsive preview policy' || return 1
  assert_not_contains "${functions[fbr]}" '38;5;116' 'fbr worktree badges no longer embed a raw palette color' || return 1

  if (( $+commands[fzf] )); then
    projected=$(print -r -- $'fea...ame  now  Subj...  \tfeature/name Subject late words\tbranch\t/worktree path\traw-branch' |
      command fzf --filter 'late words' --delimiter=$'\t' --with-nth=1,2 --nth=1,2 --no-hscroll --ellipsis= --accept-nth=5)
    assert_equals "$projected" 'raw-branch' 'fbr rows match cut text through the search field and project the raw branch identity' || return 1
  fi

  command git init -q "$fixture_repo" || return 1
  print -r -- 'fixture' >"$fixture_repo/tracked.txt"
  command git -C "$fixture_repo" add tracked.txt || return 1
  command git -C "$fixture_repo" -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' \
    commit -qm 'Initial commit' || return 1
  command git init -q --bare "$remote_repo" || return 1
  command git -C "$fixture_repo" remote add origin "$remote_repo" || return 1
  command git -C "$fixture_repo" push -q origin HEAD:refs/heads/remote-safe || return 1
  command git -C "$fixture_repo" fetch -q origin || return 1
  command git -C "$fixture_repo" worktree add -q -b worktree-test "$worktree_dir" || return 1

  builtin cd -- "$fixture_repo" || return 1
  while IFS= read -r -d '' branch && IFS= read -r -d '' worktree_path; do
    worktree_paths[$branch]=$worktree_path
  done < <(_fbr_worktree_entries)

  assert_equals "${worktree_paths[refs/heads/worktree-test]-}" "$worktree_dir" 'fbr maps a checked-out branch to its worktree path' || {
    builtin cd -- "$original_dir"
    return 1
  }

  current_branch=$(command git symbolic-ref --short HEAD) || return 1
  worktree_paths=()
  while IFS= read -r -d '' branch && IFS= read -r -d '' worktree_path; do
    worktree_paths[$branch]=$worktree_path
  done < <(_fbr_worktree_entries "$fixture_repo")
  assert_equals "${worktree_paths[refs/heads/$current_branch]-}" '' 'fbr does not mark the branch in the current checkout as another worktree' || {
    builtin cd -- "$original_dir"
    return 1
  }
  assert_equals "${worktree_paths[refs/heads/worktree-test]-}" "$worktree_dir" 'fbr still maps branches in other worktrees' || {
    builtin cd -- "$original_dir"
    return 1
  }

  command git update-ref refs/heads/-leading HEAD || return 1
  _fbr_activate refs/heads/-leading '' || return 1
  assert_equals "$(command git symbolic-ref --short HEAD)" '-leading' 'fbr safely activates a leading-dash local branch' || return 1
  command git switch -- "$current_branch" >/dev/null || return 1

  _fbr_activate refs/remotes/origin/remote-safe '' || return 1
  assert_equals "$(command git symbolic-ref --short HEAD)" 'remote-safe' 'fbr safely activates and tracks a remote branch' || return 1
  command git switch -- "$current_branch" >/dev/null || return 1

  _fbr_activate refs/heads/worktree-test "${worktree_paths[refs/heads/worktree-test]}"
  assert_status "$?" 0 'fbr can activate a branch attached to a worktree' || {
    builtin cd -- "$original_dir"
    return 1
  }
  assert_equals "$PWD" "$worktree_dir" 'fbr enters the selected branch worktree, including paths with spaces' || {
    builtin cd -- "$original_dir"
    return 1
  }

  local empty_repo="$tmp_dir/fbr-empty-repo" pty_result
  command mkdir -p -- "$empty_repo"
  command git -C "$empty_repo" init -q || {
    builtin cd -- "$original_dir"
    return 1
  }
  if (( $+commands[python3] )); then
    # init.zsh always loads modules from $HOME/.config/zsh, so point a fixture
    # home at this checkout; CI does not clone the repo to that path.
    local pty_home="$tmp_dir/fbr-pty-home" pty_bin="$tmp_dir/fbr-pty-bin"
    command mkdir -p -- "$pty_home/.config" "$pty_bin"
    command ln -s -- "${repo_dir:A}" "$pty_home/.config/zsh"
    # fbr runs `command fzf`, which bypasses shell functions, so the stub
    # must be an executable on PATH to catch an unexpected launch.
    print -r -- '#!/bin/sh
exit "${FBR_TEST_EXIT:-99}"' > "$pty_bin/fzf"
    command chmod +x -- "$pty_bin/fzf"
    local pty_script='
import errno, os, pty, select, subprocess, sys
master, slave = pty.openpty()
cmd = ["zsh", "-dfc",
       "source \"$HOME/.config/zsh/init.zsh\"; _fzf_require_ready() { return 0; }; cd \"$1\" && fbr",
       "test", sys.argv[2]]
env = dict(os.environ, HOME=sys.argv[1], PATH=sys.argv[3] + os.pathsep + os.environ.get("PATH", ""))
p = subprocess.Popen(cmd, stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
out = bytearray()
while True:
    if not select.select([master], [], [], 0.2)[0]:
        if p.poll() is not None:
            break
        continue
    try:
        chunk = os.read(master, 4096)
    except OSError as e:
        if e.errno == errno.EIO:
            break
        raise
    if not chunk:
        break
    out.extend(chunk)
os.close(master)
rc = p.wait()
text = out.decode("utf-8", "replace").strip()
sys.stdout.write(f"rc={rc} out={text}")
'
    pty_result=$(python3 -c "$pty_script" "$pty_home" "$empty_repo" "$pty_bin")
    assert_equals "$pty_result" 'rc=1 out=fbr: no branches found' 'fbr reports no branches found in a real PTY without launching fzf' || {
      builtin cd -- "$original_dir"
      return 1
    }
    local picker_rc expected_rc
    for picker_rc expected_rc in 1 0 130 0 2 2; do
      pty_result=$(FBR_TEST_EXIT=$picker_rc python3 -c "$pty_script" "$pty_home" "$fixture_repo" "$pty_bin")
      assert_equals "$pty_result" "rc=$expected_rc out=" "fbr handles fzf exit $picker_rc without switching branches" || return 1
    done
  fi

  builtin cd -- "$original_dir"
}

test_fbr_remote_collision() {
  local collision_repo="$tmp_dir/fbr-collision" collision_remote="$tmp_dir/fbr-collision.git"
  local collision_second="$tmp_dir/fbr-collision-second.git" original_dir=$PWD
  local base_branch before_ref after_ref output rc upstream

  command git init -q "$collision_repo" || return 1
  print -r -- 'base' >"$collision_repo/base.txt"
  command git -C "$collision_repo" add base.txt || return 1
  command git -C "$collision_repo" -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' \
    commit -qm 'Base commit' || return 1
  base_branch=$(command git -C "$collision_repo" symbolic-ref --short HEAD) || return 1

  command git -C "$collision_repo" checkout -qb topic || return 1
  print -r -- 'local' >>"$collision_repo/base.txt"
  command git -C "$collision_repo" add base.txt || return 1
  command git -C "$collision_repo" -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' \
    commit -qm 'Local topic' || return 1
  command git -C "$collision_repo" checkout -q "$base_branch" || return 1

  command git init -q --bare "$collision_remote" || return 1
  command git -C "$collision_repo" remote add origin "$collision_remote" || return 1
  command git -C "$collision_repo" checkout -qb divergent || return 1
  print -r -- 'remote' >"$collision_repo/remote.txt"
  command git -C "$collision_repo" add remote.txt || return 1
  command git -C "$collision_repo" -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' \
    commit -qm 'Remote topic' || return 1
  command git -C "$collision_repo" push -q origin divergent:refs/heads/topic || return 1
  command git -C "$collision_repo" fetch -q origin || return 1
  command git -C "$collision_repo" checkout -q "$base_branch" || return 1
  command git -C "$collision_repo" branch -D divergent -q || return 1

  builtin cd -- "$collision_repo" || return 1
  before_ref=$(command git rev-parse HEAD) || { builtin cd -- "$original_dir"; return 1; }

  output=$(_fbr_activate refs/remotes/origin/topic '' 2>&1); rc=$?
  assert_status "$rc" 1 'fbr refuses an unrelated same-name remote selection' || { builtin cd -- "$original_dir"; return 1; }
  after_ref=$(command git rev-parse HEAD) || { builtin cd -- "$original_dir"; return 1; }
  assert_equals "$after_ref" "$before_ref" 'fbr keeps the current checkout after refusing a collision' || { builtin cd -- "$original_dir"; return 1; }
  assert_contains "$output" 'does not track local' 'fbr explains the upstream mismatch' || { builtin cd -- "$original_dir"; return 1; }
  assert_contains "$output" "git switch -- topic" 'fbr offers entering the local branch' || { builtin cd -- "$original_dir"; return 1; }
  assert_contains "$output" "git switch --track -c NEW_BRANCH -- refs/remotes/origin/topic" 'fbr offers a differently named tracking branch' || { builtin cd -- "$original_dir"; return 1; }
  # Run the suggested command for real: git rejected the -b spelling this hint used to print.
  command git switch -q --track -c hint-check -- refs/remotes/origin/topic; rc=$?
  assert_status "$rc" 0 'the suggested tracking command works in real git' || { builtin cd -- "$original_dir"; return 1; }
  command git switch -q - && command git branch -q -D hint-check || { builtin cd -- "$original_dir"; return 1; }
  assert_contains "$output" "git switch --detach -- refs/remotes/origin/topic" 'fbr offers detached inspection' || { builtin cd -- "$original_dir"; return 1; }

  upstream=$(command git for-each-ref --format='%(upstream:short)' 'refs/heads/topic' 2>/dev/null) || upstream=''
  assert_equals "$upstream" '' 'unrelated local branch carries no matching upstream' || { builtin cd -- "$original_dir"; return 1; }

  command git init -q --bare "$collision_second" || { builtin cd -- "$original_dir"; return 1; }
  command git remote add upstream "$collision_second" || { builtin cd -- "$original_dir"; return 1; }
  command git checkout -qb second-divergent -q || { builtin cd -- "$original_dir"; return 1; }
  print -r -- 'second' >second.txt
  command git add second.txt || { builtin cd -- "$original_dir"; return 1; }
  command git -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' commit -qm 'Second remote topic' || { builtin cd -- "$original_dir"; return 1; }
  command git push -q upstream second-divergent:refs/heads/topic || { builtin cd -- "$original_dir"; return 1; }
  command git fetch -q upstream || { builtin cd -- "$original_dir"; return 1; }
  command git checkout -q "$base_branch" || { builtin cd -- "$original_dir"; return 1; }
  command git branch -D second-divergent -q || { builtin cd -- "$original_dir"; return 1; }
  command git branch --set-upstream-to=origin/topic topic -q || { builtin cd -- "$original_dir"; return 1; }

  output=$(_fbr_activate refs/remotes/upstream/topic '' 2>&1); rc=$?
  assert_status "$rc" 1 'fbr refuses when the local branch tracks a different remote' || { builtin cd -- "$original_dir"; return 1; }
  assert_contains "$output" "upstream: 'refs/remotes/origin/topic'" 'fbr names the actual upstream on mismatch' || { builtin cd -- "$original_dir"; return 1; }
  assert_equals "$(command git symbolic-ref --short HEAD)" "$base_branch" 'fbr stays put on a different-upstream collision' || { builtin cd -- "$original_dir"; return 1; }

  _fbr_activate refs/remotes/origin/topic '' >/dev/null 2>&1 || { builtin cd -- "$original_dir"; return 1; }
  assert_equals "$(command git symbolic-ref --short HEAD)" 'topic' 'fbr enters the local branch when it tracks the selected remote' || { builtin cd -- "$original_dir"; return 1; }
  command git switch -- "$base_branch" >/dev/null || { builtin cd -- "$original_dir"; return 1; }

  assert_contains "${functions[fbr]}" "upstream" 'fbr guards remote-to-worktree mapping by upstream' || { builtin cd -- "$original_dir"; return 1; }
  assert_contains "${functions[fbr]}" 'Enter worktree/checkout' 'fbr labels worktree and checkout actions distinctly' || { builtin cd -- "$original_dir"; return 1; }

  builtin cd -- "$original_dir"
}

test_fbr_canonical_refs() (
  local fixture_repo="$tmp_dir/fbr-canonical" worktree_dir="$tmp_dir/fbr canonical worktree"
  local base_branch local_oid remote_oid rows row selected worktree_branch worktree_path
  local -A worktree_paths row_by_ref
  local -a fields marked_refs
  command git init -q "$fixture_repo" || return 1
  builtin cd -- "$fixture_repo" || return 1
  command git -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' commit --allow-empty -qm initial || return 1
  base_branch=$(command git symbolic-ref --short HEAD) || return 1
  local_oid=$(command git rev-parse HEAD) || return 1
  command git checkout -qb remote-source || return 1
  command git -c user.name='Zsh Tests' -c user.email='zsh-tests@example.invalid' commit --allow-empty -qm remote || return 1
  remote_oid=$(command git rev-parse HEAD) || return 1
  command git switch -- "$base_branch" >/dev/null || return 1
  command git branch -D remote-source -q || return 1
  command git remote add origin "$tmp_dir/unfetched-remote.git" || return 1
  command git update-ref refs/remotes/origin/topic "$remote_oid" || return 1
  command git update-ref refs/remotes/origin/actual/HEAD "$remote_oid" || return 1
  command git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/topic || return 1
  command git branch origin/topic "$local_oid" || return 1
  command git branch actual/HEAD "$local_oid" || return 1
  command git branch tagged "$local_oid" || return 1
  command git branch refs/remotes/unusual "$local_oid" || return 1
  command git tag tagged "$remote_oid" || return 1
  command git tag topic "$local_oid" || return 1
  command git tag origin/topic "$remote_oid" || return 1
  command git worktree add -q "$worktree_dir" origin/topic || return 1
  while IFS= read -r -d '' worktree_branch && IFS= read -r -d '' worktree_path; do
    worktree_paths[$worktree_branch]=$worktree_path
  done < <(_fbr_worktree_entries "$fixture_repo")
  # These checks cover ref mapping, not column fitting. Pin the width so a
  # terminal just past the 100-column preview split cannot shorten the names.
  rows=$(COLUMNS=120 _fbr_ref_rows '' '' "${(@kv)worktree_paths}") || return 1
  for row in ${(f)rows}; do
    fields=("${(@ps:\t:)row}")
    row_by_ref[$fields[5]]=$row
    [[ ${fields[1]} == '* '* ]] && marked_refs+=("${fields[5]}")
  done
  assert_equals "${(j: :)marked_refs}" "refs/heads/$base_branch" 'fbr marks only the current branch even when multiple refs share its commit' || return 1
  assert_equals "${row_by_ref[refs/remotes/origin/HEAD]-}" '' 'fbr omits only symbolic remote HEAD aliases' || return 1
  assert_contains "$rows" 'refs/heads/actual/HEAD' 'fbr retains a local branch ending in HEAD' || return 1
  assert_contains "$rows" 'refs/remotes/origin/actual/HEAD' 'fbr retains a nonsymbolic remote branch ending in HEAD' || return 1
  assert_contains "${row_by_ref[refs/heads/refs/remotes/unusual]}" 'refs/remotes/unusual' 'fbr strips only the actual reference namespace from display' || return 1
  assert_contains "${row_by_ref[refs/heads/origin/topic]}" '[WT] origin/topic' 'fbr maps ambiguous full local refs to worktree badges' || return 1
  if (( $+commands[fzf] )); then
    selected=$(print -r -- "$rows" | command fzf --filter=refs/heads/origin/topic --delimiter=$'\t' --nth=5 --accept-nth=5)
    assert_equals "$selected" refs/heads/origin/topic 'fbr selection retains exact local identity despite namespace/tag collisions' || return 1
    _fbr_activate "$selected" "${worktree_paths[$selected]}" || return 1
    assert_equals "$PWD" "$worktree_dir" 'fbr enters the exact ambiguous branch worktree' || return 1
    builtin cd -- "$fixture_repo" || return 1
    selected=$(print -r -- "$rows" | command fzf --filter=refs/heads/tagged --delimiter=$'\t' --nth=5 --accept-nth=5)
    _fbr_activate "$selected" '' >/dev/null 2>&1 || return 1
    assert_equals "$(command git symbolic-ref HEAD)" refs/heads/tagged 'fbr activates a branch whose name also names a tag' || return 1
    assert_equals "$(command git rev-parse HEAD)" "$local_oid" 'fbr activates the branch commit rather than the colliding tag' || return 1
    selected=$(print -r -- "$rows" | command fzf --filter=refs/remotes/origin/topic --delimiter=$'\t' --nth=5 --accept-nth=5)
    assert_equals "$selected" refs/remotes/origin/topic 'fbr selection retains exact remote identity despite namespace collisions' || return 1
    assert_equals "$(command git rev-parse "$selected")" "$remote_oid" 'fbr preview payload resolves the exact selected remote commit' || return 1
    _fbr_activate "$selected" '' >/dev/null 2>&1 || return 1
    assert_equals "$(command git symbolic-ref HEAD)" refs/heads/topic 'fbr creates a tracking branch even with a colliding tag' || return 1
    assert_equals "$(command git rev-parse HEAD)" "$remote_oid" 'fbr tracks the selected remote rather than similarly named refs' || return 1
    assert_equals "$(command git for-each-ref --format='%(upstream)' refs/heads/topic)" refs/remotes/origin/topic 'fbr stores the canonical selected upstream' || return 1
    command git switch -- "$base_branch" >/dev/null 2>&1 || return 1
    _fbr_activate "$selected" '' >/dev/null 2>&1 || return 1
    assert_equals "$(command git symbolic-ref HEAD)" refs/heads/topic 'fbr reuses the correctly tracked local branch despite abbreviated-ref ambiguity' || return 1
  fi
)

# Frozen pre-optimization width, truncation and padding helpers. Both
# truncators keep their distinct narrow-width rules and REPLY side effects.
test_truncate_measures_text_once() {
  local output

  # Each truncation entry point measures the full text once, whether it fits
  # or is cut; cuts reuse that measurement instead of rescanning the text.
  output=$(LC_ALL=C.UTF-8 zsh -fc '
    source "$1/25-theme.zsh" || exit 90
    source "$1/55-ui-helpers.zsh" || exit 91
    functions[_measure_original]=$functions[_ui_display_width]
    integer full_scans
    probe=''
    _ui_display_width() {
      [[ $* == "$probe" ]] && (( full_scans++ ))
      _measure_original "$@"
    }
    check() {
      local label=$1 entry=$2
      shift 2
      probe="$*"
      full_scans=0
      if [[ $entry == marker ]]; then
        _ui_truncate_marker_reply "..." 10 "$@"
      else
        _ui_truncate_reply 10 "$@"
      fi
      print -r -- "$entry $label scans=$full_scans result=$REPLY"
    }
    for entry in wrapper marker; do
      check fit-ascii $entry abcdef
      check cut-ascii $entry abcdefghijklmnopqrstuvwxyz
      check cut-mixed $entry "雪abcdefghijklmnopqrstuvwxyz"
      check cut-cjk $entry 雪雪雪雪雪雪雪雪雪雪雪雪
      check cut-combining $entry "éééééééééééé"
      check cut-joined $entry abc defghij klmnopqrstuvwxyz
    done
  ' measure "$repo_dir")
  assert_equals "${#${(@M)${(f)output}:#* scans=1 *}}" 12 'truncation measures fitting and cut text once per entry point' || {
    print -u2 -r -- "$output"
    return 1
  }
}

test_width_truncation_oracle() {
  local width_matrix width_reference
  integer live_status frozen_status live_pid frozen_pid

  IFS= read -r -d '' width_matrix <<'EOF_WIDTH_MATRIX'
# Width/truncation characterization matrix; prints a transcript.
# Usage: zsh -f width-matrix.zsh repo [reference-file] [exhaustive] [scratch]
emulate -L zsh
setopt NO_UNSET
repo=$1 scratch=${4:-${TMPDIR:-/tmp}}
source "$repo/55-ui-helpers.zsh"
source "$repo/lib/functions-common.zsh"
[[ -n ${2-} ]] && source "$2"
integer exhaustive=0
[[ ${3-} == exhaustive ]] && exhaustive=1
integer w l
typeset text mode out locale fn
typeset -a widths lengths
ascii_base='abcdefghijklmnopqrstuvwxyz ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789 ~!@#$%^&*()_+-=[]{};:,./<>?|`'"'"'"'
while (( ${#ascii_base} < 80 )); do ascii_base+=$ascii_base; done
probe() {
  # probe label fn args...: records stdout, status, REPLY and reply after one call
  local label=$1 fn=$2 rc out=''
  shift 2
  REPLY=sentinel; reply=(one two)
  $fn "$@" >| "$scratch/out"; rc=$?
  IFS= read -r -d '' out < "$scratch/out"
  print -r -- "$label ${(qqqq)out} rc=$rc scratch=${(qqqq)REPLY}:${(j:,:)reply}"
}
probe_safe() {
  # The frozen helper prints and leaves REPLY as scratch; the live one returns
  # its result in REPLY. Compare the cut text, status and reply array.
  local label=$1 rc out=''
  shift
  REPLY=sentinel; reply=(one two)
  if (( $+functions[_ui_safe_truncate] )); then
    _ui_safe_truncate "$@" >| "$scratch/out"; rc=$?
    IFS= read -r -d '' out < "$scratch/out"
    out=${out%$'\n'}
  else
    _ui_safe_truncate_reply "$@" >| "$scratch/out"; rc=$?
    out=$REPLY
    [[ -s $scratch/out ]] && out+=" stdout"
  fi
  print -r -- "$label ${(qqqq)out} rc=$rc reply=${(j:,:)reply}"
}
run_set() {
  local text=$1 both_pads=${2:-1} w
  for w in "${widths[@]}"; do
    probe "trunc w=$w ${(qqqq)text}" _ui_truncate_reply "$w" "$text"
    probe_safe "safe w=$w ${(qqqq)text}" "$w" "$text"
    probe "padl w=$w ${(qqqq)text}" _ui_pad_reply left "$w" "$text"
    (( both_pads )) && probe "padr w=$w ${(qqqq)text}" _ui_pad_reply right "$w" "$text"
  done
  probe "width ${(qqqq)text}" _ui_display_width "$text"
}
typeset empty=""
unicode_fixtures=(
  '' 'a' $'é' $'́abc' $'abć' $'abcdefghij́klmnop' '雪' '雪国の物語を読む' $'ab雪cd' $'ab雪́cd'
  '😀' $'\U0001F468‍\U0001F469‍\U0001F467 family' $' branch' $'\U000F0001 nerd glyph text' $'x️⃣y'
  $'क्ष हिन्दी' 'café crème brûlée' $'　wide space　' 'ｆｕｌｌｗｉｄｔｈ ｔｅｘｔ'
  'a\nb\tc\e[0m' 'trailing\' '\x1b\x7f\x9f mixed' '\\double\\' '\xZZ not hex' 'ab\x1' $'tab\there' $'\x01\x02ctl'
  'path/with\\backslash/name' 'abc雪\n雪def'
  $'\xff' $'ab\xffcd' $'\xc3' $'abc\xc3' $'\x7f' $'a\x01b\x1bc' $'\u0085next' $'雪\xff雪' $'\xe9\x9b' $'tail\xe9\x9b'
  "Package 雪 description ${(l:60::x:)empty}" "${(l:30::雪:)empty}" $'abc\u0301\u0301def雪ghi\u200bjkl' $'\ufeffbom text'
)
for mode in ascii unicode; do
  if [[ $mode == ascii ]]; then _ui_ascii_mode() { return 0; }; else _ui_ascii_mode() { return 1; }; fi
  for locale in C.UTF-8 C; do
    # The real predicate always selects ASCII markers outside UTF-8 locales.
    [[ $locale == C && $mode == unicode ]] && (( ! exhaustive )) && continue
    LC_ALL=$locale
    print -r -- "### mode=$mode locale=$locale"
    if (( exhaustive )); then
      lengths=( {0..80} ); widths=( {0..40} )
    elif [[ $locale == C ]]; then
      lengths=( 0 1 5 24 80 ); widths=( 0 1 3 4 5 24 )
    else
      lengths=( {0..7} 23 24 25 41 80 ); widths=( {0..7} 9 23 24 25 41 )
    fi
    for l in "${lengths[@]}"; do run_set "${ascii_base[1,l]}"; done
    (( exhaustive )) && widths=( {0..12} 17 24 40 ) || widths=( 0 1 2 3 5 9 17 )
    for text in "${unicode_fixtures[@]}"; do run_set "$text" "$exhaustive"; done
  done
done
LC_ALL=C.UTF-8
# Real marker-mode predicate (non-TTY plain mode) and fallback configurations.
unfunction _ui_ascii_mode
source "$repo/55-ui-helpers.zsh"
[[ -n ${2-} ]] && source "$2"
widths=( 0 1 2 3 4 5 9 24 )
print -r -- "### real ascii-mode predicate"
for text in "${ascii_base[1,30]}" $'ab雪́cd' 'a\nb\tc' $'́abc'; do run_set "$text"; done
saved_width=$functions[_ui_display_width]
saved_strip=$functions[_ui_strip_leading_marks_reply]
for config in no-width no-strip neither; do
  functions[_ui_display_width]=$saved_width
  functions[_ui_strip_leading_marks_reply]=$saved_strip
  case $config in
    no-width) unfunction _ui_display_width ;;
    no-strip) unfunction _ui_strip_leading_marks_reply ;;
    neither) unfunction _ui_display_width _ui_strip_leading_marks_reply ;;
  esac
  print -r -- "### fallback $config"
  for text in "${ascii_base[1,30]}" $'ab雪́cd' 'a\nb\tc' $'́abc' 'path/with\\backslash/name'; do
    for w in 0 1 2 3 4 5 9 24; do probe_safe "safe w=$w ${(qqqq)text}" "$w" "$text"; done
  done
done
functions[_ui_display_width]=$saved_width
functions[_ui_strip_leading_marks_reply]=$saved_strip
# Unset and outer-local scratch for representative calls.
print -r -- "### scratch states"
for call in '_ui_truncate_reply 9 abcdefghijklmnop' '_ui_pad_reply left 9 abcdefghijklmnop' '_ui_display_width abc'; do
  unset REPLY reply
  ${=call} >/dev/null; print -r -- "unset $call -> ${+REPLY}:${REPLY-}:${+reply}"
  () { local REPLY=outer; local -a reply=(o1 o2); ${=call} >/dev/null; print -r -- "local $call -> $REPLY:${(j:,:)reply}"; }
done
print -r -- "width-data-loaded=${_ZSH_UI_WIDTH_DATA_LOADED:-0}"
EOF_WIDTH_MATRIX
  IFS= read -r -d '' width_reference <<'EOF_WIDTH_REFERENCE'
_ui_char_width() {
  emulate -L zsh
  integer code=$1 low high middle
  if (( code < 128 )); then
    REPLY=1
    return 0
  fi
  if (( ! ${_ZSH_UI_WIDTH_DATA_LOADED:-0} )); then
    setopt localoptions no_aliases
    source "$_ZSH_UI_HELPERS_DIR/lib/ui-width-data.zsh" || return 1
  fi
  low=1
  high=${#_ZSH_UI_ZERO_START}
  while (( low <= high )); do
    middle=$(( (low + high) / 2 ))
    if (( code < _ZSH_UI_ZERO_START[middle] )); then
      high=$(( middle - 1 ))
    elif (( code > _ZSH_UI_ZERO_END[middle] )); then
      low=$(( middle + 1 ))
    else
      REPLY=0
      return 0
    fi
  done
  low=1
  high=${#_ZSH_UI_WIDE_START}
  while (( low <= high )); do
    middle=$(( (low + high) / 2 ))
    if (( code < _ZSH_UI_WIDE_START[middle] )); then
      high=$(( middle - 1 ))
    elif (( code > _ZSH_UI_WIDE_END[middle] )); then
      low=$(( middle + 1 ))
    else
      REPLY=2
      return 0
    fi
  done
  REPLY=1
}

_ui_display_width() {
  emulate -L zsh
  setopt MULTIBYTE

  local text=$1 char
  local non_ascii_pattern='*[^ -~]*'
  integer index code width=0

  if [[ $text != ${~non_ascii_pattern} ]]; then
    REPLY=${#text}
    return 0
  fi

  for (( index = 1; index <= ${#text}; index++ )); do
    char=${text[$index]}
    printf -v code '%d' "'$char"
    _ui_char_width $code
    (( width += REPLY ))
  done
  REPLY=$width
}

_ui_strip_leading_marks_reply() {
  emulate -L zsh
  setopt MULTIBYTE
  local text=$1 char
  integer code
  while [[ -n $text ]]; do
    char=$text[1]
    printf -v code '%d' "'$char"
    _ui_char_width $code
    (( REPLY == 0 )) || break
    text=${text[2,-1]}
  done
  REPLY=$text
}

_ui_truncate_reply() {
  emulate -L zsh
  setopt MULTIBYTE

  local width=$1
  shift

  local text="$*"
  local marker='…'
  local char prefix='' suffix=''
  integer index code char_width text_width marker_width left right prefix_width suffix_width

  (( width > 0 )) || {
    REPLY=''
    return 0
  }

  if _ui_ascii_mode; then
    marker='...'
  fi

  _ui_display_width "$text"
  text_width=$REPLY
  if (( text_width <= width )); then
    REPLY=$text
    return 0
  fi

  _ui_display_width "$marker"
  marker_width=$REPLY
  if (( width <= marker_width + 1 )); then
    prefix=''
    prefix_width=0
    for (( index = 1; index <= ${#text}; index++ )); do
      char=${text[$index]}
      printf -v code '%d' "'$char"
      _ui_char_width $code
      char_width=$REPLY
      (( prefix_width + char_width > width )) && break
      prefix+=$char
      (( prefix_width += char_width ))
    done
    REPLY=$prefix
    return 0
  fi

  left=$(( (width - marker_width) / 2 ))
  right=$(( width - marker_width - left ))

  prefix=''
  prefix_width=0
  for (( index = 1; index <= ${#text}; index++ )); do
    char=${text[$index]}
    printf -v code '%d' "'$char"
    _ui_char_width $code
    char_width=$REPLY
    (( prefix_width + char_width > left )) && break
    prefix+=$char
    (( prefix_width += char_width ))
  done

  suffix=''
  suffix_width=0
  for (( index = ${#text}; index >= 1; index-- )); do
    char=${text[$index]}
    printf -v code '%d' "'$char"
    _ui_char_width $code
    char_width=$REPLY
    (( suffix_width + char_width > right )) && break
    suffix="${char}${suffix}"
    (( suffix_width += char_width ))
  done

  # A suffix must not attach a discarded base character's combining marks
  # to the ellipsis. Keep complete base-plus-mark sequences at the cut.
  _ui_strip_leading_marks_reply "$suffix"
  REPLY="${prefix}${marker}${REPLY}"
}

_ui_truncate() {
  _ui_truncate_reply "$@"
  print -r -- "$REPLY"
}

_ui_pad_reply() {
  emulate -L zsh

  # 'right' = right-align text (leading spaces); 'left' = left-align (trailing spaces)
  local align=$1
  local width=$2
  shift 2

  _ui_truncate_reply "$width" "$*"
  local text=$REPLY
  local text_width
  integer padding_width

  _ui_display_width "$text"
  text_width=$REPLY
  padding_width=$(( width - text_width ))

  (( padding_width < 0 )) && padding_width=0

  if [[ $align == right ]]; then
    printf -v REPLY '%*s%s' "$padding_width" '' "$text"
  else
    printf -v REPLY '%s%*s' "$text" "$padding_width" ''
  fi
}

_ui_pad() {
  _ui_pad_reply "$@"
  print -nr -- "$REPLY"
}

_ui_safe_truncate() {
  emulate -L zsh

  local width=$1
  shift

  local text="$*"
  local marker='…'
  local token pair quad prefix='' suffix=''
  local -a tokens
  integer index left right token_width prefix_width suffix_width text_width marker_width
  integer have_display_width=$(( $+functions[_ui_display_width] ))

  (( width > 0 )) || {
    print -r -- ''
    return 0
  }

  if _ui_ascii_mode; then
    marker='...'
  fi

  if (( have_display_width )); then
    _ui_display_width "$text"
    text_width=$REPLY
    _ui_display_width "$marker"
    marker_width=$REPLY
  else
    text_width=${#text}
    marker_width=${#marker}
  fi

  if (( text_width <= width )); then
    print -r -- "$text"
    return 0
  fi

  if (( width <= marker_width )); then
    print -r -- "${marker[1,width]}"
    return 0
  fi

  for (( index = 1; index <= ${#text}; index++ )); do
    token=${text[$index]}

    if [[ $token == $'\\' ]]; then
      pair=${text[$index,$(( index + 1 ))]}
      quad=${text[$index,$(( index + 3 ))]}

      if [[ $quad == \\x[0-9a-fA-F][0-9a-fA-F] ]]; then
        token=$quad
        (( index += 3 ))
      else
        case $pair in
          '\n'|'\r'|'\t'|'\e'|'\a'|'\b'|'\f'|'\v')
            token=$pair
            (( index++ ))
            ;;
        esac
      fi
    fi

    tokens+=("$token")
  done

  left=$(( (width - marker_width) / 2 ))
  right=$(( width - marker_width - left ))

  prefix_width=0
  for token in "${tokens[@]}"; do
    if (( have_display_width )); then
      _ui_display_width "$token"
      token_width=$REPLY
    else
      token_width=${#token}
    fi
    (( prefix_width + token_width <= left )) || break
    prefix+=$token
    (( prefix_width += token_width ))
  done

  suffix_width=0
  for (( index = ${#tokens[@]}; index >= 1; index-- )); do
    token=${tokens[$index]}
    if (( have_display_width )); then
      _ui_display_width "$token"
      token_width=$REPLY
    else
      token_width=${#token}
    fi
    (( suffix_width + token_width <= right )) || break
    suffix="${token}${suffix}"
    (( suffix_width += token_width ))
  done

  if (( $+functions[_ui_strip_leading_marks_reply] )); then
    _ui_strip_leading_marks_reply "$suffix"
    suffix=$REPLY
  fi
  print -r -- "${prefix}${marker}${suffix}"
}
EOF_WIDTH_REFERENCE

  print -r -- "$width_matrix" >| "$tmp_dir/width-matrix.zsh"
  print -r -- "$width_reference" >| "$tmp_dir/width-reference.zsh"
  command mkdir -p -- "$tmp_dir/width-live" "$tmp_dir/width-frozen"
  zsh -f "$tmp_dir/width-matrix.zsh" "$repo_dir" '' '' "$tmp_dir/width-live" >| "$tmp_dir/width-live.txt" 2>&1 &
  live_pid=$!
  zsh -f "$tmp_dir/width-matrix.zsh" "$repo_dir" "$tmp_dir/width-reference.zsh" '' "$tmp_dir/width-frozen" >| "$tmp_dir/width-frozen.txt" 2>&1 &
  frozen_pid=$!
  wait $live_pid; live_status=$?
  wait $frozen_pid; frozen_status=$?
  assert_status "$live_status:$frozen_status" 0:0 'width oracle matrix runs with live and frozen helpers' || return 1
  if [[ "$(<"$tmp_dir/width-live.txt")" != "$(<"$tmp_dir/width-frozen.txt")" ]]; then
    print -u2 -- 'not ok: width, truncation and padding match frozen helpers'
    command diff -- "$tmp_dir/width-frozen.txt" "$tmp_dir/width-live.txt" | command head -40 >&2
    return 1
  fi
  print -- 'ok: width, truncation and padding match frozen helpers across ASCII, Unicode, escapes and locales'

  local loaded
  loaded=$(LC_ALL=C.UTF-8 zsh -fc '
    source "$1/55-ui-helpers.zsh"
    source "$1/lib/functions-common.zsh"
    _ui_display_width "plain ascii label"
    _ui_truncate_reply 9 "plain ascii label"
    _ui_pad_reply left 9 "plain ascii label"
    _ui_safe_truncate_reply 9 "plain ascii label"
    print -r -- "${_ZSH_UI_WIDTH_DATA_LOADED:-0}"' width "$repo_dir")
  assert_equals "$loaded" 0 'ASCII width and truncation leave Unicode width tables unloaded' || return 1
}

# Frozen pre-chunking collector: exact records, scan state, scratch and
# dusage/bigfiles output across tab, KiB, control, Unicode and tail cases,
# on both the sysread path and the read fallback.
test_scan_record_oracle() {
  local scan_matrix scan_reference live frozen fallback
  integer rc

  IFS= read -r -d '' scan_matrix <<'EOF_SCAN_MATRIX'
# Usage: zsh -f scan-matrix.zsh repo scratch [reference] [fallback]
emulate -L zsh
setopt NO_UNSET
repo=$1 scratch=$2
source "$repo/55-ui-helpers.zsh"
source "$repo/60-functions.zsh"
_zsh_functions_load files || exit 90
[[ -n ${3-} ]] && source "$3"
if [[ ${4-} == fallback ]]; then
  # Simulate a build without zsh/system to exercise the read fallback.
  zmodload() { [[ $* == *zsh/system* ]] && return 1; builtin zmodload "$@"; }
fi
functions[_ui_plain_mode]='return 0'
command mkdir -p -- "$scratch/bin" "$scratch/target/entry" "$scratch/tree"
print -r -- 'x' >| "$scratch/tree/file"
print -r -- '#!/bin/sh
cat -- "$SCAN_FIXTURE"
exit "${SCAN_DU_STATUS:-0}"' >| "$scratch/bin/du"
print -r -- '#!/bin/sh
printf "%s\0" "$SCAN_FIND_PATH"
exit "${SCAN_FIND_STATUS:-0}"' >| "$scratch/bin/find"
command chmod +x -- "$scratch/bin/du" "$scratch/bin/find"
path=("$scratch/bin" $path)
export SCAN_FIXTURE=$scratch/fixture SCAN_FIND_PATH=$scratch/tree/file
export TMPDIR=$scratch
typeset -A fixtures
fixtures=(
  empty ''
  simple $'1\ta\0'
  malformed $'x1\ta\0-1\tb\0001.5\tc\0 1\td\0001 \te\0\0\0\0002\tok\0'
  tabs $'\t\t3\tlead\0004\t\tdouble\0005\ttrail\t\t\0006\tin\tner\0007\0008\t\0\t\0009\ta\t\tb\t\0'
  controls $'10\tline1\nline2\00011\t\r\e\x01\x7f\00012\t\\back\\slash\0'
  unicode $'13\t雪.txt\00014\tcaf\xc3\xa9\xff\00015\t\xe9\x9b\0'
  unterminated $'16\tok\00017\ttail-unterminated'
  ties $'5\tfile10\0005\tfile9\0005\tfile100\00050\t2\0005\t10\0005\tfile9\0'
)
typeset big=''
integer i
for (( i = 1; i <= 9000; i++ )); do
  if (( i % 997 == 0 )); then big+=$'\t'"$i"$'\t\tpath/'"$i"$'\t\0'; else big+="$((i % 300))"$'\t'"/synthetic/dir-$((i % 17))/file $i"$'\0'; fi
done
fixtures[big]=$big
# Normalize the per-run scratch path so live and frozen runs compare exactly.
norm() {
  local text
  IFS= read -r -d '' text < "$1"
  print -rn -- "${text//$scratch/SCRATCH}"
}
report() {
  print -r -- "records=${#records} sha=$(print -rn -- "${(j:|:)${(@qqqq)records}}" | command cksum)"
  (( ${#records} <= 40 )) && print -r -- "${(j:|:)${(@qqqq)records}}"
  print -r -- "result=${(j:,:)${(@kv)scan_result}} signal=$signal_status"
}
for name in ${(ko)fixtures}; do
  print -rn -- "${fixtures[$name]}" >| "$scratch/fixture"
  for du_status in 0 1; do
    export SCAN_DU_STATUS=$du_status
    print -r -- "== $name du=$du_status"
    () {
      local -a records
      local -A scan_result
      integer signal_status=0 rc
      REPLY=sentinel; reply=(one two)
      _zsh_scan_collect dusage "$scratch/target" "$scratch/target/entry"; rc=$?
      print -r -- "collect rc=$rc scratch=$REPLY:${(j:,:)reply}"
      report
      _zsh_scan_collect bigfiles "$scratch/tree"; rc=$?
      print -r -- "collect-bigfiles rc=$rc"
      report
    }
    dusage "$scratch/target" 30 >| "$scratch/out" 2>| "$scratch/err"; rc=$?
    print -r -- "dusage rc=$rc out=$(norm "$scratch/out" | command cksum) err=${(qqqq)$(norm "$scratch/err")}"
    (( ${#fixtures[$name]} < 400 )) && norm "$scratch/out"
    bigfiles "$scratch/tree" 7 >| "$scratch/out" 2>| "$scratch/err"; rc=$?
    print -r -- "bigfiles rc=$rc out=$(norm "$scratch/out" | command cksum) err=${(qqqq)$(norm "$scratch/err")}"
    (( ${#fixtures[$name]} < 400 )) && norm "$scratch/out"
  done
done
unset SCAN_DU_STATUS
# Partial find with a successful du.
export SCAN_FIND_STATUS=1
print -rn -- $'3\tfound\0' >| "$scratch/fixture"
bigfiles "$scratch/tree" 5 >| "$scratch/out" 2>| "$scratch/err"; rc=$?
print -r -- "partial-find rc=$rc out=${(qqqq)$(norm "$scratch/out")} err=${(qqqq)$(norm "$scratch/err")}"
leftovers=( "$scratch"/(dusage|bigfiles).*(N) )
print -r -- "leftovers=${#leftovers}"
EOF_SCAN_MATRIX
  IFS= read -r -d '' scan_reference <<'EOF_SCAN_REFERENCE'
_zsh_scan_collect() {
  emulate -L zsh
  setopt localtraps
  local mode=$1 target=$2 entry_path kib path_list_file='' raw_output_file=''
  integer du_status=0 find_status=0 result_status=0
  shift 2
  trap 'signal_status=130; return 130' INT
  trap 'signal_status=143; return 143' TERM
  trap 'signal_status=129; return 129' HUP
  records=()
  scan_result=( state complete status 0 du_status 0 find_status 0 diagnostic '' )
  {
    path_list_file=$(command mktemp "${TMPDIR:-/tmp}/${mode}.paths.XXXXXX") || return 1
    raw_output_file=$(command mktemp "${TMPDIR:-/tmp}/${mode}.raw.XXXXXX") || return 1
    if [[ $mode == dusage ]]; then
      for entry_path in "$@"; do
        print -rn -- "$entry_path"$'\0'
      done >"$path_list_file"
      command du -sk --null --files0-from="$path_list_file" 2>/dev/null >"$raw_output_file"
      du_status=$?
    else
      command find "$target" -type f -print0 2>/dev/null >"$path_list_file"
      find_status=$?
      if [[ -s $path_list_file ]]; then
        command du -k --null --files0-from="$path_list_file" 2>/dev/null >"$raw_output_file"
        du_status=$?
      fi
    fi
    while IFS=$'\t' read -r -d '' kib entry_path; do
      [[ $kib == <-> ]] || continue
      records+=("${kib}"$'\t'"${entry_path}")
    done <"$raw_output_file"
  } always {
    command rm -f -- "$path_list_file" "$raw_output_file"
  }
  scan_result[du_status]=$du_status
  scan_result[find_status]=$find_status
  if (( find_status )); then
    result_status=$find_status
    scan_result[diagnostic]="find exit $find_status"
  fi
  if (( du_status )); then
    result_status=$du_status
    [[ -n ${scan_result[diagnostic]} ]] && scan_result[diagnostic]+=', '
    scan_result[diagnostic]+="du exit $du_status"
  fi
  scan_result[status]=$result_status
  (( result_status )) && scan_result[state]=partial
  return 0
}
EOF_SCAN_REFERENCE

  print -r -- "$scan_matrix" >| "$tmp_dir/scan-matrix.zsh"
  print -r -- "$scan_reference" >| "$tmp_dir/scan-reference.zsh"
  command mkdir -p -- "$tmp_dir/scan-live" "$tmp_dir/scan-frozen" "$tmp_dir/scan-fallback"
  live=$(LC_ALL=C.UTF-8 zsh -f "$tmp_dir/scan-matrix.zsh" "$repo_dir" "$tmp_dir/scan-live" '' '' 2>&1)
  rc=$?
  assert_status "$rc" 0 'scan record oracle runs with the live collector' || return 1
  frozen=$(LC_ALL=C.UTF-8 zsh -f "$tmp_dir/scan-matrix.zsh" "$repo_dir" "$tmp_dir/scan-frozen" "$tmp_dir/scan-reference.zsh" '' 2>&1)
  fallback=$(LC_ALL=C.UTF-8 zsh -f "$tmp_dir/scan-matrix.zsh" "$repo_dir" "$tmp_dir/scan-fallback" '' fallback 2>&1)
  if [[ $live != "$frozen" || $fallback != "$frozen" ]]; then
    print -u2 -- 'not ok: scan records match the frozen collector'
    command diff <(print -r -- "$frozen") <(print -r -- "$live") | command head -30 >&2
    command diff <(print -r -- "$frozen") <(print -r -- "$fallback") | command head -30 >&2
    return 1
  fi
  assert_contains "$live" 'leftovers=0' 'scan record oracle leaves no temporary files' || return 1
  print -- 'ok: chunked and fallback scan records match the frozen collector'
}

# A signal that arrives while records are being ingested is recorded for the
# caller in signal_status, leaves a partial record prefix and removes both
# temporary files (matching the pre-chunking read loop).
test_scan_ingestion_signal() {
  emulate -L zsh

  local fakebin="$tmp_dir/scan-signal-bin" fixture_dir="$tmp_dir/scan-signal"
  local raw="$tmp_dir/scan-signal-raw" content=$'123\t/synthetic/path/abcdefghijkl/x\0' signal_name output
  local watcher="$tmp_dir/scan-signal-watch.zsh" marker="$tmp_dir/scan-signal-marker" outcome=''
  integer expected index status_value record_count attempt
  local -a leftovers

  # A timed signal could land before ingestion starts or after it ends. Instead
  # a watcher follows the collector's read offset in du's output through
  # /proc/<pid>/fdinfo and signals inside the ingestion window.
  if [[ ! -r /proc/$$/fdinfo/0 ]]; then
    print -r -- 'skip: scan ingestion signal checks need /proc/<pid>/fdinfo'
    return 0
  fi

  command mkdir -p -- "$fakebin" "$fixture_dir/entry"
  # 262,144 fixed records (9 MiB); no adaptive growth.
  for (( index = 0; index < 18; index++ )); do content+=$content; done
  print -rn -- "$content" >| "$raw"
  print -r -- '#!/bin/sh
raw=$(readlink "/proc/$$/fd/1")
cat -- "$SCAN_SIGNAL_RAW"
"$SCAN_SIGNAL_ZSH" -f "$SCAN_SIGNAL_WATCHER" "$PPID" "$raw" "$SCAN_SIGNAL_NAME" "$SCAN_SIGNAL_MARKER" </dev/null >/dev/null 2>&1 &
exit 0' >| "$fakebin/du"
  command chmod +x -- "$fakebin/du"
  # Signal only after two 64 KiB reads (the first chunk's records are stored)
  # and before half the file, leaving ingestion still running. Polls every
  # 10 ms, stops after 20 s or when the collector exits, and reports the outcome.
  print -r -- 'emulate -L zsh
zmodload -F zsh/stat b:zstat || exit 1
zmodload zsh/zselect || exit 1
local parent=$1 raw=$2 signal_name=$3 marker=$4 fd line
local -a target size
integer polls pos=-1 low=131072 high
zstat -A size +size -- "$raw" || exit 1
high=$(( size[1] / 2 ))
for (( polls = 0; polls < 2000; polls++ )); do
  [[ -d /proc/$parent ]] || break
  for fd in /proc/$parent/fd/<->(N); do
    zstat -L -A target +link -- "$fd" 2>/dev/null || continue
    [[ ${target[1]} == "$raw" ]] || continue
    while IFS= read -r line; do
      if [[ $line == pos:* ]]; then
        pos=${line##*[[:space:]]}
        break
      fi
    done <"/proc/$parent/fdinfo/${fd:t}" 2>/dev/null
    if (( pos > low && pos <= high )); then
      print -r -- "fired $pos ${size[1]}" >| "$marker"
      kill -s "$signal_name" "$parent"
      exit 0
    fi
  done
  zselect -t 1
done
print -r -- "missed $pos ${size[1]}" >| "$marker"' >| "$watcher"
  for signal_name expected in INT 130 TERM 143; do
    # Only a missed window is retried, at most three times; a fired signal is final.
    for (( attempt = 1; attempt <= 3; attempt++ )); do
      command rm -f -- "$marker"
      output=$(PATH="$fakebin:$PATH" TMPDIR=$tmp_dir SCAN_SIGNAL_RAW=$raw SCAN_SIGNAL_NAME=$signal_name \
        SCAN_SIGNAL_ZSH=${commands[zsh]} SCAN_SIGNAL_WATCHER=$watcher SCAN_SIGNAL_MARKER=$marker \
        zsh -fc 'source "$1/55-ui-helpers.zsh"; source "$1/60-functions.zsh"; _zsh_functions_load files || exit 90
          typeset -a records; typeset -A scan_result; integer signal_status=0
          _zsh_scan_collect dusage "$2" "$2/entry"
          print -r -- "$signal_status ${#records}"' \
        scan-signal "$repo_dir" "$fixture_dir")
      for (( index = 0; index < 250; index++ )); do
        [[ -s $marker ]] && break
        command sleep 0.1
      done
      outcome=''
      [[ -s $marker ]] && outcome=$(<"$marker")
      [[ $outcome == fired* ]] && break
    done
    [[ $outcome == fired* ]] || {
      print -u2 -- "not ok: $signal_name watcher never observed the ingestion window (${outcome:-no outcome})"
      return 1
    }
    status_value=${output%% *}
    record_count=${output##* }
    assert_equals "$status_value" "$expected" "scan collection records $signal_name during record ingestion" || return 1
    (( record_count > 0 && record_count < 262144 )) || {
      print -u2 -- "not ok: $signal_name during ingestion keeps a partial record prefix ($output; $outcome)"
      return 1
    }
    leftovers=( "$tmp_dir"/dusage.*(N) )
    assert_equals "${#leftovers[@]}" 0 "scan collection removes temporary files after $signal_name during ingestion" || return 1
  done
}

test_scan_count_is_honored() (
  local fixture="$tmp_dir/count-fixture" output
  integer index

  command mkdir -p -- "$fixture" || return 1
  for (( index = 1; index <= 30; index++ )); do
    print -r -- data > "$fixture/file$index"
  done

  # A 12-row terminal must not cut an explicit count of 25.
  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  functions[_ui_term_height]='print -r -- 12'
  output=$(bigfiles "$fixture" 25 2>&1)
  assert_contains "$output" 'showing 25/30 files' 'bigfiles honors an explicit count on a short terminal' || return 1
  assert_contains "$output" '+5 not shown' 'bigfiles counts rows beyond the requested count' || return 1
  output=$(dusage "$fixture" 25 2>&1)
  assert_contains "$output" 'showing 25/30 entries' 'dusage honors an explicit count on a short terminal' || return 1
)

test_ports_order_and_filter() (
  local fakebin="$tmp_dir/ports-bin" output

  command mkdir -p -- "$fakebin" || return 1
  print -r -- '#!/bin/sh
cat <<"FIXTURE"
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
udp   UNCONN 0      0      127.0.0.1:53       0.0.0.0:*
udp   UNCONN 0      0      0.0.0.0:5353       0.0.0.0:*         users:(("avahi",pid=11,fd=3))
tcp   LISTEN 0      128    0.0.0.0:22         0.0.0.0:*
tcp   LISTEN 0      128    127.0.0.1:8080     0.0.0.0:*         users:(("nginx",pid=22,fd=6))
tcp   LISTEN 0      128    [::]:443           [::]:*            users:(("Caddy",pid=33,fd=7))
FIXTURE' > "$fakebin/ss"
  command chmod +x -- "$fakebin/ss"
  PATH="$fakebin:$PATH"
  rehash

  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  functions[_ui_term_height]='print -r -- 5'
  output=$(ports)
  assert_status "$?" 0 'ports succeeds on a short terminal' || return 1
  [[ $output == *'] 0.0.0.0'*':   22'*':  443'*': 8080'*'[udp]'*':   53'*': 5353'* ]] || {
    print -u2 -- 'not ok: ports lists every socket, TCP before UDP, by port'
    print -u2 -- "output: $output"
    return 1
  }
  print -- 'ok: ports lists every socket, TCP before UDP, by port'
  assert_contains "$output" 'sudo ss -tulnp' 'ports explains hidden owners' || return 1

  output=$(ports 8080)
  assert_contains "$output" 'nginx' 'ports filters by exact port' || return 1
  assert_not_contains "$output" 'Caddy' 'a port filter excludes other sockets' || return 1
  assert_not_contains "$output" 'sudo ss' 'ports skips the owner hint when every owner is known' || return 1
  output=$(ports caddy)
  assert_contains "$output" 'Caddy' 'ports filters by process name, ignoring case' || return 1
  assert_not_contains "$output" 'nginx' 'a process filter excludes other sockets' || return 1
  output=$(ports 80 2>&1)
  assert_status "$?" 1 'ports matches a port exactly and fails when nothing matches' || return 1
  assert_contains "$output" "no listening sockets match '80'" 'ports names a filter with no match' || return 1

  functions[_ui_plain_mode]='return 0'
  output=$(ports)
  assert_contains "$output" 'udp   UNCONN' 'plain ports keeps native output' || return 1
  assert_equals "${${(@f)output}[1]}" 'Netid State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process' 'plain ports keeps the header line first' || return 1
  assert_equals "${#${(@f)output}}" 6 'plain ports keeps every row' || return 1
  assert_equals "${(j:,:)${(@)${(@f)output}[2,6]%% *}}" 'tcp,tcp,tcp,udp,udp' 'plain ports lists TCP rows before UDP rows' || return 1
  assert_equals "${${(@f)output}[2]}" 'tcp   LISTEN 0      128    0.0.0.0:22         0.0.0.0:*' 'plain ports keeps native row text and ss order within a protocol' || return 1
  output=$(ports 53)
  assert_equals "${${(@f)output}[1]}" 'Netid State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process' 'plain filtered ports keeps the header first' || return 1
  output=$(ports nginx)
  assert_contains "$output" 'Netid State' 'plain filtered ports keeps the header' || return 1
  assert_contains "$output" 'pid=22' 'plain filtered ports keeps the match' || return 1
  assert_not_contains "$output" 'Caddy' 'plain filtered ports drops other sockets' || return 1
  output=$(ports a b 2>&1)
  assert_status "$?" 1 'ports rejects extra arguments' || return 1
)

# ZSH-098: rich ports collapses identical sockets; rich path marks repeats.
test_ports_and_path_duplicates() (
  local fakebin="$tmp_dir/ports-dup-bin" output
  setopt localoptions extendedglob

  command mkdir -p -- "$fakebin" || return 1
  print -r -- '#!/bin/sh
cat <<"FIXTURE"
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
udp   UNCONN 0      0      [::]:41641         [::]:*
udp   UNCONN 0      0      [::]:41641         [::]:*
udp   UNCONN 0      0      [::]:41641         [::]:*
tcp   LISTEN 0      128    0.0.0.0:22         0.0.0.0:*         users:(("sshd",pid=9,fd=3))
FIXTURE' > "$fakebin/ss"
  command chmod +x -- "$fakebin/ss"
  PATH="$fakebin:$PATH"
  rehash

  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  output=$(ports)
  output=${output//$'\e'\[[0-9;]##m/}
  assert_contains "$output" 'Sockets: 4 (2 distinct; repeats shown as ' 'rich ports counts every socket and the distinct rows' || return 1
  local -a out_lines matches
  out_lines=( "${(@f)output}" )
  matches=( "${(@M)out_lines:#*41641*}" )
  assert_equals "${#matches}" 1 'identical socket rows render once' || return 1
  [[ ${matches[1]} == *(×|x)3 ]]
  assert_status "$?" 0 'a collapsed socket row carries its count' || return 1
  matches=( "${(@M)out_lines:#*:   22*}" )
  [[ ${#matches} == 1 && ${matches[1]} != *(×|x)<->* ]]
  assert_status "$?" 0 'a unique socket row carries no count' || return 1

  # ZSH-102: a process name is data, never code or arithmetic.
  local marker_file="$tmp_dir/ports-injected" errors hostile_bin="$tmp_dir/ports-hostile-bin"
  command mkdir -p -- "$hostile_bin" || return 1
  print -r -- '#!/bin/sh
cat <<"FIXTURE"
Netid State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
tcp   LISTEN 0      128    127.0.0.1:8080     0.0.0.0:*         users:(("$(touch '"$marker_file"')",pid=1,fd=3))
tcp   LISTEN 0      128    127.0.0.1:8081     0.0.0.0:*         users:(("`touch '"$marker_file"'`",pid=2,fd=3))
udp   UNCONN 0      0      127.0.0.1:9999     0.0.0.0:*         users:(("foo]bar",pid=3,fd=3))
udp   UNCONN 0      0      127.0.0.1:9999     0.0.0.0:*         users:(("foo]bar",pid=3,fd=3))
udp   UNCONN 0      0      127.0.0.1:9998     0.0.0.0:*         users:(("a[1+1]",pid=4,fd=3))
udp   UNCONN 0      0      127.0.0.1:9998     0.0.0.0:*         users:(("a[1+1]",pid=4,fd=3))
FIXTURE
printf '"'"'udp   UNCONN 0      0      127.0.0.1:9997     0.0.0.0:*         users:(("x",pid=\033]0;PWN\007)",pid=5,fd=3))\n'"'"'' > "$hostile_bin/ss"
  command chmod +x -- "$hostile_bin/ss"
  output=$(PATH="$hostile_bin:$PATH" ports 2>"$tmp_dir/ports-errors")
  errors=$(<"$tmp_dir/ports-errors")
  output=${output//$'\e'\[[0-9;]##m/}
  [[ ! -e $marker_file ]]
  assert_status "$?" 0 'rich ports never runs code from a process name' || return 1
  assert_equals "$errors" '' 'rich ports reports no math errors for bracketed process names' || return 1
  assert_contains "$output" 'Sockets: 7 (5 distinct; repeats shown as ' 'rich ports counts hostile rows like any other' || return 1
  [[ $output != *$'\e]'* && $output != *$'\a'* ]]
  assert_status "$?" 0 'rich ports prints no raw terminal escape from a steered pid field' || return 1
  out_lines=( "${(@f)output}" )
  matches=( "${(@M)out_lines:#*foo\]bar*}" )
  [[ ${#matches} == 1 && ${matches[1]} == *(×|x)2 ]]
  assert_status "$?" 0 'identical rows with an unbalanced bracket collapse with a count' || return 1
  matches=( "${(@M)out_lines:#*a\[1+1\]*}" )
  [[ ${#matches} == 1 && ${matches[1]} == *(×|x)2 ]]
  assert_status "$?" 0 'identical rows with a subscript-like name collapse with a count' || return 1

  output=$(PATH="/first:/second::/first:$PATH" path)
  output=${output//$'\e'\[[0-9;]##m/}
  assert_contains "$output" '   4 /first (duplicate of #1)' 'rich path marks a repeated entry with its first position' || return 1
  assert_contains "$output" '   3 .' 'rich path still shows an empty entry' || return 1
  assert_not_contains "$output" '   1 /first (duplicate' 'the first occurrence is not marked' || return 1

  functions[_ui_plain_mode]='return 0'
  output=$(ports)
  assert_equals "${#${(@f)output}}" 5 'plain ports keeps every duplicate row' || return 1
  output=$(PATH="/first:/second::/first" path)
  assert_equals "$output" $'/first\n/second\n\n/first' 'plain path is unchanged' || return 1
)

# ZSH-091: ff skips .git directories by default on every backend.
test_ff_skips_git_directory() (
  local fixture="$tmp_dir/ff-git" find_only="$tmp_dir/ff-git-find-only" output
  command mkdir -p -- "$fixture/.git/refs/needle-ref" "$fixture/src" "$find_only" || return 1
  : > "$fixture/.git/needle-object"
  : > "$fixture/src/needle.txt"
  : > "$fixture/.needle-hidden"
  : > "$fixture/src/.git"
  command ln -sf -- "${commands[find]}" "$find_only/find"
  builtin cd -- "$fixture" || return 1

  output=$(PATH=$find_only ff needle)
  assert_not_contains "$output" '.git/' 'ff find fallback skips .git by default' || return 1
  assert_contains "$output" './src/needle.txt' 'ff find fallback still finds ordinary matches' || return 1
  assert_contains "$output" './.needle-hidden' 'ff find fallback still finds hidden files outside .git' || return 1
  output=$(PATH=$find_only ff --no-ignore needle 2>/dev/null)
  assert_contains "$output" './.git/needle-object' 'ff --no-ignore includes .git with find' || return 1
  output=$(PATH=$find_only ff git src)
  assert_contains "$output" 'src/.git' 'ff find fallback still lists a .git file, as in a worktree' || return 1
  output=$(PATH=$find_only ff needle .git)
  assert_contains "$output" '.git/needle-object' 'ff searches inside .git when it is the requested path' || return 1

  if command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1; then
    output=$(ff needle)
    assert_not_contains "$output" '.git/' 'ff with fd skips .git by default' || return 1
    assert_contains "$output" '.needle-hidden' 'ff with fd still finds hidden files outside .git' || return 1
    output=$(ff git src)
    assert_contains "$output" 'src/.git' 'ff with fd still lists a .git file, as in a worktree' || return 1
    output=$(ff --no-ignore needle)
    assert_contains "$output" '.git/needle-object' 'ff --no-ignore includes .git with fd' || return 1
  fi
)

test_ff_keeps_paths_as_typed() (
  local fixture="$tmp_dir/ff-fixture" find_only="$tmp_dir/ff-find-only" output

  command mkdir -p -- "$fixture/sub" "$fixture/-dash" "$find_only" || return 1
  : > "$fixture/sub/match.txt"
  : > "$fixture/-dash/other-match.txt"
  command ln -sf -- "${commands[find]}" "$find_only/find"
  builtin cd -- "$fixture" || return 1

  output=$(PATH=$find_only ff match) || return 1
  assert_contains "$output" './sub/match.txt' 'ff fallback prints relative results from the current directory' || return 1
  assert_not_contains "$output" "$fixture" 'ff fallback omits the absolute prefix for a relative search' || return 1
  output=$(PATH=$find_only ff match sub) || return 1
  assert_equals "$output" 'sub/match.txt' 'ff fallback keeps a relative path as typed' || return 1
  output=$(PATH=$find_only ff match "$fixture/sub") || return 1
  assert_equals "$output" "$fixture/sub/match.txt" 'ff fallback keeps an absolute path as typed' || return 1
  output=$(PATH=$find_only ff -- other -dash) || return 1
  assert_equals "$output" './-dash/other-match.txt' 'ff fallback protects a leading-dash search path' || return 1

  if command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1; then
    output=$(ff match) || return 1
    assert_contains "$output" 'sub/match.txt' 'ff finds matches with fd' || return 1
    assert_not_contains "$output" "$fixture" 'ff omits the absolute prefix with fd' || return 1
    output=$(ff -- other -dash) || return 1
    assert_contains "$output" 'other-match.txt' 'ff protects a leading-dash search path with fd' || return 1
  fi
)

test_bigfiles_ranks_outside_the_shell() (
  local fakebin="$tmp_dir/rank-bin" fixture="$tmp_dir/rank-fixture" raw="$tmp_dir/rank-raw" output
  local -a records
  local -A scan_result
  integer signal_status=0 index total=0
  local content=''

  command mkdir -p -- "$fakebin" "$fixture" || return 1
  : > "$fixture/file"
  for (( index = 1; index <= 40000; index++ )); do
    content+="$index"$'\t'"/tree/dir/file-$index"$'\0'
    (( total += index ))
  done
  print -rn -- "$content" > "$raw"
  print -r -- '#!/bin/sh
cat -- "$RANK_RAW"' > "$fakebin/du"
  command chmod +x -- "$fakebin/du"
  PATH="$fakebin:$PATH"
  export RANK_RAW=$raw
  rehash

  local scan_limit=3
  _zsh_scan_collect bigfiles "$fixture"
  assert_equals "${scan_result[count]}" 40000 'ranked scan counts every record' || return 1
  assert_equals "${scan_result[total_kib]}" "$total" 'ranked scan totals every record' || return 1
  (( ${#records} < 40000 )) || {
    print -u2 -- 'not ok: ranked scan loads only part of a large record set'
    return 1
  }
  print -- 'ok: ranked scan loads only part of a large record set'
  assert_equals "${records[1]%%$'\t'*}" 40000 'ranked scan starts at the largest record' || return 1
  unset scan_limit

  functions[_ui_plain_mode]='return 0'
  output=$(bigfiles "$fixture" 2) || return 1
  assert_equals "$output" $'39MiB    /tree/dir/file-40000\n39MiB    /tree/dir/file-39999' 'bigfiles prints the top rows of a ranked scan' || return 1
  output=$(bigfiles "$fixture" 0) || return 1
  assert_equals "$output" '' 'bigfiles with a count of 0 prints no rows' || return 1

  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  output=$(bigfiles "$fixture" 2 2>&1)
  assert_contains "$output" 'showing 2/40000 files' 'rich bigfiles reports the full count from a ranked scan' || return 1
  assert_contains "$output" 'Total: 763GiB' 'rich bigfiles reports the full total from a ranked scan' || return 1
)

# ZSH-097: bars agree with percentages, bigfiles bars compare listed files,
# and rich bigfiles shows paths relative to the target as typed.
test_usage_bars_and_relative_paths() (
  local fixture="$tmp_dir/usage-bars" output big_row small_row
  # The locale selects the bar character, so do not use the locale of the caller.
  local LC_ALL=C.UTF-8 NO_NERD_FONT=1 REPLY
  local _ZSH_UI_GLYPH_TIER
  _zsh_theme_resolve_glyph_tier auto && _ZSH_UI_GLYPH_TIER=$REPLY
  local saved_plain=${functions[_ui_plain_mode]} saved_width=${functions[_ui_term_width_reply]}
  setopt localoptions extendedglob
  command mkdir -p -- "$fixture/sub" || return 1
  command head -c 2097152 /dev/zero >"$fixture/big.bin" || return 1
  command head -c 65536 /dev/zero >"$fixture/sub/small.bin" || return 1
  command head -c 4096 /dev/zero >"$fixture/tiny.txt" || return 1

  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  output=$(builtin cd -- "$fixture" && bigfiles . 3 2>&1)
  output=${output//$'\e'\[[0-9;]##m/}
  big_row=${${(M)${(f)output}:#*big.bin*}[1]}
  small_row=${${(M)${(f)output}:#*small.bin*}[1]}
  assert_contains "$output" 'Bars: relative to the largest file' 'rich bigfiles states what its bars compare' || return 1
  [[ $big_row == *'█'(#c16)* && $small_row == *' █░'* ]]
  assert_status "$?" 0 'bigfiles bars differ for files of clearly different sizes' || { print -u2 -r -- "$output"; return 1; }
  [[ $big_row == '│ '?' big.bin '* && $small_row == '│ '?' sub/small.bin '* ]]
  assert_status "$?" 0 'bigfiles . shows paths relative to the target' || { print -u2 -r -- "$output"; return 1; }

  # Without a UTF-8 locale, the bars use #.
  LC_ALL=C
  _zsh_theme_resolve_glyph_tier auto && _ZSH_UI_GLYPH_TIER=$REPLY
  output=$(builtin cd -- "$fixture" && bigfiles . 3 2>&1)
  output=${output//$'\e'\[[0-9;]##m/}
  big_row=${${(M)${(f)output}:#*big.bin*}[1]}
  small_row=${${(M)${(f)output}:#*small.bin*}[1]}
  [[ $big_row == *'#'(#c16)* && $small_row == *' #'[^#]* && $output != *'█'* ]]
  assert_status "$?" 0 'bigfiles uses # bars without a UTF-8 locale' || { print -u2 -r -- "$output"; return 1; }
  LC_ALL=C.UTF-8
  _zsh_theme_resolve_glyph_tier auto && _ZSH_UI_GLYPH_TIER=$REPLY

  output=$(builtin cd -- "$tmp_dir" && bigfiles usage-bars/ 1 2>&1)
  assert_contains "$output" 'usage-bars/big.bin' 'bigfiles shows paths under the target as typed' || return 1

  output=$(dusage "$fixture" 5 2>&1)
  output=${output//$'\e'\[[0-9;]##m/}
  [[ ${${(M)${(f)output}:#*tiny.txt*}[1]} == *'<1% █'* ]]
  assert_status "$?" 0 'a non-zero entry under 1% reports <1% beside its one bar cell' || { print -u2 -r -- "$output"; return 1; }
  [[ $output != *' 0% █'* ]]
  assert_status "$?" 0 'no dusage row shows 0% beside a filled cell' || return 1

  functions[_ui_plain_mode]='return 0'
  output=$(bigfiles "$fixture" 1)
  assert_equals "$output" "2.0MiB   ${fixture:A}/big.bin" 'plain bigfiles keeps absolute paths' || return 1
)

test_dusage_ignores_a_global_scan_limit() (
  local fixture="$tmp_dir/scan-limit-fixture"
  local -a records
  local -A scan_result
  integer signal_status=0

  command mkdir -p -- "$fixture" || return 1
  print -r -- one > "$fixture/a"
  print -r -- two > "$fixture/b"

  # bigfiles sets its own local limit; only a stray global reaches dusage.
  typeset -g scan_limit=1
  _zsh_scan_collect dusage "$fixture" "$fixture/a" "$fixture/b"
  assert_equals "${+scan_result[count]}" 0 'dusage stays out of ranking with a stray global scan_limit' || return 1
  assert_equals "${#records}" 2 'dusage keeps every record with a stray global scan_limit' || return 1
)

test_scan_names_its_errors() (
  local fakebin="$tmp_dir/scan-errors-bin" fixture="$tmp_dir/scan-errors-fixture" scratch="$tmp_dir/scan-errors-tmp"
  local output stderr_part expected
  local -a leftovers
  integer rc

  command mkdir -p -- "$fakebin" "$fixture" "$scratch" || return 1
  : > "$fixture/entry"
  print -r -- '#!/bin/sh
printf "4\t%s/entry\0" "$SCAN_ERRORS_FIXTURE"
printf "du: cannot read directory locked\033[2J: Permission denied\n" >&2
printf "du: cannot read directory other: Permission denied\n" >&2
exit 1' > "$fakebin/du"
  command chmod +x -- "$fakebin/du"
  PATH="$fakebin:$PATH"
  export SCAN_ERRORS_FIXTURE=$fixture TMPDIR=$scratch
  rehash
  expected='2 error(s); first: du: cannot read directory locked\e[2J: Permission denied'

  functions[_ui_plain_mode]='return 0'
  output=$(dusage "$fixture" 5 2>"$scratch/stderr"); rc=$?
  stderr_part=$(<"$scratch/stderr")
  command rm -f -- "$scratch/stderr"
  assert_status "$rc" 1 'plain dusage still fails on a partial scan' || return 1
  assert_contains "$stderr_part" "dusage: scan errors: $expected" 'plain dusage names the first scan error on stderr' || return 1
  assert_not_contains "$output" 'Scan errors' 'plain dusage keeps scan errors off stdout' || return 1
  [[ $stderr_part != *$'\e'* ]] || {
    print -u2 -- 'not ok: scan errors never carry raw control bytes'
    return 1
  }
  print -- 'ok: scan errors never carry raw control bytes'

  functions[_ui_plain_mode]='return 1'
  functions[_ui_term_width_reply]='REPLY=120'
  output=$(dusage "$fixture" 5 2>/dev/null); rc=$?
  assert_status "$rc" 1 'rich dusage still fails on a partial scan' || return 1
  assert_contains "$output" "Scan errors: $expected" 'rich dusage names the first scan error' || return 1

  output=$(bigfiles "$fixture" 5 2>/dev/null); rc=$?
  assert_status "$rc" 1 'rich bigfiles still fails on a partial scan' || return 1
  assert_contains "$output" "Scan errors: $expected" 'rich bigfiles names the first scan error' || return 1

  functions[_ui_term_width_reply]='REPLY=60'
  output=$(dusage "$fixture" 5 2>/dev/null)
  # The error wraps under its label (ZSH-090); rejoin the panel lines.
  local wrapped_line joined='' in_errors=0
  for wrapped_line in "${(@f)output}"; do
    strip_sgr_reply "$wrapped_line"
    wrapped_line=$REPLY
    if [[ $wrapped_line == ('│ '|'| ')'Scan errors: '* ]]; then
      in_errors=1
      joined=${wrapped_line#?' '}
    elif (( in_errors )) && [[ $wrapped_line == ('│ '|'| ')'  '* ]]; then
      wrapped_line=${wrapped_line#?' '}
      joined+=" ${wrapped_line#"${wrapped_line%%[^ ]*}"}"
    else
      in_errors=0
    fi
  done
  assert_equals "${(j: :)${(s: :)joined}}" "${(j: :)${(s: :)${:-Scan errors: $expected}}}" 'a narrow dashboard keeps the whole scan error, wrapped under its label' || return 1

  leftovers=( "$scratch"/(dusage|bigfiles).*(N) )
  assert_equals "${#leftovers[@]}" 0 'scan error capture leaves no temporary files' || return 1
)

test_ft_whole_words() {
  emulate -L zsh
  local fixture="$tmp_dir/words.txt" grep_only="$tmp_dir/grep-only" output
  print -rl -- 'Port 80' 'reported' 'ports' 'port_name' > "$fixture"
  output=$(ft -w -i -F port "$fixture") || return 1
  # grep prefixes the line number, rg omits it when piped.
  assert_equals "${output#1:}" 'Port 80' 'ft -w combines with case folding and literal search' || return 1

  command mkdir -p -- "$grep_only"
  command ln -s -- "${commands[grep]}" "$grep_only/grep" || return 1
  output=$(PATH="$grep_only" ft --word-regexp --ignore-case 'po[r]t' "$fixture") || return 1
  assert_equals "$output" '1:Port 80' 'ft --word-regexp matches whole words in the grep fallback' || return 1
}

test_search_pick_open() {
  local ed_bin="$tmp_dir/editor-bin" ed_log="$tmp_dir/editor.log" name
  command mkdir -p -- "$ed_bin"
  for name in vim code cursor hx zed subl custom-ed; do
    print -r -- "#!/bin/sh
printf '%s|' '$name' >> \"$ed_log\"
printf '%s ' \"\$@\" >> \"$ed_log\"
printf '\n' >> \"$ed_log\"" > "$ed_bin/$name"
    command chmod +x -- "$ed_bin/$name"
  done

  : >| "$ed_log"
  VISUAL="$ed_bin/vim" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/code" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/cursor" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/hx" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/zed" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/subl" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/custom-ed" _search_pick_open 'foo.txt' '42'
  VISUAL="$ed_bin/code" _search_pick_open 'foo.txt' ''
  VISUAL="$ed_bin/code" _search_pick_open 'a:b.txt' '42'
  VISUAL="$ed_bin/hx" _search_pick_open 'a:b.txt' '42'

  local -a recorded=( "${(@f)$(<"$ed_log")}" )
  assert_equals "${recorded[1]}" 'vim|+42 foo.txt ' 'vim keeps +line syntax' || return 1
  assert_equals "${recorded[2]}" 'code|--goto foo.txt:42 ' 'code uses --goto file:line' || return 1
  assert_equals "${recorded[3]}" 'cursor|--goto foo.txt:42 ' 'cursor uses --goto file:line' || return 1
  assert_equals "${recorded[4]}" 'hx|foo.txt:42 ' 'hx uses file:line' || return 1
  assert_equals "${recorded[5]}" 'zed|foo.txt:42 ' 'zed uses file:line' || return 1
  assert_equals "${recorded[6]}" 'subl|foo.txt:42 ' 'subl uses file:line' || return 1
  assert_equals "${recorded[7]}" 'custom-ed|foo.txt ' 'unknown editors receive file only' || return 1
  assert_equals "${recorded[8]}" 'code|foo.txt ' 'missing line passes file only' || return 1
  assert_equals "${recorded[9]}" 'code|a:b.txt ' 'code skips --goto for paths containing colon' || return 1
  assert_equals "${recorded[10]}" 'hx|a:b.txt ' 'hx skips :line for paths containing colon' || return 1
}

main() {
  source "$repo_dir/55-ui-helpers.zsh"
  source "$repo_dir/60-functions.zsh"
  _zsh_functions_load || return 1

  functions[_ui_plain_mode]='return 0'

  test_missing_arguments || return 1
  test_local_emulation_and_leading_dash_operands || return 1
  test_usage_temp_cleanup || return 1
  test_usage_partial_scan || return 1
  test_usage_signal_cleanup || return 1
  test_scan_count_is_honored || return 1
  test_ports_order_and_filter || return 1
  test_ports_and_path_duplicates || return 1
  test_ff_keeps_paths_as_typed || return 1
  test_ff_skips_git_directory || return 1
  test_bigfiles_ranks_outside_the_shell || return 1
  test_usage_bars_and_relative_paths || return 1
  test_dusage_ignores_a_global_scan_limit || return 1
  test_scan_names_its_errors || return 1
  test_scan_record_oracle || return 1
  test_scan_ingestion_signal || return 1
  test_dusage_oversized_operand_set || return 1
  test_path_empty_entries || return 1
  test_control_character_paths || return 1
  test_sanitizer_ascii_fast_path || return 1
  test_display_width || return 1
  test_width_truncation_oracle || return 1
  test_truncate_measures_text_once || return 1
  test_panel_wrapping || return 1
  test_human_bytes || return 1
  test_alias_probes_are_quiet || return 1
  test_small_helper_success_paths || return 1
  test_fkill_signals || return 1
  test_fkill_scope_and_review || return 1
  test_fbr_worktree_navigation || return 1
  test_fbr_remote_collision || return 1
  test_fbr_canonical_refs || return 1
  test_ft_whole_words || return 1
  test_search_pick_open || return 1
}

main "$@"
