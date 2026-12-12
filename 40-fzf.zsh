# Shared fzf validation, settings, and bindings.
if (( ! ${+_FZF_MIN_VERSION} )); then
  typeset -gr _FZF_MIN_VERSION='0.68.0'
fi
if (( ! ${+_FZF_CACHE_SCHEMA} )); then
  typeset -gr _FZF_CACHE_SCHEMA='2'
fi
typeset -gA _FZF_VERSION_STATE_BY_PATH
typeset -gA _FZF_VERSION_FOUND_BY_PATH
typeset -gA _FZF_INTEGRATION_STATE_BY_PATH
typeset -gA _FZF_INTEGRATION_REASON_BY_PATH
typeset -gA _FZF_CONFIG_SIGNATURE_BY_PATH
typeset -g _FZF_CHECKED_PATH=${_FZF_CHECKED_PATH:-}
typeset -g _FZF_STATE=${_FZF_STATE:-unchecked}
typeset -g _FZF_FOUND=${_FZF_FOUND:-not checked}
typeset -gi _FZF_STARTUP_DIAGNOSTIC_SHOWN=${_FZF_STARTUP_DIAGNOSTIC_SHOWN:-0}

if (( ! ${+_FZF_USER_OPTS_CAPTURED} )); then
  typeset -g _FZF_INHERITED_DEFAULT_OPTS=${FZF_DEFAULT_OPTS-}
  typeset -g _FZF_INHERITED_CTRL_T_OPTS=${FZF_CTRL_T_OPTS-}
  typeset -g _FZF_INHERITED_CTRL_R_OPTS=${FZF_CTRL_R_OPTS-}
  typeset -g _FZF_INHERITED_ALT_C_OPTS=${FZF_ALT_C_OPTS-}
  typeset -g _FZF_INHERITED_COMPLETION_OPTS=${FZF_COMPLETION_OPTS-}
  typeset -g _FZF_INHERITED_COMPLETION_PATH_OPTS=${FZF_COMPLETION_PATH_OPTS-}
  typeset -g _FZF_INHERITED_COMPLETION_DIR_OPTS=${FZF_COMPLETION_DIR_OPTS-}
  typeset -gi _FZF_USER_OPTS_CAPTURED=1
fi

_fzf_set_state() {
  typeset -g _FZF_CHECKED_PATH=$1
  typeset -g _FZF_STATE=$2
  typeset -g _FZF_FOUND=$3
}

_fzf_diagnostic() {
  print -u2 -r -- "zsh config: fzf ${_FZF_MIN_VERSION} or newer is required (found: ${_FZF_FOUND}). Upgrade fzf and restart the shell."
}

_fzf_startup_diagnostic() {
  (( _FZF_STARTUP_DIAGNOSTIC_SHOWN == 0 )) || return 0
  _FZF_STARTUP_DIAGNOSTIC_SHOWN=1
  _fzf_diagnostic
}

# File and directory preview command for fzf ({} is the selection), as REPLY.
# The command runs in a shell fzf starts, so its tool checks stay command -v.
_fzf_file_preview_command() {
  emulate -L zsh

  if [[ -n ${NO_COLOR:-} ]]; then
    # fzf shell-quotes selection placeholders by default; {q} is the query.
    REPLY='if [[ -d {} ]]; then if command -v lsd >/dev/null 2>&1; then lsd --tree --depth=2 --color=never --group-dirs=first -- {}; elif command -v tree >/dev/null 2>&1; then tree -L 2 -a -- {}; else command ls -la -- {}; fi; elif command -v bat >/dev/null 2>&1; then bat --style=numbers --color=never --line-range=:200 -- {}; elif command -v batcat >/dev/null 2>&1; then batcat --style=numbers --color=never --line-range=:200 -- {}; else sed -n "1,200p;200Q" -- {}; fi'
  else
    REPLY='if [[ -d {} ]]; then if command -v lsd >/dev/null 2>&1; then lsd --tree --depth=2 --color=always --group-dirs=first -- {}; elif command -v tree >/dev/null 2>&1; then tree -L 2 -a -C -- {}; else command ls -la -- {}; fi; elif command -v bat >/dev/null 2>&1; then bat --style=numbers --color=always --line-range=:200 -- {}; elif command -v batcat >/dev/null 2>&1; then batcat --style=numbers --color=always --line-range=:200 -- {}; else sed -n "1,200p;200Q" -- {}; fi'
  fi
}

