# Changelog

All notable changes are listed here. Dates are YYYY-MM-DD.

## Unreleased

### Added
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
