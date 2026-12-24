# Changelog

All notable changes are listed here. Dates are YYYY-MM-DD.

## Unreleased

### Added
- Ticket workflow in `orchestrate`: the settled plan becomes tickets with owner, model, effort, files, dependencies and check; only the lead closes a ticket; a user change reopens only affected tickets. `run-codex.ps1` no longer hangs when stdin is left open. Video phase P1 now uses the standard lead.
- Must-have and useful skills per project type (`install-skills.ps1 -List -For <type>`), checked at project start, with grill-me first for every project. Impeccable and Material 3 joined the catalog.
- Progressive disclosure for skills: shorter global rules block, `orchestrate` detail moved to `references/`, and one-line catalog summaries in `install-skills.ps1 -List`.
- Recommended third-party skill catalog and installer with dry runs, revision tracking, project-scoped links, and an optional default tier during setup.
- Append-only logs so history survives `HANDOFF.md` being overwritten: per-project `docs/DEVLOG.md` (every attempt, failed or working, and why; template `templates/DEVLOG.md`) and cross-project `KIT/memory/lessons.md` (reusable lessons, searched by tag before similar work; seeded by the installer). Wired into the `orchestrate` and `memory` skills and the global rules block.
- `docs/FEATURES.md` per project (template `templates/FEATURES.md`): what the built app does, per feature with frontend, backend, data and external services, plus architecture and run/test/deploy. The orchestrator maps the code with graphify (`graphify update .`), explaining and offering to install it if missing; the installer and `docs/INSTALL-CLIS.md` point to it as optional.
- `orchestrate` skill with headless runners for Codex CLI, agy and Claude Code CLI; run folders per delegated task.
- `memory` skill: core memory file, optional claude-mem recall, daily health check, weekly consolidation with backup and sanity-check rollback.
- `lib/AgentKit.psm1`: one shared module for kit home, config (user `config.json` merged over `config/agent-kit.example.json`), CLI resolution, run folders, junctions and marker blocks.
- `install.ps1` / `uninstall.ps1`: idempotent install with dry run (`-WhatIf`), junctions for Claude Code and Codex, generated pointer stubs for agy, marker-delimited global rules blocks, optional claude-mem wiring and scheduled tasks.
- `bootstrap.ps1`: one-command clone or update, optional auto-refresh after `git pull` (`.githooks/post-merge`), then install.
- First-run setup questions in `install.ps1` (data folder, apps, CLI paths, default models, schedule, claude-mem), saved in `config.json` under `install`; `-Reconfigure`, `-Unattended`, `-Yes`. Non-default kit home is remembered in the clone's local git config.
- `docs/INSTALL-CLIS.md`: official install and login commands for Claude Code, Codex CLI and Antigravity CLI on Windows, macOS and Linux; the installer prints the Windows command for any CLI it does not find.
- `tools/check-public.ps1` personal-data scanner with a local denylist, and an optional pre-commit hook.

### Fixed
- Safeguarded Codex claude-mem launcher migration, skipped fully installed agy hooks, restored core memory after failed consolidation, and reported failed stats probes. Added offline regression tests.

### Fixed
- Rules-file marker block now uses the file's dominant line ending (no mixed CRLF/LF).
- 2026-12-21 R9 automatic project routing and worker delegation guards. See docs/DEVLOG.md.
2026-12-21 Added adaptive lead and worker recommendations across projects with medium defaults and video phase support.
