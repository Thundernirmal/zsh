# Open issue reports

This directory tracks unresolved findings and their repair requirements. Completed or declined reports are removed once verified and remain in Git history; [`GUIDE.md`](../../GUIDE.md) documents current behavior.

## Issue index

All open issues are in [`site-review-2026-12-22.md`](site-review-2026-12-22.md). That document divides the work into packages, so that more than one agent can work at the same time.

| ID | Priority | Issue |
| --- | --- | --- |
| [ZSH-103](site-review-2026-12-22.md#zsh-103-fbr-has-the-incorrect-mutation-class) | P2 | `fbr` has the incorrect mutation class |
| [ZSH-104](site-review-2026-12-22.md#zsh-104-three-tips-are-incorrect-or-not-consistent) | P2 | Three tips are incorrect or not consistent |
| [ZSH-105](site-review-2026-12-22.md#zsh-105-the-credential-example-uses-an-unusual-name) | P2 | The credential example uses an unusual name |
| [ZSH-106](site-review-2026-12-22.md#zsh-106-command-summaries-do-not-give-sufficient-information) | P2 | Command summaries do not give sufficient information |
| [ZSH-107](site-review-2026-12-22.md#zsh-107-there-are-no-update-or-removal-instructions) | P2 | There are no update or removal instructions |
| [ZSH-108](site-review-2026-12-22.md#zsh-108-the-site-uses-the-newest-commit-not-the-latest-release) | P2 | The site uses the newest commit, not the latest release |
| [ZSH-109](site-review-2026-12-22.md#zsh-109-the-text-does-not-use-one-writing-standard) | P2 | The text does not use one writing standard |
| [ZSH-110](site-review-2026-12-22.md#zsh-110-usage-text-does-not-explain-each-option) | P2 | Usage text does not explain each option |
| [ZSH-111](site-review-2026-12-22.md#zsh-111-a-test-fails-without-a-utf-8-locale) | P2 | A test fails without a UTF-8 locale |

## Filing and closing reports

- Use [`TEMPLATE.md`](TEMPLATE.md) for new reports. Review comments clarify disputed evidence and supersede conflicting proposed acceptance criteria.
- Follow [`AGENTS.md`](../../AGENTS.md) for documentation ownership and required verification (`zsh scripts/run-tests.zsh`).
- Isolate optional tools and use synthetic credentials or package fixtures in reproductions—never live credentials or destructive package operations.
- Repair workflow: fix one coherent issue, commit it, obtain subagent review, address findings, and then proceed to the next issue.
- Remove each resolved report and its index entry once verified, keeping the explanation in the commit message.
- Issue IDs are stable and never reused. The next new report starts at `ZSH-112`.
