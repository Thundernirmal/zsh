# Trusted lazy git implementations; loaded by functions-catalogue.zsh.

# Jump to the root of the current git repository
croot() {
  emulate -L zsh
  setopt auto_pushd pushd_ignore_dups pushd_silent

  case ${1:-} in
    -h|--help)
      print 'Usage: croot'
      print 'Go to the root directory of the current Git repository.'
      return 0
      ;;
  esac
  if (( $# > 0 )); then
    print -u2 -r -- "croot: unexpected argument: $1"
    print -u2 -r -- 'Usage: croot'
    return 1
  fi

  local root

  root=$(git rev-parse --show-toplevel 2>/dev/null) || {
    print -u2 -r -- 'croot: not in a Git repository'
    return 1
  }

  builtin cd -- "$root" || return
}

# Show contributor counts for the current repo history
function gitcount() {
  emulate -L zsh

  case ${1:-} in
    -h|--help)
      print 'Usage: gitcount'
      print 'Count the commits of each contributor in the current Git repository.'
      print 'The numbers do not include merge commits.'
      return 0
      ;;
  esac
  if (( $# > 0 )); then
    print -u2 -r -- "gitcount: unexpected argument: $1"
    print -u2 -r -- 'Usage: gitcount'
    return 1
  fi

  git rev-parse --git-dir >/dev/null 2>&1 || {
    print -u2 -r -- 'gitcount: not in a Git repository'
    return 1
  }

  git rev-parse --verify HEAD >/dev/null 2>&1 || {
    echo "No commits yet"
    return 0
  }

  git shortlog -sn --no-merges HEAD
}

# Emit NUL-delimited branch/path pairs for registered Git worktrees.
_fbr_worktree_entries() {
  emulate -L zsh

  local excluded_path=${1-} field worktree_path

  [[ -n $excluded_path ]] && excluded_path=${excluded_path:A}

  while IFS= read -r -d '' field; do
    case $field in
      'worktree '*)
        worktree_path=${field#worktree }
        ;;
      'branch refs/heads/'*)
        if [[ -n $excluded_path && ${worktree_path:A} == $excluded_path ]]; then
          continue
        fi
        print -rn -- "${field#branch }"$'\0'"$worktree_path"$'\0'
        ;;
    esac
  done < <(command git worktree list --porcelain -z)
}

# Enter a branch's worktree, or check out the branch when it has none.
_fbr_activate() {
  emulate -L zsh
  setopt auto_pushd pushd_ignore_dups pushd_silent

  local branch=$1 worktree_path=${2-} local_branch upstream

  if [[ -n $worktree_path ]]; then
    builtin cd -- "$worktree_path"
    return
  fi

  if [[ $branch == refs/heads/* ]] && command git show-ref --verify --quiet "$branch"; then
    local_branch=${branch#refs/heads/}
    command git switch -- "$local_branch"
    return
  fi

  if [[ $branch == refs/remotes/* ]] && command git show-ref --verify --quiet "$branch"; then
    local_branch=${branch#refs/remotes/}
    local_branch=${local_branch#*/}
    if ! command git show-ref --verify --quiet "refs/heads/$local_branch"; then
      command git switch --track -- "$branch"
      return
    fi
    upstream=$(command git for-each-ref --format='%(upstream)' "refs/heads/$local_branch" 2>/dev/null) || upstream=''
    if [[ $upstream == "$branch" ]]; then
      command git switch -- "$local_branch"
      return
    fi
    if [[ -n $upstream ]]; then
      print -u2 -r -- "fbr: remote '$branch' does not track local '$local_branch' (upstream: '$upstream'); refusing to switch"
    else
      print -u2 -r -- "fbr: remote '$branch' does not track local '$local_branch' (no upstream); refusing to switch"
    fi
    print -u2 -r -- "To enter the local branch: git switch -- ${(q)local_branch}"
    print -u2 -r -- "To track the remote under a new name: git switch --track -c NEW_BRANCH -- ${(q)branch}"
    print -u2 -r -- "To inspect the remote without changing branches: git switch --detach -- ${(q)branch}"
    return 1
  fi

  print -u2 -r -- "fbr: branch '$branch' was not found"
  return 1
}

# Display labels are separate from canonical refs used by selection/preview.
_fbr_ref_rows() {
  emulate -L zsh

  local badge_color=$1 badge_reset=$2
  shift 2
  local -A worktree_paths=( "$@" )
  local ref_line ref details symbolic relative subject display_branch worktree_path label
  local current_ref=''
  local -a refs relatives subjects branches
  integer index row_width available branch_width relative_width=0 branch_max=0
  # Collect first: column widths depend on the longest branch and date shown.
  while IFS= read -r ref_line; do
    # %(HEAD) is one character, '*' for the current branch and a space otherwise.
    ref=${ref_line[2,-1]%%$'\t'*}
    [[ ${ref_line[1]} == '*' ]] && current_ref=$ref
    details=${ref_line#*$'\t'}
    symbolic=${details%%$'\t'*}
    # Exclude remote symbolic aliases, without hiding branches named */HEAD.
    [[ $ref == refs/remotes/* && -n $symbolic ]] && continue
    details=${details#*$'\t'}
    relative=${details%%$'\t'*}
    subject=${details#*$'\t'}
    case $ref in
      refs/heads/*) display_branch=${ref#refs/heads/} ;;
      refs/remotes/*) display_branch=${ref#refs/remotes/} ;;
      *) continue ;;
    esac
    refs+=("$ref") relatives+=("$relative") subjects+=("$subject") branches+=("$display_branch")
    label=$display_branch
    if [[ $ref == "$current_ref" ]]; then
      label="* $label"
    elif [[ -n ${worktree_paths[$ref]-} ]]; then
      label="[WT] $label"
    fi
    _ui_safe_text_reply "$label"
    _ui_display_width "$REPLY"
    (( REPLY > branch_max )) && branch_max=$REPLY
    _ui_safe_text_reply "$relative"
    _ui_display_width "$REPLY"
    (( REPLY > relative_width )) && relative_width=$REPLY
  done < <(
    command git for-each-ref --sort=-committerdate \
      --format=$'%(HEAD)%(refname)\t%(symref)\t%(committerdate:relative)\t%(subject)' \
      refs/heads refs/remotes
  )
  (( ${#refs} )) || return 0

  # Fit the list pane (ZSH-087): the date keeps its full width, and the
  # branch takes what it needs up to half of the remaining room, leaving the
  # rest for the subject. When fewer than eight cells would remain, the branch
  # takes them all. Cut text stays searchable through each row's search field.
  _zsh_theme_fzf_list_width_reply 1 || REPLY=60
  row_width=$REPLY
  # Ctrl-P hides the preview without rebuilding the rows. Keep field 2
  # beyond the expanded list while fitting the subject to the split pane.
  local search_gap=''
  _zsh_theme_fzf_list_width_reply 0 || REPLY=$row_width
  if (( REPLY > row_width )); then
    printf -v search_gap '%*s' "$(( REPLY - row_width ))" ''
  fi
  (( relative_width > 24 )) && relative_width=24
  available=$(( row_width - relative_width - 2 ))
  branch_width=$(( available / 2 ))
  (( branch_width < 12 )) && branch_width=12
  (( branch_width > branch_max )) && branch_width=$branch_max
  (( available - branch_width - 2 < 8 )) && branch_width=$available
  (( branch_width < 4 )) && branch_width=4

  for (( index = 1; index <= ${#refs}; index++ )); do
    ref=${refs[index]}
    _fbr_format_entry "${branches[index]}" "${relatives[index]}" "${subjects[index]}" "${worktree_paths[$ref]-}" \
      "$badge_color" "$badge_reset" "$branch_width" "$relative_width" "$ref" "$row_width" "$search_gap" "$current_ref" || return $?
    print -r -- "$REPLY"
  done
}

# Fuzzy-pick a Git branch, entering its worktree or checking it out.
# Optional words seed the picker's query, as zi and zhelp do.
fbr() {
  emulate -L zsh

  local query=''

  case ${1:-} in
    -h|--help)
      print 'Usage: fbr [query]'
      print 'Select a local or remote branch in a picker, then check it out.'
      print 'If a different worktree contains the branch, fbr goes to that worktree.'
      print ''
      print '* shows the current branch. [WT] shows a branch in a different worktree.'
      print 'If you give a query, the picker starts with it.'
      return 0
      ;;
    --)
      shift
      ;;
    -?*)
      _ui_usage_error fbr 'fbr [query]' "unknown option: $1" "$1" --help
      return 1
      ;;
  esac
  query="${(j: :)@}"

  _zsh_require_fzf || return 1

  if [ ! -t 0 ] || [ ! -t 1 ]; then
    print -u2 -r -- 'fbr: an interactive terminal is required'
    return 1
  fi

  command git rev-parse --git-dir >/dev/null 2>&1 || {
    print -u2 -r -- 'fbr: not in a Git repository'
    return 1
  }

  local selection branch current_worktree worktree_branch worktree_path
  local worktree_badge_color='' worktree_badge_reset='' preview_command short_name upstream
  local -A worktree_paths
  local -a fzf_args context_args preview_args
  if ! _ui_plain_mode; then
    if _zsh_theme_sgr success fg ui; then
      worktree_badge_color=$REPLY
      worktree_badge_reset=$'\e[0m'
    fi
  fi

  if [[ -n ${NO_COLOR:-} ]]; then
    # fzf quotes field placeholders before invoking the preview shell.
    preview_command='git log --oneline --decorate --color=never -20 {5}'
  else
    preview_command='git log --oneline --decorate --color=always -20 {5}'
  fi
  _fzf_picker_context_args Branches 'Type to filter branches' 'Enter worktree/checkout  Ctrl-P preview  Ctrl-/ wrap  Esc close'
  context_args=( "${reply[@]}" )
  _fzf_picker_preview_args Log
  preview_args=( "${reply[@]}" )
  fzf_args=(
    "${context_args[@]}"
    "${preview_args[@]}"
    --ansi
    --delimiter=$'\t'
    --with-nth=1,2
    --nth=1,2
    --no-hscroll
    --ellipsis=
    --accept-nth=5
    --no-multi
    "--preview=$preview_command"
  )
  [[ -n $query ]] && fzf_args+=( "--query=$query" )

  current_worktree=$(command git rev-parse --show-toplevel 2>/dev/null) || current_worktree=''
  while IFS= read -r -d '' worktree_branch && IFS= read -r -d '' worktree_path; do
    worktree_paths[$worktree_branch]=$worktree_path
  done < <(_fbr_worktree_entries "$current_worktree")

  local rows
  rows=$(_fbr_ref_rows "$worktree_badge_color" "$worktree_badge_reset" "${(@kv)worktree_paths}") || return $?
  if [[ -z $rows ]]; then
    print -u2 -r -- 'fbr: no branches found'
    return 1
  fi

  selection=$(command fzf "${fzf_args[@]}" <<< "$rows") || {
    local rc=$?
    case $rc in
      1|130) return 0 ;;
      *) return $rc ;;
    esac
  }

  branch=$selection

  worktree_path=${worktree_paths[$branch]-}
  if [[ -z $worktree_path && $branch == refs/remotes/* ]] && command git show-ref --verify --quiet "$branch"; then
    short_name=${branch#refs/remotes/}
    short_name="refs/heads/${short_name#*/}"
    if [[ -n ${worktree_paths[$short_name]-} ]]; then
      upstream=$(command git for-each-ref --format='%(upstream)' "$short_name" 2>/dev/null) || upstream=''
      if [[ $upstream == "$branch" ]]; then
        worktree_path=${worktree_paths[$short_name]}
      fi
    fi
  fi

  _fbr_activate "$branch" "$worktree_path"
}

