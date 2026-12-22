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

**For a release tag**, the first line is `HEAD detached at v...` or `Not currently on any branch.` A clone of a tag has no active branch. Thus `git pull` does not operate. Select the new tag:

```sh
git -C "$HOME/.config/zsh" fetch --tags
git -C "$HOME/.config/zsh" tag --list 'v*' --sort=-v:refname | head -n 1
```

The last command prints the newest tag. Use that tag in this command:

```sh
git -C "$HOME/.config/zsh" checkout v2026.12.22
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
| fzf cache | `${XDG_CACHE_HOME:-~/.cache}/zsh/fzf/` | Delete the `fzf` directory. Keep the other files in `zsh/`, because different software can use them. |
| zoxide cache | `${XDG_CACHE_HOME:-~/.cache}/zsh/zoxide/` | Delete the `zoxide` directory only. |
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

A workspace is a directory that has a name in `zwork`. Use the same short name on each machine. On each computer, go to the project checkout and run `zwork save app` one time. Then use these commands from a different directory:

```zsh
zwork list                 # show the paths and find missing directories
zwork run app git status   # run a command there and stay in the current directory
zwork run app make test    # run the tests of the project, if it has this target
zwork go app               # go to the checkout
zwork --pick app           # start the picker with a part of a name or path
zwork path app             # print only the path, also if the directory is missing
zwork check                # report missing directories; returns 1 if there is one
```

**Lists.** `zwork` without arguments is the same as `zwork list`. Rich output puts the names in a column and shows `[missing]` for a missing path. `check` also shows how many directories are available. Plain output has the full name, a tab and the absolute path on each line. For a long path, use `zwork path NAME`. If a subcommand or a name has an incorrect letter, `zwork` can suggest a name.

**Picker.** `zwork --pick` shows all workspaces. If you give a query, the picker starts with it. Press Ctrl+U to clear the query, Enter to go to the workspace, or Escape to stay in the current directory. The picker operates only in an interactive terminal with a [supported fzf version](#fzf-requirement-and-startup). The other subcommands do not use fzf.

**Run.** `zwork run` starts a subshell, goes to the directory and runs the command with its arguments. It returns the exit status of the command. Use quotes as usual. Your shell expands globs and applies redirections before the command runs. Run a build only in a checkout that you trust.

If the location of a project is the same on all machines, add it to [workspaces.conf](./workspaces.conf) and commit the file. The entry `shell` is an example. It points to this repository.

```text
shell .config/zsh
app projects/My App
```

These rules apply to each line:

- A line has a name, a space or tab, and a path.
- A name starts with an ASCII letter or digit. It can also contain dots, underscores and hyphens.
- A path is absolute, or relative to the home directory.
- Do not put quotes around spaces in a path. Shell variables, tildes and command substitutions have no special effect.
- `zwork` ignores empty lines and lines that start with `#`.
- If a line is not valid, `zwork` stops and shows its location.

`zwork save NAME` adds the current directory to `~/.config/zsh/workspaces.local.conf`. Git ignores this file. `zwork` loads it last. Thus a local name has priority over a shared name. In one file, the last definition has priority.

`save` does not replace a local name and does not write through a symlink. To change or remove a local name, edit the file. The next `zwork` command uses the change. These files contain only names for directories that exist. You must clone or copy the projects separately.

To compare two setups, save a snapshot on one machine. Copy it to the other machine with your usual tool.

```zsh
zmachine snapshot > ~/laptop.txt
# On the other machine
zmachine compare ~/laptop.txt
```