_fzf_export_config() {
  emulate -L zsh

  local fzf_path=${_FZF_CHECKED_PATH:-} signature theme_signature width_class
  local managed preview_command preview_window
  local -a args context_args
  [[ -n $fzf_path && $fzf_path != '<missing>' ]] || return 1

  if (( $+functions[_zsh_theme_detect_color_depth] )); then
    _zsh_theme_detect_color_depth
    typeset -g _ZSH_UI_COLOR_DEPTH=$REPLY
    _zsh_theme_resolve_glyph_tier "${ZSH_UI_GLYPHS:-auto}" || return 1
    typeset -g _ZSH_UI_GLYPH_TIER=$REPLY
    _zsh_theme_signature
    theme_signature=$REPLY
  else
    theme_signature='legacy'
  fi

  case ${COLUMNS:-80} in
    ''|*[!0-9]*) width_class=narrow ;;
    *) (( COLUMNS >= 100 )) && width_class=wide || width_class=narrow ;;
  esac
  signature="${theme_signature}|${width_class}:${COLUMNS:-}|${_FZF_INHERITED_DEFAULT_OPTS}|${_FZF_INHERITED_CTRL_T_OPTS}|${_FZF_INHERITED_CTRL_R_OPTS}|${_FZF_INHERITED_ALT_C_OPTS}|${_FZF_INHERITED_COMPLETION_OPTS}|${_FZF_INHERITED_COMPLETION_PATH_OPTS}|${_FZF_INHERITED_COMPLETION_DIR_OPTS}|${NO_COLOR:-}"
  [[ ${_FZF_CONFIG_SIGNATURE_BY_PATH[$fzf_path]-} == "$signature" ]] && return 0

  _zsh_theme_fzf_chrome_opts || return 1
  managed=$REPLY
  export FZF_DEFAULT_OPTS=$managed
  [[ -n $_FZF_INHERITED_DEFAULT_OPTS ]] && FZF_DEFAULT_OPTS+=" $_FZF_INHERITED_DEFAULT_OPTS"
  [[ -n ${ZSH_FZF_EXTRA_OPTS:-} ]] && FZF_DEFAULT_OPTS+=" ${ZSH_FZF_EXTRA_OPTS}"
  [[ -n ${NO_COLOR:-} ]] && FZF_DEFAULT_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  _fzf_file_preview_command
  preview_command=$REPLY
  _zsh_theme_fzf_preview_window
  preview_window=$REPLY
  _zsh_theme_fzf_context_args Files 'Type to filter files' 'Enter insert  Ctrl-P preview  Ctrl-/ wrap  Esc close'
  context_args=( "${reply[@]}" )
  args=(
    "${context_args[@]}"
    --scheme=path
    "--preview=$preview_command"
    "--preview-window=$preview_window"
    --preview-label=File
    '--bind=ctrl-p:toggle-preview,ctrl-/:toggle-preview-wrap-word'
  )
  _zsh_theme_join_shell_args "${args[@]}"
  export FZF_CTRL_T_OPTS=$REPLY
  [[ -n $_FZF_INHERITED_CTRL_T_OPTS ]] && FZF_CTRL_T_OPTS+=" $_FZF_INHERITED_CTRL_T_OPTS"
  [[ -n ${NO_COLOR:-} ]] && FZF_CTRL_T_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  _zsh_theme_fzf_context_args History 'Type to filter history' 'Enter insert  Ctrl-P preview  Ctrl-/ wrap  Esc close' 0
  context_args=( "${reply[@]}" )
  args=(
    "${context_args[@]}"
    --scheme=history
    --wrap=word
    '--preview=printf "%s\n" {}'
    '--preview-window=down,3,hidden,wrap-word'
    --preview-label=Command
    '--bind=ctrl-p:toggle-preview,ctrl-/:toggle-preview-wrap-word'
  )
  _zsh_theme_join_shell_args "${args[@]}"
  export FZF_CTRL_R_OPTS=$REPLY
  [[ -n $_FZF_INHERITED_CTRL_R_OPTS ]] && FZF_CTRL_R_OPTS+=" $_FZF_INHERITED_CTRL_R_OPTS"
  [[ -n ${NO_COLOR:-} ]] && FZF_CTRL_R_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  _zsh_theme_fzf_context_args Directories 'Type to filter directories' 'Enter cd  Esc close' 0
  context_args=( "${reply[@]}" )
  args=( "${context_args[@]}" --scheme=path --preview-window=hidden )
  _zsh_theme_join_shell_args "${args[@]}"
  export FZF_ALT_C_OPTS=$REPLY
  [[ -n $_FZF_INHERITED_ALT_C_OPTS ]] && FZF_ALT_C_OPTS+=" $_FZF_INHERITED_ALT_C_OPTS"
  [[ -n ${NO_COLOR:-} ]] && FZF_ALT_C_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  _zsh_theme_fzf_context_args Completions 'Type to filter completions' 'Enter insert  Esc close' 0
  args=( "${reply[@]}" )
  _zsh_theme_join_shell_args "${args[@]}"
  export FZF_COMPLETION_OPTS=$REPLY
  [[ -n $_FZF_INHERITED_COMPLETION_OPTS ]] && FZF_COMPLETION_OPTS+=" $_FZF_INHERITED_COMPLETION_OPTS"
  [[ -n ${NO_COLOR:-} ]] && FZF_COMPLETION_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  _zsh_theme_fzf_context_args Paths 'Type to filter paths' 'Enter insert  Tab mark  Esc close' 0
  args=( "${reply[@]}" --scheme=path )
  _zsh_theme_join_shell_args "${args[@]}"
  export FZF_COMPLETION_PATH_OPTS=$REPLY
  [[ -n $_FZF_INHERITED_COMPLETION_PATH_OPTS ]] && FZF_COMPLETION_PATH_OPTS+=" $_FZF_INHERITED_COMPLETION_PATH_OPTS"
  [[ -n ${NO_COLOR:-} ]] && FZF_COMPLETION_PATH_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  _zsh_theme_fzf_context_args Directories 'Type to filter directories' 'Enter insert  Esc close' 0
  args=( "${reply[@]}" --scheme=path --no-multi )
  _zsh_theme_join_shell_args "${args[@]}"
  export FZF_COMPLETION_DIR_OPTS=$REPLY
  [[ -n $_FZF_INHERITED_COMPLETION_DIR_OPTS ]] && FZF_COMPLETION_DIR_OPTS+=" $_FZF_INHERITED_COMPLETION_DIR_OPTS"
  [[ -n ${NO_COLOR:-} ]] && FZF_COMPLETION_DIR_OPTS+=" $_ZSH_FZF_NO_COLOR_OPTS"

  (( $+functions[_zsh_zoxide_refresh_fzf_opts] )) && _zsh_zoxide_refresh_fzf_opts
  _FZF_CONFIG_SIGNATURE_BY_PATH[$fzf_path]=$signature
}

