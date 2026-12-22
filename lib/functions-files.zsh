# Trusted lazy files implementations; loaded by functions-catalogue.zsh.

_extract_usage() {
  print 'Usage: extract [--keep] [--destination <dir>] <file>'
  print 'Extract the files from an archive, or decompress one file.'
  print ''
  print 'Options:'
  print '  -k, --keep, --keep-input         Keep the compressed input file'
  print '  -C, --destination, --dest <dir>  Extract into this existing directory'
  print '  -h, --help                       Show this help text'
  print '  --                               End the options. Then a name can start with -'
  print ''
  print 'Input files:'
  print '  extract keeps archives (for example .tar.gz, .zip, .rar, .7z) and .zst files.'
  print '  extract removes other .gz, .bz2, .xz, .lzma, and .Z files after a success.'
  print '  To keep these files, use --keep. --destination also keeps them.'
  print ''
  print 'Supported types:'
  print '  tar, zip, rar, 7z, gzip, bzip2, xz, zstd, lzma, lzip, compress'
}

_extract_stream_to() {
  emulate -L zsh

  local output=$1 source=$2 tool=$3 temp rc permissions
  local -a source_mode

  temp=$(command mktemp "${output}.partial.XXXXXX") || {
    print -u2 -r -- "extract: cannot create a temporary file next to '$output'"
    return 1
  }
  {
    command "$tool" -c "$source" >| "$temp" || return $?
    # mktemp creates 0600 files; keep the input's permissions like the native
    # in-place decompressors do.
    zmodload -F zsh/stat b:zstat 2>/dev/null &&
      zstat -A source_mode +mode -- "$source" 2>/dev/null &&
      printf -v permissions '%o' $(( source_mode[1] & 8#777 )) &&
      command chmod -- "$permissions" "$temp" || {
        print -u2 -r -- "extract: cannot apply the input permissions to '$output'"
        return 1
      }
    # Same-directory hard-link publication refuses every existing destination,
    # including a dangling symlink, without a check-then-overwrite race.
    command ln -T -- "$temp" "$output" || {
      print -u2 -r -- "extract: cannot write '$output'; a file with this name must not exist"
      return 1
    }
  } always {
    command rm -f -- "$temp"
  }

}

# Extract any archive. Archive formats retain their input. Bare compressed
# files normally use the native decompressor for in-place extraction.
extract() {
  emulate -L zsh
  setopt localoptions noclobber

  local archive_arg='' destination='' archive archive_match output rc arg value sevenzip decoder=''
  local -i keep_input=0 options_done=0
  local -a operands tar_args unzip_args

  while (( $# > 0 )); do
    arg=$1
    shift
    if (( ! options_done )); then
      case $arg in
        -h|--help)
          _extract_usage
          return 0
          ;;
        -k|--keep|--keep-input)
          keep_input=1
          continue
          ;;
        -C|--destination|--dest)
          if (( $# == 0 )); then
            print -u2 -r -- 'extract: missing value for --destination'
            _extract_usage >&2
            return 1
          fi
          destination=$1
          [[ -n $destination ]] || {
            print -u2 -r -- 'extract: --destination requires a directory'
            _extract_usage >&2
            return 1
          }
          shift
          continue
          ;;
        --destination=*|--dest=*)
          destination=${arg#*=}
          [[ -n $destination ]] || {
            print -u2 -r -- 'extract: --destination requires a directory'
            _extract_usage >&2
            return 1
          }
          continue
          ;;
        --)
          options_done=1
          continue
          ;;
        -*)
          _ui_usage_error extract 'extract [--keep] [--destination <dir>] <file>' "unknown option: $arg" "$arg" \
            --keep --keep-input --destination --dest --help
          return 1
          ;;
      esac
    fi
    operands+=("$arg")
  done

  if (( ${#operands[@]} != 1 )); then
    print -u2 -r -- 'extract: expected exactly one archive file'
    _extract_usage >&2
    return 1
  fi
  archive_arg=${operands[1]}
  if [ ! -f "$archive_arg" ]; then
    print -u2 -r -- "extract: '$archive_arg' is not a valid file"
    return 1
  fi
  if [[ -n $destination && ! -d $destination ]]; then
    print -u2 -r -- "extract: destination '$destination' is not a directory"
    return 1
  fi

  # Normalize the operand without replacing a symlink with its target.
  archive=${archive_arg:a}
  [[ -n $destination ]] && destination=${destination:A}

  # Suffixes match case-insensitively; only compress keeps its uppercase .Z.
  if [[ $archive == *.Z ]]; then
    archive_match=$archive
  else
    archive_match=${archive:l}
  fi

  case $archive_match in
    *.tar.bz2)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xjf "$archive"
      ;;
    *.tar.gz)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xzf "$archive"
      ;;
    *.tar.xz)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xJf "$archive"
      ;;
    *.tar.zst)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" --zstd -xf "$archive"
      ;;
    *.tar.lzma)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" --lzma -xf "$archive"
      ;;
    *.tar.lz)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" --lzip -xf "$archive"
      ;;
    *.tar)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xf "$archive"
      ;;
    *.tbz)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xjf "$archive"
      ;;
    *.txz)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xJf "$archive"
      ;;
    *.tbz2)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xjf "$archive"
      ;;
    *.tgz)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" -xzf "$archive"
      ;;
    *.tzst)
      [[ -n $destination ]] && tar_args=(-C "$destination")
      command tar "${tar_args[@]}" --zstd -xf "$archive"
      ;;
    *.zip)
      command -v unzip >/dev/null 2>&1 || { print -u2 -r -- "extract: unzip is required to extract '$archive_arg'"; return 1; }
      [[ -n $destination ]] && unzip_args=(-d "$destination")
      command unzip "${unzip_args[@]}" -- "$archive"
      ;;
    *.rar)
      command -v unrar >/dev/null 2>&1 || { print -u2 -r -- "extract: unrar is required to extract '$archive_arg'"; return 1; }
      if [[ -n $destination ]]; then
        command unrar x "$archive" "$destination/"
      else
        command unrar x "$archive"
      fi
      ;;
    *.7z)
      for sevenzip in 7z 7zz 7za ''; do
        [[ -z $sevenzip ]] && break
        command -v $sevenzip >/dev/null 2>&1 && break
      done
      [[ -n $sevenzip ]] || { print -u2 -r -- "extract: 7z, 7zz, or 7za is required to extract '$archive_arg'"; return 1; }
      if [[ -n $destination ]]; then
        command $sevenzip x "$archive" "-o$destination"
      else
        command $sevenzip x "$archive"
      fi
      ;;
    *.bz2)
      command -v bunzip2 >/dev/null 2>&1 || { print -u2 -r -- "extract: bunzip2 is required to extract '$archive_arg'"; return 1; }
      decoder=bunzip2
      ;;
    *.gz)
      command -v gunzip >/dev/null 2>&1 || { print -u2 -r -- "extract: gunzip is required to extract '$archive_arg'"; return 1; }
      decoder=gunzip
      ;;
    *.xz)
      command -v unxz >/dev/null 2>&1 || { print -u2 -r -- "extract: unxz is required to extract '$archive_arg'"; return 1; }
      decoder=unxz
      ;;
    *.lzma)
      command -v unlzma >/dev/null 2>&1 || { print -u2 -r -- "extract: unlzma is required to extract '$archive_arg'"; return 1; }
      decoder=unlzma
      ;;
    *.zst)
      command -v unzstd >/dev/null 2>&1 || { print -u2 -r -- "extract: unzstd is required to extract '$archive_arg'"; return 1; }
      decoder=unzstd
      ;;
    *.Z)
      command -v uncompress >/dev/null 2>&1 || { print -u2 -r -- "extract: uncompress is required to extract '$archive_arg'"; return 1; }
      decoder=uncompress
      ;;
    *)
      print -u2 -r -- "extract: cannot extract '$archive_arg'; unsupported archive type"
      return 1
      ;;
  esac || return $?
  [[ -n $decoder ]] || return 0

  output="${destination:-${archive:h}}/${archive:t:r}"
  if [[ -n $destination || ( $decoder == uncompress && $keep_input == 1 ) ]]; then
    _extract_stream_to "$output" "$archive" "$decoder"
  elif [[ $decoder != uncompress && ${archive:e} != ${archive_match:e} ]]; then
    # Native suffix detection can reject .XZ or append .out to .BZ2.
    # Publish first and only remove the original if it is still the same file.
    local -A before after
    zmodload -F zsh/stat b:zstat || return 1
    zstat -LH before -- "$archive" || return 1
    if [[ -L $archive || ( $keep_input == 0 && $decoder != unzstd && $before[nlink] != 1 ) ]]; then
      print -u2 -r -- "extract: '$archive_arg' is a symlink or has a hard link; use --destination to extract it"
      return 1
    fi
    _extract_stream_to "$output" "$archive" "$decoder" || return $?
    if (( ! keep_input )) && [[ $decoder != unzstd ]]; then
      zstat -LH after -- "$archive" || return 1
      local field
      for field in device inode nlink size mtime ctime; do
        if [[ $before[$field] != $after[$field] ]]; then
          print -u2 -r -- "extract: '$archive_arg' changed during the extraction; extract did not remove it"
          return 1
        fi
      done
      # Like the native decoders, unlink read-only inputs without a TTY prompt.
      command rm -f -- "$archive"
    fi
  elif [[ $decoder == unzstd ]]; then
    command unzstd -q -- "$archive"
  elif [[ $decoder == uncompress ]]; then
    command uncompress "$archive"
  elif (( keep_input )); then
    command "$decoder" -k -- "$archive"
  else
    command "$decoder" -- "$archive"
  fi
}

