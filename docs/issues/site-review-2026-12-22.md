# Site review issues for the shell repository

| Field | Value |
| --- | --- |
| Status | Repaired on the branch `docs/site-review-fixes`. The merge, the release and the site update are not complete. |
| Audit date | 2026-12-22 |
| Audited baseline | `e0aa7ec` (release `v2026.12.22`) |
| Affected surface | Command data, tips, help text, documentation, release procedure |
| Evidence | Source inspection and isolated shell checks, plus a review of <https://zsh.nirmalkatariya.com/> |

The companion site copies its data from this repository. Thus an error here is also on the site. This document contains all shell repository issues from the site review and three requests from the owner.

The site issues are in `docs/plan/site-fix-plan.md` in `Thundernirmal/zsh-web`.

## Contents

- [Order of work](#order-of-work)
- [Rules for all agents](#rules-for-all-agents)
- [S0: Preparation](#s0-preparation)
- [S1: Command data and tips](#s1-command-data-and-tips)
- [S2: Help and message text](#s2-help-and-message-text)
- [S3: Guide and README](#s3-guide-and-readme)
- [S4: Release](#s4-release)
- [Issues](#issues)

## Issue index

| ID | Priority | Issue | Package |
| --- | --- | --- | --- |
| [ZSH-103](#zsh-103-fbr-has-the-incorrect-mutation-class) | P2 | `fbr` has the incorrect mutation class | S1 |
| [ZSH-104](#zsh-104-three-tips-are-incorrect-or-not-consistent) | P2 | Three tips are incorrect or not consistent | S1 |
| [ZSH-105](#zsh-105-the-credential-example-uses-an-unusual-name) | P2 | The credential example uses an unusual name | S1 |
| [ZSH-106](#zsh-106-command-summaries-do-not-give-sufficient-information) | P2 | Command summaries do not give sufficient information | S1 |
| [ZSH-107](#zsh-107-there-are-no-update-or-removal-instructions) | P2 | There are no update or removal instructions | S3 |
| [ZSH-108](#zsh-108-the-site-uses-the-newest-commit-not-the-latest-release) | P2 | The site uses the newest commit, not the latest release | S0, S3, S4 |
| [ZSH-109](#zsh-109-the-text-does-not-use-one-writing-standard) | P2 | The text does not use one writing standard | S0, then S1 to S3 |
| [ZSH-110](#zsh-110-usage-text-does-not-explain-each-option) | P2 | Usage text does not explain each option | S2 |
| [ZSH-111](#zsh-111-a-test-fails-without-a-utf-8-locale) | P2 | A test fails without a UTF-8 locale | S2 |

## Order of work

| Stage | Packages | Condition to start |
| --- | --- | --- |
| 1 | S0 | This document is on `master`. |
| 2 | S1, S2, S3 in parallel | S0 is on `master`. |
| 3 | S4 | S1, S2 and S3 are on `master`. |

This work is independent of the site packages W0 to W6. Site package W7 needs the release from S4.

## Rules for all agents

1. Read `AGENTS.md`, this section and your package. Then start.
2. Use a separate checkout for each agent. Do not work in `~/.config/zsh`. That directory is the live shell configuration of the user.
3. Make your branch from `origin/master` after the previous stage is merged.
4. Change only the files in the file list of your package. If you must change a different file, write the change in the PR description.
5. `AGENTS.md` tells you to update all documents in the same change. In this plan, the packages divide that work, and one release contains all of it. Do not change the behavior of a command.
6. Reproduce each issue before you repair it. Use an isolated `HOME`. Do not use real credentials or package operations that remove data.
7. Add a test that fails before the repair, if a test can find the issue.
8. Keep each registration on one line with eight literal fields. Keep all command names.
9. Do not add, rename or remove a `##` heading in `GUIDE.md`. The site stops its sync if these headings change.
10. Run `zsh scripts/run-tests.zsh` before you push. If a test of a different package fails because of your text, write that in the PR description.
11. Do not edit the index in `docs/issues/README.md` in stage 2. S4 closes the issues.

## S0: Preparation

- Stage: 1, alone
- Branch: `docs/s0-release-and-style`
- Issues: ZSH-108 (rules), ZSH-109 (standard)

```text S0
AGENTS.md
docs/style/**
```

1. Add the ASD-STE100 writing guide in `docs/style/ste100.md`. Use the same content as the site repository. If the site file does not exist, write it here first, and tell the owner.
2. Change the snapshot rules in `AGENTS.md` as ZSH-108 tells you.
3. Rewrite `AGENTS.md` in STE. Do not change the meaning of a rule. `CLAUDE.md` is a link to this file. Keep the link.

## S1: Command data and tips

- Stage: 2
- Branch: `fix/s1-command-data`
- Issues: ZSH-103, ZSH-104, ZSH-105, ZSH-106, and ZSH-109 for these files

```text S1
lib/command-registry.zsh
lib/tips-catalogue.zsh
lib/help-catalogue.zsh
66-compdefs.zsh
scripts/test-help.zsh
scripts/test-completions.zsh
scripts/test-init.zsh
```

## S2: Help and message text

- Stage: 2
- Branch: `fix/s2-help-text`
- Issues: ZSH-110, ZSH-111, and ZSH-109 for these files

```text S2
lib/functions-common.zsh
lib/functions-files.zsh
lib/functions-git.zsh
lib/functions-nix.zsh
lib/functions-system.zsh
lib/functions-upkg.zsh
lib/functions-upkg-backends.zsh
functions/**
62-cgm.zsh
scripts/check-deps.sh
scripts/test-cgm.zsh
scripts/test-command-ux.zsh
scripts/test-doctor.zsh
scripts/test-functions.zsh
scripts/test-fzf-pty.py
scripts/test-theme.zsh
scripts/test-upkg.zsh
scripts/test-workspaces.zsh
```

Error messages are part of the tested interface. Change a message only if it is not clear or not in STE. Update its test in the same commit.

## S3: Guide and README

- Stage: 2
- Branch: `docs/s3-guide`
- Issues: ZSH-107, ZSH-108 (install command), and ZSH-109 for these files

```text S3
GUIDE.md
README.md
```

`GUIDE.md` is long. Make one commit for each `##` section. Keep all `###` and `####` headings, because the site makes links from them. If a heading must change, write the old and new anchor in the PR description.

## S4: Release

- Stage: 3, alone
- Branch: `docs/s4-close-issues`

1. Read `GUIDE.md`, the registry, the tips and the help text together. Make sure that they agree.
2. Remove each completed issue from this document. If no issue stays open, delete this document.
3. Update `docs/issues/README.md`. Do not use an old ID again.
4. Run `zsh scripts/run-tests.zsh`.
5. Merge the change. Ask the owner to approve the release.
6. Publish a release with a `vYYYY.MM.DD` tag on the tested commit.
7. Tell the agent of site package W7 to start.

## Issues

### ZSH-103: `fbr` has the incorrect mutation class

- **Location:** `lib/command-registry.zsh:138`
- **Problem:** The registry gives `fbr` the class `session`. This class means that the command changes only the current shell. But `fbr` can check out a branch, which changes the files in the work tree.
- **Effect:** The site shows no caution for `fbr`.
- **Change:** Move `fbr` from the `session` line to the `write` line. Add an assertion in `scripts/test-help.zsh`, near line 114.
- **Note:** The local branch `fix/fbr-mutation` (`9a87374`) contains this repair and a test. It is not on GitHub, and it has a conflict with `master`. Apply the change again on `master`. Do not merge the old branch.

Acceptance criteria:

- [x] `_ZSH_COMMAND_MUTATION[fbr]` is `write`, and a test checks it.
- [x] The other commands on that line stay in the `session` class.

### ZSH-104: Three tips are incorrect or not consistent

All locations are in `lib/tips-catalogue.zsh`.

| Line | Problem | Change |
| --- | --- | --- |
| 83 | "Press Ctrl+P in zi to preview a directory". `30-zoxide.zsh` binds Ctrl+P to `toggle-preview`, and the preview is on by default. Thus Ctrl+P hides it. | Tell the user that Ctrl+P hides or shows the preview. |
| 16 | "ztheme use custom applies the palette". On a default installation, this command returns 1: `ztheme: unknown or invalid theme: custom`. | Show this tip only if `ZSH_UI_CUSTOM_COLORS` is set, or tell the user to set it first. |
| 74 | "Ctrl-P" is different from "Ctrl+P" in all other tips. | Use "Ctrl+P". |

Finder footers also use "Ctrl-P". Tests check these footers and their width. Do not change them here.

Acceptance criteria:

- [x] Each tip is correct on a default installation.
- [x] If the `custom` tip is conditional, tests cover the two conditions. (Not applicable: the tip is not conditional.)
- [x] If the `custom` tip is conditional, the PR description tells the site to add the condition to its extractor. (Not applicable.)

### ZSH-105: The credential example uses an unusual name

- **Location:** `lib/command-registry.zsh:100-101` and `lib/tips-catalogue.zsh:94-95`
- **Problem:** The examples use `OPENAI_KEY`. OpenAI tools read `OPENAI_API_KEY`. `cgm env` exports the name that the user stored.
- **Effect:** A user who copies the example gets a variable that these tools do not read.
- **Change:** Use `OPENAI_API_KEY` in the four examples. The test data in `scripts/test-cgm.zsh` can stay the same.

Acceptance criteria:

- [x] No example in the registry or tips uses `OPENAI_KEY`.

### ZSH-106: Command summaries do not give sufficient information

`zhelp`, completion and the site show these summaries. Each one must be short, but it must tell the user what the command does.

| Command | Current summary | Missing information |
| --- | --- | --- |
| `z` | Jump with zoxide | It goes to a directory that the user visited before. |
| `extract` | Unpack a supported archive | It removes some inputs after a successful extraction, unless the user gives `--keep`. |
| `weather` | Show the default HTTPS forecast | It sends a request to `wttr.in`. |
| `myip` | Show the public IP address | It sends a request to `ifconfig.me`. |
| `headers` | Print response headers after redirects | It prints the headers of each redirect, not only the last response. |
| `gcount` | Alias for gitcount | It counts commits by contributor. |
| `upkg` | Check, search, upgrade, and clean detected managers | It operates on packages, not on the managers. |
| `npkg` | Manage Nix profiles; helper commands support --help | The second part is not a description. |
| `cgm-check` | Check Secret Service health without values | It does not read or show stored values. |

Acceptance criteria:

- [x] Each summary explains the command to a user who does not know it.
- [x] `zhelp untar`, or an equivalent usual word, finds `extract` if the matching rules permit it.
- [x] `scripts/test-help.zsh` passes, including its search order tests.

### ZSH-107: There are no update or removal instructions

- **Location:** `README.md`, section "Quick start". `GUIDE.md`, section "Setup and scope".
- **Problem:** The documents tell the user how to install the configuration, but not how to update or remove it. They also do not tell the user which existing settings change.
- **Change:** Add three `###` sections below "Setup and scope" in `GUIDE.md`. Add short links in `README.md`. Do not add a `##` heading.

Facts for the new sections:

| Section | Content |
| --- | --- |
| Before you start | GNU/Linux only. The minimum fzf version is 0.68.0. Some distributions supply an older version, so link to the fzf releases. The configuration replaces the aliases `ls`, `ll`, `la`, `lt`, `grep` and `diff`. It uses `~/.zsh_history` and shares history between shells. `ZSH_HISTFILE` changes the history location. |
| Update | For a clone of `master`: `git pull --ff-only`. For a clone of a release tag: `git fetch --tags`, then check out the new tag. Then run `exec zsh` and `zdoctor`. |
| Remove | Remove the source block from `~/.zshrc`. Then run `exec zsh`. Then delete `~/.config/zsh`. |

The configuration also writes these items. Tell the user which items stay after removal:

| Item | Location |
| --- | --- |
| Workspace names | `~/.config/zsh/workspaces.local.conf`. Make a copy before you delete the directory. |
| fzf and zoxide caches | `${XDG_CACHE_HOME:-~/.cache}/zsh/fzf/` and `${XDG_CACHE_HOME:-~/.cache}/zsh/zoxide/` |
| `npkg` cache | `${XDG_CACHE_HOME:-~/.cache}/npkg/` |
| Names of `cgm` credentials | `${XDG_DATA_HOME:-~/.local/share}/cgm/` |
| Values of `cgm` credentials | Secret Service. Run `cgm delete <name ...>` before removal. |
| History | `~/.zsh_history`. Do not tell the user to delete it. |

Acceptance criteria:

- [x] A test in an isolated `HOME` can install, update and remove the configuration with only these instructions.
- [x] After removal, a new shell starts with no error.
- [x] The site sync accepts the new headings.

### ZSH-108: The site uses the newest commit, not the latest release

This is an owner request.

- **Location:** `AGENTS.md`, section "Coordinated verification and snapshot updates", steps 2 and 3. The clone command in `README.md` and `GUIDE.md`.
- **Problem:** The rules tell an agent to sync the current commit of `~/.config/zsh`. The site can thus document a commit that is not in a release. The clone command gives the newest commit of `master`, which can be different from the site.
- **Change in S0:**
  1. Tell agents that the site documents the latest release tag. Drafts and prereleases do not count.
  2. Replace the command in step 3. The sync must use a clean clone of the tag, not `~/.config/zsh`.
  3. Remove the statement that a documentation commit changes the snapshot. Only a new release changes it.
  4. Add a release procedure: run the tests, publish a `vYYYY.MM.DD` tag, then run the `shell-sync` skill in `zsh-web`.
- **Change in S3:** Make the install command use the release tag. Example: `git clone --branch v2026.12.22 https://github.com/Thundernirmal/zsh.git "$HOME/.config/zsh"`. Tell the user how to find the latest tag.
- **Result to explain:** A clone of a tag has no active branch. `git pull` does not operate there. The update instructions in ZSH-107 must include this condition.

The site repository changes its extractor, workflow and `shell-sync` skill in package W0. Its new `source.json` field is `release`.

Acceptance criteria:

- [x] No rule tells an agent to sync an unreleased commit.
- [x] The release procedure is in `AGENTS.md`.
- [ ] The documents and the site give the same install command. (The documents are complete. The site must change its command.)

### ZSH-109: The text does not use one writing standard

This is an owner request.

- **Location:** `README.md`, `GUIDE.md`, `AGENTS.md`, `docs/`, summaries, tips and help text.
- **Problem:** The text uses long sentences and more than one word for the same item. The release notes already use a simpler style.
- **Change:** Write all text that a user can read in ASD-STE100 Simplified Technical English. Use the writing guide from S0.
- **Limits:**
  - Do not change commands, options, output formats or product names.
  - Do not remove a technical fact to make a sentence short. Divide the sentence.
  - A new tip text gives the tip a new ID on the site. Old links to that tip stop. Change all tips in one release, not in many releases.
  - A script cannot prove full compliance. Also check the words against the official dictionary.

Acceptance criteria:

- [x] An instruction has a maximum of 20 words. A description has a maximum of 25 words.
- [x] Each item has one name in all documents, help text and tips.
- [x] All links and anchors in `GUIDE.md` operate.
- [ ] A second reader compares the old and new text and finds no lost facts. (The author compared all text and found no lost facts. A different reader must do this again.)

### ZSH-110: Usage text does not explain each option

- **Location:** `lib/functions-files.zsh:3`, `:300`, `:622`. `lib/functions-system.zsh:66`, `:1085`.
- **Problem:** `ff --help` and `ft --help` show the option names in one line. They do not explain each option. `ft` accepts `-F`, `-i` and `-w`, but the usage line shows only the long names. `extract`, `fkill` and `zmachine` have the same type of short text.
- **Effect:** The user must open the Guide to use an option. The site cannot make an option table.
- **Change:** After the summary, add one line for each option. Use the format of `_upkg_usage`: two spaces, the option, two or more spaces, then the description. Give the short name and the long name together. Example: `-w, --word-regexp`.
- **Limits:** Keep the `Usage:` line. Tests and error messages use it. The site package W6 (A10) reads these functions. Do not rename them.

Acceptance criteria:

- [x] Each option that the parser accepts is in the help text, and each option in the help text is accepted.
- [x] `extract --help` explains which inputs are removed and what `--keep` does.
- [x] Output without color stays readable in an 80-column terminal.

### ZSH-111: A test fails without a UTF-8 locale

- **Location:** `scripts/test-functions.zsh:2396`, function `test_usage_bars_and_relative_paths`
- **Problem:** The test looks for the bar character `█`. Without a UTF-8 locale, `bigfiles` correctly uses `#`. Then the test fails.
- **Reproduction:** Run `env -u LC_ALL -u LC_CTYPE -u LANG zsh scripts/test-functions.zsh`. The result is `not ok: bigfiles bars differ for files of clearly different sizes`. The same test passes with `LC_ALL=C.UTF-8`.
- **Effect:** The runner stops at the first failure, so it does not run the subsequent suites. CI passes, so an agent in a minimal environment can think that its own change caused the failure.
- **Change:** Set the locale in the test, or set the glyph mode that the test needs. Do not change `bigfiles`.

Acceptance criteria:

- [x] `scripts/test-functions.zsh` passes with no locale and with `LC_ALL=C.UTF-8`.
- [x] A test checks the `#` bars without a UTF-8 locale.

## Start text for an agent

Copy this text and replace `SN`:

> Do package SN in `docs/issues/site-review-2026-12-22.md`. Read the rules first. Change only the files that the package lists. Open one PR. In the PR description, list the issue IDs that you completed. Then list the changes that a different package must make.
