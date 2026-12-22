# Shared on-demand command metadata. Data only: no tool or backend probes.
# Help and completion consume these same records; workflows remain in GUIDE.md.

typeset -ga _ZSH_HELP_ORDER
typeset -gA _ZSH_HELP_CATEGORY
typeset -gA _ZSH_HELP_SUMMARY
typeset -gA _ZSH_HELP_USAGE
typeset -gA _ZSH_HELP_EXAMPLE
typeset -gA _ZSH_HELP_DEPS
typeset -gA _ZSH_HELP_KIND
typeset -gA _ZSH_COMMAND_CANONICAL _ZSH_COMMAND_MUTATION
typeset -gA _ZSH_HELP_CHECK

_ZSH_HELP_ORDER=()
_ZSH_HELP_CATEGORY=()
_ZSH_HELP_SUMMARY=()
_ZSH_HELP_USAGE=()
_ZSH_HELP_EXAMPLE=()
_ZSH_HELP_DEPS=()
_ZSH_HELP_KIND=()
_ZSH_HELP_CHECK=()
_ZSH_COMMAND_CANONICAL=()
_ZSH_COMMAND_MUTATION=()

_zsh_help_register() {
  emulate -L zsh

  local id=${1-}
  local category=${2-}
  local summary=${3-}
  local usage=${4-}
  local example=${5-}
  local dependencies=${6-}
  local kind=${7-}
  local check=${8-}
  local value

  [[ -n $id && -n $category && -n $summary && -n $usage && -n $example ]] || return 1
  [[ $kind == function || $kind == alias || $kind == action ]] || return 1
  [[ -z ${_ZSH_HELP_CATEGORY[$id]-} ]] || return 1

  for value in "$id" "$category" "$summary" "$usage" "$example" "$dependencies"; do
    [[ $value != *$'\t'* && $value != *$'\n'* && $value != *$'\r'* ]] || return 1
  done

  _ZSH_HELP_ORDER+=("$id")
  _ZSH_HELP_CATEGORY[$id]=$category
  _ZSH_HELP_SUMMARY[$id]=$summary
  _ZSH_HELP_USAGE[$id]=$usage
  _ZSH_HELP_EXAMPLE[$id]=$example
  _ZSH_HELP_DEPS[$id]=${dependencies:-none}
  _ZSH_HELP_KIND[$id]=$kind
  _ZSH_HELP_CHECK[$id]=$check
}

# Navigation
_zsh_help_register '..' Navigation 'Go up one directory' '..' '..' none alias none
_zsh_help_register '...' Navigation 'Go up two directories' '...' '...' none alias none
_zsh_help_register '....' Navigation 'Go up three directories' '....' '....' none alias none
_zsh_help_register '-' Navigation 'Go back to the previous directory' '-' '-' none alias none
_zsh_help_register z Navigation 'Go to a directory that you visited before' 'z <query>' 'z projects' zoxide function zoxide
_zsh_help_register zi Navigation 'Select a directory that you visited before and go to it' 'zi [query]' 'zi projects' 'zoxide and fzf 0.68.0+' function zoxide-fzf
_zsh_help_register zwork Navigation 'Go to a saved workspace (directory), or run a command in it' 'zwork [list|--pick [query ...]|check|save NAME|go NAME|path NAME|run NAME COMMAND ...]' 'zwork run shell git status' 'fzf 0.68.0+ for --pick' function none
_zsh_help_register mkcd Navigation 'Make a directory and go into it' 'mkcd <directory>' 'mkcd new-project' none function none
_zsh_help_register croot Navigation 'Go to the root directory of the Git repository' 'croot' 'croot' git function git

