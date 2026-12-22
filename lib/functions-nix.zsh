# Trusted lazy Nix implementations; registration stays conditional in 60-functions.zsh.

# Thin apt-like wrapper around nix profile with optional fzf pickers.
  _npkg_nix() {
    command nix --extra-experimental-features "nix-command flakes" "$@"
  }

  _npkg_usage() {
    print 'Usage: npkg <command> [args]'
    print ''
    print 'Commands:'
    print '  add [pkg ...]        Add packages. With no arguments, open a picker'
    print '  install [pkg ...]    Alias for add'
    print '  find [--] [query ...]  Select nixpkgs packages in a picker and add them'
    print '  search <query>       Search nixpkgs and print the descriptions'
    print '  list                 Show the name, version, and attribute of each package'
    print '  remove [pkg ...]     Remove packages. With no arguments, open a picker'
    print '  outdated             Compare the installed and the evaluated Nix outputs'
    print '  refresh              Build the cache of nixpkgs attributes again'
    print '  upgrade [pkg ...]    Upgrade all packages, or only the packages that you name'
    print '  help                 Show this help text'
    print ''
    print 'Examples:'
    print '  npkg add bat'
    print '  npkg find nvim'
    print '  npkg remove'
    print '  npkg outdated'
    print '  npkg refresh'
    print '  npkg upgrade'
    print ''
    print 'Notes:'
    print '  - npkg add changes a name such as bat to nixpkgs#bat'
    print '  - If npkg add has an option, it sends all arguments to nix without a change'
    print '  - npkg find searches a cache of nixpkgs attribute names'
    print '  - jq is necessary for npkg refresh and npkg outdated'
    print '  - jq and fzf 0.68.0+ are necessary for the add, find, and remove pickers'
    print '  - refresh, outdated, check, and diff accept only -h or --help'
    print '  - In find, pick, and fzf, the words after -- are always query text'
    print '  - npkg list with an argument, or without jq, shows the output of nix profile list'
    print '  - npkg sends the arguments of add, remove, list, search, and upgrade to nix'
    print '  - To use other nix options, run nix directly'
  }

  _npkg_helper_usage() {
    emulate -L zsh
    case $1 in
      refresh)
        print 'Usage: npkg refresh [-h|--help]'
        print 'Build the cache of nixpkgs attributes again. This command accepts no operands.'
        ;;
      outdated|check|diff)
        print -r -- "Usage: npkg $1 [-h|--help]"
        print 'Compare the installed and the evaluated outputs of the current profile.'
        print 'This command accepts no operands.'
        ;;
      find|pick|fzf)
        print -r -- "Usage: npkg $1 [-h|--help] [--] [query ...]"
        print 'Open the picker to add packages. The picker starts with the query words.'
        print 'To search for the text -h or --help, put -- before it.'
        ;;
    esac
  }

  _npkg_current_system() {
    _npkg_nix eval --impure --raw --expr 'builtins.currentSystem'
  }

  _npkg_cache_dir_reply() {
    emulate -L zsh

    if [[ -n ${XDG_CACHE_HOME:-} && $XDG_CACHE_HOME == /* ]]; then
      REPLY="$XDG_CACHE_HOME/npkg"
      return 0
    fi
    if [[ -n ${HOME:-} && $HOME == /* ]]; then
      REPLY="$HOME/.cache/npkg"
      return 0
    fi

    print -u2 -r -- 'npkg: HOME and XDG_CACHE_HOME do not provide an absolute cache path.'
    return 1
  }

  _npkg_cache_dir() {
    emulate -L zsh
    local REPLY

    _npkg_cache_dir_reply || return 1
    print -r -- "$REPLY"
  }

  _npkg_attr_cache_file() {
    emulate -L zsh

    local system cache_dir

    system=$(_npkg_current_system) || return 1
    cache_dir=$(_npkg_cache_dir) || return 1

    print -r -- "${cache_dir}/nixpkgs-attrs-${system}.txt"
  }

  _npkg_cache_is_stale() {
    emulate -L zsh

    local cache_file=$1
    local -A cache_stat

    if [ ! -s "$cache_file" ]; then
      return 0
    fi

    zmodload zsh/datetime 2>/dev/null || return 0
    zmodload zsh/stat 2>/dev/null || return 0
    zstat -H cache_stat -- "$cache_file" 2>/dev/null || return 0

    (( EPOCHSECONDS - cache_stat[mtime] >= 86400 ))
  }

  _npkg_refresh_index() {
    emulate -L zsh
    setopt localtraps pipefail

    local system cache_dir cache_file error_file='' temp_file=''
    local pipeline_status=0 signal_status=0

    # Signal traps escape the pipeline boundary, then return the recorded status.
    while true; do
    trap 'signal_status=130; break 1000' INT
    trap 'signal_status=143; break 1000' TERM
    trap 'signal_status=129; break 1000' HUP

    if ! command -v jq >/dev/null 2>&1; then
      print -u2 -r -- 'npkg: jq is required for refresh'
      return 1
    fi

    system=$(_npkg_current_system) || return 1
    cache_dir=$(_npkg_cache_dir) || return 1
    cache_file="${cache_dir}/nixpkgs-attrs-${system}.txt"

    command mkdir -p -- "$cache_dir" || return 1

    {
      temp_file=$(command mktemp "${cache_file}.tmp.XXXXXX") || return 1
      error_file=$(command mktemp "${cache_file}.err.XXXXXX") || return 1

      _npkg_nix eval --json "nixpkgs#legacyPackages.${system}" --apply builtins.attrNames 2>"$error_file" |
        command jq -r '.[]' >"$temp_file"
      pipeline_status=$?
      if (( pipeline_status != 0 )); then
        if [ -s "$error_file" ]; then
          command cat -- "$error_file" >&2
        fi
        return 1
      fi

      command mv -- "$temp_file" "$cache_file" || return 1
      temp_file=''
      print -r -- "$cache_file"
    } always {
      [[ -z $temp_file ]] || command rm -f -- "$temp_file"
      [[ -z $error_file ]] || command rm -f -- "$error_file"
    }
    break
    done

    (( signal_status == 0 )) || return $signal_status
  }

  _npkg_attr_index() {
    emulate -L zsh

    local cache_file
    integer refresh_status

    cache_file=$(_npkg_attr_cache_file) || return 1

    if _npkg_cache_is_stale "$cache_file"; then
      if [ -f "$cache_file" ]; then
        print -u2 -- 'npkg: refreshing the nixpkgs attribute cache...'
      else
        print -u2 -- 'npkg: building the nixpkgs attribute cache...'
      fi

      _npkg_refresh_index >/dev/null
      refresh_status=$?
      if (( refresh_status != 0 )); then
        # An old index beats no picker, for example offline. Ctrl-C still cancels.
        case $refresh_status in 129|130|143) return "$refresh_status" ;; esac
        [ -s "$cache_file" ] || return 1
        print -u2 -- 'npkg: could not refresh the nixpkgs attribute cache; using the existing index'
      fi
    fi

    print -r -- "$cache_file"
  }

  _npkg_require_picker() {
    local action=$1

    if ! command -v jq >/dev/null 2>&1; then
      print -u2 -r -- "npkg: jq is required for interactive ${action}"
      print -u2 -r -- "npkg: install jq, or use a command without a picker, such as 'npkg search <query>'"
      return 1
    fi

    _zsh_require_fzf || return 1

    if [ ! -t 0 ] || [ ! -t 1 ]; then
      print -u2 -r -- "npkg: interactive ${action} requires a terminal"
      return 1
    fi
  }

  _npkg_pick_installables() {
    emulate -L zsh

    local cache_file selection attr query multi_footer
    local -a installables fzf_args context_args preview_args multi_args
    local _c_attr='' _c_muted='' _c_success='' _c_info='' _c0=''

    _npkg_require_picker 'install' || return 1

    if (( $+functions[_ui_is_rich_terminal] )) && _ui_is_rich_terminal; then
      _zsh_theme_sgr accent fg ui && _c_attr=$REPLY
      _zsh_theme_sgr muted fg ui && _c_muted=$REPLY
      _zsh_theme_sgr success fg ui && _c_success=$REPLY
      _zsh_theme_sgr info fg ui && _c_info=$REPLY
      _c0=$'\e[0m'
    fi

    query="${(j: :)@}"
    cache_file=$(_npkg_attr_index) || return 1
    _fzf_picker_multi_args add
    multi_footer=$REPLY
    multi_args=( "${reply[@]}" )
    _fzf_picker_context_args Packages 'Type to filter packages' "$multi_footer"
    context_args=( "${reply[@]}" )
    _fzf_picker_preview_args Package
    preview_args=( "${reply[@]}" )
    fzf_args=(
      "${context_args[@]}"
      "${preview_args[@]}"
      "${multi_args[@]}"
      "--query=$query"
    )

    selection=$(
      _c_attr="$_c_attr" _c_muted="$_c_muted" _c_success="$_c_success" \
      _c_info="$_c_info" _c0="$_c0" \
      command fzf "${fzf_args[@]}" \
        --preview '
            attr={}
            printf "${_c_attr}Attr:${_c0} %s\n" "$attr"
            printf "${_c_attr}Install ref:${_c0} nixpkgs#%s\n\n" "$attr"
            # The fallback is "{ }" because fzf substitutes the attr for an empty brace pair.
            meta_json=$(command nix --extra-experimental-features "nix-command flakes" \
              eval --json --apply "p: { v = p.version or \"\"; d = p.meta.description or \"\"; h = p.meta.homepage or \"\"; }" "nixpkgs#$attr" 2>/dev/null || echo "{ }")

            if [ -z "$meta_json" ] || ! printf "%s\n" "$meta_json" | command jq -r \
              --arg cm "$_c_muted" --arg cs "$_c_success" --arg ci "$_c_info" --arg c0 "$_c0" \
              "
                (if (.d // \"\") != \"\" then \"\(\$cm)Description:\(\$c0)\n\(.d)\n\" else \"\(\$cm)(no description available)\(\$c0)\n\" end),
                (if (.v // \"\") != \"\" then \"\(\$cs)Version:\(\$c0) \(.v)\" else empty end),
                ((.h | if type == \"array\" then map(select(type == \"string\" and length > 0)) | join(\", \") elif type == \"string\" then . else \"\" end) as \$hp | if \$hp != \"\" then \"\(\$ci)Homepage:\(\$c0) \(\$hp)\" else empty end)
              " 2>/dev/null; then
              printf "${_c_muted}(no description available)${_c0}\n\n"
            fi
          ' \
        < "$cache_file"
    ) || {
      local rc=$?
      case $rc in 1|130) return 0 ;; *) return $rc ;; esac
    }

    while IFS= read -r attr; do
      [ -n "$attr" ] && installables+=("nixpkgs#$attr")
    done <<< "$selection"

    (( ${#installables[@]} > 0 )) || return 0
    _npkg_nix profile add "${installables[@]}"
  }

  _npkg_remove_picker() {
    emulate -L zsh
    setopt pipefail

    local candidates selection multi_footer target
    local -a targets fzf_args context_args preview_args multi_args
    local _c_attr='' _c_muted='' _c_info='' _c0=''

    _npkg_require_picker 'remove' || return 1

    if (( $+functions[_ui_is_rich_terminal] )) && _ui_is_rich_terminal; then
      _zsh_theme_sgr accent fg ui && _c_attr=$REPLY
      _zsh_theme_sgr muted fg ui && _c_muted=$REPLY
      _zsh_theme_sgr info fg ui && _c_info=$REPLY
      _c0=$'\e[0m'
    fi

    candidates=$(
      _npkg_nix profile list --json |
        command jq -r '
          def clean_text:
            tostring
            | gsub("[\r\n\t]+"; " ")
            | gsub("  +"; " ");

          def manifest_entries:
            if (.elements | type) == "object" then
              .elements
              | to_entries
              | sort_by(.key)
              | map(select(.value.active != false))
              | .[]
              | {
                  target: .key,
                  name: .key,
                  attr: (.value.attrPath // ""),
                  source: (.value.originalUrl // .value.originalUri // .value.url // .value.uri // "")
                }
            elif (.elements | type) == "array" then
              .elements[]
              | select(.active != false)
              | {
                  target: (.storePaths[0] // .attrPath // ""),
                  name: ((.attrPath // (.storePaths[0] // "")) | split(".")[-1]),
                  attr: (.attrPath // ""),
                  source: (.originalUrl // .originalUri // .url // .uri // "")
                }
            else
              empty
            end;

          manifest_entries
          | select(.target != "")
          | [
              .name,
              .attr,
              (.source | clean_text),
              .target
            ]
          | @tsv
        '
    ) || return 1

    if [ -z "$candidates" ]; then
      echo "No packages are installed in the current Nix profile"
      return 0
    fi

    _fzf_picker_multi_args remove
    multi_footer=$REPLY
    multi_args=( "${reply[@]}" )
    _fzf_picker_context_args 'Installed packages' 'Type to filter installed packages' "$multi_footer"
    context_args=( "${reply[@]}" )
    _fzf_picker_preview_args Package
    preview_args=( "${reply[@]}" )
    fzf_args=(
      "${context_args[@]}"
      "${preview_args[@]}"
      "${multi_args[@]}"
      --delimiter=$'\t'
      --with-nth=1,2,3
      --nth=1,2,3
      --accept-nth=4
      --freeze-left=1
      --wrap=word
    )

    selection=$(
      print -r -- "$candidates" |
        _c_attr="$_c_attr" _c_muted="$_c_muted" _c_info="$_c_info" _c0="$_c0" \
        command fzf "${fzf_args[@]}" \
          --preview 'printf "${_c_attr}Name:${_c0} %s\n${_c_muted}Attr:${_c0} %s\n${_c_info}Source:${_c0} %s\n" {1} {2} {3}'
    ) || {
      local rc=$?
      case $rc in 1|130) return 0 ;; *) return $rc ;; esac
    }

    while IFS= read -r target; do
      [ -n "$target" ] && targets+=("$target")
    done <<< "$selection"

    (( ${#targets[@]} > 0 )) || return 0
    _npkg_nix profile remove "${targets[@]}"
  }

  _npkg_set_outdated_state() {
    typeset -g _NPKG_OUTDATED_STATE=$1
    typeset -gi _NPKG_OUTDATED_TOTAL=${2:-0}
    typeset -gi _NPKG_OUTDATED_CHANGED=${3:-0}
    typeset -gi _NPKG_OUTDATED_UNKNOWN=${4:-0}
  }

  _npkg_eval_installable_record() {
    emulate -L zsh

    local source=$1
    local attr_path=$2
    local outputs_json=$3
    local selection apply_expr output_name
    local -a output_names

    if [[ $outputs_json == null ]]; then
      selection='if (package.outputSpecified or false) then [ package.outputName ] else if (package ? meta) && (package.meta ? outputsToInstall) then package.meta.outputsToInstall else [ "out" ]'
    else
      print -r -- "$outputs_json" | command jq -e '
        type == "array"
        and length > 0
        and all(.[]; type == "string" and (. == "*" or test("^[A-Za-z0-9+._?=-]+$")))
        and ((map(select(. == "*")) | length) == 0 or (length == 1 and .[0] == "*"))
      ' >/dev/null 2>&1 || return 1

      output_names=( "${(@f)$(print -r -- "$outputs_json" | command jq -r '.[]')}" )
      if (( ${#output_names[@]} == 1 )) && [[ ${output_names[1]} == '*' ]]; then
        selection='package.outputs or [ "out" ]'
      else
        selection='[ '
        for output_name in "${output_names[@]}"; do
          selection+='"'"$output_name"'" '
        done
        selection+=']'
      fi
    fi

    apply_expr="package:
      let
        selectedOutputs = ${selection};
        outputPath = output:
          if builtins.hasAttr output package
          then builtins.toString (builtins.getAttr output package)
          else throw \"selected output is missing from the evaluated package\";
      in {
        paths = builtins.sort builtins.lessThan (builtins.map outputPath selectedOutputs);
        version = if package ? version then builtins.toString package.version else null;
      }"

    _npkg_nix eval --json "${source}#${attr_path}" --apply "$apply_expr"
  }

  # Reap only the caller's recorded workers; a cancelled worker stops its peers.
  _npkg_wait_workers() {
    local pid worker_status wait_mode=${1:-all}
    integer reaped
    # Optional builtin sleep; retain the existing full drain if unavailable.
    if [[ $wait_mode == available ]]; then
      zmodload zsh/zselect 2>/dev/null || wait_mode=all
    fi
    while (( ${#job_pids} )); do
      reaped=0
      for pid in "${job_pids[@]}"; do
        if [[ $wait_mode == available ]] && _zsh_owned_job_is_running "$pid"; then
          continue
        fi
        while true; do
          wait "$pid" 2>/dev/null
          worker_status=$?
          # A wrapper signal interrupts wait before the worker finishes cleanup.
          case $worker_status in
            129|130|143)
              (( interrupted )) && _zsh_owned_job_is_running "$pid" && continue
              ;;
          esac
          break
        done
        job_pids=( "${(@)job_pids:#$pid}" )
        unset "job_identities[$pid]"
        reaped=1
        case $worker_status in
          129|130|143)
            if (( ! interrupted )); then
              interrupted=$worker_status
              _zsh_stop_owned_jobs "${job_pids[@]}"
            fi
            ;;
        esac
      done
      [[ $wait_mode == available ]] && (( reaped )) && return 0
      # Poll only owned workers, at most eight, every 0.1s without sleep processes.
      (( ${#job_pids} )) && zselect -t 10 2>/dev/null
    done
    job_pids=()
  }

  # Decode jq @tsv fields plus our explicit NUL escape. No eval or locale-dependent
  # byte conversion; literal backslashes remain distinct from encoded controls.
  _npkg_decode_field() {
    emulate -L zsh
    local value=$1 char output=''
    integer index
    if [[ $value != *\\* ]]; then
      REPLY=$value
      return 0
    fi
    for (( index=1; index<=${#value}; index++ )); do
      char=${value[$index]}
      if [[ $char == \\ ]]; then
        (( index++ ))
        case ${value[$index]-} in
          \\) char='\' ;;
          n) char=$'\n' ;;
          r) char=$'\r' ;;
          t) char=$'\t' ;;
          0) char=$'\0' ;;
          *) return 1 ;;
        esac
      fi
      output+=$char
    done
    REPLY=$output
  }

  # Decode a field, then strip trailing newlines as command substitution used to.
  _npkg_decode_trimmed() {
    _npkg_decode_field "$1" || return 1
    while [[ $REPLY == *$'\n' ]]; do REPLY=${REPLY%$'\n'}; done
  }

  # One jq pass per evaluation record; stdin avoids argv size limits for
  # records/installed paths. Multi-value streams keep the legacy rules: the last
  # value decides validity, versions join with newlines, and paths never match.
  _npkg_eval_summary() {
    emulate -L zsh
    setopt pipefail
    local kind=$1 installed=$2 record=$3
    { print -r -- "$installed"; print -r -- "$record"; } |
      command jq -rs --arg kind "$kind" '
        def version_ok: type == "object" and (.version == null or (.version | type) == "string");
        def paths_ok: .paths | type == "array" and length > 0 and all(.[]; type == "string" and length > 0);
        .[0] as $installed | .[1:] as $values
        | if ($values | length) > 0
             and ($values[-1] | version_ok and ($kind == "locked" or paths_ok))
          then ["valid",
                ([$values[] | select(version_ok) | .version | if . == null or . == "" then "?" else . end] | join("\n")),
                (if $kind == "locked" then ""
                 elif ($values | length) == 1
                      and ($installed | sort | unique) == ($values[0].paths | sort | unique) then "current"
                 else "changed" end)]
          else ["invalid"] end
        | @tsv | gsub("\u0000"; "\\0")
      ' 2>/dev/null
  }

  # Decode `nix profile list --json` on stdin, whatever shape this Nix version
  # uses (elements as an object or an array), into one TSV row per active entry:
  # name, attrPath, originalUrl, lockedUri, storePaths, outputs, valid. With the
  # "list" mode a version guessed from the first store path name is appended.
  _npkg_profile_entries() {
    emulate -L zsh
    command jq -r --arg mode "${1:-}" '
        def text: if type == "string" then . else "" end;
        def manifest_entries:
          if (.elements | type) == "object" then
            .elements
            | to_entries
            | sort_by(.key)
            | .[]
            | {
                fallbackName: .key,
                value: (.value | if type == "object" then . else {} end)
              }
          else
            .elements
            | to_entries[]
            | {
                fallbackName: "element-\(.key + 1)",
                value: (.value | if type == "object" then . else {} end)
              }
          end;

        manifest_entries
        | .fallbackName as $fallback
        | .value as $value
        | select($value.active != false)
        | (($value.attrPath // "") | text) as $attr
        | (($value.originalUrl // $value.originalUri // "") | text) as $original
        | (($value.uri // $value.url // "") | text) as $locked
        | ($value.storePaths // null) as $stores
        | {
            displayName: (
              if (($value.name // "") | text) != "" then (($value.name // "") | text)
              elif $attr != "" then ($attr | split(".") | last)
              elif (($stores | type) == "array" and ($stores | length) > 0 and (($stores[0] | type) == "string")) then ($stores[0] | split("/") | last)
              else $fallback
              end
            ),
            attrPath: $attr,
            originalUrl: $original,
            lockedUri: $locked,
            storePaths: $stores,
            outputs: ($value.outputs // null)
          }
        | ((.displayName | type == "string" and length > 0)
        and (.attrPath | type == "string" and length > 0)
        and (.originalUrl | type == "string" and length > 0)
        and (.lockedUri | type == "string")
        and (.storePaths | type == "array" and length > 0 and all(.[]; type == "string" and length > 0))
        and (
          .outputs == null
          or (
            (.outputs | type) == "array"
            and (.outputs | length) > 0
            and all(.outputs[]; type == "string" and (. == "*" or test("^[A-Za-z0-9+._?=-]+$")))
            and (([.outputs[] | select(. == "*")] | length) == 0 or ((.outputs | length) == 1 and .outputs[0] == "*"))
          )
        )) as $valid
        | [ .displayName, .attrPath, .originalUrl, .lockedUri,
            (.storePaths | tojson), (.outputs | tojson),
            (if $valid then "1" else "0" end) ]
        | if $mode == "list" then
            . + [ (first(
                (.[4] | fromjson | if type == "array" and length > 0 then .[0] else "" end)
                | split("/") | last | sub("^[a-z0-9]{32}-"; "")
                | match("^.*?-([0-9].*)$").captures[0].string
                | sub("-(bin|dev|lib|man|doc|info|debug|static)$"; "")
              ) // "-") ]
          else . end
        | @tsv | gsub("\u0000"; "\\0")
      '
  }

  # Compact profile listing: one package per line (name, version, flake
  # attribute). Anything unexpected falls back to the native listing.
  _npkg_list() {
    emulate -L zsh
    local IFS=$' \t\n'

    local json entries entry REPLY
    local -a fields names versions attrs
    integer index name_width=4 version_width=7

    command -v jq >/dev/null 2>&1 || { _npkg_nix profile list; return; }
    json=$(_npkg_nix profile list --json 2>/dev/null) || { _npkg_nix profile list; return; }
    print -r -- "$json" | command jq -e '
      type == "object"
      and (((.elements | type) == "object") or ((.elements | type) == "array"))
    ' >/dev/null 2>&1 || { _npkg_nix profile list; return; }
    entries=$(print -r -- "$json" | _npkg_profile_entries list) || { _npkg_nix profile list; return; }

    while IFS= read -r entry; do
      [[ -n $entry ]] || continue
      fields=( "${(@ps:\t:)entry}" )
      (( ${#fields} == 8 )) || { _npkg_nix profile list; return; }
      for (( index = 1; index <= 8; index++ )); do
        _npkg_decode_trimmed "${fields[$index]}" || { _npkg_nix profile list; return; }
        fields[$index]=$REPLY
      done
      _ui_safe_text_reply "${fields[1]}"
      names+=("$REPLY")
      _ui_safe_text_reply "${fields[8]}"
      versions+=("$REPLY")
      _ui_safe_text_reply "${fields[2]:--}"
      attrs+=("$REPLY")
    done <<< "$entries"

    if (( ${#names} == 0 )); then
      print -r -- 'No packages in the current profile.'
      return 0
    fi

    for (( index = 1; index <= ${#names}; index++ )); do
      (( ${#names[index]} > name_width )) && name_width=${#names[index]}
      (( ${#versions[index]} > version_width )) && version_width=${#versions[index]}
    done

    printf '%-*s  %-*s  %s\n' "$name_width" NAME "$version_width" VERSION ATTRIBUTE
    for (( index = 1; index <= ${#names}; index++ )); do
      printf '%-*s  %-*s  %s\n' "$name_width" "${names[index]}" "$version_width" "${versions[index]}" "${attrs[index]}"
    done
  }

  _npkg_outdated() {
    emulate -L zsh
    local IFS=$' \t\n'
    setopt pipefail localtraps NO_MONITOR NO_NOTIFY

    _npkg_set_outdated_state partial 0 0 0

    if ! command -v jq >/dev/null 2>&1; then
      print -u2 -r -- 'npkg: jq is required for outdated'
      return 1
    fi

    local profile_json profile_error_file profile_capture_dir profile_error entry_data entry_json name attr_path source locked_uri
    local store_paths_json outputs_json structural_value
    local REPLY eval_summary
    local -a entry_fields eval_fields
    integer field_index
    local tmp_dir current_record locked_record
    local installed_version available_version package_state display_state marker role detail error_output
    local width name_width version_width visible_count more
    local current_file locked_file pid
    integer pkg_count=0 changed=0 unknown=0 idx interrupted=0
    integer max_jobs=8
    local -a names attrs sources locked_uris installed_path_sets output_specs structurally_valid
    local -a installed_versions available_versions statuses unknown_details job_pids worker_fields
    local -A job_identities
    local worker_stat _ZSH_QUERY_ROOT_PID _ZSH_QUERY_ROOT_IDENTITY
    local -a inherited_cleanup_dirs
    if (( ${funcstack[(Ie)_upkg_run_outdated_nix]} )); then
      inherited_cleanup_dirs=( "${_ZSH_QUERY_ROOT_CLEANUP_DIRS[@]-}" )
    fi
    local -a _ZSH_QUERY_ROOT_CLEANUP_DIRS=( "${inherited_cleanup_dirs[@]}" )
    zmodload zsh/system || return 1
    _ZSH_QUERY_ROOT_PID=$sysparams[pid]
    worker_stat=$(</proc/$_ZSH_QUERY_ROOT_PID/stat)
    worker_fields=( ${=${worker_stat##*\) }} )
    _ZSH_QUERY_ROOT_IDENTITY=${worker_fields[20]}

    profile_capture_dir=$(command mktemp -d "${TMPDIR:-/tmp}/npkg-profile.XXXXXX") || {
      print -u2 -r -- 'npkg: failed to create temporary storage for outdated'
      return 1
    }
    _ZSH_QUERY_ROOT_CLEANUP_DIRS+=( "$profile_capture_dir" )
    profile_error_file="$profile_capture_dir/stderr"
    local profile_status
    {
      _zsh_run_owned_query _npkg_nix profile list --json >"$profile_capture_dir/stdout" 2>"$profile_error_file"
      profile_status=$?
      profile_json=$(<"$profile_capture_dir/stdout")
      profile_error=$(<"$profile_error_file")
    } always {
      command rm -rf -- "$profile_capture_dir"
    }
    if (( profile_status != 0 )); then
      case $profile_status in 129|130|143) return "$profile_status" ;; esac
      print -u2 -r -- 'npkg: failed to read the Nix profile'
      if [[ -n $profile_error ]]; then
        _ui_safe_text_reply "$profile_error"
        print -u2 -r -- "npkg: diagnostic: $REPLY"
      fi
      return 1
    fi

    print -r -- "$profile_json" | command jq -e '
      type == "object"
      and (((.elements | type) == "object") or ((.elements | type) == "array"))
    ' >/dev/null 2>&1 || {
      print -u2 -r -- 'npkg: failed to parse the Nix profile JSON'
      return 1
    }

    entry_data=$(
      print -r -- "$profile_json" | _npkg_profile_entries
    ) || {
      print -u2 -r -- 'npkg: failed to parse the Nix profile elements'
      return 1
    }

    while IFS= read -r entry_json; do
      [[ -n $entry_json ]] || continue

      entry_fields=( "${(@ps:\t:)entry_json}" )
      (( ${#entry_fields} == 7 )) || {
        print -u2 -r -- 'npkg: failed to decode the Nix profile fields'
        return 1
      }
      for (( field_index=1; field_index<=7; field_index++ )); do
        _npkg_decode_trimmed "${entry_fields[$field_index]}" || return 1
        entry_fields[$field_index]=$REPLY
      done
      name=$entry_fields[1]
      attr_path=$entry_fields[2]
      source=$entry_fields[3]
      locked_uri=$entry_fields[4]
      store_paths_json=$entry_fields[5]
      outputs_json=$entry_fields[6]
      structural_value=$entry_fields[7]

      _ui_safe_text_reply "$name"
      names+=("$REPLY")
      attrs+=("$attr_path")
      sources+=("$source")
      locked_uris+=("$locked_uri")
      installed_path_sets+=("$store_paths_json")
      output_specs+=("$outputs_json")
      structurally_valid+=("$structural_value")
    done <<< "$entry_data"

    pkg_count=${#names[@]}
    if (( pkg_count == 0 )); then
      _npkg_set_outdated_state current 0 0 0
      echo "No active packages found in the current profile."
      return 0
    fi

    # upkg's Nix section shows its own progress and a Checked row instead.
    [[ -n ${_NPKG_OUTDATED_EMBEDDED:-} ]] || echo "Checking $pkg_count package(s) for changes..."

    tmp_dir=$(command mktemp -d "${TMPDIR:-/tmp}/npkg-outdated.XXXXXX") || {
      print -u2 -r -- 'npkg: failed to create temporary storage for outdated'
      return 1
    }
    [[ -n $tmp_dir && -d $tmp_dir ]] || {
      print -u2 -r -- 'npkg: failed to create temporary storage for outdated'
      return 1
    }

    _ZSH_QUERY_ROOT_CLEANUP_DIRS+=( "$tmp_dir" )
    trap 'command rm -rf -- "$tmp_dir"' EXIT
    trap 'interrupted=130; _zsh_stop_owned_jobs "${job_pids[@]}"' INT
    trap 'interrupted=143; _zsh_stop_owned_jobs "${job_pids[@]}"' TERM
    trap 'interrupted=129; _zsh_stop_owned_jobs "${job_pids[@]}"' HUP

    for (( idx = 1; idx <= pkg_count; idx++ )); do
      (( interrupted )) && break
      (( structurally_valid[$idx] )) || continue

      (
        trap - EXIT INT TERM HUP
        local evaluation_status
        _zsh_run_owned_query _npkg_eval_installable_record \
          "${sources[$idx]}" \
          "${attrs[$idx]}" \
          "${output_specs[$idx]}" \
          >"${tmp_dir}/${idx}.current" \
          2>"${tmp_dir}/${idx}.current.error"
        evaluation_status=$?
        case $evaluation_status in 129|130|143) exit "$evaluation_status" ;; esac

        if [[ -n ${locked_uris[$idx]} ]]; then
          _zsh_run_owned_query _npkg_eval_installable_record \
            "${locked_uris[$idx]}" \
            "${attrs[$idx]}" \
            "${output_specs[$idx]}" \
            >"${tmp_dir}/${idx}.locked" \
            2>"${tmp_dir}/${idx}.locked.error"
          evaluation_status=$?
          case $evaluation_status in 129|130|143) exit "$evaluation_status" ;; esac
        fi
        :
      ) &
      job_pids+=("$!")
      if [[ -r /proc/${job_pids[-1]}/stat ]] &&
          { worker_stat=$(</proc/${job_pids[-1]}/stat); } 2>/dev/null; then
        worker_fields=( ${=${worker_stat##*\) }} )
        job_identities[${job_pids[-1]}]=${worker_fields[20]-}
      fi

      if (( interrupted )); then
        _zsh_stop_owned_jobs "${job_pids[-1]}"
        break
      fi

      if (( ${#job_pids[@]} >= max_jobs )); then
        _npkg_wait_workers available
        (( interrupted )) && break
      fi
    done

    _npkg_wait_workers

    if (( interrupted )); then
      trap - INT TERM HUP
      command rm -rf -- "$tmp_dir"
      trap - EXIT
      return "$interrupted"
    fi

    for (( idx = 1; idx <= pkg_count; idx++ )); do
      (( interrupted )) && break
      installed_version='?'
      available_version='?'
      package_state=unknown
      detail=''
      current_file="${tmp_dir}/${idx}.current"
      locked_file="${tmp_dir}/${idx}.locked"

      if (( ! structurally_valid[$idx] )); then
        detail='incomplete profile data (an evaluable flake source, attribute, and installed outputs are required)'
      fi

      if [[ -s $locked_file ]]; then
        locked_record=$(<"$locked_file")
        eval_summary=$(_npkg_eval_summary locked null "$locked_record") || eval_summary=invalid
        eval_fields=( "${(@ps:\t:)eval_summary}" )
        if [[ ${eval_fields[1]-} == valid && ${#eval_fields} == 3 ]]; then
          _npkg_decode_trimmed "$eval_fields[2]" || return 1
          _ui_safe_text_reply "$REPLY"
          installed_version=$REPLY
        fi
      fi

      if (( structurally_valid[$idx] )) && [[ -s $current_file ]]; then
        current_record=$(<"$current_file")
        eval_summary=$(_npkg_eval_summary current "${installed_path_sets[$idx]}" "$current_record") || eval_summary=invalid
        eval_fields=( "${(@ps:\t:)eval_summary}" )
        if [[ ${eval_fields[1]-} == valid && ${#eval_fields} == 3 ]]; then
          _npkg_decode_trimmed "$eval_fields[2]" || return 1
          _ui_safe_text_reply "$REPLY"
          available_version=$REPLY
          package_state=$eval_fields[3]
          [[ $package_state != changed ]] || (( changed++ ))
        else
          detail='evaluation returned unusable output-path data'
        fi
      elif (( structurally_valid[$idx] )); then
        if [[ -s "${tmp_dir}/${idx}.current.error" ]]; then
          error_output=$(<"${tmp_dir}/${idx}.current.error")
          _ui_safe_text_reply "$error_output"
          detail="evaluation failed: $REPLY"
        else
          detail='evaluation failed without a diagnostic'
        fi
      fi

      if [[ $package_state == unknown ]]; then
        (( unknown++ ))
      fi

      installed_versions+=("$installed_version")
      available_versions+=("$available_version")
      statuses+=("$package_state")
      unknown_details+=("$detail")
    done

    trap - INT TERM HUP
    if (( interrupted )); then
      command rm -rf -- "$tmp_dir"
      trap - EXIT
      return "$interrupted"
    fi

    command rm -rf -- "$tmp_dir"
    trap - EXIT

    if (( unknown > 0 )); then
      _npkg_set_outdated_state partial "$pkg_count" "$changed" "$unknown"
    elif (( changed > 0 )); then
      _npkg_set_outdated_state changed "$pkg_count" "$changed" 0
    else
      _npkg_set_outdated_state current "$pkg_count" 0 0
    fi

    if _ui_plain_mode; then
      printf '\n'
      printf '%-25s %-20s %-20s %s\n' 'Package' 'Installed' 'Available' 'Status'
      printf '%-25s %-20s %-20s %s\n' '-------' '---------' '---------' '------'

      for (( idx = 1; idx <= pkg_count; idx++ )); do
        case ${statuses[$idx]} in
          changed) display_state='change available' ;;
          *) display_state=${statuses[$idx]} ;;
        esac
        printf '%-25s %-20s %-20s %s\n' \
          "${names[$idx]}" \
          "${installed_versions[$idx]}" \
          "${available_versions[$idx]}" \
          "$display_state"
      done

      if (( unknown > 0 )); then
        for (( idx = 1; idx <= pkg_count; idx++ )); do
          [[ ${statuses[$idx]} == unknown ]] || continue
          printf 'Unknown: %s - %s\n' "${names[$idx]}" "${unknown_details[$idx]}"
        done
      fi

      printf '\n'
      if (( unknown > 0 )); then
        printf 'Partial result: %d change(s) available; %d unknown.\n' "$changed" "$unknown"
        return 1
      elif (( changed > 0 )); then
        printf '%d change(s) available. Run: npkg upgrade\n' "$changed"
      else
        printf 'Everything is up to date.\n'
      fi
      return 0
    fi

    _ui_term_width_reply
    width=$REPLY
    if (( width >= 120 )); then
      name_width=28
      version_width=18
    elif (( width >= 80 )); then
      name_width=22
      version_width=14
    else
      name_width=16
      version_width=10
    fi

    # Rows that need attention come first and are never hidden. Only current
    # rows give way when the terminal is short.
    local -a display_rows current_rows
    integer status_width=18
    for (( idx = 1; idx <= pkg_count; idx++ )); do
      if [[ ${statuses[$idx]} == current ]]; then
        current_rows+=( "$idx" )
      else
        display_rows+=( "$idx" )
      fi
    done
    visible_count=$(_ui_visible_count "$pkg_count" "$pkg_count" 10)
    visible_count=$(( visible_count - ${#display_rows} ))
    (( visible_count < 0 )) && visible_count=0
    (( visible_count > ${#current_rows} )) && visible_count=${#current_rows}
    more=$(( ${#current_rows} - visible_count ))
    display_rows+=( "${(@)current_rows[1,visible_count]}" )

    # Inside upkg's dashboard the Nix section heading already titles the table.
    if [[ -n ${_NPKG_OUTDATED_EMBEDDED:-} ]]; then
      _ui_panel_kv 'Checked' "$pkg_count package(s)" muted text
    else
      _ui_title_line 'Nix Package Drift' "$pkg_count package(s) checked" accent '󱄅' '*'
      _ui_panel_kv 'Command' 'npkg outdated' muted text
      _ui_section_break
    fi

    _ui_panel_prefix
    _ui_color muted
    _ui_pad left "$status_width" 'Status'
    print -nr -- ' '
    _ui_pad left "$name_width" 'Package'
    print -nr -- ' '
    _ui_pad left "$version_width" 'Installed'
    print -nr -- ' '
    _ui_pad left "$version_width" 'Available'
    _ui_reset
    print ''

    local name_cell inst_cell avail_cell
    for idx in "${display_rows[@]}"; do
      package_state=${statuses[$idx]}
      case $package_state in
        current) marker=current; role=success ;;
        changed) marker='change available'; role=warning ;;
        *) marker=unknown; role=danger ;;
      esac

      _ui_safe_truncate_marker_reply '...' "$name_width" "${names[$idx]}"
      _ui_pad_reply left "$name_width" "$REPLY"; name_cell=$REPLY
      _ui_safe_truncate_marker_reply '...' "$version_width" "${installed_versions[$idx]}"
      _ui_pad_reply left "$version_width" "$REPLY"; inst_cell=$REPLY
      _ui_safe_truncate_marker_reply '...' "$version_width" "${available_versions[$idx]}"
      _ui_pad_reply left "$version_width" "$REPLY"; avail_cell=$REPLY

      _ui_panel_prefix
      _ui_badge "$marker" "$role"
      _ui_repeat "$(( status_width - ${#marker} - 2 ))" ' '
      print -nr -- ' '
      _ui_color text
      print -nr -- "$name_cell"
      _ui_reset
      print -nr -- ' '
      _ui_color muted
      print -nr -- "$inst_cell"
      _ui_reset
      print -nr -- ' '
      _ui_color info
      print -nr -- "$avail_cell"
      _ui_reset
      print ''
    done

    if (( more > 0 )); then
      _ui_panel_kv 'More' "+${more} current not shown" muted muted
    fi

    if (( unknown > 0 )); then
      for (( idx = 1; idx <= pkg_count; idx++ )); do
        [[ ${statuses[$idx]} == unknown ]] || continue
        _ui_panel_kv 'Unknown' "${names[$idx]} - ${unknown_details[$idx]}" danger text
      done
    fi

    _ui_section_break
    print -nr -- '  '
    if (( unknown > 0 )); then
      _ui_color danger
      print -r -- "Partial result: $changed change(s) available; $unknown unknown."
      _ui_reset
      return 1
    elif (( changed > 0 )); then
      _ui_color warning
      print -r -- "$changed change(s) available. Run npkg upgrade to apply."
    else
      _ui_color success
      print -r -- 'Everything is up to date.'
    fi
    _ui_reset
  }

  npkg() {
    emulate -L zsh

    local cmd=${1:-help}
    local installable argument
    local literal_query=0
    local -a expanded query_args

    if (( $# > 0 )); then
      shift
    fi

    # Validate helper-owned arguments before cache/evaluation/picker work.
    # Native passthrough commands keep their own option handling below.
    case $cmd in
      refresh|outdated|check|diff)
        for argument in "$@"; do
          case $argument in
            -h|--help) _npkg_helper_usage "$cmd"; return 0 ;;
          esac
        done
        if (( $# > 0 )); then
          print -u2 -r -- "npkg: $cmd: unsupported arguments; this command accepts no operands"
          _npkg_helper_usage "$cmd" >&2
          return 1
        fi
        ;;
      find|pick|fzf)
        for argument in "$@"; do
          if (( ! literal_query )); then
            case $argument in
              --) literal_query=1; continue ;;
              -h|--help) _npkg_helper_usage "$cmd"; return 0 ;;
            esac
          fi
          query_args+=("$argument")
        done
        set -- "${query_args[@]}"
        ;;
    esac

    case $cmd in
      install|add|i)
        if (( $# == 0 )); then
          _npkg_pick_installables
          return
        fi

        # Options change how operands are read (for example --file, --expr, or
        # option values), so any option selects native passthrough.
        if (( ${@[(I)-*]} )); then
          _npkg_nix profile add "$@"
          return
        fi

        for installable in "$@"; do
          case $installable in
            *'#'*|*':'*|/*|./*|../*) expanded+=("$installable") ;;
            *) expanded+=("nixpkgs#$installable") ;;
          esac
        done

        _npkg_nix profile add "${expanded[@]}"
        ;;
      find|pick|fzf)
        _npkg_pick_installables "$@"
        ;;
      search|s)
        if (( $# == 0 )); then
          print -u2 -r -- 'npkg: search needs a query'
          print -u2 -r -- 'Usage: npkg search <query>'
          return 1
        fi

        if [[ $1 == -* ]]; then
          _npkg_nix search "$@"
        else
          _npkg_nix search nixpkgs "$@"
        fi
        ;;
      list|ls)
        # A compact table only for the bare form; any argument is native.
        if (( $# == 0 )); then
          _npkg_list
        else
          _npkg_nix profile list "$@"
        fi
        ;;
      refresh)
        _npkg_refresh_index >/dev/null || return 1
        echo 'Refreshed nixpkgs attribute cache'
        ;;
      remove|rm|uninstall|delete)
        if (( $# == 0 )); then
          _npkg_remove_picker
        else
          _npkg_nix profile remove "$@"
        fi
        ;;
      outdated|check|diff)
        _npkg_outdated
        ;;
      upgrade|up|update)
        if (( $# == 0 )); then
          _npkg_nix profile upgrade --all
        else
          _npkg_nix profile upgrade "$@"
        fi
        ;;
      help|-h|--help)
        _npkg_usage
        ;;
      *)
        _ui_usage_error npkg 'npkg <command> [args]' "unknown command: $cmd" "$cmd" \
          install add i find pick fzf search s list ls refresh remove rm uninstall delete \
          outdated check diff upgrade up update help
        ;;
    esac
  }

