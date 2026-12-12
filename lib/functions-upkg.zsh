# Trusted lazy upkg implementations; loaded by functions-catalogue.zsh.

# Unified package check, update, and cleanup wrapper across supported managers.
_upkg_usage() {
  if ! _ui_plain_mode; then
    _ui_title_line 'Unified Package Updates' 'upkg help' accent '󰏖' '*'
    _ui_section_break
    _ui_panel_kv 'Usage' 'upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-run] [--parallel]' muted text
    _ui_section_break
    _ui_panel_kv 'outdated / check / list' 'Show outdated packages across detected managers' accent text
    _ui_panel_kv 'search <query>' 'Search package names across detected managers' accent text
    _ui_panel_kv 'upgrade / up / update' 'Run upgrades across selected managers' accent text
    _ui_panel_kv 'plan' 'Inventory available updates without resolving transactions' accent text
    _ui_panel_kv 'clean' 'Remove unused packages and manager-owned caches' accent text
    _ui_panel_kv 'managers' 'Show detected managers and alternates' accent text
    _ui_panel_kv 'help' 'Show this help text' accent text
    _ui_section_break
    _ui_panel_kv '--only <list>' 'Include comma-separated manager IDs' muted text
    _ui_panel_kv '--skip <list>' 'Exclude comma-separated manager IDs' muted text
    _ui_panel_kv '--sudo' 'Authorize privileged upgrade and cleanup backends' muted text
    _ui_panel_kv '--dry-run' 'Inventory updates or preview cleanup without changing packages' muted text
    _ui_panel_kv '--parallel' 'Run outdated, plan, and search queries at the same time' muted text
    _ui_section_break
    _ui_panel_kv 'Timing' 'Summaries show elapsed time per manager and in total' muted text
    _ui_panel_kv 'Managers' 'apt, dnf, pacman, paru, brew, flatpak, nix, npm' muted text
    _ui_panel_kv 'Preview' 'upkg plan --only brew,npm' muted text
    _ui_panel_kv 'Upgrade' 'upkg upgrade --sudo --only apt' muted text
    _ui_panel_kv 'Cleanup preview' 'upkg clean --dry-run --only brew,npm' muted text
    return 0
  fi

  print 'Usage: upkg [command] [args] [--only <list>] [--skip <list>] [--sudo] [--dry-run] [--parallel]'
  print ''
  print 'Commands:'
  print '  outdated            Show outdated packages across detected managers'
  print '  check               Alias for outdated'
  print '  list                Alias for outdated'
  print '  search <query>      Search package names across detected managers'
  print '  upgrade             Run upgrades across selected managers'
  print '  up                  Alias for upgrade'
  print '  update              Alias for upgrade'
  print '  plan                Inventory available updates without resolving transactions'
  print '  clean               Remove unused packages and manager-owned caches'
  print '  managers            Show detected managers and alternates'
  print '  help                Show this help text'
  print ''
  print 'Flags:'
  print '  --only <list>       Comma-separated manager IDs to include'
  print '  --skip <list>       Comma-separated manager IDs to exclude'
  print '  --sudo              Authorize privileged upgrade and cleanup backends'
  print '  --dry-run           Inventory updates or preview cleanup without changing packages'
  print '  --parallel          Run outdated, plan, and search queries at the same time'
  print ''
  print 'Supported manager IDs:'
  print '  apt, dnf, pacman, paru, brew, flatpak, nix, npm'
  print ''
  print 'Examples:'
  print '  upkg                                  # check for outdated packages'
  print '  upkg search ripgrep                  # compare package search matches'
  print '  upkg --only brew,npm                 # check selected managers'
  print '  upkg plan                            # inventory updates'
  print '  upkg upgrade --dry-run --only npm    # preview selected upgrades'
  print '  upkg upgrade --sudo --only apt       # run a privileged backend'
  print '  upkg clean --dry-run --only brew,npm # preview manager-owned cleanup'
  print '  upkg clean --sudo --only apt         # remove unused APT data'
  print '  upkg managers --only npm,flatpak     # inspect selected order'
  print ''
  print 'Notes:'
  print '  - upkg with no command defaults to outdated'
  print '  - search prints one compact table with a manager column'
  print '  - plan and upgrade --dry-run inventory updates without installing packages'
  print '  - queries and previews may contact the network and write caches'
  print '  - clean mutates manager state; clean --dry-run previews without removing packages or caches'
  print '  - summaries show elapsed time per manager and in total, including prompt waits'
  print '  - upgrades never inject sudo automatically'
  print '  - paru upgrades require explicit --sudo opt-in but still run unprefixed'
  print '  - brew upgrades run unprefixed and stay in Homebrew user space'
  print '  - npm upgrades stay user-space only; upkg will not recommend sudo npm'
}

_upkg_search_usage() {
  if ! _ui_plain_mode; then
    _ui_title_line 'Package Search' 'usage' accent '󰍉' '*'
    _ui_section_break
    _ui_panel_kv 'Usage' 'upkg search <query> [--only <list>] [--skip <list>]' muted text
    _ui_panel_kv 'Example' 'upkg search ripgrep --only npm,flatpak' muted text
    return 0
  fi

  print 'Usage: upkg search <query> [--only <list>] [--skip <list>]'
  print 'Example: upkg search ripgrep --only npm,flatpak'
}

source "$_ZSH_FUNCTIONS_MODULE_DIR/lib/upkg-registry.zsh"

typeset -ga _UPKG_COMMAND_NAMES=(
  outdated check list search upgrade up update plan clean managers help
)

# Short usage error for upkg: _upkg_usage_error <message> [word candidate...]
_upkg_usage_error() {
  _ui_usage_error upkg 'upkg [command] [args] [flags]' "$1" "${2-}" "${@:3}"
}

