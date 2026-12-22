# AGENTS.md

## Repo Shape

- This repository is a shared Zsh configuration. It is not an application or a workspace. It has no package manager, no lockfile and no test configuration at the root. GitHub Actions runs the CI from `.github/workflows/checks.yml`.
- `init.zsh` is the source of truth that the shell runs. It sets the shell options. Then it sources the modules in this order: `10-history.zsh`, `20-aliases.zsh`, `25-theme.zsh`, `30-zoxide.zsh`, `40-fzf.zsh`, `50-completion.zsh`, `55-ui-helpers.zsh`, `60-functions.zsh`, optional `62-cgm.zsh`, `65-help.zsh`, `66-compdefs.zsh`, `70-globals.zsh`, `80-tips.zsh`.
- These files are trusted lazy helpers in this repository:
  - `functions/ztheme` and `functions/_fbr_format_entry`
  - `lib/functions-*.zsh`, `lib/query-supervisor.zsh`, `lib/command-registry.zsh` and `lib/ui-width-data.zsh`
  - `lib/theme-*.zsh`, `lib/help-catalogue.zsh` and `lib/tips-catalogue.zsh`
- A normal startup registers only fixed loaders and small color stubs. Zsh parses all other code on first use. This code includes the general commands, the package workflows, the rendering for commands and the catalogues. It also includes the `fbr` formatting and the palette, validation and conversion code.
- `lib/upkg-registry.zsh` is a trusted, small registry. `60-functions.zsh` sources it during startup. `66-compdefs.zsh` uses it again when `compdef` is available.
- The module files are the source of truth for behavior. `README.md` and `GUIDE.md` must agree with them at all times.

## Writing Standard

- Write all text that a user can read in ASD-STE100 Simplified Technical English. Refer to [`docs/style/ste100.md`](./docs/style/ste100.md).
- This rule applies to the documents, the summaries, the tips, the help text and the messages.
- Error messages are part of the tested interface. If you change a message, update its test in the same commit.

## Documentation Ownership

- `README.md` is the short entry point. It gives the purpose, a five-minute setup, a summary of the requirements and links. Do not make it a second command reference.
- `GUIDE.md` is the complete user reference. Keep the detailed behavior, examples, dependency notes, safety limits and precautions there.
- `65-help.zsh` registers the fixed loader of `zhelp`. `lib/command-registry.zsh` contains the short records that help and completion share. Each record has one clear summary, the usage, an example that the user can edit, a dependency label and a live availability check.
- `80-tips.zsh` registers the fixed loader of `tips`. `lib/tips-catalogue.zsh` contains short tips that a user can apply. Add a tip only for an action that a user can do. Do not use tips for implementation notes, release history or long explanations of special conditions.
- Keep the current behavior in `GUIDE.md`. Git history keeps the completed specifications and audits. Remove old documents and their links. Do not keep second copies of status notes.
- Use links between documents. Do not copy long explanations. When behavior changes, update each related document at its own level of detail.

## GUIDE.md and Website Compatibility

