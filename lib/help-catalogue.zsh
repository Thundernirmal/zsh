# Lazily loaded command palette and live availability checks.
source "${${(%):-%N}:A:h}/command-registry.zsh"

_zsh_help_entry_exists() {
  emulate -L zsh

  local id=$1

  case ${_ZSH_HELP_KIND[$id]-} in
    function)
      [[ -n ${functions[$id]-} ]]
      ;;
    alias)
      [[ -n ${aliases[$id]-} || -n ${galiases[$id]-} ]]
      ;;
    action)
      [[ -n ${functions[${_ZSH_HELP_EXAMPLE[$id]%% *}]-} ]]
      ;;
    *)
      return 1
      ;;
  esac
}

_zsh_help_fzf_is_ready_cached() {
  (( $+functions[_fzf_is_ready_cached] )) || return 1
  # The three fzf-dependent records share a path lookup during one search.
  # A later invocation must see PATH and integration changes immediately.
  if (( ! ${+_help_fzf_status} )); then
    _fzf_is_ready_cached
    return
  fi
  if (( _help_fzf_status < 0 )); then
    _fzf_is_ready_cached && _help_fzf_status=0 || _help_fzf_status=1
  fi
  return $_help_fzf_status
}

_zsh_help_is_available() {
  emulate -L zsh

  local id=$1

  _zsh_help_entry_exists "$id" || return 1

  case ${_ZSH_HELP_CHECK[$id]-none} in
    none)
      return 0
      ;;
    zoxide)
      command -v zoxide >/dev/null 2>&1
      ;;
    zoxide-fzf)
      command -v zoxide >/dev/null 2>&1 && _zsh_help_fzf_is_ready_cached
      ;;
    peek)
      command -v bat >/dev/null 2>&1 || command -v batcat >/dev/null 2>&1 || command -v sed >/dev/null 2>&1
      ;;
    disk)
      command -v find >/dev/null 2>&1 && command -v du >/dev/null 2>&1
      ;;
    file-search)
      command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1 || command -v find >/dev/null 2>&1
      ;;
    text-search)
      command -v rg >/dev/null 2>&1 || command -v grep >/dev/null 2>&1
      ;;
    git)
      command -v git >/dev/null 2>&1
      ;;
    git-fzf)
      command -v git >/dev/null 2>&1 && _zsh_help_fzf_is_ready_cached
      ;;
    curl)
      command -v curl >/dev/null 2>&1
      ;;
    process-fzf)
      command -v ps >/dev/null 2>&1 && _zsh_help_fzf_is_ready_cached
      ;;
    fan-profile)
      [[ -r /sys/firmware/acpi/platform_profile || -r /sys/devices/platform/asus-nb-wmi/fan_boost_mode ]]
      ;;
    ss)
      command -v ss >/dev/null 2>&1
      ;;
    secret-health)
      command -v secret-tool >/dev/null 2>&1 && command -v gdbus >/dev/null 2>&1
      ;;
    secret-tool)
      command -v secret-tool >/dev/null 2>&1
      ;;
    package-manager)
      command -v paru >/dev/null 2>&1 ||
        command -v pacman >/dev/null 2>&1 ||
        command -v apt >/dev/null 2>&1 ||
        command -v dnf >/dev/null 2>&1 ||
        command -v brew >/dev/null 2>&1 ||
        command -v flatpak >/dev/null 2>&1 ||
        { command -v nix >/dev/null 2>&1 && [[ -n ${functions[npkg]-} ]]; } ||
        command -v npm >/dev/null 2>&1
      ;;
    nix)
      command -v nix >/dev/null 2>&1
      ;;
    grep|less|wc|head|tail)
      command -v "${_ZSH_HELP_CHECK[$id]}" >/dev/null 2>&1
      ;;
    *)
      return 1
      ;;
  esac
}

