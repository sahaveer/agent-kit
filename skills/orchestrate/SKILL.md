---
name: orchestrate
description: Use when the user asks to start or build a project or app, or to stage, resume, or work on a project or multi-part coding task, or to delegate/hand off work to Codex, agy (Gemini), or Claude, or to document what a built app does (docs/FEATURES.md from the code, mapped with graphify). The running agent acts as orchestrator - stages the work, picks worker, model and effort per task, writes briefs, dispatches, verifies, keeps HANDOFF.md current, appends every attempt (failed or working) to the project DEVLOG and reusable lessons to the cross-project lessons file, and logs learnings so routing improves.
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
- `references/project-start.md` - skill check and grilling for a new project. `references/requirements.md` - how to keep `docs/REQUIREMENTS.md`. `references/features.md` - how to write `docs/FEATURES.md`. Paths are relative to this skill's real folder.
- `scripts/run-codex.ps1`, `scripts/run-agy.ps1`, `scripts/run-claude.ps1` - headless runners. Each writes a run folder under `KIT/runs/` with brief, result and logs. Model and effort default to `config.json`.

## Automatic model selection

Assigned workers skip routing and perform only their brief. Otherwise select the lead before planning on the first request, after reading handoff context on resume, and at every phase boundary. Reassess each independent task separately. Use the current decision, not elapsed project time. Move directly up or down as needed. Explicit user choices win.