# Create directory and cd into it
mkcd() {
  emulate -L zsh
  setopt auto_pushd pushd_ignore_dups pushd_silent

  case ${1:-} in
    -h|--help)
      print 'Usage: mkcd <directory>'
      print 'Make the directory if it does not exist, then go into it.'
      return 0
      ;;
  esac

  if (( $# != 1 )); then
    print -u2 -r -- 'mkcd: expected exactly one directory'
    print -u2 -r -- 'Usage: mkcd <directory>'
    return 1
  fi

  # A bare -, -N, or +N would select the directory stack instead of the new
  # directory, and CDPATH could redirect a relative name.
  local target=$1
  [[ $target == /* ]] || target=./$target
  command mkdir -p -- "$1" && builtin cd -- "$target"
}

# Print the name-search options without depending on a backend.
_ff_usage() {
  print 'Usage: ff [--pick] [--hidden|--no-hidden] [--no-ignore] [--follow|--no-follow] <pattern> [path]'
  print 'Find files and directories by name. The search ignores letter case.'
  print ''
  print 'Options:'
  print '  --hidden     Include hidden entries (default)'
  print '  --no-hidden  Do not include hidden entries'
  print '  --no-ignore  Include .git directories. With fd, also include ignored entries'
  print '  --follow     Follow symlinks (default)'
  print '  --no-follow  Do not follow symlinks'
  print -r -- '  --pick       Select a match in a picker and open it in $VISUAL or $EDITOR'
  print '  -h, --help   Show this help text'
  print '  --           End the options. Then a pattern can start with -'
  print ''
  print 'The exit status is 1 if there is no match.'
}

# Shared by ff --pick and ft --pick. Both need a ready fzf and a terminal.
_search_pick_require() {
  emulate -L zsh

  local command_name=$1
  _zsh_require_fzf || return 1
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    print -u2 -r -- "${command_name}: --pick requires an interactive terminal"
    return 1
  fi
}

# Run a --pick backend to completion before any picker opens, so an empty
# result never shows an empty fzf. Usage: _search_pick_collect <ff|ft>
# <pattern> <backend ...>. On success REPLY holds the rows.
# Nothing matched prints "<command>: no matches for '<pattern>'" and returns 1;
# ft can still offer validated rows after a search error (status 2).
# Finish collecting before starting fzf. A forked shell stage exiting after
# fzf takes over the terminal can reset its modes and swallow keys.
_search_pick_collect() {
  emulate -L zsh
  local command_name=$1 pattern=$2 rows
  local -i backend_status
  shift 2

  if [[ $command_name == ft ]]; then
    # Validate file<NUL>line:text before previewing it. Split off just the
    # file and line, leaving tabs in the matching text intact and searchable.
    # Only rg emits unnumbered binary notices. Match the complete diagnostic
    # to avoid dropping similar-looking fragments of malformed paths.
    local notice_filter=''
    if [[ $2 == rg ]]; then
      notice_filter='/^[^\x00]+: (WARNING: stopped searching binary file after match|binary file matches) \(found "\\0" byte around offset [0-9]+\)$/d'
    fi
    "$@" | {
      rows=$(LC_ALL=C command sed -E \
        -e '/^[^\t\x00]+\x00[1-9][0-9]*:/!{' \
        -e "$notice_filter" \
        -e 'Q 65' -e '}' \
        -e 's/\x00([0-9]+):/\t\1\t/')
    }
    # Only the search may fail partially. Never use a failed parser's output.
    local -a stages=( "${pipestatus[@]}" )
    if (( stages[2] == 65 )); then
      print -u2 -r -- 'ft: invalid search result (check for tabs or newlines in filenames)'
      return 1
    fi
    (( stages[2] == 0 )) || return ${stages[2]}
    backend_status=${stages[1]}
  else
    rows=$("$@")
    backend_status=$?
    if (( backend_status == 0 )) && [[ -n $rows ]]; then
      if [[ $rows == *$'\n'* || $rows != *$'\0' ]]; then
        print -u2 -r -- 'ff: invalid search result (check for newlines in filenames)'
        return 1
      fi
      rows=${(pj:\n:)${(ps:\0:)rows}}
    fi
  fi

  if [[ -z $rows ]]; then
    # fd and find exit 0 for no match; rg and grep exit 1.
    if (( backend_status == 0 )) || [[ $command_name == ft && $backend_status -eq 1 ]]; then
      _ui_safe_text_reply "$pattern"
      print -u2 -r -- "${command_name}: no matches for '$REPLY'"
      return 1
    fi
    return $backend_status
  fi
  if [[ $command_name == ft && $backend_status == 2 ]]; then
    print -u2 -r -- 'ft: warning: search incomplete; showing available matches'
  elif (( backend_status != 0 )); then
    return $backend_status
  fi
  REPLY=$rows
}

# Open a picked file in ${VISUAL:-$EDITOR}, jumping to a line for editors with
# known line-jump syntax; with no editor configured, print the choice instead.
_search_pick_open() {
  emulate -L zsh

  local file=$1 line=${2-} editor=${VISUAL:-${EDITOR-}}
  local -a words

  if [[ -z $editor ]]; then
    print -r -- "${file}${line:+:$line}"
    return 0
  fi
  words=( "${(@Q)${(z)editor}}" )
  # ./ keeps a leading dash from being read as an editor option.
  [[ $file == -* ]] && file=./$file
  if [[ -n $line ]]; then
    case ${words[1]:t} in
      vi|vim|nvim|view|nano|emacs|emacsclient|micro)
        words+=("+$line")
        ;;
      code|code-insiders|codium|cursor)
        if [[ $file != *:* ]]; then
          command "${words[@]}" --goto "${file}:${line}"
          return $?
        fi
        ;;
      hx|helix|zed|zeditor|subl|sublime_text)
        if [[ $file != *:* ]]; then
          command "${words[@]}" "${file}:${line}"
          return $?
        fi
        ;;
    esac
  fi
  command "${words[@]}" "$file"
}

# Run a search backend, streaming its output as it arrives, and return 1 when
# it printed nothing (the rg/grep no-match convention). A backend failure keeps
# its own status. The shell reads only the first line; the rest is copied in
# blocks with zsh/system, so no external cat is needed and nothing is buffered
# beyond one block.
_ff_stream() {
  emulate -L zsh

  local first='' chunk=''
  local -i seen=0 backend_status write_failed=0
  local -i have_sysio=0

  zmodload -F zsh/system b:sysread b:syswrite 2>/dev/null && have_sysio=1

  "$@" | {
    if IFS= read -r first || [[ -n $first ]]; then
      seen=1
      print -r -- "$first" 2>/dev/null || write_failed=1
      if (( write_failed )); then
        :
      elif (( have_sysio )); then
        while sysread -s 65536 chunk; do
          syswrite -- "$chunk" 2>/dev/null || { write_failed=1; break; }
        done
      else
        command cat || write_failed=1
      fi
    fi
  }
  backend_status=${pipestatus[1]}
  (( write_failed )) && return 1
  (( backend_status == 0 )) || return $backend_status
  (( seen )) || return 1
  return 0
}

# Find files by name
ff() {
  emulate -L zsh

  local arg pattern='' search_root='.' fd_bin=''
  local -i hidden=1 no_ignore=0 follow=1 options_done=0 pick=0
  local -a operands fd_args

  while (( $# > 0 )); do
    arg=$1
    shift
    if (( ! options_done )); then
      case $arg in
        -h|--help)
          _ff_usage
          return 0
          ;;
        --hidden)
          hidden=1
          continue
          ;;
        --no-hidden)
          hidden=0
          continue
          ;;
        --no-ignore)
          no_ignore=1
          continue
          ;;
        --follow)
          follow=1
          continue
          ;;
        --no-follow)
          follow=0
          continue
          ;;
        --pick)
          pick=1
          continue
          ;;
        --)
          options_done=1
          continue
          ;;
        -*)
          _ui_usage_error ff 'ff [--pick] [--hidden|--no-hidden] [--no-ignore] [--follow|--no-follow] <pattern> [path]' \
            "unknown option: $arg" "$arg" --pick --hidden --no-hidden --no-ignore --follow --no-follow --help
          return 1
          ;;
      esac
    fi
    operands+=("$arg")
  done

  if (( ${#operands[@]} < 1 || ${#operands[@]} > 2 )); then
    print -u2 -r -- 'ff: expected a pattern and optional path'
    _ff_usage >&2
    return 1
  fi
  pattern=${operands[1]}
  (( ${#operands[@]} == 2 )) && search_root=${operands[2]}

  if [ ! -d "$search_root" ]; then
    print -u2 -r -- "ff: '$search_root' is not a directory"
    return 1
  fi
  # Keep results relative to the path as typed; ./ stops find reading a leading
  # dash as an option.
  [[ $search_root == -* ]] && search_root=./$search_root

  if command -v fd >/dev/null 2>&1; then
    fd_bin=fd
  elif command -v fdfind >/dev/null 2>&1; then
    fd_bin=fdfind
  fi

  if (( pick )); then
    _search_pick_require ff || return 1
  fi

  if [[ -n $fd_bin ]]; then
    (( hidden )) && fd_args+=(--hidden)
    (( no_ignore )) && fd_args+=(--no-ignore)
    (( follow )) && fd_args+=(--follow)
    fd_args+=(--glob --ignore-case)
    # --hidden would otherwise walk Git's internals (ZSH-091).
    # The trailing slash limits it to directories, as the find fallback does.
    (( no_ignore )) || fd_args+=(--exclude .git/)
    # fd drops its colour when piped, so ask for it when we own a terminal.
    (( ! pick )) && [[ -t 1 && -z ${NO_COLOR:-} ]] && fd_args+=(--color=always)
    (( pick )) && fd_args+=(--print0)
    fd_args+=(-- "*$pattern*" "$search_root")
    if (( pick )); then
      _ff_pick "$pattern" command "$fd_bin" "${fd_args[@]}"
      return $?
    fi
    _ff_stream command "$fd_bin" "${fd_args[@]}"
  else
    local -a find_args
    local emit=-print
    (( pick )) && emit=-print0
    find_args=()
    (( follow )) && find_args+=(-L)
    find_args+=("$search_root")
    (( no_ignore )) && print -u2 -r -- 'ff: find does not read ignore files; --no-ignore only includes .git directories'
    if (( hidden )) && (( no_ignore )); then
      find_args+=(-iname "*$pattern*" "$emit")
    elif (( hidden )); then
      # Skip Git's internals as the fd path does (ZSH-091), but never the
      # requested root itself.
      find_args+=( \( -name .git -type d ! -path "$search_root" -prune \) -o \( -iname "*$pattern*" "$emit" \) )
    else
      # The fallback has no hidden-file switch, so explicitly prune hidden
      # directories and exclude hidden files while retaining the requested root.
      find_args+=( \( -name '.*' ! -path "$search_root" -prune \) -o \( ! -name '.*' -iname "*$pattern*" "$emit" \) )
    fi
    if (( pick )); then
      _ff_pick "$pattern" command find "${find_args[@]}"
      return $?
    fi
    _ff_stream command find "${find_args[@]}"
  fi
}

# ff --pick: choose one match in fzf and open it. Escape opens nothing.
_ff_pick() {
  emulate -L zsh

  local pattern=$1 preview selected rows
  local -i rc
  local -a fzf_args context_args preview_args
  shift

  _search_pick_collect ff "$pattern" "$@" || return $?
  rows=$REPLY

  _fzf_file_preview_command
  preview=$REPLY
  _fzf_picker_context_args Files 'Type to filter matches' 'Enter open  Ctrl-P preview  Ctrl-/ wrap  Esc close'
  context_args=( "${reply[@]}" )
  _fzf_picker_preview_args File
  preview_args=( "${reply[@]}" )
  fzf_args=(
    "${context_args[@]}"
    "${preview_args[@]}"
    --scheme=path
    --no-multi
    "--preview=$preview"
  )

  selected=$(command fzf "${fzf_args[@]}" <<< "$rows")
  rc=$?
  case $rc in
    0) ;;
    1|130) return 0 ;;
    *) return $rc ;;
  esac
  [[ -n $selected ]] || return 0
  [[ $selected != *$'\n'* ]] || { print -u2 -r -- 'ff: invalid picker selection'; return 1; }
  _search_pick_open "$selected"
}

# Print the content-search options without depending on a backend.
_ft_usage() {
  print 'Usage: ft [--pick] [--hidden] [--no-ignore] [--follow] [--fixed-strings] [--ignore-case] [--word-regexp] <pattern> [path]'
  print 'Search text in files with rg. If rg is not installed, ft uses grep.'
  print ''
  print 'Options:'
  print '  --hidden             Include hidden files'
  print '  --no-ignore          Include files that ignore files exclude'
  print '  --follow             Follow symlinks'
  print '  -F, --fixed-strings  Use the pattern as literal text, not as an expression'
  print '  -i, --ignore-case    Ignore letter case'
  print '  -w, --word-regexp    Find whole words only'
  print '  --pick               Select a match in a picker and open the file at that line'
  print -r -- '                       in $VISUAL or $EDITOR'
  print '  -h, --help           Show this help text'
  print '  --                   End the options. Then a pattern can start with -'
  print ''
  print 'If ft cannot search a path, --pick shows a warning and the available matches.'
  print 'grep always includes hidden and ignored files.'
}

# Find text in files (uses ripgrep if available, falls back to grep)
ft() {
  emulate -L zsh

  local arg pattern='' search_root='.'
  local -i hidden=0 no_ignore=0 follow=0 fixed_strings=0 ignore_case=0 word_regexp=0 options_done=0 pick=0
  local -a operands search_args

  while (( $# > 0 )); do
    arg=$1
    shift
    if (( ! options_done )); then
      case $arg in
        -h|--help)
          _ft_usage
          return 0
          ;;
        --hidden)
          hidden=1
          continue
          ;;
        --no-ignore)
          no_ignore=1
          continue
          ;;
        --follow)
          follow=1
          continue
          ;;
        --fixed-strings|-F)
          fixed_strings=1
          continue
          ;;
        --ignore-case|-i)
          ignore_case=1
          continue
          ;;
        --word-regexp|-w)
          word_regexp=1
          continue
          ;;
        --pick)
          pick=1
          continue
          ;;
        --)
          options_done=1
          continue
          ;;
        -*)
          _ui_usage_error ft 'ft [--pick] [--hidden] [--no-ignore] [--follow] [--fixed-strings] [--ignore-case] [--word-regexp] <pattern> [path]' \
            "unknown option: $arg" "$arg" --pick --hidden --no-ignore --follow --fixed-strings --ignore-case --word-regexp --help
          return 1
          ;;
      esac
    fi
    operands+=("$arg")
  done

  if (( ${#operands[@]} < 1 || ${#operands[@]} > 2 )); then
    print -u2 -r -- 'ft: expected a pattern and optional path'
    _ft_usage >&2
    return 1
  fi
  pattern=${operands[1]}
  (( ${#operands[@]} == 2 )) && search_root=${operands[2]}

  if (( pick )); then
    _search_pick_require ft || return 1
  fi

  if command -v rg >/dev/null 2>&1; then
    (( hidden )) && search_args+=(--hidden)
    (( no_ignore )) && search_args+=(--no-ignore)
    (( follow )) && search_args+=(--follow)
    (( fixed_strings )) && search_args+=(--fixed-strings)
    (( ignore_case )) && search_args+=(--ignore-case)
    (( word_regexp )) && search_args+=(--word-regexp)
    if (( pick )); then
      # --null ends the file name with NUL, so ":" in names cannot confuse the parse.
      search_args+=(--null --line-number --with-filename --no-heading --color=never -- "$pattern" "$search_root")
      _ft_pick "$pattern" command rg "${search_args[@]}"
      return $?
    fi
    search_args+=(--color=auto -- "$pattern" "$search_root")
    command rg "${search_args[@]}"
  else
    (( hidden )) && print -u2 -r -- 'ft: grep always includes hidden files; --hidden has no effect'
    (( no_ignore )) && print -u2 -r -- 'ft: grep does not read ignore files; --no-ignore has no effect'
    if (( follow )); then
      search_args=(-RnI)
    else
      search_args=(-rnI)
    fi
    # Extended regex keeps alternation and repetition closer to rg's syntax.
    if (( fixed_strings )); then
      search_args+=(-F)
    else
      search_args+=(-E)
    fi
    (( ignore_case )) && search_args+=(-i)
    (( word_regexp )) && search_args+=(-w)
    if (( pick )); then
      search_args+=(-HZ --color=never -- "$pattern" "$search_root")
      _ft_pick "$pattern" command grep "${search_args[@]}"
      return $?
    fi
    search_args+=(--color=auto -- "$pattern" "$search_root")
    command grep "${search_args[@]}"
  fi
}

# ft --pick: show the entire line while returning only the file and line number.
_ft_pick() {
  emulate -L zsh

  local pattern=$1 preview selected file line rows color=always
  local -i rc
  local -a fzf_args context_args preview_args
  shift

  _search_pick_collect ft "$pattern" "$@" || return $?
  rows=$REPLY

  [[ -n ${NO_COLOR:-} ]] && color=never
  # {s1} preserves whitespace in the filename. {2} contains only the line
  # number, so even long matches stay out of the preview shell's arguments.
  preview='l={2}; s=$(( l > 6 ? l - 5 : 1 )); e=$(( l + 25 )); if command -v bat >/dev/null 2>&1; then bat --style=numbers --color='$color' --highlight-line "$l" --line-range="$s:$e" -- {s1}; elif command -v batcat >/dev/null 2>&1; then batcat --style=numbers --color='$color' --highlight-line "$l" --line-range="$s:$e" -- {s1}; else sed -n "${s},${e}p;${e}q" -- {s1}; fi'
  _fzf_picker_context_args Matches 'Type to filter matches' 'Enter open at line  Ctrl-P preview  Ctrl-/ wrap  Esc close'
  context_args=( "${reply[@]}" )
  _fzf_picker_preview_args Context
  preview_args=( "${reply[@]}" )
  fzf_args=(
    "${context_args[@]}"
    "${preview_args[@]}"
    --delimiter=$'\t'
    --tabstop=2
    --accept-nth=1,2
    --no-multi
    "--preview=$preview"
  )

  selected=$(command fzf "${fzf_args[@]}" <<< "$rows")
  rc=$?
  case $rc in
    0) ;;
    1|130) return 0 ;;
    *) return $rc ;;
  esac
  [[ -n $selected ]] || return 0
  file=${selected%%$'\t'*}
  line=${selected#*$'\t'}
  if [[ -z $file || $file == "$selected" || $file == *$'\n'* || $line != <1-> ]]; then
    print -u2 -r -- 'ft: invalid picker selection'
    return 1
  fi
  _search_pick_open "$file" "$line"
}

# Preview file (uses bat if available)
peek() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: peek <file>'
      print 'Show the first 200 lines of a file with bat or batcat.'
      print 'If these tools are not installed, peek uses sed.'
      return 0
      ;;
  esac

  if (( $# != 1 )); then
    print -u2 -r -- 'peek: expected exactly one file'
    print -u2 -r -- 'Usage: peek <file>'
    return 1
  fi

  local rc
  if command -v bat >/dev/null 2>&1; then
    bat --style=numbers --paging=never --line-range=:200 -- "$1"
  elif command -v batcat >/dev/null 2>&1; then
    batcat --style=numbers --paging=never --line-range=:200 -- "$1"
  else
    command sed -n '1,200p;200Q' -- "$1"
  fi
  rc=$?
  # Stops reading at line 201, so a huge file costs no more than a short one.
  if (( rc == 0 )) && [[ -f $1 && -n $(command sed -n '201{s/^/x/p;q}' -- "$1" 2>/dev/null) ]]; then
    if (( $+aliases[bcat] || $+functions[bcat] )); then
      print -u2 -r -- 'peek: showing the first 200 lines; use cat or bcat for the whole file'
    else
      print -u2 -r -- 'peek: showing the first 200 lines; use cat for the whole file'
    fi
  fi
  return $rc
}

# Collect disk records before choosing a renderer. The caller owns local
# records (array), scan_result (association), and signal_status. Partial scans
# are successful collections with an explicit nonzero result status; setup
# failures/signals return early. Neither rich nor plain rendering runs here.
# bigfiles also sets scan_limit: regular du records are then counted and sorted
# outside the shell, scan_result gains count and total_kib, and records holds
# only the rows that limit can show, plus any that tie with the last one.
_zsh_scan_collect() {
  emulate -L zsh
  setopt localtraps
  local mode=$1 target=$2 entry_path kib path_list_file='' raw_output_file='' error_file='' first_error=''
  local chunk carry='' record tab=$'\t'
  local -a parts irregular
  local rank_summary
  local -a rank_fields
  integer du_status=0 find_status=0 result_status=0 ranked=0
  shift 2
  trap 'signal_status=130; return 130' INT
  trap 'signal_status=143; return 143' TERM
  trap 'signal_status=129; return 129' HUP
  records=()
  scan_result=( state complete status 0 du_status 0 find_status 0 diagnostic '' )
  {
    path_list_file=$(command mktemp "${TMPDIR:-/tmp}/${mode}.paths.XXXXXX") || return 1
    raw_output_file=$(command mktemp "${TMPDIR:-/tmp}/${mode}.raw.XXXXXX") || return 1
    error_file=$(command mktemp "${TMPDIR:-/tmp}/${mode}.errors.XXXXXX") || return 1
    if [[ $mode == dusage ]]; then
      for entry_path in "$@"; do
        print -rn -- "$entry_path"$'\0'
      done >"$path_list_file"
      command du -sk --null --files0-from="$path_list_file" 2>>"$error_file" >"$raw_output_file"
      du_status=$?
    else
      command find "$target" -type f -print0 2>>"$error_file" >"$path_list_file"
      find_status=$?
      if [[ -s $path_list_file ]]; then
        command du -k --null --files0-from="$path_list_file" 2>>"$error_file" >"$raw_output_file"
        du_status=$?
      fi
    fi
    if [[ -s $error_file ]]; then
      IFS= read -r first_error <"$error_file"
      scan_result[first_error]=$first_error
      scan_result[error_count]=${$(command wc -l <"$error_file")//[^0-9]/}
    fi
    # Odd tabs, a missing size, or a missing final NUL keep the in-shell path
    # below, whose read rules define those records.
    if [[ $mode == bigfiles ]] && (( ${+scan_limit} )) && [[ -s $raw_output_file ]] &&
        zmodload -F zsh/system b:sysread 2>/dev/null &&
        [[ $(command tail -c 1 -- "$raw_output_file" | LC_ALL=C command tr -d '\0' | command wc -c) == 0 ]]; then
      LC_ALL=C command grep -qazE "^\$|^[^0-9]|^[0-9]+(\$|[^0-9${tab}])|${tab}${tab}|${tab}\$" -- "$raw_output_file"
      if (( $? == 1 )); then
        rank_summary=$(LC_ALL=C command cut -z -f1 -- "$raw_output_file" | command tr '\0' '\n' |
          command awk '{ total += $1 } END { printf "%d %.0f", NR, total }')
        rank_fields=( ${=rank_summary} )
        if [[ ${rank_fields[1]-} == <-> && ${rank_fields[2]-} == <-> ]] &&
            LC_ALL=C command sort -z -t "$tab" -k1,1nr -o "$raw_output_file" -- "$raw_output_file"; then
          ranked=1
          scan_result[count]=${rank_fields[1]}
          scan_result[total_kib]=${rank_fields[2]}
          (( scan_limit > 0 )) || : >| "$raw_output_file"
        fi
      fi
    fi
    if zmodload -F zsh/system b:sysread 2>/dev/null; then
      # Bounded chunks replace read's one-syscall-per-byte input. Split
      # complete NUL records and keep IFS=$'\t' read semantics: trim
      # surrounding/repeated separator tabs, and ignore an unterminated tail.
      while builtin sysread -s 65536 chunk; do
        chunk=$carry$chunk
        parts=( "${(@ps:\0:)chunk}" )
        carry=${parts[-1]}
        parts[-1]=()
        (( ${#parts} )) || continue
        irregular=( "${(@M)parts:#${tab}*}" "${(@M)parts:#*${tab}}" "${(@M)parts:#*${tab}${tab}*}" "${(@M)parts:#<->}" )
        if (( ${#irregular} == 0 )); then
          records+=( "${(@M)parts:#<->${tab}*}" )
          # Sorted input: stop once past the last size the limit can show.
          if (( ranked && ${#records} >= scan_limit )) &&
              (( ${records[-1]%%${tab}*} < ${records[scan_limit]%%${tab}*} )); then
            break
          fi
          continue
        fi
        for record in "${parts[@]}"; do
          while [[ $record == ${tab}* ]]; do record=${record#$tab}; done
          kib=${record%%${tab}*}
          [[ $kib == <-> ]] || continue
          entry_path=''
          if [[ $record == *${tab}* ]]; then
            entry_path=${record#*$tab}
            while [[ $entry_path == ${tab}* ]]; do entry_path=${entry_path#$tab}; done
            while [[ $entry_path == *${tab} ]]; do entry_path=${entry_path%$tab}; done
          fi
          records+=("${kib}"$'\t'"${entry_path}")
        done
      done <"$raw_output_file"
    else
      while IFS=$'\t' read -r -d '' kib entry_path; do
        [[ $kib == <-> ]] || continue
        records+=("${kib}"$'\t'"${entry_path}")
      done <"$raw_output_file"
    fi
  } always {
    command rm -f -- "$path_list_file" "$raw_output_file" "$error_file"
  }
  scan_result[du_status]=$du_status
  scan_result[find_status]=$find_status
  if (( find_status )); then
    result_status=$find_status
    scan_result[diagnostic]="find exit $find_status"
  fi
  if (( du_status )); then
    result_status=$du_status
    [[ -n ${scan_result[diagnostic]} ]] && scan_result[diagnostic]+=', '
    scan_result[diagnostic]+="du exit $du_status"
  fi
  scan_result[status]=$result_status
  (( result_status )) && scan_result[state]=partial
  return 0
}

# Names what a partial scan skipped, from the caller's scan_result. Tool messages
# can hold file names, so they are sanitized before they reach the terminal.
_zsh_scan_errors_reply() {
  emulate -L zsh

  [[ -n ${scan_result[first_error]-} ]] || return 1
  _ui_safe_text_reply "${scan_result[first_error]}"
  REPLY="${scan_result[error_count]} error(s); first: $REPLY"
}

_zsh_scan_print_errors() {
  emulate -L zsh

  local REPLY
  _zsh_scan_errors_reply || return 0
  print -u2 -r -- "${1:+$1: }scan errors: $REPLY"
}

# Disk usage summary for current directory
dusage() {
  emulate -L zsh
  setopt localtraps

  case ${1:-} in
    -h|--help)
      print 'Usage: dusage [path] [count]'
      print 'Show the size of each entry in a directory, the largest entry first.'
      print 'The default path is the current directory. The default count is 20.'
      print 'If du reports an error, dusage shows the available rows.'
      return 0
      ;;
  esac
  if (( $# > 2 )); then
    print -u2 -r -- 'dusage: too many arguments'
    print -u2 -r -- 'Usage: dusage [path] [count]'
    return 1
  fi

  local target=${1:-.}
  local limit=${2:-20}
  local line kib entry_path label shown visible_count more total_kib=0 bar_width name_width width size_width percent_width REPLY
  local size_text percent_text header_meta footer_text display_target
  local scan_status=0 signal_status=0 incomplete_detail=''
  local -a entries records lines

  # Signal traps escape every nested renderer loop, then return the recorded status.
  while true; do
  trap 'signal_status=130; break 1000' INT
  trap 'signal_status=143; break 1000' TERM
  trap 'signal_status=129; break 1000' HUP

  display_target=$(_ui_safe_text "$target")

  if [ ! -d "$target" ]; then
    print -u2 -r -- "dusage: '$display_target' is not a directory"
    return 1
  fi

  case $limit in
    ''|*[!0-9]*)
      print -u2 -r -- "dusage: count must be a whole number: $limit"
      print -u2 -r -- 'Usage: dusage [path] [count]'
      return 1
      ;;
  esac

  entries=( "$target"/*(DN) )
  if (( ${#entries[@]} == 0 )); then
    echo "No entries found in '$display_target'"
    return 0
  fi

  local -A scan_result
  _zsh_scan_collect dusage "$target" "${entries[@]}" || return $?
  scan_status=${scan_result[status]}
  incomplete_detail=${scan_result[diagnostic]}

  if (( ${#records[@]} == 0 )); then
    if (( scan_status != 0 )); then
      print -u2 -r -- "dusage: incomplete scan in '$display_target' (du exit $scan_status); the results are not complete"
      _zsh_scan_print_errors dusage
      return $scan_status
    fi
    echo "No entries found in '$display_target'"
    return 0
  fi

  lines=( "${(@On)records}" )

  if _ui_plain_mode; then
    shown=$limit
    (( shown > ${#lines[@]} )) && shown=${#lines[@]}

    integer plain_idx
    for (( plain_idx = 1; plain_idx <= shown; plain_idx++ )); do
      line=${lines[$plain_idx]}
      kib=${line%%$'\t'*}
      entry_path=${line#*$'\t'}
      _ui_human_kib_reply "$kib"; size_text=$REPLY
      _ui_safe_text_reply "$entry_path"
      printf '%-8s %s\n' "$size_text" "$REPLY"
    done
    if (( scan_status != 0 )); then
      print -u2 -r -- "dusage: incomplete scan in '$display_target' (du exit $scan_status); the results are not complete"
      _zsh_scan_print_errors dusage
      return $scan_status
    fi
    return 0
  fi

  for line in "${lines[@]}"; do
    kib=${line%%$'\t'*}
    case $kib in
      ''|*[!0-9]*) continue ;;
    esac
    total_kib=$(( total_kib + kib ))
  done

  shown=$limit
  (( shown > ${#lines[@]} )) && shown=${#lines[@]}
  more=$(( ${#lines[@]} - shown ))
  visible_count=$shown
  _ui_term_width_reply
  width=$REPLY
  size_width=9
  bar_width=16
  percent_width=5
  (( width < 80 )) && bar_width=10

  name_width=$(( width - size_width - percent_width - bar_width - 8 ))
  (( name_width < 10 )) && name_width=10

  header_meta=$display_target
  footer_text="showing ${visible_count}/${#lines[@]} entries"
  if (( scan_status != 0 )); then
    footer_text+=" (incomplete scan)"
  fi
  _ui_title_line 'Disk Usage' "$header_meta" accent '󰋊' '*'
  _ui_panel_kv 'Entries' "${#lines[@]}" muted text
  _ui_panel_kv 'Total' "$(_ui_human_kib "$total_kib")" muted text
  if (( scan_status != 0 )); then
    _ui_panel_kv 'Warning' "Incomplete scan ($incomplete_detail); the results are not complete" warning text
    # Not truncated: the middle of the path is usually what explains the error.
    _zsh_scan_errors_reply && _ui_panel_kv 'Scan errors' "$REPLY" warning text
  fi
  _ui_section_break

  integer idx
  for (( idx = 1; idx <= visible_count; idx++ )); do
    line=${lines[$idx]}
    kib=${line%%$'\t'*}
    entry_path=${line#*$'\t'}
    _ui_human_kib_reply "$kib"
    size_text=$REPLY
    percent_text=''

    if (( total_kib > 0 && percent_width > 0 )); then
      percent_text="$(( kib * 100 / total_kib ))%"
      # The bar shows at least one cell for any non-zero entry (ZSH-097).
      [[ $percent_text == 0% ]] && (( kib > 0 )) && percent_text='<1%'
    fi

    label=${entry_path##*/}
    [ -n "$label" ] || label=$entry_path
    _ui_safe_text_reply "$label"
    _ui_safe_truncate_marker_reply '...' "$name_width" "$REPLY"
    label=$REPLY

    _ui_panel_prefix
    # Not captured: a command substitution sees a pipe and picks the ASCII glyph.
    _ui_usage_entry_icon "$entry_path"
    print -nr -- ' '
    _ui_color text
    _ui_pad left "$name_width" "$label"
    _ui_reset
    print -nr -- ' '
    _ui_color muted
    _ui_pad right "$size_width" "$size_text"
    _ui_reset
    (( percent_width > 0 )) && printf ' %*s' "$percent_width" "$percent_text"
    print -nr -- ' '
    _ui_bar "$bar_width" "$kib" "$total_kib" info
    print ''
  done

  if (( more > 0 )); then
    _ui_panel_kv 'More' "+${more} not shown" muted muted
  fi

  _ui_section_break
  print -nr -- '  '
  _ui_color muted
  print -r -- "$footer_text"
  _ui_reset
  if (( scan_status != 0 )); then
    print -u2 -r -- "dusage: incomplete scan in '$display_target' ($incomplete_detail); the results are not complete"
  fi
  break
  done

  (( signal_status == 0 )) || return $signal_status
  (( scan_status == 0 )) || return $scan_status
}

# Largest files in current directory tree
bigfiles() {
  emulate -L zsh
  setopt localtraps

  case ${1:-} in
    -h|--help)
      print 'Usage: bigfiles [path] [count]'
      print 'Show the largest files in a directory and its subdirectories.'
      print 'The default path is the current directory. The default count is 20.'
      print 'If find or du reports an error, bigfiles shows the available rows.'
      return 0
      ;;
  esac
  if (( $# > 2 )); then
    print -u2 -r -- 'bigfiles: too many arguments'
    print -u2 -r -- 'Usage: bigfiles [path] [count]'
    return 1
  fi

  local target=${1:-.}
  local limit=${2:-20}
  local line kib file_path label shown more total_kib=0 bar_width path_width footer_text width size_width REPLY
  local signal_status=0 display_target incomplete_status=0 typed_target relative
  local line_count=0 incomplete_detail='' max_kib=0
  local -a records lines

  # Signal traps escape every nested renderer loop, then return the recorded status.
  while true; do
  trap 'signal_status=130; break 1000' INT
  trap 'signal_status=143; break 1000' TERM
  trap 'signal_status=129; break 1000' HUP

  display_target=$(_ui_safe_text "$target")

  if [ ! -e "$target" ]; then
    print -u2 -r -- "bigfiles: '$display_target' does not exist"
    return 1
  fi
  # The scan uses the canonical path, which also keeps a leading dash away
  # from find; rich rows display paths relative to the target as typed.
  typed_target=$target
  target=${target:A}

  case $limit in
    ''|*[!0-9]*)
      print -u2 -r -- "bigfiles: count must be a whole number: $limit"
      print -u2 -r -- 'Usage: bigfiles [path] [count]'
      return 1
      ;;
  esac

  local -A scan_result
  local scan_limit=$limit
  _zsh_scan_collect bigfiles "$target" || return $?

  incomplete_detail=${scan_result[diagnostic]}
  incomplete_status=${scan_result[status]}

  if (( ${#records[@]} == 0 && ${scan_result[count]:-0} == 0 )); then
    if (( incomplete_status != 0 )); then
      print -u2 -r -- "bigfiles: incomplete scan in '$display_target' ($incomplete_detail); the results are not complete"
      _zsh_scan_print_errors bigfiles
      return $incomplete_status
    fi

    if _ui_plain_mode; then
      return 0
    fi

    _ui_title_line 'Big Files' "$display_target" accent '󰉋' '*'
    _ui_panel_kv 'Status' 'There are no files below this path' muted text
    _ui_section_break
    print -nr -- '  '
    _ui_color muted
    print -r -- 'Nothing to display'
    _ui_reset
    return 0
  fi

  lines=( "${(@On)records}" )
  line_count=${scan_result[count]:-${#lines[@]}}

  if _ui_plain_mode; then
    shown=$limit
    (( shown > line_count )) && shown=$line_count

    local size_text
    integer plain_idx
    for (( plain_idx = 1; plain_idx <= shown; plain_idx++ )); do
      line=${lines[$plain_idx]}
      kib=${line%%$'\t'*}
      file_path=${line#*$'\t'}
      _ui_human_kib_reply "$kib"; size_text=$REPLY
      _ui_safe_text_reply "$file_path"
      printf '%-8s %s\n' "$size_text" "$REPLY"
    done
    if (( incomplete_status != 0 )); then
      print -u2 -r -- "bigfiles: incomplete scan in '$display_target' ($incomplete_detail); the results are not complete"
      _zsh_scan_print_errors bigfiles
      return $incomplete_status
    fi
    return 0
  fi

  if [[ -n ${scan_result[total_kib]-} ]]; then
    total_kib=${scan_result[total_kib]}
  else
    for line in "${lines[@]}"; do
      kib=${line%%$'\t'*}
      total_kib=$(( total_kib + kib ))
    done
  fi

  shown=$limit
  (( shown > line_count )) && shown=$line_count
  more=$(( line_count - shown ))

  _ui_term_width_reply
  width=$REPLY
  size_width=9
  bar_width=16
  (( width < 80 )) && bar_width=10

  path_width=$(( width - size_width - bar_width - 7 ))
  (( path_width < 10 )) && path_width=10

  # Bars compare the listed files with the largest one; scaled to the scan
  # total they would all show the same single cell (ZSH-097).
  max_kib=${lines[1]%%$'\t'*}

  _ui_title_line 'Big Files' "$display_target" accent '󰉋' '*'
  _ui_panel_kv 'Files found' "$line_count" muted text
  _ui_panel_kv 'Total' "$(_ui_human_kib "$total_kib")" muted text
  _ui_panel_kv 'Bars' 'relative to the largest file' muted muted
  if (( incomplete_status != 0 )); then
    _ui_panel_kv 'Warning' "Incomplete scan ($incomplete_detail); the results are not complete" warning text
    # Not truncated: the middle of the path is usually what explains the error.
    _zsh_scan_errors_reply && _ui_panel_kv 'Scan errors' "$REPLY" warning text
  fi
  _ui_section_break

  local size_text
  integer idx
  for (( idx = 1; idx <= shown; idx++ )); do
    line=${lines[$idx]}
    kib=${line%%$'\t'*}
    file_path=${line#*$'\t'}

    if (( width < 80 )); then
      label=${file_path##*/}
    else
      label=$file_path
      relative=''
      if [[ $file_path == "$target" ]]; then
        label=$typed_target
      elif [[ $target == / ]]; then
        relative=${file_path#/}
      elif [[ $file_path == "$target/"* ]]; then
        relative=${file_path#"$target/"}
      fi
      if [[ -n $relative ]]; then
        case $typed_target in
          .|./) label=$relative ;;
          *) label="${typed_target%/}/$relative" ;;
        esac
      fi
    fi

    _ui_safe_text_reply "$label"
    _ui_safe_truncate_marker_reply '...' "$path_width" "$REPLY"
    label=$REPLY
    _ui_human_kib_reply "$kib"
    size_text=$REPLY

    _ui_panel_prefix
    # Not captured: a command substitution sees a pipe and picks the ASCII glyph.
    _ui_usage_entry_icon "$file_path"
    print -nr -- ' '
    _ui_color text
    _ui_pad left "$path_width" "$label"
    _ui_reset
    print -nr -- ' '
    _ui_color muted
    _ui_pad right "$size_width" "$size_text"
    _ui_reset
    print -nr -- ' '
    _ui_bar "$bar_width" "$kib" "$max_kib" accent
    print ''
  done

  if (( more > 0 )); then
    _ui_panel_kv 'More' "+${more} not shown" muted muted
  fi

  footer_text="showing ${shown}/${line_count} files"
  if (( incomplete_status != 0 )); then
    footer_text+=" (incomplete scan)"
  fi
  _ui_section_break
  print -nr -- '  '
  _ui_color muted
  print -r -- "$footer_text"
  _ui_reset
  if (( incomplete_status != 0 )); then
    print -u2 -r -- "bigfiles: incomplete scan in '$display_target' ($incomplete_detail); the results are not complete"
  fi
  break
  done

  (( signal_status == 0 )) || return $signal_status
  (( incomplete_status == 0 )) || return $incomplete_status
}

# Read data only: configuration never runs as shell code. The caller owns workspaces.
_zwork_load() {
  emulate -L zsh
  setopt extendedglob
  local file line name destination rest
  local -i line_number
  local -A loaded
  for file in "$HOME/.config/zsh/workspaces.conf" "$HOME/.config/zsh/workspaces.local.conf"; do
    [[ -e $file || -L $file ]] || continue
    if [[ ! -f $file || ! -r $file ]]; then
      print -u2 -r -- "zwork: cannot read configuration: $file"
      return 1
    fi
    line_number=0
    while IFS= read -r line || [[ -n $line ]]; do
      (( ++line_number ))
      rest=${line##[[:space:]]#}
      [[ -z $rest || $rest == \#* ]] && continue
      name=${rest%%[[:space:]]*}
      destination=${rest#"$name"}
      destination=${destination##[[:space:]]#}
      if [[ $name != [a-zA-Z0-9][a-zA-Z0-9._-]# || -z $destination || $destination == *[[:cntrl:]]* ]]; then
        print -u2 -r -- "zwork: invalid workspace at $file:$line_number"
        return 1
      fi
      [[ $destination == /* ]] || destination="$HOME/$destination"
      loaded[$name]=$destination
      if [[ $file == *.local.conf ]]; then local_names[$name]=1; fi
    done < "$file" || return 1
  done
  workspaces=( "${(@kv)loaded}" )
}

# Called inside zwork's local option scope so navigation matches ordinary cd.
_zwork_enter() {
  if [[ ! -d $2 ]]; then
    print -u2 -r -- "zwork: $1: directory missing: $2"
    return 1
  fi
  builtin cd -- "$2"
}

zwork() {
  emulate -L zsh
  setopt auto_pushd pushd_ignore_dups pushd_silent
  setopt extendedglob
  local action=${1:-list} name destination REPLY
  local -a reply
  local -A workspaces local_names
  case $action in
    -h|--help)
      (( $# == 1 )) || return 2
      print -r -- 'Usage: zwork [list] | --pick [query ...] | go NAME | path NAME | run NAME COMMAND [ARG...] | save NAME | check | --help'
      print -r -- 'Give a name to a directory, then use the name from any directory.'
      print -r -- ''
      print -r -- 'Commands:'
      print -r -- '  list                          Show the workspaces and their paths (default)'
      print -r -- '  --pick [query ...]            Select a workspace in a picker and go to it'
      print -r -- '  go NAME                       Go to a workspace'
      print -r -- '  path NAME                     Print the path of a workspace'
      print -r -- '  run NAME COMMAND [ARG...]     Run a command in a workspace and stay here'
      print -r -- '  save NAME                     Save the current directory as a workspace'
      print -r -- '  check                         Find workspaces with a missing directory'
      print -r -- '  -h, --help                    Show this help text'
      print -r -- ''
      print -r -- 'Files in ~/.config/zsh:'
      print -r -- '  workspaces.conf               The shared names'
      print -r -- '  workspaces.local.conf         The names for this machine. These have priority'
      return 0 ;;
    --pick) ;;
    list|check) (( $# <= 1 )) || { print -u2 -- 'zwork: unexpected arguments'; return 2; } ;;
    go|path|save) (( $# == 2 )) || { print -u2 -- "zwork: $action requires NAME"; return 2; } ;;
    run) (( $# >= 3 )) || { print -u2 -- 'zwork: run requires NAME COMMAND [ARG...]'; return 2; } ;;
    *)
      _ui_safe_text_reply "$action"
      print -u2 -r -- "zwork: unknown action: $REPLY"
      if (( $+functions[_ui_close_matches] )) && _ui_close_matches "$action" list --pick go path run save check --help; then
        print -u2 -r -- "Did you mean: zwork $reply[1]?"
      fi
      print -u2 -r -- "Run 'zwork --help' for usage."
      return 2 ;;
  esac
  _zwork_load || return
  local -i rich=0
  if [[ $action == (list|check) ]] && (( $+functions[_ui_is_rich_terminal] )) && _ui_is_rich_terminal; then
    rich=1
    if (( ! $#workspaces )); then
      print -r -- 'zwork: use zwork save NAME to add a workspace'
      return 0
    fi
  fi
  case $action in
    save)
      name=$2
      local file="$HOME/.config/zsh/workspaces.local.conf"
      if [[ $name != [a-zA-Z0-9][a-zA-Z0-9._-]# || $PWD != /* || $PWD == *[[:cntrl:]]* ]]; then
        print -u2 -- 'zwork: invalid workspace name or current directory'
        return 1
      fi
      if [[ -L $file ]]; then
        print -u2 -- 'zwork: workspaces.local.conf is a symlink; zwork does not write to it'
        return 1
      fi
      if (( ${+local_names[$name]} )); then
        print -u2 -r -- "zwork: $name is already a local name; edit $file to change it"
        return 1
      fi
      # Separate the new record even when the existing file lacks a final newline.
      ( umask 077; print -r -- $'\n'"$name $PWD" >> "$file" ) || return 1
      print -r -- "Saved $name. To go to it, run zwork go $name." ;;
    list|--pick)
      local -a rows
      local selected marker query label
      local -i name_width=0 width=0 rc
      if [[ $action == list ]]; then
        # Plain listings stay machine-readable and never stat workspace paths.
        if (( ! rich )); then
          for name in ${(ok)workspaces}; do
            print -r -- "$name"$'\t'"${workspaces[$name]}"
          done
          return 0
        fi
        _ui_term_width_reply
        width=$REPLY
      else
        (( $#workspaces )) || { print -u2 -- 'zwork: use zwork save NAME to add a workspace'; return 1; }
        _search_pick_require zwork || return 1
      fi
      # Workspace names are ASCII words. Keep the full path searchable in fzf.
      for name in ${(k)workspaces}; do
        (( ${#name} > name_width )) && name_width=${#name}
      done
      (( width && name_width > width / 3 )) && name_width=$(( width / 3 ))
      for name in ${(ok)workspaces}; do
        destination=${workspaces[$name]}
        marker=''
        [[ -d $destination ]] || marker='[missing] '
        if [[ $action == list ]]; then
          _ui_pad_reply left "$name_width" "$name"
          label=$REPLY
          _ui_safe_truncate_reply "$(( width - name_width - 2 - ${#marker} ))" "$destination"
          print -r -- "$label  $marker$REPLY"
        else
          printf -v REPLY '%-*s  %s%s' "$name_width" "$name" "$marker" "$destination"
          rows+=( "$REPLY" )
        fi
      done
      [[ $action == list ]] && return 0
      _fzf_picker_context_args Workspaces 'Filter names or paths' 'Enter cd  Esc close' || return 1
      shift
      query="${(j: :)@}"
      [[ -n $query ]] && reply+=( "--query=$query" )
      selected=$(command fzf "${reply[@]}" --no-multi --scheme=path <<< "${(F)rows}") || {
        rc=$?
        case $rc in 1|130) return 0 ;; *) return $rc ;; esac
      }
      if (( ! ${rows[(Ie)$selected]} )); then
        print -u2 -r -- 'zwork: invalid picker selection'
        return 1
      fi
      name=${selected%% *}
      [[ -n $name && -n ${workspaces[$name]-} ]] || return 1
      destination=${workspaces[$name]}
      _zwork_enter "$name" "$destination" ;;
    check)
      local -i missing=0
      for name in ${(ok)workspaces}; do
        if [[ ! -d ${workspaces[$name]} ]]; then
          print -u2 -r -- "zwork: $name: directory missing: ${workspaces[$name]}"
          (( ++missing ))
        fi
      done
      (( rich )) && print -r -- "zwork: $(( $#workspaces - missing ))/$#workspaces directories available"
      (( missing == 0 )) ;;
    *)
      name=$2
      if (( ! ${+workspaces[$name]} )); then
        _ui_safe_text_reply "$name"
        print -u2 -r -- "zwork: unknown workspace: $REPLY"
        if (( $+functions[_ui_close_matches] )) && _ui_close_matches "$name" ${(ok)workspaces}; then
          print -u2 -r -- "Did you mean: $reply[1]?"
        else
          print -u2 -r -- "Run 'zwork list' to see workspace names."
        fi
        return 1
      fi
      destination=${workspaces[$name]}
      case $action in
        path) print -r -- "$destination" ;;
        go) _zwork_enter "$name" "$destination" ;;
        run) ( _zwork_enter "$name" "$destination" || exit; shift 2; "$@" ) ;;
      esac ;;
  esac
}