# Files and search
_zsh_help_register ls Files 'Show the contents of a directory' 'ls [path]' 'ls' 'lsd or GNU ls' alias none
_zsh_help_register ll Files 'Show all entries with details' 'll [path]' 'll' 'lsd or GNU ls' alias none
_zsh_help_register la Files 'Show all entries, also the hidden entries' 'la [path]' 'la' 'lsd or GNU ls' alias none
_zsh_help_register lt Files 'Show a directory tree with a maximum of three levels' 'lt [path]' 'lt' 'lsd or tree' alias none
_zsh_help_register bcat Files 'Show a file with syntax colors' 'bcat <file>' 'bcat README.md' 'bat or batcat' alias none
_zsh_help_register extract Files 'Extract an archive (untar, unzip); can remove a .gz input' 'extract [--keep] [--destination <dir>] <archive>' 'extract archive.tar.gz' 'tar; format-specific unpackers when needed' function none
_zsh_help_register peek Files 'Show the first 200 lines of a file' 'peek <file>' 'peek README.md' 'bat, batcat, or sed' function peek
_zsh_help_register dusage Files 'Show which directory entries use the most disk space' 'dusage [path] [count]' 'dusage . 10' 'GNU du and find' function disk
_zsh_help_register bigfiles Files 'Find the largest files below a path' 'bigfiles [path] [count]' 'bigfiles . 10' 'GNU find and du' function disk
_zsh_help_register grep Search 'Search text and show the matches in color' 'grep <pattern> [file ...]' 'grep TODO README.md' 'grep with --color=auto support' alias none
_zsh_help_register diff Files 'Compare two files and show the differences in color' 'diff <file-a> <file-b>' 'diff before.txt after.txt' 'diff with --color=auto support' alias none
_zsh_help_register ff Search 'Find files by name; use --pick to open a match' 'ff [--pick] [options] <pattern> [path]' 'ff config .' 'fd, fdfind, or find; fzf 0.68.0+ for --pick' function file-search
_zsh_help_register ft Search 'Search text in files; use --pick to open a match' 'ft [--pick] [-w|--word-regexp] [options] <pattern> [path]' 'ft TODO .' 'rg or grep; fzf 0.68.0+ for --pick' function text-search

# Git
_zsh_help_register glog Git 'Show the last 20 commits as a graph' 'glog' 'glog' git alias git
_zsh_help_register gpr Git 'Pull the current branch and rebase your commits' 'gpr' 'gpr' git alias git
_zsh_help_register gun Git 'Undo the last commit and keep its changes staged' 'gun' 'gun' git alias git
_zsh_help_register gitcount Git 'Count commits by contributor, without merge commits' 'gitcount' 'gitcount' git function git
_zsh_help_register gcount Git 'Count commits by contributor (same as gitcount)' 'gcount' 'gcount' git alias git
_zsh_help_register fbr Git 'Select a branch, then check it out or enter its worktree' 'fbr [query]' 'fbr feat' 'git and fzf 0.68.0+' function git-fzf

# System
_zsh_help_register weather System 'Get a short weather forecast from wttr.in' 'weather' 'weather' curl function curl
_zsh_help_register fkill System 'Select processes, then stop them or send a signal' 'fkill [--all] [signal]' 'fkill 15' 'ps and fzf 0.68.0+' function process-fzf
_zsh_help_register headers System 'Show the HTTP headers of a URL and of each redirect' 'headers <url>' 'headers https://example.com' curl function curl
_zsh_help_register fanprofile System 'Show the performance profile of the laptop' 'fanprofile' 'fanprofile' 'Linux ACPI or ASUS WMI profile interface' function fan-profile
_zsh_help_register ports System 'Show listening sockets and the processes that use them' 'ports [port|process]' 'ports 8080' ss function ss
_zsh_help_register myip System 'Get your public IP address from ifconfig.me' 'myip' 'myip' curl function curl
_zsh_help_register path System 'Show each entry of PATH on its own line' 'path' 'path' none function none

# Credentials
_zsh_help_register cgm Security 'Store credentials and load them into this shell' 'cgm <command> [credential ...]' 'cgm env OPENAI_API_KEY' 'secret-tool and a Secret Service provider' function secret-tool
_zsh_help_register cgm-env Security 'Load credentials into this shell' 'cgm env <name ...>' 'cgm env OPENAI_API_KEY' 'secret-tool and a Secret Service provider' action secret-tool
_zsh_help_register cgm-status Security 'Show which saved names are exported in this shell' 'cgm status' 'cgm status' 'secret-tool' action secret-tool
_zsh_help_register cgm-check Security 'Make sure that Secret Service responds; reads no values' 'cgm check' 'cgm check' 'secret-tool and gdbus' action secret-health

