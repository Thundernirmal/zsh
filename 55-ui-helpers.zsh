# Shared terminal UI helpers.
typeset -g _ZSH_UI_HELPERS_DIR=${${(%):-%N}:A:h}

if (( ! $+functions[_zsh_theme_sgr] )); then
  typeset _ui_theme_module=${${(%):-%x}:A:h}/25-theme.zsh
  [[ -r $_ui_theme_module ]] && source "$_ui_theme_module"
  unset _ui_theme_module
fi

# Sets REPLY without a subshell; COLUMNS is live shell state.
_ui_term_width_reply() {
  emulate -L zsh

  REPLY=${COLUMNS:-}

  case $REPLY in
    ''|*[!0-9]*) REPLY=$(command tput cols 2>/dev/null) ;;
  esac

  case $REPLY in
    ''|*[!0-9]*) REPLY=80 ;;
  esac
}

_ui_term_height() {
  emulate -L zsh

  local lines=${LINES:-}

  case $lines in
    ''|*[!0-9]*) lines=$(command tput lines 2>/dev/null) ;;
  esac

  case $lines in
    ''|*[!0-9]*) lines=24 ;;
  esac

  print -r -- "$lines"
}

_ui_locale_is_utf8() {
  emulate -L zsh

  if (( $+functions[_zsh_theme_locale_is_utf8] )); then
    _zsh_theme_locale_is_utf8
    return
  fi

  local locale=${(L)${LC_ALL:-${LC_CTYPE:-${LANG:-}}}}
  [[ $locale == *utf-8* || $locale == *utf8* ]]
}

_ui_is_rich_terminal() {
  emulate -L zsh

  local REPLY

  # A caller that already chose rich output for the terminal and captures a
  # helper's stdout (upkg's Nix section) sets a local _UI_FORCE_RICH=1, which
  # stands in only for the TTY check.
  [[ -t 1 || -n ${_UI_FORCE_RICH:-} ]] || return 1
  [[ -n ${TERM:-} ]] || return 1
  [[ ${TERM} != dumb ]] || return 1
  [[ -z ${NO_COLOR:-} ]] || return 1
  _ui_locale_is_utf8 || return 1

  _ui_term_width_reply
  (( REPLY >= 60 ))
}

_ui_plain_mode() {
  ! _ui_is_rich_terminal
}

_ui_ascii_mode() {
  emulate -L zsh

  if _ui_plain_mode; then
    return 0
  fi

  [[ ${_ZSH_UI_GLYPH_TIER:-ascii} == ascii ]]
}

_ui_color_reply() {
  emulate -L zsh

  local role=$1
  local layer=${2:-fg}

  REPLY=''
  _ui_is_rich_terminal || return 0
  (( $+functions[_zsh_theme_sgr] )) || return 0
  _zsh_theme_sgr "$role" "$layer" ui || REPLY=''
}

_ui_color() {
  emulate -L zsh

  local REPLY
  _ui_color_reply "$@"
  [[ -z $REPLY ]] || print -nr -- "$REPLY"
}

_ui_reset_reply() {
  if _ui_is_rich_terminal; then
    REPLY=$'\033[0m'
  else
    REPLY=''
  fi
}

_ui_reset() {
  _ui_is_rich_terminal && printf '\033[0m'
}

_ui_unicode_icon() {
  local glyph=$1 fallback=$2

  case $glyph in
    '󰄬') REPLY='✓' ;;
    '󰚰') REPLY='↑' ;;
    '󰍉') REPLY='⌕' ;;
    '󰋼'|'󰘥'|'󰍹') REPLY='›' ;;
    '󰀦') REPLY='!' ;;
    '󰍛') REPLY='−' ;;
    '󰅚') REPLY='×' ;;
    '󰒭') REPLY='~' ;;
    '󰏖'|'󰈔'|'󰈐'|'') REPLY='◇' ;;
    '󰮯'|'󰣇') REPLY='△' ;;
    '󰂚') REPLY='●' ;;
    '󱄅') REPLY='❄' ;;
    '󰌷') REPLY='↗' ;;
    '󰉋') REPLY='▣' ;;
    '󰔟') REPLY='◌' ;;
    $'\U000F04D9') REPLY='✚' ;;
    $'\U000F03D8') REPLY='◐' ;;
    *) REPLY=$fallback ;;
  esac
}

