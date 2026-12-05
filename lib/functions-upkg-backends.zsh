# Trusted lazy upkg-backends implementations; loaded by functions-catalogue.zsh.

_upkg_run_search_apt() {
  emulate -L zsh

  local output diagnostic rc line header rest
  local current_name='' current_version='' current_desc=''
  local -a rows

  _upkg_search_progress apt ''
  LC_ALL=C _upkg_capture_query apt search --names-only -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?
  output=$(print -r -- "$output" | sed '/^WARNING: apt does not have a stable CLI interface\./d;/^Sorting\.\.\.$/d;/^Full Text Search\.\.\.$/d')
  if (( rc != 0 )); then
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'apt search failed'
    return 1
  fi

  # Parser helpers return in REPLY; keep that scratch out of caller state.
  () {
    local REPLY
    for line in ${(f)output}; do
      [ -n "$line" ] || continue

      if [[ $line == [[:space:]]* ]]; then
        if [ -n "$current_name" ] && [ -z "$current_desc" ]; then
          _upkg_search_trim_reply "$line"
          current_desc=$REPLY
        fi
        continue
      fi

      if [ -n "$current_name" ]; then
        rows+=("${current_name}"$'\t'"${current_version}"$'\t'"${current_desc}")
      fi

      header=${line%% *}
      rest=${line#"$header"}
      rest=${rest# }
      current_name=''; current_version=''; current_desc=''
      [[ $header == */* && $rest != "$line" && -n $rest ]] || continue
      [[ $header =~ '^[[:alnum:]][[:alnum:]+.:_-]*/[^[:space:]]+$' ]] || continue
      current_name=${header%%/*}
      current_version=${rest%% *}
    done
  }

  if [ -n "$current_name" ]; then
    rows+=("${current_name}"$'\t'"${current_version}"$'\t'"${current_desc}")
  fi

  _upkg_finish_search_results apt "${rows[@]}"
}

# DNF5 reports repository loading on stderr for every query, even from cache.
# Only a finished block is progress; an unfinished one may explain a problem.
_upkg_dnf_drop_progress_reply() {
  emulate -L zsh

  local line
  local -a kept
  integer inside=0

  for line in "${(@f)1}"; do
    if (( inside )); then
      [[ $line == 'Repositories loaded.' ]] && inside=0
    elif [[ $line == 'Updating and loading repositories:' ]]; then
      inside=1
    else
      kept+=( "$line" )
    fi
  done
  if (( inside )); then
    REPLY=$1
  else
    REPLY=${(F)kept}
  fi
}

_upkg_run_search_dnf() {
  emulate -L zsh

  local output diagnostic rc line name version query combined
  local -a rows fields query_patterns
  for query in "$@"; do
    query_patterns+=("*${query}*")
  done

  _upkg_search_progress dnf ''
  # Quiet DNF5 suppresses its no-match diagnostic, making status 1 ambiguous.
  LC_ALL=C _upkg_capture_query dnf --color=never list --available "${query_patterns[@]}"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    combined="${output}"$'\n'"${diagnostic}"
    # Both DNF generations use status 1 for a valid empty list.
    if (( rc == 1 )); then
      for line in ${(f)combined}; do
        if [[ $line == 'No matches found.' || $line == 'No matching Packages to list' || $line == 'Error: No matching Packages to list' ]]; then
          _upkg_finish_search_results dnf
          return 0
        fi
      done
    fi
    [[ -z $output ]] || print -r -- "$output"
    [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
    _upkg_set_last_result 'failed' 'dnf list --available failed'
    return 1
  fi
  # Parser helpers return in REPLY; keep that scratch out of caller state.
  () {
    local REPLY
    _upkg_dnf_drop_progress_reply "$diagnostic"
    [[ -z $REPLY ]] || print -u2 -r -- "$REPLY"
  }

  for line in ${(f)output}; do
    fields=( ${(z)line} )
    (( ${#fields[@]} == 3 )) || continue
    name=${fields[1]}
    version=${fields[2]}
    # name.arch + EVR + repository: reject headers and progress as package data.
    [[ $name =~ '^[[:alnum:]_+.-]+\.[[:alnum:]_]+$' ]] || continue
    rows+=("${name}"$'\t'"${version}"$'\t')
  done
  _upkg_finish_search_results dnf "${rows[@]}"
}

_upkg_run_search_pacman() {
  emulate -L zsh

  local output diagnostic rc line header rest name version desc=''
  local -a rows

  _upkg_search_progress pacman ''
  LC_ALL=C _upkg_capture_query pacman --color never -Ss -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    if (( rc == 1 )) && [[ -z $output && -z $diagnostic ]]; then
      _upkg_finish_search_results pacman
      return 0
    fi
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'pacman -Ss failed'
    return 1
  fi

  # Inline whitespace collapse and glob validation avoid per-line regex and
  # function-call overhead on large repository search results.
  () {
    setopt localoptions extendedglob
    local repo
    for line in ${(f)output}; do
      [[ -n $line ]] || continue

      if [[ $line == [[:space:]]* ]]; then
        if (( ${#rows[@]} > 0 )); then
          desc=${line//$'\r'/}
          desc=${desc//[$'\n'$'\t' ]##/ }
          desc=${desc# }
          desc=${desc% }
          if [[ -n $desc ]]; then
            if [[ ${rows[-1]} == *$'\t' ]]; then
              rows[-1]+=$desc
            else
              rows[-1]+=" $desc"
            fi
          fi
        fi
        continue
      fi

      header=${line%% *}
      rest=${line#"$header"}
      rest=${rest# }
      [[ $header == */* && -n $rest && $rest != "$line" ]] || continue
      repo=${header%%/*}
      name=${header#*/}
      [[ -n $repo && -n $name && $repo != *[^[:alnum:]_.+-]* && $name != *[^[:alnum:]_@.+:-]* ]] || continue
      version=${rest%% *}
      rows+=("${name}"$'\t'"${version}"$'\t')
    done
  }

  _upkg_finish_search_results pacman "${rows[@]}"
}

_upkg_run_search_paru() {
  emulate -L zsh

  local output diagnostic rc line header rest name version desc=''
  local -a rows

  _upkg_search_progress paru ''
  LC_ALL=C _upkg_capture_query paru --color never -Ss -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    if (( rc == 1 )) && [[ -z $output && -z $diagnostic ]]; then
      _upkg_finish_search_results paru
      return 0
    fi
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'paru -Ss failed'
    return 1
  fi

  # Inline whitespace collapse and glob validation avoid per-line regex and
  # function-call overhead on large repository search results.
  () {
    setopt localoptions extendedglob
    local repo
    for line in ${(f)output}; do
      [[ -n $line ]] || continue

      if [[ $line == [[:space:]]* ]]; then
        if (( ${#rows[@]} > 0 )); then
          desc=${line//$'\r'/}
          desc=${desc//[$'\n'$'\t' ]##/ }
          desc=${desc# }
          desc=${desc% }
          if [[ -n $desc ]]; then
            if [[ ${rows[-1]} == *$'\t' ]]; then
              rows[-1]+=$desc
            else
              rows[-1]+=" $desc"
            fi
          fi
        fi
        continue
      fi

      header=${line%% *}
      rest=${line#"$header"}
      rest=${rest# }
      [[ $header == */* && -n $rest && $rest != "$line" ]] || continue
      repo=${header%%/*}
      name=${header#*/}
      [[ -n $repo && -n $name && $repo != *[^[:alnum:]_.+-]* && $name != *[^[:alnum:]_@.+:-]* ]] || continue
      version=${rest%% *}
      rows+=("${name}"$'\t'"${version}"$'\t')
    done
  }

  _upkg_finish_search_results paru "${rows[@]}"
}

_upkg_run_search_brew() {
  emulate -L zsh

  local output diagnostic combined rc line candidate meta version
  local info_limit=50 formula_total=0 cask_total=0
  local -a formulae casks formulae_for_info casks_for_info rows tokens
  local -A formula_wanted cask_wanted

  _upkg_search_progress brew 'formulae'
  LC_ALL=C HOMEBREW_NO_AUTO_UPDATE=1 _upkg_capture_query brew search --formula -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  combined="${output}"$'\n'"${diagnostic}"
  _upkg_check_interrupt "$rc" || return $?
  if (( rc != 0 )); then
    if (( rc != 1 )) || [[ $combined != *'No formulae found'* && $combined != *'No formulae or casks found'* ]]; then
      [ -n "$output" ] && print -r -- "$output"
      _upkg_set_last_result 'failed' 'brew search --formula failed'
      return 1
    fi
  else
    for line in ${(f)output}; do
      [ -n "$line" ] || continue
      [[ $line == '==>'* ]] && continue
      tokens=( ${(z)line} )
      for candidate in "${tokens[@]}"; do
        [[ $candidate =~ '^[[:alnum:]_+.@/-]+$' ]] && formulae+=("$candidate")
      done
    done
  fi

  _upkg_search_progress brew 'casks'
  LC_ALL=C HOMEBREW_NO_AUTO_UPDATE=1 _upkg_capture_query brew search --cask -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  combined="${output}"$'\n'"${diagnostic}"
  _upkg_check_interrupt "$rc" || return $?
  if (( rc != 0 )); then
    if (( rc != 1 )) || [[ $combined != *'No casks found'* && $combined != *'No formulae or casks found'* ]]; then
      [ -n "$output" ] && print -r -- "$output"
      _upkg_set_last_result 'failed' 'brew search --cask failed'
      return 1
    fi
  else
    for line in ${(f)output}; do
      [ -n "$line" ] || continue
      [[ $line == '==>'* ]] && continue
      tokens=( ${(z)line} )
      for candidate in "${tokens[@]}"; do
        [[ $candidate =~ '^[[:alnum:]_+.@/-]+$' ]] && casks+=("$candidate")
      done
    done
  fi

  if (( ${#formulae[@]} == 0 && ${#casks[@]} == 0 )); then
    _upkg_finish_search_results brew
    return 0
  fi

  formula_total=${#formulae[@]}
  cask_total=${#casks[@]}

  for candidate in "${formulae[@]}"; do
    (( ${#formulae_for_info[@]} >= info_limit )) && break
    formulae_for_info+=("$candidate")
    formula_wanted[$candidate]=1
  done
  for candidate in "${casks[@]}"; do
    (( ${#casks_for_info[@]} >= info_limit )) && break
    casks_for_info+=("$candidate")
    cask_wanted[$candidate]=1
  done

  if (( formula_total > info_limit )); then
    print -u2 -- "upkg: Homebrew formula search returned $formula_total matches; showing first $info_limit; refine the query for more specific results"
  fi
  if (( cask_total > info_limit )); then
    print -u2 -- "upkg: Homebrew cask search returned $cask_total matches; showing first $info_limit; refine the query for more specific results"
  fi

  if (( ${#formulae_for_info[@]} > 0 )); then
    _upkg_search_progress brew 'formula info'
    LC_ALL=C HOMEBREW_NO_AUTO_UPDATE=1 _upkg_capture_query brew info --formula "${formulae_for_info[@]}"
    rc=$?
    _upkg_search_progress_clear
    output=$_UPKG_QUERY_STDOUT
    diagnostic=$_UPKG_QUERY_STDERR
    [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
    _upkg_check_interrupt "$rc" || return $?
    if (( rc != 0 )); then
      [ -n "$output" ] && print -r -- "$output"
      _upkg_set_last_result 'failed' 'brew info failed'
      return 1
    fi

    # Parser helpers return in REPLY; keep that scratch out of caller state.
    () {
      local REPLY
      for line in ${(f)output}; do
        [ -n "$line" ] || continue
        _upkg_brew_name_from_header_reply "$line"
        candidate=$REPLY
        if [ -z "${formula_wanted[$candidate]}" ]; then
          continue
        fi

        meta=${line#*: }
        _upkg_brew_version_from_header_reply "$meta"
        version=$REPLY
        rows+=("${candidate}"$'\t'"${version}"$'\t'"formula")
      done
    }
  fi

  if (( ${#casks_for_info[@]} > 0 )); then
    _upkg_search_progress brew 'cask info'
    LC_ALL=C HOMEBREW_NO_AUTO_UPDATE=1 _upkg_capture_query brew info --cask "${casks_for_info[@]}"
    rc=$?
    _upkg_search_progress_clear
    output=$_UPKG_QUERY_STDOUT
    diagnostic=$_UPKG_QUERY_STDERR
    [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
    _upkg_check_interrupt "$rc" || return $?
    if (( rc != 0 )); then
      [ -n "$output" ] && print -r -- "$output"
      _upkg_set_last_result 'failed' 'brew info failed'
      return 1
    fi

    # Parser helpers return in REPLY; keep that scratch out of caller state.
    () {
      local REPLY
      for line in ${(f)output}; do
        [ -n "$line" ] || continue
        _upkg_brew_name_from_header_reply "$line"
        candidate=$REPLY
        if [ -z "${cask_wanted[$candidate]}" ]; then
          continue
        fi

        meta=${line#*: }
        _upkg_brew_version_from_header_reply "$meta"
        version=$REPLY
        rows+=("${candidate}"$'\t'"${version}"$'\t'"cask")
      done
    }
  fi

  _upkg_finish_search_results brew "${rows[@]}"
}

_upkg_run_search_flatpak() {
  emulate -L zsh

  local output diagnostic combined rc line app version name description display_name
  local -a rows fields

  _upkg_search_progress flatpak ''
  LC_ALL=C _upkg_capture_query flatpak search --columns=application,version,name,description -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  combined="${output}"$'\n'"${diagnostic}"
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    if (( rc == 1 )) && [[ $combined == *'No matches found'* ]]; then
      _upkg_finish_search_results flatpak
      return 0
    fi
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'flatpak search failed'
    return 1
  fi

  # Parser helpers return in REPLY; keep that scratch out of caller state.
  () {
    local REPLY
    for line in ${(f)output}; do
      fields=("${(@ps:\t:)line}")
      (( ${#fields} >= 4 )) || continue
      app=$fields[1]; version=$fields[2]; name=$fields[3]; description=$fields[4]
      [[ $app =~ '^[[:alnum:]_-]+(\.[[:alnum:]_-]+){2,}$' ]] || continue
      _upkg_search_trim_reply "$name"
      display_name=$REPLY
      _upkg_search_trim_reply "$description"
      description=$REPLY
      if [ -n "$display_name" ] && [ "$display_name" != "$app" ]; then
        if [ -n "$description" ]; then
          description="${display_name} - ${description}"
        else
          description=$display_name
        fi
      fi
      rows+=("${app}"$'\t'"${version}"$'\t'"${description}")
    done
  }

  _upkg_finish_search_results flatpak "${rows[@]}"
}

# Evaluating nixpkgs warns about its own deprecated attributes: dozens of lines
# nobody searching can act on, printed only when the evaluation is not cached.
_upkg_nix_drop_evaluation_warnings_reply() {
  emulate -L zsh

  local line
  local -a kept
  integer dropping=0

  for line in "${(@f)1}"; do
    if [[ $line == 'evaluation warning:'* ]]; then
      dropping=1
      continue
    fi
    (( dropping )) && [[ $line == [[:space:]]* ]] && continue
    dropping=0
    kept+=( "$line" )
  done
  REPLY=${(F)kept}
}

_upkg_run_search_nix() {
  emulate -L zsh

  local output diagnostic combined output_lower rc line trimmed name version description=''
  local -a rows

  # Use the same fixed experimental flags as _npkg_nix, through native
  # capture so diagnostics cannot become search descriptions.
  _zsh_functions_load_domain nix || {
    _upkg_set_last_result 'failed' 'could not load the Nix domain'
    return 1
  }
  _upkg_search_progress nix ''
  LC_ALL=C _upkg_capture_query nix --extra-experimental-features "nix-command flakes" --quiet search nixpkgs "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  # nix search colours its matches even when stdout is a file, and NO_COLOR does
  # not stop it. sed handles a broad 2 MB result in about 70 ms; a global Zsh
  # substitution did not finish in minutes.
  [[ $output != *$'\e'* ]] || output=$(print -r -- "$output" | LC_ALL=C command sed -E $'s/\e\\[[0-9;]*m//g')
  combined="${output}"$'\n'"${diagnostic}"
  # A real failure keeps every line, since a warning may explain it.
  if (( rc == 0 )) || [[ $rc == 1 && ( ${(L)combined} == *'no packages matched'* || ${(L)combined} == *'no results for'* ) ]]; then
    # Parser helpers return in REPLY; keep that scratch out of caller state.
    () {
      local REPLY
      _upkg_nix_drop_evaluation_warnings_reply "$diagnostic"
      diagnostic=$REPLY
    }
  fi
  if (( rc != 1 )) || [[ ${(L)combined} != *'no packages matched'* && ${(L)combined} != *'no results for'* ]]; then
    [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  fi
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    output_lower=${(L)combined}
    if (( rc == 1 )) && [[ $output_lower == *'no packages matched'* || $output_lower == *'no results for'* ]]; then
      # The summary reports no matches once; keep only unrelated native warnings.
      for line in ${(f)diagnostic}; do
        [[ ${(L)line} == *'no packages matched'* || ${(L)line} == *'no results for'* ]] && continue
        print -u2 -r -- "$line"
      done
      _upkg_finish_search_results nix
      return 0
    fi
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'nix search failed'
    return 1
  fi

  # Parser helpers return in REPLY; keep that scratch out of caller state.
  () {
    local REPLY
    for line in ${(f)output}; do
      [ -n "$line" ] || continue

      if [[ $line == [[:space:]]* ]]; then
        if (( ${#rows[@]} > 0 )); then
          _upkg_search_trim_reply "$line"
          description=$REPLY
          _upkg_append_search_description_reply "${rows[-1]}" "$description"
          rows[-1]=$REPLY
        fi
        continue
      fi

      [[ $line == '* '* && $line == *' ('*')' ]] || continue
      trimmed=$line
      trimmed=${trimmed#\* }
      name=${trimmed%% \(*}
      version=${trimmed##*\(}
      version=${version%\)}
      if [ "$name" = "$trimmed" ] || [ "$version" = "$trimmed" ]; then
        continue
      fi
      # What remains is the name npkg add and nixpkgs# references take.
      name=${name#legacyPackages.*.}
      rows+=("${name}"$'\t'"${version}"$'\t')
    done
  }

  _upkg_finish_search_results nix "${rows[@]}"
}

_upkg_run_search_npm() {
  emulate -L zsh

  local output diagnostic rc line name description author date version
  local -a rows fields
  integer date_index

  _upkg_search_progress npm ''
  LC_ALL=C _upkg_capture_query npm search --parseable --json=false --color=false -- "$@"
  rc=$?
  _upkg_search_progress_clear
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'npm search failed'
    return 1
  fi

  # Parser helpers return in REPLY; keep that scratch out of caller state.
  () {
    local REPLY
    for line in ${(f)output}; do
      fields=("${(@ps:\t:)line}")
      name=${fields[1]-}; description=''; version=''
      [[ $name =~ '^(@[[:alnum:]_.~-]+/)?[[:alnum:]_.~-]+$' ]] || continue
      # npm releases omit empty descriptions/authors in parseable output.
      # Anchor on the publication date followed by a valid package version.
      for date_index in 2 3 4; do
        date=${fields[$date_index]-}
        [[ $date == prehistoric || $date =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' ]] || continue
        version=${fields[$((date_index + 1))]-}
        [[ $version =~ '^[0-9]+\.[0-9]+\.[0-9]+(-[[:alnum:].-]+)?(\+[[:alnum:].-]+)?$' ]] || { version=''; continue; }
        (( date_index > 2 )) && description=${fields[2]-}
        break
      done
      [[ -n $version ]] || continue
      _upkg_search_trim_reply "$description"
      rows+=("${name}"$'\t'"${version}"$'\t'"${REPLY}")
    done
  }

  _upkg_finish_search_results npm "${rows[@]}"
}

_upkg_run_outdated_apt() {
  emulate -L zsh

  local output diagnostic line rc
  local -a packages

  _upkg_print_section apt

  _upkg_inventory_query apt apt list --upgradable
  rc=$?
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?
  output=$(print -r -- "$output" | sed '/^Listing\.\.\.$/d')
  if (( rc != 0 )); then
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'apt list --upgradable failed'
    return 1
  fi

  for line in ${(f)output}; do
    [[ $line == */* ]] || continue
    packages+=("$line")
  done

  if (( ${#packages[@]} == 0 )); then
    print 'No updates available.'
    _upkg_set_last_result 'up to date' ''
    return 0
  fi

  print -l -- "${packages[@]}"
  _upkg_set_last_result 'updates available' ''
}

_upkg_run_outdated_dnf() {
  emulate -L zsh

  local output diagnostic rc REPLY

  _upkg_print_section dnf

  _upkg_inventory_query dnf dnf check-update
  rc=$?
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  if (( rc == 0 || rc == 100 )); then
    _upkg_dnf_drop_progress_reply "$diagnostic"
    diagnostic=$REPLY
  fi
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  case $rc in
    0)
      print 'No updates available.'
      _upkg_set_last_result 'up to date' ''
      ;;
    100)
      [ -n "$output" ] && print -r -- "$output"
      _upkg_set_last_result 'updates available' ''
      ;;
    *)
      [ -n "$output" ] && print -r -- "$output"
      _upkg_set_last_result 'failed' 'dnf check-update failed'
      return 1
      ;;
  esac
}

_upkg_run_outdated_pacman() {
  emulate -L zsh
  setopt localtraps

  local output diagnostic rc database='' query='pacman -Qu'
  local -a _ZSH_QUERY_ROOT_CLEANUP_DIRS=()
  local detail='cached repository metadata; replacements are resolved during upgrade'
  _upkg_print_section pacman

  if command -v checkupdates >/dev/null 2>&1; then
    query='checkupdates'
    detail='fresh separate repository database; replacements are resolved during upgrade'
    print 'Refreshing a separate repository database with checkupdates.'
    database=$(command mktemp -d "${TMPDIR:-/tmp}/upkg-arch.XXXXXX") || {
      _upkg_set_last_result 'failed' 'could not create a separate repository database'
      return 1
    }
    {
      _ZSH_QUERY_ROOT_CLEANUP_DIRS+=( "$database" )
      trap '_upkg_check_interrupt 130; return 130' INT
      trap '_upkg_check_interrupt 143; return 143' TERM
      trap '_upkg_check_interrupt 129; return 129' HUP
      CHECKUPDATES_DB=$database _upkg_inventory_query pacman checkupdates --nocolor
      rc=$?
    } always {
      command rm -rf -- "$database"
    }
    # checkupdates uses 2 for an empty inventory, and 1 for errors.
    if (( rc == 2 )) && [[ -z $_UPKG_QUERY_STDOUT ]]; then
      rc=0
    fi
  else
    print 'Cached repository inventory: install pacman-contrib for fresh checkupdates checks.'
    _upkg_inventory_query pacman pacman -Qu
    rc=$?
  fi
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if [[ $query == 'pacman -Qu' ]] && _upkg_arch_outdated_has_no_updates "$rc" "${output}${diagnostic}"; then
    rc=0
  fi
  if (( rc != 0 )); then
    [[ -z $output ]] || print -r -- "$output"
    _upkg_set_last_result 'failed' "$query failed"
    return 1
  fi
  if [[ -n $output ]]; then
    print -r -- "$output"
    _upkg_set_last_result 'updates available' "$detail"
  else
    print 'No updates available in this inventory.'
    _upkg_set_last_result 'up to date' "$detail"
  fi
}

_upkg_run_outdated_paru() {
  emulate -L zsh

  local output diagnostic rc
  _upkg_print_section paru
  print 'Configured Paru update inventory (repository versions use cached metadata):'
  _upkg_inventory_query paru paru -Qu
  rc=$?
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if _upkg_arch_outdated_has_no_updates "$rc" "${output}${diagnostic}"; then
    print 'No updates available.'
    _upkg_set_last_result 'up to date' ''
    return 0
  fi
  if (( rc != 0 )); then
    [[ -z $output ]] || print -r -- "$output"
    _upkg_set_last_result 'failed' 'paru -Qu failed'
    return 1
  fi
  if [[ -n $output ]]; then
    print -r -- "$output"
    _upkg_set_last_result 'updates available' ''
  else
    print 'No updates available.'
    _upkg_set_last_result 'up to date' ''
  fi
}

_upkg_run_outdated_brew() {
  emulate -L zsh

  local output diagnostic rc

  _upkg_print_section brew

  _upkg_inventory_query brew brew outdated
  rc=$?
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'brew outdated failed'
    return 1
  fi

  if [ -n "$output" ]; then
    print -r -- "$output"
    _upkg_set_last_result 'updates available' ''
  else
    print 'No updates available.'
    _upkg_set_last_result 'up to date' ''
  fi
}

_upkg_run_outdated_flatpak() {
  emulate -L zsh

  local output diagnostic rc

  _upkg_print_section flatpak

  _upkg_inventory_query flatpak flatpak remote-ls --updates --all
  rc=$?
  output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  if (( rc != 0 )); then
    [ -n "$output" ] && print -r -- "$output"
    _upkg_set_last_result 'failed' 'flatpak remote-ls --updates failed'
    return 1
  fi

  if [ -n "$output" ]; then
    print -r -- "$output"
    _upkg_set_last_result 'updates available' ''
  else
    print 'No updates available.'
    _upkg_set_last_result 'up to date' ''
  fi
}

_upkg_run_outdated_nix() {
  emulate -L zsh

  local output diagnostic capture_dir rc state changed unknown
  local -a _ZSH_QUERY_ROOT_CLEANUP_DIRS=()

  _upkg_print_section nix

  if ! command -v jq >/dev/null 2>&1; then
    print 'jq is required for npkg outdated; install jq or run upkg upgrade --only nix.'
    _upkg_set_last_result 'blocked' 'jq is required for nix outdated'
    return 0
  fi

  capture_dir=$(command mktemp -d "${TMPDIR:-/tmp}/upkg-nix-outdated.XXXXXX") || {
    _upkg_set_last_result 'failed' 'could not create temporary storage for npkg outdated'
    return 1
  }
  _ZSH_QUERY_ROOT_CLEANUP_DIRS+=( "$capture_dir" )
  # Invoke in this process: result globals survive, streams stay independent.
  {
    _upkg_search_progress nix '' Checking
    npkg outdated >"$capture_dir/stdout" 2>"$capture_dir/stderr"
    rc=$?
    _upkg_search_progress_clear
    output=$(<"$capture_dir/stdout")
    diagnostic=$(<"$capture_dir/stderr")
  } always {
    command rm -rf -- "$capture_dir"
  }
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  _upkg_check_interrupt "$rc" || return $?

  [ -n "$output" ] && print -r -- "$output"

  state=${_NPKG_OUTDATED_STATE:-partial}
  changed=${_NPKG_OUTDATED_CHANGED:-0}
  unknown=${_NPKG_OUTDATED_UNKNOWN:-0}

  case $state in
    current)
      if (( rc == 0 )); then
        _upkg_set_last_result 'up to date' ''
        return 0
      fi
      ;;
    changed)
      if (( rc == 0 )); then
        _upkg_set_last_result 'updates available' "${changed} change(s) available"
        return 0
      fi
      ;;
    partial)
      _upkg_set_last_result 'failed' "${changed} change(s), ${unknown} unknown"
      return 1
      ;;
  esac

  _upkg_set_last_result 'failed' 'npkg outdated returned inconsistent state'
  return 1
}

_upkg_run_outdated_npm() {
  emulate -L zsh

  local stdout_output stderr_output rc

  _upkg_print_section npm
  LC_ALL=C _upkg_inventory_query npm npm outdated -g --depth=0 --json=false --parseable=false --color=false
  rc=$?
  stdout_output=$_UPKG_QUERY_STDOUT
  stderr_output=$_UPKG_QUERY_STDERR
  [[ -z $stderr_output ]] || print -u2 -r -- "$stderr_output"
  _upkg_check_interrupt "$rc" || return $?

  case $rc in
    0)
      if [ -z "$stdout_output" ]; then
        print 'No updates available.'
        _upkg_set_last_result 'up to date' ''
      elif _upkg_npm_outdated_looks_valid "$stdout_output"; then
        print -r -- "$stdout_output"
        _upkg_set_last_result 'updates available' ''
      else
        print -r -- "$stdout_output"
        _upkg_set_last_result 'failed' 'npm outdated returned unrecognized output'
        return 1
      fi
      ;;
    1)
      if _upkg_npm_diagnostics_are_benign "$stderr_output" && _upkg_npm_outdated_looks_valid "$stdout_output"; then
        print -r -- "$stdout_output"
        _upkg_set_last_result 'updates available' ''
      else
        [ -n "$stdout_output" ] && print -r -- "$stdout_output"
        _upkg_set_last_result 'failed' 'npm outdated -g failed'
        return 1
      fi
      ;;
    *)
      [ -n "$stdout_output" ] && print -r -- "$stdout_output"
      _upkg_set_last_result 'failed' 'npm outdated -g failed'
      return 1
      ;;
  esac
}

_upkg_run_upgrade_apt() {
  emulate -L zsh

  local rc

  _upkg_print_section apt

  if (( ! _UPKG_ALLOW_SUDO )) && ! _upkg_is_root; then
    print 'apt upgrade requires root; rerun with: upkg upgrade --sudo --only apt'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only apt'
    return 0
  fi

  _upkg_require_sudo_command || return 0

  if _upkg_is_root; then
    command apt -o APT::Update::Error-Mode=any update
    rc=$?
    _upkg_check_interrupt "$rc" || return $?
    if (( rc != 0 )); then
      _upkg_set_last_result 'failed' 'apt update failed'
      return 1
    fi
    command apt full-upgrade
  else
    command sudo apt -o APT::Update::Error-Mode=any update
    rc=$?
    _upkg_check_interrupt "$rc" || return $?
    if (( rc != 0 )); then
      _upkg_set_last_result 'failed' 'sudo apt update failed'
      return 1
    fi
    command sudo apt full-upgrade
  fi
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'apt full-upgrade failed'
}

_upkg_run_upgrade_dnf() {
  emulate -L zsh

  local rc

  _upkg_print_section dnf

  if (( ! _UPKG_ALLOW_SUDO )) && ! _upkg_is_root; then
    print 'dnf upgrade requires root; rerun with: upkg upgrade --sudo --only dnf'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only dnf'
    return 0
  fi

  _upkg_require_sudo_command || return 0

  if _upkg_is_root; then
    command dnf upgrade --refresh
  else
    command sudo dnf upgrade --refresh
  fi
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'dnf upgrade --refresh failed'
}

_upkg_run_upgrade_pacman() {
  emulate -L zsh

  local rc

  _upkg_print_section pacman

  if (( ! _UPKG_ALLOW_SUDO )) && ! _upkg_is_root; then
    print 'pacman upgrade requires root; rerun with: upkg upgrade --sudo --only pacman'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only pacman'
    return 0
  fi

  _upkg_require_sudo_command || return 0

  if _upkg_is_root; then
    command pacman -Syu
  else
    command sudo pacman -Syu
  fi
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'pacman -Syu failed'
}

_upkg_run_upgrade_paru() {
  emulate -L zsh

  local rc

  _upkg_print_section paru

  if (( ! _UPKG_ALLOW_SUDO )); then
    print 'paru upgrade requires explicit --sudo opt-in; rerun with: upkg upgrade --sudo --only paru'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only paru'
    return 0
  fi

  command paru -Syu
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'paru -Syu failed'
}

_upkg_run_upgrade_brew() {
  emulate -L zsh

  local rc

  _upkg_print_section brew

  command brew upgrade
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'brew upgrade failed'
}

_upkg_run_upgrade_flatpak() {
  emulate -L zsh

  local rc

  _upkg_print_section flatpak

  command flatpak update
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'flatpak update failed'
}

_upkg_run_upgrade_nix() {
  emulate -L zsh

  local rc

  _upkg_print_section nix

  npkg upgrade
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'npkg upgrade failed'
}

_upkg_run_upgrade_npm() {
  emulate -L zsh

  local prefix rc

  _upkg_print_section npm

  prefix=$(_upkg_npm_prefix) || {
    print 'Failed to determine the npm global prefix.'
    _upkg_set_last_result 'failed' 'could not determine npm global prefix'
    return 1
  }

  if [ ! -d "$prefix" ] || [ ! -w "$prefix" ]; then
    print "npm global prefix '$prefix' is not writable by the current user."
    _upkg_print_npm_prefix_hint
    _upkg_set_last_result 'blocked' 'configure a user-writable npm prefix'
    return 0
  fi

  command npm update -g
  rc=$?
  _upkg_check_interrupt "$rc" || return $?

  _upkg_finish_upgrade_result "$rc" 'npm update -g failed'
}

_upkg_run_clean_apt() {
  emulate -L zsh

  local prefix
  local succeeded=0 failed=0
  local -a failures

  _upkg_print_section apt

  if (( _UPKG_DRY_RUN )); then
    prefix=$(_upkg_cleanup_privilege_prefix)
    _upkg_print_cleanup_phase 'Unused packages'
    print -r -- "preview: ${prefix}apt --simulate autoremove"
    _upkg_run_cleanup_step 'apt autoremove preview failed' apt --simulate autoremove || return $?

    _upkg_print_cleanup_phase 'Package cache'
    print -r -- "would run: ${prefix}apt autoclean"
    (( succeeded++ ))

    _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
    return $?
  fi

  if (( ! _UPKG_ALLOW_SUDO )) && ! _upkg_is_root; then
    print 'apt cleanup requires root; rerun with: upkg clean --sudo --only apt'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only apt'
    return 0
  fi

  _upkg_require_sudo_command || return 0

  _upkg_print_cleanup_phase 'Unused packages'
  if _upkg_is_root; then
    _upkg_run_cleanup_step 'apt autoremove failed' apt autoremove || return $?
  else
    _upkg_run_cleanup_step 'apt autoremove failed' sudo apt autoremove || return $?
  fi

  _upkg_print_cleanup_phase 'Package cache'
  if _upkg_is_root; then
    _upkg_run_cleanup_step 'apt autoclean failed' apt autoclean || return $?
  else
    _upkg_run_cleanup_step 'apt autoclean failed' sudo apt autoclean || return $?
  fi

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_clean_dnf() {
  emulate -L zsh

  local prefix
  local succeeded=0 failed=0
  local -a failures

  _upkg_print_section dnf

  if (( _UPKG_DRY_RUN )); then
    prefix=$(_upkg_cleanup_privilege_prefix)
    _upkg_print_cleanup_phase 'Unused packages'
    print 'preview: dnf --cacheonly repoquery --unneeded'
    _upkg_run_cleanup_step 'dnf cache-only unneeded-package preview failed' dnf --cacheonly repoquery --unneeded || return $?

    _upkg_print_cleanup_phase 'Package cache'
    print -r -- "would run: ${prefix}dnf clean all"
    (( succeeded++ ))

    _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
    return $?
  fi

  if (( ! _UPKG_ALLOW_SUDO )) && ! _upkg_is_root; then
    print 'dnf cleanup requires root; rerun with: upkg clean --sudo --only dnf'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only dnf'
    return 0
  fi

  _upkg_require_sudo_command || return 0

  _upkg_print_cleanup_phase 'Unused packages'
  if _upkg_is_root; then
    _upkg_run_cleanup_step 'dnf autoremove failed' dnf autoremove || return $?
  else
    _upkg_run_cleanup_step 'dnf autoremove failed' sudo dnf autoremove || return $?
  fi

  _upkg_print_cleanup_phase 'Package cache'
  if _upkg_is_root; then
    _upkg_run_cleanup_step 'dnf clean all failed' dnf clean all || return $?
  else
    _upkg_run_cleanup_step 'dnf clean all failed' sudo dnf clean all || return $?
  fi

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_clean_pacman() {
  emulate -L zsh

  local orphan_output diagnostic line rc prefix
  local succeeded=0 failed=0 no_match_diagnostics=1
  local -a failures orphans

  _upkg_print_section pacman

  if (( ! _UPKG_DRY_RUN && ! _UPKG_ALLOW_SUDO )) && ! _upkg_is_root; then
    print 'pacman cleanup requires root; rerun with: upkg clean --sudo --only pacman'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only pacman'
    return 0
  fi

  if (( ! _UPKG_DRY_RUN )); then
    _upkg_require_sudo_command || return 0
  fi

  prefix=$(_upkg_cleanup_privilege_prefix)
  _upkg_print_cleanup_phase 'Unused packages'
  LC_ALL=C _upkg_capture_query pacman -Qtdq
  rc=$?
  orphan_output=$_UPKG_QUERY_STDOUT
  diagnostic=$_UPKG_QUERY_STDERR
  [[ -z $diagnostic ]] || print -u2 -r -- "$diagnostic"
  for line in ${(f)diagnostic}; do
    [[ -z $line || $line == warning:* ]] || no_match_diagnostics=0
  done
  _upkg_check_interrupt "$rc" || return $?
  if (( rc == 0 )); then
    orphans=( ${(f)orphan_output} )
    if (( ${#orphans[@]} == 0 )); then
      print 'No orphaned packages found.'
      (( succeeded++ ))
    elif (( _UPKG_DRY_RUN )); then
      print -r -- "$orphan_output"
      print -r -- "would run: ${prefix}pacman -Rs -- ${(j: :)orphans}"
      (( succeeded++ ))
    else
      if _upkg_is_root; then
        _upkg_run_cleanup_step 'pacman orphan removal failed' pacman -Rs -- "${orphans[@]}" || return $?
      else
        _upkg_run_cleanup_step 'pacman orphan removal failed' sudo pacman -Rs -- "${orphans[@]}" || return $?
      fi
    fi
  elif (( rc == 1 && no_match_diagnostics )) && [ -z "$orphan_output" ]; then
    print 'No orphaned packages found.'
    (( succeeded++ ))
  else
    [ -n "$orphan_output" ] && print -r -- "$orphan_output"
    (( failed++ ))
    failures+=('pacman orphan query failed')
  fi

  _upkg_print_cleanup_phase 'Package cache'
  if (( _UPKG_DRY_RUN )); then
    print -r -- "would run: ${prefix}pacman -Sc"
    (( succeeded++ ))
  else
    if _upkg_is_root; then
      _upkg_run_cleanup_step 'pacman -Sc failed' pacman -Sc || return $?
    else
      _upkg_run_cleanup_step 'pacman -Sc failed' sudo pacman -Sc || return $?
    fi
  fi

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_clean_paru() {
  emulate -L zsh

  local succeeded=0 failed=0
  local -a failures

  _upkg_print_section paru

  if (( _UPKG_DRY_RUN )); then
    _upkg_print_cleanup_phase 'Unused packages'
    print 'would run: paru -c'
    (( succeeded++ ))
    _upkg_print_cleanup_phase 'Package cache'
    print 'would run: paru -Sc'
    (( succeeded++ ))
    _upkg_finish_cleanup_result "$succeeded" "$failed" ''
    return $?
  fi

  if (( ! _UPKG_ALLOW_SUDO )); then
    print 'paru cleanup requires explicit --sudo opt-in; rerun with: upkg clean --sudo --only paru'
    _upkg_set_last_result 'blocked' 'rerun with --sudo --only paru'
    return 0
  fi

  _upkg_print_cleanup_phase 'Unused packages'
  _upkg_run_cleanup_step 'paru -c failed' paru -c || return $?

  _upkg_print_cleanup_phase 'Package cache'
  _upkg_run_cleanup_step 'paru -Sc failed' paru -Sc || return $?

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_clean_brew() {
  emulate -L zsh

  local succeeded=0 failed=0
  local -a failures

  _upkg_print_section brew

  _upkg_print_cleanup_phase 'Unused packages'
  if (( _UPKG_DRY_RUN )); then
    _upkg_run_cleanup_step 'brew autoremove preview failed' brew autoremove --dry-run || return $?
  else
    _upkg_run_cleanup_step 'brew autoremove failed' brew autoremove || return $?
  fi

  _upkg_print_cleanup_phase 'Package cache'
  if (( _UPKG_DRY_RUN )); then
    _upkg_run_cleanup_step 'brew cleanup preview failed' brew cleanup --dry-run || return $?
  else
    _upkg_run_cleanup_step 'brew cleanup failed' brew cleanup || return $?
  fi

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_clean_flatpak() {
  emulate -L zsh

  local succeeded=0 failed=0
  local -a failures

  _upkg_print_section flatpak

  if (( _UPKG_DRY_RUN )); then
    _upkg_print_cleanup_phase 'Unused user refs'
    print 'would run: flatpak uninstall --unused --user'
    (( succeeded++ ))
    _upkg_print_cleanup_phase 'Unused system refs'
    print 'would run: flatpak uninstall --unused --system'
    (( succeeded++ ))
    _upkg_finish_cleanup_result "$succeeded" "$failed" ''
    return $?
  fi

  _upkg_print_cleanup_phase 'Unused user refs'
  _upkg_run_cleanup_step 'flatpak user cleanup failed' flatpak uninstall --unused --user || return $?

  _upkg_print_cleanup_phase 'Unused system refs'
  _upkg_run_cleanup_step 'flatpak system cleanup failed' flatpak uninstall --unused --system || return $?

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_clean_nix() {
  emulate -L zsh

  local succeeded=0 failed=0
  local -a failures

  _upkg_print_section nix

  if ! command -v nix-collect-garbage >/dev/null 2>&1; then
    print 'nix-collect-garbage is required for Nix cleanup; ensure it is installed and available on PATH.'
    _upkg_set_last_result 'failed' 'nix-collect-garbage is not available'
    return 1
  fi

  _upkg_print_cleanup_phase 'Unreachable store objects'
  if (( _UPKG_DRY_RUN )); then
    _upkg_run_cleanup_step 'nix-collect-garbage failed' nix-collect-garbage --dry-run || return $?
  else
    _upkg_run_cleanup_step 'nix-collect-garbage failed' nix-collect-garbage || return $?
  fi

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

_upkg_run_npm_npx_cache_command() {
  emulate -L zsh
  setopt multios

  local action=$1
  local stdout_file='' stderr_file='' stdout_output='' stderr_output=''
  local rc
  integer stdout_fd stderr_fd

  typeset -g _UPKG_NPM_NPX_STDOUT=''
  typeset -g _UPKG_NPM_NPX_STDERR=''
  typeset -g _UPKG_NPM_NPX_DIAGNOSTIC=''

  stdout_file=$(command mktemp "${TMPDIR:-/tmp}/upkg-npm-npx.stdout.XXXXXX") || {
    print -u2 -- 'upkg: could not create temporary output capture for npm npx cache cleanup'
    return 1
  }
  stderr_file=$(command mktemp "${TMPDIR:-/tmp}/upkg-npm-npx.stderr.XXXXXX") || {
    command rm -f -- "$stdout_file"
    print -u2 -- 'upkg: could not create temporary error capture for npm npx cache cleanup'
    return 1
  }

  exec {stdout_fd}>&1 || {
    command rm -f -- "$stdout_file" "$stderr_file"
    return 1
  }
  exec {stderr_fd}>&2 || {
    exec {stdout_fd}>&-
    command rm -f -- "$stdout_file" "$stderr_file"
    return 1
  }

  # Zsh multios duplicate each native stream to its original descriptor and a
  # private diagnostic file, preserving output while allowing capability checks.
  command npm cache npx "$action" >&$stdout_fd >"$stdout_file" 2>&$stderr_fd 2>"$stderr_file"
  rc=$?

  exec {stdout_fd}>&-
  exec {stderr_fd}>&-

  stdout_output=$(<"$stdout_file")
  stderr_output=$(<"$stderr_file")
  _UPKG_NPM_NPX_STDOUT=$stdout_output
  _UPKG_NPM_NPX_STDERR=$stderr_output
  _UPKG_NPM_NPX_DIAGNOSTIC="${stdout_output}"$'\n'"${stderr_output}"
  command rm -f -- "$stdout_file" "$stderr_file"

  return $rc
}

_upkg_npm_npx_cache_unsupported() {
  emulate -L zsh

  local output=${(L)1}

  if [[ $output == *'unknown command'* ||
    $output == *'invalid subcommand'* ||
    $output == *'not a valid npm command'* ]]; then
    return 0
  fi

  if [[ $output == *'usage:'* || $output == *'npm cache usage:'* ]]; then
    [[ $output != *'npm cache npx ls'* && $output != *'npm cache npx rm'* ]]
    return $?
  fi

  return 1
}

_upkg_run_clean_npm() {
  emulate -L zsh

  local output listing line key rc npx_failure_detail
  local npx_unsupported=0 parse_failed=0 verify_failures_before=0
  local succeeded=0 failed=0
  local -a failures npx_keys

  _upkg_print_section npm

  _upkg_print_cleanup_phase 'npx cache'
  if (( _UPKG_DRY_RUN )); then
    _upkg_run_npm_npx_cache_command ls
    rc=$?
    _upkg_check_interrupt "$rc" || return $?
    output=${_UPKG_NPM_NPX_DIAGNOSTIC:-}
    unset _UPKG_NPM_NPX_STDOUT _UPKG_NPM_NPX_STDERR _UPKG_NPM_NPX_DIAGNOSTIC
    _upkg_record_cleanup_result "$rc" 'npx cache preview failed' || return $?
    if (( rc != 0 )) && _upkg_npm_npx_cache_unsupported "$output"; then
      print 'This npm release does not support the npx cache subcommand; upgrade npm to enable npx cache cleanup.'
    fi

    _upkg_print_cleanup_phase 'npm cache'
    print 'would run: npm cache verify'
    (( succeeded++ ))
    _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
    return $?
  fi

  _upkg_run_npm_npx_cache_command ls
  rc=$?
  _upkg_check_interrupt "$rc" || return $?
  output=${_UPKG_NPM_NPX_DIAGNOSTIC:-}
  listing=${_UPKG_NPM_NPX_STDOUT:-}
  unset _UPKG_NPM_NPX_STDOUT _UPKG_NPM_NPX_STDERR _UPKG_NPM_NPX_DIAGNOSTIC

  if (( rc != 0 )); then
    npx_failure_detail='npx cache listing failed'
    if _upkg_npm_npx_cache_unsupported "$output"; then
      npx_unsupported=1
      npx_failure_detail='npx cache cleanup is unsupported'
      print 'This npm release does not support the npx cache subcommand; upgrade npm to enable npx cache cleanup.'
    fi
    _upkg_record_cleanup_result "$rc" "$npx_failure_detail" || return $?
  elif [ -z "$listing" ]; then
    print 'No npx cache entries found.'
    _upkg_record_cleanup_result 0 '' || return $?
  else
    for line in ${(f)listing}; do
      [ -n "$line" ] || continue
      if [[ $line != *:* ]]; then
        parse_failed=1
        break
      fi

      key=${line%%:*}
      case $key in
        ''|-*|*[![:alnum:]_-]*)
          parse_failed=1
          break
          ;;
      esac
      npx_keys+=("$key")
    done

    if (( parse_failed || ${#npx_keys[@]} == 0 )); then
      print -u2 -- 'upkg: could not safely parse npm npx cache keys; no npx entries were removed'
      _upkg_record_cleanup_result 1 'npx cache listing could not be parsed' || return $?
    else
      _upkg_run_cleanup_step 'npx cache cleanup failed' npm cache npx rm "${npx_keys[@]}" || return $?
    fi
  fi

  _upkg_print_cleanup_phase 'npm cache'
  verify_failures_before=$failed
  _upkg_run_cleanup_step 'npm cache verify failed' npm cache verify || return $?
  if (( npx_unsupported && failed == verify_failures_before )); then
    failures[-1]='npx cache cleanup is unsupported; npm cache verified'
  fi

  _upkg_finish_cleanup_result "$succeeded" "$failed" "${(j:; :)failures}"
}

