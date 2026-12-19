# Command-specific completion definitions.
# Keep all setup behind the compdef guard so shells that have not run compinit
# can source this module without side effects or errors.

if (( $+functions[compdef] )); then
  typeset -g _ZSH_COMPLETION_MODULE_DIR=${${(%):-%N}:A:h}
  if (( ! $+parameters[_ZSH_UI_THEME_NAMES] )); then
    source "${${(%):-%N}:A:h}/25-theme.zsh"
  fi
  source "${${(%):-%N}:A:h}/lib/upkg-registry.zsh"

  typeset -ga _ZSH_UPKG_COMMAND_SPECS=(
    'outdated:Show outdated packages'
    'check:Alias for outdated'
    'list:Alias for outdated'
    'search:Search package names'
    'upgrade:Upgrade selected packages'
    'up:Alias for upgrade'
    'update:Alias for upgrade'
    'plan:Inventory available updates'
    'clean:Remove unused packages and manager-owned caches'
    'managers:Show detected managers and alternates'
    'help:Show usage help'
  )
  typeset -ga _ZSH_UPKG_FLAGS=(
    '--only:Include comma-separated manager IDs'
    '--skip:Exclude comma-separated manager IDs'
    '--sudo:Authorize privileged upgrade and cleanup backends'
    '--dry-run:Inventory updates or preview cleanup without changing packages'
    '--parallel:Run outdated, plan, and search queries at the same time'
    '--help:Show usage help'
  )
  typeset -ga _ZSH_EXTRACT_EXTENSIONS=(
    tar.bz2 tar.gz tar.xz tar.zst tar.lzma tar.lz bz2 rar gz xz lzma zst tar tbz tbz2 tgz txz tzst zip Z 7z
  )
  typeset -ga _ZSH_ZTHEME_COMMAND_SPECS=(
    'list:List built-in themes'
    'current:Show active session settings'
    'show:Show semantic role values'
    'use:Apply a theme to this shell session'
    'reset:Restore the terminal theme for this session'
    'export:Print safe settings for ~/.zshrc'
  )
  typeset -ga _ZSH_ZTHEME_NAMES=( "${_ZSH_UI_THEME_NAMES[@]}" )
  typeset -ga _ZSH_NPKG_COMMAND_SPECS=(
    'add:Add packages or open the package picker'
    'install:Alias for add'
    'i:Alias for add'
    'find:Fuzzy-pick cached nixpkgs attributes'
    'pick:Alias for find'
    'fzf:Alias for find'
    'search:Search nixpkgs with descriptions'
    's:Alias for search'
    'list:List packages in the current profile'
    'ls:Alias for list'
    'remove:Remove packages or open the removal picker'
    'rm:Alias for remove'
    'uninstall:Alias for remove'
    'delete:Alias for remove'
    'outdated:Compare installed and evaluated Nix outputs'
    'check:Alias for outdated'
    'diff:Alias for outdated'
    'refresh:Rebuild the cached nixpkgs attribute index'
    'upgrade:Upgrade all or selected packages'
    'up:Alias for upgrade'
    'update:Alias for upgrade'
    'help:Show usage help'
  )
  typeset -gA _ZSH_NPKG_COMPLETION_CACHE_DATA
  typeset -gA _ZSH_NPKG_COMPLETION_CACHE_PATH_KEYS
  typeset -gi _ZSH_NPKG_COMPLETION_PARSE_COUNT=${_ZSH_NPKG_COMPLETION_PARSE_COUNT:-0}
  typeset -ga _ZSH_NPKG_COMPLETION_UNION
  typeset -g _ZSH_NPKG_COMPLETION_SIGNATURE=${_ZSH_NPKG_COMPLETION_SIGNATURE:-}
  typeset -gi _ZSH_NPKG_COMPLETION_UNION_VALID=${_ZSH_NPKG_COMPLETION_UNION_VALID:-0}
  typeset -gi _ZSH_NPKG_COMPLETION_BUILD_COUNT=${_ZSH_NPKG_COMPLETION_BUILD_COUNT:-0}
  if (( $+functions[cgm] )); then
    typeset -ga _ZSH_CGM_COMMAND_SPECS=(
      'set:Securely store or replace one credential'
      'list:List saved names without retrieving values'
      'status:Show saved names and current-shell loaded state'
      'check:Check Secret Service availability without retrieving values'
      'env:Load credentials into the current shell'
      'unset:Remove variables from the current shell'
      'delete:Delete stored credentials and unset them here'
      'help:Show usage help'
    )
  fi

  # Only managers detected on this host, as upkg managers reports them
  # (ZSH-094). Detection checks command presence and runs nothing.
  _zsh_upkg_managers() {
    local -a manager_specs reply
    local entry

    _zsh_upkg_detect_reply
    for entry in "${reply[@]}"; do
      if [[ ${entry#*:} == active ]]; then
        manager_specs+=( "${entry%%:*}[active]" )
      else
        manager_specs+=( "${entry%%:*}[available via --only]" )
      fi
    done

    if (( ! ${#manager_specs} )); then
      _message 'no supported package managers detected'
      return 1
    fi
    _values -s , 'package manager' "${manager_specs[@]}"
  }

  _zsh_upkg() {
    local context state state_descr line
    typeset -A opt_args

    _arguments -C -s \
      '(-h --help)'{-h,--help}'[show usage help]' \
      '--only=[include comma-separated manager IDs]:manager list:_zsh_upkg_managers' \
      '--skip=[exclude comma-separated manager IDs]:manager list:_zsh_upkg_managers' \
      '--sudo[authorize privileged upgrade and cleanup backends]' \
      "--dry-run[${_ZSH_UPKG_FLAGS[(r)--dry-run:*]#*:}]" \
      "--parallel[${_ZSH_UPKG_FLAGS[(r)--parallel:*]#*:}]" \
      '1:upkg command:->command' \
      '*:command argument:->argument' && return 0

    case $state in
      command)
        _describe -t commands 'upkg command' _ZSH_UPKG_COMMAND_SPECS
        ;;
      argument)
        case ${line[1]-} in
          search)
            _message 'search query'
            ;;
          *)
            _message 'no additional arguments'
            ;;
        esac
        ;;
    esac
  }

  _zsh_npkg_cache_identity() {
    emulate -L zsh

    local cache_file=$1
    local -A cache_stat

    zmodload -F zsh/stat b:zstat 2>/dev/null || return 1
    zstat -H cache_stat -- "$cache_file" 2>/dev/null || return 1
    REPLY="${cache_stat[device]}:${cache_stat[inode]}:${cache_stat[size]}:${cache_stat[mtime]}"
  }

  _zsh_npkg_cached_attributes() {
    emulate -L zsh
    setopt localoptions nullglob

    local cache_dir cache_file attribute identity signature='' chunk carry
    local -a file_attributes cache_files attributes lines
    local -A identities retained_data
    integer cacheable=1
    typeset -ga reply
    reply=()

    if (( $+functions[_npkg_cache_dir_reply] )); then
      # The fixed lazy helper loads the Nix domain once in this shell instead
      # of in a discarded command-substitution child on every request.
      () {
        local REPLY
        _npkg_cache_dir_reply || return 1
        cache_dir=$REPLY
      } || return 1
    else
      cache_dir=$(_npkg_cache_dir) || return 1
    fi
    for cache_file in "$cache_dir"/nixpkgs-attrs-*.txt(N.); do
      [[ -r $cache_file && ! -L $cache_file ]] || continue

      cache_files+=( "$cache_file" )
      if _zsh_npkg_cache_identity "$cache_file"; then
        identities[$cache_file]=$REPLY
      else
        cacheable=0
      fi
      # Neither a filesystem path nor an identity can contain a NUL byte.
      signature+="$cache_file"$'\0'"${identities[$cache_file]-}"$'\0'
    done

    if (( cacheable && _ZSH_NPKG_COMPLETION_UNION_VALID )) &&
        [[ $signature == "$_ZSH_NPKG_COMPLETION_SIGNATURE" ]]; then
      reply=( "${_ZSH_NPKG_COMPLETION_UNION[@]}" )
      return 0
    fi

    for cache_file in "${cache_files[@]}"; do
      identity=${identities[$cache_file]-}
      if [[ -n $identity && ${+_ZSH_NPKG_COMPLETION_CACHE_DATA[$identity]} -eq 1 ]]; then
        if [[ -n ${_ZSH_NPKG_COMPLETION_CACHE_DATA[$identity]} ]]; then
          file_attributes=( "${(f)_ZSH_NPKG_COMPLETION_CACHE_DATA[$identity]}" )
        else
          file_attributes=()
        fi
      else
        file_attributes=()
        if zmodload -F zsh/system b:sysread 2>/dev/null; then
          # Bounded chunks replace read's one-syscall-per-byte input. Keep its
          # line contract: retain CR bytes, skip empty lines and ignore an
          # unterminated final line.
          carry=''
          while builtin sysread -s 65536 chunk; do
            chunk=$carry$chunk
            lines=( "${(@ps:\n:)chunk}" )
            carry=${lines[-1]}
            lines[-1]=()
            file_attributes+=( "${(@)lines:#}" )
          done < "$cache_file"
        else
          while IFS= read -r attribute; do
            [[ -n $attribute ]] || continue
            file_attributes+=("$attribute")
          done < "$cache_file"
        fi
        (( _ZSH_NPKG_COMPLETION_PARSE_COUNT++ ))
      fi
      [[ -z $identity ]] || retained_data[$identity]="${(F)file_attributes}"
      attributes+=( "${file_attributes[@]}" )
    done
    # Unique expansion retains first occurrence order without per-name appends.
    reply=( "${(@u)attributes}" )
    _ZSH_NPKG_COMPLETION_CACHE_DATA=( "${(@kv)retained_data}" )
    _ZSH_NPKG_COMPLETION_CACHE_PATH_KEYS=( "${(@kv)identities}" )
    _ZSH_NPKG_COMPLETION_UNION=( "${reply[@]}" )
    _ZSH_NPKG_COMPLETION_SIGNATURE=$signature
    _ZSH_NPKG_COMPLETION_UNION_VALID=$cacheable
    (( _ZSH_NPKG_COMPLETION_BUILD_COUNT++ ))
    return 0
  }

  _zsh_npkg_cached_packages() {
    _zsh_npkg_cached_attributes
    (( ${#reply[@]} > 0 )) || return 1
    _wanted packages expl 'cached nixpkgs attribute' compadd -a reply
  }

  _zsh_npkg() {
    local context state state_descr line
    typeset -A opt_args
    local -a picker_options
    case ${words[2]-} in
      find|pick|fzf) picker_options=('--[treat following words as literal picker query]') ;;
    esac

    _arguments -C \
      '(-h --help)'{-h,--help}'[show helper usage or native Nix help]' \
      "${picker_options[@]}" \
      '1:npkg command:->command' \
      '*:command argument:->argument' && return 0

    case $state in
      command)
        _describe -t commands 'npkg command' _ZSH_NPKG_COMMAND_SPECS
        ;;
      argument)
        case ${line[1]-} in
          add|install|i|find|pick|fzf)
            _zsh_npkg_cached_packages
            ;;
          search|s)
            _message 'search query'
            ;;
          remove|rm|uninstall|delete)
            _message 'package name or profile element'
            ;;
          upgrade|up|update)
            _message 'package name'
            ;;
          refresh|outdated|check|diff)
            _message 'no operands; use -h or --help for usage'
            ;;
          *)
            _message 'no additional arguments'
            ;;
        esac
        ;;
    esac
  }

  if (( $+functions[cgm] )); then
    _zsh_cgm_saved_credentials() {
      if (( ! $+functions[_cgm_catalog_names] )); then
        _message 'saved credential name'
        return 0
      fi

      _cgm_catalog_names || return 0
      if (( ${#reply[@]} == 0 )); then
        _message 'no saved credentials'
        return 0
      fi

      _values 'saved credential' "${reply[@]}"
    }

    _zsh_cgm() {
      local context state state_descr line
      typeset -A opt_args

      _arguments -C \
        '(-h --help)'{-h,--help}'[show cgm usage]' \
        '1:cgm command:->command' \
        '*:command argument:->argument' && return 0

      case $state in
        command)
          _describe -t commands 'cgm command' _ZSH_CGM_COMMAND_SPECS
          ;;
        argument)
          case ${line[1]-} in
            set|unset|delete)
              _zsh_cgm_saved_credentials
              ;;
            status|check)
              _message 'no additional arguments'
              ;;
            env)
              _alternative \
                'modes:load mode:(--all)' \
                'credentials:saved credential:_zsh_cgm_saved_credentials'
              ;;
            *)
              _message 'no additional arguments'
              ;;
          esac
          ;;
      esac
    }
  fi

  _zsh_extract() {
    local context state state_descr line
    typeset -A opt_args

    _arguments -C '(-h --help)'{-h,--help}'[show usage]' '--keep[preserve compressed input]' '--destination=[extract into an existing directory]:directory:_directories' '1:archive file:->archive' '*: :_message "no additional arguments"' && return 0
    [[ $state == archive ]] && _files -g "*.(${(j:|:)_ZSH_EXTRACT_EXTENSIONS})"
  }

  _zsh_peek() {
    _arguments '1:file:_files' '*: :_message "no additional arguments"'
  }

  _zsh_mkcd() {
    _arguments '1:directory:_directories' '*: :_message "no additional arguments"'
  }

  _zsh_find_helper() {
    local search_root=_directories
    local -a search_flags
    search_flags=( '--pick[choose a result in fzf and open it in the editor]' '--hidden[include hidden entries]' '--no-ignore[include ignored entries]' '--follow[follow symlinks]' )
    if [[ ${words[1]} == ff ]]; then
      search_flags+=( '--no-hidden[exclude hidden entries]' '--no-follow[do not follow symlinks]' )
    else
      search_root=_files
      search_flags+=( '--word-regexp[match whole words]' '-w[match whole words]' '--fixed-strings[match literal text]' '-F[match literal text]' '--ignore-case[ignore letter case]' '-i[ignore letter case]' )
    fi
    _arguments '(-h --help)'{-h,--help}'[show usage]' "${search_flags[@]}" '1:search pattern:' "2:search root:$search_root" '*: :_message "no additional arguments"'
  }

  _zsh_dusage() {
    _arguments '1:directory:_directories' '2:result count:_guard "[0-9]#" "result count"' '*: :_message "no additional arguments"'
  }

  _zsh_bigfiles() {
    _arguments '1:file or directory:_files' '2:result count:_guard "[0-9]#" "result count"' '*: :_message "no additional arguments"'
  }

  _zsh_fkill() {
    _arguments '(-h --help)'{-h,--help}'[show usage]' '--all[select processes from all users]' '-a[select processes from all users]' '1:signal:_signals' '*: :_message "no additional arguments"'
  }

  _zsh_ports() {
    _arguments '1:port number or process name:' '*: :_message "no additional arguments"'
  }

  _zsh_headers() {
    _arguments '1:URL:_message "URL"' '*: :_message "no additional arguments"'
  }

  _zsh_zhelp_commands() {
    local id
    local -a command_specs

    if (( ! $+parameters[_ZSH_HELP_ORDER] )); then
      # Parse the trusted registry without user or global alias expansion.
      setopt localoptions no_aliases
      source "$_ZSH_COMPLETION_MODULE_DIR/lib/command-registry.zsh" || {
        _message 'command or search query'
        return 0
      }
    fi

    if (( ! $+parameters[_ZSH_HELP_ORDER] )); then
      _message 'command or search query'
      return 0
    fi

    for id in "${_ZSH_HELP_ORDER[@]}"; do
      command_specs+=("${id}:${_ZSH_HELP_SUMMARY[$id]}")
    done

    _describe -t commands 'zhelp command' command_specs
  }

  _zsh_zhelp() {
    _arguments \
      '(-h --help)'{-h,--help}'[show zhelp usage]' \
      '--all[include commands unavailable on this machine]' \
      '--plain[force deterministic plain-text output]' \
      '1:command or search query:_zsh_zhelp_commands' \
      '*:additional search term:'
  }

  _zsh_zwork() {
    local -A workspaces local_names
    local -a actions=(
      '--pick:Choose a workspace with fzf' 'list:List workspace paths' 'save:Save this directory locally'
      'go:Enter a workspace' 'path:Print a workspace path'
      'run:Run a command in a workspace' 'check:Find missing directories'
      '--help:Show usage'
    )
    if (( CURRENT == 2 )); then
      _describe 'workspace action' actions
    elif (( CURRENT == 3 )) && [[ $words[2] == (go|path|run|--pick) ]]; then
      _zsh_functions_load files && _zwork_load 2>/dev/null || return 1
      local name
      local -a targets
      for name in ${(ok)workspaces}; do
        targets+=( "$name:${workspaces[$name]}" )
      done
      _describe -t workspaces 'workspace' targets
    elif (( CURRENT == 4 )) && [[ $words[2] == run ]]; then
      _command_names
    fi
  }

  _zsh_zmachine() {
    local -a actions=(
      'show:Summarize this shell' 'snapshot:Print a portable snapshot'
      'compare:Compare a snapshot with this shell' '--help:Show usage'
    )
    if (( CURRENT == 2 )); then
      _describe 'machine action' actions
    elif (( CURRENT == 3 )) && [[ $words[2] == compare ]]; then
      _files
    fi
  }

  _zsh_zdoctor() {
    _arguments \
      '(-h --help)'{-h,--help}'[show zdoctor usage]' \
      '--network[probe the myip and weather endpoints]' \
      '--secrets[check secret-tool without retrieving values]'
  }

  _zsh_ztheme() {
    local context state state_descr line
    typeset -A opt_args

    _arguments -C \
      '(-h --help)'{-h,--help}'[show ztheme usage]' \
      '1:ztheme command:->command' \
      '2:theme:->theme' \
      '*: :_message "no additional arguments"' && return 0

    case $state in
      command)
        _describe -t commands 'ztheme command' _ZSH_ZTHEME_COMMAND_SPECS
        ;;
      theme)
        case ${line[1]-} in
          show|use|export)
            _describe -t themes 'built-in theme' _ZSH_ZTHEME_NAMES
            ;;
          *)
            _message 'no theme argument'
            ;;
        esac
        ;;
    esac
  }

  # A bare Tab keeps the "no arguments" hint; typing "-" first offers help.
  _zsh_no_arguments() {
    if (( CURRENT == 2 )) && [[ $PREFIX == -* ]]; then
      _arguments '(-h --help)'{-h,--help}'[show usage]'
    else
      _message 'no arguments'
    fi
  }

  _zsh_fbr() {
    _arguments \
      '(-h --help)'{-h,--help}'[show fbr usage]' \
      '*: :_message "initial picker query"'
  }

  _zsh_tips() {
    _arguments \
      '(-h --help)'{-h,--help}'[show tips usage]' \
      '--all[list every tip available on this machine]' \
      '*: :_message "search text"'
  }

  compdef _zsh_upkg upkg
  compdef _zsh_extract extract
  compdef _zsh_peek peek
  compdef _zsh_mkcd mkcd
  compdef _zsh_find_helper ff ft
  compdef _zsh_dusage dusage
  compdef _zsh_bigfiles bigfiles
  compdef _zsh_fkill fkill
  compdef _zsh_headers headers
  compdef _zsh_ports ports
  compdef _zsh_zhelp zhelp
  compdef _zsh_zwork zwork
  compdef _zsh_zmachine zmachine
  compdef _zsh_zdoctor zdoctor
  compdef _zsh_ztheme ztheme
  compdef _zsh_tips tips
  compdef _zsh_fbr fbr
  compdef _zsh_no_arguments croot path myip weather gitcount fanprofile

  if (( $+functions[npkg] )); then
    compdef _zsh_npkg npkg
  fi
  if (( $+functions[cgm] )); then
    compdef _zsh_cgm cgm
  fi
fi