_upkg_parse_manager_list() {
  emulate -L zsh

  local raw=$1
  local item
  local -a parsed detected

  [ -n "$raw" ] || return 0

  for item in "${(@s:,:)raw}"; do
    item=${item//[[:space:]]/}

    if [ -z "$item" ]; then
      print -u2 -- "upkg: empty manager id in list: $raw"
      return 1
    fi

    if (( ${_ZSH_UPKG_MANAGERS[(Ie)$item]} )); then
      parsed+=("$item")
    else
      print -u2 -- "upkg: unsupported manager id: $item"
      print -u2 -- "Supported manager IDs: ${(j:, :)_ZSH_UPKG_MANAGERS}"
      detected=( "${_UPKG_ACTIVE_MANAGERS[@]}" "${_UPKG_ALTERNATE_MANAGERS[@]}" )
      if (( ${#detected[@]} > 0 )); then
        print -u2 -- "Detected managers: ${(j:, :)detected}"
      else
        print -u2 -- 'Detected managers: none'
      fi
      return 1
    fi
  done

  print -l -- "${parsed[@]}"
}

_upkg_detect_managers() {
  emulate -L zsh

  local entry
  local -a reply
  typeset -g -a _UPKG_ACTIVE_MANAGERS _UPKG_ALTERNATE_MANAGERS
  _UPKG_ACTIVE_MANAGERS=()
  _UPKG_ALTERNATE_MANAGERS=()

  _zsh_upkg_detect_reply
  for entry in "${reply[@]}"; do
    if [[ ${entry#*:} == active ]]; then
      _UPKG_ACTIVE_MANAGERS+=( "${entry%%:*}" )
    else
      _UPKG_ALTERNATE_MANAGERS+=( "${entry%%:*}" )
    fi
  done
}

_upkg_apply_filters() {
  emulate -L zsh

  local only_raw=$1
  local skip_raw=$2
  local parsed manager
  local -a only_list skip_list candidate_pool selected filtered unavailable skipped
  local -A available seen skipped_map

  typeset -g -a _UPKG_SELECTED_MANAGERS _UPKG_SKIPPED_MANAGERS
  typeset -g _UPKG_ONLY_FILTER_HINT _UPKG_SKIP_FILTER_HINT
  _UPKG_SELECTED_MANAGERS=()
  _UPKG_SKIPPED_MANAGERS=()
  _UPKG_ONLY_FILTER_HINT=''
  _UPKG_SKIP_FILTER_HINT=''

  candidate_pool=( "${_UPKG_ACTIVE_MANAGERS[@]}" "${_UPKG_ALTERNATE_MANAGERS[@]}" )
  for manager in "${candidate_pool[@]}"; do
    available[$manager]=1
  done

  if [ -n "$only_raw" ]; then
    parsed=$(_upkg_parse_manager_list "$only_raw") || return 1
    only_list=( ${(f)parsed} )

    for manager in "${only_list[@]}"; do
      if [ -z "${available[$manager]}" ]; then
        unavailable+=("$manager")
        continue
      fi

      if [ -z "${seen[$manager]}" ]; then
        selected+=("$manager")
        seen[$manager]=1
      fi
    done

    if (( ${#unavailable[@]} > 0 )); then
      print -u2 -- "upkg: selected managers are not available: ${(j:, :)unavailable}"
      if (( ${#candidate_pool[@]} > 0 )); then
        print -u2 -- "Detected managers: ${(j:, :)candidate_pool}"
      fi
      print -u2 -- 'Run: upkg managers'
      return 1
    fi

    _UPKG_ONLY_FILTER_HINT="${(j:,:)selected}"
  else
    selected=( "${_UPKG_ACTIVE_MANAGERS[@]}" )
  fi

  if [ -n "$skip_raw" ]; then
    parsed=$(_upkg_parse_manager_list "$skip_raw") || return 1
    skip_list=( ${(f)parsed} )
    _UPKG_SKIP_FILTER_HINT="${(j:,:)skip_list}"

    for manager in "${skip_list[@]}"; do
      skipped_map[$manager]=1
    done

    filtered=()
    for manager in "${selected[@]}"; do
      if [ -n "${skipped_map[$manager]}" ]; then
        skipped+=("$manager")
      else
        filtered+=("$manager")
      fi
    done
    selected=( "${filtered[@]}" )
  fi

  _UPKG_SELECTED_MANAGERS=( "${selected[@]}" )
  _UPKG_SKIPPED_MANAGERS=( "${skipped[@]}" )
}

_upkg_manager_title() {
  case $1 in
    apt) print 'APT' ;;
    dnf) print 'DNF' ;;
    pacman) print 'Pacman' ;;
    paru) print 'Paru' ;;
    brew) print 'Homebrew' ;;
    flatpak) print 'Flatpak' ;;
    nix) print 'Nix (npkg)' ;;
    npm) print 'npm' ;;
    *) print -r -- "$1" ;;
  esac
}

_upkg_print_section() {
  emulate -L zsh

  local manager=$1
  local title=$(_upkg_manager_title "$manager")
  local width fill='─' lead='─ ' REPLY

  print ''
  if [ -n "${_UPKG_THEME_MODE:-}" ] && ! _ui_plain_mode; then
    _ui_term_width_reply
    width=$(( REPLY - 2 ))
    (( width < 32 )) && width=32
    if _ui_ascii_mode; then
      fill='-'
      lead='- '
    fi

    _ui_color border
    print -nr -- "$lead"
    _ui_repeat "$width" "$fill"
    _ui_reset
    print ''

    print -nr -- '  '
    _ui_color accent
    _ui_manager_icon "$manager"
    _ui_reset
    print -nr -- ' '
    _ui_color text
    print -r -- "$title"
    _ui_reset
  else
    print "==> $title"
  fi
}

_upkg_set_last_result() {
  typeset -g _UPKG_LAST_STATE=$1
  typeset -g _UPKG_LAST_DETAIL=$2
}

_upkg_record_summary() {
  emulate -L zsh

  local manager=$1
  local state=$2
  local detail=$3

  _UPKG_SUMMARY_ORDER+=("$manager")
  _UPKG_SUMMARY_STATE[$manager]=$state
  _UPKG_SUMMARY_DETAIL[$manager]=$detail
}

_upkg_summary_managers_by_state() {
  emulate -L zsh

  local wanted_state=$1
  local manager
  local -a matching=()

  for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
    [ "${_UPKG_SUMMARY_STATE[$manager]}" = "$wanted_state" ] && matching+=("$manager")
  done

  print -r -- "${(j:, :)matching}"
}

# Elapsed timing reads and writes upkg's invocation-local _UPKG_TIMING_* and
# _UPKG_ELAPSED state through dynamic scope. The dispatch loop appends raw
# EPOCHREALTIME samples inline, so a manager costs two array appends; the
# finish step ignores them when the clock is unavailable and otherwise
# validates them once. Helpers never fail the action and leave unavailable
# values empty instead of zero.
# Runs inside upkg's emulated scope.
_upkg_timing_clock_ready() {
  # Respect a loaded module whose clock feature the caller disabled.
  if ! zmodload -e zsh/datetime; then
    zmodload zsh/datetime 2>/dev/null || return 1
  fi
  # A caller-created or shadowing EPOCHREALTIME is not a working clock.
  [[ ${(t)EPOCHREALTIME} == *special* ]]
}

_upkg_timing_start() {
  _UPKG_TIMING_ENABLED=1
  _UPKG_TIMING_LABEL=$1
  if _upkg_timing_clock_ready; then
    _UPKG_TIMING_CLOCK=1
    _UPKG_TIMING_TOTAL_START=$EPOCHREALTIME
  else
    _UPKG_TIMING_NOTE='Timing unavailable: the zsh/datetime clock could not be enabled.'
  fi
  return 0
}

# Validate the samples in order: total start, each attempted manager's start
# and end, then the total end, into one duration per attempted manager. An
# invalid sample makes only its own duration unavailable; a backward sample
# makes that duration, every later one, and the total unavailable while
# earlier durations stay valid. The common all-valid case takes a fast path.
# Runs only inside upkg's emulated scope, so it skips emulate -L.
_upkg_timing_finish() {
  # Nine decimals match the clock's nanoseconds, so rounding happens only
  # when a duration is formatted.
  local -F 9 elapsed
  local -a samples invalid
  integer i

  # One duration slot per attempted manager; empty slots are unavailable.
  _UPKG_ELAPSED=( "${(@)_UPKG_TIMING_MARKS[1,${#_UPKG_TIMING_MARKS} / 2]//*/}" )
  (( _UPKG_TIMING_CLOCK )) || return 0
  if (( _UPKG_TIMING_PARALLEL )); then
    # Overlapping managers have no shared order, so each pair stands alone.
    local started ended
    for (( i = 1; i <= ${#_UPKG_ELAPSED}; i++ )); do
      started=${_UPKG_TIMING_MARKS[2 * i - 1]}
      ended=${_UPKG_TIMING_MARKS[2 * i]}
      [[ $started == <->(|.<->) && $ended == <->(|.<->) ]] || continue
      (( ended >= started )) || continue
      (( elapsed = ended - started ))
      _UPKG_ELAPSED[i]=$elapsed
    done
    ended=$EPOCHREALTIME
    (( elapsed = ended - _UPKG_TIMING_TOTAL_START ))
    (( elapsed >= 0 )) && _UPKG_TIMING_TOTAL=$elapsed
    return 0
  fi
  samples=( "$_UPKG_TIMING_TOTAL_START" "${_UPKG_TIMING_MARKS[@]}" "$EPOCHREALTIME" )

  # Quoted (@) keeps an empty sample, which counts as invalid. More than 12
  # integer digits is invalid too, which keeps arithmetic from overflowing.
  invalid=( "${(@)samples:#<->(|.<->)}" "${(@M)samples:#[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]*}" )
  if (( ! ${#invalid} )); then
    # Each manager's start must follow the previous sample and its end must
    # follow its start; anything else takes the slow path below.
    for (( i = 1; i <= ${#_UPKG_ELAPSED}; i++ )); do
      (( samples[2 * i] >= samples[2 * i - 1] && (elapsed = samples[2 * i + 1] - samples[2 * i]) >= 0 )) || break
      _UPKG_ELAPSED[i]=$elapsed
    done
    if (( i > ${#_UPKG_ELAPSED} && samples[-1] >= samples[-2] )); then
      (( elapsed = samples[-1] - samples[1] ))
      _UPKG_TIMING_TOTAL=$elapsed
      return 0
    fi
    _UPKG_ELAPSED=( "${(@)_UPKG_ELAPSED//*/}" )
  fi

  local sample last=''
  integer manager_index valid total_valid=1 manager_valid backward=0
  for (( i = 1; i <= ${#samples}; i++ )); do
    sample=${samples[i]}
    valid=1
    if [[ $sample != <->(|.<->) || ${#${sample%%.*}} -gt 12 ]]; then
      valid=0
      [[ -n $_UPKG_TIMING_NOTE ]] || _UPKG_TIMING_NOTE='Timing unavailable: invalid clock sample.'
    elif [[ -n $last ]] && (( sample < last )); then
      backward=1
      _UPKG_TIMING_NOTE='Timing unavailable: clock moved backward.'
      break
    else
      last=$sample
    fi
    if (( i == 1 || i == ${#samples} )); then
      (( valid )) || total_valid=0
    elif (( i % 2 == 0 )); then
      manager_valid=$valid
    elif (( manager_valid && valid )); then
      (( manager_index = (i - 1) / 2 ))
      (( elapsed = sample - samples[i - 1] ))
      _UPKG_ELAPSED[manager_index]=$elapsed
    fi
  done
  (( backward || ! total_valid )) && return 0
  (( elapsed = samples[-1] - samples[1] ))
  _UPKG_TIMING_TOTAL=$elapsed
  return 0
}

# Format each argument in seconds as 2.4s, 1m 02.4s, or 1h 02m 03.4s into
# reply, with REPLY holding the last result; status 1 means a value was
# unavailable. Integer tenths keep rounding carry and output independent of
# the numeric locale. Formatting every row in one call keeps rendering cheap.
_upkg_format_elapsed() {
  local value
  local -i tenths hours minutes seconds unavailable=0

  reply=()
  for value; do
    if [[ $value != <->(|.<->) || ${#${value%%.*}} -gt 12 ]]; then
      reply+=( unavailable )
      unavailable=1
      continue
    fi
    if (( value < 0.1 )); then
      reply+=( '<0.1s' )
      continue
    fi
    (( tenths = value * 10 + 0.5, hours = tenths / 36000, tenths %= 36000,
       minutes = tenths / 600, tenths %= 600, seconds = tenths / 10, tenths %= 10 ))
    if (( hours > 0 )); then
      printf -v value '%dh %02dm %02d.%ds' "$hours" "$minutes" "$seconds" "$tenths"
    elif (( minutes > 0 )); then
      printf -v value '%dm %02d.%ds' "$minutes" "$seconds" "$tenths"
    else
      printf -v value '%d.%ds' "$seconds" "$tenths"
    fi
    reply+=( "$value" )
  done
  REPLY=${reply[-1]-unavailable}
  return unavailable
}

# Set reply to each summary row's timing text in summary order. Attempted
# managers precede filtered ones there, so durations line up by position.
_upkg_timing_texts() {
  _upkg_format_elapsed "${_UPKG_ELAPSED[@]}"
  reply=( "${(@)reply/#/elapsed }" "${(@)_UPKG_SUMMARY_ORDER[${#reply} + 1,-1]/*/not run}" )
}

# Width for wrapping timing suffixes; pipes and files never wrap. Reads the
# shell's COLUMNS in-process, without a subshell or tput, falling back to the
# UI helpers' 80-column default when it is unset or invalid.
_upkg_timing_wrap_width() {
  REPLY=0
  [[ -t 1 ]] || return 0
  REPLY=${COLUMNS-}
  [[ $REPLY == <1-> ]] || REPLY=80
}

# Print a plain "row | timing" line, moving the timing to an indented
# continuation line when the row would overflow the terminal width.
_upkg_print_timed_line() {
  emulate -L zsh

  local line=$1 wrap_width=$2

  _ui_display_width "$line"
  if (( REPLY > wrap_width )); then
    print -r -- "${line% | *}"
    print -r -- "    ${line##* | }"
  else
    print -r -- "$line"
  fi
}

# Finish a rich row whose visible width is used_width with its timing suffix.
_upkg_print_timing_suffix_rich() {
  local timing=$1 used_width=$2 wrap_width=$3 lead=' | '

  _ui_display_width " | $timing"
  if (( wrap_width > 0 && used_width + REPLY > wrap_width )); then
    print ''
    lead='    '
  fi
  _ui_color muted
  if [[ $timing == 'elapsed '* ]]; then
    print -nr -- "${lead}elapsed "
    _ui_color text
    print -nr -- "${timing#elapsed }"
  else
    print -nr -- "$lead$timing"
  fi
  _ui_reset
}

# Called from the emulated summary renderers.
_upkg_print_timing_total() {
  local duration qualifier=''

  _upkg_format_elapsed "$_UPKG_TIMING_TOTAL" && (( ${_UPKG_INTERRUPTED_STATUS:-0} )) && qualifier=' so far'
  duration=$REPLY

  if (( $1 )); then
    if [[ -n $_UPKG_TIMING_NOTE ]]; then
      _ui_color muted
      print -nr -- "  $_UPKG_TIMING_NOTE"
      _ui_reset
      print ''
    fi
    _ui_color muted
    print -nr -- "  Total elapsed ($_UPKG_TIMING_LABEL): "
    _ui_color text
    print -nr -- "$duration"
    _ui_color muted
    print -nr -- "$qualifier"
    _ui_reset
    print ''
  else
    [[ -n $_UPKG_TIMING_NOTE ]] && print -r -- "$_UPKG_TIMING_NOTE"
    print -r -- "Total elapsed ($_UPKG_TIMING_LABEL): $duration$qualifier"
  fi
}

_upkg_print_summary() {
  emulate -L zsh

  local manager detail state role title metadata bucket family glyph fallback
  local line
  local cleanup_summary=0 timed=${_UPKG_TIMING_ENABLED:-0} wrap_width=0 icon_width=2 used_width
  local -a timings reply
  integer i=0
  local -A status_counts=(
    ok 0
    updates 0
    matches 0
    empty 0
    cleaned 0
    planned 0
    partial 0
    blocked 0
    failed 0
    cancelled 0
    skipped 0
    other 0
  )

  [ "${_UPKG_OPERATION:-}" = 'clean' ] && cleanup_summary=1

  if [ -n "${_UPKG_THEME_MODE:-}" ] && ! _ui_plain_mode; then
    for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
      state=${_UPKG_SUMMARY_STATE[$manager]}
      metadata=$(_ui_status_metadata "$state")
      IFS=$'\t' read -r role bucket family glyph fallback <<< "$metadata"
      (( status_counts[$bucket]++ ))
      [ "$family" = 'cleanup' ] && cleanup_summary=1
    done

    if (( timed )); then
      _upkg_timing_wrap_width && wrap_width=$REPLY
      _ui_ascii_mode && icon_width=1
      _upkg_timing_texts
      timings=( "${reply[@]}" )
    fi

    _ui_section_break
    _ui_color muted
    _ui_icon '󰍹' '>'
    _ui_reset
    print -nr -- ' '
    _ui_color text
    print -nr -- 'Summary'
    _ui_reset
    print -nr -- ' '
    if (( cleanup_summary )); then
      _ui_badge "${status_counts[cleaned]} cleaned" success
      if (( status_counts[planned] > 0 )); then
        print -nr -- ' '
        _ui_badge "${status_counts[planned]} planned" info
      fi
      if (( status_counts[partial] > 0 )); then
        print -nr -- ' '
        _ui_badge "${status_counts[partial]} partial" danger
      fi
    else
      _ui_badge "${status_counts[ok]} ok" success
      print -nr -- ' '
      _ui_badge "${status_counts[updates]} update${${status_counts[updates]:#1}:+s}" warning
      if (( status_counts[matches] > 0 )); then
        print -nr -- ' '
        _ui_badge "${status_counts[matches]} match${${status_counts[matches]:#1}:+es}" info
      fi
      if (( status_counts[empty] > 0 )); then
        print -nr -- ' '
        _ui_badge "${status_counts[empty]} empty" muted
      fi
    fi
    if (( status_counts[blocked] > 0 )); then
      print -nr -- ' '
      _ui_badge "${status_counts[blocked]} blocked" warning
    fi
    if (( status_counts[cancelled] > 0 )); then
      print -nr -- ' '
      _ui_badge "${status_counts[cancelled]} cancelled" warning
    fi
    if (( status_counts[failed] > 0 )); then
      print -nr -- ' '
      _ui_badge "${status_counts[failed]} failed" danger
    fi
    if (( status_counts[skipped] > 0 )); then
      print -nr -- ' '
      _ui_badge "${status_counts[skipped]} skipped" muted
    fi
    print ''

    for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
      detail=${_UPKG_SUMMARY_DETAIL[$manager]}
      state=${_UPKG_SUMMARY_STATE[$manager]}
      title=$(_upkg_manager_title "$manager")
      metadata=$(_ui_status_metadata "$state")
      IFS=$'\t' read -r role bucket family glyph fallback <<< "$metadata"

      print -nr -- '  '
      _ui_color "$role"
      _ui_status_icon "$state"
      _ui_reset
      print -nr -- ' '
      _ui_manager_icon "$manager"
      print -nr -- ' '
      _ui_color text
      print -nr -- "$title"
      _ui_reset
      print -nr -- ' '
      _ui_badge "$state" "$role"
      if [ -n "$detail" ]; then
        print -nr -- ' '
        _ui_color muted
        print -nr -- "($detail)"
        _ui_reset
      fi
      if (( timed )); then
        # Status and manager icons may occupy two cells outside ASCII mode.
        _ui_display_width "$title [$state]${detail:+ ($detail)}"
        used_width=$(( REPLY + 4 + 2 * icon_width ))
        (( i++ ))
        _upkg_print_timing_suffix_rich "${timings[i]}" "$used_width" "$wrap_width"
      fi
      print ''
    done
    (( timed )) && _upkg_print_timing_total 1
  else
    (( timed )) && _upkg_timing_wrap_width && wrap_width=$REPLY
    print ''
    print 'Summary:'
    if (( ! timed )); then
      for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
        print -r -- "  ${manager}: ${_UPKG_SUMMARY_STATE[$manager]}${_UPKG_SUMMARY_DETAIL[$manager]:+ - ${_UPKG_SUMMARY_DETAIL[$manager]}}"
      done
      return 0
    fi
    _upkg_timing_texts
    timings=( "${reply[@]}" )
    for (( i = 1; i <= ${#_UPKG_SUMMARY_ORDER}; i++ )); do
      manager=${_UPKG_SUMMARY_ORDER[i]}
      line="  ${manager}: ${_UPKG_SUMMARY_STATE[$manager]}${_UPKG_SUMMARY_DETAIL[$manager]:+ - ${_UPKG_SUMMARY_DETAIL[$manager]}} | ${timings[i]}"
      (( wrap_width )) && _upkg_print_timed_line "$line" "$wrap_width" || print -r -- "$line"
    done
    _upkg_print_timing_total 0
  fi
  return 0
}

# Capture query data separately from diagnostics; never use this for prompts.
_upkg_capture_query() {
  emulate -L zsh
  setopt localtraps
  typeset -g _UPKG_QUERY_STDOUT='' _UPKG_QUERY_STDERR=''
  local capture_dir rc
  local -a inherited_cleanup_dirs
  if (( ${funcstack[(Ie)_upkg_run_outdated_pacman]} )); then
    inherited_cleanup_dirs=( "${_ZSH_QUERY_ROOT_CLEANUP_DIRS[@]-}" )
  fi
  local -a _ZSH_QUERY_ROOT_CLEANUP_DIRS=( "${inherited_cleanup_dirs[@]}" )
  capture_dir=$(command mktemp -d "${TMPDIR:-/tmp}/upkg-query.XXXXXX") || {
    _UPKG_QUERY_STDERR='Could not create temporary storage for package query.'
    return 1
  }
  _ZSH_QUERY_ROOT_CLEANUP_DIRS+=( "$capture_dir" )
  {
    _zsh_run_owned_query command "$@" >"$capture_dir/stdout" 2>"$capture_dir/stderr"
    rc=$?
    _UPKG_QUERY_STDOUT=$(<"$capture_dir/stdout")
    _UPKG_QUERY_STDERR=$(<"$capture_dir/stderr")
  } always {
    command rm -rf -- "$capture_dir"
  }
  return "$rc"
}

# Ordinary backend failures may continue; cancellation must stop orchestration.
_upkg_check_interrupt() {
  local interrupt_status=$1
  # upkg's INT trap records Ctrl-C even when a backend exits cleanly.
  (( ${_UPKG_TRAPPED_INT:-0} )) && interrupt_status=130
  set -- "$interrupt_status"
  case $1 in
    129|130|143)
      _UPKG_INTERRUPTED_STATUS=$1
      local cancellation_detail="interrupted (status $1)"
      if [[ ${_UPKG_OPERATION:-} == clean ]] && (( ${+succeeded} && ${+failed} )); then
        cancellation_detail="$succeeded completed, $failed failed; ${_UPKG_CLEANUP_PHASE:-cleanup phase} cancelled (status $1)"
        (( ${#failures} == 0 )) || cancellation_detail+="; ${(j:; :)failures}"
      fi
      _upkg_set_last_result 'cancelled' "$cancellation_detail"
      return "$1"
      ;;
  esac
  return 0
}

_upkg_finish_upgrade_result() {
  emulate -L zsh

  local rc=$1
  local detail=$2

  _upkg_check_interrupt "$rc" || return $?
  if (( rc == 0 )); then
    _upkg_set_last_result 'upgraded' ''
    return 0
  fi

  _upkg_set_last_result 'failed' "$detail"
  return 1
}

_upkg_print_cleanup_phase() {
  typeset -g _UPKG_CLEANUP_PHASE=$1
  print ''
  print "$1:"
}

_upkg_record_cleanup_result() {
  emulate -L zsh

  local rc=$1
  local failure_detail=$2

  _upkg_check_interrupt "$rc" || return $?
  # Cleanup handlers provide these caller-local counters and failure details.
  if (( rc == 0 )); then
    (( succeeded++ ))
  else
    (( failed++ ))
    failures+=("$failure_detail")
  fi

  return 0
}

_upkg_run_cleanup_step() {
  emulate -L zsh

  local failure_detail=$1
  local rc
  shift

  command "$@"
  rc=$?
  _upkg_record_cleanup_result "$rc" "$failure_detail"
}

_upkg_is_root() {
  (( EUID == 0 ))
}

_upkg_cleanup_privilege_prefix() {
  if _upkg_is_root; then
    print -r -- ''
  else
    print -r -- 'sudo '
  fi
}

_upkg_finish_cleanup_result() {
  emulate -L zsh

  local succeeded=$1
  local failed=$2
  local detail=$3

  if (( failed == 0 )); then
    if (( _UPKG_DRY_RUN )); then
      _upkg_set_last_result 'planned' ''
    else
      _upkg_set_last_result 'cleaned' ''
    fi
    return 0
  fi

  if (( _UPKG_DRY_RUN || succeeded == 0 )); then
    _upkg_set_last_result 'failed' "$detail"
  else
    _upkg_set_last_result 'partial' "$detail"
  fi
  return 1
}

_upkg_arch_outdated_has_no_updates() {
  emulate -L zsh

  local rc=$1
  local output=$2

  (( rc == 1 )) && [ -z "$output" ]
}

_upkg_npm_prefix() {
  emulate -L zsh

  local prefix

  prefix=$(command npm config get prefix 2>/dev/null) || return 1
  prefix=${prefix//$'\r'/}

  if [ -z "$prefix" ] || [ "$prefix" = 'undefined' ] || [ "$prefix" = 'null' ]; then
    return 1
  fi

  print -r -- "$prefix"
}

_upkg_print_npm_prefix_hint() {
  emulate -L zsh

  print 'Configure a user-space npm prefix under your home directory, for example:'
  print '  mkdir -p "$HOME/.local/npm"'
  print '  npm config set prefix "$HOME/.local/npm"'
  print '  export PATH="$HOME/.local/npm/bin:$PATH"'
}

_upkg_require_sudo_command() {
  emulate -L zsh

  if _upkg_is_root; then
    return 0
  fi

  if command -v sudo >/dev/null 2>&1; then
    return 0
  fi

  print 'sudo is not installed; rerun this backend as root or install sudo first.'
  _upkg_set_last_result 'blocked' 'sudo is not installed; rerun as root'
  return 1
}

_upkg_npm_diagnostics_are_benign() {
  emulate -L zsh

  local line
  for line in ${(f)1}; do
    [[ -z $line ]] && continue
    # npm's logger prefixes every line, including multi-line notices. Unknown
    # diagnostics remain failures when exit 1 accompanies a partial table.
    [[ $line == 'npm '(warn|WARN|notice|NOTICE)([[:space:]]*|) ]] || return 1
  done
  return 0
}

_upkg_npm_outdated_looks_valid() {
  emulate -L zsh

  local output=$1
  local line

  for line in ${(f)output}; do
    [ -n "$line" ] || continue
    [[ $line == Package[[:space:]]*Current[[:space:]]*Wanted[[:space:]]*Latest* ]] && return 0
  done

  return 1
}

# Reply-returning parser helpers avoid one command substitution per field.
_upkg_search_trim_reply() {
  emulate -L zsh
  setopt extendedglob

  REPLY=${1//$'\r'/}
  REPLY=${REPLY//[$'\n'$'\t' ]##/ }
  REPLY=${REPLY# }
  REPLY=${REPLY% }
}

_upkg_brew_version_from_header_reply() {
  emulate -L zsh

  local header=$1 token
  local -a fields

  fields=( ${(z)header} )
  for token in "${fields[@]}"; do
    token=${token#,}
    token=${token%,}
    token=${token#\(}
    token=${token%\)}

    case $token in
      stable|keg-only|HEAD|formula|cask|from|versioned)
        continue
        ;;
    esac

    if [[ $token == [0-9]* || $token == latest ]]; then
      REPLY=$token
      return 0
    fi
  done

  REPLY='?'
}

_upkg_brew_name_from_header_reply() {
  emulate -L zsh

  REPLY=$1

  REPLY=${REPLY#'==> '}
  REPLY=${REPLY%%:*}
  REPLY=${REPLY%% \(*}
  # Match the trailing-newline removal of the former captured result.
  while [[ $REPLY == *$'\n' ]]; do
    REPLY=${REPLY%$'\n'}
  done
}

_upkg_search_add_rows() {
  emulate -L zsh

  local manager=$1 row REPLY
  local name version description
  local unsafe_row_pattern=$'*[^ -~\t]*'
  shift
  local -a rows=( "$@" ) fields

  typeset -g -a _UPKG_SEARCH_ROWS

  (( ${#rows[@]} > 0 )) || return 0

  for row in "${rows[@]}"; do
    if [[ $row != ${~unsafe_row_pattern} && $row == *$'\t'*$'\t'* && $row != *$'\t'*$'\t'*$'\t'* ]]; then
      _UPKG_SEARCH_ROWS+=("${manager}"$'\t'"${row}")
      continue
    fi
    fields=("${(@ps:\t:)row}")
    # Registries control this text, so control sequences must stay inert.
    _ui_safe_text_reply "${fields[1]:-}"; name=$REPLY
    _ui_safe_text_reply "${fields[2]:-}"; version=$REPLY
    _ui_safe_text_reply "${fields[3]:-}"; description=$REPLY
    _UPKG_SEARCH_ROWS+=("${manager}"$'\t'"${name}"$'\t'"${version}"$'\t'"${description}")
  done
}

_upkg_finish_search_results() {
  emulate -L zsh

  local manager=$1
  shift
  local -a rows=( "$@" )

  if (( ${#rows[@]} == 0 )); then
    _upkg_set_last_result 'no matches' ''
    return 0
  fi

  _upkg_search_add_rows "$manager" "${rows[@]}"
  _upkg_set_last_result 'matches found' "${#rows[@]} result(s)"
}

# Rich cells were formerly captured: the helper saw a pipe and used the
# ASCII marker, and command substitution dropped trailing newlines.
_upkg_search_cell_reply() {
  emulate -L zsh

  _ui_truncate_marker_reply '...' "$@"
  while [[ $REPLY == *$'\n' ]]; do
    REPLY=${REPLY%$'\n'}
  done
}

# Versions and descriptions read from the start, so they lose their end
# (ZSH-093); a description cut also backs up to a word boundary when that keeps
# at least half the cell.
# Usage: _upkg_search_end_cell_reply <width> <text> [words]
_upkg_search_end_cell_reply() {
  emulate -L zsh

  local width=$1 text=$2 head
  _ui_truncate_end_reply "$width" "$text" '...'
  head=${REPLY%...}
  # A cut that already ends a word keeps that word.
  if [[ -n ${3:-} && $REPLY != "$text" && $REPLY == *?' '?*'...' && ${text[${#head}+1]} != ' ' ]]; then
    head=${${REPLY%...}% *}
    _ui_display_width "$head"
    (( REPLY * 2 >= width )) && REPLY="${head}..." || _ui_truncate_end_reply "$width" "$text" '...'
  fi
  # Trailing newlines go, as with _upkg_search_cell_reply.
  while [[ $REPLY == *$'\n' ]]; do
    REPLY=${REPLY%$'\n'}
  done
}

_upkg_format_search_rows() {
  emulate -L zsh

  local row manager name version description
  local manager_cell name_cell version_cell description_cell
  local width manager_width name_width version_width desc_width REPLY
  local failed_count=0 cancelled_count=0
  local failed_managers=''
  local -a rows=( "$@" ) fields

  if (( ${#rows[@]} == 0 )); then
    for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
      case ${_UPKG_SUMMARY_STATE[$manager]} in
        failed) (( failed_count++ )) ;;
        cancelled) (( cancelled_count++ )) ;;
      esac
    done

    if (( cancelled_count > 0 )); then
      print 'Search cancelled; results are incomplete.'
    elif (( failed_count > 0 )); then
      failed_managers=$(_upkg_summary_managers_by_state failed)
      if [ -n "$failed_managers" ]; then
        print "Search results unavailable; failed manager(s): $failed_managers."
      else
        print 'Search results unavailable; one or more selected managers failed.'
      fi
    else
      print 'No matches found across selected managers.'
    fi
    return 0
  fi

  if _ui_plain_mode || [ -z "${_UPKG_THEME_MODE:-}" ]; then
    printf '%-8s %-36s %-18s %s\n' 'Manager' 'Package' 'Available' 'Description'
    printf '%-8s %-36s %-18s %s\n' '-------' '-------' '---------' '-----------'

    for row in "${rows[@]}"; do
      fields=("${(@ps:\t:)row}")
      manager=${fields[1]:-}; name=${fields[2]:-}; version=${fields[3]:-}; description=${fields[4]:-}
      [ -n "$version" ] || version='?'
      printf '%-8s %-36s %-18s %s\n' "$manager" "$name" "$version" "$description"
    done
  else
    _ui_term_width_reply
    width=$REPLY
    # Versions get room for date-style Nix versions such as
    # 0-unstable-2026-10-05 from 100 columns (ZSH-093).
    if (( width >= 130 )); then
      manager_width=10
      name_width=36
      version_width=24
    elif (( width >= 100 )); then
      manager_width=9
      name_width=28
      version_width=22
    elif (( width >= 80 )); then
      manager_width=8
      name_width=22
      version_width=16
    else
      manager_width=7
      name_width=18
      version_width=12
    fi
    desc_width=$(( width - manager_width - name_width - version_width - 13 ))
    (( desc_width < 18 )) && desc_width=18

    _ui_panel_kv 'Results' "${#rows[@]} match(es)" muted text
    _ui_section_break

    local c_accent='' c_text='' c_info='' c_muted='' c_reset='' prefix
    local non_ascii_pattern='*[^ -~]*'
    _ui_panel_prefix_reply; prefix=$REPLY
    _ui_reset_reply; c_reset=$REPLY
    _ui_color_reply accent; c_accent=$REPLY
    _ui_color_reply text; c_text=$REPLY
    _ui_color_reply info; c_info=$REPLY
    _ui_color_reply muted; c_muted=$REPLY

    for row in "${rows[@]}"; do
      fields=("${(@ps:\t:)row}")
      manager=${fields[1]:-}; name=${fields[2]:-}; version=${fields[3]:-}; description=${fields[4]:-}
      [ -n "$version" ] || version='?'
      if [[ $description == (' '*|*' '|*'  '*|*$'\t'*|*$'\r'*|*$'\n'*) ]]; then
        _upkg_search_trim_reply "$description"
        description=$REPLY
      fi
      if [[ $manager != ${~non_ascii_pattern} ]] && (( ${#manager} <= manager_width )); then
        printf -v manager_cell '%-*s' "$manager_width" "$manager"
      else
        _upkg_search_cell_reply "$manager_width" "$manager"
        _ui_pad_reply left "$manager_width" "$REPLY"
        manager_cell=$REPLY
      fi
      if [[ $name != ${~non_ascii_pattern} ]] && (( ${#name} <= name_width )); then
        printf -v name_cell '%-*s' "$name_width" "$name"
      else
        _upkg_search_cell_reply "$name_width" "$name"
        _ui_pad_reply left "$name_width" "$REPLY"
        name_cell=$REPLY
      fi
      if [[ $version != ${~non_ascii_pattern} ]] && (( ${#version} <= version_width )); then
        printf -v version_cell '%-*s' "$version_width" "$version"
      else
        _upkg_search_end_cell_reply "$version_width" "$version"
        _ui_pad_reply left "$version_width" "$REPLY"
        version_cell=$REPLY
      fi

      if [[ -n $description ]]; then
        if [[ $description != ${~non_ascii_pattern} ]] && (( ${#description} <= desc_width )); then
          description_cell=$description
        else
          _upkg_search_end_cell_reply "$desc_width" "$description" words
          description_cell=$REPLY
        fi
        print -r -- "${prefix}${c_accent}${manager_cell}${c_reset} ${c_text}${name_cell}${c_reset} ${c_info}${version_cell}${c_reset} ${c_muted}${description_cell}${c_reset}"
      else
        print -r -- "${prefix}${c_accent}${manager_cell}${c_reset} ${c_text}${name_cell}${c_reset} ${c_info}${version_cell}${c_reset}"
      fi
    done
  fi
}

_upkg_print_search_summary() {
  emulate -L zsh

  local manager state suffix failed_managers cancelled_managers role metadata bucket family glyph fallback
  local result_count=${#_UPKG_SEARCH_ROWS[@]}
  local manager_count=0
  local failed_count=0 cancelled_count=0
  local timed=${_UPKG_TIMING_ENABLED:-0} wrap_width=0 icon_width=2 used_width line
  local -a timings reply
  integer i=0

  for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
    state=${_UPKG_SUMMARY_STATE[$manager]}
    [[ $state == skipped ]] && continue
    (( manager_count++ ))
    case $state in
      failed) (( failed_count++ )) ;;
      cancelled) (( cancelled_count++ )) ;;
    esac
  done

  failed_managers=$(_upkg_summary_managers_by_state failed)
  cancelled_managers=$(_upkg_summary_managers_by_state cancelled)

  if (( failed_count > 0 )); then
    if [ -n "$failed_managers" ]; then
      suffix=", $failed_count failed ($failed_managers)"
    else
      suffix=", $failed_count failed"
    fi
  else
    suffix=''
  fi

  if (( cancelled_count > 0 )); then
    suffix+=", $cancelled_count cancelled ($cancelled_managers)"
  fi
  suffix+='.'

  if [ -n "${_UPKG_THEME_MODE:-}" ] && ! _ui_plain_mode; then
    _ui_section_break
    _ui_color muted
    _ui_icon '󰍹' '>'
    _ui_reset
    print -nr -- ' '
    _ui_color text
    print -nr -- 'Search summary'
    _ui_reset
    print -nr -- ' '
    _ui_badge "$result_count result(s)" info
    print -nr -- ' '
    _ui_badge "$manager_count manager(s)" muted
    if (( failed_count > 0 )); then
      print -nr -- ' '
      _ui_badge "$failed_count failed" danger
    fi
    if (( cancelled_count > 0 )); then
      print -nr -- ' '
      _ui_badge "$cancelled_count cancelled" warning
    fi
    print ''
    if (( cancelled_count > 0 )); then
      print -r -- "  Cancelled managers: $cancelled_managers"
    fi
    if (( failed_count > 0 )) && [ -n "$failed_managers" ]; then
      print -nr -- '  '
      _ui_color danger
      print -nr -- 'Failed managers:'
      _ui_reset
      print -nr -- ' '
      _ui_color muted
      print -nr -- "$failed_managers"
      _ui_reset
      print ''
    fi
    (( timed )) || return 0
    _upkg_timing_wrap_width && wrap_width=$REPLY
    _ui_ascii_mode && icon_width=1
    _upkg_timing_texts
    timings=( "${reply[@]}" )
    print -nr -- '  '
    _ui_color muted
    print -nr -- 'Elapsed by manager:'
    _ui_reset
    print ''
    for manager in "${_UPKG_SUMMARY_ORDER[@]}"; do
      state=${_UPKG_SUMMARY_STATE[$manager]}
      metadata=$(_ui_status_metadata "$state")
      IFS=$'\t' read -r role bucket family glyph fallback <<< "$metadata"
      print -nr -- '    '
      _ui_color "$role"
      _ui_status_icon "$state"
      _ui_reset
      print -nr -- ' '
      _ui_color text
      print -nr -- "$manager"
      _ui_reset
      print -nr -- ' '
      _ui_badge "$state" "$role"
      _ui_display_width "$manager [$state]"
      (( used_width = REPLY + 5 + icon_width ))
      (( i++ ))
      _upkg_print_timing_suffix_rich "${timings[i]}" "$used_width" "$wrap_width"
      print ''
    done
    _upkg_print_timing_total 1
  else
    print ''
    print -r -- "Search summary: $result_count result(s) across $manager_count manager(s)$suffix"
    (( timed )) || return 0
    _upkg_timing_wrap_width && wrap_width=$REPLY
    print 'Elapsed by manager:'
    _upkg_timing_texts
    timings=( "${reply[@]}" )
    for (( i = 1; i <= ${#_UPKG_SUMMARY_ORDER}; i++ )); do
      manager=${_UPKG_SUMMARY_ORDER[i]}
      line="  ${manager}: ${_UPKG_SUMMARY_STATE[$manager]} | ${timings[i]}"
      (( wrap_width )) && _upkg_print_timed_line "$line" "$wrap_width" || print -r -- "$line"
    done
    _upkg_print_timing_total 0
  fi
  return 0
}

_upkg_search_progress() {
  emulate -L zsh

  local manager=$1
  local detail=$2
  local verb=${3:-Searching}

  [ -n "${_UPKG_THEME_MODE:-}" ] || return 0
  _ui_plain_mode && return 0

  print -nr -- $'\r'
  print -nr -- '  '
  _ui_color info
  _ui_icon '󰔟' '~'
  _ui_reset
  print -nr -- ' '
  _ui_color muted
  print -nr -- "$verb"
  _ui_reset
  print -nr -- ' '
  _ui_color accent
  _ui_manager_icon "$manager"
  _ui_reset
  print -nr -- ' '
  _ui_color text
  print -nr -- "$(_upkg_manager_title "$manager")"
  _ui_reset
  if [ -n "$detail" ]; then
    print -nr -- ' '
    _ui_color muted
    print -nr -- "($detail)"
    _ui_reset
  fi
  _ui_color muted
  print -nr -- '...'
  _ui_reset
}

_upkg_search_progress_clear() {
  emulate -L zsh

  [ -n "${_UPKG_THEME_MODE:-}" ] || return 0
  _ui_plain_mode && return 0

  print -nr -- $'\r\e[2K'
}

# Inventories are captured until they finish, so show what is running meanwhile.
_upkg_inventory_query() {
  local manager=$1 rc
  shift

  _upkg_search_progress "$manager" '' Checking
  _upkg_capture_query "$@"
  rc=$?
  _upkg_search_progress_clear
  return "$rc"
}

_upkg_append_search_description_reply() {
  emulate -L zsh

  local row=$1
  local description=$2

  if [ -z "$description" ]; then
    REPLY=$row
  elif [[ $row == *$'\t' ]]; then
    REPLY="${row}${description}"
  else
    REPLY="${row} ${description}"
  fi
  # Match the trailing-newline removal of the former captured result.
  while [[ $REPLY == *$'\n' ]]; do
    REPLY=${REPLY%$'\n'}
  done
}

# Runs in a background subshell. The parent prints each heading when it flushes
# the captured output, so the worker's own heading is a no-op.
_upkg_parallel_worker() {
  local cmd=$1 manager=$2 base=$3 started ended

  _upkg_print_section() { :; }
  _UPKG_LAST_STATE=''
  _UPKG_LAST_DETAIL=''
  started=$EPOCHREALTIME
  {
    case $cmd in
      search) "_upkg_run_search_$manager" "${query_parts[@]}" ;;
      *) "_upkg_run_outdated_$manager" ;;
    esac
  } >"$base.out" 2>"$base.err"
  ended=$EPOCHREALTIME
  [[ $cmd == search ]] && print -rl -- "${_UPKG_SEARCH_ROWS[@]}" >"$base.rows"
  print -rl -- "$_UPKG_LAST_STATE" "${_UPKG_LAST_DETAIL//$'\n'/ }" "$started" "$ended" "$_UPKG_INTERRUPTED_STATUS" >"$base.tmp"
  command mv -- "$base.tmp" "$base.state"
}

# Read-only queries can overlap. Each manager runs in a worker that captures its
# output and result, and the parent prints them in the usual order as soon as
# every earlier manager is done. Returns 1 before starting anything if it can't
# run, so the caller falls back to the sequential loop.
_upkg_run_parallel() {
  emulate -L zsh
  setopt localtraps NO_MONITOR NO_NOTIFY

  local cmd=$1 verb=Checking work_dir manager pid state detail started ended worker_status worker_stat
  shift
  local -a managers=( "$@" ) job_pids worker_fields
  local -A job_identities
  integer interrupted=0 index total=$#

  [[ $cmd == search ]] && verb=Searching
  zmodload zsh/zselect 2>/dev/null || return 1
  zmodload zsh/system 2>/dev/null || return 1
  work_dir=$(command mktemp -d "${TMPDIR:-/tmp}/upkg-parallel.XXXXXX") || return 1
  _UPKG_TIMING_PARALLEL=1

  {
    trap 'interrupted=130; _zsh_stop_owned_jobs "${job_pids[@]}"' INT
    trap 'interrupted=143; _zsh_stop_owned_jobs "${job_pids[@]}"' TERM
    trap 'interrupted=129; _zsh_stop_owned_jobs "${job_pids[@]}"' HUP

    for (( index = 1; index <= total; index++ )); do
      (
        trap - INT TERM HUP
        _upkg_parallel_worker "$cmd" "${managers[index]}" "$work_dir/$index"
      ) &
      job_pids+=( "$!" )
      if [[ -r /proc/$!/stat ]] && { worker_stat=$(</proc/$!/stat); } 2>/dev/null; then
        worker_fields=( ${=${worker_stat##*\) }} )
        job_identities[$!]=${worker_fields[20]-}
      fi
    done

    for (( index = 1; index <= total; index++ )); do
      manager=${managers[index]}
      pid=${job_pids[index]}
      [[ $cmd == search ]] || _upkg_print_section "$manager"
      _upkg_search_progress "$manager" '' "$verb"
      while [[ ! -e $work_dir/$index.state ]] && _zsh_owned_job_is_running "$pid"; do
        zselect -t 5 2>/dev/null
      done
      _upkg_search_progress_clear
      wait "$pid" 2>/dev/null

      if [[ -e $work_dir/$index.state ]]; then
        {
          IFS= read -r state
          IFS= read -r detail
          IFS= read -r started
          IFS= read -r ended
          IFS= read -r worker_status
        } <"$work_dir/$index.state"
        [[ -s $work_dir/$index.err ]] && command cat -- "$work_dir/$index.err" >&2
        [[ -s $work_dir/$index.out ]] && command cat -- "$work_dir/$index.out"
        if [[ -s $work_dir/$index.rows ]]; then
          _UPKG_SEARCH_ROWS+=( "${(@f)$(<"$work_dir/$index.rows")}" )
        fi
        # A manager cancelled by its own query stops the others, as it does in sequence.
        if (( worker_status && ! interrupted )); then
          interrupted=$worker_status
          _zsh_stop_owned_jobs "${job_pids[@]}"
        fi
      else
        started='' ended=''
        if (( interrupted )); then
          state=cancelled detail="interrupted (status $interrupted)"
        else
          state=failed detail='worker stopped before reporting a result'
        fi
      fi
      _UPKG_TIMING_MARKS+=( "$started" "$ended" )
      _upkg_record_summary "$manager" "$state" "$detail"
      case $state in
        partial|blocked|failed) exit_code=1 ;;
      esac
    done
  } always {
    _zsh_stop_owned_jobs "${job_pids[@]}"
    command rm -rf -- "$work_dir"
  }

  if (( interrupted )); then
    _UPKG_INTERRUPTED_STATUS=$interrupted
    exit_code=$interrupted
  fi
  return 0
}

upkg() {
  emulate -L zsh

  local raw_cmd='' cmd='outdated' manager
  local only_raw='' skip_raw=''
  local query=''
  local allow_sudo=0 dry_run=0 parallel=0 filtered=0 exit_code=0
  local -a candidate_pool run_order display_order query_parts
  local -A selected_map skipped_map alternate_map display_seen

  local _UPKG_THEME_MODE=''
  local -i _UPKG_INTERRUPTED_STATUS=0 _UPKG_TRAPPED_INT=0
  # Invocation-local elapsed state shared with timing helpers by dynamic scope.
  local -i _UPKG_TIMING_ENABLED=0 _UPKG_TIMING_CLOCK=0 _UPKG_TIMING_PARALLEL=0
  local _UPKG_TIMING_LABEL='' _UPKG_TIMING_NOTE='' _UPKG_TIMING_TOTAL_START='' _UPKG_TIMING_TOTAL=''
  local -a _UPKG_TIMING_MARKS _UPKG_ELAPSED

  while (( $# > 0 )); do
    case $1 in
      --only)
        shift
        if (( $# == 0 )) || [[ -z ${1//[[:space:]]/} ]]; then
          _upkg_usage_error 'missing value for --only'
          return 1
        fi
        only_raw=$1
        ;;
      --only=*)
        only_raw=${1#--only=}
        if [[ -z ${only_raw//[[:space:]]/} ]]; then
          _upkg_usage_error 'missing value for --only'
          return 1
        fi
        ;;
      --skip)
        shift
        if (( $# == 0 )) || [[ -z ${1//[[:space:]]/} ]]; then
          _upkg_usage_error 'missing value for --skip'
          return 1
        fi
        skip_raw=$1
        ;;
      --skip=*)
        skip_raw=${1#--skip=}
        if [[ -z ${skip_raw//[[:space:]]/} ]]; then
          _upkg_usage_error 'missing value for --skip'
          return 1
        fi
        ;;
      --sudo)
        allow_sudo=1
        ;;
      --dry-run)
        dry_run=1
        ;;
      --parallel)
        parallel=1
        ;;
      --)
        shift
        if [ "$raw_cmd" = 'search' ]; then
          while (( $# > 0 )); do
            query_parts+=("$1")
            shift
          done
          break
        fi
        _upkg_usage_error 'unknown option: --'
        return 1
        ;;
      help)
        if [ "$raw_cmd" = 'search' ]; then
          query_parts+=("$1")
        else
          raw_cmd='help'
        fi
        ;;
      -h|--help)
        raw_cmd='help'
        ;;
      outdated|check|list|search|upgrade|up|update|plan|clean|managers)
        if [ "$raw_cmd" = 'search' ]; then
          query_parts+=("$1")
        else
          if [ -n "$raw_cmd" ] && [ "$raw_cmd" != "$1" ]; then
            _upkg_usage_error "unexpected extra command: $1"
            return 1
          fi
          raw_cmd=$1
        fi
        ;;
      *)
        if [ "$raw_cmd" = 'search' ]; then
          query_parts+=("$1")
        else
          if [[ $1 == -* ]]; then
            _upkg_usage_error "unknown option: $1" "$1" --help --only --skip --sudo --dry-run --parallel
          else
            _upkg_usage_error "unknown command: $1" "$1" "${_UPKG_COMMAND_NAMES[@]}"
          fi
          return 1
        fi
        ;;
    esac
    shift
  done

  case ${raw_cmd:-outdated} in
    outdated|check|list) cmd='outdated' ;;
    search) cmd='search' ;;
    upgrade|up|update) cmd='upgrade' ;;
    plan) cmd='plan' ;;
    clean) cmd='clean' ;;
    managers) cmd='managers' ;;
    help) cmd='help' ;;
  esac

  if [ "$cmd" = 'search' ]; then
    if (( ${#query_parts[@]} == 0 )); then
      print -u2 -r -- 'upkg: search needs a query'
      _upkg_search_usage >&2
      return 1
    fi
    query="${(j: :)query_parts}"
  fi

  if (( dry_run )); then
    if [ "$cmd" = 'upgrade' ]; then
      cmd='plan'
    elif [ "$cmd" = 'outdated' ] || [ "$cmd" = 'plan' ]; then
      cmd='plan'
    elif [ "$cmd" = 'clean' ]; then
      :
    else
      _upkg_usage_error '--dry-run is only valid with the default outdated check, plan, upgrade, or clean'
      return 1
    fi
  fi

  if [ "$cmd" = 'help' ]; then
    _upkg_usage
    return 0
  fi

  # Total elapsed starts before detection; manager listing is not an action.
  if [[ $cmd == clean ]] && (( dry_run )); then
    _upkg_timing_start 'clean preview'
  elif [[ $cmd != managers ]]; then
    _upkg_timing_start "$cmd"
  fi

  if ! _ui_plain_mode; then
    _UPKG_THEME_MODE=1
    case $cmd in
      search)
        _ui_title_line 'Package Search' "$query" accent '󰍉' '*'
        ;;
      managers)
        _ui_title_line 'Detected Managers' 'upkg managers' accent '󰒓' '*'
        ;;
      clean)
        if (( dry_run )); then
          _ui_title_line 'Package Cleanup' 'dry-run' accent '󰃢' '*'
        else
          _ui_title_line 'Package Cleanup' 'upkg clean' accent '󰃢' '*'
        fi
        ;;
      *)
        _ui_title_line 'Package Dashboard' "$cmd" accent '󰏖' '*'
        ;;
    esac
    [ -n "$only_raw" ] && _ui_panel_kv 'Only' "$only_raw" muted text
    [ -n "$skip_raw" ] && _ui_panel_kv 'Skip' "$skip_raw" muted text
  fi

  _upkg_detect_managers

  if (( ${#_UPKG_ACTIVE_MANAGERS[@]} == 0 && ${#_UPKG_ALTERNATE_MANAGERS[@]} == 0 )); then
    print -u2 -- 'upkg: no supported package managers detected'
    return 1
  fi

  candidate_pool=( "${_UPKG_ACTIVE_MANAGERS[@]}" "${_UPKG_ALTERNATE_MANAGERS[@]}" )
  for manager in "${_UPKG_ALTERNATE_MANAGERS[@]}"; do
    alternate_map[$manager]=1
  done

  if [ "$cmd" = 'managers' ]; then
    if [ -n "$only_raw" ] || [ -n "$skip_raw" ]; then
      _upkg_apply_filters "$only_raw" "$skip_raw" || return 1
      filtered=1
      for manager in "${_UPKG_SELECTED_MANAGERS[@]}"; do
        selected_map[$manager]=1
      done
      for manager in "${_UPKG_SKIPPED_MANAGERS[@]}"; do
        skipped_map[$manager]=1
      done
    fi

    display_order=( "${candidate_pool[@]}" )
    if (( filtered )); then
      display_order=()
      for manager in "${_UPKG_SELECTED_MANAGERS[@]}" "${_UPKG_SKIPPED_MANAGERS[@]}" "${candidate_pool[@]}"; do
        if [ -n "$manager" ] && [ -z "${display_seen[$manager]}" ]; then
          display_order+=("$manager")
          display_seen[$manager]=1
        fi
      done
    fi

    if _ui_plain_mode || [ -z "${_UPKG_THEME_MODE:-}" ]; then
      print 'Detected managers:'
    else
      _ui_section_break
    fi

    for manager in "${display_order[@]}"; do
      local manager_status='' role='muted'

      if [ -n "${skipped_map[$manager]}" ]; then
        manager_status='skipped by filter'
        role='muted'
      elif [ -n "${selected_map[$manager]}" ]; then
        if [ -n "${alternate_map[$manager]}" ]; then
          manager_status='selected via --only'
        else
          manager_status='selected'
        fi
        role='accent'
      elif (( filtered )); then
        if [ -n "${alternate_map[$manager]}" ]; then
          manager_status="available via --only $manager"
        else
          manager_status='not selected'
        fi
        role='warning'
      elif [ -n "${alternate_map[$manager]}" ]; then
        manager_status="available via --only $manager"
        role='warning'
      else
        manager_status='active'
        role='success'
      fi

      if _ui_plain_mode || [ -z "${_UPKG_THEME_MODE:-}" ]; then
        if [ "$manager_status" = 'active' ]; then
          print "  - $manager"
        else
          print "  - $manager ($manager_status)"
        fi
      else
        _ui_panel_prefix
        _ui_badge "$manager_status" "$role"
        print -nr -- ' '
        _ui_color text
        print -nr -- "$(_upkg_manager_title "$manager")"
        _ui_reset
        print ''
      fi
    done

    if ! _ui_plain_mode && [ -n "${_UPKG_THEME_MODE:-}" ]; then
      _ui_section_break
      print -nr -- '  '
      _ui_color muted
      print -r -- 'Selection order follows execution order'
      _ui_reset
    fi

    if (( filtered && ${#_UPKG_SELECTED_MANAGERS[@]} == 0 )); then
      return 1
    fi

    return 0
  fi

  _upkg_apply_filters "$only_raw" "$skip_raw" || return 1

  if (( ${#_UPKG_SELECTED_MANAGERS[@]} == 0 )); then
    print -u2 -- 'upkg: no package managers selected after applying filters'
    [ -n "$only_raw" ] && print -u2 -- "Only filter: $only_raw"
    [ -n "$skip_raw" ] && print -u2 -- "Skip filter: $skip_raw"
    print -u2 -- "Run: upkg managers${_UPKG_ONLY_FILTER_HINT:+ --only ${_UPKG_ONLY_FILTER_HINT}}${_UPKG_SKIP_FILTER_HINT:+ --skip ${_UPKG_SKIP_FILTER_HINT}}"
    return 1
  fi

  typeset -g _UPKG_ALLOW_SUDO=$allow_sudo
  typeset -g _UPKG_DRY_RUN=$dry_run
  typeset -g _UPKG_OPERATION=$cmd
  typeset -g -a _UPKG_SUMMARY_ORDER
  typeset -g -A _UPKG_SUMMARY_STATE _UPKG_SUMMARY_DETAIL
  _UPKG_SUMMARY_ORDER=()
  _UPKG_SUMMARY_STATE=()
  _UPKG_SUMMARY_DETAIL=()

  if [ "$cmd" = 'search' ]; then
    typeset -g -a _UPKG_SEARCH_ROWS
    _UPKG_SEARCH_ROWS=()
  fi

  if [[ $cmd == plan ]]; then
    print 'Update inventory: dependency changes, replacements, removals, and conflicts are resolved by the native upgrade command.'
  fi

  run_order=( "${_UPKG_SELECTED_MANAGERS[@]}" )

  # An interactive shell aborts the whole function when a foreground child dies
  # from Ctrl-C. A local INT trap keeps control here so cancellation is summarized.
  trap '_UPKG_TRAPPED_INT=1' INT

  # Only read-only commands overlap; every other command ignores --parallel.
  if (( parallel && ${#run_order} > 1 )) && [[ $cmd == (outdated|plan|search) ]]; then
    _upkg_run_parallel "$cmd" "${run_order[@]}" && run_order=()
  fi

  for manager in "${run_order[@]}"; do
    _UPKG_TIMING_MARKS+=( "$EPOCHREALTIME" )
    case "${cmd}:${manager}" in
      outdated:apt) _upkg_run_outdated_apt ;;
      outdated:dnf) _upkg_run_outdated_dnf ;;
      outdated:pacman) _upkg_run_outdated_pacman ;;
      outdated:paru) _upkg_run_outdated_paru ;;
      outdated:brew) _upkg_run_outdated_brew ;;
      outdated:flatpak) _upkg_run_outdated_flatpak ;;
      outdated:nix) _upkg_run_outdated_nix ;;
      outdated:npm) _upkg_run_outdated_npm ;;
      search:apt) _upkg_run_search_apt "${query_parts[@]}" ;;
      search:dnf) _upkg_run_search_dnf "${query_parts[@]}" ;;
      search:pacman) _upkg_run_search_pacman "${query_parts[@]}" ;;
      search:paru) _upkg_run_search_paru "${query_parts[@]}" ;;
      search:brew) _upkg_run_search_brew "${query_parts[@]}" ;;
      search:flatpak) _upkg_run_search_flatpak "${query_parts[@]}" ;;
      search:nix) _upkg_run_search_nix "${query_parts[@]}" ;;
      search:npm) _upkg_run_search_npm "${query_parts[@]}" ;;
      plan:apt) _upkg_run_outdated_apt ;;
      plan:dnf) _upkg_run_outdated_dnf ;;
      plan:pacman) _upkg_run_outdated_pacman ;;
      plan:paru) _upkg_run_outdated_paru ;;
      plan:brew) _upkg_run_outdated_brew ;;
      plan:flatpak) _upkg_run_outdated_flatpak ;;
      plan:nix) _upkg_run_outdated_nix ;;
      plan:npm) _upkg_run_outdated_npm ;;
      upgrade:apt) _upkg_run_upgrade_apt ;;
      upgrade:dnf) _upkg_run_upgrade_dnf ;;
      upgrade:pacman) _upkg_run_upgrade_pacman ;;
      upgrade:paru) _upkg_run_upgrade_paru ;;
      upgrade:brew) _upkg_run_upgrade_brew ;;
      upgrade:flatpak) _upkg_run_upgrade_flatpak ;;
      upgrade:nix) _upkg_run_upgrade_nix ;;
      upgrade:npm) _upkg_run_upgrade_npm ;;
      clean:apt) _upkg_run_clean_apt ;;
      clean:dnf) _upkg_run_clean_dnf ;;
      clean:pacman) _upkg_run_clean_pacman ;;
      clean:paru) _upkg_run_clean_paru ;;
      clean:brew) _upkg_run_clean_brew ;;
      clean:flatpak) _upkg_run_clean_flatpak ;;
      clean:nix) _upkg_run_clean_nix ;;
      clean:npm) _upkg_run_clean_npm ;;
      *)
        _upkg_print_section "$manager"
        print "No handler defined for $manager"
        _upkg_set_last_result 'failed' 'missing handler'
        ;;
    esac
    _UPKG_TIMING_MARKS+=( "$EPOCHREALTIME" )

    # A backend that returned without checking its status still stops here.
    (( _UPKG_TRAPPED_INT && ! _UPKG_INTERRUPTED_STATUS )) && _upkg_check_interrupt 130
    _upkg_record_summary "$manager" "$_UPKG_LAST_STATE" "$_UPKG_LAST_DETAIL"
    if (( _UPKG_INTERRUPTED_STATUS )); then
      exit_code=$_UPKG_INTERRUPTED_STATUS
      break
    fi

    case $_UPKG_LAST_STATE in
      partial|blocked|failed)
        exit_code=1
        ;;
    esac
  done

  for manager in "${_UPKG_SKIPPED_MANAGERS[@]}"; do
    _upkg_record_summary "$manager" 'skipped' ''
  done

  if [ "$cmd" = 'search' ]; then
    _upkg_format_search_rows "${_UPKG_SEARCH_ROWS[@]}"
    _upkg_timing_finish
    _upkg_print_search_summary
    return $exit_code
  fi

  _upkg_timing_finish
  _upkg_print_summary
  return $exit_code
}