_ui_icon() {
  emulate -L zsh

  local glyph=$1
  local fallback=$2
  local unicode=${3:-}

  if _ui_plain_mode || [[ ${_ZSH_UI_GLYPH_TIER:-ascii} == ascii ]]; then
    print -nr -- "$fallback"
    return
  fi

  if [[ ${_ZSH_UI_GLYPH_TIER:-ascii} == nerd ]]; then
    print -nr -- "$glyph"
    return
  fi

  if [[ -z $unicode ]]; then
    _ui_unicode_icon "$glyph" "$fallback"
    unicode=$REPLY
  fi
  print -nr -- "$unicode"
}

_ui_status_metadata() {
  emulate -L zsh

  case $1 in
    'up to date'|upgraded) print -r -- $'success\tok\tpackage\t󰄬\t*' ;;
    cleaned)               print -r -- $'success\tcleaned\tcleanup\t󰄬\t*' ;;
    'updates available')   print -r -- $'warning\tupdates\tpackage\t󰚰\t!' ;;
    'matches found')       print -r -- $'info\tmatches\tsearch\t󰍉\t?' ;;
    'no matches')          print -r -- $'muted\tempty\tsearch\t󰍉\t0' ;;
    planned)               print -r -- $'info\tplanned\tcleanup\t󰋼\t>' ;;
    partial)               print -r -- $'danger\tpartial\tcleanup\t󰀦\t!' ;;
    blocked)               print -r -- $'warning\tblocked\tneutral\t󰍛\t-' ;;
    cancelled)            print -r -- $'warning\tcancelled\tneutral\t󰀦\t!' ;;
    failed)                print -r -- $'danger\tfailed\tneutral\t󰅚\tx' ;;
    skipped)               print -r -- $'muted\tskipped\tneutral\t󰒭\t~' ;;
    *)                     print -r -- $'accent\tother\tneutral\t󰘥\t>' ;;
  esac
}

_ui_status_icon() {
  emulate -L zsh

  local role bucket family glyph fallback

  IFS=$'\t' read -r role bucket family glyph fallback <<< "$(_ui_status_metadata "$1")"
  _ui_icon "$glyph" "$fallback"
}

_ui_manager_icon() {
  emulate -L zsh

  case $1 in
    apt) _ui_icon '󰏖' '*' ;;
    dnf) _ui_icon '󰏖' '*' ;;
    pacman) _ui_icon '󰮯' '*' ;;
    paru) _ui_icon '󰣇' '*' ;;
    brew) _ui_icon '󰂚' '*' ;;
    flatpak) _ui_icon '󰏖' '*' ;;
    nix) _ui_icon '󱄅' '*' ;;
    npm) _ui_icon '' '*' ;;
    *) _ui_icon '󰈔' '*' ;;
  esac
}

_ui_repeat() {
  emulate -L zsh

  local count=$1
  local chunk=$2
  local out=''
  integer i

  (( count > 0 )) || return 0

  for (( i = 0; i < count; i++ )); do
    out+="$chunk"
  done

  print -nr -- "$out"
}

