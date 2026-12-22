# Trusted lazy system implementations; loaded by functions-catalogue.zsh.

# Keep network calls finite by default while allowing a deliberate per-shell
# override. Values are integer seconds; zero and malformed values are rejected
# so an accidental environment typo cannot restore an unbounded request.
# The optional argument names the calling command in diagnostics.
_zsh_http_timeout_args() {
  emulate -L zsh

  local caller=${1:-zsh network}
  local connect=${ZSH_HTTP_CONNECT_TIMEOUT:-5}
  local maximum=${ZSH_HTTP_MAX_TIME:-15}
  local value name variable normalized
  local -a names=(connect maximum) values=("$connect" "$maximum")
  integer index

  for (( index = 1; index <= ${#names[@]}; index++ )); do
    name=${names[$index]}
    value=${values[$index]}
    case $name in
      connect) variable=ZSH_HTTP_CONNECT_TIMEOUT ;;
      maximum) variable=ZSH_HTTP_MAX_TIME ;;
    esac
    case $value in
      ''|*[!0-9]*)
        print -u2 -r -- "${caller}: $variable: invalid timeout '$value' (use positive integer seconds)"
        return 1
        ;;
    esac
    normalized=$value
    while [[ ${#normalized} -gt 1 && $normalized == 0* ]]; do
      normalized=${normalized#0}
    done
    if [[ $normalized == 0 ]]; then
      print -u2 -r -- "${caller}: $variable: timeout must be positive"
      return 1
    fi
  done

  reply=( --connect-timeout "$connect" --max-time "$maximum" )
}

# Fuzzy kill process
_fkill_normalize_signal() {
  emulate -L zsh

  local signal=${1:-15}
  local signal_name signal_number

  signal=${(U)${signal#-}}
  signal=${signal#SIG}
  [[ -n $signal ]] || return 1

  if [[ $signal == <-> ]]; then
    signal_number=$signal
    signal_name=$(builtin kill -l "$signal_number" 2>/dev/null) || return 1
  else
    signal_number=$(builtin kill -l "$signal" 2>/dev/null) || return 1
    signal_name=$(builtin kill -l "$signal_number" 2>/dev/null) || return 1
  fi

  REPLY=$signal_name
  reply=( "$signal_number" )
}

_fkill_usage() {
  print 'Usage: fkill [--all] [signal]'
  print 'Select processes in a picker, then send them a signal.'
  print ''
  print 'Options:'
  print '  -a, --all   Show the processes of all users, not only your processes'
  print '  -h, --help  Show this help text'
  print ''
  print 'Signal:'
  print '  Use a number or a name, for example 9, -9, KILL, or SIGKILL.'
  print '  The default is SIGTERM (15), which asks a process to stop.'
  print '  SIGKILL (9) stops a process immediately. Use it only if SIGTERM fails.'
  print ''
  print 'fkill asks for a confirmation before it sends SIGKILL.'
  print 'It also asks if you select more than one process.'
}

fkill() {
  emulate -L zsh

  local signal='15' signal_name signal_number current_user scope_label
  local selected pid multi_footer preview_command confirm_reply arg
  local -a args pids fzf_args multi_args context_args preview_args
  local -i all_users=0 needs_review=0 pid_idx kill_rc=0 failed_count=0 signal_given=0
  args=( "$@" )

  for arg in "${args[@]}"; do
    case $arg in
      -h|--help)
        _fkill_usage
        return 0
        ;;
      --all|-a) all_users=1 ;;
      # Signals may start with one dash (-9, -KILL); two dashes mark an option.
      --?*)
        _ui_usage_error fkill 'fkill [--all] [signal]' "unknown option: $arg" "$arg" --all --help
        return 1
        ;;
      *)
        if (( signal_given )); then
          print -u2 -r -- "fkill: too many arguments: $arg"
          print -u2 -r -- 'Usage: fkill [--all] [signal]'
          return 1
        fi
        signal=$arg
        signal_given=1
        ;;
    esac
  done

  _fkill_normalize_signal "$signal" || {
    print -u2 -r -- "fkill: invalid signal: $signal"
    print -u2 -r -- 'Usage: fkill [--all] [signal]'
    return 1
  }
  signal_name=$REPLY
  signal_number=$reply[1]

  _zsh_require_fzf || return 1

  if [ ! -t 0 ] || [ ! -t 1 ]; then
    print -u2 -r -- 'fkill: an interactive terminal is required'
    return 1
  fi

  if (( all_users )); then
    scope_label='all users'
  else
    current_user=$(command id -un 2>/dev/null) || current_user=${USER:-}
    [[ -n $current_user ]] || {
      print -u2 -r -- 'fkill: cannot find the current user; use --all to show all processes'
      return 1
    }
    scope_label="user: $current_user"
  fi

  _fzf_picker_multi_args kill
  multi_footer=$REPLY
  multi_args=( "${reply[@]}" )
  _fzf_picker_context_args Processes 'Type to filter processes' "$multi_footer"
  context_args=( "${reply[@]}" )
  _fzf_picker_preview_args Process
  preview_args=( "${reply[@]}" )
  preview_command='pid={1}; command ps -p "$pid" -o pid=,ppid=,user=,etime=,args= 2>/dev/null; command readlink -f "/proc/$pid/cwd" 2>/dev/null'
  fzf_args=(
    "${context_args[@]}"
    "${multi_args[@]}"
    "${preview_args[@]}"
    --delimiter=$'\t'
    --with-nth=1,2,3,4
    --accept-nth=1
    "--header=Signal: SIG${signal_name} (${scope_label})"
    --header-label=Signal
    "--preview=$preview_command"
  )
  local -a ps_args
  if (( all_users )); then
    ps_args=( -e )
  else
    ps_args=( -u "$current_user" )
  fi
  selected=$(
    command ps "${ps_args[@]}" -o pid=,user=,etime=,args= | command awk '
      {
        pid = $1
        user = $2
        etime = $3
        $1 = $2 = $3 = ""
        sub(/^ +/, "")
        print pid "\t" user "\t" etime "\t" $0
      }
    ' | command fzf "${fzf_args[@]}"
  ) || {
    local rc=$?
    case $rc in 1|130) return 0 ;; *) return $rc ;; esac
  }

  while IFS= read -r pid; do
    [[ -n $pid ]] || continue
    if [[ $pid != <1-> ]]; then
      print -u2 -r -- 'fkill: invalid picker selection; no signal sent'
      return 1
    fi
    pids+=("$pid")
  done <<< "$selected"

  (( ${#pids[@]} > 0 )) || return 0

  if (( signal_number == 9 || ${#pids[@]} > 1 )); then
    needs_review=1
  fi
  if (( needs_review )); then
    print -u2 -r -- "Send SIG${signal_name} to ${#pids[@]} process(es): ${(j:, :)pids}?"
    confirm_reply=''
    if ! read -q "confirm_reply?Press y to confirm, any other key to cancel: "; then
      print -u2 -r -- ''
      print -u2 -r -- 'fkill: cancelled; no signal sent'
      return 0
    fi
    print -u2 -r -- ''
    if [[ $confirm_reply != [Yy] ]]; then
      print -u2 -r -- 'fkill: cancelled; no signal sent'
      return 0
    fi
  fi

  for (( pid_idx = 1; pid_idx <= ${#pids[@]}; pid_idx++ )); do
    pid=${pids[$pid_idx]}
    if builtin kill "-$signal_number" -- "$pid" 2>/dev/null; then
      print -r -- "fkill: sent SIG${signal_name} to $pid"
    else
      kill_rc=$?
      (( failed_count++ ))
      print -u2 -r -- "fkill: failed to send SIG${signal_name} to $pid"
    fi
  done

  (( failed_count == 0 )) || return $kill_rc
}

# Quick HTTP header check
headers() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: headers <url>'
      print 'Follow the redirects of a URL and show the HTTP headers of each response.'
      print 'The maximum time is 5 seconds to connect and 15 seconds in total.'
      print 'To change it, set ZSH_HTTP_CONNECT_TIMEOUT and ZSH_HTTP_MAX_TIME in seconds.'
      return 0
      ;;
  esac

  if (( $# != 1 )); then
    print -u2 -r -- 'headers: expected exactly one URL'
    print -u2 -r -- 'Usage: headers <url>'
    return 1
  fi

  local -a timeout_args
  _zsh_http_timeout_args headers || return 1
  timeout_args=( "${reply[@]}" )
  command curl -sSIL "${timeout_args[@]}" -- "$1" || {
    local rc=$?
    print -u2 -r -- "headers: request failed (curl exit $rc)"
    return $rc
  }
}

# Show current laptop thermal/performance profile
fanprofile() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: fanprofile'
      print 'Show the current Linux platform profile or ASUS fan profile.'
      print 'This command does not change the profile.'
      return 0
      ;;
  esac
  if (( $# > 0 )); then
    print -u2 -r -- "fanprofile: unexpected argument: $1"
    print -u2 -r -- 'Usage: fanprofile'
    return 1
  fi

  local platform_profile_file=/sys/firmware/acpi/platform_profile
  local platform_choices_file=/sys/firmware/acpi/platform_profile_choices
  local asus_profile_file=/sys/devices/platform/asus-nb-wmi/fan_boost_mode
  local raw profile role source choices meta

  if [ -r "$platform_profile_file" ]; then
    raw=$(<"$platform_profile_file")
    if _ui_plain_mode; then
      printf '%s (platform_profile)\n' "$raw"
      return 0
    fi

    role=$(_ui_profile_role "$raw")
    source='platform_profile'
    [ -r "$platform_choices_file" ] && choices=$(<"$platform_choices_file")

    _ui_title_line 'Fan Profile' "$source" "$role" '󰈐' '*'
    _ui_panel_prefix
    _ui_icon '󰈐' '*'
    print -nr -- ' '
    _ui_badge "$raw" "$role"
    print ''
    [ -n "$choices" ] && _ui_panel_kv 'Choices' "$choices" muted text
    _ui_section_break
    print -nr -- '  '
    _ui_color muted
    print -r -- 'Kernel platform profile interface'
    _ui_reset
    return 0
  fi

  if [ -r "$asus_profile_file" ]; then
    raw=$(<"$asus_profile_file")
    case $raw in
      0) profile="normal" ;;
      1) profile="overboost" ;;
      2) profile="silent" ;;
      *)
        print -u2 -r -- "fanprofile: unknown ASUS fan profile value: $raw"
        return 1
        ;;
    esac

    if _ui_plain_mode; then
      printf '%s (fan_boost_mode=%s)\n' "$profile" "$raw"
      return 0
    fi

    role=$(_ui_profile_role "$profile")
    meta="fan_boost_mode=${raw}"
    _ui_title_line 'Fan Profile' 'ASUS WMI fallback' "$role" '󰈐' '*'
    _ui_panel_prefix
    _ui_icon '󰈐' '*'
    print -nr -- ' '
    _ui_badge "$profile" "$role"
    print ''
    _ui_panel_kv 'Source' 'fan_boost_mode' muted text
    _ui_panel_kv 'Raw' "$raw" muted text
    _ui_section_break
    print -nr -- '  '
    _ui_color muted
    print -r -- "$meta"
    _ui_reset
    return 0
  fi

  if _ui_plain_mode; then
    print -u2 -r -- 'fanprofile: no supported laptop performance profile interface found'
  else
    _ui_title_line 'Fan Profile' 'unsupported host' warning '󰈐' '*'
    _ui_panel_kv 'Status' 'No supported laptop performance profile interface found' muted text
    _ui_section_break
    print -nr -- '  '
    _ui_color muted
    print -r -- 'Checked platform_profile and ASUS fan_boost_mode'
    _ui_reset
  fi
  return 1
}

# Plain ss output from stdin: header first, then TCP rows, then the rest (UDP),
# each group in ss order.
_ports_tcp_first() {
  command -v awk >/dev/null 2>&1 || { command cat; return; }
  command awk '
    NR == 1 { print; next }
    $1 ~ /^tcp/ { tcp[++tcp_count] = $0; next }
    { other[++other_count] = $0 }
    END {
      for (i = 1; i <= tcp_count; i++) print tcp[i]
      for (i = 1; i <= other_count; i++) print other[i]
    }
  '
}

# Show listening ports and owning processes
ports() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: ports [port|process]'
      print 'Show the listening sockets and the processes that use them. TCP is first.'
      print 'A number shows only that port. Other text filters by process name.'
      print 'If you do not have permission to see a process, ports shows - as its name.'
      return 0
      ;;
  esac
  if (( $# > 1 )); then
    print -u2 -r -- 'ports: too many arguments'
    print -u2 -r -- 'Usage: ports [port|process]'
    return 1
  fi

  local filter=${1:-} output header parsed line netid state state_role port address process pid pid_text
  local -a lines rows
  local row_delim=$'\t'
  integer width addr_width proc_width missing_owner=0
  local REPLY

  if [[ -z $filter ]] && _ui_plain_mode; then
    # Keep native ss columns, but list TCP before UDP as the rich view does.
    output=$(command ss -tulnp) || return $?
    print -r -- "$output" | _ports_tcp_first
    return 0
  fi

  output=$(command ss -tulnp 2>/dev/null) || {
    command ss -tulnp
    return $?
  }

  if [[ -n $filter ]]; then
    # ENVIRON keeps awk from interpreting escapes in user text.
    output=$(print -r -- "$output" | PORTS_FILTER=$filter command awk '
      NR == 1 { print; next }
      {
        needle = ENVIRON["PORTS_FILTER"]
        if (needle ~ /^[0-9]+$/) {
          port = $5
          sub(/^.*:/, "", port)
          if (port == needle) print
        } else if (match($0, /users:\(\(.*\)\)/)) {
          if (index(tolower(substr($0, RSTART, RLENGTH)), tolower(needle))) print
        }
      }
    ')
    if [[ $output != *$'\n'* ]]; then
      _ui_safe_text_reply "$filter"
      print -u2 -r -- "ports: no listening sockets match '$REPLY'"
      return 1
    fi
    if _ui_plain_mode; then
      print -r -- "$output" | _ports_tcp_first
      return 0
    fi
  fi

  lines=( ${(f)output} )
  for line in "${lines[@]}"; do
    [ -n "${line//[[:space:]]/}" ] || continue
    header=$line
    break
  done

  if [[ $header != *Netid* || $header != *State* || $header != *Recv-Q* || $header != *Local\ Address:Port* || $header != *Process* ]]; then
    print -r -- "$output"
    return 0
  fi

  parsed=$(print -r -- "$output" | command awk '
    NR == 1 || NF == 0 || NF < 5 { next }
    {
      netid = $1
      state = $2
      localaddr = $5
      port = localaddr
      address = localaddr
      proc = "-"
      pid = "-"

      sub(/^.*:/, "", port)
      sub(/:[^:]*$/, "", address)

      rest = $0
      owners = ""
      pids = ""
      while (match(rest, /\("[^"]+",pid=[^,()]+[^)]*\)/)) {
        entry = substr(rest, RSTART, RLENGTH)
        owner = entry
        sub(/^\("/, "", owner)
        sub(/",pid=.*$/, "", owner)
        entry_pid = entry
        sub(/^.*pid=/, "", entry_pid)
        sub(/[,)].*$/, "", entry_pid)

        if (owners != "") owners = owners ", "
        owners = owners owner
        if (pids != "") pids = pids ","
        pids = pids entry_pid

        rest = substr(rest, RSTART + RLENGTH)
      }

      if (owners != "") {
        proc = owners
        pid = pids
      } else if (match($0, /users:\(\(.*\)\)/)) {
        proc = substr($0, RSTART, RLENGTH)
      }

      print netid "\t" state "\t" address "\t" port "\t" proc "\t" pid
    }
  ' | LC_ALL=C command sort -s -t "$row_delim" -k1,1 -k4,4n)

  rows=( ${(f)parsed} )
  (( ${#rows[@]} > 0 )) || {
    print -r -- "$output"
    return 0
  }

  # Identical rows, such as SO_REUSEPORT listeners, render once with a count
  # (ZSH-098). First-seen order keeps the TCP-first, port-sorted layout. A row
  # holds a process name, which any local program chooses, so it is only ever
  # a key expanded outside arithmetic: inside (( )) a subscript is evaluated
  # as code (ZSH-102).
  local -A row_counts
  local -a unique_rows
  local count_text='' times='×'
  integer count_width=0
  for line in "${rows[@]}"; do
    (( ${+row_counts[$line]} )) || unique_rows+=( "$line" )
    row_counts[$line]=$(( ${row_counts[$line]:-0} + 1 ))
  done
  _ui_ascii_mode && times='x'

  _ui_term_width_reply
  width=$REPLY

  local available=$(( width - 42 ))
  (( ${#unique_rows} < ${#rows} )) && count_width=5
  (( available -= count_width ))
  (( available < 20 )) && available=20
  addr_width=$(( available * 3 / 5 ))
  proc_width=$(( available - addr_width ))

  _ui_title_line 'Listening Ports' 'ss -tulnp' accent '󰒋' '*'
  if (( ${#unique_rows} < ${#rows} )); then
    _ui_panel_kv 'Sockets' "${#rows[@]} (${#unique_rows} distinct; repeats shown as ${times}N)" muted text
  else
    _ui_panel_kv 'Sockets' "${#rows[@]}" muted text
  fi
  if [[ -n $filter ]]; then
    _ui_safe_text_reply "$filter"
    _ui_panel_kv 'Filter' "$REPLY" muted text
  fi
  _ui_section_break

  local c_info='' c_success='' c_warning='' c_text='' c_accent='' c_muted='' c_reset='' prefix c_state
  local addr_cell port_cell proc_cell
  _ui_panel_prefix_reply; prefix=$REPLY
  _ui_reset_reply; c_reset=$REPLY
  _ui_color_reply info; c_info=$REPLY
  _ui_color_reply success; c_success=$REPLY
  _ui_color_reply warning; c_warning=$REPLY
  _ui_color_reply text; c_text=$REPLY
  _ui_color_reply accent; c_accent=$REPLY
  _ui_color_reply muted; c_muted=$REPLY

  integer idx
  for (( idx = 1; idx <= ${#unique_rows[@]}; idx++ )); do
    line=${unique_rows[$idx]}
    count_text=''
    (( ${row_counts[$line]} > 1 )) && count_text=" ${c_accent}${times}${row_counts[$line]}${c_reset}"
    netid=${line%%${row_delim}*}
    line=${line#*${row_delim}}
    state=${line%%${row_delim}*}
    line=${line#*${row_delim}}
    address=${line%%${row_delim}*}
    line=${line#*${row_delim}}
    port=${line%%${row_delim}*}
    line=${line#*${row_delim}}
    process=${line%%${row_delim}*}
    pid=${line#*${row_delim}}
    [[ $process == - ]] && missing_owner=1
    # Every field comes from ss text a process name can steer, so each is
    # made safe before it reaches the terminal (ZSH-102 review).
    _ui_safe_text_reply "$process"; process=$REPLY
    _ui_safe_text_reply "$pid"; pid=$REPLY
    _ui_safe_text_reply "$address"; address=$REPLY
    _ui_safe_text_reply "$port"; port=$REPLY
    _ui_safe_text_reply "$netid"; netid=$REPLY
    _ui_safe_text_reply "$state"; state=$REPLY
    case $state in
      LISTEN|UNCONN) c_state=$c_success ;;
      *) c_state=$c_warning ;;
    esac

    _ui_truncate_marker_reply '...' "$addr_width" "$address"
    _ui_pad_reply left "$addr_width" "$REPLY"; addr_cell=$REPLY
    _ui_pad_reply right 5 "$port"; port_cell=$REPLY
    _ui_truncate_marker_reply '...' "$proc_width" "$process"
    _ui_pad_reply left "$proc_width" "$REPLY"; proc_cell=$REPLY
    _ui_truncate_marker_reply '...' 18 "pid=$pid"; pid_text=$REPLY

    print -r -- "${prefix}${c_info}[${c_reset}${netid}${c_info}]${c_reset} ${c_state}[${c_reset}${state}${c_state}]${c_reset} ${c_text}${addr_cell}${c_reset}:${c_accent}${port_cell}${c_reset} ${c_muted}${proc_cell}${c_reset} ${c_muted}${pid_text}${c_reset}${count_text}"
  done

  if (( missing_owner )); then
    _ui_section_break
    print -nr -- '  '
    _ui_color muted
    print -r -- 'To see the processes shown as -, run: sudo ss -tulnp'
    _ui_reset
  fi
  return 0
}

# Show the default forecast over HTTPS
weather() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: weather'
      print 'Get the short default forecast from https://wttr.in.'
      print 'The maximum time is 5 seconds to connect and 15 seconds in total.'
      print 'To change it, set ZSH_HTTP_CONNECT_TIMEOUT and ZSH_HTTP_MAX_TIME in seconds.'
      return 0
      ;;
  esac
  if (( $# > 0 )); then
    print -u2 -r -- "weather: unexpected argument: $1"
    print -u2 -r -- 'Usage: weather'
    return 1
  fi

  local -a timeout_args
  _zsh_http_timeout_args weather || return 1
  timeout_args=( "${reply[@]}" )
  command curl --http1.1 -fsSL "${timeout_args[@]}" -- https://wttr.in || {
    local rc=$?
    print -u2 -r -- "weather: request failed (curl exit $rc)"
    return $rc
  }
}

_myip_is_ipv4() {
  emulate -L zsh

  local part
  local -a parts=( "${(@s:.:)1}" )

  (( ${#parts} == 4 )) || return 1
  for part in "${parts[@]}"; do
    [[ $part == <-> && ${#part} -le 3 && ( $part == 0 || $part != 0* ) ]] || return 1
    (( part <= 255 )) || return 1
  done
}

# RFC 4291 text form: one :: at most, and an optional dotted IPv4 tail. Zone IDs
# never belong on a public address.
_myip_is_ipv6() {
  emulate -L zsh

  local ip=$1 part
  local -a groups
  integer count compressed=0

  [[ $ip == *:* ]] || return 1
  if [[ $ip == *::* ]]; then
    [[ ${ip#*::} != *::* ]] || return 1
    compressed=1
    [[ -z ${ip%%::*} ]] || groups+=( "${(@s/:/)${ip%%::*}}" )
    [[ -z ${ip#*::} ]] || groups+=( "${(@s/:/)${ip#*::}}" )
  else
    groups=( "${(@s/:/)ip}" )
  fi

  count=${#groups}
  # A dotted tail stands in for the last two groups.
  if [[ ${groups[-1]-} == *.* ]]; then
    _myip_is_ipv4 "${groups[-1]}" || return 1
    groups[-1]=()
    (( count++ ))
  fi
  for part in "${groups[@]}"; do
    [[ -n $part && ${#part} -le 4 && $part != *[^0-9A-Fa-f]* ]] || return 1
  done

  if (( compressed )); then
    (( count <= 7 ))
  else
    (( count == 8 ))
  fi
}

# Show public IP address over HTTPS
myip() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: myip'
      print 'Get your public IP address from https://ifconfig.me.'
      print 'The maximum time is 5 seconds to connect and 15 seconds in total.'
      print 'To change it, set ZSH_HTTP_CONNECT_TIMEOUT and ZSH_HTTP_MAX_TIME in seconds.'
      return 0
      ;;
  esac
  if (( $# > 0 )); then
    print -u2 -r -- "myip: unexpected argument: $1"
    print -u2 -r -- 'Usage: myip'
    return 1
  fi

  local endpoint='https://ifconfig.me/ip'
  local ip
  local -a timeout_args
  _zsh_http_timeout_args myip || return 1
  timeout_args=( "${reply[@]}" )

  ip=$(command curl -fsSL "${timeout_args[@]}" -- "$endpoint") || {
    local rc=$?
    print -u2 -r -- "myip: request failed (curl exit $rc)"
    return $rc
  }
  # A captive portal can answer 200 with a page, so only print a real address.
  ip=${ip//$'\r'/}
  if ! _myip_is_ipv4 "$ip" && ! _myip_is_ipv6 "$ip"; then
    print -u2 -r -- 'myip: the response is not an IP address; a login page or a proxy can cause this'
    return 1
  fi
  if _ui_plain_mode; then
    print -r -- "$ip"
    return 0
  fi

  _ui_title_line 'Public IP' 'HTTPS lookup' accent '󰩟' '*'
  print -nr -- '  '
  _ui_color text
  print -nr -- "$ip"
  _ui_reset
  print ''
  _ui_panel_kv 'Source' 'ifconfig.me/ip' muted text
  _ui_section_break
  print -nr -- '  '
  _ui_color muted
  print -r -- 'Use plain mode for scripting'
  _ui_reset
}

# Print PATH entries with rich interactive output and plain pipe-friendly output
path() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: path'
      print 'Show each entry of PATH on its own line.'
      print 'An empty entry stays in the list, because Zsh reads it as the current directory.'
      return 0
      ;;
  esac
  if (( $# > 0 )); then
    print -u2 -r -- "path: unexpected argument: $1"
    print -u2 -r -- 'Usage: path'
    return 1
  fi

  local -a entries
  local entry display_entry shown width index_width path_width REPLY

  entries=( "${(@s/:/)PATH}" )

  if _ui_plain_mode; then
    for entry in "${entries[@]}"; do
      _ui_safe_text "$entry"
    done
    return 0
  fi

  shown=${#entries[@]}
  _ui_term_width_reply
  width=$REPLY
  index_width=4
  path_width=$(( width - index_width - 8 ))
  (( path_width < 20 )) && path_width=20

  _ui_title_line 'PATH Entries' "${#entries[@]} entries" accent '󰉋' '*'
  _ui_section_break

  local c_muted='' c_text='' c_reset='' prefix idx_cell
  _ui_panel_prefix_reply; prefix=$REPLY
  _ui_reset_reply; c_reset=$REPLY
  _ui_color_reply muted; c_muted=$REPLY
  _ui_color_reply text; c_text=$REPLY

  # Later repeats of an entry are dimmed and point at the first (ZSH-098);
  # the shell only ever uses the first.
  local -A first_index
  local note entry_color
  integer idx
  for (( idx = 1; idx <= shown; idx++ )); do
    entry=${entries[$idx]}
    note=''
    entry_color=$c_text
    if (( ${+first_index[x$entry]} )); then
      note="(duplicate of #${first_index[x$entry]})"
      entry_color=$c_muted
    else
      first_index[x$entry]=$idx
    fi
    [ -n "$entry" ] || entry='.'
    _ui_safe_text_reply "$entry"
    display_entry=$REPLY
    if [[ -n $note ]]; then
      _ui_safe_truncate_marker_reply '...' "$(( path_width - ${#note} - 1 ))" "$display_entry"
      display_entry="$REPLY ${note}"
    else
      _ui_safe_truncate_marker_reply '...' "$path_width" "$display_entry"
      display_entry=$REPLY
    fi
    printf -v idx_cell '%*s' "$index_width" "$idx"
    print -r -- "${prefix}${c_muted}${idx_cell}${c_reset} ${entry_color}${display_entry}${c_reset}"
  done

}

_zdoctor_usage() {
  print 'Usage: zdoctor [--network] [--secrets]'
  print ''
  print 'Find problems in the setup of this configuration. zdoctor changes nothing.'
  print ''
  print 'zdoctor examines these items:'
  print '  - The install location, the modules, and completion'
  print '  - The required tools, the optional tools, and the glyphs'
  print '  - The integrations: fzf, zoxide, cgm, npkg, and global aliases'
  print ''
  print 'Options:'
  print '  --network   Also connect to the myip and weather endpoints with curl'
  print '  --secrets   Also ping Secret Service through D-Bus. This does not read a value'
  print '  -h, --help  Show this help text'
}

# Names the first reason output falls back to plain, in the rich-mode check's order.
_zdoctor_output_mode() {
  emulate -L zsh

  if [[ ! -t 1 ]]; then
    REPLY='plain (stdout is not a terminal)'
  elif [[ -z ${TERM:-} || $TERM == dumb ]]; then
    REPLY='plain (TERM is unset or dumb)'
  elif [[ -n ${NO_COLOR:-} ]]; then
    REPLY='plain (NO_COLOR is set)'
  elif ! _ui_locale_is_utf8; then
    REPLY='plain (the locale is not UTF-8)'
  else
    _ui_term_width_reply
    if (( REPLY < 60 )); then
      REPLY='plain (the terminal is narrower than 60 columns)'
    else
      REPLY=rich
    fi
  fi
}

# On-demand setup and integration diagnosis. Reads local state only unless
# the explicit probe flags are given; never edits configuration.
zdoctor() {
  emulate -L zsh

  local arg repo_dir install_base module failures=0 warnings=0
  local fzf_version fzf_minimum current_user
  local -a modules missing_modules fzf_parts minimum_parts
  local -i check_network=0 check_secrets=0

  for arg in "$@"; do
    case $arg in
      --network) check_network=1 ;;
      --secrets) check_secrets=1 ;;
      -h|--help) _zdoctor_usage; return 0 ;;
      --) ;;
      -*)
        _ui_usage_error zdoctor 'zdoctor [--network] [--secrets]' "unknown option: $arg" "$arg" --network --secrets --help
        return 1
        ;;
      *)
        print -u2 -r -- "zdoctor: unexpected argument: $arg"
        _zdoctor_usage >&2
        return 1
        ;;
    esac
  done

  if ! _ui_plain_mode; then
    _ui_title_line 'Doctor' 'shared zsh config' accent $'\U000F04D9' '*'
    _ui_section_break
  fi

  _zdoctor_report() {
    # Local reporting helper; removed before zdoctor returns. Plain output is
    # "<word>: <text>"; rich output adds the panel gutter, a status colour on
    # the word, and wrapping (ZSH-095).
    local level=$1 text=$2
    case $level in
      ok) _ui_panel_kv ok "$text" success text ;;
      warn)
        _ui_panel_kv warning "$text" warning text
        (( warnings++ ))
        ;;
      fail)
        _ui_panel_kv fail "$text" danger text
        (( failures++ ))
        ;;
      note) _ui_panel_kv note "$text" muted muted ;;
    esac
  }

  # The always block removes the helper even after an interrupt or early return.
  {
    repo_dir=${_ZSH_FUNCTIONS_MODULE_DIR:-${HOME:-}/.config/zsh}
    install_base=${HOME:-}/.config/zsh
    if [[ ${repo_dir:A} == ${install_base:A} ]]; then
      _zdoctor_report ok "install location ($repo_dir)"
    else
      _zdoctor_report fail "install location ($repo_dir is not $install_base; move the clone or symlink it there)"
    fi

    modules=( 10-history 20-aliases 25-theme 30-zoxide 40-fzf 50-completion
      55-ui-helpers 60-functions 62-cgm 65-help 66-compdefs 70-globals 80-tips )
    missing_modules=()
    for module in "${modules[@]}"; do
      if [[ $module == 62-cgm ]] && ! command -v secret-tool >/dev/null 2>&1; then
        continue
      fi
      [[ -r $install_base/$module.zsh ]] || missing_modules+=("$module.zsh")
    done
    if (( ${#missing_modules[@]} == 0 )); then
      _zdoctor_report ok 'all expected modules are readable'
    else
      _zdoctor_report fail "unreadable modules (startup skips them): ${(j:, :)missing_modules}"
    fi

    if (( $+functions[compdef] )); then
      if (( ${+_comps[zhelp]} )); then
        _zdoctor_report ok 'completion is ready (compinit ran; custom completions registered)'
      else
        _zdoctor_report warn 'compinit ran but custom completions are not registered; restart the shell'
      fi
    else
      _zdoctor_report warn 'compinit has not run; add `autoload -Uz compinit && compinit -i` before sourcing init.zsh for Tab completion'
    fi

    for module in zsh git curl ss lsd zoxide; do
      if command -v $module >/dev/null 2>&1; then
        _zdoctor_report ok "required tool: $module"
      else
        _zdoctor_report fail "required tool missing: $module (see scripts/check-deps.sh for install hints)"
      fi
    done
    fzf_minimum=${_FZF_MIN_VERSION:-0.68.0}
    # A PATH search: an fzf alias or function must not stand in for the binary.
    if builtin whence -p fzf >/dev/null 2>&1; then
      fzf_version=$(command fzf --version 2>/dev/null) || fzf_version=''
      fzf_version=${${fzf_version%% *}:-}
      if [[ $fzf_version == <->.<-> || $fzf_version == <->.<->.<-> ]]; then
        fzf_parts=( "${(@s:.:)fzf_version}" 0 )
        minimum_parts=( "${(@s:.:)fzf_minimum}" 0 0 )
        if (( fzf_parts[1] != minimum_parts[1] ? fzf_parts[1] > minimum_parts[1] :
              fzf_parts[2] != minimum_parts[2] ? fzf_parts[2] > minimum_parts[2] :
              fzf_parts[3] >= minimum_parts[3] )); then
          _zdoctor_report ok "required tool: fzf $fzf_version (minimum $fzf_minimum)"
        else
          _zdoctor_report fail "fzf $fzf_version is older than the $fzf_minimum minimum"
        fi
      else
        _zdoctor_report fail "cannot read the fzf version (minimum $fzf_minimum)"
      fi
    else
      _zdoctor_report fail "required tool missing: fzf (minimum $fzf_minimum)"
    fi

    for module in tree rg jq secret-tool gdbus setsid nix; do
      if command -v $module >/dev/null 2>&1; then
        _zdoctor_report ok "optional tool: $module"
      else
        _zdoctor_report warn "optional tool missing: $module (only the functions that use it are unavailable)"
      fi
    done
    if command -v bat >/dev/null 2>&1 || command -v batcat >/dev/null 2>&1; then
      _zdoctor_report ok 'optional tool: bat/batcat'
    else
      _zdoctor_report warn 'optional tool missing: bat/batcat (peek and previews use sed)'
    fi
    if command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1; then
      _zdoctor_report ok 'optional tool: fd/fdfind'
    else
      _zdoctor_report warn 'optional tool missing: fd/fdfind (ff uses find)'
    fi

    if (( $+functions[_zsh_theme_resolve_glyph_tier] )); then
      if _zsh_theme_resolve_glyph_tier "${ZSH_UI_GLYPHS:-auto}"; then
        _zdoctor_report ok "glyphs resolve to $REPLY (ZSH_UI_GLYPHS=${ZSH_UI_GLYPHS:-auto}${NO_NERD_FONT:+, NO_NERD_FONT is set})"
      else
        _zdoctor_report fail "ZSH_UI_GLYPHS=${ZSH_UI_GLYPHS:-auto} is invalid (use auto, nerd, unicode, or ascii)"
      fi
    else
      _zdoctor_report warn 'glyph resolver is not loaded yet; run `ztheme list` to load it'
    fi

    case ${_FZF_STATE:-unchecked} in
      blocked)
        _zdoctor_report fail "fzf integration state: blocked (found: ${_FZF_FOUND:-not checked}); repair the reported problem and restart the shell"
        ;;
      ready)
        _zdoctor_report ok "fzf integration state: ready (found: ${_FZF_FOUND:-not checked})"
        ;;
      unchecked)
        _zdoctor_report note 'fzf integration state: unchecked (not initialized in this shell; check a normal interactive shell)'
        ;;
      *)
        _zdoctor_report warn "fzf integration state: ${_FZF_STATE} (unrecognized state; restart the shell)"
        ;;
    esac
    if command -v zoxide >/dev/null 2>&1; then
      if (( $+functions[zi] )); then
        _zdoctor_report ok 'zoxide integration is ready'
      else
        _zdoctor_report warn 'zoxide is installed but zi is unavailable; restart the shell'
      fi
    else
      _zdoctor_report warn 'zoxide is not installed; z and zi stay unavailable'
    fi
    if (( $+functions[cgm] )); then
      _zdoctor_report ok 'cgm is defined (secret-tool was present at startup)'
    elif command -v secret-tool >/dev/null 2>&1; then
      _zdoctor_report warn 'secret-tool is installed but cgm is undefined; restart the shell'
    else
      _zdoctor_report warn 'cgm is unavailable (secret-tool is not installed)'
    fi
    if (( $+functions[npkg] )); then
      _zdoctor_report ok 'npkg is defined'
    elif command -v nix >/dev/null 2>&1; then
      _zdoctor_report warn 'nix is installed but npkg is undefined; restart the shell'
    else
      _zdoctor_report warn 'npkg is unavailable (nix is not installed)'
    fi
    if (( ${+galiases[G]} )); then
      _zdoctor_report ok 'global aliases are enabled (ZSH_GLOBAL_ALIASES=1)'
    else
      _zdoctor_report note 'global aliases are disabled; export ZSH_GLOBAL_ALIASES=1 before startup to enable them'
    fi
    _zdoctor_output_mode
    _zdoctor_report note "output mode: $REPLY"

    if (( check_network )); then
      if ! command -v curl >/dev/null 2>&1; then
        _zdoctor_report fail 'curl is missing so network endpoints cannot be checked'
      elif ! _zsh_http_timeout_args zdoctor; then
        _zdoctor_report fail 'network timeouts are invalid (fix ZSH_HTTP_CONNECT_TIMEOUT or ZSH_HTTP_MAX_TIME)'
      else
        if command curl -fsS "${reply[@]}" -o /dev/null https://ifconfig.me/ip 2>/dev/null; then
          _zdoctor_report ok 'myip endpoint is reachable (https://ifconfig.me/ip)'
        else
          _zdoctor_report fail 'myip endpoint is unreachable (https://ifconfig.me/ip)'
        fi
        if command curl -fsS "${reply[@]}" -o /dev/null 'https://wttr.in/?format=3' 2>/dev/null; then
          _zdoctor_report ok 'weather endpoint is reachable (https://wttr.in/)'
        else
          _zdoctor_report fail 'weather endpoint is unreachable (https://wttr.in/)'
        fi
      fi
    else
      _zdoctor_report note 'network endpoints not checked (use --network to check myip and weather)'
    fi

    if (( check_secrets )); then
      if ! command -v secret-tool >/dev/null 2>&1; then
        _zdoctor_report fail 'secret-tool is not installed'
      elif ! command -v gdbus >/dev/null 2>&1; then
        _zdoctor_report warn 'gdbus is missing, so Secret Service reachability cannot be checked'
      # Peer.Ping reaches the service without unlocking, searching, or reading items.
      elif command gdbus call --session --dest org.freedesktop.secrets \
          --object-path /org/freedesktop/secrets \
          --method org.freedesktop.DBus.Peer.Ping --timeout 5 >/dev/null 2>&1; then
        _zdoctor_report ok 'Secret Service is reachable; no credential values were retrieved'
      else
        _zdoctor_report fail 'Secret Service is unreachable; no credential values were requested'
      fi
    else
      _zdoctor_report note 'Secret Service not checked (use --secrets to check it)'
    fi

    if (( failures > 0 )); then
      print -r -- "zdoctor: $failures failure(s), $warnings warning(s)"
      return 1
    fi
    print -r -- "zdoctor: healthy ($warnings warning(s))"
    return 0
  } always {
    (( $+functions[_zdoctor_report] )) && unfunction _zdoctor_report
  }
}

# A deliberately small, non-identifying machine comparison format.
_zmachine_snapshot() {
  emulate -L zsh
  setopt extendedglob
  local LC_ALL=C key value tool revision=unknown
  local -A fields
  if command -v git >/dev/null 2>&1; then
    revision=$(command git -C "${_ZSH_FUNCTIONS_MODULE_DIR:-${HOME:-}/.config/zsh}" rev-parse --verify HEAD 2>/dev/null) || revision=unknown
    [[ $revision == [0-9a-f]## && ( ${#revision} == 40 || ${#revision} == 64 ) ]] || revision=unknown
  fi
  fields=(format 1 config.revision "$revision" zsh.version "$ZSH_VERSION"
    os "${OSTYPE:-unknown}" arch "${MACHTYPE:-unknown}"
    theme.ui "${_ZSH_UI_ACTIVE_THEME:-terminal}" theme.fzf "${_ZSH_FZF_ACTIVE_THEME:-terminal}")
  for tool in zsh git curl ss lsd zoxide fzf bat batcat tree fd fdfind rg jq secret-tool gdbus setsid nix nix-collect-garbage checkupdates fakeroot; do
    value=missing
    command -v "$tool" >/dev/null 2>&1 && value=available
    fields[tool.$tool]=$value
  done
  for key in ${(ok)fields}; do
    value=$fields[$key]
    # Never emit paths, control characters or arbitrary theme setting contents.
    [[ -n $value && $value != *[^a-zA-Z0-9._+-]* ]] || value=unknown
    print -r -- "$key=$value"
  done
}

_zmachine_usage() {
  print -r -- 'Usage: zmachine [show] | snapshot | compare FILE | --help'
  print -r -- 'Compare the shell setup of two machines. Use a snapshot from the other machine.'
  print -r -- ''
  print -r -- 'Commands:'
  print -r -- '  show          Show the system, versions, themes, and tools (default)'
  print -r -- '  snapshot      Print the same data as key=value lines. Save them in a file'
  print -r -- '  compare FILE  Compare a saved snapshot with this shell'
  print -r -- ''
  print -r -- 'Options:'
  print -r -- '  -h, --help    Show this help text'
  print -r -- ''
  print -r -- 'In the result of compare, - shows the saved value and + shows the current value.'
  print -r -- 'Exit status: 0 = no difference, 1 = differences, 2 = invalid input.'
}

zmachine() {
  emulate -L zsh
  setopt extendedglob
  local action=${1:-show} line key value current
  local -A saved now
  local -i changed=0 count=0
  case $action in
    -h|--help) (( $# == 1 )) || { _zmachine_usage >&2; return 2; }; _zmachine_usage; return 0 ;;
    show|snapshot) (( $# <= 1 )) || { _zmachine_usage >&2; return 2; } ;;
    compare) (( $# == 2 )) && [[ -f $2 && -r $2 ]] || { print -u2 -r -- 'zmachine: compare requires a readable regular snapshot file'; return 2; } ;;
    *) _zmachine_usage >&2; return 2 ;;
  esac
  current=$(_zmachine_snapshot) || return 2
  for line in "${(@f)current}"; do
    now[${line%%=*}]=${line#*=}
  done
  if [[ $action == snapshot ]]; then
    print -r -- "$current"
  elif [[ $action == show ]]; then
    print -r -- 'Machine summary'
    print -r -- "OS / architecture: $now[os] / $now[arch]"
    print -r -- "Zsh: $now[zsh.version]"
    print -r -- "Config revision: $now[config.revision]"
    print -r -- "Themes: UI $now[theme.ui], fzf $now[theme.fzf]"
    local -a available missing
    for key in ${(ok)now}; do
      [[ $key == tool.* ]] || continue
      if [[ $now[$key] == available ]]; then
        available+=( "${key#tool.}" )
      else
        missing+=( "${key#tool.}" )
      fi
    done
    print -r -- "Available: ${available[*]:-none}"
    print -r -- "Missing (including alternatives): ${missing[*]:-none}"
    return 0
  else
    while IFS= read -r line || [[ -n $line ]]; do
      (( ++count > 100 )) && { print -u2 -r -- 'zmachine: invalid snapshot'; return 2; }
      key=${line%%=*}; value=${line#*=}
      if [[ $line != *=* || -z $value || $value == *[^a-zA-Z0-9._+-]* || -z ${now[$key]-} || -n ${saved[$key]-} ]]; then
        print -u2 -r -- 'zmachine: invalid snapshot'; return 2
      fi
      saved[$key]=$value
    done < "$2"
    if (( ${#saved} != ${#now} )) || [[ ${saved[format]-} != 1 ]]; then
      print -u2 -r -- 'zmachine: invalid snapshot schema'; return 2
    fi
    for key in ${(ok)now}; do
      if [[ $saved[$key] != $now[$key] ]]; then
        print -rl -- "- $key=$saved[$key]" "+ $key=$now[$key]"
        changed=1
      fi
    done
    (( changed )) || print -r -- 'zmachine: snapshots match'
    return $changed
  fi
}
