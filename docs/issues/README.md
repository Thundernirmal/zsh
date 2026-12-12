# Open issue reports

This directory tracks unresolved findings and their repair requirements. Completed or declined reports are removed once verified and remain in Git history; [`GUIDE.md`](../../GUIDE.md) documents current behavior.

## Issue index

No reports are open.

## Filing and closing reports

- Use [`TEMPLATE.md`](TEMPLATE.md) for new reports.
- Follow [`AGENTS.md`](../../AGENTS.md) for documentation ownership and required verification (`zsh scripts/run-tests.zsh`).
- Isolate optional tools and use synthetic credentials or package fixtures in reproductions—never live credentials or destructive package operations.
- Remove each resolved report and its index entry once verified, keeping the explanation in the commit message.
- Issue IDs are stable and never reused. The next new report starts at `ZSH-103`.