Run this read-only helper yourself from any project, substituting the host and complexity. Use the configured kit home if set.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME/.agents/kit/skills/orchestrate/scripts/route.ps1" -Lead codex -Complexity standard
```

Lead values are claude, codex and agy. Choose routine, standard or complex per section 2. For video-routing projects only, pass -VideoPhase P1 through P7 instead, plus -Complexity for a saved or inferred override. Pass -PinnedModel for an explicit lead pin. Gemini uses the medium variant across tiers unless configured otherwise. Higher effort is optional for exceptional difficulty or repeated failure. Omit unsupported effort controls.

Use returned candidates for section 2 after quota and model checks. If the helper cannot run, apply the same policy from config and roster. A candidate is not a confirmed switch. If a different lead would help but switching is unavailable, briefly recommend it and continue with the current lead and appropriate workers. Never start a nested interactive session.

## Project start

New project or app, or a first session in one with no `docs/REQUIREMENTS.md`: read `references/project-start.md` and follow it before planning or code. It checks the must-have skills for the project type, then starts with grilling. Skip it when resuming, and for small changes.

## 0. Resume

Long-term memory (preferences, past decisions, recall across apps) is the `memory` skill; do not duplicate it here.

1. Read the project's `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` if present.
2. Read `HANDOFF.md` (project root, or `docs/HANDOFF.md`). It is the single place for active work. If it exists, continue from it.
3. Read the last ~15 entries of `docs/DEVLOG.md` if present, so you do not retry what already failed.
4. Search `KIT/memory/lessons.md` for the task's keywords (login, auth, the library, tool or service involved). Read only matching entries. Prefer an approach that worked elsewhere; do not repeat one that failed there unless conditions differ.
5. `git status -sb`, current branch, upstream. Note unrelated edits and staged work; never discard or restage them.

### Project requirements

Read `docs/REQUIREMENTS.md` before planning and before every change, and check the plan against every active entry. When the file is missing, or you need to add, change or supersede an entry, read `references/requirements.md` first. Put affected entries in each worker brief and verify them before completion, including past fixes.

## 1. Stage

Settle the plan first, then turn it into tickets. Decide everything a ticket needs before any work starts, so no worker has to guess.

1. Split the work into tickets: one outcome each. Settle open choices with the user before issuing the tickets that depend on them.
2. Fill in every field:
   - `ID`: `T1`, `T2`... Never reuse an ID.
   - `Outcome`: one line.
   - `Owner`: self, codex, agy or claude (a subagent, or the runner when Claude is not the lead).
   - `Model / effort`: an exact model id from `roster.md`, chosen for this ticket (section 2). Medium effort by default.
   - `Files`: what it may touch.
   - `Needs`: tickets that must be done first, or `-`.
   - `Done means`: the check the lead will run.
   - `Status`: `todo`, `running`, `review`, `done`, `redo`, `blocked` or `dropped`.
3. Tickets touching the same files never run in parallel.
4. Write the tickets into `HANDOFF.md` (section 7). Before dispatching more than one, show the user the table, unless project rules ask for shorter replies.
5. Issue every ticket whose `Needs` are done. The brief (section 3) is the ticket plus its context. Tickets for `self` follow the same steps, including the check.

Work smaller than its brief needs no ticket: do it directly.

### When the user changes something

1. Compare the change with the ticket table. Name the tickets it touches and every ticket that needs them.
2. Not started: edit the ticket. Running: stop it if its result would be useless, otherwise let it finish and mark it `redo`. Done: mark it `redo`, or add a new ticket for a new outcome.
3. Leave all other tickets and their checked results alone. Record the change in `docs/REQUIREMENTS.md`.
4. Choose owner and model again only for the changed tickets. If the change alters the goal or most tickets, settle the plan again instead of patching it.

## 2. Route automatically

On the first project request, resume or change of task, apply this without a command. Opening an idle folder authorizes no work. Assigned workers only complete their brief and report evidence. Never dispatch from a worker.

1. Infer the next decision from the request and handoff. Respect explicit choices and project routing rules. Use medium effort where supported. Routine intake and mechanical edits suit Haiku or the roster's fast coder. Normal work suits Sonnet or the default coder. Reserve Opus or the strongest coder for difficult architecture, ambiguity or failed attempts. Use the visual specialist for image review. Choose again when complexity drops.
2. Select the lead via host controls only when available. If pinned or switching is unavailable, retain the session and send the substantive task to the best available model. Never rewrite global model settings per task or claim an unverified switch.
3. Check enabled apps, executable availability and quota before dispatch. Explicitly pass the chosen model and medium effort (medium model variant for agy). Use each available app for a useful distinct slice when the work warrants it. For example split implementation, tests and independent review. Keep tiny tasks local. Avoid duplicate runs and unnecessary context. Share only authorized minimum inputs.
4. Dispatch with the runners below, verify results and record actual assignments in the handoff. If unavailable, denied or limited, respect restrictions and reassign unfinished work or finish locally. Report blockers briefly.

Use the routing table in `roster.md`, adjusted by recent learnings.
- Skip workers disabled in `config.json` or marked `enabled: no` in `roster.md`. Never call your own app as an external worker; use your app's built-in subagents instead if it has them.
- Check quota before dispatching (roster says how). Low quota: reroute, tell the user.
- Reviewer differs from author.
- Default to medium over historical effort suggestions. Log any escalation after failure.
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

A finished worker moves its ticket to `review`, never to `done`. Only the lead sets `done`. Read `result.md`, then the real diff or output file, then run the ticket's "done means" check yourself. A worker's own claim that it passed is not proof. Check that it stayed inside its files. Outcome: `pass`, `fixed` (you patched small issues), `redo` (correction brief, same or stronger model), `fail` (do it yourself or reroute). Update `HANDOFF.md` and append to `docs/DEVLOG.md` (section 8).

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
| ID | Outcome | Owner | Model / effort | Files | Needs | Done means | Status | Run folder |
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

When the user asks what the app does, for a features list or app documentation, or when a goal that changed behavior is done, read `references/features.md` and follow it to write `docs/FEATURES.md` from the code. Otherwise do not load it.

## 10. Learn (every delegation)

Append one entry to `KIT/orchestrate/learnings.md` (template inside). Then:
- Pattern seen 3+ times -> update the routing table in `roster.md`, note it under "Routing changes".
- Brief gap caused a redo -> note it in `roster.md` so future briefs cover it.
- Runner bug -> report it (agent-kit issue) and work around it; do not edit the kit code unless the user asks.
- New model or flag -> verify, then add to `roster.md` (and `config.json` defaults if it should be the default).
- `learnings.md` over ~60 log entries -> fold lessons into the routing table, move old entries to `learnings-archive.md` (not read by default).
- Worker dropped or added -> flip `workers.<name>.enabled` in `config.json` and `enabled` in `roster.md`; nothing else needs to change.
Tell the user in one line what you changed.