The Astro repository [`zsh-web`](https://github.com/Thundernirmal/zsh-web) publishes a committed snapshot of this repository. It reads these items, but it does not run the shell configuration:

- `GUIDE.md`
- Command registrations, aliases and function implementations
- Help output, tips and dependency guards

The shell behavior has priority. If its structure must change, update the website extractor. Do not keep an incorrect shell interface for the parser.

### Guide structure and links

- Keep `GUIDE.md` as plain Markdown. Use one `#` title, `##` topic sections, and `###` or deeper subsections.
- The website divides the Guide with `scripts/docs-guide.mjs`. If you add, rename, remove or duplicate a `##` section, you must also update that script. A missing or unknown section stops the sync. This is intentional.
- You can change the sequence of the source sections. The website map controls the sequence of topics on the site.
- The website map contains these `##` headings now:
  - `Setup and scope`, `Dependencies`, `Shell options and history`, `Completion`, `Aliases`
  - `Zoxide and fzf`, `Command discovery`, `Function reference`
  - `Package manager: upkg`, `Nix profile manager: npkg`, `Credential manager: cgm`
  - `Terminal output modes`, `Gotchas and safety boundaries`, `Module layout`, `Maintenance and verification`
- The map has a separate rule for `Contents`. This list is only a compatibility reference. The website map has priority.
- Change the text below a heading before you change the heading. Heading names, and the sequence of duplicate headings, change the anchors. The website makes its map from the current Guide. It does not keep the old anchors of renamed headings.
- Before you rename a heading or move a duplicate heading, do these steps:
  1. Examine the links in the README, the Guide, the shell help and the website.
  2. If old public URLs must continue to operate, add redirects in the website.
- Keep the top-level title, unless you also update the website code for its old anchor.
- Use `[label](#heading-slug)` for a link in the Guide. Use `[label](./path)` for a file in this repository. The website changes recognized heading links to topic URLs. It changes `./` links to the pinned Git revision.
- The website does not change bare file paths, reference-style links or other link types.
- The website can also change a relative Markdown image to a GitHub blob page, which is not a usable image. Examine the rendered target, or extend the extractor, before you use such an image.
- Do not assume that the website rejects an unknown anchor. The anchor can stay in the generated page as a broken link.
- Use fenced code blocks and portable Markdown tables. Write a literal pipe in a table cell as `\|`, also in shell examples. Make sure that the user can read the examples on a narrow screen.
- Do not add MDX components, executable scripts or website HTML to the Guide.
- If you add a new format or much content, examine the rendered page on a mobile screen. Also run the check of the website payload and DOM budgets.

### Other shell changes that affect website extraction

- For each public command, make sure that these items agree: implementation, registration, usage, example, dependency label, availability check and Guide text.
- The Guide must show each registered command in backticks. For an action record, the Guide must show the first two words of its example.
- If you add a command category, also register it in `src/lib/categories.ts` of the website.
- The extractor expects each `_zsh_help_register` record on one line. The record has eight literal fields, a supported kind (`alias`, `function` or `action`) and a known name for the availability check.
- Some registry changes also need a parser update and a regression test in the website. These are new checks, computed fields, registrations on more than one line, and changes to the canonical or mutation metadata. The website supports the mutation values `read`, `write`, `mixed` and `session`.
- If you move modules, command implementations, autoload helpers or usage functions, the website can fail to find the source. It can also lose details without a message. Update its source lists, loader rules and helper maps when you move these items.
- The website parser for functions, guards and help is limited. It is not a full Zsh interpreter. Keep the shell code correct. After you change syntax, test the extracted output.
- The minimum fzf version must agree with the dependency checks. The website reads `_FZF_MIN_VERSION` from `40-fzf.zsh` and shows it in the requirements.
- New dependency guards, new package manager behavior, new usage headings or new help formats can need updates to the website rules and checks. Examine the availability, requirements, examples and options that the site shows. A successful parse is not sufficient.
- Keep each tip as a literal string in `lib/tips-catalogue.zsh`. The website uses the text and its condition to make the category, source, availability and ID. Computed lists or different branches need parser support.
- If you change the text of a tip, its link on the website can change. Make sure that each conditional tip shows the correct requirements. Examine fallbacks and optional tools with special care.

### Coordinated verification and snapshot updates

The website documents the latest release of this repository. It does not document a newer commit of `master`. Drafts and prereleases do not count as a release. Only a new release changes the snapshot. A new commit does not change it, also if the commit changes only documents.

1. Update the shell behavior and its documents together. Then run `zsh scripts/run-tests.zsh`, as the [Verification](#verification) section tells you. This rule also applies to a change in the Guide only.
2. Publish a release. Refer to [Release procedure](#release-procedure). Do not sync a commit that is not in a release.
3. Read the current `README.md` and `AGENTS.md` in `zsh-web`. Use the Node and npm versions that they support.
4. Make a clean clone of the release tag in an empty directory. Then sync from that clone. Do not use `~/.config/zsh` as the source, because it can contain commits that are not in a release.

   ```sh
   tag=$(gh release view -R Thundernirmal/zsh --json tagName --jq .tagName)
   src=$(mktemp -d)
   git clone --branch "$tag" https://github.com/Thundernirmal/zsh.git "$src/zsh"
   ZSH_CONFIG_DIR="$src/zsh" npm run sync
   ```

5. Review the generated commands, tips, topic pages, heading maps, search index and source metadata together. Do not edit generated output. Do not change only the SHA of the source.
6. Before you push a coordinated update of content or UI, run `npm run verify` and `npm run test:e2e` in the website.
7. Examine these items manually, because the shell tests cannot check them:
   - The changed topics, the anchors between topics and the old Guide links
   - The search results
   - Tables and code at mobile widths
   - The availability of commands and tips
8. Do not increase a performance budget only to accept a regression that you cannot explain.
9. If the website checkout or its tools are not available, write this in the change description. List the affected contracts and the open checks. Do not say that you verified the website compatibility.
10. A change to the structure of the Guide or the parser is not ready for a snapshot until you validate the related website update. Publish the shell release before the website CI must fetch it.

### Release procedure

The owner must approve each release.

1. Select the tag name. Use the format `vYYYY.MM.DD`.
2. Write the new tag in the install commands of `README.md` and `GUIDE.md`. The documents and the site must give the same install command.
3. Run `zsh scripts/run-tests.zsh`. Merge the change to `master`.
4. Make sure that the CI passes on the merged commit.
5. Publish a GitHub release with the new tag on the tested commit. Do not publish it as a draft or a prerelease.
6. Run the `shell-sync` skill in `zsh-web`. The skill syncs the site to the new release tag.

## Edit Rules

- Put a guard on each integration with an external tool. Keep a clean fallback. This repository must operate on machines with different sets of tools.
- The time at which a guard runs controls its form:
  - A startup guard is at the top level of a module and runs at each shell start. Use `(( $+commands[tool] ))`. If `command -v` does not find a tool, it searches the full `PATH`. This search takes most of the startup time when `PATH` is long, for example on WSL2 with Windows entries.
  - In a function body, use `command -v ... >/dev/null 2>&1`. `$commands` is a cached hash, so it can become incorrect during a session. It also prevents the use of the fake programs that `scripts/test-upkg.zsh` puts in `PATH`.
- `40-fzf.zsh` also puts `command -v` in the preview strings of the exported `FZF_*_OPTS`. A separate shell, which fzf starts, runs these strings. Thus they must continue to use `command -v`.
- `25-theme.zsh` is the only source of truth for the palette and the glyphs. Keep its startup path in pure Zsh. Do not use these items there:
  - Checks that run a program, or terminal queries
  - A search for themes in the file system, or downloaded palettes
  - Theme files that the user supplies, or `eval`
- Renderers and pickers use semantic roles. They do not use names from one palette or raw colors.
- `60-functions.zsh` owns the fixed lazy registration of the general commands and of `ztheme`, which changes only the session. These files own the other parts:
  - `lib/functions-catalogue.zsh` owns the fixed domain loader.
  - `lib/functions-common.zsh`, `lib/functions-files.zsh`, `lib/functions-system.zsh`, `lib/functions-git.zsh`, `lib/functions-upkg.zsh`, `lib/functions-upkg-backends.zsh` and `lib/functions-nix.zsh` own the implementations.
  - `functions/ztheme` owns its implementation.
- The theme export can print safe assignments, but it must not edit `.zshrc`. If a setting is invalid or a picker refresh fails, the change must have no effect. A partial change is not permitted.
- `30-zoxide.zsh` can source the generated integration only after `zsh -fn` validates it. Its persistent cache must obey these rules:
  - The key contains the fingerprint of the program.
  - Only the owner has access. The cache is not a symlink.
  - The code publishes the cache in one atomic step.
  - The location is fixed below an absolute `XDG_CACHE_HOME` or `HOME`.
  - If the cache is missing, the code can use a private temporary file. It must not use `eval` without a check.
- The code that adds the private `functions/` path must have the same result each time it runs. Keep the sources of the lazy helpers in the repository directory. Do not replace them with paths that the user controls or with downloads at run time.
- IMPORTANT: When you change an alias, a function, the completion behavior or a workflow that a user sees, update the related documents in the same change. These are `lib/command-registry.zsh`, `lib/tips-catalogue.zsh`, `README.md` and `GUIDE.md`. Make sure that they all agree. Obey the ownership rules above. You do not have to put the same text in each document.
- If you add or remove a shared external dependency, also update `scripts/check-deps.sh`.
- `scripts/check-deps.sh` is POSIX `sh`, not Zsh. Keep it portable.
- `40-fzf.zsh` must stay safe when the shell starts without a prompt. Keep the guard on the `fzf --zsh` init. Then `zsh -i -c ...` does not show the warning `can't change option: zle`.
- `50-completion.zsh` sets only `zstyle` values. It assumes that `~/.zshrc` or Oh My Zsh ran `compinit` before.
- Keep `50-completion.zsh` small. The large completion UI options are not there because they made the completion lists much slower. This is intentional.
- `80-tips.zsh` registers the `tips` shell function. `lib/tips-catalogue.zsh` defines its implementation and the tips on first use. Do not add hooks to these files. The prompt hooks are not there because they added a delay to each command.
- `62-cgm.zsh` must stay fully optional. `init.zsh` skips the module when `secret-tool` is not installed. When it is installed, the source step must not connect to Secret Service or read the catalogue.
- Do not add these items to `cgm`:
  - A fallback that stores credentials as plain text
  - A command that shows a value
  - An export that uses `eval`
  - A completion that gets values
  - A load path that keeps the Zsh `xtrace` option on
- Changes in `20-aliases.zsh` have a large effect. Keep the native behavior of file commands that can remove data. Do not suggest that an alias is safe if a later argument can cancel its options.

## Verification

Run `zsh scripts/run-tests.zsh` after you edit. This script is the source of truth for the sequence of syntax checks and regression suites. It also contains the smoke test of the fixed install path. The CI uses the same script.

- Optional environment check: `"$HOME/.config/zsh/scripts/check-deps.sh"`
- `scripts/check-deps.sh` gives a nonzero exit status only when a required tool is missing. The required tools are `zsh`, `git`, `curl`, `ss`, `lsd`, `zoxide` and `fzf`.
- If an optional tool is missing, the exit status stays `0` and the script prints only an install hint. The optional tools are:
  - `setsid`, `bat`, `tree`, `fd`/`fdfind`, `rg`, `jq`, `secret-tool`, `gdbus` and `nix`
  - `checkupdates` and `fakeroot`, under their conditions
  - `nix-collect-garbage`, when Nix is installed
- `skills-lock.json` records only the source of the maintainer skills. It is not a runtime dependency or a lockfile of a package manager.

## Manual QA Checklist

- The owner can ask for a full manual QA pass before a stable release. Then make `qa-features.csv` at the repository root.
- Keep the CSV file local. `.gitignore` must contain `qa-features.csv`. The file is a work list, so do not push it to GitHub.
- Use exactly these columns: `cmd`, `expected behavior`, `Status`.
- Include only behavior that a user sees and that needs a manual, interactive check. Examples:
  - Prompt startup, aliases, key bindings and completion
  - fzf pickers and guarded integrations
  - Package manager workflows that must not run automatically
  - Rich output, plain output and other terminal ergonomics
- Do not put syntax checks, smoke tests or scripted regression tests in the CSV file. The verification commands above include them.
- Set `Status` to `Not Run` in each new row. The tester then fills in the result.

## Automation Gotcha

- The aliases and functions in this repository are features of an interactive shell. Automation must call the real programs, or source `init.zsh` in `zsh -fc '...'`. Do not assume that aliases such as `ll` or functions such as `ft` are available in a non-interactive shell.
- `~/.zshrc` is not in this repository. This is intentional. If a change depends on Oh My Zsh plugins, Starship, or a local `PATH` or completion setup, document the repository side here. Do not assume that Git tracks these user files.
