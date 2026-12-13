# Security

## What agent-kit touches

- Files under your kit home (default `~/.agents`), the skills folders and global rules files of Claude Code, Codex and agy (one marker-delimited block each), and, if you allow it, two Windows scheduled tasks that run as your user.
- With `-ConnectClaudeMem`: the Codex MCP configuration (`codex mcp add`), agy hooks (`claude-mem antigravity-cli install`) and one setting in `~/.claude-mem/settings.json` (a backup is kept next to it).
- It stores no credentials. Each CLI keeps its own login.

## Things to know

- Delegated workers run real CLIs that can edit files in the project folder you give them. Review the briefs and diffs; keep the default sandboxes and permission modes.
- Core memory and digests are plain text that every app loads. Do not put secrets in them. The consolidation brief tells workers never to add secrets or personal identifiers.
- Run folders (`KIT/runs`) contain briefs and model output. They stay on your machine; delete them when you like.
- Before sharing your fork, run `tools/check-public.ps1` with a local denylist.

## Reporting a vulnerability

Please open a private security advisory on the repository (GitHub: Security tab, "Report a vulnerability") rather than a public issue. Include steps to reproduce and the affected version or commit.
