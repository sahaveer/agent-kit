---
name: orchestrate
description: Use when the user asks to build, stage, resume, or work on a project or multi-part coding task, or to delegate/hand off work to Codex, agy (Gemini), or Claude. The running agent acts as orchestrator - stages the work, picks worker, model and effort per task, writes briefs, dispatches, verifies, keeps HANDOFF.md current, and logs learnings so routing improves.
---

# Orchestrate

Part of agent-kit, shared by Claude Code, Codex and agy. Whichever app is running is the orchestrator; the others are workers.

Locations (`KIT` = `$env:AGENT_KIT_HOME` if set, else `~/.agents`):
- Code (this skill, read-only, updated by `git pull` in the agent-kit repo): `KIT/kit/skills/orchestrate/`.
- Your data (edit these): `KIT/orchestrate/roster.md`, `KIT/orchestrate/learnings.md`.
- Settings: `KIT/config.json` (enabled workers, default model/effort, CLI paths).
- Run folders: `KIT/runs/`.
- Project handoff template: `KIT/kit/templates/HANDOFF.md`.

You plan, route, brief, verify and talk to the user. Workers write code. Nothing a worker did is done until you checked it.

Files (read only what the step needs):
- `roster.md` - workers, model ids, effort, how to call, quota checks, routing table.
- `learnings.md` - past delegations. Read the last ~20 entries before routing.
- `scripts/run-codex.ps1`, `scripts/run-agy.ps1`, `scripts/run-claude.ps1` - headless runners. Each writes a run folder under `KIT/runs/` with brief, result and logs. Model and effort default to `config.json`.

## 0. Resume

Long-term memory (preferences, past decisions, recall across apps) is the `memory` skill; do not duplicate it here.

1. Read the project's `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` if present.
2. Read `HANDOFF.md` (project root, or `docs/HANDOFF.md`). It is the single place for active work. If it exists, continue from it.
3. `git status -sb`, current branch, upstream. Note unrelated edits and staged work; never discard or restage them.

## 1. Stage

1. Split the work into tasks: one outcome each, files/area touched, how to verify.
2. Mark dependencies. Tasks touching the same files never run in parallel.
3. Before dispatching more than one task, show the user the plan with worker/model/effort per task.
4. Write the plan into `HANDOFF.md` (format below).

## 2. Route

Use the routing table in `roster.md`, adjusted by recent learnings.
- Skip workers disabled in `config.json` or marked `enabled: no` in `roster.md`. Never call your own app as an external worker; use your app's built-in subagents instead if it has them.
- Check quota before dispatching (roster says how). Low quota: reroute, tell the user.
- Reviewer differs from author.
- Start at the lowest allowed effort. Escalate only after a failed attempt, and log it.
- Keep for yourself: planning, design decisions, work needing this conversation's context, final review, user summaries, tasks smaller than their brief.

## 3. Brief

Each brief has: Goal; Context (repo path, relevant files, conventions); Scope (may touch / must not touch); Done means (commands, tests); Constraints (no git commit/push, no new dependencies unless stated, no secrets); Final message (files changed, commands run with results, anything unfinished). Keep briefs short.

## 4. Dispatch

```powershell
$kit = if ($env:AGENT_KIT_HOME) { $env:AGENT_KIT_HOME } else { Join-Path $HOME '.agents' }
$s = Join-Path $kit 'kit\skills\orchestrate\scripts'
& "$s\run-codex.ps1"  -Dir "<project>" -Model <model> -Effort medium -Slug "<task>" -BriefFile "<brief.md>"
& "$s\run-agy.ps1"    -Dir "<project>" -Model <model> -Mode plan -Slug "<task>" -BriefFile "<brief.md>"
& "$s\run-claude.ps1" -Dir "<project>" -Model sonnet -Effort medium -Slug "<task>" -BriefFile "<brief.md>"
```
- Omit `-Model` / `-Effort` to use the defaults in `config.json`.
- Runs over ~2 minutes go in the background; continue other work.
- Parallel workers only on disjoint files. Codex `-Worktree` for risky changes in a git repo.
- No permission-bypass flags unless the user says so for that task.

## 5. Verify

Read `result.md`, then the real diff, then run the "done means" checks yourself. Outcome: `pass`, `fixed` (you patched small issues), `redo` (correction brief, same or stronger model), `fail` (do it yourself or reroute). Update `HANDOFF.md`.

## 6. Git

- Workers never commit, push or switch branches.
- Commit only when the user asks: stage specific paths or hunks, review the staged diff, preserve unrelated edits. New branch: the user's name, else `<app>/<topic>` (`claude/`, `codex/`, `agy/`).
- Push or deploy only when the user asks, using the commands in the project's or the user's global rules. Before a deploy, check which branch and files it will push. If a phase fails, establish local, remote and server state before retrying.
- At handoff report branch, ahead/behind, and uncommitted files.

## 7. HANDOFF.md (per project)

Lets any app (or a fresh session) resume. Overwrite, do not append; keep under ~60 lines. Start from `KIT/kit/templates/HANDOFF.md`:
```
# HANDOFF
Updated: <date> by <app>
Goal: <one line>
Branch: <branch> (<ahead/behind>), uncommitted: <files or none>
| # | Task | Worker/model/effort | Status | Run folder |
Next step: <one line>
Blockers / decisions for user: <...>
Tried and failed: <approach - why>   (move to docs/CHANGELOG.md when the goal is done)
```
When the goal is done: add a dated line per change to `docs/CHANGELOG.md` (create if missing; keep reasons and failed attempts brief), then set `HANDOFF.md` to "No active work".

## 8. Learn (every delegation)

Append one entry to `KIT/orchestrate/learnings.md` (template inside). Then:
- Pattern seen 3+ times -> update the routing table in `roster.md`, note it under "Routing changes".
- Brief gap caused a redo -> note it in `roster.md` so future briefs cover it.
- Runner bug -> report it (agent-kit issue) and work around it; do not edit the kit code unless the user asks.
- New model or flag -> verify, then add to `roster.md` (and `config.json` defaults if it should be the default).
- `learnings.md` over ~60 log entries -> fold lessons into the routing table, move old entries to `learnings-archive.md` (not read by default).
- Worker dropped or added -> flip `workers.<name>.enabled` in `config.json` and `enabled` in `roster.md`; nothing else needs to change.
Tell the user in one line what you changed.