# Why a command is unavailable, as REPLY. Global aliases are opt-in, so their
# reason is the setting rather than the (unrelated) tool they pipe into.
_zsh_help_unavailable_reason() {
  emulate -L zsh

  local id=$1

  if [[ ${_ZSH_HELP_KIND[$id]-} == alias && ${_ZSH_HELP_USAGE[$id]-} == '<command> '* ]] &&
    ! _zsh_help_entry_exists "$id"; then
    REPLY='disabled; export ZSH_GLOBAL_ALIASES=1 before startup'
  else
    REPLY="needs ${_ZSH_HELP_DEPS[$id]}"
  fi
}

_zsh_help_availability_label() {
  emulate -L zsh

  local id=$1

  if _zsh_help_is_available "$id"; then
    if [[ ${_ZSH_HELP_DEPS[$id]} == none ]]; then
      REPLY=available
    else
      REPLY="available (uses ${_ZSH_HELP_DEPS[$id]})"
    fi
  else
    _zsh_help_unavailable_reason "$id"
    REPLY="unavailable ($REPLY)"
  fi
}

# True when $2 occurs in $1 at the start of a word: at the beginning of the text
# or right after a character that is not a letter or digit. Both are lower-case.
_zsh_help_word_start_match() {
  [[ $1 == "$2"* || $1 == *[^[:alnum:]]"$2"* ]]
}