# Terminal cells for one sanitized code point. Binary search over committed
# Unicode intervals stays pure Zsh and covers combining scripts beyond Latin.
_ui_char_width() {
  emulate -L zsh
  integer code=$1 low high middle
  if (( code < 128 )); then
    REPLY=1
    return 0
  fi
  # Fast path for large contiguous CJK and Hangul wide blocks (zero-free in
  # lib/ui-width-data.zsh): 0x3250..0xA48C and 0xAC00..0xD7A3.
  if (( (code >= 0x3250 && code <= 0xA48C) || (code >= 0xAC00 && code <= 0xD7A3) )); then
    REPLY=2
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

# Terminal-cell width of already-sanitized text. Visible escapes are plain
# ASCII, so they measure one cell per character; wide characters measure two
# and combining marks zero. Pure Zsh, no subprocesses.
_ui_display_width() {
  emulate -L zsh
  setopt MULTIBYTE

  local text=$1 non_ascii_pattern='*[^ -~]*'

  if [[ $text != ${~non_ascii_pattern} ]]; then
    REPLY=${#text}
    return 0
  fi

  # Declared after the ASCII return so the common case pays for none of them.
  local char rest run non_ascii_tail='[^ -~]*'
  integer code width=0 index=1 len=${#text}

  # Walk by character index to avoid O(N^2) string copying on non-ASCII runs,
  # while still consuming printable-ASCII runs in one slice.
  while (( index <= len )); do
    char=${text[index]}
    (( code = #char ))
    if (( code >= 32 && code <= 126 )); then
      rest=${text[index,-1]}
      run=${rest%%${~non_ascii_tail}}
      (( width += ${#run}, index += ${#run} ))
      continue
    fi
    if (( code < 128 )); then
      (( width++ ))
    elif (( (code >= 0x3250 && code <= 0xA48C) || (code >= 0xAC00 && code <= 0xD7A3) )); then
      (( width += 2 ))
    else
      _ui_char_width $code
      (( width += REPLY ))
    fi
    (( index++ ))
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

# Truncates with an explicit marker. Former command-substitution callers
# always saw a pipe and therefore the ASCII marker; they pass '...'.
_ui_truncate_marker_reply() {
  emulate -L zsh
  setopt MULTIBYTE

  local marker=$1 width=$2
  shift 2

  local text="$*"

  (( width > 0 )) || {
    REPLY=''
    return 0
  }

  _ui_display_width "$text"
  if (( REPLY <= width )); then
    REPLY=$text
    return 0
  fi

  _ui_truncate_cut_reply "$marker" "$width" "$text"
}

# Cuts TEXT, which callers have measured once and found wider than WIDTH,
# around MARKER. Fitting text never reaches here.
_ui_truncate_cut_reply() {
  emulate -L zsh
  setopt MULTIBYTE

  local marker=$1 width=$2 text=$3
  local char prefix='' suffix=''
  local non_ascii_pattern='*[^ -~]*'
  integer index code char_width marker_width left right prefix_width suffix_width

  _ui_display_width "$marker"
  marker_width=$REPLY

  # Printable ASCII is one cell per character: slice instead of measuring
  # each character. Results match the per-character loops below exactly.
  if [[ $text != ${~non_ascii_pattern} ]]; then
    if (( width <= marker_width + 1 )); then
      REPLY=${text[1,width]}
    else
      left=$(( (width - marker_width) / 2 ))
      right=$(( width - marker_width - left ))
      REPLY="${text[1,left]}${marker}${text[-right,-1]}"
    fi
    return 0
  fi

  if (( width <= marker_width + 1 )); then
    prefix=''
    prefix_width=0
    for (( index = 1; index <= ${#text}; index++ )); do
      char=${text[$index]}
      (( code = #char ))
      if (( code < 128 )); then
        char_width=1
      else
        _ui_char_width $code
        char_width=$REPLY
      fi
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
    (( code = #char ))
    if (( code < 128 )); then
      char_width=1
    else
      _ui_char_width $code
      char_width=$REPLY
    fi
    (( prefix_width + char_width > left )) && break
    prefix+=$char
    (( prefix_width += char_width ))
  done

  suffix=''
  suffix_width=0
  for (( index = ${#text}; index >= 1; index-- )); do
    char=${text[$index]}
    (( code = #char ))
    if (( code < 128 )); then
      char_width=1
    else
      _ui_char_width $code
      char_width=$REPLY
    fi
    (( suffix_width + char_width > right )) && break
    suffix="${char}${suffix}"
    (( suffix_width += char_width ))
  done

  # A suffix must not attach a discarded base character's combining marks
  # to the ellipsis. Keep complete base-plus-mark sequences at the cut.
  _ui_strip_leading_marks_reply "$suffix"
  REPLY="${prefix}${marker}${REPLY}"
}

_ui_truncate_reply() {
  emulate -L zsh

  local width=$1
  shift

  (( width > 0 )) || {
    REPLY=''
    return 0
  }

  # Text that fits is returned as-is; only a cut needs the marker style.
  # The text is measured once here; the cut reuses that result.
  _ui_display_width "$*"
  if (( REPLY <= width )); then
    REPLY="$*"
    return 0
  fi

  if _ui_ascii_mode; then
    _ui_truncate_cut_reply '...' "$width" "$*"
  else
    _ui_truncate_cut_reply '…' "$width" "$*"
  fi
}

_ui_truncate() {
  _ui_truncate_reply "$@"
  print -r -- "$REPLY"
}

# Usage: _ui_truncate_end_reply <width> <text> [marker]
# Keeps the start of TEXT within WIDTH cells and ends a cut with MARKER (an
# ASCII string), or by default '…' ('...' in ASCII mode). Prose reads from the start, unlike paths, so
# the cut never lands in the middle. Fitting text is returned unchanged;
# trailing spaces before the marker are dropped.
_ui_truncate_end_reply() {
  emulate -L zsh
  setopt MULTIBYTE

  local width=$1 text=$2 marker='…' char prefix=''
  local non_ascii_pattern='*[^ -~]*'
  integer marker_width=1 limit prefix_width=0 index code char_width
  integer fixed_marker=$(( $# > 2 ))

  (( width > 0 )) || {
    REPLY=''
    return 0
  }
  _ui_display_width "$text"
  if (( REPLY <= width )); then
    REPLY=$text
    return 0
  fi

  if (( fixed_marker )); then
    marker=$3
    marker_width=${#marker}
  elif _ui_ascii_mode; then
    marker='...'
    marker_width=3
  fi
  if (( width <= marker_width )); then
    marker=''
    marker_width=0
  fi
  limit=$(( width - marker_width ))

  if [[ $text != ${~non_ascii_pattern} ]]; then
    prefix=${text[1,limit]}
  else
    for (( index = 1; index <= ${#text}; index++ )); do
      char=${text[$index]}
      (( code = #char ))
      if (( code < 128 )); then
        char_width=1
      else
        _ui_char_width $code
        char_width=$REPLY
      fi
      (( prefix_width + char_width > limit )) && break
      prefix+=$char
      (( prefix_width += char_width ))
    done
  fi

  while [[ $prefix == *' ' ]]; do
    prefix=${prefix% }
  done
  REPLY="${prefix}${marker}"
}

_ui_pad_reply() {
  emulate -L zsh

  # 'right' = right-align text (leading spaces); 'left' = left-align (trailing spaces)
  local align=$1
  local width=$2
  shift 2

  local raw="$*"
  local non_ascii_pattern='*[^ -~]*'
  # Length first: over-wide text skips the pattern match entirely.
  if (( ${#raw} <= width )) && [[ $raw != ${~non_ascii_pattern} ]]; then
    if [[ $align == right ]]; then
      printf -v REPLY '%*s%s' "$(( width - ${#raw} ))" '' "$raw"
    else
      printf -v REPLY '%s%*s' "$raw" "$(( width - ${#raw} ))" ''
    fi
    return 0
  fi

  _ui_truncate_reply "$width" "$raw"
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

_ui_human_bytes_reply() {
  emulate -L zsh

  local bytes=${1:-0}
  local -a units=(B KiB MiB GiB TiB PiB)
  local divisor=1
  local whole remainder tenths scaled rounded
  integer unit_index=1

  case $bytes in
    ''|*[!0-9]*) bytes=0 ;;
  esac

  while (( unit_index < ${#units[@]} && bytes / divisor >= 1024 )); do
    divisor=$(( divisor * 1024 ))
    (( unit_index++ ))
  done

  if (( unit_index == 1 )); then
    REPLY="${bytes}${units[$unit_index]}"
    return 0
  fi

  # Divide first and scale from the remainder: `bytes * 10` wraps for byte
  # counts near the signed 64-bit ceiling, which used to render as a
  # negative number (for example 999999999999999999 printed "-750.-1PiB").
  whole=$(( bytes / divisor ))
  remainder=$(( bytes % divisor ))
  tenths=$(( (remainder * 10 + divisor / 2) / divisor ))
  scaled=$(( whole * 10 + tenths ))

  if (( scaled >= 100 )); then
    rounded=$(( whole + (remainder * 2 >= divisor ? 1 : 0) ))
    REPLY="${rounded}${units[$unit_index]}"
  else
    REPLY="$(( scaled / 10 )).$(( scaled % 10 ))${units[$unit_index]}"
  fi
}

_ui_human_bytes() {
  _ui_human_bytes_reply "$@"
  print -r -- "$REPLY"
}

_ui_human_kib_reply() {
  emulate -L zsh

  local kib=${1:-0}

  case $kib in
    ''|*[!0-9]*) kib=0 ;;
  esac

  _ui_human_bytes_reply $(( kib * 1024 ))
}

_ui_human_kib() {
  _ui_human_kib_reply "$@"
  print -r -- "$REPLY"
}

_ui_bar() {
  emulate -L zsh

  integer width=$1
  integer value=$2
  integer total=$3
  local role=${4:-accent}
  local filled_char='█'
  local empty_char='░'
  integer filled=0

  (( width > 0 )) || return 0

  if _ui_ascii_mode; then
    filled_char='#'
    empty_char='-'
  fi

  if (( total > 0 && value > 0 )); then
    filled=$(( value * width / total ))
    if (( value > 0 && filled == 0 )); then
      filled=1
    fi
    (( filled > width )) && filled=$width
  fi

  if _ui_is_rich_terminal; then
    _ui_color "$role"
    _ui_repeat "$filled" "$filled_char"
    _ui_color muted
    _ui_repeat "$(( width - filled ))" "$empty_char"
    _ui_reset
  else
    _ui_repeat "$filled" "$filled_char"
    _ui_repeat "$(( width - filled ))" "$empty_char"
  fi
}

_ui_badge() {
  emulate -L zsh

  local label=$1
  local role=${2:-accent}

  if _ui_plain_mode; then
    print -nr -- "[$label]"
    return 0
  fi

  _ui_color "$role"
  print -nr -- '['
  _ui_reset
  print -nr -- "$label"
  _ui_color "$role"
  print -nr -- ']'
  _ui_reset
}

_ui_bold() {
  _ui_is_rich_terminal && printf '\033[1m'
}

_ui_title_line() {
  emulate -L zsh

  local title=$1
  local meta=${2:-}
  local role=${3:-accent}
  local icon=${4:-}
  local fallback=${5:-*}

  if _ui_plain_mode; then
    if [ -n "$meta" ]; then
      print -r -- "$title - $meta"
    else
      print -r -- "$title"
    fi
    return 0
  fi

  print ''
  if [ -n "$icon" ]; then
    _ui_color "$role"
    _ui_icon "$icon" "$fallback"
    _ui_reset
    print -nr -- ' '
  fi
  _ui_color "$role"
  _ui_bold
  print -nr -- "$title"
  _ui_reset
  if [ -n "$meta" ]; then
    print -nr -- '  '
    _ui_color muted
    print -nr -- "$meta"
    _ui_reset
  fi
  print ''
}

_ui_section_break() {
  emulate -L zsh

  local width fill='─' lead='─ ' REPLY

  if _ui_plain_mode; then
    return 0
  fi

  _ui_term_width_reply
  width=$(( REPLY - 2 ))
  (( width < 32 )) && width=32

  if _ui_ascii_mode; then
    fill='-'
    lead='- '
  fi

  print ''
  _ui_color border
  print -nr -- "$lead"
  _ui_repeat "$width" "$fill"
  _ui_reset
  print ''
}

_ui_panel_prefix_reply() {
  emulate -L zsh

  if _ui_plain_mode; then
    REPLY=''
    return 0
  fi

  local c_border='' c_reset=''
  _ui_color_reply border
  c_border=$REPLY
  _ui_reset_reply
  c_reset=$REPLY
  if _ui_ascii_mode; then
    REPLY="${c_border}| ${c_reset}"
  else
    REPLY="${c_border}│ ${c_reset}"
  fi
}

_ui_panel_prefix() {
  emulate -L zsh

  local REPLY
  _ui_panel_prefix_reply
  [[ -z $REPLY ]] || print -nr -- "$REPLY"
}

# Usage: _ui_wrap_reply <first-width> <width> <text>
# Sets reply to TEXT broken into lines at spaces: the first line holds at most
# FIRST-WIDTH terminal cells and later lines WIDTH. Runs of spaces collapse to
# one; a word wider than its line is split by cells.
_ui_wrap_reply() {
  emulate -L zsh
  setopt MULTIBYTE

  integer limit=$1 width=$2 line_width=0 word_width taken index code char_width
  local text=$3 line='' word char piece
  local non_ascii_pattern='*[^ -~]*'
  local -a words

  reply=()
  (( limit < 1 )) && limit=1
  (( width < 1 )) && width=1
  words=( ${(s: :)text} )
  for word in "${words[@]}"; do
    _ui_display_width "$word"
    word_width=$REPLY
    if [[ -n $line ]] && (( line_width + 1 + word_width <= limit )); then
      line+=" $word"
      (( line_width += 1 + word_width ))
      continue
    fi
    if [[ -n $line ]]; then
      reply+=( "$line" )
      line=''
      line_width=0
      limit=$width
    fi
    # Split a word wider than a whole line into line-sized pieces.
    while (( word_width > limit )); do
      if [[ $word != ${~non_ascii_pattern} ]]; then
        piece=${word[1,limit]}
        taken=$limit
      else
        piece=''
        taken=0
        for (( index = 1; index <= ${#word}; index++ )); do
          char=${word[$index]}
          (( code = #char ))
          if (( code < 128 )); then
            char_width=1
          else
            _ui_char_width $code
            char_width=$REPLY
          fi
          (( taken + char_width > limit )) && break
          piece+=$char
          (( taken += char_width ))
        done
        # A character wider than the whole line still has to go somewhere.
        [[ -z $piece ]] && { piece=${word[1]}; taken=$limit; }
      fi
      reply+=( "$piece" )
      word=${word[${#piece}+1,-1]}
      (( word_width -= taken ))
      limit=$width
    done
    line=$word
    line_width=$word_width
  done
  reply+=( "$line" )
}

_ui_panel_kv() {
  emulate -L zsh

  local label=$1
  local value=$2
  local label_role=${3:-muted}
  local value_role=${4:-text}
  local prefix value_color reset line indent REPLY
  local -a reply
  integer columns label_width value_width room continuation index

  if _ui_plain_mode; then
    print -r -- "$label: $value"
    return 0
  fi

  _ui_panel_prefix_reply
  prefix=$REPLY
  print -nr -- "$prefix"
  _ui_color "$label_role"
  print -nr -- "$label"
  _ui_reset
  print -nr -- ': '

  # A value wider than the room after the gutter and label wraps at spaces;
  # continuation lines keep the gutter and start under the value (ZSH-090).
  # Rich mode guarantees 60 columns and no character is wider than two cells,
  # so a short row skips measuring.
  if (( 2 * (${#label} + ${#value}) <= 56 )); then
    _ui_color "$value_role"
    print -nr -- "$value"
    _ui_reset
    print ''
    return 0
  fi
  _ui_term_width_reply
  columns=$REPLY
  _ui_display_width "$label"
  label_width=$REPLY
  room=$(( columns - 2 - label_width - 2 ))
  _ui_display_width "$value"
  value_width=$REPLY
  if (( value_width <= room || room < 1 )); then
    _ui_color "$value_role"
    print -nr -- "$value"
    _ui_reset
    print ''
    return 0
  fi

  if (( room >= 20 )); then
    continuation=$room
    printf -v indent '%*s' $(( label_width + 2 )) ''
  else
    continuation=$(( columns - 4 ))
    indent='  '
  fi
  _ui_wrap_reply "$room" "$continuation" "$value"
  _ui_color_reply "$value_role"
  value_color=$REPLY
  _ui_reset_reply
  reset=$REPLY
  print -r -- "${value_color}${reply[1]}${reset}"
  for (( index = 2; index <= ${#reply}; index++ )); do
    print -r -- "${prefix}${indent}${value_color}${reply[index]}${reset}"
  done
}

_ui_visible_count() {
  emulate -L zsh

  integer requested=$1
  integer total=$2
  integer reserve=${3:-6}
  integer height=$(_ui_term_height)
  integer available=$(( height - reserve ))

  (( available < 1 )) && available=1
  (( requested > total )) && requested=$total
  (( requested > available )) && requested=$available
  (( requested < 0 )) && requested=0

  print -r -- "$requested"
}

# Closest candidates to a mistyped word, as array `reply`: edit distance of at
# most 2 (and below the word's length), nearest first, then candidate order.
# Pure Zsh with no external processes. Usage: _ui_close_matches <word> <candidate...>
_ui_close_matches() {
  emulate -L zsh

  local word=${(L)1} candidate target
  shift
  local -i lw=${#word} lc i j d cost
  local -a prev curr bucket0 bucket1 bucket2
  typeset -ga reply
  reply=()
  (( lw >= 2 )) || return 1

  for candidate in "$@"; do
    target=${(L)candidate}
    lc=${#target}
    (( lc - lw > 2 || lw - lc > 2 )) && continue
    prev=( {0..$lc} )
    for (( i = 1; i <= lw; i++ )); do
      curr=( $i )
      for (( j = 1; j <= lc; j++ )); do
        [[ ${word[i]} == "${target[j]}" ]] && cost=0 || cost=1
        d=$(( prev[j] + cost ))
        (( prev[j+1] + 1 < d )) && d=$(( prev[j+1] + 1 ))
        (( curr[j] + 1 < d )) && d=$(( curr[j] + 1 ))
        curr+=( $d )
      done
      prev=( "${curr[@]}" )
    done
    d=${prev[-1]}
    (( d < lw )) || continue
    case $d in
      0) bucket0+=("$candidate") ;;
      1) bucket1+=("$candidate") ;;
      2) bucket2+=("$candidate") ;;
    esac
  done

  reply=( "${bucket0[@]}" "${bucket1[@]}" "${bucket2[@]}" )
  (( ${#reply[@]} > 0 ))
}

# Short usage error on stderr, status 1: the message, a suggestion when a
# candidate is close to the mistyped word, the one-line usage, and a pointer to
# the full help. Usage: _ui_usage_error <command> <usage> <message> [word candidate...]
_ui_usage_error() {
  emulate -L zsh

  local command_name=$1 usage=$2 message=$3 word=${4-}
  shift $(( $# < 4 ? $# : 4 ))

  print -u2 -r -- "${command_name}: ${message}"
  if [[ -n $word ]] && _ui_close_matches "$word" "$@"; then
    print -u2 -r -- "Did you mean: ${reply[1]}?"
  fi
  print -u2 -r -- "Usage: ${usage}"
  print -u2 -r -- "Run '${command_name} --help' for the full reference."
  return 1
}
