---
name: orchestrate
description: Use when the user asks to build, stage, resume, or work on a project or multi-part coding task, or to delegate/hand off work to Codex, agy (Gemini), or Claude, or to document what a built app does (docs/FEATURES.md from the code, mapped with graphify). The running agent acts as orchestrator - stages the work, picks worker, model and effort per task, writes briefs, dispatches, verifies, keeps HANDOFF.md current, appends every attempt (failed or working) to the project DEVLOG and reusable lessons to the cross-project lessons file, and logs learnings so routing improves.
---

# Orchestrate

Part of agent-kit, shared by Claude Code, Codex and agy. Whichever app is running is the orchestrator; the others are workers.

Locations (`KIT` = `$env:AGENT_KIT_HOME` if set, else `~/.agents`):
- Code (this skill, read-only, updated by `git pull` in the agent-kit repo): `KIT/kit/skills/orchestrate/`.
- Your data (edit these): `KIT/orchestrate/roster.md`, `KIT/orchestrate/learnings.md`, `KIT/memory/lessons.md` (cross-project lessons, append-only).
- Settings: `KIT/config.json` (enabled workers, default model/effort, CLI paths).
- Run folders: `KIT/runs/`.
- Project templates: `KIT/kit/templates/HANDOFF.md` (current state, overwritten), `KIT/kit/templates/DEVLOG.md` (history, append-only), `KIT/kit/templates/FEATURES.md` (what the built app does, from the code).

You plan, route, brief, verify and talk to the user. Workers write code. Nothing a worker did is done until you checked it.

Files (read only what the step needs):
- `roster.md` - workers, model ids, effort, how to call, quota checks, routing table.
- `learnings.md` - past delegations. Read the last ~20 entries before routing.
- `scripts/run-codex.ps1`, `scripts/run-agy.ps1`, `scripts/run-claude.ps1` - headless runners. Each writes a run folder under `KIT/runs/` with brief, result and logs. Model and effort default to `config.json`.

## 0. Resume

Long-term memory (preferences, past decisions, recall across apps) is the `memory` skill; do not duplicate it here.

1. Read the project's `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` if present.
2. Read `HANDOFF.md` (project root, or `docs/HANDOFF.md`). It is the single place for active work. If it exists, continue from it.
3. Read the last ~15 entries of `docs/DEVLOG.md` if present, so you do not retry what already failed.
4. Search `KIT/memory/lessons.md` for the task's keywords (login, auth, the library, tool or service involved). Read only matching entries. Prefer an approach that worked elsewhere; do not repeat one that failed there unless conditions differ.
5. `git status -sb`, current branch, upstream. Note unrelated edits and staged work; never discard or restage them.

### Project requirements

Read `docs/REQUIREMENTS.md` before planning and before every change. Create it at project intake from the initial instructions. For existing projects, recover confirmed requirements and previous corrections from specs, requests and DEVLOG, linking sources and marking open questions. Keep it across handoffs.

Record each new request or correction when received, with date, expected behavior, acceptance check and status. Update status and test references as work progresses. Keep superseded entries with a dated link to the user-directed replacement. Resolve ambiguous conflicts with the user before changing the affected behavior.

Compare the plan against all active requirements. Put affected entries in each worker brief and verify them before completion. Add or run regression tests where feasible, otherwise document manual checks and flag gaps. For example, when replacing a transcription engine, replay cases that exposed earlier transcript errors and check the corrected output against the same expectations.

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

