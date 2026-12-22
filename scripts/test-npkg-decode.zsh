#!/usr/bin/env zsh
emulate -L zsh
setopt NO_UNSET

# These checks read non-ASCII text. Use a UTF-8 locale if the caller has none.
[[ ${(L)${LC_ALL:-${LC_CTYPE:-${LANG:-}}}} == *utf(-|)8* ]] || export LC_ALL=C.UTF-8
command -v jq >/dev/null 2>&1 || { print 'skip: Nix decode checks require jq'; exit 0; }
typeset -r repo_dir=${0:A:h:h} jq_binary=${commands[jq]}
typeset scratch=$(command mktemp -d) || exit 1
trap 'command rm -rf -- "$scratch"' EXIT
source "$repo_dir/55-ui-helpers.zsh"
source "$repo_dir/lib/functions-common.zsh"
source "$repo_dir/lib/functions-nix.zsh"
assert() { "$@" || { print -u2 -r -- "not ok: $*"; exit 1; }; }

typeset encoded field
typeset -a fields expected=( '' $'a\tb\nc\rd' 'literal\n\0\t' $'a\0b' 'é雪😀' '"quotes"' $'tail\n\n' )
encoded=$(command jq -nr '["", "a\tb\nc\rd", "literal\\n\\0\\t", "a\u0000b", "é雪😀", "\"quotes\"", "tail\n\n"] | @tsv | gsub("\u0000"; "\\0")') || exit 1
fields=( "${(@ps:\t:)encoded}" )
assert test "${#fields}" -eq "${#expected}"
integer index
for ((index=1;index<=${#fields};index++)); do
  _npkg_decode_field "$fields[$index]" || exit 1
  [[ $REPLY == "$expected[$index]" ]] || exit 1
done
for field in '\x' 'trailing\'; do
  _npkg_decode_field "$field"
  assert test "$?" -eq 1
done
print 'ok: Nix field framing preserves empty/control/NUL/Unicode/backslash/trailing-newline data and rejects bad escapes'

command mkdir "$scratch/bin"
print -rl -- '#!/bin/sh' 'printf "jq\n" >> "$NPKG_JQ_LOG"' "exec ${(q)jq_binary} \"\$@\"" > "$scratch/bin/jq"
command chmod +x "$scratch/bin/jq"
export NPKG_JQ_LOG="$scratch/jq-calls"
path=("$scratch/bin" $path)
_zsh_run_owned_query() { "$@"; }
_npkg_nix() { print -r -- "$fixture"; }
_npkg_eval_installable_record() { print -u2 -- 'unexpected evaluation'; return 99; }
typeset fixture
integer count
for count in 0 20 100; do
  fixture=$("$jq_binary" -nc --argjson n "$count" '{elements: [range($n) | {name: ("pkg" + tostring)}]}') || exit 1
  : > "$NPKG_JQ_LOG"
  _npkg_outdated > "$scratch/output"
  assert test "$?" -eq "$(( count > 0 ))"
  fields=( "${(@f)$(<"$NPKG_JQ_LOG")}" )
  assert test "${#fields}" -eq 2
  assert test "$_NPKG_OUTDATED_TOTAL" -eq "$count"
  assert test "$_NPKG_OUTDATED_UNKNOWN" -eq "$count"
done
print 'ok: Nix initial decoding uses two jq processes independent of profile size'

fixture='{"elements":[{"name":"tab\tzero\u0000slash\\n\n\n"}]}'
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 1
[[ $(<"$scratch/output") == *'tab\tzero\x00slash\n'* ]] || exit 1
[[ $(<"$scratch/output") != *'slash\n\n\n'* ]] || exit 1
assert test "$_NPKG_OUTDATED_UNKNOWN" -eq 1
fixture='{"elements":false}'
_npkg_outdated > "$scratch/output" 2> "$scratch/error"
assert test "$?" -eq 1
assert test "$_NPKG_OUTDATED_STATE" = partial
print 'ok: Nix decoded rows preserve visible escaping and trailing-newline compatibility; malformed profiles fail'

# Valid single-record current/locked results need one jq pass each.
fixture='{"elements":[{"name":"sample","attrPath":"pkg","originalUrl":"current","uri":"locked","storePaths":["/store/b","/store/a","/store/a"]}]}'
_npkg_eval_installable_record() {
  if [[ $1 == locked ]]; then
    print -r -- '{"version":"old\n\n"}'
  else
    print -r -- '{"paths":["/store/a","/store/b"],"version":"new\tline\u0000\\n\n"}'
  fi
}
: > "$NPKG_JQ_LOG"
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 0
assert test "$_NPKG_OUTDATED_STATE" = current
fields=( "${(@f)$(<"$NPKG_JQ_LOG")}" )
assert test "${#fields}" -eq 4
[[ $(<"$scratch/output") == *'new\tline\x00\n'* ]] || exit 1
print 'ok: single evaluation records combine validation, versions and normalized path comparison in one jq pass each'

for record in '{}' '{"paths":[]}' '{"paths":["/store/a"],"version":false}' 'not-json'; do
  encoded=$(_npkg_eval_summary current '["/store/a"]' "$record") || encoded=invalid
  [[ $encoded == invalid ]] || exit 1
done
encoded=$(_npkg_eval_summary current '["/store/a"]' $'{"paths":["/store/a"],"version":"1"}\n{"paths":["/store/b"],"version":"2"}') || exit 1
[[ $encoded == $'valid\t1\\n2\tchanged' ]] || exit 1
# Multi-record streams stay visible as a changed result, with joined versions.
_npkg_eval_installable_record() {
  print -r -- '{"paths":["/store/a"],"version":"1"}' '{"paths":["/store/b"],"version":"2"}'
}
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 0
assert test "$_NPKG_OUTDATED_STATE" = changed
[[ $(<"$scratch/output") == *'1\n2'* ]] || exit 1
print 'ok: invalid evaluation records stay unknown and multi-record streams preserve legacy decoding'

# A slow first worker must not hold the next batch behind it.
fixture=$("$jq_binary" -nc '{elements: [range(1;17) | {name:("pkg"+tostring),attrPath:tostring,originalUrl:"current",storePaths:["/store/a"]}]}') || exit 1
_npkg_eval_installable_record() {
  print -r -- "start $2" >> "$scratch/events"
  if [[ $2 == 1 ]]; then
    integer attempts=0
    while [[ ! -e $scratch/refilled ]] && (( attempts++ < 300 )); do
      command sleep 0.01
    done
    [[ -e $scratch/refilled ]] || return 99
  elif [[ $2 == 9 ]]; then
    : > "$scratch/refilled"
  fi
  print -r -- "end $2" >> "$scratch/events"
  print -r -- '{"paths":["/store/a"],"version":"1"}'
}
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 0
assert test "$_NPKG_OUTDATED_STATE" = current
assert test "$_NPKG_OUTDATED_TOTAL" -eq 16
integer active=0 peak=0 finished=0
for field in "${(@f)$(<"$scratch/events")}"; do
  if [[ $field == start* ]]; then
    (( active++ ))
    (( active > peak )) && peak=$active
  else
    (( active--, finished++ ))
  fi
  (( active >= 0 && active <= 8 )) || exit 1
done
assert test "$active" -eq 0
assert test "$finished" -eq 16
print 'ok: Nix refills slots before the slow first worker finishes and retains the eight-worker bound'

# Missing optional polling module retains the portable batch-drain fallback.
zmodload() {
  [[ $1 == zsh/zselect ]] && return 1
  builtin zmodload "$@"
}
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 0
assert test "$_NPKG_OUTDATED_STATE" = current
unfunction zmodload
print 'ok: missing zselect falls back to complete batch draining'

for count in 129 130 143; do
  command rm -f "$scratch/refilled"
  _npkg_eval_installable_record() {
    if [[ $2 == 1 ]]; then
      integer attempts=0
      while [[ ! -e $scratch/refilled ]] && (( attempts++ < 300 )); do
        command sleep 0.01
      done
    elif [[ $2 == 9 ]]; then
      : > "$scratch/refilled"
      return "$count"
    fi
    print -r -- '{"paths":["/store/a"],"version":"1"}'
  }
  _npkg_outdated > "$scratch/output"
  assert test "$?" -eq "$count"
done
print 'ok: cancellation in refilled Nix workers retains HUP/INT/TERM exit statuses'

# Immediate worker exits can remove /proc records between eligibility and read.
fixture=$("$jq_binary" -nc '{elements: [range(100) | {name:("pkg"+tostring),attrPath:"pkg",originalUrl:"current",storePaths:["/store/a"]}]}') || exit 1
_npkg_eval_installable_record() { print -r -- '{"paths":["/store/a"],"version":"1"}'; }
for count in 1 2 3; do
  _npkg_outdated > "$scratch/output" 2> "$scratch/error"
  assert test "$?" -eq 0
  assert test "$_NPKG_OUTDATED_TOTAL" -eq 100
  assert test ! -s "$scratch/error"
done
print 'ok: immediate Nix worker exits retain status and do not leak process-read diagnostics'

# Nix uses the pure reply core directly, including diagnostics, without leaking
# the caller's REPLY. The legacy printing wrapper remains available elsewhere.
_ui_safe_text() { print -r -- called >> "$scratch/sanitizer-captures"; return 99; }
fixture='{"elements":[{"name":"tab\t雪","attrPath":"pkg","originalUrl":"current","uri":"locked","storePaths":["/store/a"]}]}'
_npkg_eval_installable_record() {
  print -r -- '{"paths":["/store/a"],"version":"a\tb\u0000c"}'
}
REPLY=caller-sentinel
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 0
assert test "$REPLY" = caller-sentinel
[[ $(<"$scratch/output") == *'tab\t雪'* && $(<"$scratch/output") == *'a\tb\x00c'* ]] || exit 1
_npkg_eval_installable_record() { print -u2 -r -- $'failed\t雪'; return 1; }
_npkg_outdated > "$scratch/output"
assert test "$?" -eq 1
[[ $(<"$scratch/output") == *'evaluation failed: failed\t雪'* ]] || exit 1
_npkg_nix() { print -u2 -r -- $'profile\tfailed'; return 1; }
_npkg_outdated > "$scratch/output" 2> "$scratch/error"
assert test "$?" -eq 1
[[ $(<"$scratch/error") == *'diagnostic: profile\tfailed'* ]] || exit 1
assert test ! -e "$scratch/sanitizer-captures"
assert test "$REPLY" = caller-sentinel
print 'ok: Nix row and diagnostic sanitization avoids capture wrappers and preserves caller scratch state'

typeset attr_cache_path=$scratch/attrs.txt attr_output
integer attr_status
_npkg_attr_cache_file() { print -r -- "$attr_cache_path"; }
_npkg_cache_is_stale() { return 0; }
_npkg_refresh_index() { return 1; }
print -r -- bat >| "$attr_cache_path"
attr_output=$(_npkg_attr_index 2> "$scratch/error"); attr_status=$?
assert test "$attr_status" -eq 0
assert test "$attr_output" = "$attr_cache_path"
[[ $(<"$scratch/error") == *'using the existing index'* ]] || exit 1
command rm -f -- "$attr_cache_path"
_npkg_attr_index > /dev/null 2>&1
assert test "$?" -eq 1
_npkg_refresh_index() { return 130; }
print -r -- bat >| "$attr_cache_path"
attr_output=$(_npkg_attr_index 2> /dev/null); attr_status=$?
assert test "$attr_status" -eq 130
assert test -z "$attr_output"
print 'ok: a failed index refresh falls back to the existing index unless cancelled or missing'

# npkg list: compact table from the same decoder, native output as a fallback.
typeset list_output list_native
list_native=$'native profile list\nName: hello'
_npkg_nix() {
  if [[ $* == 'profile list --json' ]]; then
    print -r -- "$fixture"
  elif [[ $* == 'profile list' ]]; then
    print -r -- "$list_native"
  else
    return 9
  fi
}
fixture='{"version":3,"elements":{"hello":{"active":true,"attrPath":"legacyPackages.x86_64-linux.hello","originalUrl":"flake:nixpkgs","storePaths":["/nix/store/00000000000000000000000000000000-hello-2.12.2"]},"sqlite":{"active":true,"attrPath":"legacyPackages.x86_64-linux.sqlite","originalUrl":"flake:nixpkgs","storePaths":["/nix/store/00000000000000000000000000000000-sqlite-3.53.3-bin","/nix/store/00000000000000000000000000000000-sqlite-3.53.3"]},"local":{"active":true,"attrPath":"packages.x86_64-linux.default","originalUrl":"path:/work","storePaths":["/nix/store/00000000000000000000000000000000-tool"]},"gone":{"active":false,"attrPath":"x.y.gone","originalUrl":"flake:nixpkgs","storePaths":["/nix/store/00000000000000000000000000000000-gone-1.0"]}}}'
list_output=$(npkg list)
assert test "$?" -eq 0
assert test "${#${(@f)list_output}}" -eq 4
[[ ${${(@f)list_output}[1]} == 'NAME     VERSION  ATTRIBUTE' ]] || { print -u2 -r -- "bad header: $list_output"; exit 1; }
[[ $list_output == *$'hello    2.12.2   legacyPackages.x86_64-linux.hello'* ]] || { print -u2 -r -- "bad row: $list_output"; exit 1; }
[[ $list_output == *$'sqlite   3.53.3 '* ]] || { print -u2 -r -- "output suffix leaked into the version: $list_output"; exit 1; }
[[ $list_output == *$'default  -        packages.x86_64-linux.default'* ]] || { print -u2 -r -- "missing version should be -: $list_output"; exit 1; }
[[ $list_output != *gone* ]] || exit 1
print 'ok: npkg list prints one compact name, version, attribute line per active package'

# The older array shape of elements decodes through the same code.
fixture='{"version":2,"elements":[{"active":true,"attrPath":"legacyPackages.x86_64-linux.bat","originalUrl":"flake:nixpkgs","storePaths":["/nix/store/00000000000000000000000000000000-bat-0.25.0"]}]}'
list_output=$(npkg list)
[[ $list_output == *$'bat   0.25.0'* ]] || { print -u2 -r -- "array shape failed: $list_output"; exit 1; }
print 'ok: npkg list decodes the array element shape used by older Nix versions'

fixture='{"elements":{}}'
assert test "$(npkg list)" = 'No packages in the current profile.'
fixture='not json'
assert test "$(npkg list)" = "$list_native"
fixture='{"elements":false}'
assert test "$(npkg list)" = "$list_native"
print 'ok: npkg list falls back to the native listing for empty-safe and malformed profiles'

command mkdir -p "$scratch/nojq"
_npkg_nix() { print -r -- "native:$*"; }
assert test "$(npkg list --profile /tmp/p)" = 'native:profile list --profile /tmp/p'
assert test "$(npkg ls -h)" = 'native:profile list -h'
(
  path=( "${scratch}/nojq" )
  _npkg_nix() { print -r -- "native:$*"; }
  assert test "$(npkg list)" = 'native:profile list'
)
print 'ok: npkg list passes any argument, and a missing jq, through to nix profile list'

# The install picker's preview runs in fzf's shell, nested inside a quoted jq
# program. Capture it from a fake fzf and run it against a fake nix so quoting
# or fallback regressions fail here instead of in an interactive picker.
command mkdir -p "$scratch/preview-bin"
print -rl -- '#!/bin/sh' \
  'while [ $# -gt 0 ]; do [ "$1" = --preview ] && { printf "%s" "$2" > "$NPKG_PREVIEW_FILE"; shift; }; shift; done' \
  'cat > /dev/null' > "$scratch/preview-bin/fzf"
print -rl -- '#!/bin/sh' '[ -n "${NPKG_PREVIEW_FAIL-}" ] && exit 1' 'printf "%s\n" "$NPKG_PREVIEW_JSON"' > "$scratch/preview-bin/nix"
command chmod +x "$scratch/preview-bin/fzf" "$scratch/preview-bin/nix"
print -r -- hello > "$scratch/attrs"
export NPKG_PREVIEW_FILE="$scratch/preview-body"
(
  path=("$scratch/preview-bin" $path)
  _npkg_require_picker() { return 0; }
  _npkg_attr_index() { print -r -- "$scratch/attrs"; }
  _fzf_picker_multi_args() { REPLY=''; reply=(); }
  _fzf_picker_context_args() { reply=(); }
  _fzf_picker_preview_args() { reply=(); }
  _ui_is_rich_terminal() { return 1; }
  _npkg_pick_installables > /dev/null
) || exit 1
typeset preview_body=$(<"$NPKG_PREVIEW_FILE")
[[ $preview_body == *'jq -r'* ]] || { print -u2 -r -- 'not ok: npkg install preview was not captured'; exit 1; }

typeset head=$'<a>Attr:<0> hello\n<a>Install ref:<0> nixpkgs#hello\n\n' none=$'<m>(no description available)<0>\n'
typeset -a preview_cases=(
  'full' '{"v":"1.0","d":"A tool","h":"https://x"}' $'<m>Description:<0>\nA tool\n\n<s>Version:<0> 1.0\n<i>Homepage:<0> https://x'
  'empty fields' '{"v":"","d":"","h":""}' "$none"
  'empty object' '{}' "$none"
  'empty stdout' '' "$none"
  'nix failure' '' "$none"
  'invalid json' 'not-json' "$none"
  'empty array homepage' '{"h":[]}' "$none"
  'array homepage' '{"h":["https://a","https://b"]}' "$none"$'\n<i>Homepage:<0> https://a, https://b'
  'literal metacharacters' '{"d":"cost $cm \\(x) `id` \"q\""}' $'<m>Description:<0>\ncost $cm \\(x) `id` "q"\n'
)
typeset shell_cmd label json want got fail
integer case_index
for shell_cmd in "$(command -v sh)" "$(command -v zsh) -f"; do
  for ((case_index=1;case_index<=${#preview_cases};case_index+=3)); do
    label=$preview_cases[case_index] json=$preview_cases[case_index+1]
    fail=''
    [[ $label == 'nix failure' ]] && fail=1
    # Command substitution strips trailing newlines from both sides alike.
    want=$(print -rn -- "${head}${preview_cases[case_index+2]}")
    got=$(
      NPKG_PREVIEW_JSON=$json NPKG_PREVIEW_FAIL=$fail \
      _c_attr='<a>' _c_muted='<m>' _c_success='<s>' _c_info='<i>' _c0='<0>' \
      PATH="$scratch/preview-bin:$PATH" ${=shell_cmd} -c "${preview_body//\{\}/'hello'}" 2>&1
    )
    [[ $got == "$want" ]] || {
      print -u2 -r -- "not ok: npkg install preview ($label, ${shell_cmd:t})"
      print -u2 -r -- "want: ${(q+)want}"
      print -u2 -r -- "got:  ${(q+)got}"
      exit 1
    }
  done
done
print 'ok: npkg install preview renders metadata, array homepages, and fallbacks under sh and zsh without shell expansion'
