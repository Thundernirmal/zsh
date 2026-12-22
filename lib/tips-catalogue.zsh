# Lazily loaded short tips for the shared shell config.
# First-use availability checks use Zsh's prehashed command table.

_zsh_tip_pool=(
  "Run ztheme current to see your glyphs; set NO_NERD_FONT=1 if they look wrong"
  "Use .., ..., or .... to go up one, two, or three directories"
  "Run dirs -v to see the directory stack, or - to go back"
  "Use *(D) to include hidden entries in a glob"
  "Start a command with a space to keep it out of the saved history"
  "Use ZSH_HISTFILE=path before init.zsh loads to move the history file"
  "Run zhelp to find a command and put an example on the command line"
  "Run tips <query> to see the tips for one command, or tips --all for all tips"
  "Use zwork save app in a project, then zwork go app from any directory"
  "Use zmachine compare laptop.txt to compare this shell with a saved snapshot"
  "Run zdoctor to find setup problems and the cause of plain output"
  "Use ZSH_UI_CUSTOM_COLORS to set all 15 colors, then run ztheme use custom"
  "Use ZSH_FZF_LAYOUT=roomy to make the pickers larger"
  "Run ll to see a detailed list that includes hidden entries"
  "Run ff <pattern> [path] to find files by name"
  "Run ft <pattern> [path] to search text in files"
  "Run extract --keep file.gz to keep the compressed file"
  "Run extract --destination DIR archive.tar.gz to extract the files into DIR"
  "Use ff --no-ignore to include .git and ignored files"
  "Use ft --hidden --no-ignore to include hidden and ignored files"
  "Use ft -w for whole words, -i to ignore case, or -F for literal text"
  "Use --help with a command to see its usage"
  "Run mkcd <dir> to make a directory and go into it"
  "Run croot to go to the root directory of the current Git repository"
  "Run glog to see the last 20 commits as a graph"
  "Run gpr to pull the current branch and rebase your commits"
  "Run gun to undo the last commit and keep its changes staged"
  "Run gitcount to count commits by contributor, without merge commits"
  "Run path to see each entry of PATH"
  "Run dusage [path] [count] to see which entries use the most disk space"
  "Run bigfiles [path] [count] to see the largest files below a path"
  "Run ports to see all listening sockets, or ports 8080 to see one port"
  "Run myip to see your public IP address"
  "Run weather to see a short forecast from https://wttr.in"
  "Run peek <file> to see its first 200 lines"
  "Run headers <url> to see the HTTP headers of the URL and of each redirect"
  "Press Tab after a command to see its valid arguments"
)

if (( ${+galiases[G]} )); then
  _zsh_tip_pool+=(
    "Use G, L, or W to pipe output to grep, less, or wc -l"
    "Use NE to hide standard error, or NUL to hide all output"
    "Use quotes, for example 'H', to type a global alias as text"
  )
fi

if [[ -r /sys/firmware/acpi/platform_profile || -r /sys/devices/platform/asus-nb-wmi/fan_boost_mode ]]; then
  _zsh_tip_pool+=("Run fanprofile to see the performance profile of the laptop")
fi

if (( $+commands[bat] || $+commands[batcat] )); then
  _zsh_tip_pool+=("Run bcat <file> to see it with syntax colors; the output of cat stays plain")
fi

if (( $+commands[zoxide] )); then
  _zsh_tip_pool+=("Use z <query> to go to a directory that you visited before")
fi

if [[ ${_FZF_STATE:-blocked} == ready ]] && [[ -o interactive ]] && [[ -z ${ZSH_EXECUTION_STRING:-} ]]; then
  _zsh_tip_pool+=(
    "Press Ctrl+R to search the history and insert a command"
    "Press Ctrl+T to insert the path of a selected file"
    "Press Alt+C to select a directory and go into it"
    "Press Ctrl+P in a picker to hide or show the preview; Ctrl+/ wraps lines"
    "Run zwork --pick app to filter workspaces, then press Ctrl+U to see all"
    "Run fkill TERM to stop selected processes; use fkill 9 only if TERM fails"
    "Run fkill --all to include the processes of all users"
    "Run fbr to select a branch, then check it out or enter its worktree"
    "Run fbr <query> to filter branches; Ctrl+P hides or shows the log preview"
    "Run ff --pick <pattern> to select a match and open it in your editor"
    "Run ft --pick <pattern> to select a match and open the file at that line"
    "Use fbr to see the current branch (*) and the other worktrees ([WT])"
  )

  if (( $+commands[zoxide] )); then
    _zsh_tip_pool+=(
      "Use zi to select a directory that you visited before"
      "Press Ctrl+P in zi to hide or show the directory preview"
    )
  fi
fi

if alias lt >/dev/null 2>&1; then
  _zsh_tip_pool+=("Run lt to see a directory tree with a maximum of three levels")
fi

if (( $+functions[cgm] )); then
  _zsh_tip_pool+=(
    "Run cgm set OPENAI_API_KEY to store a credential in Secret Service"
    "Run cgm env OPENAI_API_KEY to load a credential into this shell"
    "Run cgm list to see the saved names; it does not read the values"
    "Run cgm status to see which saved names are exported in this shell"
    "Run cgm check to make sure that Secret Service responds; it reads no values"
    "Run zdoctor --secrets to include Secret Service in the checks"
  )
fi