Read `result.md`, then the real diff, then run the "done means" checks yourself. Outcome: `pass`, `fixed` (you patched small issues), `redo` (correction brief, same or stronger model), `fail` (do it yourself or reroute). Update `HANDOFF.md` and append to `docs/DEVLOG.md` (section 8).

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
Tried and failed: <approach - why>   (short summary; full history is appended to docs/DEVLOG.md)
```
When the goal is done: add a dated line per change to `docs/CHANGELOG.md` (create if missing), then set `HANDOFF.md` to "No active work". `docs/DEVLOG.md` keeps the full history, so nothing is lost when HANDOFF is overwritten.

## 8. DEVLOG.md (per project) and lessons.md (all projects)

Both are append-only: never overwrite, reorder or trim them; add entries at the bottom. No secrets, tokens, passwords or account details.

`docs/DEVLOG.md` (create from `KIT/kit/templates/DEVLOG.md` if missing) records how the project got here. Append one entry whenever an attempt teaches something, whoever made it (you, a worker, the user):
- a method tried and failed or hit a limit (quote the decisive error), then what you switched to;
- the approach that finally worked, with the detail that made it work;
- a design decision and the rejected alternative.
Skip routine steps that taught nothing. Workers do not write it; you write it from their result and your verification.

`KIT/memory/lessons.md` is shared by every project. When a DEVLOG entry would save time in a different project (auth or login methods, a library or CLI limitation, an OS quirk, a deploy gotcha, a workaround), also append a lesson there, written so it makes sense without this project's context, with tags for searching. Same lesson seen again: append a short entry that confirms or corrects it and references the earlier date; do not edit the old one.

## 9. FEATURES.md (what the built app does)

When the user asks what the app does, for a features list or app documentation, or when a goal that changed behavior is done, write `docs/FEATURES.md` from the code, using a graphify knowledge graph to map it. Follow these steps in order.

1. Check graphify: run `graphify --version`.
   - Missing: first teach the user in a few lines. graphify (PyPI package `graphifyy`, official repo safishamsi/graphify) turns a project folder into a knowledge graph: files, functions, classes and how they call each other, grouped into communities. Code is parsed locally with tree-sitter; only docs, papers and images are sent to an LLM, and only on a full build in the assistant. It writes `graphify-out/` with `GRAPH_REPORT.md` (summary, core modules, communities), `graph.json` and `graph.html` (open it in a browser to explore). Then ask before installing. Install with `uv tool install graphifyy` (if `graphify` is not found after, run `uv tool update-shell` and open a new terminal); without uv use `pipx install graphifyy`. Then register the skill for the running app: `graphify install --platform <claude|codex|antigravity-windows>`. User declines: skip to step 3 and map the code by reading it.
   - Installed but `graphify --version` warns that the skill and package versions differ: tell the user and suggest `uv tool upgrade graphifyy` (or `pip install -U graphifyy` if it was installed with pip). Do not run `graphify install` while the package is older than the skill; it downgrades the skill.
2. Update the graph from the project root: `graphify update .` (code only, no LLM, no tokens; also builds the first graph). After large deletions or refactors it may refuse to shrink the graph; rerun with `--force`. For a full build that also reads docs and images, the user can run the graphify skill in their assistant (`/graphify .` in Claude Code). Ask the user once whether `graphify-out/` should be committed or added to `.gitignore`; record the answer in `HANDOFF.md`.
3. Map the app. Read `graphify-out/GRAPH_REPORT.md` (core modules, communities, surprising connections). Use `graphify query "<question>"` and `graphify explain "<node>"` for specific areas. Then confirm against the real code: entry points, routes or endpoints, UI pages and components, data models and migrations, external calls, background jobs, config and env var names. The graph is a map; every claim in FEATURES.md must be checked in the code.
4. Write `docs/FEATURES.md` from `KIT/kit/templates/FEATURES.md`: overview, one block per user-visible feature (frontend, backend, data, external services, status), architecture (frontend, backend, data, integrations, background work, config, core modules), how to run, test and deploy, and gaps. Overwrite it; it describes the current code. Name env vars and config keys, never their values. A large codebase is a good task for a worker: give it the graph report and this template, then verify its draft yourself.
5. Append a DEVLOG entry (refresh date, graph size, anything surprising). Tell the user where FEATURES.md and `graphify-out/graph.html` are.

## 10. Learn (every delegation)

Append one entry to `KIT/orchestrate/learnings.md` (template inside). Then:
- Pattern seen 3+ times -> update the routing table in `roster.md`, note it under "Routing changes".
- Brief gap caused a redo -> note it in `roster.md` so future briefs cover it.
- Runner bug -> report it (agent-kit issue) and work around it; do not edit the kit code unless the user asks.
- New model or flag -> verify, then add to `roster.md` (and `config.json` defaults if it should be the default).
- `learnings.md` over ~60 log entries -> fold lessons into the routing table, move old entries to `learnings-archive.md` (not read by default).
- Worker dropped or added -> flip `workers.<name>.enabled` in `config.json` and `enabled` in `roster.md`; nothing else needs to change.
Tell the user in one line what you changed.
