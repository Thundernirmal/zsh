# Lazily loaded short tips for the shared shell config.
# First-use availability checks use Zsh's prehashed command table.

_zsh_tip_pool=(
  "Run ztheme current to preview glyphs; set NO_NERD_FONT=1 if needed"
  "Use .., ..., or .... to move up one, two, or three directories"
  "Run dirs -v to inspect the directory stack or - to go back"
  "Use *(D) when a glob should include hidden entries"
  "Start a command with a space to keep it out of saved history"
  "Use ZSH_HISTFILE=path before sourcing init.zsh to keep history elsewhere"
  "Run zhelp to find a command and queue an editable example"
  "Run tips <query> to list every tip about a command; tips --all lists them all"
  "Use zwork save app in a project, then zwork go app from anywhere"
  "Use zmachine compare laptop.txt to check this shell against a saved snapshot"
  "Run zdoctor to check the setup and see why output looks plain"
  "Use ztheme show custom to inspect; ztheme use custom applies the palette"
  "Use ZSH_FZF_LAYOUT=roomy for a larger rounded finder with extra spacing"
  "Run ll for a detailed listing that includes hidden entries"
  "Run ff <pattern> [path] to find files by name"
  "Run ft <pattern> [path] to search file contents"
  "Run extract --keep file.gz to preserve the compressed input"
  "Run extract --destination DIR archive.tar.gz to unpack somewhere else"
  "Use ff --no-ignore to search .git and ignored files too"
  "Use ft --hidden --no-ignore to search hidden and ignored files"
  "Use ft -w for whole words, -i to ignore case, or -F for literal text"
  "Use --help with any helper to see its usage"
  "Run mkcd <dir> to create and enter a directory"
  "Run croot to jump to the current Git repository root"
  "Run glog to see the latest 20 commits as a graph"
  "Run gpr to pull the current branch with rebase"
  "Run gun to undo the latest commit but keep changes staged"
  "Run gitcount to count non-merge commits by contributor"
  "Run path to inspect every PATH entry"
  "Run dusage [path] [count] to rank immediate entries by size"
  "Run bigfiles [path] [count] to rank files recursively"
  "Run ports to list listening sockets or ports 8080 to narrow the results"
  "Run myip to show your public IP address"
  "Run weather for a concise HTTPS forecast"
  "Run peek <file> to preview its first 200 lines"
  "Run headers <url> to follow redirects and print HTTP headers"
  "Press Tab after a custom command to see valid arguments"
)

if (( ${+galiases[G]} )); then
  _zsh_tip_pool+=(
    "Use G, L, or W to pipe to grep, less, or wc -l"
    "Use NE to hide stderr or NUL to hide all output"
    "Use quotes around 'H' to keep a global alias literal"
  )
fi

if [[ -r /sys/firmware/acpi/platform_profile || -r /sys/devices/platform/asus-nb-wmi/fan_boost_mode ]]; then
  _zsh_tip_pool+=("Run fanprofile to show the current laptop performance profile")
fi

if (( $+commands[bat] || $+commands[batcat] )); then
  _zsh_tip_pool+=("Run bcat <file> to print it with bat highlighting; cat stays plain")
fi

if (( $+commands[zoxide] )); then
  _zsh_tip_pool+=("Use z <query> to jump to a remembered directory")
fi

if [[ ${_FZF_STATE:-blocked} == ready ]] && [[ -o interactive ]] && [[ -z ${ZSH_EXECUTION_STRING:-} ]]; then
  _zsh_tip_pool+=(
    "Press Ctrl+R to search history and insert a command"
    "Press Ctrl+T to insert a selected file path"
    "Press Alt+C to select and enter a directory"
      "Press Ctrl+P in a picker to hide its preview; Ctrl+/ toggles wrapping"
    "Run zwork --pick app to filter workspaces, then Ctrl+U to see them all"
    "Run fkill TERM to stop selected processes; use fkill 9 only to force"
    "Run fkill --all to include processes from all users"
    "Run fbr to pick a branch and check it out or enter its worktree"
    "Run fbr <query> to filter branches and press Ctrl-P to toggle the log preview"
    "Run ff --pick <pattern> to choose a match and open it in your editor"
    "Run ft --pick <pattern> to open a matching line at its line number"
    "Use * in fbr to spot the current branch and [WT] for other worktrees"
  )

  if (( $+commands[zoxide] )); then
    _zsh_tip_pool+=(
      "Use zi to select a remembered directory interactively"
      "Press Ctrl+P in zi to preview a directory"
    )
  fi