if (( $+commands[nix] )); then
  _zsh_tip_pool+=(
    "Run npkg add bat to add a package to the current Nix profile"
    "Use nixpkgs#bat, not bat, if npkg add also has an option such as --priority"
    "Run npkg search ripgrep to search nixpkgs"
    "Run npkg list to see the packages in the current Nix profile"
  )
fi

if (( $+commands[nix] && $+commands[jq] )); then
  _zsh_tip_pool+=(
    "Run npkg refresh to build the cache of nixpkgs attributes again"
    "Run npkg outdated to find Nix packages with different outputs"
  )
fi

if (( $+commands[nix] && $+commands[jq] )) && [[ ${_FZF_STATE:-blocked} == ready ]]; then
  _zsh_tip_pool+=(
    "Run npkg remove with no arguments to select the packages to remove"
  )
fi

if (( $+commands[paru] || $+commands[pacman] || $+commands[apt] || $+commands[dnf] || $+commands[brew] || $+commands[flatpak] || ($+commands[nix] && $+functions[npkg]) || $+commands[npm] )); then
  _zsh_tip_pool+=(
    "Run upkg to find updates in all detected package managers"
    "Run upkg search ripgrep to search all detected package managers"
    "Run upkg managers to see the active and the alternate package managers"
    "Run upkg plan to see the available updates; it installs no packages"
    "Run upkg clean --dry-run before you clean up packages"
    "Press Ctrl+C in upkg to stop the remaining managers and cleanup phases"
    "Run upkg plan and compare the elapsed time of each package manager"
    "Use upkg plan --parallel to check all package managers at the same time"
  )
fi

if (( $+commands[paru] || $+commands[pacman] || $+commands[apt] || $+commands[dnf] )); then
  _zsh_tip_pool+=(
    "Run upkg upgrade --sudo to authorize upgrades of system packages"
    "Run upkg clean --sudo to authorize the cleanup of system packages"
  )
fi

if (( $+commands[dnf] )); then
  _zsh_tip_pool+=(
    "Run upkg search ripgrep --only=dnf to search RPM package names"
    "Use upkg --only dnf if a different system package manager is active"
    "Run upkg clean --dry-run --only dnf to preview the cleanup of the DNF cache"
  )
fi

if (( $+commands[apt] )); then
  _zsh_tip_pool+=(
    "Run upkg upgrade --sudo --only=apt to upgrade APT packages"
  )
fi

if (( $+commands[pacman] && $+commands[checkupdates] && $+commands[fakeroot] )); then
  _zsh_tip_pool+=(
    "Run checkupdates to find Arch updates; it does not change the live database"
  )
fi

typeset -g _ZSH_TIPS_LAST=''

_zsh_tips_usage() {
  print 'Usage: tips [--all | <query>]'
  print 'Show one short tip about the use of this configuration.'
  print ''
  print '  tips            Show a random tip, but not the same tip two times in sequence'
  print '  tips --all      Show all tips for the tools on this machine, one on each line'
  print '  tips <query>    Show the tips that contain the query; ignores letter case'
  print '  -h, --help      Show this help text'
}

tips() {
  local total=${#_zsh_tip_pool}
  local tip query needle
  local -a found

  case ${1:-} in
    -h|--help)
      _zsh_tips_usage
      return 0
      ;;
    --all)
      if (( $# > 1 )); then
        print -u2 -r -- 'tips: --all takes no query'
        _zsh_tips_usage >&2
        return 1
      fi
      (( total > 0 )) || { print -u2 -r -- 'tips: no tips configured'; return 1; }
      print -rl -- "${_zsh_tip_pool[@]}"
      return 0
      ;;
    --)
      shift
      ;;
    -?*)
      if (( $+functions[_ui_usage_error] )); then
        _ui_usage_error tips 'tips [--all | <query>]' "unknown option: $1" "$1" --all --help
      else
        print -u2 -r -- "tips: unknown option: $1"
        print -u2 -r -- 'Usage: tips [--all | <query>]'
        print -u2 -r -- "Run 'tips --help' for the full reference."
      fi
      return 1
      ;;
  esac

  if (( $# > 0 )); then
    query="${(j: :)@}"
    needle=${(L)query}
    for tip in "${_zsh_tip_pool[@]}"; do
      [[ ${(L)tip} == *"$needle"* ]] && found+=("$tip")
    done
    if (( ${#found[@]} == 0 )); then
      print -u2 -r -- "tips: no tips matched: $query"
      return 1
    fi
    print -rl -- "${found[@]}"
    return 0
  fi

  if (( total == 0 )); then
    print -u2 -r -- 'tips: no tips configured'
    return 1
  fi

  tip=${_zsh_tip_pool[$(( RANDOM % total + 1 ))]}
  # Never repeat the previous tip in this shell session when another exists.
  while (( total > 1 )) && [[ $tip == "$_ZSH_TIPS_LAST" ]]; do
    tip=${_zsh_tip_pool[$(( RANDOM % total + 1 ))]}
  done
  _ZSH_TIPS_LAST=$tip

  if (( $+functions[_ui_plain_mode] )) && ! _ui_plain_mode; then
    _ui_title_line 'Tip' 'shared zsh config' accent '󰛨' '*'
    _ui_section_break
    print -nr -- '  '
    _ui_color text
    print -nr -- "$tip"
    _ui_reset
    print ''
    _ui_section_break
    print -nr -- '  '
    _ui_color muted
    print -r -- 'Run tips again, or run tips --all to see all tips'
    _ui_reset
    return 0
  fi

  print -- "tip: $tip"
}