# Packages and meta helpers
_zsh_help_register upkg Packages 'Find updates and search, upgrade, or clean up packages' 'upkg [command] [args] [flags]' 'upkg search ripgrep --only=apt,nix' 'a supported package manager' function package-manager
_zsh_help_register upkg-plan Packages 'Show available updates; installs no packages' 'upkg plan [--only <list>]' 'upkg plan' 'a supported package manager' action package-manager
_zsh_help_register npkg Packages 'Add, remove, search, and upgrade packages in a Nix profile' 'npkg <command> [args]' 'npkg search ripgrep' 'nix; jq and fzf 0.68.0+ for optional workflows' function nix
_zsh_help_register npkg-remove Packages 'Remove packages from the Nix profile' 'npkg remove [package ...]' 'npkg remove' 'nix; jq and fzf 0.68.0+ for optional workflows' action nix
_zsh_help_register G Meta 'Filter command output with grep' '<command> G <pattern>' 'git log --oneline G fix' grep alias grep
_zsh_help_register L Meta 'Show command output in less' '<command> L' 'git diff L' less alias less
_zsh_help_register W Meta 'Count the lines of command output' '<command> W' 'git log --oneline W' wc alias wc
_zsh_help_register H Meta 'Show the first lines of command output' '<command> H' 'git log --oneline H' head alias head
_zsh_help_register T Meta 'Show the last lines of command output' '<command> T' 'git log --oneline T' tail alias tail
_zsh_help_register NE Meta 'Hide the standard error of one command' '<command> NE' 'optional-command NE' none alias none
_zsh_help_register NUL Meta 'Hide all output of one command' '<command> NUL' 'noisy-command NUL' none alias none
_zsh_help_register zmachine Meta 'Compare the shell setup of two machines' 'zmachine [show|snapshot|compare FILE]' 'zmachine show' none function none
_zsh_help_register zdoctor Meta 'Find problems in the setup and in its tools' 'zdoctor [--network] [--secrets]' 'zdoctor' none function none
_zsh_help_register tips Meta 'Show a random tip, show all tips, or search the tips' 'tips [--all | <query>]' 'tips git' none function none
_zsh_help_register ztheme Meta 'Show or change the color theme of output and pickers' 'ztheme <list|current|show|use|reset|export> [theme]' 'ztheme use nord' none function none
_zsh_help_register zhelp Meta 'Find a command and put an example on the command line' 'zhelp [--all] [--plain] [query]' 'zhelp package' 'fzf 0.68.0+ for the optional picker' function none

# Canonical command and mutation category are descriptive metadata, never an
# authorization mechanism. Mixed commands require their own argument checks.
local _zsh_registry_id
for _zsh_registry_id in "${_ZSH_HELP_ORDER[@]}"; do
  _ZSH_COMMAND_CANONICAL[$_zsh_registry_id]=$_zsh_registry_id
  _ZSH_COMMAND_MUTATION[$_zsh_registry_id]=read
  case $_zsh_registry_id in
    gcount) _ZSH_COMMAND_CANONICAL[$_zsh_registry_id]=gitcount ;;
    cgm-env|cgm-status|cgm-check) _ZSH_COMMAND_CANONICAL[$_zsh_registry_id]=cgm ;;
    upkg-plan) _ZSH_COMMAND_CANONICAL[$_zsh_registry_id]=upkg ;;
    npkg-remove) _ZSH_COMMAND_CANONICAL[$_zsh_registry_id]=npkg ;;
  esac
  case $_zsh_registry_id in
    extract|mkcd|gpr|gun|fbr|fkill|npkg-remove) _ZSH_COMMAND_MUTATION[$_zsh_registry_id]=write ;;
    cgm|upkg|npkg|zwork) _ZSH_COMMAND_MUTATION[$_zsh_registry_id]=mixed ;;
    ..|...|....|-|z|zi|croot|cgm-env|ztheme) _ZSH_COMMAND_MUTATION[$_zsh_registry_id]=session ;;
  esac
done
unset _zsh_registry_id