- `zmachine` and `zmachine show` print a summary. It contains the OS type, architecture, Zsh version, Git revision of the configuration, active themes, available tools and missing tools. The list shows alternatives such as `fd` and `fdfind` separately. The revision is `HEAD` and does not include local edits. To examine the integrations, use [zdoctor](#zdoctor).
- `zmachine snapshot` prints sorted `key=value` lines. They do not contain host names, workspace paths or credentials. The command only examines if each tool is available. It does not read the versions of the tools or connect to other machines. Read the list of software before you share it.
- `zmachine compare FILE` prints the saved values with `-` and the current values with `+`. The exit status is 0 for no difference, 1 for differences and 2 for invalid input. A snapshot with a different format is invalid input.

### General helpers

| Command | Function |
|---|---|
| `extract [--keep] [--destination <dir>] <archive>` | Extract a supported archive |
| `mkcd <dir>` | Make a directory and go into it |
| `ff [--pick] [options] <pattern> [path]` | Find files by name without regard to letter case. `--pick` opens a match. |
| `ft [--pick] [options] <pattern> [path]` | Search text in files. `--pick` opens a match at its line. |
| `peek <file>` | Show the first 200 lines with `bat`, `batcat` or `sed`. For a longer file, a message goes to standard error. |
| `headers <url>` | Follow the redirects and print the HTTP response headers |
| `weather` | Print the default forecast from `wttr.in` through HTTPS |
| `fanprofile` | Show the performance profile from Linux ACPI or the ASUS fan interface |
| `dusage [path] [count]` | Show the size of each entry in a directory, the largest first (default count: 20) |
| `bigfiles [path] [count]` | Show the largest files in a directory and its subdirectories (default count: 20) |
| `ports [port\|process]` | Show the listening sockets and the processes that use them |
| `myip` | Show the public IPv4 or IPv6 address through HTTPS |
| `path` | Print the entries of `PATH`, also the empty entries |
| `croot` | Go to the root directory of the current Git repository |
| `gitcount` | Count commits by contributor, without merge commits |
| `fkill [--all] [signal]` | Select processes and send them a signal (default: `SIGTERM`) |
| `fbr [query]` | Select a Git branch, then go to its worktree or check it out |
| `zdoctor [--network] [--secrets]` | Find problems in the setup and the integrations |

**These rules apply to all functions of this configuration:**

- Each function accepts `-h` and `--help`. The help text explains each option.
- For incorrect usage, the exit status is usually 1. For `zwork` and `zmachine`, it is 2.
- An error message starts with the name of the command in lowercase letters. The messages of the shared fzf check start with `zsh config:`.
- `extract`, `ff`, `ft`, `fkill`, `fbr`, `zhelp`, `zdoctor` and `tips` print a short error message for an unknown option. It has a `Usage:` line and refers to `--help`. It can also suggest an option after `Did you mean:`.
- Without arguments, `ztheme`, `npkg` and `cgm` print the usage text to standard output and return 0.
- In `extract`, `ff` and `ft`, `--` ends the options.
- `headers`, `myip` and `weather` have a maximum time of 5 seconds to connect and 15 seconds in total. To change these times, set `ZSH_HTTP_CONNECT_TIMEOUT` and `ZSH_HTTP_MAX_TIME` to positive integers.

#### extract

`extract` supports these file types:

```text
.tar.gz  .tar.bz2  .tar.xz  .tar.zst  .tar.lzma  .tar.lz  .tar
.tbz  .tbz2  .tgz  .txz  .tzst
.zip  .rar  .7z
.gz  .bz2  .xz  .lzma  .zst  .Z
```

The letter case of the suffix is not important. The exception is `.Z`, which must be uppercase.

**Caution:** By default, `extract` removes a single `.gz`, `.bz2`, `.xz`, `.lzma` or `.Z` file after a successful decompression. It keeps archives and `.zst` files.

- `--keep` (`-k`) keeps the compressed file.
- `--destination <dir>` (`-C`) extracts into a directory that exists.
  - For a single compressed file, such as `.gz`, it keeps the input. It does not replace a file in the destination. The new file has the same permissions as the input.
  - **Caution:** For an archive, such as `.tar.gz` or `.zip`, there is no such protection. `tar` replaces files that have the same name and does not ask. Other archive tools can ask you first.
- For a suffix with uppercase letters, such as `.Xz` or `.BZ2`, `extract` removes the suffix itself. It does not replace an output file that exists. If the input is a symlink, use `--destination`.
- `extract` looks for the necessary tool when you run it. For `.7z`, it tries `7z`, `7zz` and then `7za`.
- If a file name starts with `-`, put `--` before it.

#### ff and ft

**`ff`** uses `fd`, then `fdfind`, then `find`. It looks for the pattern in all parts of a name and ignores letter case. By default, it includes hidden entries and follows symlinks. It does not search `.git` directories, unless the search path is `.git`.

```text
--hidden, --no-hidden   Include or do not include hidden entries
--follow, --no-follow   Follow or do not follow symlinks
--no-ignore             Include .git directories. With fd, also include ignored files
--pick                  Select a match in a picker
```

If `ff` uses `find`, `--no-ignore` prints a message, because `find` does not read ignore files. The output has the same path type that you typed, relative or absolute. `ff` prints each result immediately. If there is no match, it returns 1.

**`ft`** uses `rg`. If `rg` is not installed, it uses recursive `grep -E`, which does not search binary files. By default, `rg` does not search hidden or ignored files and does not follow symlinks. `grep` always searches hidden and ignored files, and prints a message if an option has no effect.

```text
--hidden             Include hidden files
--no-ignore          Include ignored files
--follow             Follow symlinks
-F, --fixed-strings  Use the pattern as literal text
-i, --ignore-case    Ignore letter case
-w, --word-regexp    Find whole words only
--pick               Select a match in a picker
```

Tab completes a file or a directory as the search path. Without `--pick`, the errors and the exit status come directly from `rg` or `grep`.

**`--pick`** completes the search first. Then it opens a picker with a preview. If there is no match, it prints `<cmd>: no matches for '<pattern>'` and returns 1. In that case, it does not open fzf.

- The selected file opens in `$VISUAL`, or in `$EDITOR` if `$VISUAL` is not set. If no editor is set, the command prints `path` or `path:line`.
- `ft --pick` opens the file at the correct line. The argument depends on the editor:

```text
vi, vim, nvim, nano, emacs, micro   +<line>
code, cursor, codium                --goto file:line
hx, zed, subl                       file:line (only the file name, if it contains ":")
```

- Escape opens no file and returns 0.
- `ft --pick` ignores the messages of `rg` about binary files. It keeps the matches with a line number, also those that come before a NUL byte. If there is only a message, the result is "no matches".
- The two pickers do not accept a newline in a file name. `ft --pick` also does not accept a tab in a file name. Tabs in the text of a file are permitted, and you can search all columns.
- `rg` or `grep` can report a search error (status 2) and also give valid matches. Then `ft --pick` shows the error, tells you that the results are not complete and opens the picker. If there are no matches, it returns the search error.
- An interruption or an invalid result stops the picker. For `ff --pick`, each search error stops the picker.

```zsh
ff --no-ignore config .
ff --pick config .
ft --hidden --no-ignore -F 'a.b' src
ft -w -i port README.md   # find Port, but not ports or report
ft --pick TODO src
extract --keep -- file.gz
```

#### fanprofile

`fanprofile` reads `/sys/firmware/acpi/platform_profile`. On older ASUS and TUF laptops, it reads `/sys/devices/platform/asus-nb-wmi/fan_boost_mode`:

| Value | Profile |
|---|---|
| `0` | `normal` |
| `1` | `overboost` |
| `2` | `silent` |

The command only reads the profile. It does not change it.

#### dusage, bigfiles, and path

- `dusage [path] [count]` shows the entries of one directory, also the dotfiles. The default count is 20. If an entry uses less than 1% but more than zero, the output is `<1%`.
- `bigfiles [path] [count]` also searches the subdirectories. The default count is 20. In rich output, the bars compare the files with the largest file in the list. Rich output shows paths relative to the path that you typed. Plain output shows absolute paths for scripts.
- If one of these commands cannot read an entry, it shows the available results. It also shows a warning that the scan is not complete, the number of errors and the first error. Rich output has a `Scan errors` row. Plain output writes to standard error. The exit status is not zero.
- `path` keeps empty `PATH` entries, which mean the current directory. Rich output shows them as `.` and plain output shows an empty line. Rich output also shows `(duplicate of #N)` in a weak color for an entry that occurs again.

#### ports and myip

- `ports [port|process]` uses `ss -tulnp`. It shows TCP before UDP and sorts by port. A number finds only that port. Other text finds process names. If there is no result, the exit status is 1.
- In rich output, `ports` shows equal rows, such as `SO_REUSEPORT` sockets, one time with a `×N` label. If you do not have permission to see a process, its name is `-`. Then the output suggests `sudo ss -tulnp`. Plain output keeps the columns of `ss`, with TCP first.
- `myip` sends a request to `https://ifconfig.me/ip`. It makes sure that the response is an IPv4 or IPv6 address. If a login page or a different response comes back, it shows an error message.

#### fkill and fbr

**`fkill [--all|-a] [signal]`** operates only in an interactive terminal. The default signal is `SIGTERM` (`15`). You can give a number or a name, such as `15`, `-15`, `TERM` or `SIGTERM`. It shows only your processes, unless you use `--all`.

`fkill` sends `SIGTERM` to one process immediately. For `SIGKILL` (`9`), or for more than one process, it shows the processes and the signal and asks for a confirmation. It does not use `sudo` or a different method to get more privileges.

```zsh
fkill
fkill SIGTERM
fkill 9
fkill --all 15
```

**`fbr [query]`** shows the local and remote branches, with the newest commit first. The preview shows the log. Ctrl+P hides or shows it. If the repository has no branches, `fbr` returns 1 and does not open fzf.

- `*` shows the current branch. `[WT]` shows a local branch that is checked out in a different worktree.
- If you select a branch with `[WT]`, `fbr` goes to that worktree. If you select a remote branch, it goes to the worktree only if the local branch tracks that remote branch.
- If you select a different local branch, `fbr` switches to it.
- If you select a remote branch and there is no local branch with the same name, `fbr` makes a tracking branch.
- If a local branch with the same name tracks a different branch, `fbr` does not switch. It prints three safe `git switch` commands that you can use.
- `fbr` does not show the symbolic `HEAD` names of remotes. It shows true branches with a name such as `*/HEAD`.

## Credential manager: cgm

`cgm` is defined only when `secret-tool` is installed at startup. It stores values of one line in Linux Secret Service. It exports a value into the current shell only when you ask for it.

### Commands

| Command | Behavior |
|---|---|
| `cgm set <name>` | Ask for a value and store or replace the credential. The input is not visible. |
| `cgm list` | Show the saved names. It does not read the values. |
| `cgm status` | Show the saved names, and if each name is exported in this shell |
| `cgm check` | Ping Secret Service. It does not read the values. |
| `cgm env <name ...>` | Load the selected credentials into this shell |
| `cgm env --all` | Load all credentials in the catalogue into this shell |
| `cgm unset <name ...>` | Remove the variables from this shell only |
| `cgm delete <name ...>` | Delete the stored values and remove the variables from this shell |
| `cgm help` | Show a short help text |

- A name must agree with `[A-Z_][A-Z0-9_]*`. Use the name that your tools read, for example `OPENAI_API_KEY`.
- `cgm env` accepts only usual scalar parameters. It does not accept special, read-only, non-scalar or formatted parameters. Thus it cannot replace `PATH`.
- `unset` and `delete` also do not change special, read-only or non-scalar parameters.

### Storage and secrecy

- `secret-tool` gets each value through hidden input, not through command arguments. `cgm` does not store a value as plain text.
- `cgm` adds a name to the catalogue only after `secret-tool` is successful. Thus an interrupted `cgm set` does not add an incorrect entry.
- These actions do not read or show the values: the startup of `62-cgm.zsh`, `cgm list`, `cgm status`, `cgm check`, `cgm help` and Tab completion.
- The catalogue contains only names. It is in `${XDG_DATA_HOME:-$HOME/.local/share}/cgm/entries/`. The directories have the mode `0700`. The empty files have the mode `0600`. If `XDG_DATA_HOME` is a relative path, `cgm` uses `$HOME/.local/share`.
- `cgm env` stops the Zsh `xtrace` option while it operates, and then restores it. `cgm env --all` reads and validates all values before it exports the first value.
- `cgm status` reads only the metadata of the shell parameters. It does not compare the values with Secret Service.
- `cgm check` uses `gdbus` and `Peer.Ping` to make sure that the service responds. It does not unlock or search the service.

### Shell scope

A loaded variable is available only in the current shell and in child processes that start later. It is not available in other terminals, in parent shells or in processes that already run.

`cgm env`, `cgm unset` and `cgm delete` do not operate in a pipeline, a command substitution or a subshell.

It is possible that `cgm delete` deletes a stored credential but cannot remove the shell variable. Then it shows the name of that variable, and the exit status is not zero.

## Package manager: upkg

`upkg` finds the installed package managers each time you run it. It gives you one interface to find updates, search, upgrade and clean up packages. Checks, searches, plans and cleanup previews do not install or remove packages. But the package managers can connect to the network or update their caches.

### Detection

The default sequence of the active managers is:

1. The first available system package manager: `paru`, then `pacman`, then `apt`, then `dnf`
2. `brew`
3. `flatpak`
4. Nix, through `npkg`
5. Global `npm`

If there is more than one system package manager, the others are alternates. `upkg managers` shows them. To use an alternate, give its ID with `--only <id>`.

### Commands

| Command | Behavior |
|---|---|
| `upkg` | Show the available updates |
| `upkg outdated` / `check` / `list` | Show the available updates, the same as `upkg` |
| `upkg search <query>` | Search the selected managers |
| `upkg plan` | Show the available updates. It does not calculate the full upgrade. |
| `upkg upgrade` / `up` / `update` | Upgrade the packages of the selected managers |
| `upkg clean` | Remove unused packages and the caches of the managers |
| `upkg managers` | Show the active managers and the alternates |
| `upkg help` | Show the help text |

For an unknown command or option, `upkg` prints a short message to standard error and returns 1. The message has a `Usage:` line and refers to `upkg --help`. It can also suggest a name after `Did you mean:`. For an unsupported manager ID, it shows the supported IDs and the managers on this machine.

### Flags

| Option | Behavior |
|---|---|
| `--only <ids>` / `--only=<ids>` | Use only these manager IDs, in the given sequence. Put commas between them. |
| `--skip <ids>` / `--skip=<ids>` | Do not use these manager IDs. Put commas between them. |
| `--sudo` | Authorize system upgrades or cleanup with root privileges |
| `--dry-run` | Show the updates for `upgrade`, or preview `clean` |
| `--parallel` | Run the queries of `outdated`, `plan` and `search` at the same time. It has no effect on commands that change packages. |

The supported IDs are `apt`, `dnf`, `pacman`, `paru`, `brew`, `flatpak`, `nix` and `npm`. If a list is empty or has an empty item, `upkg` stops before it starts a manager.

By default, `--parallel` is off. Then Ctrl+C cancels only the manager that runs, and the others do not start. With `--parallel`, `upkg` prints each result as soon as possible, but always in the sequence of the managers.

`plan` and `upgrade --dry-run` only show the updates. The native upgrade command finds dependencies, replacements, removals and conflicts later. Read its questions carefully, especially those of APT `full-upgrade`.

### Check and upgrade backends

| Manager | Check for updates | Upgrade |
|---|---|---|
| `apt` | `apt list --upgradable` | `apt -o APT::Update::Error-Mode=any update`, then `apt full-upgrade` |
| `dnf` | `dnf check-update` | `dnf upgrade --refresh` |
| `pacman` | `checkupdates --nocolor` if it is installed, or cached `pacman -Qu` | `pacman -Syu` |
| `paru` | `paru -Qu` (with its configured scope) | `paru -Syu` |
| `brew` | `brew outdated` | `brew upgrade` |
| `flatpak` | `flatpak remote-ls --updates --all` | `flatpak update` |
| `nix` | `npkg outdated` | `npkg upgrade` |
| `npm` | `npm outdated -g --depth=0 --json=false --parseable=false --color=false` | `npm update -g` |

**Privileges**

- `upkg` does not answer the questions of a package manager. It does not add `-y` or `--noconfirm`.
- `upkg` uses `sudo` only if you give `--sudo`.
- `apt`, `dnf` and `pacman` upgrades must have root privileges or `--sudo`.
- For a `paru` upgrade, you must also give `--sudo`. But `upkg` starts `paru` without `sudo`, because `paru` gets the privileges itself.
- `brew` and `npm` always run without `sudo`. If you cannot write to the npm prefix, `upkg` tells you how to set a prefix in your home directory.

**APT.** The check uses the local metadata. If `apt update` reports an error in a repository, the upgrade stops before `full-upgrade`.

**DNF.** `upkg` supports DNF4 and DNF5. The exit status `100` means that updates are available. After a successful query, `upkg` removes the DNF5 progress text `Updating and loading repositories:` from standard error. After a failure, it keeps all lines.

**Pacman**

- `upkg` uses `checkupdates` if it is installed. This tool updates a private temporary database.
- If `checkupdates` fails, the check fails. `upkg` does not change to cached data.
- Without `checkupdates`, `upkg` uses `pacman -Qu` and shows that the data is cached.

**Paru**

- `paru` uses the scope in its `paru.conf` file (`Mode`, `AurOnly`, `RepoOnly` and `Devel`). `upkg` shows that the repository data is cached.
- For current repository data, run `checkupdates` directly. Do not run `pacman -Sy` alone.

**Flatpak.** `--all` includes updates for extensions and for other architectures. It uses your default user and system scope.

**npm.** `upkg` replaces the inherited JSON and parseable settings to get a table without color. If the exit status is `1`, but there is a valid table and only warnings or notices, updates are available. An error is a failure.

**Nix.** The rich table of the changes is below the Nix heading. `outdated` and `plan` use `jq`. `upgrade` does not use it. The cleanup uses `nix-collect-garbage`.

These are the native documents: [DNF4 reference](https://dnf.readthedocs.io/en/latest/command_ref.html), [DNF5 manual](https://dnf5.readthedocs.io/en/latest/dnf5.8.html), [Paru manual](https://github.com/Morganamilo/paru/blob/master/man/paru.8), [checkupdates manual](https://man.archlinux.org/man/checkupdates.8.en).

### Search behavior

A search can have more than one word. `upkg` puts all results in one table with the columns `manager`, `package`, `version` and `description`:

```zsh
upkg search ripgrep
upkg search ripgrep --only=nix
upkg search ripgrep viewer --only=brew,npm
```

- **Format:** In rich output, a long package name has `...` in the middle. A long version or description has `...` at the end, and a description stops between two words. A wide terminal shows the full Nix versions with a date. `upkg` replaces control characters. Plain output shows all text.
- **Messages:** The warnings and errors of the managers go to standard error. They do not become rows of the table. DNF, the Arch tools and npm run without color, in a format that `upkg` can parse.
- **Nix:** The search operates if `nix` is installed. You do not have to run `npkg` first.
  - `upkg` removes the prefix `legacyPackages.<system>.`. Then the names agree with `npkg add`.
  - `upkg` uses `--quiet`. It does not show `evaluation warning:` messages after a successful or empty search. After a failure, it keeps all messages. Refer to the [Nix logging options](https://nix.dev/manual/nix/2.34/command-ref/new-cli/nix3-search.html#logging-related-options).
- **Homebrew:** `upkg` searches formulae and casks separately. It gets the details of a maximum of 50 results for each type. If there are more results, it shows a message.
- **Failure:** If one manager fails, the others continue. Ctrl+C stops the remaining managers. The summary then shows the results that are available.

### Cleanup policy

**Caution:** `upkg clean` removes packages and caches. Run `upkg clean --dry-run` first.

| Manager | Unused packages | Cache or store |
|---|---|---|
| `apt` | `apt autoremove` | `apt autoclean` |
| `dnf` | `dnf autoremove` | `dnf clean all` |
| `pacman` | `pacman -Rs --` on the orphans from `pacman -Qtdq` | `pacman -Sc` |
| `paru` | `paru -c` | `paru -Sc` |
| `brew` | `brew autoremove` | `brew cleanup` |
| `flatpak` | `flatpak uninstall --unused --user`, then `--system` | The uninstall command includes this step |
| `nix` | *(none)* | `nix-collect-garbage` |
| `npm` | Remove the keys that `npm cache npx ls` shows | `npm cache verify` |

- `upkg` uses only the commands of the managers. It does not delete project files, user settings, application data or generations of a Nix profile. You can thus roll back a Nix profile. For Flatpak, it does not use `--delete-data`.
- `dnf clean all` removes all cached metadata and RPM files, also the valid ones. DNF must download them again later.
- `--dry-run` uses safe checks without root privileges if the manager supports them. If not, it prints `would run`. It does not use `sudo`, and `--sudo` is not necessary.
- Flatpak updates and the system cleanup can ask for authorization through polkit. The user cleanup and the system cleanup are separate steps.
- Older npm versions do not have `cache npx`. For these versions, `upkg` runs `npm cache verify` and reports a partial result.

### Results and exit status

If one manager fails, the others continue. If you cancel the command (`INT` `130`, `TERM` `143` or `HUP` `129`), the remaining managers and steps stop. `upkg` then also prints a summary. If the state of a selected manager is `partial`, `failed` or `blocked`, the exit status is not zero.

| State | Meaning |
|---|---|
| `up to date` | The check is complete and there are no updates |
| `updates available` | The check is complete and there are updates |
| `upgraded` | The upgrade was successful |
| `cleaned` | All cleanup steps were successful |
| `planned` | The cleanup preview is complete |
| `partial` | Some steps were successful and others failed |
| `cancelled` | A signal stopped the command, and the remaining steps did not run |
| `failed` | A necessary step or a preview check failed |
| `blocked` | `--sudo` or a necessary function is missing |
| `skipped` | `--only` or `--skip` excluded the manager |

The messages of a query stay on standard error. A warning alone does not count as an update. If an Arch check has the status 1 and also shows messages, it is a failure.

### Elapsed time

Each package command prints the elapsed time of each manager and the total time. `upkg` uses the clock from the Zsh module `zsh/datetime`, which it loads on first use. `upkg help` and `upkg managers` do not print a time.

```text
Summary:
  apt: upgraded | elapsed 1m 42.3s
  brew: failed - brew upgrade failed | elapsed 4.7s
  npm: skipped | not run
Total elapsed (upgrade): 1m 47.2s
```

| Command | Label of the total time |
|---|---|
| `upkg`, `outdated`, `check`, `list` | `outdated` |
| `upkg plan`, `--dry-run`, `upgrade --dry-run` | `plan` |
| `upkg upgrade`, `up`, `update` | `upgrade` |
| `upkg clean` | `clean` |
| `upkg clean --dry-run` | `clean preview` |
| `upkg search <query>` | `search` |

- The time of a manager starts when `upkg` starts it and stops when it is complete. It includes network delays, questions and password entry.
- The total time starts with the detection of the managers and stops after the output. With `--parallel`, the times of the managers overlap. Then the total is almost the same as the time of the slowest manager.
- After Ctrl+C, the completed and the interrupted managers keep their times. The total time ends with `so far`.
- The times have one decimal place: `<0.1s`, `2.4s`, `1m 02.4s` or `1h 02m 03.4s`.
- If the clock is not available or goes back, the package work continues. The related times show `elapsed unavailable`.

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

`npkg` is defined only when `nix` is installed. The Nix version must support `nix profile add` and `nix profile upgrade --all`. `npkg` adds `--extra-experimental-features "nix-command flakes"` automatically.

### Commands

| Command | Behavior |
|---|---|
| `npkg add <pkg ...>` / `install` / `i` | Add packages |
| `npkg add` | Open the picker to add packages |
| `npkg find [--] [query ...]` / `pick` / `fzf` | Open the same picker with a query |
| `npkg search <query>` / `s` | Search nixpkgs without a picker |
| `npkg list` / `ls` | Show a table with `NAME VERSION ATTRIBUTE`, if `jq` is installed |
| `npkg remove <pkg ...>` / `rm` / `uninstall` / `delete` | Remove packages from the profile |
| `npkg remove` | Open the picker to remove packages |
| `npkg outdated` / `check` / `diff` | Compare the installed and the evaluated outputs |
| `npkg refresh` | Build the cache of nixpkgs attributes again |
| `npkg upgrade [pkg ...]` / `up` / `update` | Upgrade all packages or the packages that you name |
| `npkg help` | Show the help text |

**Arguments of `add`**

- `npkg add` changes a name without a prefix to `nixpkgs#<name>`. For example, `bat` becomes `nixpkgs#bat`. It does not change flake references and paths.
- If an argument starts with `-`, `npkg` sends all arguments to `nix profile add` without a change. Then write the full name, for example `nixpkgs#bat`, together with `--priority` or `--file`.

**Help and options**

- `refresh`, `outdated`, `check`, `diff`, `find`, `pick` and `fzf` process `-h` and `--help` before they use Nix or a cache.
- `refresh` and `outdated` have no other arguments. In `find`, put `--` before the text `-h` or `--help` to search for it.
- The other subcommands send their options directly to `nix`.

**`npkg list`**

- `npkg list` without arguments prints a small table. For this, `jq` must be installed and the JSON data of the profile must be valid.
- If you give an argument, such as `npkg list --profile ...`, or if one of these conditions is false, it runs `nix profile list`.

### Picker cache and dependencies

`npkg refresh` and `npkg outdated` use `jq`. The pickers of `add`, `find` and `remove` also must have a terminal and a supported `fzf` version.

- The list of attributes is in `${XDG_CACHE_HOME:-$HOME/.cache}/npkg/`. If `XDG_CACHE_HOME` is a relative path, `npkg` uses `$HOME/.cache`.
- If the cache is older than 24 hours, the `add` and `find` pickers update it. `remove` does not use the cache. It reads the JSON data of the installed profile.
- An update writes temporary files first and then replaces the cache in one step. If the update fails (for example, without a network), the `add` and `find` pickers show a warning. Then they use the old cache. They fail only if there is no cache.
- Tab completion reads the cache if it exists. It does not start Nix.
- In a picker that accepts more than one package, Tab selects a package. The footer shows the number of selected packages.

### Outdated semantics

`npkg outdated` examines each active element of the profile, also custom flakes. It does not examine inactive elements. For each element, it compares the installed store paths with the outputs that Nix evaluates now:

| State | Meaning |
|---|---|
| `current` | The installed and the evaluated outputs are the same |
| `change available` | The outputs are different. The cause can be an upgrade, a downgrade, a rebuild or a changed input. |
| `unknown` | The profile data or the evaluation is not complete |

- The versions are only for your information. They do not control the state.
- A pinned flake reference stays `current`, because `npkg upgrade` cannot change a pin. To remove the pin, install the package again from a reference without a lock.
- An active element that has only a store path, or that Nix cannot evaluate, has the state `unknown`. The summary is then partial and the exit status is not zero. If the JSON data of the profile is not valid, the command fails.
- A maximum of 8 evaluations run at the same time. Plain output has the sequence of the profile. Rich output shows the changed and unknown rows first. On a short terminal, it removes only `current` rows and shows `+N current not shown`.
- Captured queries run in isolated `setsid` sessions. `npkg` uses Linux `/proc` to identify them. Thus `INT` (`130`), `TERM` (`143`) and `HUP` (`129`) stop the evaluations and remove the temporary files. They do not stop other background jobs. This control does not include the shared Nix daemon or child processes that intentionally detach.

## Gotchas and safety boundaries

1. **Fixed install path:** `init.zsh` loads `$HOME/.config/zsh/*.zsh`. Move the repository there or make a symlink there. Then run `zdoctor`.
2. **Sequence in `~/.zshrc`:** Source this configuration after Oh My Zsh or a different framework. Then its aliases have priority.
3. **Native file commands:** The configuration does not change `cat`, `mkdir`, `cp`, `mv` or `rm`. To see a file with syntax colors, use `bcat`.
4. **Dotfiles in globs:** A usual glob does not include dotfiles, because `GLOB_DOTS` is off. Use `*(D)` to include them. `ff` and `dusage` include hidden entries. But `ff` includes `.git` only with `--no-ignore`.
5. **A space does not hide a credential:** If a command starts with a space, Zsh does not save it in the history (`HIST_IGNORE_SPACE`). But other processes can see its arguments, and a record of the terminal can contain it.
6. **Global aliases are off by default:** They are defined only if you export `ZSH_GLOBAL_ALIASES=1` before startup. Then put quotes around text such as `'H'` or `'G'`.
7. **Empty `PATH` entries:** `path` shows empty entries, because Zsh reads them as the current directory.
8. **Completion uses `compinit`:** Without `compdef`, the completions of this configuration are not available and there is no message. `zdoctor` reports this condition.
9. **Minimum fzf version 0.68.0:** With an older version or a prerelease, all pickers are disabled. Plain `zhelp` continues to operate.
10. **Themes change only the session:** `ztheme use` changes only the current shell, and `ztheme export` does not edit `~/.zshrc`. The themes do not change prompts, tmux, editors, `bat`, Git or `LS_COLORS`.
11. **Pickers do not run commands:** Ctrl+R and `zhelp` put text on the command line, where you can edit it. Escape and Ctrl+C change nothing.
12. **`fkill` sends `SIGTERM` by default:** Use `fkill 9` only if the process does not stop after `SIGTERM`.
13. **`cgm` is optional and applies to one shell:**
    - If you install `secret-tool` during a session, restart the shell.
    - Run `cgm env`, `cgm unset` and `cgm delete` directly in the shell, not in a subshell or a pipe.
    - If you delete a credential, child processes that already run keep their copies.
14. **Package previews can use the network and caches:** `upkg` checks, searches, plans and `--dry-run` previews do not install or remove packages. But the package managers can connect to the network or write metadata.
15. **`--sudo` does not confirm a question:** You must answer the questions of the package manager and polkit.
16. **A list of updates is not the full upgrade:** The APT and Paru checks read cached metadata. The native upgrade command calculates the full change. `npkg outdated` compares outputs, not version numbers.
17. **A partial result is a failure:** If one `upkg` manager is partial, failed or blocked, the exit status is not zero. This is also true if one `npkg` row is `unknown`.
18. **Rich output is for people:** In a script, use a pipe, `NO_COLOR=1` or `--plain`.
19. **GNU/Linux only:** The configuration uses `ss`, GNU options, Linux `/proc` and sysfs paths. It does not support macOS or BSD.
20. **External network endpoints:** `weather` connects to `wttr.in`. `myip` connects to `ifconfig.me`. `headers` connects to the URL that you give.
21. **Scripts and automation:** Aliases and functions are for interactive use. In a script, call the programs directly, or source `init.zsh` in Zsh.
22. **Error output and names that start with `-`:** Errors go to standard error. The file, directory and search commands accept names that start with `-`. Use `--` to end the options.

## Maintenance and verification

### Documentation ownership

| Document | Content |
|---|---|
| `README.md` | Purpose, five-minute setup, summary of the requirements and links |
| `GUIDE.md` | Complete user reference: behavior, examples, dependencies, safety limits and precautions |
| `docs/style/ste100.md` | Writing guide for all text that a user can read |
| `lib/command-registry.zsh` | Short command records: summary, usage, example and dependency label |
| `lib/help-catalogue.zsh` | The `zhelp` command, its search, its picker and the availability checks |
| `lib/tips-catalogue.zsh` | Short tips for actions that a user can do |

Git history keeps the completed specifications, plans and audits. Keep the current behavior in this Guide. When behavior that a user sees changes, update each related document. For the rules about the website repository (`zsh-web`) and the releases, refer to [`AGENTS.md`](./AGENTS.md).

### Editing rules

- At startup, look for a tool with `(( $+commands[tool] ))`. In a function body, use `command -v ... >/dev/null 2>&1`. Then changes to `PATH` and the fake tools of the tests operate correctly.
- Put a guard and a clean fallback on each external integration. Keep `50-completion.zsh` small. Do not add hooks to `80-tips.zsh`.
- Do not add a plain-text fallback for `cgm`, a completion that reads values, or an export that uses `eval`.
- Be careful with `20-aliases.zsh`, because its changes have a large effect. Keep the native behavior of file commands that can remove data.
- When you update the Unicode data, make the width intervals again with `python3 scripts/generate-width-data.py`.
- Write all text in ASD-STE100. Refer to the [writing guide](./docs/style/ste100.md).

### Required checks

After you edit, run the full test suite:

```sh
zsh scripts/run-tests.zsh
```

`scripts/run-tests.zsh` does these checks:

- Syntax checks of all modules, helper files and scripts
- All Zsh regression suites
- PTY suites for real `fzf`, terminal output, previews, `upkg` times and parallel queries, and `cgm` interruptions. These suites run only when `python3` and `fzf` are available.
- The smoke test of the fixed install path

The CI (`.github/workflows/checks.yml`) runs the core suite. A separate job runs the real fzf tests with each supported fzf release. `skills-lock.json` records only the source of the maintainer skills. It is not a runtime dependency.

These checks and benchmarks are optional. The CI does not use their results:

```sh
$HOME/.config/zsh/scripts/check-deps.sh
zsh scripts/benchmark-startup.zsh [iterations]
python3 scripts/benchmark-workloads.py --workload parser --size 1000 --baseline-ref HEAD
```

- `scripts/benchmark-startup.zsh` measures the startup time for a command and for an interactive shell. It uses a temporary history file.
- `scripts/benchmark-workloads.py` measures the commands and the startup with generated test data, in isolated environments. It supports `--baseline-ref`, `--output` and `--self-test`.
- For a manual QA pass before a stable release, use the local checklist `qa-features.csv`. [`AGENTS.md`](./AGENTS.md) describes it.
