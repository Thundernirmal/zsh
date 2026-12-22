# Open issue reports

This directory contains the open issues and the requirements for their repair. After a repair is verified, or if the owner declines an issue, remove the report. Git history keeps it. [`GUIDE.md`](../../GUIDE.md) describes the current behavior.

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

## Open and close a report

- Use [`TEMPLATE.md`](TEMPLATE.md) for a new report. If a review comment corrects the evidence or the acceptance criteria, the comment has priority.
- Follow [`AGENTS.md`](../../AGENTS.md) for the documents that you must update and the tests that you must run (`zsh scripts/run-tests.zsh`).
- Write the report in ASD-STE100. Refer to the [writing guide](../style/ste100.md).
- To reproduce an issue, isolate the optional tools. Use only test credentials and test packages. Do not use real credentials or package operations that remove data.
- Repair one issue at a time. Commit the repair, get a review from a subagent and repair its findings. Then start the next issue.
- After the repair is verified, remove the report and its entry in the index. Keep the explanation in the commit message.
- Do not change an issue ID or use it again. The next new report has the ID `ZSH-112`.
