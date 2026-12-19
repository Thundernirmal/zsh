#!/usr/bin/env zsh

set -u

# Native-fzf cases also bypass run_theme_case; isolate the entire suite,
# including the markers a configured parent shell exports (ZSH-101).
unset FZF_DEFAULT_OPTS FZF_CTRL_T_OPTS FZF_ALT_C_OPTS FZF_CTRL_R_OPTS \
  FZF_COMPLETION_OPTS FZF_COMPLETION_PATH_OPTS FZF_COMPLETION_DIR_OPTS _ZO_FZF_OPTS
unset -m '_ZSH_FZF_MARK_*'

typeset -r repo_dir=${0:A:h:h}
typeset -r zsh_bin=${commands[zsh]}
typeset test_tmp
test_tmp=$(mktemp -d) || exit 1
trap 'command rm -rf -- "$test_tmp"' EXIT INT TERM

assert_equals() {
  local actual=$1 expected=$2 label=$3
  if [[ $actual != "$expected" ]]; then
    print -u2 -r -- "not ok: $label"
    print -u2 -r -- "expected: $expected"
    print -u2 -r -- "actual:   $actual"
    return 1
  fi
  print -r -- "ok: $label"
}

assert_status() {
  local actual=$1 expected=$2 label=$3
  assert_equals "$actual" "$expected" "$label"
}

run_theme_case() {
  local setup=$1 body=$2
  local command_text
  command_text='unset FZF_DEFAULT_OPTS FZF_CTRL_T_OPTS FZF_ALT_C_OPTS FZF_CTRL_R_OPTS FZF_COMPLETION_OPTS FZF_COMPLETION_PATH_OPTS FZF_COMPLETION_DIR_OPTS _ZO_FZF_OPTS'$'\n'
  command_text+="unset -m '_ZSH_FZF_MARK_*'"$'\n'
  command_text+=$setup$'\n'
  command_text+="source ${(q)repo_dir}/25-theme.zsh"$'\n'
  command_text+=$body
  NO_COLOR= TERM=xterm-256color COLORTERM=truecolor LANG=en_US.UTF-8 \
    "$zsh_bin" -dfc "$command_text"
}

