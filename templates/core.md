# Core memory (shared by Claude Code, Codex, agy)

Memory health: UNKNOWN (not checked yet; run the memory health check)
<!-- The line above is rewritten daily by the memory health check. If it is not OK, tell the user at the start of your reply. -->

Loaded every session. Keep under ~120 lines. Only stable, user-level facts. Project state lives in each project's HANDOFF.md; orchestration lessons in the orchestrate learnings.md; everything else in claude-mem if you use it (search it). Edited by the weekly consolidation and by agents when the user states a lasting preference. Never store secrets, tokens, passwords or account details.

## User
- (Fill in: OS and shell, where projects live, how you like answers written.)

## How we work
- Multi-agent setup: the running app (Claude Code, Codex or agy) orchestrates via the `orchestrate` skill; the others are workers. Workers can be enabled or disabled in the agent-kit config.
- Memory system: this file + per-project HANDOFF.md + optional claude-mem recall + weekly consolidation. See the `memory` skill.

## Preferences and decisions
- (Dated one-line bullets, e.g. "YYYY-MM-DD: Prefer small PRs.")
