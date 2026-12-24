# Installing the agent CLIs

agent-kit connects three command-line agents. You need **at least one**; each extra one becomes an extra worker the orchestrator can use. Install them, log in once, then run agent-kit's installer. It detects which ones are on your PATH.

| CLI | Command | Account |
|---|---|---|
| Claude Code (Anthropic) | `claude` | Claude subscription or Anthropic Console |
| Codex CLI (OpenAI) | `codex` | ChatGPT plan or OpenAI API key |
| Antigravity CLI (Google, Gemini) | `agy` | Google account, Google Cloud project or Gemini API key |

Commands below are copied from each vendor's official page (checked 2026-12-13). Vendors change them; if one fails, use the linked page.

> **Platform support.** agent-kit itself (install script, scheduled tasks, links) currently runs on **Windows only**. The CLIs below run on Windows, macOS and Linux; on macOS/Linux you can install and use them today, but agent-kit's installer is not ported yet. See "macOS and Linux" at the end.

> **Piping a script into a shell** (`irm ... | iex`, `curl ... | bash`) runs code from the internet. Every command here comes from the vendor's own domain. If you prefer, open the URL in a browser and read the script first, or use a package manager line instead.

## Windows (PowerShell)

### Claude Code
Source: https://code.claude.com/docs/en/setup

```powershell
irm https://claude.ai/install.ps1 | iex
```
Alternatives: `winget install Anthropic.ClaudeCode`, or `npm install -g @anthropic-ai/claude-code@latest` (Node.js 18+).
Git for Windows is optional but recommended (Claude Code then uses Git Bash for shell commands).

Log in: run `claude` and follow the browser prompts. Check: `claude --version`, `claude doctor`.
Updates: the native install updates itself; `claude update` forces it.

### Codex CLI
Source: https://github.com/openai/codex

```powershell
powershell -ExecutionPolicy ByPass -c "irm https://chatgpt.com/codex/install.ps1 | iex"
```
Alternative: `npm install -g @openai/codex`.

Log in: run `codex` and choose "Sign in with ChatGPT" (or set up an API key, see the README). Check: `codex --version`.

### Antigravity CLI (agy)
Source: https://antigravity.google/docs/cli

```powershell
irm https://antigravity.google/cli/install.ps1 | iex
```
It installs to `%LOCALAPPDATA%\agy\bin` and adds that folder to your PATH.

Log in: run `agy` and pick a method (Google OAuth in the browser for personal accounts; a Google Cloud project for business; headless prints a URL and asks for the code). Check: `agy --version`. Quota: `agy usage`.
Updates: agy updates itself in the background.

### After installing on Windows
1. Open a **new** PowerShell window so PATH changes apply, and check each CLI you installed with `--version`.
2. Start each CLI once and log in. agent-kit never handles your logins or keys.
3. Install agent-kit (see the README): it finds every CLI on PATH and offers to set each one up. If a CLI is installed somewhere not on PATH, the installer asks for its full path and saves it in your `config.json`.

## macOS and Linux

The CLIs:

| CLI | macOS / Linux command | Package manager alternative |
|---|---|---|
| Claude Code | `curl -fsSL https://claude.ai/install.sh \| bash` | `brew install --cask claude-code`; apt/dnf/apk per the setup page |
| Codex CLI | `curl -fsSL https://chatgpt.com/codex/install.sh \| sh` | `brew install --cask codex`, `npm install -g @openai/codex` |
| Antigravity CLI | `curl -fsSL https://antigravity.google/cli/install.sh \| bash` (installs to `~/.local/bin/agy`) | none documented |

Log in and check exactly as on Windows (`claude`, `codex`, `agy`; then `--version`).

agent-kit on macOS/Linux: **not supported yet**. The skills themselves are plain Markdown and would work, but the installer, runners and memory scripts are PowerShell and use Windows junctions and Task Scheduler. A port would use symlinks, `cron`/`launchd`, and either PowerShell 7 (`pwsh`) or shell equivalents. Until then, use a Windows machine for agent-kit, or contribute the port.

## Optional: claude-mem (searchable memory across all three apps)

agent-kit works without it (core memory, HANDOFF.md and digests still work). With it, every app can search past sessions. Install it as a Claude Code plugin following https://github.com/thedotmack/claude-mem, then run agent-kit's installer with `-ConnectClaudeMem` (or answer yes when asked). It also needs Node.js and Python 3.

## Optional: graphify (code knowledge graph for FEATURES.md)

The orchestrate skill uses graphify to map a project before writing `docs/FEATURES.md` (what the built app does: features, frontend, backend, data, integrations). Without it the orchestrator reads the code directly; with it, mapping is faster and cheaper. If it is missing, the orchestrator explains it and asks before installing.

The PyPI package is `graphifyy` (two y's); the command is `graphify`. Official repo: https://github.com/Graphify-Labs/graphify.

```powershell
uv tool install graphifyy
```
No uv: `pipx install graphifyy`. If `graphify` is not found afterwards, run `uv tool update-shell` and open a new terminal. Then register its skill with your app, for example `graphify install --platform claude` (also `codex`, `antigravity-windows`). Build or refresh a project's code graph with `graphify update .` from the project root (local, no LLM). Output goes to `graphify-out/`.

## Troubleshooting

- `'<cli>' is not recognized`: open a new terminal; if still missing, add the install folder to your user PATH, or set `workers.<name>.cli` in `~/.agents/config.json` to the full path.
- Login expired: run the CLI interactively once and log in again. The daily memory health check reports expired logins on the `Memory health:` line.
- A worker keeps failing on limits: set `workers.<name>.enabled` to `false` in `config.json`; the orchestrator routes around it.
