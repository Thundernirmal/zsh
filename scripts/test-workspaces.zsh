#!/usr/bin/env zsh

emulate -L zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

typeset -r repo_dir=${0:A:h:h}
typeset -r test_home=$(command mktemp -d "${TMPDIR:-/tmp}/zsh-workspaces.XXXXXX")
[[ -n $test_home ]] || exit 1
trap 'command rm -rf -- "$test_home"' EXIT
export HOME=$test_home
command mkdir -p -- "$HOME/.config/zsh" "$HOME/projects/with spaces" "$HOME/override" "$HOME/absolute"
source "$repo_dir/60-functions.zsh"

fail() { print -u2 -r -- "not ok: $*"; exit 1; }
expect_status() {
  local expected=$1 actual
  shift
  if "$@"; then actual=0; else actual=$?; fi
  [[ $actual == $expected ]] || fail "expected status $expected, got $actual: $*"
}

print -r -- '# shared workspaces

alpha projects/with spaces
same projects/with spaces' > "$HOME/.config/zsh/workspaces.conf"
print -rn -- "same override
absolute $HOME/absolute" > "$HOME/.config/zsh/workspaces.local.conf"
[[ $(zwork path alpha) == "$HOME/projects/with spaces" ]] || fail 'relative paths preserve spaces'
[[ $(zwork path same) == "$HOME/override" ]] || fail 'local config overrides shared config'
[[ $(zwork path absolute) == "$HOME/absolute" ]] || fail 'absolute paths preserved'
expect_status 0 zwork check
[[ $(zwork list) == *alpha* ]] || fail 'list includes configured workspace'
[[ $(zwork) == $(zwork list) ]] || fail 'default command lists workspaces'
(
  zwork go alpha
  [[ $PWD == "$HOME/projects/with spaces" ]] || fail 'go changes directory'
)
typeset original_pwd=$PWD
[[ $(zwork run alpha zsh -fc 'printf "%s\n" "$PWD" "$1" "$2"' -- 'two words' '*') == "$HOME/projects/with spaces"$'\n''two words'$'\n''*' ]] || fail 'run preserves directory and arguments'
[[ $PWD == $original_pwd ]] || fail 'run changes caller directory'
expect_status 7 zwork run alpha zsh -fc 'exit 7'
expect_status 0 zwork --help
(
  builtin cd -- "$HOME/absolute"
  expect_status 0 zwork save saved
)
[[ $(zwork path saved) == "$HOME/absolute" ]] || fail 'save records current directory'
[[ $(zwork path absolute) == "$HOME/absolute" ]] || fail 'save preserves unterminated last record'
if zwork save saved >/dev/null 2>&1; then fail 'save refuses duplicate local name'; fi
(
  builtin cd -- "$HOME/absolute"
  expect_status 0 zwork save alpha
)
[[ $(zwork path alpha) == "$HOME/absolute" ]] || fail 'save overrides shared workspace locally'

print -r -- 'missing nowhere' >> "$HOME/.config/zsh/workspaces.conf"
expect_status 1 zwork check
expect_status 1 zwork run missing touch "$HOME/unexpected"
[[ ! -e $HOME/unexpected ]] || fail 'run executed despite failed cd'
# Reject the whole catalogue on malformed input, without executing its content.
print -r -- 'bad/name override' >> "$HOME/.config/zsh/workspaces.conf"
if zwork path same >/dev/null 2>&1; then fail 'invalid catalogue must fail closed'; fi
print -r -- 'safe $(touch marker)' > "$HOME/.config/zsh/workspaces.conf"
[[ $(zwork path safe) == "$HOME/\$(touch marker)" ]] || fail 'path text must remain literal'
[[ ! -e marker && ! -e "$HOME/marker" ]] || fail 'config executed shell text'

expect_status 0 zmachine --help
zmachine snapshot > "$HOME/snapshot"
[[ -s "$HOME/snapshot" ]] || fail 'snapshot is empty'
while IFS= read -r line; do
  [[ $line == [A-Za-z_]*=* ]] || fail 'snapshot must use key=value records'
done < "$HOME/snapshot"
zmachine snapshot > "$HOME/repeated"
[[ $(<"$HOME/snapshot") == $(<"$HOME/repeated") ]] || fail 'snapshot must be stable'
expect_status 0 zmachine compare "$HOME/snapshot"
# Keep the schema intact while changing one ordinary value.
integer changed=0
while IFS= read -r line; do
  if [[ $line != format=* ]] && (( ! changed )); then
    print -r -- "${line%%=*}=changed"
    changed=1
  else
    print -r -- "$line"
  fi
done < "$HOME/snapshot" > "$HOME/different"
expect_status 1 zmachine compare "$HOME/different"
print -r -- 'invalid record' > "$HOME/invalid"
expect_status 2 zmachine compare "$HOME/invalid"
expect_status 2 zmachine compare "$HOME/missing"
print -- 'ok: workspace configuration, navigation, execution, and machine snapshots'
