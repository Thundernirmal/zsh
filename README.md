# Shared Zsh Config

> **[zsh.nirmalkatariya.com](https://zsh.nirmalkatariya.com/)** — Interactive documentation, searchable command catalogue, and tips browser.

A portable, versioned Zsh layer for GNU/Linux. It adds predictable interactive defaults, fast navigation and search, fuzzy pickers, package helpers, completion, and searchable command help while leaving machine-specific setup in `~/.zshrc`.

[`init.zsh`](./init.zsh) is the entrypoint and executable source of truth. Full command behavior, options, and caveats live in [`GUIDE.md`](./GUIDE.md) and on [the documentation site](https://zsh.nirmalkatariya.com/).

## Quick start

Clone the repository to `~/.config/zsh` (`init.zsh` loads modules from that fixed path):

```sh
git clone https://github.com/Thundernirmal/zsh.git "$HOME/.config/zsh"
```

Source it near the end of `~/.zshrc`. With Oh My Zsh, source it after `oh-my-zsh.sh` so shared aliases take precedence (Oh My Zsh already runs `compinit`). Without a framework, run `compinit` first:

```zsh
# Optional: choose a built-in palette before loading the shared layer.
typeset -g ZSH_UI_THEME=nord

# Standalone setup without Oh My Zsh (skip when your framework runs compinit).
autoload -Uz compinit && compinit -i

if [ -r "$HOME/.config/zsh/init.zsh" ]; then
  source "$HOME/.config/zsh/init.zsh"
fi
```

Reload the shell, check dependencies, and explore the commands:

```zsh
exec zsh
$HOME/.config/zsh/scripts/check-deps.sh
zdoctor
zhelp
tips
ztheme list
```

`zdoctor` checks your install, tools, and integrations locally without touching the network or Secret Service unless you pass `--network` or `--secrets`. `zhelp` searches commands and queues an editable example without running it. Most helpers accept `--help`.

Fuzzy pickers share a themed, responsive frame with Ctrl+P to toggle previews and Ctrl+/ to toggle wrapping. Glyphs default to Nerd Font icons in UTF-8 locales; set `NO_NERD_FONT=1` or `ZSH_UI_GLYPHS=unicode` if you do not use a Nerd Font (see [Terminal output modes](./GUIDE.md#terminal-output-modes)).

## What it provides

- [Named workspaces and machine comparisons](./GUIDE.md#working-across-machines) with `zwork` and `zmachine`. Try `zwork --pick shell` to jump there or `zwork run shell git status` to stay put.
- Shared history, directory-stack navigation, explicit dotfile globbing, and lightweight Tab completion.
- Guarded `zoxide` and `fzf` integration with validated caches and Ctrl+R, Ctrl+T, Alt+C, and `zi` pickers.
- Pipe-friendly file, search, Git, network, disk-usage, and process helpers, including interactive [`ff --pick` and `ft --pick`](./GUIDE.md#ff-and-ft). Native `cat`, `mkdir`, `cp`, `mv`, and `rm` behavior is left unchanged.
- [`upkg`](./GUIDE.md#package-manager-upkg) for update inventories, search, upgrades, and cleanup across detected package managers, plus optional [`npkg`](./GUIDE.md#nix-profile-manager-npkg) for Nix profiles.
- Optional [`cgm`](./GUIDE.md#credential-manager-cgm) credential storage backed by Linux Secret Service.
- Shared dashboard and fzf palettes via `ztheme`, with automatic plain-text fallbacks.
- On-demand [`tips`](./GUIDE.md#tips) filtered to the tools installed on your machine (`tips`, `tips --all`, `tips <query>`).

Package previews never install or remove packages, though native queries may contact the network or update caches.

## Requirements

Required for the full setup:

- `zsh`, `git`, `curl`, and `ss`
- `lsd` and `zoxide`
- stable `fzf` 0.68.0 or newer

Optional integrations use `bat`/`batcat` (for `bcat` and previews), `tree`, `fd`/`fdfind`, `rg`, `setsid` (util-linux, for captured package queries), `jq`, `secret-tool`, `gdbus`, `checkupdates` + `fakeroot` (for fresh Pacman inventories), and `nix` + `nix-collect-garbage`. Missing optional tools disable their feature or select a documented fallback.

If your distro ships an fzf older than 0.68.0, upgrade it via a current package source or the upstream link printed by `scripts/check-deps.sh`.

GNU/Linux only; macOS and BSD are not supported.

## Configuration boundary

This repository does not manage Oh My Zsh, Starship, `PATH`, `compinit`, or host-specific settings—keep those in `~/.zshrc`. Unreadable modules are skipped silently so one bad file cannot break shell startup; run `zdoctor` if a feature is missing.

## Documentation

- [zsh.nirmalkatariya.com](https://zsh.nirmalkatariya.com/) — searchable web docs, command reference, and tips browser
- [`GUIDE.md`](./GUIDE.md) — full in-repo reference, setup details, dependencies, workflows, and gotchas
- [`AGENTS.md`](./AGENTS.md) — maintenance rules, website compatibility, and verification
- [`docs/issues/README.md`](./docs/issues/README.md) — open issue tracker and report template

Run `zsh scripts/run-tests.zsh` after changes; see [Maintenance and verification](./GUIDE.md#maintenance-and-verification).
