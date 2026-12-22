# Shared Zsh Configuration Guide

This Guide is the complete reference for users and maintainers of the shared configuration in `~/.config/zsh`. For the shortest setup, start with [`README.md`](./README.md). If a document and the code do not agree, the module files are correct.

The configuration is for GNU/Linux. The `~/.zshrc` file of each machine sources it. This repository does not contain Oh My Zsh, Starship, the `PATH` setup, `compinit` or settings for one machine.

## Contents

- [Setup and scope](#setup-and-scope)
- [Module layout](#module-layout)
- [Dependencies](#dependencies)
- [Terminal output modes](#terminal-output-modes)
- [Shell options and history](#shell-options-and-history)
- [Completion](#completion)
- [Command discovery](#command-discovery)
- [Aliases](#aliases)
- [Zoxide and fzf](#zoxide-and-fzf)
- [Function reference](#function-reference)
- [Credential manager: cgm](#credential-manager-cgm)
- [Package manager: upkg](#package-manager-upkg)
- [Nix profile manager: npkg](#nix-profile-manager-npkg)
- [Gotchas and safety boundaries](#gotchas-and-safety-boundaries)
- [Maintenance and verification](#maintenance-and-verification)

## Setup and scope

Read [Before you start](#before-you-start) first. Then do these steps:

1. Clone a release into `~/.config/zsh`. `init.zsh` loads its modules from that fixed location.

   ```sh
   git clone --branch v2026.12.22 https://github.com/Thundernirmal/zsh.git "$HOME/.config/zsh"
   ```

   This command installs release `v2026.12.22`. For the newest tag, refer to the [latest release](https://github.com/Thundernirmal/zsh/releases/latest) and use its tag in the command.

2. Add this block near the end of `~/.zshrc`:

   ```zsh
   # Only without Oh My Zsh or a different framework that runs compinit.
   autoload -Uz compinit && compinit -i

   if [ -r "$HOME/.config/zsh/init.zsh" ]; then
     source "$HOME/.config/zsh/init.zsh"
   fi
   ```

   - With Oh My Zsh, put the block after the line that sources `oh-my-zsh.sh`. Then the aliases and functions of this configuration have priority. Remove the `compinit` line, because Oh My Zsh runs `compinit`.
   - Without a framework, keep the `compinit` line. It must run before `init.zsh`, or Tab completion does not know the commands.

3. Start the shell again and examine the setup:

   ```zsh
   exec zsh
   $HOME/.config/zsh/scripts/check-deps.sh
   zdoctor
   ```

**This repository controls these items:**

- Zsh options and history defaults
- Aliases and functions
- The integrations with zoxide, fzf, Nix and Secret Service, each with a guard
- Small completion settings and the completions of the commands
- The code that draws terminal output, `zhelp` and `tips`

**These items stay in `~/.zshrc`:** frameworks, plugins, prompts, `PATH` and `compinit`. The configuration does not support shells other than Zsh.

`init.zsh` skips a module that it cannot read, and it does not show a message. It also skips `62-cgm.zsh` if `secret-tool` is not installed at startup. If a function is missing, run `zdoctor`.

### Before you start

- The configuration operates only on GNU/Linux. It does not support macOS or BSD.
- The minimum fzf version is 0.68.0. Some distributions supply an older version. In that case, install a version from the [fzf releases](https://github.com/junegunn/fzf/releases).
- Install the other [required tools](#required-for-the-intended-setup).

The configuration changes these items in your shell:

| Item | Change |
|---|---|
| Aliases | It replaces `ls`, `ll`, `la`, `lt`, `grep` and `diff`. It also adds the other names in [Aliases](#aliases). |
| History | It uses `~/.zsh_history` and shares the history between all open shells. To use a different file, set `ZSH_HISTFILE`. Refer to [History](#history). |
| Keys | fzf uses Ctrl+T, Ctrl+R and Alt+C. Refer to [Keybindings](#keybindings). |
| Shell options | It sets the options in [Options set by init.zsh](#options-set-by-initzsh). |

If `~/.config/zsh` contains your own files, move them to a different location before you clone.

### Update

The correct steps are different for a release tag and for the `master` branch. To see which one you have, run this command:

```sh
git -C "$HOME/.config/zsh" status
```

**For a release tag**, the first line is `HEAD detached at v...` or `Not currently on any branch.` A clone of a tag has no active branch, so `git pull` does not operate. Select the new tag:

```sh
cd "$HOME/.config/zsh"
git fetch --tags
git tag --list 'v*' --sort=-v:refname | head -n 1
```

The last command prints the newest tag. Use that tag in this command:

```sh
git checkout v2026.12.22
```

**For the `master` branch**, the first line is `On branch master`. Pull the new commits:

```sh
git -C "$HOME/.config/zsh" pull --ff-only
```

Then start the shell again and examine the setup:

```zsh
exec zsh
zdoctor
```

An update does not change `workspaces.local.conf`, the history or the credentials. If you changed other files in the directory, Git can stop the update. Then commit or stash your changes and try again.

### Remove

1. Copy `~/.config/zsh/workspaces.local.conf` to a different location if you want to keep your workspace names.
2. If you used `cgm`, delete the credentials that you do not want to keep. You cannot do this with `cgm` after you remove the configuration.

   ```zsh
   cgm list
   cgm delete <name ...>
   ```

3. Remove the source block from `~/.zshrc`. Also remove the `ZSH_*` settings of this configuration. If you added the `compinit` line only for this configuration, you can also remove it.
4. Start the shell again:

   ```zsh
   exec zsh
   ```

5. Delete the directory. This also deletes `workspaces.local.conf` and all other local changes in it.

   ```sh
   rm -rf "$HOME/.config/zsh"
   ```

6. Close the open terminals. They can contain functions and fzf settings of the configuration until you open them again.

These items stay on your machine after you delete the directory:

| Item | Location | What you can do |
|---|---|---|
| fzf and zoxide caches | `${XDG_CACHE_HOME:-~/.cache}/zsh/` | Delete the directory. |
| `npkg` cache | `${XDG_CACHE_HOME:-~/.cache}/npkg/` | Delete the directory. |
| Names of the `cgm` credentials | `${XDG_DATA_HOME:-~/.local/share}/cgm/` | Delete the directory after you delete the credentials. |
| Values of the `cgm` credentials | Secret Service | Use `cgm delete <name ...>` before you remove the configuration. |
| History | `~/.zsh_history`, or the `ZSH_HISTFILE` location | Keep the file. It contains your command history, and Zsh continues to use it. |

## Module layout

`init.zsh` sets the shared shell options. Then it sources the modules in the sequence of their numbers:

| Module | Function |
|---|---|
| `10-history.zsh` | Shared history with 100,000 entries |
| `20-aliases.zsh` | Aliases for navigation, files and Git |
| `25-theme.zsh` | Semantic palette registry, color depth, glyphs and fzf styles |
| `30-zoxide.zsh` | Guarded zoxide start and the fzf check for `zi` |
| `40-fzf.zsh` | fzf validation, integration cache, previews and key bindings |
| `50-completion.zsh` | Small global completion styles |
| `55-ui-helpers.zsh` | Rich output and the plain output that replaces it |
| `60-functions.zsh` | Lazy registration of the general commands, `ztheme`, `upkg`, optional `npkg` and `zdoctor` |
| `62-cgm.zsh` | Optional credential manager for Secret Service |
| `65-help.zsh` | Lazy loader for `zhelp` |
| `66-compdefs.zsh` | Completions for each command. Without `compdef`, it does nothing. |
| `70-globals.zsh` | Optional global aliases for pipes and redirections |
| `80-tips.zsh` | Lazy loader for `tips`, without hooks |

The large implementations are in fixed files below `lib/` and `functions/`. Zsh parses them on first use:

- `functions/ztheme` and `functions/_fbr_format_entry` use autoload.
- `lib/functions-*.zsh` contain the domain loaders for files, system, Git, `upkg` and `npkg`. They also contain the shared fallbacks.
- `lib/theme-*.zsh`, `lib/ui-width-data.zsh`, `lib/command-registry.zsh`, `lib/help-catalogue.zsh` and `lib/tips-catalogue.zsh` contain data and catalogues.
- `lib/query-supervisor.zsh` controls the isolated processes of captured package queries.

`lib/upkg-registry.zsh` is a small list of package managers. `60-functions.zsh` sources it at startup, and `66-compdefs.zsh` uses it again.

## Dependencies

You can find the missing tools at any time:

```sh
$HOME/.config/zsh/scripts/check-deps.sh
```

### Required for the intended setup

| Tool | Use |
|---|---|
| `zsh` | Shell and module syntax |
| `git` | Git commands and `fbr` |
| `curl` | `weather`, `headers` and `myip` |
| `ss` | `ports` |
| `lsd` | Preferred file lists |
| `zoxide` | Navigation with `z` and `zi` |
| `fzf` 0.68.0+ | Key bindings and all pickers |

`fzf` must report a stable numeric version of `0.68.0` or newer. If the version is missing, older, a prerelease or not valid, the check fails and all pickers are disabled. There is no smaller picker for older versions.

If your distribution supplies an older version, use a newer package source or the [official fzf installation instructions](https://github.com/junegunn/fzf#installation). Then restart the shell.

### Optional integrations and fallbacks

| Tool | Effect when it is installed | Behavior when it is not installed |
|---|---|---|
| `bat` / `batcat` | Syntax colors in `bcat`, `peek` and file previews | `bcat` is not defined. `peek` and the previews use `sed`. |
| `tree` | `lt` and directory previews without `lsd` | The previews use `ls`. `lt` is not defined without `lsd` or `tree`. |
| `fd` / `fdfind` | Faster `ff` search | `ff` uses GNU `find`. |
| `rg` | Faster `ft` search | `ft` uses recursive `grep`. |
| `checkupdates` (`pacman-contrib`) and `fakeroot` | Current Pacman updates from a private database | `upkg` uses cached `pacman -Qu` and shows the label "cached". If `checkupdates` is installed but fails, the check fails. It does not change to cached data. |
| `setsid` (`util-linux`) | Isolated captured package queries | These queries report that the tool is missing. |
| `jq` | `npkg refresh`, `npkg outdated`, the compact `npkg list` and the Nix pickers | These functions are not available. The basic Nix commands continue to operate. |
| `secret-tool` | `cgm` at startup | `init.zsh` skips `62-cgm.zsh`. |
| `gdbus` | The Secret Service check in `cgm check` and `zdoctor --secrets` | The check tells you that the tool is missing. You can store and load credentials without it. |
| `nix` | `npkg` and the Nix part of `upkg` | The Nix commands are not defined. |
| `nix-collect-garbage` | `upkg clean --only nix` | The Nix cleanup reports a failure. |
| `unzip`, `unrar`, `7z`/`7zz`/`7za`, `unxz`, `unzstd` and similar tools | `extract` for the related archive type | `extract` tells you which tool is missing. |

On Arch, use `sudo pacman -S pacman-contrib fakeroot` to get current Pacman updates in `upkg`. On Debian and Ubuntu, the configuration finds `batcat` and `fdfind` automatically. You do not have to make a link or a wrapper.

The package managers are not setup dependencies. `upkg` finds `apt`, `dnf`, `pacman`, `paru`, `brew`, `flatpak`, `nix` and `npm` when it runs.

## Terminal output modes

A command uses rich output only when all five conditions are true:

- Standard output is a terminal.
- `TERM` is set and is not `dumb`.
- The locale is UTF-8.
- The terminal has a minimum width of 60 columns.
- `NO_COLOR` is not set.

If one condition is false, the command uses plain output. Plain output is always the same for the same data. Rich output is for people. In a script, use a pipe, set `NO_COLOR=1`, or use `--plain` with a command that supports it.

In rich output, a table cell that is wider than its column has `...` in the middle. A row with `label: value` continues on the next line between two words, after a `│` character. Plain output keeps each row on one line.

| Setting | Default | Effect |
|---|---|---|
| `ZSH_UI_THEME` | `terminal` | Palette of the rich output: `terminal`, `catppuccin-mocha`, `catppuccin-latte`, `nord`, `gruvbox-dark` or `custom` |
| `ZSH_FZF_THEME` | *(empty)* | Palette of the pickers. If it is empty, the pickers use `ZSH_UI_THEME`. Set a built-in name or `custom` to use a different palette. |
| `ZSH_FZF_LAYOUT` | `compact` | Size of the picker frame: `compact`, `roomy` or `minimal` |
| `ZSH_FZF_EXTRA_OPTS` | *(empty)* | More fzf options. They come after the managed defaults and the inherited `FZF_DEFAULT_OPTS`. |
| `ZSH_UI_GLYPHS` | `auto` | Type of symbols: `auto`, `nerd`, `unicode` or `ascii` |
| `ZSH_UI_CUSTOM_COLORS` | *(not set)* | Associative array with all 15 semantic roles for `custom` |
| `NO_COLOR` | *(not set)* | Sets plain output and fzf without color. The pickers continue to operate. |
| `NO_NERD_FONT` | *(not set)* | Replaces Nerd Font glyphs with usual Unicode symbols. It does not change the color. |
| `zhelp --plain` | — | Sets plain output for `zhelp` |

Set the theme variables before the line that sources `init.zsh`. If a name or a custom palette is not valid, the configuration uses `terminal`. It does not run the input as code.

### Built-ins, color depth, and glyphs

| Theme | Type | Notes |
|---|---|---|
| `terminal` | Colors of the terminal | Default. It uses the foreground and background of the terminal and the named ANSI colors. |
| `catppuccin-mocha` | Dark | From [Catppuccin](https://catppuccin.com/palette/) |
| `catppuccin-latte` | Light | You must select this light theme. The configuration does not try to find the brightness of the terminal background. |
| `nord` | Dark | Cool palette with low saturation, from [Nord](https://github.com/nordtheme/nord) |
| `gruvbox-dark` | Dark | Warm palette with more contrast, from [Gruvbox](https://github.com/morhetz/gruvbox) |

The configuration selects the color depth without a terminal query or a subprocess:

- Truecolor, if `COLORTERM` is `truecolor` or `24bit`
- 256 colors, if `TERM` contains `256color`
- ANSI colors in all other conditions

The selection of glyphs does not depend on the color:

| Mode | Behavior |
|---|---|
| `auto` | Nerd Font icons in UTF-8 locales. Usual Unicode if `NO_NERD_FONT=1`. ASCII in all other locales. |
| `nerd` | Nerd Font icons and Unicode lines. If `NO_NERD_FONT=1`, it also changes to Unicode. |
| `unicode` | Usual Unicode only, without private-use glyphs |
| `ascii` | ASCII symbols only |

Use `ztheme current` to see the selected type of glyphs and some example symbols. The status and the selection always have text or a symbol. They do not use only color.

### Custom palette contract

Define all 15 semantic roles before the line that sources `init.zsh`. Each value has six hexadecimal digits, without `#`:

```zsh
typeset -gA ZSH_UI_CUSTOM_COLORS=(
  base 1e1e2e
  surface 313244
  selected 45475a
  border 6c7086
  gutter 1e1e2e
  text cdd6f4
  muted a6adc8
  accent cba6f7
  query a6e3a1
  match f38ba8
  focus f5e0dc
  info 89b4fa
  success a6e3a1
  warning f9e2af
  danger f38ba8
)
typeset -g ZSH_UI_THEME=custom
typeset -g ZSH_FZF_THEME=''
```

The configuration accepts the full palette or none of it. If a key is missing, unknown or not valid, startup uses `terminal`. The values are only data. The configuration does not run them, and it does not load a palette from a disk or a network.

### Finder layout and option precedence

| Layout | Height and padding | Preview with 100 columns or more | Preview with less than 100 columns |
|---|---|---|---|
| `compact` | `60%`, padding `0,1` | right `50%` | below `40%` |
| `roomy` | `80%`, padding `1,2` | right `55%` | below `45%` |
| `minimal` | `45%`, padding `0,1` | right `45%` | below `35%` |

Each layout has one round outer frame. The name of the picker is in the top border. A `Search` line is below the input, and a second line is above the footer.

The height is a percentage of the terminal. The terminal size and the minimum height of fzf set its limits. If the terminal has less than approximately 12 rows, make the window larger or hide the preview with Ctrl+P. When you change the terminal size, the preview moves to the correct position.

The picker uses the fzf options in this sequence. A later option has priority:

1. The frame and the semantic palette of this configuration
2. The inherited `FZF_DEFAULT_OPTS`
3. `ZSH_FZF_EXTRA_OPTS`
4. The arguments of the widget, completion, zoxide or picker, and their inherited options
5. `--no-color`, if `NO_COLOR` is set

The configuration records the inherited options one time only. Thus the managed options do not occur two times when you source the files again or start a nested shell. `ztheme current` tells you if external fzf options are active.

### Theme discovery and session switching

`ztheme` shows and changes themes. It uses only Zsh code:

```zsh
ztheme list                 # show the built-in themes, the active theme and the default
ztheme current              # show the theme, layout, glyphs, color depth and option layers
ztheme show nord            # show the value of each role, with color samples in rich output
ztheme use nord             # use a theme for output and new pickers in this session
ztheme reset                # use the terminal defaults and clear ZSH_FZF_THEME
ztheme export nord          # print the assignments for ~/.zshrc; does not edit a file
```

- `use` and `reset` change only the current session and the pickers that you open later. `use` keeps your value of `ZSH_FZF_THEME`. `reset` clears it.
- If a name or palette is not valid, or if the update of the fzf options fails, the exit status is not zero. The active theme does not change.
- To keep a theme, run `ztheme export <name>`. Paste the output in `~/.zshrc`, above `source "$HOME/.config/zsh/init.zsh"`. For `custom`, the output contains the full `ZSH_UI_CUSTOM_COLORS` array.

`dusage`, `bigfiles`, `path`, `ports` and the package search tables show text from the file system or the environment. These commands first replace each control byte with a visible code, such as `\n`, `\t`, `\e` or `\x7f`. Printable Unicode does not change.

## Shell options and history

### Options set by init.zsh

| Option | State | Behavior |
|---|---|---|
| `AUTO_PUSHD` | on | Each `cd` puts the previous directory on the directory stack |
| `PUSHD_IGNORE_DUPS` | on | The directory stack contains each directory only one time |
| `PUSHD_SILENT` | on | Zsh does not print the stack when it changes |
| `GLOB_DOTS` | off | A usual glob does not include dotfiles |
| `NUMERIC_GLOB_SORT` | on | `file2` comes before `file10` |
| `CORRECT` | off | Zsh does not ask you to correct the spelling of a command |
| `NO_BEEP` | on | The terminal bell is off |
| `INTERACTIVE_COMMENTS` | on | You can write `#` comments on the command line |

To include dotfiles in a glob, add `(D)`:

```zsh
print -rl -- *        # visible entries
print -rl -- *(D)     # visible and hidden entries
print -rl -- **/*(D)  # all levels, with hidden entries
```

These Zsh globs are also useful:

```zsh
print -rl -- **/*.js
print -rl -- *(.m-1)      # files that changed in the last day
print -rl -- *(Lk+100)    # files larger than 100 KiB
```

`EXTENDED_GLOB` is off. This is intentional, because you can then type `HEAD^`, `nixpkgs#bat` and URLs with `#` without quotes. If you want the glob operators `^`, `~` and `#`, set `setopt EXTENDED_GLOB` in `~/.zshrc`. `init.zsh` does not turn it off.

### Directory stack

```zsh
cd /etc
cd /var/log
dirs -v
cd ~1
popd
```

With `AUTO_PUSHD`, these commands keep a directory stack without duplicate paths: `cd`, `mkcd`, `croot`, `zwork go`, `zwork --pick` and a change of worktree in `fbr`. Use `dirs -v` to find the number of an entry. Then use, for example, `cd ~2` to go to entry 2.

### History

| Setting | Value or state |
|---|---|
| `HISTFILE` | `~/.zsh_history`, or `ZSH_HISTFILE` if it is set |
| `HISTSIZE` / `SAVEHIST` | `100000` |
| `APPEND_HISTORY` | on |
| `SHARE_HISTORY` | on |
| `HIST_IGNORE_ALL_DUPS` | on |
| `HIST_FIND_NO_DUPS` | on |
| `HIST_IGNORE_SPACE` | on |
| `HIST_REDUCE_BLANKS` | on |

`10-history.zsh` replaces an earlier `HISTFILE`, for example the value from Oh My Zsh. To move the history, export `ZSH_HISTFILE` before the line that sources `init.zsh`. Make sure that its parent directory exists:

```zsh
export ZSH_HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history"
```

All open shells share the history. Zsh does not save a command that starts with a space. A search does not show the same command two times, and Zsh removes unnecessary spaces.

## Completion

`50-completion.zsh` sets only a small number of global styles, because completion must be fast:

- Commands and file names match without regard to letter case.
- `squeeze-slashes` reads two or more slashes as one slash.
- `kill <Tab>` shows details of the processes.

There is no menu selection, group list or global color in the completion lists. These functions make Tab slower.

`66-compdefs.zsh` adds completions for all 26 public commands:

```zsh
upkg      npkg       cgm        ztheme     zhelp      zdoctor
tips      extract    peek       mkcd       ff         ft
headers   dusage     bigfiles   fkill      fbr        croot
path      ports      myip       weather    gitcount   fanprofile
zwork     zmachine
```

- `zwork` completes the workspace names after `go`, `path`, `run` or `--pick`. It shows the paths from the two workspace files. After `run NAME`, it completes commands. `zmachine compare` completes file names.
- The completions for `npkg` and `cgm` are available only when these commands are defined.
- `croot`, `path`, `myip`, `weather`, `gitcount` and `fanprofile` have no arguments. For these commands, Tab shows the text `no arguments`. To complete `-h` or `--help`, type `-` first.
- `upkg --only` and `--skip` show only the package managers on this machine. An active manager has the label `active`. An alternate manager has the label `available via --only`.
- `npkg` completion reads the attribute cache if it exists. `cgm` completion reads only the names of the credentials.
- Tab does not start a package manager or Nix. It does not update a cache, connect to Secret Service or read a credential value.
- If `compinit` did not run before `init.zsh`, `66-compdefs.zsh` does nothing and shows no message.

## Command discovery

### zhelp

`zhelp` searches the public functions, the aliases and the subcommands that have their own entry:

```zsh
zhelp                  # open the picker, or print a plain table
zhelp package          # search the catalogue
zhelp upkg             # show the entry of one command
zhelp --all npkg       # include commands that are not available
zhelp --plain file     # print plain output
zhelp -- --network     # find an option in the usage text
zhelp --help
```

**Available commands**

- By default, `zhelp` does not show commands that are not available on this machine. A plain list tells you how many commands it does not show, and it refers to `zhelp --all`.
- If a query finds only commands that are not available, `zhelp` shows their names and returns 1. It also tells you to use `zhelp --all <query>`.
- A disabled global alias shows the text `disabled; export ZSH_GLOBAL_ALIASES=1 before startup`.

**Search**

- A query finds text at all positions in a command name. For example, `kill` finds `fkill`.
- In the category, the summary and the usage text, a query finds text only at the start of a word. `zhelp` does not search the examples.
- The sequence of the results is: the exact name, names that start with the query, names that contain the query, then all other results.
- `zhelp` reads two or more words as one phrase. For example, `zhelp cgm env` finds `cgm-env`.
- If there is no result, `zhelp` shows a maximum of five names after `Close matches:`.

**Subcommand entries**

`upkg-plan`, `npkg-remove`, `cgm-env`, `cgm-status` and `cgm-check` are entries for frequent subcommands. They are available only when their parent command is available. `cgm-check` is available only if `gdbus` is also installed.

**Picker**

- The picker shows the command, the category and the summary in columns.
- Enter puts the example on the command line, where you can edit it. `zhelp` does not run it.
- If you give a query, the picker starts with it. Clear the search text to see all available commands.
- If only the usage text contains the query, the row shows the usage text and not the summary.
- Ctrl+P shows or hides the usage preview. Ctrl+/ changes the line wrap. Escape closes the picker and does not change the command line.
- Without fzf or a terminal, `zhelp` prints plain output.

### tips

`tips` prints short tips for the tools on your machine. It loads on first use and does not add a hook:

```text
tip: Run mkcd <dir> to make a directory and go into it
```

| Command | Result |
|---|---|
| `tips` | One random tip. It does not show the same tip two times in sequence. |
| `tips --all` | All tips for this machine, one on each line |
| `tips <query>` | The tips that contain the phrase. The search ignores letter case. |
| `tips --help` | The usage text |

If no tip contains the query, `tips` prints `tips: no tips matched: <query>` to standard error and returns 1.

### zdoctor

`zdoctor` finds problems in the setup and the integrations. It does not change anything:

```zsh
zdoctor              # local checks only
zdoctor --network    # also connect to the myip and weather endpoints
zdoctor --secrets    # also ping Secret Service through gdbus; reads no values
zdoctor --help
```

`zdoctor` examines these items:

- The install path `~/.config/zsh`, the modules that it can read, and `compinit`
- The required and optional tools, and the minimum fzf version 0.68.0
- The glyphs, the output mode and the cause of plain output
- The status of `fzf`, `zoxide`, `cgm`, `npkg` and the global aliases

Each line starts with `ok:`, `warning:`, `fail:` or `note:`. Rich output adds color to these words. If there is a failure, the exit status is not zero. If there are only warnings, the exit status is 0.

- If the fzf integration is blocked, the check fails, also when the fzf version is correct. If the shell did not start the integration, for example in `zsh -i -c`, `zdoctor` prints a note.
- `--network` uses `ZSH_HTTP_CONNECT_TIMEOUT` and `ZSH_HTTP_MAX_TIME`.
- `--secrets` sends only a D-Bus `Peer.Ping`. It does not unlock Secret Service or read credentials.

## Aliases

### Navigation

| Alias | Command |
|---|---|
| `..` | `cd ..` |
| `...` | `cd ../..` |
| `....` | `cd ../../..` |
| `-` | `cd -` |

### File operations and viewing

| Alias | Behavior |
|---|---|
| `ls` | `lsd`, or `command ls --color=auto` |
| `ll` | Long list with hidden entries and sizes that are easy to read |
| `la` | List with hidden entries |
| `lt` | Directory tree with a maximum of three levels. It is defined only with `lsd` or `tree`. |
| `bcat` | `bat` or `batcat` with `--style=numbers --paging=never`. It is defined only when one of these tools is installed. For the options that only GNU `cat` has (`-v`, `-e`, `-E`, `-T`, `-b`, `-t`, `-s`, `--show-ends` and similar options), it runs the usual `cat`. |
| `grep` | Adds `--color=auto` |
| `diff` | Adds `--color=auto` |

The configuration does not change `cat`, `mkdir`, `cp`, `mv` or `rm`.

### Git extras

| Alias | Command |
|---|---|
| `glog` | `git log --oneline --graph --decorate -20` |
| `gpr` | `git pull --rebase` |
| `gun` | `git reset HEAD~1 --soft` |
| `gcount` | `gitcount`. It replaces a different alias from Oh My Zsh if you source this configuration later. |

### Weather

`weather` is a lazy shell function, not an alias. Refer to [General helpers](#general-helpers).

```zsh
weather
```

It gets the short default forecast from `https://wttr.in` through HTTPS (HTTP/1.1). You cannot give a location. `weather --help` prints the usage text and does not send a request.

### Global aliases

Global aliases are **disabled by default**. Zsh replaces a global alias at each position on the command line, if it has no quotes. For example, `echo H` becomes `echo | head`. To enable the global aliases, add this line before the line that sources `init.zsh`:

```zsh
export ZSH_GLOBAL_ALIASES=1  # in ~/.zshrc, before init.zsh
```

To type the name as text, use quotes, for example `echo 'H'`. When the global aliases are disabled, `zhelp` shows them as not available.

| Alias | Replacement | Example |
|---|---|---|
| `G` | `\| grep` | `git log G fix` |
| `L` | `\| less` | `git diff L` |
| `W` | `\| wc -l` | `ps aux W` |
| `H` | `\| head` | `dmesg H` |
| `T` | `\| tail` | `cat app.log T` |
| `NE` | `2>/dev/null` | `optional-command NE` |
| `NUL` | `>/dev/null 2>&1` | `noisy-command NUL` |

## Zoxide and fzf

### Zoxide

If `zoxide` is installed, `30-zoxide.zsh` defines `z` and `zi`:

```zsh
z projects
z myapp src
zoxide query -l        # list the directories that zoxide knows
zi projects
```

- `z` goes to the best match from the directories that you visited before. `zi` opens the zoxide picker. It has the same fzf version check and directory theme (`_ZO_FZF_OPTS`) as the other pickers.
- When zoxide completion is active, `z pro` and Tab complete the names of local directories. To open the picker, type `z projects`, a space, and then Tab. It uses the same fzf version check and layout as `zi`.
- The managed `_ZO_FZF_OPTS` keeps the picker defaults of zoxide:
  - `--exact`, `--no-sort`, `--keep-right` and `--exit-0`
  - Navigation with Tab and Shift+Tab
  - A directory preview that agrees with the terminal width. Ctrl+P hides or shows it.
- After these defaults come the inherited `FZF_DEFAULT_OPTS`, `ZSH_FZF_EXTRA_OPTS` and the inherited `_ZO_FZF_OPTS`.
- The configuration examines the syntax of the generated integration with `zsh -fn`. Then it writes the integration to `${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zoxide/`.
- The name of the cache file depends on the metadata of the program, `_ZO_ECHO`, `_ZO_RESOLVE_SYMLINKS` and the Zsh version. When it writes a new file, the configuration deletes cache files that are older than 30 days.
- Startup is safe with `NO_UNSET`. If startup fails, the configuration removes its hooks.

### fzf requirement and startup

All pickers must have a stable `fzf` version of 0.68.0 or newer. At the first interactive prompt with a new `fzf` program, `40-fzf.zsh` does these steps:

1. It validates the version.
2. It records the output of `fzf --zsh`.
3. It examines the syntax of this Zsh code with `zsh -fn`.
4. It writes a cache that only the owner can read, in `${XDG_CACHE_HOME:-$HOME/.cache}/zsh/fzf/`. It also deletes files that are older than 30 days.
5. It starts the widgets, the completions and the shared picker options.

- **Failure:** If a step fails, the configuration restores the previous functions, widgets, keymaps and options. There is no partial state.
- **Non-interactive shells:** Non-interactive shells and `zsh -i -c` skip the ZLE setup and show no message.
- **Aliases:** The search for the `fzf` program ignores aliases and functions. Thus `alias fzf=...` does not cause a failure in the pickers. Put your shared options in `ZSH_FZF_EXTRA_OPTS`.
- **Nested shells:** `exec zsh`, tmux panes and subshells get only your own options. Thus the managed options do not occur many times.
- **New cache:** To make the cache again, delete `${XDG_CACHE_HOME:-$HOME/.cache}/zsh/fzf/` and restart the shell. A change of the theme, layout, glyphs or `NO_COLOR` does not run `fzf --zsh` again.

### Keybindings

| Keys | Action |
|---|---|
| Ctrl+T | Select a file or directory and insert its path at the cursor |
| Ctrl+R | Select a history entry and insert it on the command line, where you can edit it |
| Alt+C | Select a directory and go to it |

**Previews**

- Ctrl+T shows a directory with `lsd`, `tree` or `ls`. It shows a file with `bat` or `batcat`, or the first 200 lines with `sed`.
- Ctrl+R shows the full command.
- In each picker with a preview, Ctrl+P hides or shows the preview. Ctrl+/ changes the line wrap. You can thus use `?` in a search.

**Completion with `**<Tab>`**

`FZF_COMPLETION_OPTS`, `FZF_COMPLETION_PATH_OPTS` and `FZF_COMPLETION_DIR_OPTS` add the correct labels and themes. They do not change the results of the completion.

**Behavior of all pickers**

- `fkill`, `fbr`, `zi`, `zhelp`, `ff --pick`, `ft --pick` and the `npkg` pickers have the same frame. If the terminal has 100 columns or more, the preview is on the right.
- The footer agrees with the terminal width. In a narrow window, it does not show the less important keys before `Esc close`. After you change the window size, open the picker again to update the footer.
- Escape and Ctrl+C close a picker and change nothing.
- If you select nothing or cancel, the exit status is 0. For other fzf failures, the command returns the fzf status.
- The pickers of the commands ignore the inherited options `--print-query`, `--expect`, `--read0` and `--print0`. Then other output does not mix with the selection.

## Function reference

### Working across machines

Use the same short project name on every machine. From a project checkout on each computer, run `zwork save app` once. Then try these from another directory.

```zsh
zwork list                 # inspect paths and spot missing directories
zwork run app git status   # stay in the current directory
zwork run app make test    # run the project's test target if it has one
zwork go app               # enter the checkout
zwork --pick app           # start with a name or path fragment
zwork path app             # print just the path, even if the directory is missing
zwork check                # report missing directories and return 1 if any are missing
```

`zwork` defaults to `list`. Rich terminals show aligned names, mark missing paths with `[missing]`, and show an availability count for `check`. Piped or plain listings keep the full name and absolute path separated by a tab. Try `zwork path NAME` for a long path. A mistyped action or name can suggest a close match.

Use `zwork --pick` to browse all workspaces. Optional words seed the search. Clear the query with Ctrl+U, press Enter to switch or Esc to stay put. The picker requires an interactive terminal and [supported fzf](#fzf-requirement-and-startup). The other actions work without fzf. `run` passes the command and arguments directly to a subshell after changing directory and returns the command's status. Quote arguments as usual. The parent shell expands globs and handles redirections before the command runs. Only run builds in checkouts you trust.

For projects with a common layout, add lines to [workspaces.conf](./workspaces.conf) and commit them to your shared config. The included `shell` entry points to this repository.

```text
shell .config/zsh
app projects/My App
```

Each line has a name, whitespace and a literal path. Names start with an ASCII letter or digit and may also contain dots, underscores and hyphens. Paths are absolute or relative to the home directory. Leave spaces unquoted. Shell variables, tildes and command substitutions stay literal. Blank lines and lines starting with `#` are ignored. A malformed record blocks loading and reports its location.

`zwork save NAME` appends the current directory to the Git-ignored `~/.config/zsh/workspaces.local.conf`. This file loads last, so a local entry overrides a shared name. Within each file the last definition wins. Save refuses to overwrite a local name or append through a symlink. Edit the local file to move or remove a mapping. Changes take effect on the next call. These files map existing directories, so clone or transfer the projects separately.

To compare setups, save a snapshot on one machine and transfer it to the other using your usual file transfer tool.

```zsh
zmachine snapshot > ~/laptop.txt
# On the other machine
zmachine compare ~/laptop.txt
```

`zmachine` or `zmachine show` summarizes the OS type, architecture, Zsh version, config Git revision, active UI and fzf themes, and available or missing tools. Alternatives such as `fd` and `fdfind` are listed separately. The revision tracks HEAD, excluding local edits. Use [zdoctor](#zdoctor) for integration checks.

`zmachine snapshot` emits sorted `key=value` records without hostnames, workspace paths or secrets. It checks command availability locally without probing tool versions or contacting other machines. Review the software inventory before sharing it. `zmachine compare FILE` prints saved values with `-` and current values with `+`. It returns 0 for a match, 1 for differences and 2 for invalid input, including incompatible snapshot formats.

### General helpers

| Command | Purpose |
|---|---|
| `extract [--keep] [--destination <dir>] <archive>` | Unpack a supported archive |
| `mkcd <dir>` | Create a directory and enter it |
| `ff [--pick] [options] <pattern> [path]` | Find filenames case-insensitively; `--pick` opens a match |
| `ft [--pick] [options] <pattern> [path]` | Search file contents; `--pick` opens a match at its line |
| `peek <file>` | Preview the first 200 lines (`bat`/`batcat` or `sed`); notes on stderr if longer |
| `headers <url>` | Follow redirects and print HTTP response headers |
| `weather` | Print the default HTTPS forecast from `wttr.in` |
| `fanprofile` | Show the Linux ACPI or ASUS fan performance profile |
| `dusage [path] [count]` | Rank immediate entries by disk usage (default 20) |
| `bigfiles [path] [count]` | Rank files recursively by size (default 20) |
| `ports [port\|process]` | Show listening sockets and owning processes |
| `myip` | Show the public IPv4/IPv6 address over HTTPS |
| `path` | Print `PATH` entries, preserving empty components |
| `croot` | `cd` to the current Git repository root |
| `gitcount` | Count non-merge commits by contributor |
| `fkill [--all] [signal]` | Pick processes and send a signal (default `SIGTERM`) |
| `fbr [query]` | Pick a Git branch; enter its worktree or check it out |
| `zdoctor [--network] [--secrets]` | Diagnose setup and integration status |

**Shared CLI conventions:**
- All helpers support `-h`/`--help` and generally return 1 on usage errors. `zwork` and `zmachine` return 2 for usage errors. Errors are prefixed with the lowercase command name (shared fzf guard errors use `zsh config:`).
- Unknown options to `extract`, `ff`, `ft`, `fkill`, `fbr`, `zhelp`, `zdoctor`, and `tips` print a short error with optional `Did you mean:` suggestions, a `Usage:` line, and a `--help` pointer. `ztheme`, `npkg`, and `cgm` with no arguments print usage on stdout and return 0.
- Use `--` to end option parsing in `extract`, `ff`, and `ft`.
- Network helpers (`headers`, `myip`, `weather`) use 5s connect / 15s total timeouts. Override with positive integer `ZSH_HTTP_CONNECT_TIMEOUT` and `ZSH_HTTP_MAX_TIME`.

#### extract

Supports `.tar.gz`, `.tar.bz2`, `.tar.xz`, `.tar.zst`, `.tar.lzma`, `.tar.lz`, `.tar`, `.tbz`, `.tbz2`, `.tgz`, `.txz`, `.tzst`, `.zip`, `.rar`, `.7z`, `.gz`, `.bz2`, `.xz`, `.lzma`, `.zst`, and `.Z`. Suffixes match case-insensitively except uppercase `.Z`.

- Bare `.gz`, `.bz2`, `.xz`, `.lzma`, and `.Z` files are removed after successful decompression by default. `.zst` inputs are kept.
- `--keep` (`-k`) preserves bare compressed inputs.
- For mixed-case or uppercase variants such as `.Xz` and `.BZ2`, `extract` strips the suffix itself and refuses to overwrite existing output. Use `--destination` for symlink inputs.
- `--destination <dir>` (`-C`) extracts into an existing directory and implies `--keep` for bare compressed files, refusing to overwrite an existing destination file and preserving input permissions.
- Format-specific unpackers are checked when invoked (`.7z` tries `7z`, `7zz`, `7za`). Use `--` before leading-dash filenames.

#### ff and ft

- **`ff`** prefers `fd`, then `fdfind`, then `find`. It matches case-insensitive substrings, includes hidden entries, follows symlinks, and skips `.git` directories by default (unless `.git` itself is the search path). Flags: `--hidden`/`--no-hidden`, `--follow`/`--no-follow`, `--no-ignore` (includes `.git` and ignored files on `fd`; `find` warns that it has no ignore-file filtering), and `--pick`. Output matches the path style you typed (relative vs absolute), streams without buffering, and returns 1 when nothing matches.
- **`ft`** prefers `rg`, falling back to recursive `grep -E` (skipping binaries). `rg` excludes hidden/ignored files and does not follow symlinks by default; `grep` already searches hidden/ignored files and notes redundant flags. Flags: `--hidden`, `--no-ignore`, `--follow`, `-F`/`--fixed-strings`, `-i`/`--ignore-case`, `-w`/`--word-regexp` (whole words), and `--pick`. Tab completes a file or directory as the search root. Without `--pick`, both backends preserve native errors and exit statuses.
- **`--pick`** runs the search to completion, then opens an fzf chooser with preview (if nothing matches, it prints `<cmd>: no matches for '<pattern>'` and returns 1 without opening fzf). Selecting a row opens it in `${VISUAL:-$EDITOR}` (printing `path` or `path:line` if neither is set). `ft --pick` jumps to the matching line for common editors (`vi`/`vim`/`nvim`/`nano`/`emacs`/`micro` with `+<line>`; `code`/`cursor`/`codium` with `--goto file:line`; `hx`/`zed`/`subl` with `file:line`, falling back to file-only if the filename contains `:`). Escape returns 0 and opens nothing.
- **Search results:** `ft --pick` skips ripgrep's binary-file notices and keeps numbered matches, including any emitted before a late NUL byte. A notice on its own counts as no matches. Both pickers reject newlines in filenames. `ft --pick` also rejects tabs in filenames and keeps all columns of tabbed file contents searchable.
- **Incomplete searches:** If `rg` or `grep` reports a search error (status 2) but returns valid matches, `ft --pick` keeps the diagnostic, warns that results are incomplete, and lets you select or cancel as usual. With no matches, it returns the search error. Interruptions and malformed results stop the picker. `ff --pick` still stops on any backend error.

```zsh
ff --no-ignore config .
ff --pick config .
ft --hidden --no-ignore -F 'a.b' src
ft -w -i port README.md   # match Port, skip ports and report
ft --pick TODO src
extract --keep -- file.gz
```

#### fanprofile

Reads `/sys/firmware/acpi/platform_profile`, falling back on older ASUS/TUF laptops to `/sys/devices/platform/asus-nb-wmi/fan_boost_mode`:

| Raw value | Profile |
|---|---|
| `0` | `normal` |
| `1` | `overboost` |
| `2` | `silent` |

Read-only; it never changes the profile.

#### dusage, bigfiles, and path

- `dusage [path] [count]` ranks immediate entries (including dotfiles, default 20). Non-zero shares under 1% display as `<1%`.
- `bigfiles [path] [count]` ranks files recursively (default 20). Rich bars scale to the largest listed file and display paths relative to the path you typed; plain output keeps absolute paths for scripts.
- Both retain readable results when an entry or subtree cannot be read, print an incomplete-scan warning plus error count and first error (`Scan errors` row in rich mode; stderr in plain mode), and return nonzero.
- `path` preserves empty `PATH` components (which mean the current directory), rendering them as `.` in rich mode and empty lines in plain mode. Rich mode dims duplicate entries with `(duplicate of #N)`.

#### ports and myip

- `ports [port|process]` wraps `ss -tulnp`, listing TCP before UDP sorted by port. A numeric argument matches an exact port; other text matches process names (unmatched filters return 1). Rich mode collapses identical rows (such as `SO_REUSEPORT` listeners) with a `×N` badge and hints at `sudo ss -tulnp` when owners are hidden as `-`. Plain mode preserves native `ss` columns (TCP first).
- `myip` queries `https://ifconfig.me/ip` and validates that the response is a real IPv4 or IPv6 address, failing with a diagnostic on captive portals or unexpected replies.

#### fkill and fbr

- **`fkill [--all|-a] [signal]`** requires an interactive terminal and defaults to `SIGTERM` (`15`). Accepts numeric or named signals (`15`, `-15`, `TERM`, `SIGTERM`), listing your processes unless `--all` is given. A single `SIGTERM` sends immediately; `SIGKILL` (`9`) or multi-select asks for confirmation with targets and signal before sending. No privilege escalation is attempted.

```zsh
fkill
fkill SIGTERM
fkill 9
fkill --all 15
```

- **`fbr [query]`** lists local and remote branches by recent commit with a log preview (Ctrl+P toggles it), optionally seeded with `<query>`. Returns 1 without opening fzf in repos with no branches yet. The current branch has a `*` marker. Local branches checked out in another Git worktree show a `[WT]` badge and `cd` into that worktree on selection (selecting a remote branch enters that worktree only if the local branch tracks it). Otherwise, selecting a local branch switches to it, and selecting a remote branch creates a tracking branch when no same-named local branch exists; if a same-named local branch tracks something else, `fbr` refuses and prints the three safe `git switch` alternatives. Symbolic remote `HEAD` aliases are omitted while real `*/HEAD` branches remain selectable.

## Credential manager: cgm

`cgm` is defined only when `secret-tool` is present at startup. It stores single-line values in Linux Secret Service and exports them into the current shell only on request.

### Commands

| Command | Behavior |
|---|---|
| `cgm set <name>` | Prompt invisibly and store or replace a credential |
| `cgm list` | List saved names without retrieving values |
| `cgm status` | Show saved names and whether each is exported in this shell |
| `cgm check` | Ping Secret Service without retrieving values |
| `cgm env <name ...>` | Load selected credentials into this shell |
| `cgm env --all` | Load every catalogued credential into this shell |
| `cgm unset <name ...>` | Unset variables in this shell only |
| `cgm delete <name ...>` | Delete stored values and unset local copies |
| `cgm help` | Show concise command help |

Names must match `[A-Z_][A-Z0-9_]*`. Exporting accepts only ordinary scalar parameters and rejects special, read-only, non-scalar, or formatted parameters (so `PATH` cannot be overwritten). `unset`/`delete` also protect special, read-only, and non-scalar parameters.

### Storage and secrecy

- Values go to `secret-tool` via hidden input, never command arguments, with no plaintext fallback.
- A name is added to the catalogue only after `secret-tool` succeeds, so an interrupted `cgm set` leaves no stale entry.
- Sourcing `62-cgm.zsh`, running `cgm list`/`status`/`check`/`help`, and Tab completion never retrieve or display secret values.
- The name-only catalogue lives in `${XDG_DATA_HOME:-$HOME/.local/share}/cgm/entries/` (mode `0700` dirs, `0600` empty markers; relative `XDG_DATA_HOME` falls back to `$HOME/.local/share`).
- `cgm env` disables inherited Zsh `xtrace` locally and restores it afterward. `cgm env --all` retrieves and validates every value before exporting any.
- `cgm status` inspects shell parameter metadata only (it does not compare values with Secret Service). `cgm check` uses `gdbus` `Peer.Ping` to verify service reachability without unlocking or querying items.

### Shell scope

Loaded variables affect only the current shell and child processes started afterward—never other terminals, parent shells, or already-running processes. `cgm env`, `cgm unset`, and `cgm delete` reject pipelines, command substitutions, and subshells. If a stored credential is deleted but its shell variable cannot be unset, `cgm delete` reports the retained variable and returns nonzero.

## Package manager: upkg

`upkg` detects installed package managers on each run and provides one interface for update inventories, search, upgrades, and manager-owned cleanup. Checks, searches, plans, and cleanup previews never install or remove packages, though native queries may contact the network or update caches.

### Detection

Default active order:

1. First available distro backend: `paru`, else `pacman`, else `apt`, else `dnf`
2. `brew`
3. `flatpak`
4. Nix (via `npkg`)
5. Global `npm`

Other installed distro backends remain selectable via `--only <id>` and are listed as alternates by `upkg managers`.

### Commands

| Command | Behavior |
|---|---|
| `upkg` | Package update inventory |
| `upkg outdated` / `check` / `list` | Same package update inventory |
| `upkg search <query>` | Search selected managers |
| `upkg plan` | Inventory available updates without resolving a transaction |
| `upkg upgrade` / `up` / `update` | Run selected upgrades |
| `upkg clean` | Remove unused packages and manager-owned caches |
| `upkg managers` | Show active managers and alternates |
| `upkg help` | Show command help |

Unknown commands or flags print a short stderr error with `Did you mean:` suggestions, a `Usage:` line, and a `upkg --help` pointer, returning 1. Unsupported manager IDs list both supported IDs and managers detected on this host.

### Flags

| Flag | Behavior |
|---|---|
| `--only <ids>` / `--only=<ids>` | Run only comma-separated manager IDs (in the order given) |
| `--skip <ids>` / `--skip=<ids>` | Exclude comma-separated manager IDs |
| `--sudo` | Authorize privileged distro upgrade or cleanup paths |
| `--dry-run` | Inventory updates for upgrade, or preview cleanup |
| `--parallel` | Run `outdated`, `plan`, and `search` queries concurrently (ignored by mutating commands) |

Supported IDs: `apt`, `dnf`, `pacman`, `paru`, `brew`, `flatpak`, `nix`, `npm`. Empty lists or empty comma-separated items are rejected before running any backend.

`--parallel` is off by default so Ctrl+C cancels only what has started; when enabled, results still print in manager order as each finishes.

`plan` and `upgrade --dry-run` run outdated inventories only—dependency resolution, replacements, removals, and conflicts happen later in the native upgrade command (review prompts carefully, especially APT `full-upgrade`).

### Check and upgrade backends

| Manager | Outdated check | Upgrade |
|---|---|---|
| `apt` | `apt list --upgradable` | `apt -o APT::Update::Error-Mode=any update`, then `apt full-upgrade` |
| `dnf` | `dnf check-update` | `dnf upgrade --refresh` |
| `pacman` | `checkupdates --nocolor` if installed, else cached `pacman -Qu` | `pacman -Syu` |
| `paru` | `paru -Qu` (configured scope) | `paru -Syu` |
| `brew` | `brew outdated` | `brew upgrade` |
| `flatpak` | `flatpak remote-ls --updates --all` | `flatpak update` |
| `nix` | `npkg outdated` | `npkg upgrade` |
| `npm` | `npm outdated -g --depth=0 --json=false --parseable=false --color=false` | `npm update -g` |

- **Privilege rules:** `upkg` never auto-confirms native prompts (`-y`, `--noconfirm`) or injects `sudo` implicitly. `apt`, `dnf`, and `pacman` upgrades require root or `--sudo`. `paru` also requires `--sudo` opt-in but runs unprefixed so Paru manages elevation. `brew` and `npm` always run unprefixed (an unwritable npm prefix prints a user-space setup hint).
- **APT:** Inventories use existing local metadata. Upgrades treat any `apt update` repository error as fatal and stop before `full-upgrade`.
- **DNF:** Supports DNF4 and DNF5 (treating exit `100` as updates available). Successful queries drop DNF5's `Updating and loading repositories:` progress block from stderr; failed queries keep all lines.
- **Pacman and Paru:** Pacman prefers `checkupdates` (refreshing a private temporary DB; failures stay failures with no silent fallback). Without it, cached `pacman -Qu` is labelled as cached. Paru honors its `paru.conf` scope (`Mode`, `AurOnly`, `RepoOnly`, `Devel`) and labels repo data as cached; run `checkupdates` directly for a separate fresh repo check (never `pacman -Sy` alone).
- **Flatpak:** `--all` includes extension and secondary-architecture update refs using your default user/system scope.
- **npm:** Overrides inherited JSON/parseable settings to get an uncolored table. Exit `1` with a valid table and only warnings/notices counts as updates available; errors remain failures.
- **Nix:** Embedded rich drift tables render under the Nix section heading. Outdated/plan requires `jq`; upgrade does not; cleanup requires `nix-collect-garbage`.

Native contracts: [DNF4 reference](https://dnf.readthedocs.io/en/latest/command_ref.html), [DNF5 manual](https://dnf5.readthedocs.io/en/latest/dnf5.8.html), [Paru manual](https://github.com/Morganamilo/paru/blob/master/man/paru.8), [checkupdates manual](https://man.archlinux.org/man/checkupdates.8.en).

### Search behavior

Search accepts multiple query words and merges results into one table (`manager`, `package`, `version`, `description`):

```zsh
upkg search ripgrep
upkg search ripgrep --only=nix
upkg search ripgrep viewer --only=brew,npm
```

- **Formatting:** Rich tables middle-truncate long package names, end-truncate versions and descriptions (word-aware for descriptions; wide terminals fit Nix date versions), and sanitize control sequences. Plain output keeps every cell whole.
- **Diagnostics:** Native warnings and errors stay on stderr and never become table rows. DNF, Arch, and npm run uncolored in parseable formats.
- **Nix:** Works directly whenever `nix` is installed (no need to run `npkg` first). Strips the `legacyPackages.<system>.` prefix so names match `npkg add`, passes `--quiet`, and hides `evaluation warning:` noise on successful/empty searches (failed searches keep all stderr; see [Nix logging options](https://nix.dev/manual/nix/2.34/command-ref/new-cli/nix3-search.html#logging-related-options)).
- **Homebrew:** Queries formulae and casks separately and caps follow-up metadata lookups at 50 each (printing a cap warning on very broad queries).
- **Failures & interrupts:** Other managers continue after a backend failure; Ctrl+C stops remaining managers while summarizing results already collected.

### Cleanup policy

`upkg clean` is mutating—preview first with `upkg clean --dry-run`.

| Manager | Unused phase | Cache or store phase |
|---|---|---|
| `apt` | `apt autoremove` | `apt autoclean` |
| `dnf` | `dnf autoremove` | `dnf clean all` |
| `pacman` | `pacman -Rs --` on `pacman -Qtdq` orphans | `pacman -Sc` |
| `paru` | `paru -c` | `paru -Sc` |
| `brew` | `brew autoremove` | `brew cleanup` |
| `flatpak` | `flatpak uninstall --unused --user`, then `--system` | Handled by uninstall pruning |
| `nix` | *(none)* | `nix-collect-garbage` |
| `npm` | Remove explicit keys from `npm cache npx ls` | `npm cache verify` |

- Uses manager-owned commands only—never deletes project files, user config, application data, or Nix profile generations (rollback history is preserved; Flatpak never passes `--delete-data`).
- Note that `dnf clean all` removes all cached metadata and RPMs (including valid ones), so later DNF runs must re-download them.
- `--dry-run` uses safe unprivileged probes where supported and prints `would run` otherwise; it never calls `sudo` or requires `--sudo`.
- Flatpak updates and system cleanup may request authorization through polkit. User and system cleanup are attempted as separate phases.
- Older npm versions without `cache npx` still run `npm cache verify` and report a partial result.

### Results and exit status

Ordinary backend failures let other managers continue, while cancellation (`INT` `130`, `TERM` `143`, `HUP` `129`) stops remaining managers/phases and still prints a summary. Any `partial`, `failed`, or `blocked` selected backend causes `upkg` to return nonzero.

| State | Meaning |
|---|---|
| `up to date` | Complete outdated check found no changes |
| `updates available` | Complete outdated check found changes |
| `upgraded` | Upgrade succeeded |
| `cleaned` | Every requested cleanup phase succeeded |
| `planned` | Cleanup preview completed |
| `partial` | Some phases succeeded and others failed |
| `cancelled` | Interrupted; remaining operations were stopped |
| `failed` | Required work or preview probe failed |
| `blocked` | Missing `--sudo` authorization or required capability |
| `skipped` | Excluded by `--only` or `--skip` |

Query diagnostics stay on stderr; a warning alone never counts as an update, and Arch status-1 checks with diagnostics remain failures.

### Elapsed time

Every package action prints per-manager and total elapsed time (using Zsh's `zsh/datetime` wall clock, loaded lazily on first use). `upkg help` and `upkg managers` print no timing.

```text
Summary:
  apt: upgraded | elapsed 1m 42.3s
  brew: failed - brew upgrade failed | elapsed 4.7s
  npm: skipped | not run
Total elapsed (upgrade): 1m 47.2s
```

| Invocation | Total label |
|---|---|
| `upkg`, `outdated`, `check`, `list` | `outdated` |
| `upkg plan`, `--dry-run`, `upgrade --dry-run` | `plan` |
| `upkg upgrade`, `up`, `update` | `upgrade` |
| `upkg clean` | `clean` |
| `upkg clean --dry-run` | `clean preview` |
| `upkg search <query>` | `search` |

Each manager's duration runs from dispatch to completion (including network waits, native confirmation prompts, and password entry); the total covers detection through rendering (so with `--parallel`, rows overlap and the total is close to the slowest manager). After Ctrl+C, completed and interrupted managers keep their times and the total ends in `so far`. Durations round to tenths (`<0.1s`, `2.4s`, `1m 02.4s`, `1h 02m 03.4s`). If the wall clock is unavailable or steps backward, package work continues and affected values show `elapsed unavailable`.

### Examples

```zsh
upkg
upkg search ripgrep
upkg search ripgrep --only=nix
upkg managers
upkg managers --only=npm,flatpak
upkg plan --only=brew,npm
upkg upgrade --sudo --only=apt
upkg clean --dry-run
upkg clean --only=brew,npm
upkg clean --sudo --only=apt
```

## Nix profile manager: npkg

`npkg` is defined only when `nix` is installed. It requires a modern Nix CLI supporting `nix profile add` and `nix profile upgrade --all` and enables `--extra-experimental-features "nix-command flakes"` automatically.

### Commands

| Command | Behavior |
|---|---|
| `npkg add <pkg ...>` / `install` / `i` | Add packages |
| `npkg add` | Open the install picker |
| `npkg find [--] [query ...]` / `pick` / `fzf` | Open a seeded install picker |
| `npkg search <query>` / `s` | Plain nixpkgs search |
| `npkg list` / `ls` | Compact `NAME VERSION ATTRIBUTE` table (when `jq` is present) |
| `npkg remove <pkg ...>` / `rm` / `uninstall` / `delete` | Remove profile elements |
| `npkg remove` | Open the removal picker |
| `npkg outdated` / `check` / `diff` | Compare installed and evaluated outputs |
| `npkg refresh` | Rebuild the nixpkgs attribute cache |
| `npkg upgrade [pkg ...]` / `up` / `update` | Upgrade all or selected elements |
| `npkg help` | Show help |

- **Argument expansion & passthrough:** Bare `add` names expand to `nixpkgs#<name>`, while flake refs and paths pass through. If any `add` argument starts with `-`, all arguments pass straight to `nix profile add` (so write full installables like `nixpkgs#bat` alongside `--priority` or `--file`).
- **Helper `--help`:** `refresh`, `outdated`/`check`/`diff`, and `find`/`pick`/`fzf` handle `-h`/`--help` before touching Nix or caches. `refresh` and `outdated` take no operands; `find` accepts `--` to search for literal `-h`/`--help`. Native passthrough subcommands forward flags directly to `nix`.
- **`npkg list`:** Bare `npkg list` prints a compact table when `jq` is installed and the profile JSON decodes cleanly; any argument (`npkg list --profile ...`), missing `jq`, or decode error falls back to native `nix profile list`.

### Picker cache and dependencies

`npkg refresh` and `npkg outdated` require `jq`. Interactive `add`, `find`, and `remove` also require a terminal and supported `fzf`.

- The attribute index lives in `${XDG_CACHE_HOME:-$HOME/.cache}/npkg/` (falling back to `$HOME/.cache` if `XDG_CACHE_HOME` is relative) and auto-refreshes after 24 hours when using the `add` or `find` picker (`remove` reads installed profile JSON directly).
- Refreshes publish atomically via temporary files. If a refresh fails (e.g., offline), the `add` and `find` pickers warn and fall back to the existing cache, failing only if none exists.
- Tab completion reads any existing cache offline and never triggers Nix. Multi-select pickers use Tab to mark packages and show a live selection count in the footer.

### Outdated semantics

`npkg outdated` checks every active profile element (including custom flakes; explicitly inactive elements are excluded) by comparing its installed store-path set against the currently evaluated output set:

| State | Meaning |
|---|---|
| `current` | Installed and evaluated output sets match |
| `change available` | Output sets differ (upgrade, downgrade, rebuild, or input change) |
| `unknown` | Profile data or evaluation is incomplete |

- Display versions are informational only and never determine drift. Pinned flake references remain `current` because `npkg upgrade` cannot advance a pin; reinstall from an unlocked ref to unpin.
- Active store-path-only or unevaluable entries report `unknown` (returning nonzero and a partial summary). Malformed profile JSON is an error.
- Evaluations run with up to 8 parallel workers while keeping plain results in profile order. Rich output shows changed and unknown rows first (trimming only `current` rows on short terminals with a `+N current not shown` note).
- Captured queries run in isolated `setsid` sessions verified via Linux `/proc` so `INT` (`130`), `TERM` (`143`), and `HUP` (`129`) cleanly stop owned evaluation workers and remove temporary files without touching unrelated background jobs. Shared Nix daemon processes and deliberately detached children stay outside that boundary.

## Gotchas and safety boundaries

1. **Fixed install path:** `init.zsh` loads `$HOME/.config/zsh/*.zsh`. Move or symlink there, and verify with `zdoctor`.
2. **Source order matters:** Source this layer after Oh My Zsh or other frameworks when shared aliases should win.
3. **Native file semantics:** `cat`, `mkdir`, `cp`, `mv`, and `rm` are never redefined; use `bcat` for highlighted viewing.
4. **Dotfiles in globs:** Ordinary globs exclude dotfiles (`GLOB_DOTS` is off; use `*(D)` explicitly), whereas `ff` and `dusage` include hidden entries by design (`ff` still skips `.git` unless given `--no-ignore`).
5. **History spacing is not secret storage:** Leading-space history (`HIST_IGNORE_SPACE`) avoids saving a line locally but does not hide process arguments or terminal capture.
6. **Global aliases are opt-in:** Undefined unless `ZSH_GLOBAL_ALIASES=1` is exported before startup. Once enabled, quote literal tokens like `'H'` or `'G'`.
7. **Empty `PATH` entries:** `path` preserves empty components because Zsh resolves them as the current directory.
8. **Completion requires `compinit`:** Without `compdef`, custom completions stay silent; `zdoctor` flags this.
9. **fzf floor is 0.68.0+:** Older or prerelease builds disable all fuzzy pickers (plain `zhelp` still works).
10. **Session-only theme switching:** `ztheme use` affects only the current shell and `ztheme export` never edits `~/.zshrc`. Prompts, tmux, editors, `bat`, Git, and `LS_COLORS` are not themed here.
11. **Non-destructive pickers:** Ctrl+R and `zhelp` insert into the command buffer for editing; Escape/Ctrl+C never mutates state.
12. **`fkill` defaults to `SIGTERM`:** Use `fkill 9` only when graceful termination fails.
13. **CGM is startup-optional and shell-scoped:** Installing `secret-tool` mid-session requires restarting the shell. `cgm env`/`unset`/`delete` must run directly in the shell (not in a subshell or pipe), and deleting a secret cannot revoke copies already inherited by running children.
14. **Package previews can touch caches/network:** `upkg` inventories, searches, plans, and `--dry-run` previews never install or remove packages, but native queries may contact the network or write metadata.
15. **`--sudo` never auto-confirms:** Native package-manager and polkit prompts remain authoritative.
16. **Inventory vs transaction:** APT and Paru inventories read cached metadata; native upgrades resolve actual transactions. `npkg outdated` compares output identity, not version numbers.
17. **Partial package results return nonzero:** Any partial, failed, or blocked `upkg` backend—or any `unknown` `npkg` row—returns nonzero.
18. **Rich output is for humans:** Pipe output, set `NO_COLOR=1`, or use `--plain` for scripts.
19. **GNU/Linux only:** `ss`, GNU flags, Linux `/proc`, and sysfs paths are required; macOS and BSD are unsupported.
20. **External network endpoints:** `weather` contacts `wttr.in`, `myip` contacts `ifconfig.me`, and `headers` contacts the given URL.
21. **Non-interactive automation:** Aliases and functions are interactive features; scripts should call binaries directly or explicitly source `init.zsh` inside Zsh.
22. **Clean streams & leading dashes:** Errors stay on stderr; file, directory, and search helpers safely handle leading-dash inputs (use `--` to end options).

## Maintenance and verification

### Documentation ownership

| Surface | Owns |
|---|---|
| `README.md` | Purpose, five-minute setup, requirements summary, and links |
| `GUIDE.md` | Complete user reference: behavior, examples, dependencies, safety boundaries, and gotchas |
| `lib/command-registry.zsh` | Shared terse command records (summary, usage, editable example, dependency label) |
| `lib/help-catalogue.zsh` | `zhelp` command, matching, interactive palette, and live availability checks |
| `lib/tips-catalogue.zsh` | Short, actionable reminders for user-facing actions only |

Completed specs, plans, and audits live in Git history; keep current behavior here and update every affected surface when user-facing behavior changes. See [`AGENTS.md`](./AGENTS.md) for companion website (`zsh-web`) compatibility rules.

### Editing rules

- Startup-time tool checks use `(( $+commands[tool] ))`; checks inside function bodies use `command -v ... >/dev/null 2>&1` so `PATH` changes and test stubs work.
- Keep external integrations guarded with clean fallbacks, `50-completion.zsh` lightweight, and `80-tips.zsh` hook-free.
- Never add a plaintext `cgm` fallback, value-retrieving completion, or `eval`-based secret export.
- Treat changes in `20-aliases.zsh` as high impact; preserve native semantics for destructive file commands.
- Regenerate Unicode width intervals with `python3 scripts/generate-width-data.py` when updating Unicode data.

### Required checks

Run the full ordered test suite after edits:

```sh
zsh scripts/run-tests.zsh
```

`scripts/run-tests.zsh` runs syntax checks across all modules/helpers/scripts, all Zsh regression suites, PTY suites (for real `fzf`, UI rendering, previews, `upkg` timing/parallelism, and `cgm` interrupts when `python3` and `fzf` are available), and the fixed-install-path smoke test. CI (`.github/workflows/checks.yml`) runs both the core suite and a dedicated real-fzf matrix job against supported fzf releases. `skills-lock.json` tracks maintainer skill provenance only and is not a runtime dependency.

Optional host checks and benchmarks (never pass/fail CI gates):

```sh
$HOME/.config/zsh/scripts/check-deps.sh
zsh scripts/benchmark-startup.zsh [iterations]
python3 scripts/benchmark-workloads.py --workload parser --size 1000 --baseline-ref HEAD
```

- `scripts/benchmark-startup.zsh` measures warm command and interactive startup using a temporary history file.
- `scripts/benchmark-workloads.py` times synthetic helper and startup workloads in isolated environments (supports `--baseline-ref`, `--output`, and `--self-test`).
- For a stable-release manual QA pass, use the gitignored `qa-features.csv` checklist described in [`AGENTS.md`](./AGENTS.md).
