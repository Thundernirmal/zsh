# ZSH-086: the zi preview lays out ls for the terminal width

| Field | Value |
| --- | --- |
| Status | Approved |
| Priority | P2: the directory preview is unreadable in every split layout; no functional failure |
| Audit date | 2026-12-12 |
| Audited baseline | `df878a6` on `master` |
| Affected surface | `zi` and other zoxide interactive pickers |
| Evidence | Captured in a 113-column Rex pane with fzf 0.75.0 |

## Summary

The zoxide picker previews a directory with `ls -Cp`. Inside an fzf preview, `COLUMNS` still holds the full terminal width, while the preview pane is about half that. `ls` lays out its columns for the wider width, so every row wraps onto a `↳` continuation and the column grid breaks.

## Affected code and documentation

- `_zsh_zoxide_refresh_fzf_opts` in `30-zoxide.zsh:29-33`, which builds `preview_command`.
- GUIDE.md *Zoxide and fzf*.

## Trigger and reproduction

```zsh
zi                       # in a terminal of 100+ columns, so the preview sits on the right
echo x | fzf --preview 'echo C=$COLUMNS P=$FZF_PREVIEW_COLUMNS'
```

Observed in a 113-column pane: the second command shows `C=113 P=49`, and the zi preview shows rows such as `docs/  10-history.zsh  40-fzf.zsh` followed by `↳62-cgm.zsh ...`.

## Current behavior and impact

The directory preview, zi's main aid for choosing a destination, is jumbled at the default wide layout.

## Root cause

fzf exports `FZF_PREVIEW_COLUMNS` but leaves `COLUMNS` alone. GNU `ls -C` sizes its output from `COLUMNS` when stdout is not a terminal.

## Fix goal and expected behavior

The preview fits the preview pane, for example `ls -Cp -w "$FZF_PREVIEW_COLUMNS"`, with a sensible fallback when that variable is unset.

## Implementation constraints

The preview runs in fzf's shell, so it may only use preview placeholders and its own environment. Keep the `NO_COLOR` variant. Changing the preview string changes `_ZO_FZF_OPTS`, so tests that pin it need updating.

## Acceptance criteria

- [ ] At 113 columns the zi preview shows no wrapped `ls` rows.
- [ ] The narrow stacked layout still renders.
- [ ] A test asserts that the preview uses the preview width.

## Validation plan

Update the zoxide or fzf option assertions, add a PTY check in `scripts/test-fzf-pty.py` if practical, then run `zsh scripts/run-tests.zsh`.

## References

fzf manual, *Preview window* (`FZF_PREVIEW_COLUMNS`); GNU coreutils `ls -w`.

## Review

**Verdict:** Verified (2026-12-12, real Rex terminal at 113×38).

- Reproduced `zi` in a 113-column split layout: every `ls -Cp` output line in the right preview pane wrapped onto a `↳` continuation row (e.g., `docs/  10-history.zsh  40-fzf.zsh` followed by `↳62-cgm.zsh  80-tips.zsh  init.zsh`).
- Confirmed `30-zoxide.zsh:29-33` invokes `command ls -Cp` without passing `-w "${FZF_PREVIEW_COLUMNS:-80}"` (or equivalent).

## Work log

- 2026-12-12: report verified in review; queued for its phase (see the index).
- 2026-12-12 (phase 2): fixed. The `zi` preview in `30-zoxide.zsh` passes `-w "${FZF_PREVIEW_COLUMNS:-${COLUMNS:-80}}"` to `ls`, so its columns wrap at the preview pane's width rather than the terminal's (fzf keeps `COLUMNS` at the terminal width inside previews). New check in `scripts/test-preview.py` sets `COLUMNS=113 FZF_PREVIEW_COLUMNS=40` and asserts no line is wider than 40. It fails without the fix (widest line 111). Checked live in Rex at 113 columns. GUIDE.md *Zoxide and fzf* notes the preview wraps to its pane.
  - Live check: confirmed in a fresh Rex tab (two `ls` columns inside a 52-column preview, no wrapped lines). In the long-lived review pane the old preview still showed, because nested shells had piled up copies of the old managed `_ZO_FZF_OPTS`, and fzf honours the last copy. That defect predates this fix and is filed as ZSH-099 (phase 3).
- 2026-12-12 (phase 2 review): a subagent reviewed `dd091f1` from a detached worktree, in fresh Rex windows that loaded the worktree's config at 113, 100, 80, 64, 50, 40, and 36 columns. The suite passed in a real terminal (exit 0, 2786 checks) and when piped. Verdict: fixed. At 113 columns `zi` shows a two-column grid in the 52-column preview with no wrapped rows; at 64 columns the stacked preview is fine.
- 2026-12-12 (PR #54): **Approved.** The preview passes the pane width to `ls`, with coverage for the stacked layout.
