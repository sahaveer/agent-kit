# Worker roster

Your copy: edit freely. Verified: <YYYY-MM-DD>. Model ids change often; re-check with `codex debug models`, `agy models`, `claude --help` and update this file and `config.json` (`workers.<name>.defaultModel`).
To drop or add a worker, flip `enabled` in `config.json` (`workers.<name>.enabled`) and here. The orchestrator is whichever app is running; it never calls its own CLI as a worker.

## Workers

### Codex CLI (OpenAI) - enabled: yes
- Runner: `scripts/run-codex.ps1` (`codex exec -m <model> -c model_reasoning_effort=<effort> -s <sandbox> -C <dir> -o <file> --json`).
- Effort: `low` | `medium` | `high` | `xhigh` (higher levels depend on the model; check `codex debug models`).
- Sandbox: `read-only` (analysis/review) or `workspace-write` (coding, default). Never `danger-full-access` without the user's say.
- Quota: no CLI command. Interactive `codex` -> `/status` shows limits. A run failing on usage limits: reroute, tell the user.

| Model id (example) | Use for |
|---|---|
| `<default coder>` | Features, bug fixes, tests. |
| `<strongest>` | Hard refactors, tricky algorithms, deep debugging, second-opinion review. |
| `<visual>` | UI from screenshots, visual understanding. |
| `<cheap/fast>` | Mechanical edits, boilerplate, simple scripts. |

### agy (Antigravity CLI, Gemini) - enabled: yes
- Runner: `scripts/run-agy.ps1` (`agy -p <prompt> --model <model> --mode <accept-edits|plan>`, run inside the project dir).
- Models: list with `agy models` (effort is part of the model id).
- Quota: `agy usage` (weekly and 5-hour remaining %). Below `workers.agy.lowWeeklyQuotaPercent` in config: last resort only.
- Headless print mode cannot use MCP tools (for example claude-mem search): put needed context in the brief.

### Claude Code CLI (Anthropic) - enabled: yes
- Runner: `scripts/run-claude.ps1` (`claude -p --model <model> --effort <effort> --permission-mode <acceptEdits|plan>`, run inside the project dir).
- Models: `haiku` | `sonnet` | `opus` aliases. Effort: `low` | `medium` | `high` | `xhigh` | `max` (`max` only when the user asks).
- When Claude Code is the orchestrator, use its built-in Agent tool (same models and effort) instead of this runner.
- Quota: depends on your plan; no CLI check. Limit errors: reroute, tell the user.

## Routing table (initial guesses - tune from learnings.md)

Use the first enabled choice. "Claude x" means a Claude subagent (or `run-claude.ps1` when Claude is not the orchestrator).

| Task type | First choice | Effort | Fallback |
|---|---|---|---|
| Staging, design decisions, final review | Orchestrator | - | Claude `opus` |
| Mechanical edits, renames, boilerplate | Codex cheap model | medium | Claude `haiku` |
| Standard feature / bug fix with clear spec | Codex default model | medium | Claude `sonnet` |
| Complex feature, cross-module refactor, hard bug | Codex strongest model | medium | Claude `opus` |
| Frontend from design or screenshot | Codex visual model | medium | Claude `sonnet` |
| Tests for existing code | Codex default model | medium | Claude `sonnet` |
| Codebase search / mapping (read-only) | Claude `haiku` | medium | Codex read-only |
| Code review of worker output | Orchestrator or Claude `sonnet` | medium | Codex strongest, read-only |
| Independent second opinion | agy medium model (plan mode) | - | Codex strongest, read-only |
| Docs, READMEs, write-ups | Claude `sonnet` | medium | Orchestrator |

Escalation for a failed task: same model higher effort -> stronger model -> other vendor -> orchestrator does it.
