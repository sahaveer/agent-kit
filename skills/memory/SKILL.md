---
name: memory
description: Use when saving or recalling long-term memory across sessions and apps (preferences, decisions, past work, "remember this", "what did we do about X"), when the core memory health line is not OK, or to run or review the weekly memory consolidation. Shared by Claude Code, Codex and agy.
---

# Memory

Part of agent-kit, shared by Claude Code, Codex and agy.

Locations (`KIT` = `$env:AGENT_KIT_HOME` if set, else `~/.agents`):
- Code (this skill, read-only): `KIT/kit/skills/memory/` (`consolidate-brief.md`, `scripts/`).
- Your data: `KIT/memory/core.md`, `KIT/memory/lessons.md`, `KIT/memory/digests/`, `KIT/memory/.history/`, `KIT/memory/logs/`.
- Settings: `KIT/config.json` (`memory` and `schedule` sections).

## Layers (cheapest first)

| Layer | Holds | Where | Loaded |
|---|---|---|---|
| Core | Stable user facts, standing preferences | `KIT/memory/core.md` | Every session (global rules import or read it) |
| Project | Active work (overwritten) | `<project>/HANDOFF.md`, `docs/CHANGELOG.md` | On opening the project |
| Project log | Every attempt, failed or working, and why (append-only) | `<project>/docs/DEVLOG.md` | Last ~15 entries on resume |
| Lessons | Reusable lessons from any project (append-only) | `KIT/memory/lessons.md` | Searched by keyword before similar work |
| Orchestration | Which worker/model works for what | `KIT/orchestrate/learnings.md` | When routing |
| Recall (optional) | Everything else, searchable | claude-mem, auto-captured from sessions | Only when searched |
| Digests | Weekly summaries | `KIT/memory/digests/<YYYY>-W<ww>.md` | Only when asked about a past week |

Tokens are spent only when text enters context. Load the smallest layer that answers the question.

## Save

- User states a lasting preference or rule -> add a dated bullet to `core.md` "Preferences and decisions". Keep it one line.
- A decision or lesson worth recalling but not needed every session -> claude-mem `save_memory({text, title, project})` if claude-mem is connected; otherwise a dated line in the project's `HANDOFF.md` or `docs/CHANGELOG.md`.
- Project progress -> that project's `HANDOFF.md` (see `orchestrate`).
- An attempt that failed, hit a limit, or worked after others failed -> append to the project's `docs/DEVLOG.md`; if it would help another project, also append to `KIT/memory/lessons.md` (format and rules in `orchestrate` section 8). Never rewrite either file.
- Never save secrets, tokens, passwords or anything the user asked not to keep.

## Recall

1. `core.md` is already in context.
2. Project question -> read `HANDOFF.md` / `CHANGELOG.md`; "what did we try" -> `docs/DEVLOG.md`.
3. "Have we solved this before" or starting work that others may have hit (login, auth, a library, CLI or OS quirk) -> search `KIT/memory/lessons.md` by keyword, read only matching entries.
4. Otherwise claude-mem (if connected), three steps: `search({query, project})` for an index -> `timeline({anchor})` around useful hits -> `get_observations({ids})` only for the records you need. Never dump everything.
5. Say when a memory may be stale; verify files, flags or versions it names before relying on them.

## Health

`scripts/health-check.ps1` runs daily if scheduled (task `<prefix>-HealthCheck`, no tokens) and rewrites the `Memory health:` line in `core.md`. If that line is not OK, tell the user at the start of your reply, quoting it. Common fix: an expired CLI login (for example `claude auth login`). Do not restart the claude-mem worker unless a claude-mem notice says to.

## Weekly consolidation

`scripts/consolidate.ps1` runs weekly if scheduled (task `<prefix>-Consolidate`; runs later if the PC was off). Run it by hand any time:
```powershell
$kit = if ($env:AGENT_KIT_HOME) { $env:AGENT_KIT_HOME } else { Join-Path $HOME '.agents' }
& (Join-Path $kit 'kit\skills\memory\scripts\consolidate.ps1') -Days 7
```
It backs up `core.md` to `.history/`, exports the last N days of claude-mem observations and summaries read-only (`scripts/export-recent.py`; skipped if claude-mem is not enabled in config), then asks the first enabled worker in `memory.consolidationOrder` to follow `consolidate-brief.md`. Log: `KIT/memory/logs/consolidate-<date>.log`. If core.md fails a sanity check afterwards, the backup is restored.

The consolidation never deletes claude-mem rows. It curates the small layers instead: `core.md` stays lean, the digest keeps the week, claude-mem keeps the raw history for search.

To review or undo a consolidation: compare `core.md` with the newest file in `.history/`, copy back if needed.