test_defaults_and_builtins() {
  local output
  output=$(run_theme_case '' '
print -r -- "$ZSH_UI_THEME|$ZSH_FZF_THEME|$_ZSH_UI_ACTIVE_THEME|$_ZSH_FZF_ACTIVE_THEME|$_ZSH_UI_COLOR_DEPTH|$_ZSH_UI_GLYPH_TIER"
print -r -- "themes=${#_ZSH_UI_THEME_NAMES} roles=${#_ZSH_UI_THEME_ROLES} colors=${#_ZSH_THEME_COLORS}"
for theme in catppuccin-mocha catppuccin-latte nord gruvbox-dark; do
  for role in "${_ZSH_UI_THEME_ROLES[@]}"; do
    _zsh_theme_role_hex "$theme" "$role" || exit 11
    _zsh_theme_validate_hex "$REPLY" || exit 12
  done
done
print -r -- "loaded=$_ZSH_THEME_BUILTIN_PALETTES_LOADED colors=${#_ZSH_THEME_COLORS}"')
  assert_status "$?" 0 'every fixed built-in defines valid RGB values' || return 1
  assert_equals "${${(f)output}[1]}" 'terminal||terminal|terminal|truecolor|nerd' 'defaults resolve to the terminal theme, truecolor, and Nerd Font glyphs' || return 1
  assert_equals "${${(f)output}[2]}" 'themes=5 roles=15 colors=0' 'startup defers fixed palette data until a color is requested' || return 1
  assert_equals "${${(f)output}[3]}" 'loaded=1 colors=60' 'first fixed-color lookup loads every built-in palette' || return 1
}

test_color_resolution() {
  local output
  output=$(run_theme_case 'typeset -g ZSH_UI_THEME=catppuccin-mocha' '
_zsh_theme_color_value accent ui truecolor; print -r -- "$REPLY"
_zsh_theme_color_value accent ui 256; print -r -- "$REPLY"
_zsh_theme_color_value danger ui ansi; print -r -- "$REPLY"
_zsh_theme_sgr accent fg; print -r -- "${(V)REPLY}"
_zsh_theme_sgr_for_theme catppuccin-latte text fg ansi; print -r -- "${(V)REPLY}"
_zsh_theme_sgr_for_theme terminal base bg truecolor; print -r -- "${(V)REPLY}"
_zsh_theme_signature; print -r -- "$REPLY"')
  assert_equals "$output" $'#cba6f7\n183\n9\n^[[38;2;203;166;247m\n^[[30m\n^[[49m\ncatppuccin-mocha:catppuccin-mocha:truecolor:nerd:compact:' 'theme APIs resolve deterministic RGB, 256, active/named SGR, and signature values' || return 1

  output=$(run_theme_case '' '
_zsh_theme_color_value base ui truecolor; print -r -- "$REPLY"
_zsh_theme_color_value accent ui truecolor; print -r -- "$REPLY"
_zsh_theme_sgr accent fg; print -r -- "${(V)REPLY}"')
  assert_equals "$output" $'-1\n5\n^[[35m' 'terminal theme uses terminal defaults and ANSI accents at every detected depth' || return 1
}

test_custom_palette() {
  local output
  local custom_setup='typeset -gA ZSH_UI_CUSTOM_COLORS=(
    base 101010 surface 202020 selected 303030 border 404040 gutter 101010
    text F0F0F0 muted A0A0A0 accent AA00FF query 00FF00 match FF0055
    focus FFFFFF info 0088FF success 00FF00 warning FFCC00 danger FF0055
  )
  typeset -g ZSH_UI_THEME=custom'
  output=$(run_theme_case "$custom_setup" '
_zsh_theme_role_hex custom accent; print -r -- "$ZSH_UI_THEME|$_ZSH_UI_ACTIVE_THEME|$REPLY|${#_ZSH_THEME_CUSTOM_COLORS}"')
  assert_equals "$output" 'custom|custom|aa00ff|15' 'valid custom palette is copied and normalized atomically' || return 1

  output=$(run_theme_case 'typeset -gA ZSH_UI_CUSTOM_COLORS=(base 101010); typeset -g ZSH_UI_THEME=custom' '
print -r -- "$ZSH_UI_THEME|$_ZSH_UI_ACTIVE_THEME|${(j:,:)_ZSH_THEME_RESOLUTION_ISSUES}"')
  assert_equals "$output" 'terminal|terminal|invalid custom UI palette' 'incomplete custom palette falls back atomically' || return 1

  output=$(run_theme_case "${custom_setup/AA00FF/not-a-color}" '
print -r -- "$ZSH_UI_THEME|${(j:,:)_ZSH_THEME_RESOLUTION_ISSUES}"')
  assert_equals "$output" 'terminal|invalid custom UI palette' 'malformed custom values are rejected' || return 1
}

test_fallbacks_and_modes() {
  local output
  output=$(run_theme_case 'typeset -g ZSH_UI_THEME=unknown; typeset -g ZSH_FZF_THEME=also-unknown; typeset -g ZSH_FZF_LAYOUT=huge; typeset -g ZSH_UI_GLYPHS=emoji' '
print -r -- "$ZSH_UI_THEME|$ZSH_FZF_THEME|$ZSH_FZF_LAYOUT|$ZSH_UI_GLYPHS|$_ZSH_UI_GLYPH_TIER|${#_ZSH_THEME_RESOLUTION_ISSUES}"')
  assert_equals "$output" 'terminal|terminal|compact|auto|nerd|4' 'unknown public settings fall back without partial application' || return 1

  output=$(NO_COLOR=1 NO_NERD_FONT=1 TERM=xterm-256color COLORTERM=truecolor LANG=en_US.UTF-8 \
    "$zsh_bin" -dfc "source ${(q)repo_dir}/25-theme.zsh; print -r -- \"\$_ZSH_UI_COLOR_DEPTH|\$_ZSH_UI_GLYPH_TIER\"")
  assert_equals "$output" 'none|unicode' 'NO_COLOR and NO_NERD_FONT resolve independently' || return 1

  output=$(NO_COLOR= TERM=xterm-256color COLORTERM= LC_ALL=C LC_CTYPE=C LANG=C \
    "$zsh_bin" -dfc "source ${(q)repo_dir}/25-theme.zsh; print -r -- \"\$_ZSH_UI_COLOR_DEPTH|\$_ZSH_UI_GLYPH_TIER\"")
  assert_equals "$output" '256|ascii' 'non-UTF-8 locales select ASCII without changing color depth' || return 1

  output=$(run_theme_case 'typeset -g ZSH_UI_GLYPHS=ascii' '
typeset glyphs=""
for key in pointer marker gutter scrollbar separator wrap; do
  _zsh_theme_glyph "$key" || exit 13
  glyphs+="$REPLY,"
done
print -r -- "$glyphs"')
  assert_equals "$output" '>,+,|,|,-,>,' 'ASCII glyph mode contains only the frozen ASCII symbols' || return 1
}

test_glyph_tier_selection() {
  local output
  output=$(run_theme_case '' '
source '"${repo_dir}"'/55-ui-helpers.zsh
functions[_ui_is_rich_terminal]="return 0"
print -nr -- "$_ZSH_UI_GLYPH_TIER|"
_ui_manager_icon npm
print')
  assert_equals "$output" 'nerd|' 'auto preserves Nerd Font manager icons in rich UTF-8 terminals' || return 1

  output=$(run_theme_case 'typeset -g ZSH_UI_GLYPHS=nerd' '
print -r -- "$_ZSH_UI_GLYPH_TIER"')
  assert_equals "$output" 'nerd' 'Nerd Font icons stay available as an explicit preference' || return 1

  output=$(NO_NERD_FONT=1 TERM=xterm-256color COLORTERM=truecolor LANG=en_US.UTF-8 \
    "$zsh_bin" -dfc "typeset -g ZSH_UI_GLYPHS=nerd; source ${(q)repo_dir}/25-theme.zsh; print -r -- \"\$_ZSH_UI_GLYPH_TIER\"")
  assert_equals "$output" 'unicode' 'NO_NERD_FONT downgrades even an explicit Nerd Font tier' || return 1
}

test_dashboard_renderer() {
  local output
  output=$(run_theme_case 'typeset -g ZSH_UI_THEME=catppuccin-mocha' '
source '"${repo_dir}"'/55-ui-helpers.zsh
functions[_ui_is_rich_terminal]="return 0"
mocha=$(_ui_color accent)
ZSH_UI_THEME=terminal
_zsh_theme_resolve_settings
terminal_accent=$(_ui_color accent)
print -r -- "${(V)mocha}|${(V)terminal_accent}|${+functions[_ui_palette_hex]}|${+functions[_ui_palette_256]}"')
  assert_equals "$output" '^[[38;2;203;166;247m|^[[35m|0|0' 'dashboard colors follow the active semantic theme without private palettes' || return 1

  output=$(run_theme_case 'typeset -g ZSH_UI_GLYPHS=unicode' '
source '"${repo_dir}"'/55-ui-helpers.zsh
functions[_ui_is_rich_terminal]="return 0"
icon=$(_ui_icon "󰄬" "*")
_ui_ascii_mode; ascii_rc=$?
print -r -- "$icon|$ascii_rc|$_ZSH_UI_GLYPH_TIER"')
  assert_equals "$output" '✓|1|unicode' 'Unicode mode uses ordinary Unicode rather than Nerd or ASCII glyphs' || return 1

  output=$(run_theme_case 'typeset -g ZSH_UI_GLYPHS=nerd' '
source '"${repo_dir}"'/55-ui-helpers.zsh
functions[_ui_is_rich_terminal]="return 1"
color=$(_ui_color danger)
icon=$(_ui_icon "󰅚" "x")
print -r -- "${#color}|$icon"')
  assert_equals "$output" '0|x' 'plain dashboard mode remains colorless and ASCII-safe' || return 1
}

test_fzf_compiler() {
  local output
  output=$(run_theme_case 'typeset -g ZSH_UI_THEME=catppuccin-mocha' '
for layout in compact roomy minimal; do
  ZSH_FZF_LAYOUT=$layout
  _zsh_theme_resolve_settings
  _zsh_theme_fzf_chrome_args || exit 15
  _zsh_theme_join_shell_args "${reply[@]}"
  [[ $REPLY == *current-bg* && $REPLY == *selected-bg* && $REPLY == *input-bg:\#1e1e2e* && $REPLY == *footer-bg:\#1e1e2e* && $REPLY != *input-bg:\#313244* && $REPLY != *footer-bg:\#313244* && $REPLY == *footer-border* && $REPLY == *ghost* && $REPLY == *gutter* ]] || exit 16
  [[ $REPLY == *--border=rounded* && $REPLY == *--list-border=none* && $REPLY == *--input-border=bottom* && $REPLY == *--header-border=bottom* && $REPLY == *--footer-border=top* ]] || exit 20
  [[ $REPLY != *--style=full:line* && $REPLY != *--style=full:rounded* ]] || exit 21
  [[ $REPLY != *--separator=* ]] || exit 22
  print -r -- "$layout:${#reply}:${reply[3]}:${reply[5]}:${reply[1]}"
done
NO_COLOR=1
_zsh_theme_detect_color_depth; _ZSH_UI_COLOR_DEPTH=$REPLY
_zsh_theme_fzf_color_args || exit 17
print -r -- "nocolor=${(j:,:)reply}"')
  assert_equals "$output" $'compact:20:--style=default:--padding=0,1:--height=60%\nroomy:20:--style=default:--padding=1,2:--height=80%\nminimal:20:--style=minimal:--padding=0,1:--height=45%\nnocolor=--no-color,--color=bw,footer:-1' 'fzf compiler covers every cohesive frame, semantic target, and no-color mode' || return 1

  output=$(run_theme_case '' '
for layout in compact roomy minimal; do
  ZSH_FZF_LAYOUT=$layout
  _zsh_theme_resolve_settings
  _zsh_theme_fzf_chrome_args || exit 23
  _zsh_theme_join_shell_args "${reply[@]}"
  [[ $REPLY == *input-bg:-1* && $REPLY == *footer-bg:-1* && $REPLY != *#* && $REPLY == *footer-border* && $REPLY == *ghost* && $REPLY == *gutter* ]] || exit 24
  print -r -- "$layout:${#reply}:${reply[3]}:${reply[5]}:${reply[1]}"
done')
  assert_equals "$output" $'compact:20:--style=default:--padding=0,1:--height=60%\nroomy:20:--style=default:--padding=1,2:--height=80%\nminimal:20:--style=minimal:--padding=0,1:--height=45%' 'terminal default compiles terminal-owned colors without hex values' || return 1

  if (( $+commands[fzf] )); then
    (
      unset NO_COLOR
      export TERM=xterm-256color COLORTERM=truecolor COLUMNS=120 ZSH_UI_THEME=catppuccin-mocha
      source "$repo_dir/25-theme.zsh"
      local layout
      for layout in compact roomy minimal; do
        ZSH_FZF_LAYOUT=$layout
        _zsh_theme_resolve_settings
        _zsh_theme_fzf_chrome_args || exit 18
        print -r -- alpha | command fzf --filter alpha "${reply[@]}" >/dev/null || exit 19
      done
    )
    assert_status "$?" 0 'installed fzf accepts every compiled layout at the supported floor' || return 1
  fi
}

test_picker_presentation() {
  local output
  output=$(run_theme_case '' '
for layout in compact roomy minimal; do
  ZSH_FZF_LAYOUT=$layout COLUMNS=100
  _zsh_theme_fzf_chrome_args || exit 26
  local padding=${reply[5]}
  _zsh_theme_fzf_preview_window || exit 27
  print -r -- "$layout:$padding:$REPLY"
done')
  assert_equals "$output" $'compact:--padding=0,1:right,50%,border-left,wrap-word,<47(down,40%,border-top,wrap-word)\nroomy:--padding=1,2:right,55%,border-left,wrap-word,<50(down,45%,border-top,wrap-word)\nminimal:--padding=0,1:right,45%,border-left,wrap-word,<42(down,35%,border-top,wrap-word)' 'preview boundary thresholds stay paired with each layout padding' || return 1
  output=$(run_theme_case '' '
source '"${repo_dir}"'/40-fzf.zsh
_zsh_theme_fzf_context_args Files "Type to filter files" "Enter insert  Esc close"
print -r -- "context:${reply[1]}:${reply[2]}"
for width in 99 100; do
  COLUMNS=$width
  _fzf_picker_preview_args Usage || exit 20
  print -r -- "$width:${reply[1]}:${reply[2]}:${reply[3]}"
done
_fzf_picker_multi_args remove || exit 21
print -r -- "$REPLY"
print -r -- "${(j:|:)reply}"
COLUMNS=120
_fzf_picker_multi_args remove || exit 22
print -r -- "$REPLY|${reply[2]}"')
  assert_equals "${${(f)output}[1]}" 'context:--border-label=Files:--input-label=Search' 'picker context labels the cohesive outer frame and input divider' || return 1
  assert_equals "${${(f)output}[2]}" '99:--preview-label=Usage:--preview-window=down,40%,border-top,wrap-word:--bind=ctrl-p:toggle-preview,ctrl-/:toggle-preview-wrap-word' 'picker previews move below at 99 columns' || return 1
  assert_equals "${${(f)output}[3]}" '100:--preview-label=Usage:--preview-window=right,50%,border-left,wrap-word,<47(down,40%,border-top,wrap-word):--bind=ctrl-p:toggle-preview,ctrl-/:toggle-preview-wrap-word' 'picker previews move right at 100 columns' || return 1
  assert_equals "${${(f)output}[4]}" 'Enter remove  Selected 0  Esc close' 'multi-picker footer starts at zero and drops the Tab hint when its widest form cannot fit' || return 1
  [[ ${${(f)output}[5]} != *'Tab mark'* ]]
  assert_status "$?" 0 'the live multi-picker footer stays fitted as items are marked' || return 1
  [[ ${${(f)output}[6]} == 'Enter remove  Tab mark  Selected 0  Esc close|'*'Tab mark  Selected %s'* ]]
  assert_status "$?" 0 'wide multi-picker footers keep the Tab hint in both forms' || return 1
  [[ ${${(f)output}[5]} == *'--multi'* && ${${(f)output}[5]} == *'transform-footer'* && ${${(f)output}[5]} == *'$FZF_SELECT_COUNT'* ]]
  assert_status "$?" 0 'multi-picker footer updates from the fzf selection count' || return 1

  if (( $+commands[fzf] )); then
    (
      unset NO_COLOR
      export TERM=xterm-256color COLORTERM=truecolor COLUMNS=100
      source "$repo_dir/25-theme.zsh"
      source "$repo_dir/40-fzf.zsh"
      local -a args
      _fzf_picker_context_args Packages 'Type to filter packages' 'Enter add  Esc close'
      args=( "${reply[@]}" )
      _fzf_picker_preview_args Package
      args+=( "${reply[@]}" '--preview=printf %s {}' )
      _fzf_picker_multi_args add
      args+=( "${reply[@]}" )
      result=$(print -r -- alpha | FZF_DEFAULT_OPTS='--print-query --expect=ctrl-x --read0 --print0' command fzf --filter alpha "${args[@]}")
      [[ $result == alpha ]] || exit 1
      projected=$(print -r -- $'visible\tmetadata\tdetail\traw-value' |
        command fzf --filter visible --delimiter=$'\t' --accept-nth=4)
      [[ $projected == raw-value ]]
    )
    assert_status "$?" 0 'installed fzf accepts shared arguments and projects stable result fields' || return 1

    if (( $+commands[script] || $+commands[python3] )); then
      (
      local fixture_dir="$test_tmp/fzf-placeholder"
      local helper="$fixture_dir/capture" result="$fixture_dir/result" marker="$fixture_dir/injected" candidate="$fixture_dir/candidate"
      local hostile="space ; touch $marker ' single-quote"
      command mkdir -p -- "$fixture_dir"
      print -r -- '#!/bin/sh
printf "%s" "$1" > "$FZF_PLACEHOLDER_RESULT"' >"$helper"
      command chmod +x -- "$helper"
      print -r -- "$hostile" >"$candidate"
      export FZF_PLACEHOLDER_HELPER=$helper FZF_PLACEHOLDER_RESULT=$result FZF_PLACEHOLDER_CANDIDATE=$candidate
      # --sync makes fzf filter the initial list before firing start; without
      # it start races the asynchronous input reader and the bound helper is
      # skipped intermittently, leaving $result uncreated.
      local pty_command='fzf --sync --bind="start:execute-silent($FZF_PLACEHOLDER_HELPER {})+accept" < "$FZF_PLACEHOLDER_CANDIDATE"'
      if (( $+commands[script] )); then
        command script -qefc "$pty_command" /dev/null >/dev/null
      else
        command python3 -c 'import pty, sys; sys.exit(1 if pty.spawn(["sh", "-c", sys.argv[1]]) else 0)' "$pty_command" </dev/null >/dev/null
      fi
      [[ $(<"$result") == "$hostile" && ! -e $marker ]]
      )
      assert_status "$?" 0 'fzf selection placeholders quote hostile arguments without shell execution' || return 1
    else
      print -- 'skip: fzf placeholder fixture requires script(1) or python3 for a pseudo-terminal'
    fi
  fi
}

# ZSH-087/ZSH-089: rows and footers formatted before fzf starts are sized to
# the list pane, which shares the width with a right-hand preview at 100+.
test_picker_width_fitting() {
  local output
  # With a terminal attached, assigning the special COLUMNS 0 reads the real
  # width back; a hidden-special local keeps the fallback case at 0 (ZSH-101).
  output=$(run_theme_case '' '
() {
  local -h COLUMNS
  for case in compact:0:1 compact:64:1 compact:99:1 compact:100:1 compact:113:1 compact:113:0 roomy:113:1 minimal:113:1 compact:10:1; do
    ZSH_FZF_LAYOUT=${case%%:*} COLUMNS=${${case#*:}%:*}
    _zsh_theme_fzf_list_width_reply ${case##*:} || exit 30
    print -rn -- "$REPLY "
  done
}
print
ZSH_FZF_LAYOUT=bogus
_zsh_theme_fzf_list_width_reply 1 && exit 31
ZSH_FZF_LAYOUT=compact
footer="Enter worktree/checkout  Ctrl-P preview  Ctrl-/ wrap  Esc close"
for width in 113 80 40; do
  COLUMNS=$width
  _zsh_theme_fzf_fit_footer_reply "$footer" 1
  print -r -- "$width:$REPLY"
done
COLUMNS=113
_zsh_theme_fzf_fit_footer_reply "Enter insert  Ctrl-P preview  Ctrl-/ wrap  Esc close" 0
print -r -- "full:$REPLY"
_zsh_theme_fzf_context_args Branches "Type to filter branches" "$footer"
print -r -- "${reply[-1]}"
_zsh_theme_fzf_context_args History "Type to filter history" "$footer" 0
print -r -- "${reply[-1]}"
_zsh_theme_fzf_fit_footer_reply "Enter insert  Ctrl-P preview  Ctrl-/ wrap  Esc close" 1
print -r -- "split:$REPLY"
source '"${repo_dir}"'/40-fzf.zsh
COLUMNS=40
_fzf_picker_multi_args remove
print -r -- "narrow:$REPLY|${reply[2]}"')
  assert_equals "${${(f)output}[1]}" '71 55 90 44 51 104 45 56 20 ' 'list width follows COLUMNS, layout padding, and the preview split' || return 1
  assert_equals "${${(f)output}[2]}" '113:Enter worktree/checkout  Ctrl-P preview  Esc close' 'split-layout footers drop secondary hints to keep Esc visible' || return 1
  assert_equals "${${(f)output}[3]}" '80:Enter worktree/checkout  Ctrl-P preview  Ctrl-/ wrap  Esc close' 'footers that fit stay whole' || return 1
  assert_equals "${${(f)output}[4]}" '40:Esc close' 'a list too narrow for the action and Esc close keeps Esc close' || return 1
  assert_equals "${${(f)output}[5]}" 'full:Enter insert  Ctrl-P preview  Ctrl-/ wrap  Esc close' 'preview-less pickers measure the whole width' || return 1
  assert_equals "${${(f)output}[6]}" '--footer=Enter worktree/checkout  Ctrl-P preview  Esc close' 'picker context fits the footer to a preview layout by default' || return 1
  assert_equals "${${(f)output}[7]}" '--footer=Enter worktree/checkout  Ctrl-P preview  Ctrl-/ wrap  Esc close' 'picker context fits a preview-less footer to the whole list' || return 1
  assert_equals "${${(f)output}[8]}" 'split:Enter insert  Ctrl-P preview  Ctrl-/ wrap  Esc close' 'a 52-cell footer fits the 113-column split layout' || return 1
  [[ ${${(f)output}[9]} == 'narrow:Selected 0  Esc close|'*"printf 'Selected %s  Esc close"* ]]
  assert_status "$?" 0 'a very narrow multi-select footer keeps the live count and Esc close in both forms' || return 1
}

test_ztheme_command() {
  local output marker="$test_tmp/ztheme-executed"
  output=$(run_theme_case '' '
source '"${repo_dir}"'/55-ui-helpers.zsh
source '"${repo_dir}"'/60-functions.zsh
typeset -gi ZTHEME_REFRESHES=0 ZTHEME_FAIL=0
typeset -g _FZF_STATE=ready FZF_DEFAULT_OPTS=""
_fzf_export_config() {
  (( ZTHEME_REFRESHES++ ))
  typeset -g FZF_DEFAULT_OPTS="theme=$ZSH_UI_THEME"
  (( ! ZTHEME_FAIL ))
}

ztheme use nord >/dev/null || exit 22
print -r -- "$ZSH_UI_THEME|${ZSH_FZF_THEME-}|$_ZSH_UI_ACTIVE_THEME|$_ZSH_FZF_ACTIVE_THEME|$FZF_DEFAULT_OPTS|$ZTHEME_REFRESHES"
before=$ZTHEME_REFRESHES
ztheme use '\''$(touch '"${(q)marker}"')'\'' >/dev/null 2>&1
invalid_rc=$?
print -r -- "$invalid_rc|$ZSH_UI_THEME|$FZF_DEFAULT_OPTS|$(( ZTHEME_REFRESHES - before ))"
ZTHEME_FAIL=1
ztheme use catppuccin-latte >/dev/null 2>&1
failed_refresh_rc=$?
print -r -- "$failed_refresh_rc|$ZSH_UI_THEME|$_ZSH_UI_ACTIVE_THEME|$FZF_DEFAULT_OPTS"
ZTHEME_FAIL=0
typeset -g ZSH_FZF_THEME=catppuccin-latte
ztheme use gruvbox-dark >/dev/null || exit 30
print -r -- "$ZSH_UI_THEME|${ZSH_FZF_THEME-}|$_ZSH_UI_ACTIVE_THEME|$_ZSH_FZF_ACTIVE_THEME|$FZF_DEFAULT_OPTS"
ztheme reset >/dev/null || exit 23
print -r -- "$ZSH_UI_THEME|$ZSH_FZF_THEME|$_ZSH_FZF_ACTIVE_THEME"
functions[_ui_is_rich_terminal]="return 1"
shown=$(ztheme show nord) || exit 24
esc=$(printf '\033')
[[ $shown == *$esc* ]] && ansi=1 || ansi=0
print -r -- "${${(f)shown}[1]}|${${(f)shown}[3]}|ansi=$ansi|active=$ZSH_UI_THEME"
_FZF_INHERITED_DEFAULT_OPTS="--color=fg:red"
current=$(ztheme current)
print -r -- "${${(f)current}[1]}|${${(f)current}[2]}|${${(f)current}[6]}"
exported=$(ztheme export gruvbox-dark) || exit 25
print -r -- "${(j:|:)${(f)exported}}"
listed=$(ztheme list)
print -r -- "${(j:|:)${(f)listed}}"
typeset -gA ZSH_UI_CUSTOM_COLORS
for role in "${_ZSH_UI_THEME_ROLES[@]}"; do
  ZSH_UI_CUSTOM_COLORS[$role]=101010
done
custom_export=$(ztheme export custom) || exit 26
custom_lines=( "${(f)custom_export}" )
print -r -- "$custom_lines[1]|$custom_lines[2]|$custom_lines[16]|$custom_lines[17]|$custom_lines[18]|$custom_lines[19]"')

  assert_equals "${${(f)output}[1]}" 'nord||nord|nord|theme=nord|1' 'ztheme use applies UI and inherited fzf themes and refreshes exports' || return 1
  assert_equals "${${(f)output}[2]}" '1|nord|theme=nord|0' 'invalid ztheme input leaves settings and integrations untouched' || return 1
  [[ ! -e $marker ]]
  assert_status "$?" 0 'ztheme names cannot execute shell syntax' || return 1
  assert_equals "${${(f)output}[3]}" '1|nord|nord|theme=nord' 'failed finder refresh rolls the active theme and exports back' || return 1
  assert_equals "${${(f)output}[4]}" 'gruvbox-dark|catppuccin-latte|gruvbox-dark|catppuccin-latte|theme=gruvbox-dark' 'ztheme use preserves an explicit fzf-only override while switching the dashboard palette' || return 1
  assert_equals "${${(f)output}[5]}" 'terminal||terminal' 'ztheme reset restores defaults and clears the fzf override' || return 1
  assert_equals "${${(f)output}[6]}" 'Theme: nord|base        #2e3440|ansi=0|active=terminal' 'ztheme show has stable plain output and does not switch themes' || return 1
  assert_equals "${${(f)output}[7]}" 'UI theme: terminal|fzf theme: terminal (inherits UI)|external fzf options: yes' 'ztheme current reports inheritance and external option layers' || return 1
  assert_equals "${${(f)output}[8]}" "typeset -g ZSH_UI_THEME=gruvbox-dark|typeset -g ZSH_FZF_THEME=''" 'ztheme export prints safe machine-local assignments' || return 1
  assert_equals "${${(f)output}[9]}" 'Theme|catppuccin-mocha|catppuccin-latte|nord|gruvbox-dark|terminal [ui fzf default]' 'ztheme list is stable and marks active and default themes' || return 1
  assert_equals "${${(f)output}[10]}" "typeset -gA ZSH_UI_CUSTOM_COLORS=(|  base 101010|  danger 101010|)|typeset -g ZSH_UI_THEME=custom|typeset -g ZSH_FZF_THEME=''" 'ztheme export serializes a validated custom palette in stable role order' || return 1
}

# ZSH-096: rich ztheme output aligns the show header and styles list/current.
test_ztheme_rich_rendering() {
  local output
  output=$(run_theme_case '' '
source '"${repo_dir}"'/55-ui-helpers.zsh
source '"${repo_dir}"'/60-functions.zsh
setopt extendedglob
functions[_ui_plain_mode]="return 1"
functions[_ui_is_rich_terminal]="return 0"
shown=$(ztheme show nord) || exit 50
shown=${shown//$'"'"'\e'"'"'\[[0-9;]##m/}
header=${${(f)shown}[2]}
row=${${(f)shown}[3]}
print -r -- "role:${header[(i)Role]}:${row[(i)base]} value:${header[(i)Value]}:${row[(i)\#]}"
listed=$(ztheme list) || exit 51
listed=${listed//$'"'"'\e'"'"'\[[0-9;]##m/}
print -r -- "${(j:|:)${(f)listed}}"
current=$(ztheme current) || exit 52
current=${current//$'"'"'\e'"'"'\[[0-9;]##m/}
print -r -- "${(j:|:)${(f)current}}"')
  assert_equals "${${(f)output}[1]}" 'role:3:3 value:15:15' 'rich ztheme show places Role and Value over their columns' || return 1
  [[ ${${(f)output}[2]} == *'Themes  5 built-in|│ catppuccin-mocha|'*'|│ terminal [ui fzf default]' ]]
  assert_status "$?" 0 'rich ztheme list uses the shared title and panel gutter' || { print -u2 -r -- "${${(f)output}[2]}"; return 1; }
  [[ ${${(f)output}[3]} == *'Theme  current session|│ UI theme: '*'|│ external fzf options: '* ]]
  assert_status "$?" 0 'rich ztheme current uses the shared title and panel rows' || { print -u2 -r -- "${${(f)output}[3]}"; return 1; }
}

test_custom_theme_atomicity() {
  local output
  output=$(run_theme_case '' '
source '"${repo_dir}"'/60-functions.zsh
typeset -gA ZSH_UI_CUSTOM_COLORS
for role in "${_ZSH_UI_THEME_ROLES[@]}"; do ZSH_UI_CUSTOM_COLORS[$role]=111111; done
ztheme use custom >/dev/null || exit 40
ZSH_UI_CUSTOM_COLORS[accent]=222222
ztheme show custom >/dev/null || exit 41
ztheme export custom >/dev/null || exit 42
print -r -- "inspection=$_ZSH_THEME_CUSTOM_COLORS[accent] proposal=$ZSH_UI_CUSTOM_COLORS[accent]"
_FZF_STATE=ready
export FZF_DEFAULT_OPTS=original _ZSH_FZF_MARK_FZF_DEFAULT_OPTS=old-mark
typeset -gA _FZF_CONFIG_SIGNATURE_BY_PATH=(sentinel old)
_fzf_export_config() {
  export FZF_DEFAULT_OPTS=partial _ZSH_FZF_MARK_FZF_DEFAULT_OPTS=new-mark
  export FZF_CTRL_T_OPTS=partial _ZSH_FZF_MARK_FZF_CTRL_T_OPTS=new-mark
  _FZF_CONFIG_SIGNATURE_BY_PATH[sentinel]=new
  _FZF_CONFIG_SIGNATURE_BY_PATH[added]=new
  return 1
}
ztheme use custom >/dev/null 2>&1
rc=$?
print -r -- "failure=$rc active=$_ZSH_THEME_CUSTOM_COLORS[accent] opts=$FZF_DEFAULT_OPTS mark=$_ZSH_FZF_MARK_FZF_DEFAULT_OPTS,${+_ZSH_FZF_MARK_FZF_CTRL_T_OPTS} ctrl-t=${+FZF_CTRL_T_OPTS} signature=$_FZF_CONFIG_SIGNATURE_BY_PATH[sentinel] count=${#_FZF_CONFIG_SIGNATURE_BY_PATH} ui=$_ZSH_UI_ACTIVE_THEME"
export FZF_CTRL_T_OPTS=inherited
ztheme use custom >/dev/null 2>&1
rc=$?
print -r -- "inherited-status=$rc ctrl-t=$FZF_CTRL_T_OPTS"
_fzf_export_config() { export FZF_DEFAULT_OPTS=success; return 0; }
ztheme use custom >/dev/null || exit 43
print -r -- "success=$_ZSH_THEME_CUSTOM_COLORS[accent] opts=$FZF_DEFAULT_OPTS"')
  assert_status "$?" 0 'custom theme transaction fixture completes' || return 1
  assert_equals "${${(f)output}[1]}" 'inspection=111111 proposal=222222' 'show and export preserve committed custom palette' || return 1
  assert_equals "${${(f)output}[2]}" 'failure=1 active=111111 opts=original mark=old-mark,0 ctrl-t=0 signature=old count=1 ui=custom' 'failed custom switch restores palette, options, markers, presence, and signatures' || return 1
  assert_equals "${${(f)output}[3]}" 'inherited-status=1 ctrl-t=inherited' 'failed refresh preserves initially present options' || return 1
  assert_equals "${${(f)output}[4]}" 'success=222222 opts=success' 'successful custom switch commits proposed colors and options' || return 1
}

test_lazy_loading() {
  local output
  output=$(run_theme_case '' '
source '"${repo_dir}"'/55-ui-helpers.zsh
source '"${repo_dir}"'/60-functions.zsh
print -r -- "ztheme=${+functions[ztheme]} helpers=${+functions[_ztheme_usage]} commands=$_ZSH_FUNCTIONS_CATALOGUE_LOADED package-helpers=${+functions[_upkg_usage]} colors=$_ZSH_THEME_COLOR_HELPERS_LOADED registry=$_ZSH_THEME_REGISTRY_LOADED palettes=$_ZSH_THEME_BUILTIN_PALETTES_LOADED"
ztheme current >/dev/null || exit 27
_zsh_theme_sgr accent fg ui || exit 28
print -r -- "helpers=${+functions[_ztheme_usage]} colors=$_ZSH_THEME_COLOR_HELPERS_LOADED registry=$_ZSH_THEME_REGISTRY_LOADED palettes=$_ZSH_THEME_BUILTIN_PALETTES_LOADED sgr=${(V)REPLY}"
path >/dev/null || exit 31
print -r -- "commands=$_ZSH_FUNCTIONS_CATALOGUE_LOADED package-helpers=${+functions[_upkg_usage]}"
source '"${repo_dir}"'/25-theme.zsh
_zsh_theme_sgr accent fg ui || exit 29
source '"${repo_dir}"'/60-functions.zsh
function_path='"${repo_dir}"'/functions
integer function_path_count=0
for directory in "${fpath[@]}"; do
  [[ $directory == "$function_path" ]] && (( function_path_count++ ))
done
print -r -- "resourced=${(V)REPLY} paths=$function_path_count"')

  assert_equals "${${(f)output}[1]}" 'ztheme=1 helpers=0 commands=0 package-helpers=0 colors=0 registry=0 palettes=0' 'startup registers commands without parsing their implementations or color helpers' || return 1
  assert_equals "${${(f)output}[2]}" 'helpers=1 colors=1 registry=1 palettes=0 sgr=^[[35m' 'first color use loads trusted command, registry, and SGR helpers without fixed palettes under the terminal default' || return 1
  assert_equals "${${(f)output}[3]}" 'commands=1 package-helpers=0' 'first general command leaves package implementations unloaded' || return 1
  assert_equals "${${(f)output}[4]}" 'resourced=^[[35m paths=1' 're-sourcing preserves lazy helpers and one private function path' || return 1
}

test_idempotence_and_safety() {
  local output marker="$test_tmp/executed"
  output=$(run_theme_case "typeset -g ZSH_UI_THEME='\$(touch ${(q)marker})'" '
_zsh_theme_signature; first=$REPLY
source '"${repo_dir}"'/25-theme.zsh
_zsh_theme_signature; print -r -- "$first|$REPLY|${#_ZSH_UI_THEME_NAMES}|${#_ZSH_THEME_COLORS}"')
  assert_equals "$output" 'terminal:terminal:truecolor:nerd:compact:|terminal:terminal:truecolor:nerd:compact:|5|0' 're-sourcing is idempotent after an unsafe theme name fallback' || return 1
  [[ ! -e $marker ]]
  assert_status "$?" 0 'theme names are data and cannot execute shell syntax' || return 1

  local hostile_dir="$test_tmp/hostile-theme-root"
  local hostile_marker="$test_tmp/hostile-theme-loaded"
  command mkdir -p -- "$hostile_dir/lib"
  print -r -- ": >${(q)hostile_marker}" >"$hostile_dir/lib/theme-color.zsh"
  output=$(
    _ZSH_THEME_MODULE_DIR="$hostile_dir" "$zsh_bin" -dfc \
      "source ${(q)repo_dir}/25-theme.zsh; print -r -- \"\$_ZSH_THEME_MODULE_DIR\"; _zsh_theme_load_color_helpers"
  ) || return 1
  assert_equals "$output" "$repo_dir" 'theme helper directory ignores an inherited environment override' || return 1
  [[ ! -e $hostile_marker ]]
  assert_status "$?" 0 'inherited theme helper paths cannot source external code' || return 1

  local fakebin="$test_tmp/fakebin" invocation_log="$test_tmp/invocations"
  command mkdir -p -- "$fakebin"
  local tool
  for tool in fzf tput jq python python3 zoxide; do
    print -r -- '#!/bin/sh
printf "%s\n" "$0 $*" >> "$THEME_TEST_INVOCATIONS"
exit 99' > "$fakebin/$tool"
    command chmod +x -- "$fakebin/$tool"
  done
  PATH="$fakebin" THEME_TEST_INVOCATIONS="$invocation_log" NO_COLOR= TERM=xterm-256color COLORTERM=truecolor LANG=en_US.UTF-8 \
    "$zsh_bin" -dfc "source ${(q)repo_dir}/25-theme.zsh" || return 1
  [[ ! -s $invocation_log ]]
  assert_status "$?" 0 'theme module sourcing invokes no external tools' || return 1
}

test_color_role_reuse() {
  local output digest
  output=$(run_theme_case 'ZSH_UI_THEME=terminal; ZSH_FZF_THEME=' '
for ZSH_UI_THEME in "${_ZSH_UI_THEME_NAMES[@]}"; do
  _zsh_theme_resolve_settings || exit 1
  for _ZSH_UI_COLOR_DEPTH in ansi 256 truecolor none; do
    for ZSH_FZF_LAYOUT in compact minimal roomy; do
      _zsh_theme_fzf_color_args || exit 2
      print -r -- "$ZSH_UI_THEME:$_ZSH_UI_COLOR_DEPTH:$ZSH_FZF_LAYOUT:$REPLY:${(j: :)reply}"
    done
  done
done') || return 1
  # Frozen pre-C07a output, including the final REPLY, across all built-ins.
  digest=$(print -r -- "$output" | command sha256sum)
  assert_equals "${digest%% *}" c9262e4a208fb9e2d7e6cec95421d50ed002f0af2df425fa8604e5ef79917725 'color role reuse preserves every built-in/depth/layout mapping and scratch result' || return 1
  output=$(run_theme_case 'ZSH_UI_THEME=terminal; ZSH_FZF_THEME=' '
_zsh_theme_load_registry
functions[_original_color]=$functions[_zsh_theme_color_value]
integer calls=0
_zsh_theme_color_value() { (( calls++ )); _original_color "$@"; }
for ZSH_FZF_LAYOUT in compact roomy; do
  calls=0; _zsh_theme_fzf_color_args || exit 1; print $calls
done
NO_COLOR=1; calls=0; _zsh_theme_fzf_color_args || exit 1; print $calls
unset NO_COLOR
_zsh_theme_color_value() { return 1; }
_zsh_theme_fzf_color_args; print $?') || return 1
  assert_equals "$output" $'13\n13\n0\n1' 'color roles resolve once per build and preserve no-color/failure paths'
}

main() {
  test_defaults_and_builtins || return 1
  test_color_resolution || return 1
  test_custom_palette || return 1
  test_fallbacks_and_modes || return 1
  test_glyph_tier_selection || return 1
  test_dashboard_renderer || return 1
  test_fzf_compiler || return 1
  test_color_role_reuse || return 1
  test_picker_presentation || return 1
  test_picker_width_fitting || return 1
  test_ztheme_command || return 1
  test_ztheme_rich_rendering || return 1
  test_custom_theme_atomicity || return 1
  test_lazy_loading || return 1
  test_idempotence_and_safety || return 1
}

main
