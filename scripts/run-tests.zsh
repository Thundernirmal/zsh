#!/usr/bin/env zsh

emulate -L zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL

# Start rich-output fixtures from a predictable baseline. Plain-mode cases
# set NO_COLOR explicitly, including the real fzf terminal tests.
unset NO_COLOR

typeset -r repo_dir=${0:A:h:h}
typeset smoke_home=''

cleanup() {
  [[ -n $smoke_home ]] && command rm -rf -- "$smoke_home"
  return 0
}

handle_signal() {
  local signal_name=$1
  local fallback_status=$2

  cleanup
  trap - EXIT "$signal_name"
  kill -s "$signal_name" "$$"
  exit $fallback_status
}

trap cleanup EXIT
trap 'handle_signal INT 130' INT
trap 'handle_signal TERM 143' TERM
trap 'handle_signal HUP 129' HUP

builtin cd -- "$repo_dir"

typeset _zsh_syntax_file=''
for _zsh_syntax_file in ./*.zsh ./lib/*.zsh ./functions/ztheme ./functions/_fbr_format_entry ./scripts/*.zsh; do
  zsh -n "$_zsh_syntax_file" || exit $?
done
unset _zsh_syntax_file
sh -n ./scripts/check-deps.sh
if (( $+commands[setsid] )) && ( : </dev/tty ) 2>/dev/null; then
  setsid -w zsh ./scripts/test-init.zsh </dev/null
else
  zsh ./scripts/test-init.zsh
fi
zsh ./scripts/test-theme.zsh
zsh ./scripts/test-theme-rgb.zsh
zsh ./scripts/test-functions.zsh
zsh ./scripts/test-workspaces.zsh
zsh ./scripts/test-command-ux.zsh
zsh ./scripts/test-domains.zsh
zsh ./scripts/test-cgm.zsh
zsh ./scripts/test-upkg.zsh
zsh ./scripts/test-npkg-decode.zsh
zsh ./scripts/test-package-audit.zsh
zsh ./scripts/test-query-ownership.zsh
zsh ./scripts/test-query-launcher.zsh
zsh ./scripts/test-completions.zsh
zsh ./scripts/test-help.zsh
zsh ./scripts/test-doctor.zsh
# All three suites need a real fzf. CI's fzf-pty job runs them against each
# supported fzf release, because the verify job has no fzf and skips them here.
if (( $+commands[python3] && $+commands[fzf] )); then
  python3 ./scripts/test-ui-pty.py
  python3 ./scripts/test-preview.py
  python3 ./scripts/test-fzf-pty.py >/dev/null
  print -- 'ok: real fzf PTY checks'
else
  print -- 'skip: real fzf PTY checks require python3 and fzf'
fi
if (( $+commands[python3] )); then
  python3 ./scripts/test-upkg-pty.py >/dev/null
  print -- 'ok: upkg timing PTY checks'
  python3 ./scripts/test-upkg-parallel.py
  python3 ./scripts/test-cgm-pty.py
else
  print -- 'skip: upkg timing, parallel, and cgm PTY checks require python3'
fi

if [[ $repo_dir == ${HOME:-}/.config/zsh ]]; then
  zsh -fc 'source "$HOME/.config/zsh/init.zsh"'
else
  smoke_home=$(command mktemp -d "${TMPDIR:-/tmp}/zsh-config-smoke.XXXXXX")
  [[ -n $smoke_home ]] || {
    print -u2 -r -- 'fatal: mktemp returned an empty smoke-test home'
    exit 1
  }
  command mkdir -p -- "$smoke_home/.config"
  command ln -s -- "$repo_dir" "$smoke_home/.config/zsh"
  HOME=$smoke_home zsh -fc 'source "$HOME/.config/zsh/init.zsh"'
fi
