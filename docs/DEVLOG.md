# DEVLOG

Append-only history of this project's development. Never overwrite or reorder; add new entries at the bottom. HANDOFF.md says where work stands now; this file says how it got here, including what failed.

One entry per attempt that taught something: a method tried, a limitation hit, a switch to another approach, a fix that worked. Keep each entry short. No secrets, tokens, passwords or account details.

Template:
```
### YYYY-MM-DD | <app or worker/model> | <task>
- Tried: <approach, tool, library, flag or command>
- Result: worked | failed | partial | limited
- Why: <error, limitation or evidence, quoted short>
- Next: <what we switched to, or "kept">
- Tags: <keywords, e.g. login, oauth, playwright, windows>
```

If the lesson would help other projects, also append it to the cross-project lessons file (`KIT/memory/lessons.md`).

## Log

### 2026-12-14 | claude (orchestrator) | agy headless runs died with read_file auto-denied
- Tried: read_file allow rules for the runs dir and workspace, as `C:\...` paths and as normalized `/Users/...` paths, in ~/.gemini/config/config.json globalPermissionGrants, in ~/.gemini/antigravity-cli/settings.json permissions.allow, and per run via `--settings`.
- Result: failed
- Why: cli.log shows each rule loaded (`permissions=&{Allow:[...]}`), but every run still logged `Print mode: soft-denying tool confirmation "ReadFile"`, in both plan and accept-edits modes. Only `read_file(*)` got through.
- Next: run-agy.ps1 now passes the brief inline (no brief-file read needed), escapes embedded quotes for Windows PowerShell 5.1, and returns exit 1 when agy exits 0 with empty output or "no output produced". Inline briefs with no tool use verified in plan and accept-edits. Briefs that read files still need `read_file(*)` or `--dangerously-skip-permissions` (user decision pending).
- Tags: agy, antigravity, headless, print-mode, permissions, windows, powershell-5.1

### 2026-12-14 | claude (orchestrator) | agy --mode plan headless is not useful for research
- Tried: `agy -p ... --mode plan` with `read_file(*)` allowed.
- Result: limited
- Why: it wrote `implementation_plan.md` under ~/.gemini/antigravity-cli/brain and replied "Please review and confirm", with no answer.
- Next: use accept-edits (or default) for research and review briefs, with "do not edit files" in the brief.
- Tags: agy, plan-mode, headless

### 2026-12-14 | claude (orchestrator) | agy headless reads via per-run read_file(*)
- Tried: run-agy.ps1 passes `--settings '{"permissions":{"allow":["read_file(*)"]}}'` on every run (session only, not saved; quotes escaped for PowerShell 5.1). User approved read_file(*).
- Result: worked
- Why: accept-edits probe "read README.md, reply with first line" returned `# agent-kit`, exit 0, no files changed.
- Next: kept. Writes outside accept-edits, commands, web and MCP still need their own rules.
- Tags: agy, headless, permissions, read_file, windows

### 2026-12-19 | Codex | Preserve project requirements
Updated the shared installer paragraph and orchestrate workflow. Inserted the same rule into existing managed blocks to avoid rerunning unrelated installation steps. PowerShell parsing, three installed text checks, workflow inspection and targeted diff checks passed.
