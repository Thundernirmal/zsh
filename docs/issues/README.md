# Open issue reports

This directory tracks unresolved findings and their repair requirements. Reports contain evidence, reproduction steps, expected behavior, and acceptance criteria. Completed or declined findings remain in Git history; [GUIDE.md](../../GUIDE.md) describes current behavior.

## Issue index

| ID | Report | Priority | Phase | Status |
| --- | --- | --- | --- | --- |
| ZSH-084 | [the test runner fails when run from a terminal](ZSH-084-tty-dependent-test-failure.md) | P1 | 1 | Approved |
| ZSH-085 | [an alias or function named fzf blocks every picker](ZSH-085-fzf-alias-blocks-pickers.md) | P1 | 1 | Approved |
| ZSH-086 | [the zi preview lays out ls for the terminal width](ZSH-086-zi-preview-width.md) | P2 | 2 | Approved |
| ZSH-087 | [fbr fixed-width columns overflow the list and hide commit subjects](ZSH-087-fbr-column-overflow.md) | P2 | 2 | Approved |
| ZSH-088 | [zhelp names of eight or more characters misalign the columns](ZSH-088-zhelp-column-alignment.md) | P2 | 2 | Approved |
| ZSH-089 | [picker footer hints are cut off in split and narrow layouts](ZSH-089-picker-footer-truncation.md) | P2 | 2 | Approved |
| ZSH-090 | [rich panel rows do not wrap long values](ZSH-090-panel-rows-do-not-wrap.md) | P2 | 3 | Approved |
| ZSH-091 | [ff lists files inside .git by default](ZSH-091-ff-searches-git-directory.md) | P2 | 4 | Approved |
| ZSH-092 | [the upkg dashboard shows Nix as a plain ASCII table and says "1 updates"](ZSH-092-upkg-dashboard-rendering.md) | P2 | 4 | Approved |
| ZSH-093 | [upkg search cuts descriptions and versions in the middle](ZSH-093-upkg-search-middle-truncation.md) | P2 | 4 | Approved |
| ZSH-094 | [upkg --only and --skip completion offers managers that are not installed](ZSH-094-upkg-manager-completion.md) | P2 | 4 | Approved |
| ZSH-095 | [zdoctor's rich output uses an ASCII icon and unstyled rows](ZSH-095-zdoctor-rich-rendering.md) | P2 | 3 | Approved |
| ZSH-096 | [ztheme show misaligns its header, and list and current ignore rich mode](ZSH-096-ztheme-table-rendering.md) | P2 | 3 | Approved |
| ZSH-097 | [dusage and bigfiles bars misstate small values, and bigfiles shows absolute paths](ZSH-097-usage-bars-misleading.md) | P2 | 3 | Approved |
| ZSH-098 | [ports and path repeat identical entries without grouping or marking](ZSH-098-ports-path-duplicates.md) | P2 | 3 | Approved |
| ZSH-099 | [nested shells pile up copies of the managed fzf options](ZSH-099-nested-shells-accumulate-fzf-options.md) | P2 | 3 | Approved |
| ZSH-100 | [fbr repeats branch and subject after Ctrl-P](ZSH-100-fbr-preview-toggle.md) | P2 | 2 | Fixed |
| ZSH-101 | [scripts/test-theme.zsh fails in a real configured terminal](ZSH-101-test-theme-terminal-and-marker-isolation.md) | P1 | 5 | Reviewed |
| ZSH-102 | [rich ports evaluates process names in Zsh arithmetic context](ZSH-102-ports-arithmetic-subscript-injection.md) | P1 | 5 | Reviewed |

ZSH-084 through ZSH-098 come from the 2026-12-12 real-terminal review of `df878a6`. That review also checked, and did not file, three behaviors that are documented as intended: Nix `change available` rows with identical display versions (GUIDE.md *Nix profile manager: npkg*), DNF search rows without descriptions (GUIDE.md *Package manager: upkg*), and GNU-only userland flags (README *Requirements*). Completed findings are retained in Git history.

## Report structure and verification

Use [TEMPLATE.md](TEMPLATE.md) for the metadata and ten-section structure. Review comments clarify disputed evidence and supersede conflicting proposed acceptance criteria.

Follow [AGENTS.md](../../AGENTS.md) for required verification and documentation ownership. Reproductions must isolate optional tools and use synthetic credentials and package fixtures instead of real upgrades or cleanup.

The requested repair workflow is: fix one coherent issue, commit it, obtain subagent review, address findings, and then proceed to the next issue. Remove each resolved report and index entry once verified; preserve the explanation in its commit. For the ZSH-084 to ZSH-098 cycle, the reports act as a ledger: each keeps a *Work log* section, and the index Status column (Open, In progress, Fixed, Reviewed, Approved) tracks progress per phase. The reports are removed together after the cycle's pull request merges. IDs are stable and must not be renumbered or reused; ZSH-049 through ZSH-080 were used by the fix/e2e-review commits, ZSH-081 through ZSH-083 were resolved by the E2E audit follow-up commits, ZSH-084 through ZSH-102 are tracked above (ZSH-099 was found while verifying ZSH-086; ZSH-101 and ZSH-102 were found during PR #54 review), so the next new report starts at ZSH-103.
