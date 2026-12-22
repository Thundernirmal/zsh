# Open issue reports

This directory contains the open issues and the requirements for their repair. After a repair is verified, or if the owner declines an issue, remove the report. Git history keeps it. [`GUIDE.md`](../../GUIDE.md) describes the current behavior.

## Issue index

There are no open issues.

## Open and close a report

- Use [`TEMPLATE.md`](TEMPLATE.md) for a new report. If a review comment corrects the evidence or the acceptance criteria, the comment has priority.
- Follow [`AGENTS.md`](../../AGENTS.md) for the documents that you must update and the tests that you must run (`zsh scripts/run-tests.zsh`).
- Write the report in ASD-STE100. Refer to the [writing guide](../style/ste100.md).
- To reproduce an issue, isolate the optional tools. Use only test credentials and test packages. Do not use real credentials or package operations that remove data.
- Repair one issue at a time. Commit the repair, get a review from a subagent and repair its findings. Then start the next issue.
- After the repair is verified, remove the report and its entry in the index. Keep the explanation in the commit message.
- Do not change an issue ID or use it again. The next new report has the ID `ZSH-112`.