fi

if alias lt >/dev/null 2>&1; then
  _zsh_tip_pool+=("Run lt for a tree view up to three levels deep")
fi

if (( $+functions[cgm] )); then
  _zsh_tip_pool+=(
      "Run cgm set OPENAI_KEY to store a credential securely"
    "Run cgm env OPENAI_KEY to load a credential into this shell"
    "Run cgm list to show saved names without retrieving values"
    "Run cgm status to check which saved names are exported in this shell"
    "Run cgm check to ping Secret Service without retrieving values"
    "Run zdoctor --secrets to include a Secret Service ping in the diagnosis"
  )
fi

if (( $+commands[nix] )); then
  _zsh_tip_pool+=(
    "Run npkg add bat to add a package to the current Nix profile"
    "Use nixpkgs#bat with npkg add when also passing a nix option like --priority"
    "Run npkg search ripgrep to search nixpkgs"
    "Run npkg list to show the current Nix profile"
  )
fi

if (( $+commands[nix] && $+commands[jq] )); then
  _zsh_tip_pool+=(
    "Run npkg refresh to rebuild the cached nixpkgs attribute list"
    "Run npkg outdated to check for Nix output changes"
  )
fi

if (( $+commands[nix] && $+commands[jq] )) && [[ ${_FZF_STATE:-blocked} == ready ]]; then
  _zsh_tip_pool+=(
        "Run npkg remove with no arguments to select active installed packages"
  )
fi

if (( $+commands[paru] || $+commands[pacman] || $+commands[apt] || $+commands[dnf] || $+commands[brew] || $+commands[flatpak] || ($+commands[nix] && $+functions[npkg]) || $+commands[npm] )); then
  _zsh_tip_pool+=(
    "Run upkg to check every detected package manager for updates"
    "Run upkg search ripgrep to search every detected manager"
    "Run upkg managers to show active and alternate backends"
    "Run upkg plan to list updates without installing anything"
    "Run upkg clean --dry-run before package cleanup"
    "Use Ctrl+C during upkg to stop remaining managers and cleanup phases"
    "Run upkg plan and compare per-manager elapsed times in the summary"
    "Use upkg plan --parallel to check every manager at the same time"
  )
fi

if (( $+commands[paru] || $+commands[pacman] || $+commands[apt] || $+commands[dnf] )); then
  _zsh_tip_pool+=(
    "Run upkg upgrade --sudo to authorize system package upgrades"
    "Run upkg clean --sudo to authorize system package cleanup"
  )
fi

if (( $+commands[dnf] )); then
  _zsh_tip_pool+=(
    "Run upkg search ripgrep --only=dnf to search RPM package names"
    'Use upkg --only dnf to select DNF even when another distro backend is active'
    "Run upkg clean --dry-run --only dnf to preview cache removal"
  )
fi

if (( $+commands[apt] )); then
  _zsh_tip_pool+=(
    "Run upkg upgrade --sudo --only=apt to upgrade APT packages"
  )
fi

if (( $+commands[pacman] && $+commands[checkupdates] && $+commands[fakeroot] )); then
  _zsh_tip_pool+=(
    "Run checkupdates for a fresh Arch repo inventory without changing the live DB"
  )
fi

typeset -g _ZSH_TIPS_LAST=''

_zsh_tips_usage() {
  print 'Usage: tips [--all | <query>]'
  print 'Print one random short usage tip; run it again for another.'
  print ''
  print '  tips            One random tip, never the same one twice in a row'
  print '  tips --all      Every tip available on this machine, one per line'
  print '  tips <query>    Tips containing the query (case-insensitive), one per line'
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
    print -r -- 'Run tips again, or tips --all to browse'
    _ui_reset
    return 0
  fi

  print -- "tip: $tip"
}
