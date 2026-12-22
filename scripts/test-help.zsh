#!/usr/bin/env zsh

set -u

repo_dir=${0:A:h:h}
zsh_bin=${commands[zsh]}
tmp_dir=$(mktemp -d) || { print -u2 -- 'fatal: mktemp failed'; exit 1; }
[[ -n $tmp_dir ]] || { print -u2 -- 'fatal: mktemp returned an empty path'; exit 1; }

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

assert_unique() {
  local label=$1 value
  shift
  local -A seen

  for value in "$@"; do
    if [[ -n ${seen[$value]-} ]]; then
      print -u2 -- "not ok: $label"
      print -u2 -- "duplicate value: $value"
      return 1
    fi
    seen[$value]=1
  done

  print -- "ok: $label"
}

file_contents() {
  local file=$1

  [[ -r $file ]] && print -r -- "$(<"$file")"
}

test_catalogue() {
  local id before_count rc
  local expected='.. ... .... - z zi zwork mkcd croot ls ll la lt bcat extract peek dusage bigfiles grep diff ff ft glog gpr gun gitcount gcount fbr weather fkill headers fanprofile ports myip path cgm cgm-env cgm-status cgm-check upkg upkg-plan npkg npkg-remove G L W H T NE NUL zmachine zdoctor tips ztheme zhelp'

  assert_equals "${(j: :)_ZSH_HELP_ORDER}" "$expected" 'catalogue covers the public command suite in stable order' || return 1
  assert_unique 'catalogue IDs are unique' "${_ZSH_HELP_ORDER[@]}" || return 1

  for id in "${_ZSH_HELP_ORDER[@]}"; do
    [[ -n ${_ZSH_HELP_CATEGORY[$id]-} ]] || { print -u2 -- "not ok: $id has a category"; return 1; }
    [[ -n ${_ZSH_HELP_SUMMARY[$id]-} ]] || { print -u2 -- "not ok: $id has a summary"; return 1; }
    (( ${#_ZSH_HELP_SUMMARY[$id]} <= 60 )) || { print -u2 -- "not ok: $id has a concise summary"; return 1; }
    [[ -n ${_ZSH_HELP_USAGE[$id]-} ]] || { print -u2 -- "not ok: $id has usage"; return 1; }
    [[ -n ${_ZSH_HELP_EXAMPLE[$id]-} ]] || { print -u2 -- "not ok: $id has an example"; return 1; }
  done
  print -- 'ok: every catalogue entry has concise required help fields'

  assert_equals "${_ZSH_HELP_SUMMARY[upkg]}" 'Find updates and search, upgrade, or clean up packages' 'upkg help summary is concise and includes cleanup' || return 1
  assert_equals "${_ZSH_HELP_USAGE[weather]}" 'weather' 'weather help does not promise an unsupported location argument' || return 1
  assert_equals "${_ZSH_HELP_DEPS[peek]}" 'bat, batcat, or sed' 'peek help names its real fallback' || return 1
  assert_equals "${_ZSH_HELP_USAGE[ztheme]}" 'ztheme <list|current|show|use|reset|export> [theme]' 'ztheme help exposes every public subcommand' || return 1

  assert_equals "${_ZSH_COMMAND_CANONICAL[gcount]}" gitcount 'alias metadata points to its canonical command' || return 1
  assert_equals "${_ZSH_COMMAND_CANONICAL[upkg-plan]}" upkg 'action metadata names its parent command' || return 1
  assert_equals "${_ZSH_COMMAND_MUTATION[fkill]}" write 'process signals carry a write category' || return 1
  assert_equals "${_ZSH_COMMAND_MUTATION[fbr]}" write 'a branch checkout carries a write category' || return 1
  for id in .. ... .... - z zi croot cgm-env ztheme; do
    [[ ${_ZSH_COMMAND_MUTATION[$id]-} == session ]] || { print -u2 -- "not ok: $id keeps the session category"; return 1; }
  done
  print -- 'ok: commands that change only the shell keep the session category'
  assert_equals "${_ZSH_COMMAND_MUTATION[upkg]}" mixed 'package metadata does not mislabel all actions as read-only' || return 1

  before_count=${#_ZSH_HELP_ORDER[@]}
  _zsh_help_register extract Files duplicate duplicate duplicate none function none
  rc=$?
  assert_status "$rc" 1 'duplicate catalogue registration is rejected' || return 1
  assert_equals "${#_ZSH_HELP_ORDER[@]}" "$before_count" 'duplicate registration leaves catalogue order unchanged' || return 1
}

test_matching() {
  local word
  _zsh_help_matches PACKAGES 1
  assert_equals "${(j: :)reply}" 'upkg upkg-plan npkg npkg-remove' 'query matching is case-insensitive across categories' || return 1

  _zsh_help_matches 'largest files' 1
  assert_equals "${(j: :)reply}" 'bigfiles' 'query matching searches summaries' || return 1

  _zsh_help_matches '[signal]' 1
  assert_equals "${(j: :)reply}" 'fkill' 'query matching searches usage strings literally' || return 1

  _zsh_help_matches '--only=apt,nix' 1
  assert_equals "${(j: :)reply}" '' 'query matching ignores example text' || return 1
  _zsh_help_matches '--only <list>' 1
  assert_contains "${(j: :)reply}" 'upkg-plan' 'query matching still searches usage strings' || return 1

  _zsh_help_matches ip 1
  assert_equals "${reply[(Ie)upkg]}" 0 'a query no longer matches letters inside example text (ripgrep)' || return 1

  _zsh_help_matches port 1
  assert_equals "${reply[1]}" ports 'an exact-prefix name ranks before substring matches in summaries' || return 1
  assert_equals "${(j: :)reply}" ports 'a query inside "supported" or "exported" no longer matches mid-word (only ports)' || return 1
  assert_equals "${reply[(Ie)extract]}" 0 'extract is absent from the port results' || return 1
  _zsh_help_matches port 0
  assert_equals "${reply[(Ie)cgm-status]}${reply[(Ie)npkg]}${reply[(Ie)ztheme]}" 000 'cgm-status, npkg, and ztheme are absent from the port results' || return 1
  _zsh_help_matches ports 1
  assert_equals "${reply[1]}" ports 'an exact name ranks first' || return 1

  # Names match anywhere; the other fields match at the start of a word.
  _zsh_help_matches kill 1
  assert_equals "${(j: :)reply}" fkill 'a query inside a command name still matches (kill finds fkill)' || return 1
  _zsh_help_matches ip 1
  assert_equals "${reply[1]}" myip 'a query inside a command name still matches (ip finds myip)' || return 1
  assert_equals "${reply[(Ie)upkg]}" 0 'ip does not match inside ripgrep' || return 1
  _zsh_help_matches package 1
  assert_contains "${(j: :)reply}" upkg 'a word-start match in the summary still finds upkg (package managers)' || return 1
  _zsh_help_matches Packages 1
  assert_contains "${(j: :)reply}" upkg 'a word-start match in the category still finds upkg (Packages)' || return 1
  _zsh_help_matches undo 1
  assert_equals "${(j: :)reply}" gun 'undo finds gun by its summary' || return 1
  _zsh_help_matches disk 1
  assert_equals "${(j: :)reply}" dusage 'disk finds dusage by its summary' || return 1
  _zsh_help_matches theme 1
  assert_equals "${(j: :)reply}" ztheme 'theme finds ztheme' || return 1
  _zsh_help_matches search 1
  assert_equals "${(j: :)reply}" 'grep ff ft upkg npkg tips' 'search keeps finding the search commands in registry order' || return 1
  for word in untar unzip archive; do
    _zsh_help_matches $word 1
    assert_equals "${(j: :)reply}" extract "$word finds extract by its summary" || return 1
  done
  _zsh_help_matches Git 1
  assert_equals "${(j: :)reply}" 'gitcount croot glog gpr gun gcount fbr' 'Git ranks the name match first, then the Git category' || return 1
  _zsh_help_matches '[signal]' 1
  assert_equals "${(j: :)reply}" fkill 'usage text still matches after a non-letter such as a bracket' || return 1
  _zsh_help_matches nal 1
  assert_equals "${reply[(Ie)fkill]}" 0 'a query starting inside a word of the usage text does not match' || return 1
  _zsh_help_register aaa-qzx Meta 'Relevance fixture one' aaa-qzx aaa-qzx none function none
  _zsh_help_register zzz-fixture Meta 'Mentions qzx only in its summary' zzz-fixture zzz-fixture none function none
  _zsh_help_register qzx-bbb Meta 'Relevance fixture two' qzx-bbb qzx-bbb none function none
  _zsh_help_register qzx Meta 'Relevance fixture three' qzx qzx none function none
  _zsh_help_matches qzx 1
  assert_equals "${(j: :)reply}" 'qzx qzx-bbb aaa-qzx zzz-fixture' 'results rank exact name, name prefix, name substring, then the rest' || return 1
  _zsh_help_matches pkg 1
  assert_equals "${(j: :)reply[1,4]}" 'upkg upkg-plan npkg npkg-remove' 'names containing the query rank before summary-only matches, in registry order' || return 1

  _zsh_help_matches 'cgm env' 1
  assert_contains "${(j: :)reply}" 'cgm-env' 'multi-word queries still find cgm-env' || return 1
  _zsh_help_matches 'upkg plan' 1
  assert_contains "${(j: :)reply}" 'upkg-plan' 'multi-word queries still find upkg-plan' || return 1
}

test_plain_rendering_and_availability() {
  local output cgm_output rc fakebin="$tmp_dir/availability-fakebin" old_path=$PATH

  unfunction npkg 2>/dev/null || true

  _zsh_help_matches '' 0
  assert_not_contains " ${(j: :)reply} " ' npkg ' 'default results omit unavailable commands' || return 1

  _zsh_help_matches '' 1
  assert_contains " ${(j: :)reply} " ' npkg ' '--all results include unavailable commands' || return 1

  output=$(zhelp --plain --all -)
  assert_status "$?" 0 'zhelp - looks up the - alias' || return 1
  assert_contains "$output" 'Go back to the previous directory' 'zhelp - shows the record that completion offers' || return 1

  output=$(zhelp --plain --all package)
  assert_contains "$output" 'Add, remove, search, and upgrade packages in a Nix profile [needs nix; jq and fzf 0.68.0+ for optional workflows]' '--all lists explain unavailable command requirements inline' || return 1

  output=$(zhelp --plain --all upkg)
  assert_contains "$output" 'upkg: Find updates and search, upgrade, or clean up packages' 'exact lookup renders a concise command summary' || return 1
  assert_contains "$output" 'Usage:   upkg [command] [args] [flags]' 'exact lookup renders command usage' || return 1
  assert_contains "$output" 'Example: upkg search ripgrep --only=apt,nix' 'exact lookup renders the catalogue example' || return 1

  output=$(zhelp --plain npkg 2>&1)
  rc=$?
  assert_status "$rc" 1 'exact lookup rejects an unavailable command by default' || return 1
  assert_contains "$output" "Run 'zhelp --all npkg'" 'unavailable exact lookup explains how to include the command' || return 1

  output=$(zhelp --plain --all npkg)
  assert_contains "$output" 'Status:  unavailable (needs nix; jq and fzf 0.68.0+ for optional workflows)' '--all labels unavailable command requirements' || return 1

  output=$(zhelp --plain --all cgm)
  assert_contains "$output" 'cgm: Store credentials and load them into this shell' 'cgm has a concise help record' || return 1
  assert_contains "$output" 'Status:  unavailable (needs secret-tool and a Secret Service provider)' 'cgm help explains its optional dependency' || return 1

  command mkdir -p -- "$fakebin"
  print -r -- '#!/bin/sh
exit 0' > "$fakebin/nix"
  print -r -- '#!/bin/sh
exit 0' > "$fakebin/secret-tool"
  command chmod +x "$fakebin/nix" "$fakebin/secret-tool"
  npkg() { :; }
  cgm() { :; }
  PATH="$fakebin:$PATH"
  output=$(zhelp --plain npkg)
  cgm_output=$(zhelp --plain cgm)
  PATH=$old_path
  unfunction npkg cgm
  assert_contains "$output" 'Status:  available' 'availability checks use the live function table and PATH' || return 1
  assert_contains "$cgm_output" 'Status:  available' 'cgm availability checks its live function and secret-tool path' || return 1

  output=$(TERM=dumb zhelp --all package)
  assert_contains "$output" 'Command        Category' 'unsuitable terminals use the plain table' || return 1
  assert_not_contains "$output" $'\e[' 'plain output contains no ANSI escapes' || return 1

  output=$(zhelp --plain --all upkgg 2>&1)
  rc=$?
  assert_status "$rc" 1 'unknown command or query returns failure' || return 1
  assert_contains "$output" 'zhelp: no commands matched: upkgg' 'unknown query prints a concise error' || return 1
  assert_contains "$output" 'Close matches: upkg' 'unknown exact-like query suggests close commands' || return 1

  output=$(zhelp --plain --all upgk 2>&1)
  assert_contains "$output" 'Close matches: upkg' 'a transposed typo suggests the intended command' || return 1
  output=$(zhelp --plain --all qqqzzz 2>&1)
  assert_not_contains "$output" 'Close matches' 'an unrelated query suggests nothing' || return 1

  output=$(zhelp --plain --bogus 2>&1)
  rc=$?
  assert_status "$rc" 1 'an unknown zhelp option returns failure' || return 1
  assert_contains "$output" 'zhelp: unknown option: --bogus' 'zhelp option errors name the command' || return 1
}

test_hidden_matches_and_reasons() {
  local output rc

  # A command hidden only because it is unavailable must not read as "no match".
  _zsh_help_register test-hidden-kill Meta 'Hidden killer fixture' 'test-hidden-kill' 'test-hidden-kill' 'a missing tool' function none
  _zsh_help_register test-hidden-option Meta 'Hidden option fixture' 'test-hidden-option --probe-only' 'test-hidden-option' 'a missing tool' function none
  output=$(zhelp --plain -- --probe-only 2>&1)
  assert_contains "$output" "Run 'zhelp --all -- --probe-only'" 'retry hints preserve option-like queries' || return 1
  output=$(zhelp --plain hidden-kill 2>&1)
  rc=$?
  assert_status "$rc" 1 'a query matching only unavailable commands still fails' || return 1
  assert_contains "$output" 'no available commands matched: hidden-kill' 'hidden-only queries are not reported as "no commands matched"' || return 1
  assert_contains "$output" 'test-hidden-kill' 'hidden-only queries name the unavailable command' || return 1
  assert_contains "$output" "Run 'zhelp --all hidden-kill'" 'hidden-only queries point at --all' || return 1
  output=$(zhelp --plain --all hidden-kill 2>&1)
  assert_contains "$output" 'Hidden killer fixture' '--all finds the hidden command' || return 1
  output=$(zhelp --plain nomatchatall 2>&1)
  assert_contains "$output" 'zhelp: no commands matched: nomatchatall' 'queries matching nothing keep the plain no-match message' || return 1

  unalias G 2>/dev/null
  unalias -g G NE 2>/dev/null
  output=$(zhelp --plain --all NE)
  assert_contains "$output" 'Status:  unavailable (disabled; export ZSH_GLOBAL_ALIASES=1 before startup)' 'a global alias that is not defined reports the setting' || return 1
  assert_not_contains "$output" 'needs none' 'a global alias never reports a dependency that does not apply' || return 1
  output=$(zhelp --plain --all G 2>&1)
  assert_contains "$output" 'ZSH_GLOBAL_ALIASES=1' 'list rows give the global alias reason' || return 1
  assert_not_contains "$output" '[needs grep]' 'list rows no longer blame grep for an undefined global alias' || return 1
  output=$(zhelp --plain NE 2>&1)
  assert_contains "$output" 'zhelp: command is unavailable: NE (disabled; export ZSH_GLOBAL_ALIASES=1 before startup)' 'the unavailable message gives the global alias reason' || return 1
  _zsh_help_unavailable_reason npkg
  assert_equals "$REPLY" 'needs nix; jq and fzf 0.68.0+ for optional workflows' 'tool-backed commands keep their dependency reason' || return 1
}

test_action_entries_and_browsing() {
  local output count eligible row_log fakebin="$tmp_dir/browse-fakebin" old_path=$PATH

  _zsh_help_matches 'available updates' 1
  assert_equals "${(j: :)reply}" 'upkg-plan' 'action entries expose package inventories by task' || return 1
  _zsh_help_matches 'load credentials' 1
  assert_equals "${(j: :)reply}" 'cgm-env' 'action entries expose credential loading by task' || return 1

  upkg() { :; }
  _zsh_help_entry_exists upkg-plan
  assert_status "$?" 0 'action entries resolve through their parent command' || return 1
  unfunction upkg
  _zsh_help_entry_exists upkg-plan
  assert_status "$?" 1 'action entries hide when their parent command is absent' || return 1

  _zsh_help_register test-hidden-xyz Meta 'Always-hidden browsing fixture' 'test-hidden-xyz' 'test-hidden-xyz' none function none || return 1
  output=$(zhelp --plain '')
  assert_contains "$output" 'unavailable command(s) hidden' 'plain listings name hidden unavailable commands' || return 1
  assert_contains "$output" "'zhelp --all'" 'plain listings point at the unavailable category' || return 1
  output=$(zhelp --plain --all test-hidden-xyz)
  assert_contains "$output" 'Always-hidden browsing fixture' '--all keeps hidden entries discoverable' || return 1

  command mkdir -p -- "$fakebin"
  print -r -- '#!/bin/sh
command wc -l > "$ZSH_HELP_ROWS_LOG"
exit 1' >"$fakebin/fzf"
  command chmod +x -- "$fakebin/fzf"
  test-browse-alpha() { :; }
  test-browse-beta() { :; }
  _zsh_help_register test-browse-alpha Meta 'Browsing fixture alpha' 'test-browse-alpha' 'test-browse-alpha' none function none || return 1
  _zsh_help_register test-browse-beta Meta 'Browsing fixture beta' 'test-browse-beta' 'test-browse-beta' none function none || return 1
  functions[_fzf_require_ready]='return 0'
  _zsh_help_matches '' 0
  eligible=${#reply[@]}
  row_log="$tmp_dir/browse-rows"
  ZSH_HELP_ROWS_LOG=$row_log PATH="$fakebin:$PATH" _zsh_help_palette test-browse-alpha 0 >/dev/null 2>&1
  count=$(<"$row_log")
  count=${count//[[:space:]]/}
  PATH=$old_path
  unfunction _fzf_require_ready test-browse-alpha test-browse-beta
  assert_equals "$count" "$eligible" 'the palette keeps the whole catalogue browsable behind a seeded query' || return 1
  (( eligible > 1 )) || {
    print -u2 -- 'not ok: browsing fixture has filtered and unfiltered sets to compare'
    return 1
  }
  print -- 'ok: clearing the picker query can broaden beyond the seeded rows'

  # ZSH-088: one space-padded visible field keeps ids, categories, and
  # summaries in aligned columns, whatever their lengths.
  print -r -- '#!/bin/sh
command cat > "$ZSH_HELP_ROWS_LOG"
exit 1' >"$fakebin/fzf"
  functions[_fzf_require_ready]='return 0'
  ZSH_HELP_ROWS_LOG=$row_log PATH="$fakebin:$PATH" _zsh_help_palette '' 1 >/dev/null 2>&1
  (
    local -i _help_fzf_status=1
    fbr() { :; }
    ZSH_HELP_ROWS_LOG="$row_log.ready" PATH="$fakebin:$PATH" _zsh_help_palette git 0 >/dev/null 2>&1
    assert_contains "$(<"$row_log.ready")" $'\tfbr\t' 'successful validation refreshes finder availability before rendering'
  ) || return 1
  ZSH_HELP_ROWS_LOG="$row_log.seed" PATH="$fakebin:$PATH" _zsh_help_palette --NETWORK 1 >/dev/null 2>&1
  assert_contains "$(cut -f1 "$row_log.seed")" 'zdoctor [--network]' 'a usage-only seed is visible to the picker' || return 1
  PATH=$old_path
  unfunction _fzf_require_ready
  local row visible row_id rest
  integer id_width=0 summary_start=0 misaligned=0 row_summary_start
  local -a rows
  rows=( "${(@f)$(<"$row_log")}" )
  for row in "${rows[@]}"; do
    row_id=${row#*$'\t'}
    row_id=${row_id%%$'\t'*}
    (( ${#row_id} > id_width )) && id_width=${#row_id}
  done
  for row in "${rows[@]}"; do
    visible=${row%%$'\t'*}
    row_id=${row#*$'\t'}
    row_id=${row_id%%$'\t'*}
    rest=${visible:$(( id_width + 2 ))}
    [[ $visible == "$row_id"* && ${visible[id_width+1,id_width+2]} == '  ' && $rest != ' '* ]] || (( misaligned++ ))
    rest=${rest#*  }
    rest=${rest#"${rest%%[^ ]*}"}
    row_summary_start=$(( ${#visible} - ${#rest} + 1 ))
    (( summary_start == 0 )) && summary_start=$row_summary_start
    (( row_summary_start == summary_start )) || (( misaligned++ ))
  done
  assert_equals "$misaligned:$(( ${#rows} > 10 ))" '0:1' 'zhelp rows align ids, categories, and summaries in fixed columns' || return 1
}

test_availability_cost() (
  local -i probes=0
  fbr() { :; }
  fkill() { :; }
  ports() { :; }
  _fzf_is_ready_cached() { (( ++probes )); return 0; }
  zhelp --plain port >/dev/null || return 1
  assert_equals "$probes" 0 'unrelated hits skip finder lookups' || return 1
  zhelp --plain >/dev/null || return 1
  assert_equals "$probes" 1 'one finder lookup covers the full listing' || return 1
  zhelp --plain >/dev/null || return 1
  assert_equals "$probes" 2 'finder lookup is refreshed on the next invocation'
)

test_palette_queue_and_cancel() {
  local fakebin="$tmp_dir/palette-fakebin"
  local marker_file="$tmp_dir/example-executed"
  local dangerous_example="print -r -- executed > ${(q)marker_file}"
  local queued old_path=$PATH rc

  assert_contains "${functions[_zsh_help_palette]}" '--accept-nth=5' 'zhelp asks fzf to return only the editable example' || return 1
  assert_contains "${functions[_zsh_help_palette]}" '--with-nth=1 ' 'the palette shows and searches only the padded visible field, never the example' || return 1
  assert_not_contains "${functions[_zsh_help_palette]}" '--freeze-left' 'the palette no longer freezes tab-separated columns' || return 1
  assert_contains "${functions[_zsh_help_palette]}" '_fzf_picker_preview_args Usage' 'zhelp uses the shared responsive preview policy' || return 1

  command mkdir -p -- "$fakebin"
  _zsh_help_register test-palette Meta 'Palette safety fixture' 'test-palette' "$dangerous_example" none function none || return 1
  functions[_fzf_require_ready]='return 0'

  print -r -- '#!/bin/sh
while IFS= read -r line; do
  case "$line" in
    *"	$ZSH_HELP_TEST_ID	"*)
      tab=$(printf "\t")
      IFS="$tab" read -r visible id summary usage example availability <<EOF
$line
EOF
      printf "%s\n" "$example"
      exit 0
      ;;
  esac
done
exit 1' > "$fakebin/fzf"
  command chmod +x "$fakebin/fzf"

  ZSH_HELP_TEST_ID=test-palette
  export ZSH_HELP_TEST_ID
  PATH="$fakebin:$PATH"
  _zsh_help_palette test-palette 1
  rc=$?
  read -z queued
  assert_status "$rc" 0 'palette selection returns success' || return 1
  assert_equals "$queued" "$dangerous_example" 'palette queues the selected example unchanged' || return 1
  [[ ! -e $marker_file ]] || { print -u2 -- 'not ok: palette selection never evaluates the example'; return 1; }
  print -- 'ok: palette selection never evaluates the example'

  print -r -- '#!/bin/sh
exit 130' > "$fakebin/fzf"
  command chmod +x "$fakebin/fzf"
  print -z -- 'existing command buffer'
  _zsh_help_palette '' 1
  rc=$?
  read -z queued
  print -r -- '#!/bin/sh
exit 2' > "$fakebin/fzf"
  _zsh_help_palette '' 1
  assert_status "$?" 2 'palette errors are distinct from cancellation' || return 1
  PATH=$old_path
  unset ZSH_HELP_TEST_ID
  unfunction _fzf_require_ready
  assert_status "$rc" 0 'palette cancellation returns success' || return 1
  assert_equals "$queued" 'existing command buffer' 'palette cancellation leaves the command queue unchanged' || return 1
}

test_source_has_no_subprocesses() {
  local fakebin="$tmp_dir/source-fakebin"
  local invocation_log="$tmp_dir/source-invocations"
  local tool

  command mkdir -p -- "$fakebin"
  for tool in git nix fzf find jq curl secret-tool; do
    print -r -- '#!/bin/sh
printf "%s\n" "$0" >> "$_ZSH_HELP_INVOCATION_LOG"' > "$fakebin/$tool"
    command chmod +x "$fakebin/$tool"
  done

  _ZSH_HELP_INVOCATION_LOG=$invocation_log PATH=$fakebin "$zsh_bin" -f -c 'source "$1"' zsh "$repo_dir/65-help.zsh"
  assert_status "$?" 0 'help module sources with fake external tools on PATH' || return 1
  assert_equals "$(file_contents "$invocation_log")" '' 'help module sourcing invokes no external tools' || return 1
}

test_lazy_catalogue_paths() {
  local hostile="$tmp_dir/hostile-catalogues"
  local marker="$tmp_dir/hostile-loaded"
  local output

  command mkdir -p -- "$hostile/lib"
  print -r -- ": > ${(q)marker}" >"$hostile/lib/help-catalogue.zsh"
  print -r -- ": > ${(q)marker}" >"$hostile/lib/tips-catalogue.zsh"

  output=$(
    _ZSH_HELP_MODULE_DIR=$hostile
    _ZSH_TIPS_MODULE_DIR=$hostile
    _ZSH_HELP_CATALOGUE_LOADED=0
    _ZSH_TIPS_CATALOGUE_LOADED=0
    source "$repo_dir/65-help.zsh"
    source "$repo_dir/80-tips.zsh"
    _zsh_help_load || exit 1
    _zsh_tips_load || exit 1
    print -r -- "$_ZSH_HELP_MODULE_DIR|$_ZSH_TIPS_MODULE_DIR"
  ) || return 1
  assert_equals "$output" "$repo_dir|$repo_dir" 'lazy catalogue paths stay pinned to the repository' || return 1
  [[ ! -e $marker ]]
  assert_status "$?" 0 'hostile inherited catalogue paths cannot source external code' || return 1
}

test_tip_capabilities() (
  local fixture_dir="$tmp_dir/tip-tools" manager tool output
  command mkdir "$fixture_dir"
  for manager in brew dnf npm flatpak apt paru pacman; do
    command rm -f -- "$fixture_dir"/*(N)
    print -r -- '#!/bin/sh' > "$fixture_dir/$manager"
    command chmod +x "$fixture_dir/$manager"
    output=$(PATH=$fixture_dir "$zsh_bin" -dfc 'source "$1"; print -rl -- "${_zsh_tip_pool[@]}"' zsh "$repo_dir/lib/tips-catalogue.zsh") || return 1
    assert_contains "$output" 'Run upkg plan and compare the elapsed time of each package manager' "elapsed tip works with $manager alone" || return 1
    assert_not_contains "$output" '--only=brew,npm' "elapsed tip does not require missing managers with $manager alone" || return 1
    [[ $output != *'plain scalars with cgm'* ]] || return 1
    case $manager in
      dnf) [[ $output == *'--only=dnf'* && $output == *'--only dnf'* ]] || return 1 ;;
      *) [[ $output != *'--only=dnf'* && $output != *'--only dnf'* ]] || return 1 ;;
    esac
    case $manager in
      apt) [[ $output == *'--only=apt'* ]] || return 1 ;;
      *) [[ $output != *'--only=apt'* ]] || return 1 ;;
    esac
    [[ $output != *'Run checkupdates'* ]] || return 1
  done
  for tool in checkupdates fakeroot; do
    print -r -- '#!/bin/sh' > "$fixture_dir/$tool"
    command chmod +x "$fixture_dir/$tool"
  done
  output=$(PATH=$fixture_dir "$zsh_bin" -dfc 'source "$1"; print -rl -- "${_zsh_tip_pool[@]}"' zsh "$repo_dir/lib/tips-catalogue.zsh") || return 1
  [[ $output == *'Run checkupdates'* ]] || return 1
  command rm -f -- "$fixture_dir"/*(N)
  output=$(PATH=$fixture_dir "$zsh_bin" -dfc 'source "$1"; print -rl -- "${_zsh_tip_pool[@]}"' zsh "$repo_dir/lib/tips-catalogue.zsh") || return 1
  assert_not_contains "$output" 'compare the elapsed time' 'elapsed tip is absent without a supported manager' || return 1
  print 'ok: manager and credential tips require their own capabilities'
)

test_tips_are_concise() {
  local tip output

  source "$repo_dir/80-tips.zsh"
  _zsh_tips_load || return 1
  (( ${#_zsh_tip_pool[@]} > 0 && ${#_zsh_tip_pool[@]} <= 60 )) || {
    print -u2 -- 'not ok: tip pool stays focused'
    return 1
  }

  for tip in "${_zsh_tip_pool[@]}"; do
    (( ${#tip} <= 80 )) || {
      print -u2 -- "not ok: tip exceeds 80 characters: $tip"
      return 1
    }
    case $tip in
      Run\ *|Use\ *|Press\ *|Start\ *) ;;
      *)
        print -u2 -- "not ok: tip is not actionable: $tip"
        return 1
        ;;
    esac
  done

  # Default installation: a tip must not name a palette that does not exist.
  output=$(print -rl -- "${_zsh_tip_pool[@]}")
  assert_contains "$output" 'Use ZSH_UI_CUSTOM_COLORS to set all 15 colors, then run ztheme use custom' 'the custom palette tip names the setting that it needs' || return 1
  output=$(<"$repo_dir/lib/tips-catalogue.zsh")
  assert_contains "$output" 'Press Ctrl+P in zi to hide or show' 'the zi tip agrees with the toggle-preview binding' || return 1
  assert_not_contains "$output" 'Ctrl-' 'tips write each key combination with a plus sign' || return 1
  assert_not_contains "$output" 'OPENAI_KEY' 'credential tips use the variable name that the tools read' || return 1
  assert_not_contains "$(<"$repo_dir/lib/command-registry.zsh")" 'OPENAI_KEY' 'credential examples use the variable name that the tools read' || return 1

  functions[_ui_plain_mode]='return 0'
  local -a full_pool=( "${_zsh_tip_pool[@]}" )
  _zsh_tip_pool=( "${_zsh_tip_pool[1]}" )
  output=$(tips) || return 1
  assert_equals "$output" "tip: ${_zsh_tip_pool[1]}" 'tips renders a deterministic plain-mode entry' || return 1
  output=$(tips --help) || return 1
  assert_contains "$output" 'Usage: tips' 'tips --help prints usage instead of a tip' || return 1
  assert_not_contains "$output" 'tip:' 'tips --help prints no tip' || return 1
  output=$(tips --bogus 2>&1)
  assert_status "$?" 1 'tips rejects unknown options' || return 1
  assert_contains "$output" 'tips: unknown option: --bogus' 'tips names the rejected option' || return 1
  assert_contains "$output" 'Usage: tips [--all | <query>]' 'tips explains a rejected option' || return 1
  output=$(tips --all extra 2>&1)
  assert_status "$?" 1 'tips --all takes no query' || return 1
  assert_contains "$output" 'tips: --all takes no query' 'tips --all explains the rejected query' || return 1
  output=$(tips --help)
  assert_contains "$output" 'tips --all' 'tips --help documents --all' || return 1
  assert_contains "$output" 'tips <query>' 'tips --help documents the query form' || return 1

  _zsh_tip_pool=( "${full_pool[@]}" )
  print -- 'ok: tips stay focused, short, and actionable'
}

test_tips_browsing() {
  local output rc previous tip i
  local -a lines pool=( 'Run alpha to do one thing' 'Run Beta to do another' 'Use gamma for a third thing' )

  source "$repo_dir/80-tips.zsh"
  _zsh_tips_load || return 1
  functions[_ui_plain_mode]='return 0'
  _zsh_tip_pool=( "${pool[@]}" )

  output=$(tips --all)
  lines=( "${(@f)output}" )
  assert_equals "${#lines}" 3 'tips --all prints every tip, one per line' || return 1
  assert_equals "${lines[2]}" 'Run Beta to do another' 'tips --all prints the raw tip text' || return 1

  output=$(tips beta)
  assert_equals "$output" 'Run Beta to do another' 'a query matches case-insensitively' || return 1
  output=$(tips RUN)
  assert_equals "${#${(@f)output}}" 2 'a query prints every matching tip' || return 1
  output=$(tips another thing 2>/dev/null)
  assert_equals "$output" '' 'a multi-word query is matched as one phrase' || return 1
  output=$(tips do another)
  assert_equals "$output" 'Run Beta to do another' 'a multi-word query joins its words with a space' || return 1
  output=$(tips nosuchtip 2>&1 >/dev/null); rc=$?
  assert_status "$rc" 1 'a query with no match returns 1' || return 1
  assert_equals "$output" 'tips: no tips matched: nosuchtip' 'a query with no match explains itself on stderr' || return 1
  output=$(tips nosuchtip 2>/dev/null)
  assert_equals "$output" '' 'a query with no match prints nothing on stdout' || return 1

  previous=''
  for (( i = 0; i < 60; i++ )); do
    tips >"$tmp_dir/tip-out"
    tip=$(<"$tmp_dir/tip-out")
    [[ $tip != "$previous" ]] || { print -u2 -- "not ok: tips repeated: $tip"; return 1; }
    previous=$tip
  done
  print -- 'ok: tips never repeats the previous tip in this shell'

  _zsh_tip_pool=( 'Run only to do the one thing' )
  tips >"$tmp_dir/tip-out"; tips >>"$tmp_dir/tip-out"
  assert_equals "$(<"$tmp_dir/tip-out")" $'tip: Run only to do the one thing\ntip: Run only to do the one thing' 'a one-tip pool still answers every call' || return 1
}

main() {
  source "$repo_dir/25-theme.zsh"
  source "$repo_dir/40-fzf.zsh"
  source "$repo_dir/55-ui-helpers.zsh"
  source "$repo_dir/65-help.zsh"
  _zsh_help_load || return 1

  test_catalogue || return 1
  test_matching || return 1
  test_plain_rendering_and_availability || return 1
  test_hidden_matches_and_reasons || return 1
  test_action_entries_and_browsing || return 1
  test_availability_cost || return 1
  test_palette_queue_and_cancel || return 1
  test_source_has_no_subprocesses || return 1
  test_lazy_catalogue_paths || return 1
  test_tip_capabilities || return 1
  test_tips_are_concise || return 1
  test_tips_browsing || return 1
}

main "$@"