_fzf_check_version_token() {
  emulate -L zsh

  local version_token=$1 patch_component
  local prerelease_pattern='^[0-9]+\.[0-9]+(\.[0-9]+)?-[A-Za-z0-9._-]+$'
  local -a components minimum_components
  integer major minor patch minimum_major minimum_minor minimum_patch

  if [[ $version_token != <->.<-> && $version_token != <->.<->.<-> ]]; then
    if [[ $version_token =~ $prerelease_pattern ]]; then
      REPLY=$version_token
    else
      REPLY='unparseable version'
    fi
    return 1
  fi

  components=( "${(@s:.:)version_token}" )
  patch_component=${components[3]:-0}
  if (( ${#components[1]} > 9 || ${#components[2]} > 9 || ${#patch_component} > 9 )); then
    REPLY='unparseable version'
    return 1
  fi

  major=$(( 10#${components[1]} ))
  minor=$(( 10#${components[2]} ))
  patch=$(( 10#${patch_component} ))
  minimum_components=( "${(@s:.:)_FZF_MIN_VERSION}" )
  minimum_major=$(( 10#${minimum_components[1]} ))
  minimum_minor=$(( 10#${minimum_components[2]} ))
  minimum_patch=$(( 10#${minimum_components[3]} ))
  if ((
    major < minimum_major ||
    (major == minimum_major && minor < minimum_minor) ||
    (major == minimum_major && minor == minimum_minor && patch < minimum_patch)
  )); then
    REPLY=$version_token
    return 1
  fi

  REPLY=$version_token
}

_fzf_validate() {
  emulate -L zsh

  local requested_path=${1:-}
  local fzf_path version_output version_line version_token cached_state found

  if [[ -n $requested_path ]]; then
    fzf_path=$requested_path
  else
    fzf_path=$(builtin whence -p fzf 2>/dev/null) || {
      _fzf_set_state '<missing>' blocked missing
      return 1
    }
  fi
  [[ -n $fzf_path ]] || {
    _fzf_set_state '<missing>' blocked missing
    return 1
  }
  fzf_path=${fzf_path:A}

  if [[ ${_FZF_INTEGRATION_STATE_BY_PATH[$fzf_path]-} == blocked ]]; then
    _fzf_set_state "$fzf_path" blocked "${_FZF_INTEGRATION_REASON_BY_PATH[$fzf_path]}"
    return 1
  fi

  cached_state=${_FZF_VERSION_STATE_BY_PATH[$fzf_path]-}
  if [[ -n $cached_state ]]; then
    found=${_FZF_VERSION_FOUND_BY_PATH[$fzf_path]}
    if [[ $cached_state == ready ]]; then
      _fzf_set_state "$fzf_path" ready "$found"
      return 0
    fi
    _fzf_set_state "$fzf_path" blocked "$found"
    return 1
  fi

  version_output=$(command "$fzf_path" --version 2>/dev/null) || {
    _FZF_VERSION_STATE_BY_PATH[$fzf_path]=blocked
    _FZF_VERSION_FOUND_BY_PATH[$fzf_path]='version check failed'
    _fzf_set_state "$fzf_path" blocked 'version check failed'
    return 1
  }

  version_line=${version_output%%$'\n'*}
  version_token=${version_line%%[[:space:]]*}
  if ! _fzf_check_version_token "$version_token"; then
    found=$REPLY
    _FZF_VERSION_STATE_BY_PATH[$fzf_path]=blocked
    _FZF_VERSION_FOUND_BY_PATH[$fzf_path]=$found
    _fzf_set_state "$fzf_path" blocked "$found"
    return 1
  fi
  version_token=$REPLY

  _FZF_VERSION_STATE_BY_PATH[$fzf_path]=ready
  _FZF_VERSION_FOUND_BY_PATH[$fzf_path]=$version_token
  _fzf_set_state "$fzf_path" ready "$version_token"
}

_fzf_is_ready_cached() {
  emulate -L zsh

  local fzf_path
  fzf_path=$(builtin whence -p fzf 2>/dev/null) || return 1
  [[ -n $fzf_path ]] || return 1
  fzf_path=${fzf_path:A}
  [[ ${_FZF_VERSION_STATE_BY_PATH[$fzf_path]-} == ready ]] || return 1
  [[ ${_FZF_INTEGRATION_STATE_BY_PATH[$fzf_path]-} != blocked ]]
}

_fzf_is_ready() {
  _fzf_validate || return 1
  _fzf_export_config
}

_fzf_require_ready() {
  if _fzf_validate; then
    _fzf_export_config
    return $?
  fi

  _fzf_diagnostic
  return 1
}

_fzf_picker_context_args() {
  emulate -L zsh

  local list_label=$1 ghost=$2 footer=$3
  _zsh_theme_fzf_context_args "$list_label" "$ghost" "$footer" || return 1
}

_fzf_picker_preview_args() {
  emulate -L zsh

  local label=$1
  _zsh_theme_fzf_preview_window || return 1
  reply=(
    "--preview-label=$label"
    "--preview-window=$REPLY"
    '--bind=ctrl-p:toggle-preview,ctrl-/:toggle-preview-wrap-word'
  )
}

_fzf_picker_multi_args() {
  emulate -L zsh

  local action=${1:-select} lead count_footer
  # The live footer is rebuilt on every mark, so fit its widest form
  # (ZSH-089): drop the Tab hint first, then the action, keeping the count.
  for lead in "Enter ${action}  Tab mark  " "Enter ${action}  " ''; do
    count_footer="${lead}Selected 999  Esc close"
    _zsh_theme_fzf_fit_footer_reply "$count_footer" 1
    [[ $REPLY == "$count_footer" ]] && break
  done
  REPLY="${lead}Selected 0  Esc close"
  reply=(
    --multi
    "--bind=multi:transform-footer:printf '${lead}Selected %s  Esc close\\n' \"\$FZF_SELECT_COUNT\""
  )
}

_fzf_wrap_generated_entry_points() {
  if (( $+functions[fzf-file-widget] )); then
    functions[_fzf_generated_file_widget]=${functions[fzf-file-widget]}
    fzf-file-widget() {
      _fzf_require_ready || return 1
      _fzf_generated_file_widget "$@"
    }
  fi

  if (( $+functions[fzf-cd-widget] )); then
    functions[_fzf_generated_cd_widget]=${functions[fzf-cd-widget]}
    fzf-cd-widget() {
      _fzf_require_ready || return 1
      _fzf_generated_cd_widget "$@"
    }
  fi

  if (( $+functions[fzf-history-widget] )); then
    functions[_fzf_generated_history_widget]=${functions[fzf-history-widget]}
    fzf-history-widget() {
      _fzf_require_ready || return 1
      _fzf_generated_history_widget "$@"
    }
  fi

  if (( $+functions[__fzf_comprun] )); then
    functions[_fzf_generated_comprun]=${functions[__fzf_comprun]}
    __fzf_comprun() {
      _fzf_require_ready || return 1
      _fzf_generated_comprun "$@"
    }
  fi
}

_fzf_cache_file_for_path() {
  emulate -L zsh

  local fzf_path=$1 cache_home field
  local -A file_info

  zmodload -F zsh/stat b:zstat 2>/dev/null || return 1
  zstat -H file_info -- "$fzf_path" 2>/dev/null || return 1
  for field in device inode size mtime ctime; do
    [[ ${file_info[$field]-} == <-> ]] || return 1
  done

  if [[ -n ${XDG_CACHE_HOME:-} && ${XDG_CACHE_HOME} == /* ]]; then
    cache_home=$XDG_CACHE_HOME
  elif [[ -n ${HOME:-} && $HOME == /* ]]; then
    cache_home=$HOME/.cache
  else
    return 1
  fi

  REPLY="${cache_home}/zsh/fzf/integration-${_FZF_CACHE_SCHEMA}-${file_info[device]}-${file_info[inode]}-${file_info[size]}-${file_info[mtime]}-${file_info[ctime]}-zsh-${ZSH_VERSION}.zsh"
}

_fzf_cache_file_is_safe() {
  emulate -L zsh

  local cache_file=$1 cache_dir=${1:h}
  local -A file_info dir_info

  [[ -f $cache_file && -r $cache_file && -O $cache_file && ! -L $cache_file ]] || return 1
  [[ -d $cache_dir && -O $cache_dir && ! -L $cache_dir ]] || return 1
  zstat -H file_info -- "$cache_file" 2>/dev/null || return 1
  zstat -H dir_info -- "$cache_dir" 2>/dev/null || return 1
  (( (file_info[mode] & 0022) == 0 && (dir_info[mode] & 0022) == 0 ))
}

_fzf_cache_header_version() {
  emulate -L zsh

  local cache_file=$1 fzf_path=$2
  local schema_line path_line version_line version_token

  {
    IFS= read -r schema_line &&
      IFS= read -r path_line &&
      IFS= read -r version_line
  } < "$cache_file" || return 1

  [[ $schema_line == "# zsh-fzf-cache ${_FZF_CACHE_SCHEMA}" ]] || return 1
  [[ $path_line == "# path ${(q)fzf_path}" ]] || return 1
  [[ $version_line == '# version '* ]] || return 1
  version_token=${version_line#\# version }
  _fzf_check_version_token "$version_token" || return 1
}

_fzf_activate_integration_file() {
  emulate -L zsh

  local integration_file=$1 fzf_path=$2 expected_version=$3
  local name line backup map old_path=$_FZF_CHECKED_PATH old_state=$_FZF_STATE old_found=$_FZF_FOUND
  local keymaps='' old_signature=${_FZF_CONFIG_SIGNATURE_BY_PATH[$fzf_path]-}
  integer committed=0 had_signature=${+_FZF_CONFIG_SIGNATURE_BY_PATH[$fzf_path]}
  local -A saved_functions saved_widgets saved_maps saved_values saved_types original_maps backup_maps
  local -a words names option_names=(
    FZF_DEFAULT_OPTS FZF_CTRL_T_OPTS FZF_ALT_C_OPTS FZF_CTRL_R_OPTS
    FZF_COMPLETION_OPTS FZF_COMPLETION_PATH_OPTS FZF_COMPLETION_DIR_OPTS
    fzf_default_completion _ZO_FZF_OPTS _ZSH_ZOXIDE_FZF_CONFIG_SIGNATURE
  )
  # Subscript filtering keeps startup flat when many plugin functions exist.
  for name in ${(k)functions[(I)(_fzf_*|__fzf*|fzf-*)]}; do
    saved_functions[$name]=${functions[$name]}
  done
  for name in "${option_names[@]}"; do
    (( ${+parameters[$name]} )) || continue
    saved_values[$name]=${(P)name}
    saved_types[$name]=${parameters[$name]}
  done
  {
    if [[ -o interactive ]]; then
      # Clone keymap objects, then restore their original aliases on rollback.
      # Parsing builtin-generated argument lists avoids evaluating shell text.
      keymaps=$(builtin bindkey -lL)
      for line in ${(f)keymaps}; do
        words=( ${(z)line} ); words=( "${(@Q)words}" )
        [[ ${words[1]-} == bindkey ]] || return 1
        original_maps[${words[-1]}]=1
      done
      for line in ${(f)keymaps}; do
        words=( ${(z)line} ); words=( "${(@Q)words}" )
        map=${words[3]}
        [[ ${words[2]-} == -N ]] || continue
        backup="_zsh_fzf_map_${$}_${RANDOM}_${map}"
        builtin bindkey -N "$backup" "$map" || return 1
        saved_maps[$map]=$backup
        backup_maps[$backup]=1
      done
      for name in ${(k)widgets[(I)(_fzf_*|__fzf*|fzf-*)]}; do
        # Bindings can create placeholder names that are not defined widgets.
        [[ -n ${widgets[$name]-} ]] || continue
        backup="_zsh_fzf_widget_${$}_${RANDOM}_${name}"
        builtin zle -A "$name" "$backup" || return 1
        saved_widgets[$name]=$backup
      done
    fi
    typeset -g _FZF_CACHE_LOADED_SCHEMA=''
    typeset -g _FZF_CACHE_LOADED_VERSION=''
    typeset -gi _FZF_CACHE_LOADED_STATUS=1
    source "$integration_file" 2>/dev/null || return 1
    (( _FZF_CACHE_LOADED_STATUS == 0 )) || return 1
    [[ $_FZF_CACHE_LOADED_SCHEMA == "$_FZF_CACHE_SCHEMA" ]] || return 1
    [[ $_FZF_CACHE_LOADED_VERSION == "$expected_version" ]] || return 1

    _fzf_set_state "$fzf_path" ready "$expected_version"
    _fzf_wrap_generated_entry_points
    _fzf_export_config || return 1
    _FZF_VERSION_STATE_BY_PATH[$fzf_path]=ready
    _FZF_VERSION_FOUND_BY_PATH[$fzf_path]=$expected_version
    _FZF_INTEGRATION_STATE_BY_PATH[$fzf_path]=ready
    committed=1
  } always {
    if (( ! committed )); then
      names=( ${(k)functions[(I)(_fzf_*|__fzf*|fzf-*)]} ${(k)saved_functions} )
      for name in ${(u)names}; do
        [[ $name == (_fzf_*|__fzf*|fzf-*) ]] || continue
        if (( ${+saved_functions[$name]} )); then
          functions[$name]=${saved_functions[$name]}
        else
          unfunction "$name"
        fi
      done
      for name in "${option_names[@]}"; do
        if (( ${+saved_types[$name]} )); then
          typeset -g -- "$name=${saved_values[$name]}"
          if [[ ${saved_types[$name]} == *export* ]]; then
            typeset -gx -- "$name"
          else
            typeset -g +x -- "$name"
          fi
        else
          unset "$name"
        fi
      done
      if (( had_signature )); then
        _FZF_CONFIG_SIGNATURE_BY_PATH[$fzf_path]=$old_signature
      else
        unset "_FZF_CONFIG_SIGNATURE_BY_PATH[$fzf_path]"
      fi
      _fzf_set_state "$old_path" "$old_state" "$old_found"
      if [[ -o interactive ]]; then
        names=( ${(k)widgets[(I)(_fzf_*|__fzf*|fzf-*)]} ${(k)saved_widgets} )
        for name in ${(u)names}; do
          [[ $name == (_fzf_*|__fzf*|fzf-*) ]] || continue
          if (( ${+saved_widgets[$name]} )); then
            builtin zle -A "${saved_widgets[$name]}" "$name"
          elif [[ -n ${widgets[$name]-} ]]; then
            builtin zle -D "$name"
          fi
        done
        for map in ${(k)saved_maps}; do
          builtin bindkey -A "${saved_maps[$map]}" "$map"
        done
        for line in ${(f)keymaps}; do
          words=( ${(z)line} ); words=( "${(@Q)words}" )
          [[ ${words[2]-} == -A ]] && builtin bindkey -A "${words[3]}" "${words[4]}"
        done
        for line in ${(f)"$(builtin bindkey -lL)"}; do
          words=( ${(z)line} ); words=( "${(@Q)words}" )
          map=${words[-1]}
          (( ${+original_maps[$map]} || ${+backup_maps[$map]} )) || builtin bindkey -D "$map"
        done
      fi
    fi
    for backup in ${(v)saved_widgets}; do builtin zle -D "$backup"; done
    for backup in ${(v)saved_maps}; do builtin bindkey -D "$backup"; done
  }
}

_fzf_load_cached_integration() {
  emulate -L zsh

  local fzf_path=$1 cache_file=$2 version_token

  _fzf_cache_file_is_safe "$cache_file" || return 1
  _fzf_cache_header_version "$cache_file" "$fzf_path" || return 1
  version_token=$REPLY
  _fzf_activate_integration_file "$cache_file" "$fzf_path" "$version_token"
}

_fzf_block_integration() {
  local fzf_path=$1 reason=$2

  _FZF_INTEGRATION_STATE_BY_PATH[$fzf_path]=blocked
  _FZF_INTEGRATION_REASON_BY_PATH[$fzf_path]=$reason
  _fzf_set_state "$fzf_path" blocked "$reason"
  return 1
}

_fzf_initialize_zsh() {
  emulate -L zsh
  setopt localtraps

  local fzf_path=${1:-${_FZF_CHECKED_PATH:-}}
  local cache_file='' cache_dir temp_file='' integration_file generated zsh_path reason
  integer rc persistent=0

  if [[ -z $fzf_path || $fzf_path == '<missing>' ]]; then
    fzf_path=$(builtin whence -p fzf 2>/dev/null) || {
      _fzf_set_state '<missing>' blocked missing
      return 1
    }
  fi
  fzf_path=${fzf_path:A}

  if [[ ${_FZF_INTEGRATION_STATE_BY_PATH[$fzf_path]-} == ready ]]; then
    _fzf_set_state "$fzf_path" ready "${_FZF_VERSION_FOUND_BY_PATH[$fzf_path]}"
    _fzf_export_config
    return 0
  fi
  if [[ ${_FZF_INTEGRATION_STATE_BY_PATH[$fzf_path]-} == blocked ]]; then
    _fzf_set_state "$fzf_path" blocked "${_FZF_INTEGRATION_REASON_BY_PATH[$fzf_path]}"
    return 1
  fi

  if _fzf_cache_file_for_path "$fzf_path"; then
    cache_file=$REPLY
    _fzf_load_cached_integration "$fzf_path" "$cache_file" && return 0
  fi

  _fzf_validate "$fzf_path" || return 1

  generated=$(command "$fzf_path" --zsh 2>/dev/null)
  rc=$?

  if (( rc != 0 )); then
    reason='integration generation failed'
  elif [[ -z ${generated//[[:space:]]/} ]]; then
    reason='empty integration output'
  else
    reason=''
  fi

  if [[ -n $reason ]]; then
    _fzf_block_integration "$fzf_path" "$reason"
    return $?
  fi

  if [[ -n $cache_file ]]; then
    cache_dir=${cache_file:h}
    if command mkdir -p -- "$cache_dir" 2>/dev/null &&
      [[ -d $cache_dir && -O $cache_dir && ! -L $cache_dir ]] &&
      command chmod 700 -- "$cache_dir" 2>/dev/null; then
      temp_file=$(command mktemp "$cache_dir/.integration.XXXXXX" 2>/dev/null) && persistent=1
    fi
  fi
  if [[ -z $temp_file ]]; then
    temp_file=$(command mktemp "${TMPDIR:-/tmp}/fzf-zsh.XXXXXX" 2>/dev/null) || {
      _fzf_block_integration "$fzf_path" 'integration setup failed'
      return $?
    }
  fi
  trap '[[ -n $temp_file ]] && command rm -f -- "$temp_file"' EXIT INT TERM

  {
    print -r -- "# zsh-fzf-cache ${_FZF_CACHE_SCHEMA}"
    print -r -- "# path ${(q)fzf_path}"
    print -r -- "# version ${_FZF_FOUND}"
    print -r -- "$generated"
    print -r -- 'typeset -gi _FZF_CACHE_LOADED_STATUS=$?'
    print -r -- "typeset -g _FZF_CACHE_LOADED_SCHEMA=${(q)_FZF_CACHE_SCHEMA}"
    print -r -- "typeset -g _FZF_CACHE_LOADED_VERSION=${(q)_FZF_FOUND}"
  } > "$temp_file" || reason='integration setup failed'

  if [[ -z $reason ]]; then
    zsh_path=$(builtin whence -p zsh 2>/dev/null) || zsh_path=''
    if [[ -z $zsh_path ]] || ! command "$zsh_path" -fn "$temp_file" >/dev/null 2>&1; then
      reason='invalid integration output'
    fi
  fi

  if [[ -n $reason ]]; then
    command rm -f -- "$temp_file"
    temp_file=''
    trap - EXIT INT TERM
    _fzf_block_integration "$fzf_path" "$reason"
    return $?
  fi

  integration_file=$temp_file
  if (( persistent )) && command mv -f -- "$temp_file" "$cache_file" 2>/dev/null; then
    integration_file=$cache_file
    temp_file=''
    # 30-zoxide.zsh owns the shared pruning helper.
    (( $+functions[_zsh_prune_stale_cache_files] )) &&
      _zsh_prune_stale_cache_files "$cache_dir" 'integration-*.zsh'
  fi

  if ! _fzf_activate_integration_file "$integration_file" "$fzf_path" "$_FZF_FOUND"; then
    [[ $integration_file == "$cache_file" ]] && command rm -f -- "$cache_file"
    [[ -n $temp_file ]] && command rm -f -- "$temp_file"
    temp_file=''
    trap - EXIT INT TERM
    _fzf_block_integration "$fzf_path" 'integration initialization failed'
    return $?
  fi

  [[ -n $temp_file ]] && command rm -f -- "$temp_file"
  temp_file=''
  trap - EXIT INT TERM
}

# Normal prompts load a private validated cache with builtins only. A missing or
# stale cache performs the external version, generation, and syntax checks once.
if [[ -o interactive ]] && [[ -z ${ZSH_EXECUTION_STRING:-} ]]; then
  if (( $+commands[fzf] )); then
    _fzf_initialize_zsh "$commands[fzf]" || _fzf_startup_diagnostic
  else
    _fzf_set_state '<missing>' blocked missing
    _fzf_startup_diagnostic
  fi
fi