# A query matches anywhere inside a command name, but only at the start of a
# word in the category, summary, and usage text (never the example), so "port"
# finds ports but not "supported" or "export". Results are ranked: exact name,
# name prefix, name substring, then the rest in registry order.
_zsh_help_matches() {
  emulate -L zsh

  local query=${1-}
  local include_all=${2:-0}
  local id lid needle=${(L)query}
  local -a exact prefix inname other
  typeset -ga reply
  reply=()

  for id in "${_ZSH_HELP_ORDER[@]}"; do
    if [[ -z $needle ]]; then
      other+=("$id")
      continue
    fi

    lid=${(L)id}
    if [[ $lid == "$needle" ]]; then
      exact+=("$id")
    elif [[ $lid == "$needle"* ]]; then
      prefix+=("$id")
    elif [[ $lid == *"$needle"* ]]; then
      inname+=("$id")
    elif _zsh_help_word_start_match "${(L)_ZSH_HELP_CATEGORY[$id]}" "$needle" ||
      _zsh_help_word_start_match "${(L)_ZSH_HELP_SUMMARY[$id]}" "$needle" ||
      _zsh_help_word_start_match "${(L)_ZSH_HELP_USAGE[$id]}" "$needle"; then
      other+=("$id")
    fi
  done

  # Match cheap text fields before probing tools. REPLY counts all hits,
  # including unavailable entries, so plain listings need only one scan.
  local -a ranked=( "${exact[@]}" "${prefix[@]}" "${inname[@]}" "${other[@]}" )
  if (( include_all )); then
    reply=( "${ranked[@]}" )
  else
    for id in "${ranked[@]}"; do
      _zsh_help_is_available "$id" && reply+=("$id")
    done
  fi
  REPLY=${#ranked}
}

_zsh_help_render_detail() {
  emulate -L zsh

  local id=$1

  _zsh_help_availability_label "$id"
  print -r -- "$id: ${_ZSH_HELP_SUMMARY[$id]}"
  print -r -- "Usage:   ${_ZSH_HELP_USAGE[$id]}"
  print -r -- "Example: ${_ZSH_HELP_EXAMPLE[$id]}"
  print -r -- "Status:  $REPLY"
}

_zsh_help_render_list() {
  emulate -L zsh

  local id summary include_all=$1
  shift

  printf '%-14s %-12s %s\n' 'Command' 'Category' 'Description'
  printf '%-14s %-12s %s\n' '-------' '--------' '-----------'
  for id in "$@"; do
    summary=${_ZSH_HELP_SUMMARY[$id]}
    if (( include_all )) && ! _zsh_help_is_available "$id"; then
      _zsh_help_unavailable_reason "$id"
      summary+=" [$REPLY]"
    fi
    printf '%-14s %-12s %s\n' "$id" "${_ZSH_HELP_CATEGORY[$id]}" "$summary"
  done
}

_zsh_help_can_palette() {
  emulate -L zsh

  [[ -t 0 && -t 1 ]] || return 1
  [[ -n ${TERM:-} && ${TERM} != dumb ]] || return 1
  (( $+functions[_fzf_is_ready] )) || return 1
  _fzf_is_ready
}

_zsh_help_palette() {
  emulate -L zsh

  local query=${1-}
  local include_all=${2:-0}
  local id selection example
  local -a ids rows fzf_args context_args preview_args

  if (( ! $+functions[_fzf_require_ready] )); then
    print -u2 -r -- 'zsh config: fzf 0.68.0 or newer is required (found: configuration guard unavailable). Upgrade fzf and restart the shell.'
    return 1
  fi
  _fzf_require_ready || return 1
  # Validation can make a newly installed fzf available after the initial
  # text search. Use that result when rebuilding the browsable catalogue.
  local -i _help_fzf_status=0

  # Seed the picker's query but keep the whole eligible catalogue browsable:
  # clearing the query must broaden results instead of trapping the user in
  # the CLI-filtered subset. Plain-text search stays deterministically filtered.
  _zsh_help_matches "" "$include_all"
  ids=( "${reply[@]}" )
  (( ${#ids[@]} > 0 )) || return 1

  # One space-padded visible field keeps every column aligned (ZSH-088);
  # fzf's 8-column tab stops misplaced ids and categories of 8+ cells. The
  # hidden fields keep their positions: usage {4}, example {5}, status {6}.
  integer id_width=0 category_width=0
  local visible id_cell category_cell needle=${(L)query}
  for id in "${ids[@]}"; do
    _ui_display_width "$id"
    (( REPLY > id_width )) && id_width=$REPLY
    _ui_display_width "${_ZSH_HELP_CATEGORY[$id]}"
    (( REPLY > category_width )) && category_width=$REPLY
  done
  for id in "${ids[@]}"; do
    _ui_pad_reply left "$id_width" "$id"
    id_cell=$REPLY
    _ui_pad_reply left "$category_width" "${_ZSH_HELP_CATEGORY[$id]}"
    category_cell=$REPLY
    visible="${id_cell}  ${category_cell}  ${_ZSH_HELP_SUMMARY[$id]}"
    # fzf searches the visible field only. Show the matching syntax when
    # the seed occurs solely in usage, keeping examples out of the search.
    if [[ -n $needle && ${(L)visible} != *"$needle"* ]] &&
      _zsh_help_word_start_match "${(L)_ZSH_HELP_USAGE[$id]}" "$needle"; then
      visible="${id_cell}  ${category_cell}  ${_ZSH_HELP_USAGE[$id]}"
    fi
    _zsh_help_availability_label "$id"
    rows+=("${visible}"$'\t'"${id}"$'\t'"${_ZSH_HELP_SUMMARY[$id]}"$'\t'"${_ZSH_HELP_USAGE[$id]}"$'\t'"${_ZSH_HELP_EXAMPLE[$id]}"$'\t'"$REPLY")
  done

  _fzf_picker_context_args Commands 'Type to filter commands' 'Enter edit example  Ctrl-P preview  Ctrl-/ wrap  Esc close'
  context_args=( "${reply[@]}" )
  _fzf_picker_preview_args Usage
  preview_args=( "${reply[@]}" )
  fzf_args=(
    "${context_args[@]}"
    "${preview_args[@]}"
    --delimiter=$'\t'
    --with-nth=1
    --no-multi
    --accept-nth=5
    --wrap=word
    --preview='printf "Usage:   %s\nExample: %s\nStatus:  %s\n" {4} {5} {6}'
  )
  [[ -n $query ]] && fzf_args+=(--ignore-case --query="$query")

  selection=$(command fzf "${fzf_args[@]}" <<< "${(F)rows}") || {
    local rc=$?
    case $rc in 1|130) return 0 ;; *) return $rc ;; esac
  }
  [[ -n $selection ]] || return 0

  example=$selection
  [[ -n $example ]] || return 0

  print -rz -- "$example"
}

# Up to five suggestions: names within a small edit distance of the query,
# then names sharing its first two letters.
_zsh_help_close_matches() {
  emulate -L zsh

  local query=${(L)1}
  local include_all=${2:-0}
  local prefix id
  local -a pool
  typeset -ga reply
  reply=()

  [[ -n $query ]] || return 0

  for id in "${_ZSH_HELP_ORDER[@]}"; do
    (( include_all )) || _zsh_help_is_available "$id" || continue
    pool+=("$id")
  done

  _ui_close_matches "$query" "${pool[@]}"

  prefix=${query[1,2]}
  for id in "${pool[@]}"; do
    (( ${#reply[@]} >= 5 )) && break
    [[ ${(L)id} == "$prefix"* ]] || continue
    (( ${reply[(Ie)$id]} )) && continue
    reply+=("$id")
  done
  (( ${#reply[@]} > 5 )) && reply[6,-1]=()
}

_zsh_help_usage() {
  print 'Usage: zhelp [--all] [--plain] [query]'
  print 'Find a command and put its example on the command line.'
  print ''
  print 'Options:'
  print '  --all       Include the commands that are not available on this machine'
  print '  --plain     Print plain text and do not open the picker'
  print '  -h, --help  Show this help text'
}

zhelp() {
  emulate -L zsh

  local include_all=0 force_plain=0 query=''
  local -a query_parts matches close
  local -i hidden_count=0 _help_fzf_status=-1

  while (( $# > 0 )); do
    case $1 in
      --all)
        include_all=1
        ;;
      --plain)
        force_plain=1
        ;;
      -h|--help)
        _zsh_help_usage
        return 0
        ;;
      --)
        shift
        query_parts+=("$@")
        break
        ;;
      -)
        # The alias for cd -, which completion offers as a command name.
        query_parts+=("$1")
        ;;
      -*)
        _ui_usage_error zhelp 'zhelp [--all] [--plain] [query]' "unknown option: $1" "$1" --all --plain --help
        return 1
        ;;
      *)
        query_parts+=("$1")
        ;;
    esac
    shift
  done

  query="${(j: :)query_parts}"
  local retry="${(q)query}"
  [[ $query == -* ]] && retry="-- $retry"

  if [[ -n $query && -n ${_ZSH_HELP_CATEGORY[$query]-} ]]; then
    if (( ! include_all )) && ! _zsh_help_is_available "$query"; then
      _zsh_help_unavailable_reason "$query"
      print -u2 -- "zhelp: command is unavailable: $query ($REPLY)"
      print -u2 -r -- "Run 'zhelp --all $retry' to see its help."
      return 1
    fi
    _zsh_help_render_detail "$query"
    return 0
  fi

  _zsh_help_matches "$query" "$include_all"
  matches=( "${reply[@]}" )
  hidden_count=$(( REPLY - ${#matches} ))
  if (( ${#matches[@]} == 0 )); then
    if (( ! include_all )); then
      _zsh_help_matches "$query" 1
      if (( ${#reply[@]} > 0 )); then
        print -u2 -- "zhelp: no available commands matched: $query"
        print -u2 -- "${#reply[@]} unavailable command(s) match: ${(j:, :)${(@)reply[1,5]}}"
        print -u2 -r -- "Run 'zhelp --all $retry' to see the requirements."
        return 1
      fi
    fi
    print -u2 -- "zhelp: no commands matched: $query"
    _zsh_help_close_matches "$query" "$include_all"
    close=( "${reply[@]}" )
    (( ${#close[@]} > 0 )) && print -u2 -- "Close matches: ${(j:, :)close}"
    return 1
  fi

  if (( ! force_plain )) && _zsh_help_can_palette; then
    _zsh_help_palette "$query" "$include_all"
    return $?
  fi

  _zsh_help_render_list "$include_all" "${matches[@]}"
  if (( hidden_count > 0 )); then
    print -r -- "$hidden_count unavailable command(s) hidden; run 'zhelp --all${query:+ $retry}' to see the requirements."
  fi
}
