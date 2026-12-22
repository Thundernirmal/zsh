# Shared Zsh Config

> **[zsh.nirmalkatariya.com](https://zsh.nirmalkatariya.com/)**: interactive documentation, a command catalogue with search, and a list of tips.

This repository contains a shared Zsh configuration for GNU/Linux. It adds good default settings, fast navigation and search, pickers, package commands, completion and command help. The settings of one machine stay in `~/.zshrc`.

[`init.zsh`](./init.zsh) is the start file, and its code is always correct if a document does not agree with it. For all commands, options and precautions, refer to [`GUIDE.md`](./GUIDE.md) or [the documentation site](https://zsh.nirmalkatariya.com/).

## Quick start

Read [Before you start](./GUIDE.md#before-you-start) first. It tells you which existing settings change.

1. Clone the release into `~/.config/zsh`. `init.zsh` loads its modules from that fixed location.

   ```sh
   git clone --branch v2026.12.23 https://github.com/Thundernirmal/zsh.git "$HOME/.config/zsh"
   ```

   For the newest tag, refer to the [latest release](https://github.com/Thundernirmal/zsh/releases/latest).

2. Add this block near the end of `~/.zshrc`. With Oh My Zsh, put it after the line that sources `oh-my-zsh.sh`, and remove the `compinit` line.

   ```zsh
   # Optional: select a built-in theme before you source init.zsh.
   typeset -g ZSH_UI_THEME=nord

   # Only without Oh My Zsh or a different framework that runs compinit.
   autoload -Uz compinit && compinit -i

   if [ -r "$HOME/.config/zsh/init.zsh" ]; then
     source "$HOME/.config/zsh/init.zsh"
   fi
   ```

3. Start the shell again, examine the setup and look at the commands:

   ```zsh
   exec zsh
   $HOME/.config/zsh/scripts/check-deps.sh
   zdoctor
   zhelp
   tips
   ztheme list
   ```

- `zdoctor` examines the installation, the tools and the integrations. It connects to the network or Secret Service only if you use `--network` or `--secrets`.
- `zhelp` finds commands. It puts an example on the command line, where you can edit it. It does not run the example.
- To see the options of a command, use `--help`.
- In a picker, Ctrl+P hides or shows the preview, and Ctrl+/ changes the line wrap.
- In a UTF-8 locale, the output uses Nerd Font icons. If you do not have a Nerd Font, set `NO_NERD_FONT=1` or `ZSH_UI_GLYPHS=unicode`. Refer to [Terminal output modes](./GUIDE.md#terminal-output-modes).

## Update and remove

- To install a newer release, refer to [Update](./GUIDE.md#update). A clone of a release tag has no active branch. Thus `git pull` does not operate there.
- To remove the configuration, refer to [Remove](./GUIDE.md#remove). It also tells you which files stay on your machine.

## What it provides

- [Workspaces and machine comparisons](./GUIDE.md#working-across-machines) with `zwork` and `zmachine`. Use `zwork --pick shell` to go to a workspace. Use `zwork run shell git status` to run a command there and stay in the current directory.
- Shared history, a directory stack, globs that include dotfiles only when you ask for them, and fast Tab completion.
- Integrations with `zoxide` and `fzf`, with validated caches. They supply Ctrl+R, Ctrl+T, Alt+C and the `zi` picker.
- Commands for files, search, Git, the network, disk use and processes. You can use their output in a pipe. [`ff --pick` and `ft --pick`](./GUIDE.md#ff-and-ft) open a result from a picker. `cat`, `mkdir`, `cp`, `mv` and `rm` do not change.
- [`upkg`](./GUIDE.md#package-manager-upkg), which finds updates, searches, upgrades and cleans up packages with the package managers on your machine. For Nix profiles, there is also the optional [`npkg`](./GUIDE.md#nix-profile-manager-npkg).
- The optional [`cgm`](./GUIDE.md#credential-manager-cgm), which stores credentials in Linux Secret Service.
- Themes for the output and the pickers with `ztheme`. If the terminal cannot show rich output, the commands print plain text.
- [`tips`](./GUIDE.md#tips) for the tools on your machine. Use `tips`, `tips --all` or `tips <query>`.

Package previews do not install or remove packages. But the package managers can connect to the network or update their caches.

## Requirements

These tools are necessary for the full setup:

- `zsh`, `git`, `curl` and `ss`
- `lsd` and `zoxide`
- A stable `fzf` version, 0.68.0 or newer

These tools are optional:

- `bat` or `batcat`, for `bcat` and previews
- `tree`, `fd` or `fdfind`, and `rg`
- `setsid` (util-linux), for captured package queries
- `jq`, `secret-tool` and `gdbus`
- `checkupdates` and `fakeroot`, for current Pacman updates
- `nix` and `nix-collect-garbage`

If an optional tool is missing, its function is disabled or uses a [fallback](./GUIDE.md#optional-integrations-and-fallbacks).

If your distribution supplies an `fzf` version older than 0.68.0, use a newer package source. `scripts/check-deps.sh` also prints a link to the fzf project.

The configuration operates only on GNU/Linux. It does not support macOS or BSD.

## Configuration boundary

This repository does not control Oh My Zsh, Starship, `PATH`, `compinit` or the settings of one machine. Keep these items in `~/.zshrc`.

If `init.zsh` cannot read a module, it skips the module and shows no message. Thus one bad file cannot stop the shell startup. If a function is missing, run `zdoctor`.

## Documentation

- [zsh.nirmalkatariya.com](https://zsh.nirmalkatariya.com/): documentation, command reference and tips, with search
- [`GUIDE.md`](./GUIDE.md): full reference for the setup, the dependencies, the commands and the precautions
- [`AGENTS.md`](./AGENTS.md): rules for maintenance, the website, releases and tests
- [`docs/style/ste100.md`](./docs/style/ste100.md): writing guide for all text in this repository
- [`docs/issues/README.md`](./docs/issues/README.md): open issues and the report template

After a change, run `zsh scripts/run-tests.zsh`. Refer to [Maintenance and verification](./GUIDE.md#maintenance-and-verification).
