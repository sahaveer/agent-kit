# agent-kit

Shared skills that let Claude Code, OpenAI Codex CLI and Antigravity CLI (`agy`, Gemini) work as one team with one memory.

- **orchestrate**: whichever app you are talking to becomes the orchestrator. It splits work into tasks, picks a worker, model and effort for each, writes briefs, runs the other CLIs headlessly, verifies their output, keeps a per-project `HANDOFF.md`, and logs every delegation so routing improves over time.
- **app-design**: any app with a screen gets a design pass. It picks the lead design skill (Impeccable for web, Material 3 for Android and Flutter), asks the design questions once, offers 2 or 3 directions for a new app, and finishes with phone and desktop screenshots and a self-review.
- **memory**: a small core-memory file loaded by every app at session start, plus optional searchable recall through [claude-mem](https://github.com/thedotmack/claude-mem), a daily no-token health check, and a weekly consolidation that keeps the core file lean.

Status: early. agent-kit runs on Windows only for now (PowerShell 5.1 and PowerShell 7). The three CLIs run on macOS and Linux too, but the kit's installer and scripts are not ported yet (symlinks instead of junctions, cron/launchd instead of Task Scheduler); see [docs/INSTALL-CLIS.md](docs/INSTALL-CLIS.md). Contributions welcome.

## Automatic routing

Open a project and give the host a task. The installed global instructions invoke orchestrate on the first request and each new task. No project launcher is required. The host chooses complexity from the work ahead and runs [route.ps1](skills/orchestrate/scripts/route.ps1) to find candidates. It checks quota before assigning independent work. An idle folder does not start jobs.

Routine, standard and complex decisions default to Haiku, Sonnet and Opus in Claude, and Luna, Sol and Astra in Codex. Gemini defaults to its medium variant. Override individual tiers with `workers.<app>.routing.<tier>` in kit config. Unspecified tiers inherit `defaultModel`. Explicit choices take priority. The host controls the initial session model and whether a running session can switch. A fixed lead can still delegate.

Video projects with their own `tools/start_video.py` can optionally launch a fresh model-aware Claude session from that project with `python tools/start_video.py`. The shared router also recognizes those seven phases when supplied by the orchestrator.

## Architecture

```
                 you
                  |
        +---------v----------+         reads at session start
        |  orchestrator      |<------------------------------+
        |  (the app you use: |                               |
        |   Claude/Codex/agy)|                       KIT/memory/core.md  (core layer)
        +--+------+------+---+                               ^
           |      |      |   briefs + run folders            | weekly consolidation
     run-codex  run-agy  run-claude  (KIT/runs/<stamp>-...)  | (a worker edits core.md,
           |      |      |                                   |  writes a digest)
        +--v-+ +--v-+ +--v---+                               |
        |codex| |agy | |claude|  workers                     claude-mem (optional recall layer,
        +-----+ +----+ +------+                              SQLite + vectors, auto-captured)
```

Memory layers, cheapest first:

| Layer | What | Where | Loaded |
|---|---|---|---|
| Core | Stable facts and preferences | `KIT/memory/core.md` | Every session |
| Project | Active work (overwritten) | `<project>/HANDOFF.md`, `docs/CHANGELOG.md` | When the project is opened |
| Project log | Every attempt, failed or working, and why (append-only) | `<project>/docs/DEVLOG.md` | Last entries on resume |
| Lessons | Reusable lessons across projects (append-only) | `KIT/memory/lessons.md` | Searched before similar work |
| Features | What the built app does: features, frontend, backend, data (from the code, via graphify) | `<project>/docs/FEATURES.md`, `graphify-out/` | When asked, or after a goal that changed behavior |
| Orchestration | Which worker/model works for what | `KIT/orchestrate/learnings.md`, `roster.md` | When routing |
| Recall (optional) | Everything else, searchable | claude-mem | Only when searched |
| Digests | Weekly summaries | `KIT/memory/digests/` | Only when asked |

### Code vs. your data

The repo holds only code, templates and docs. Everything about you lives in **kit home** (`KIT`), default `~/.agents`, override with the `AGENT_KIT_HOME` environment variable:

```
KIT/
  config.json                 your settings (seeded from config/agent-kit.example.json)
  kit -> <this repo>          junction, so scripts and scheduled tasks have a stable path
  memory/core.md              your core memory (seeded from templates/core.md)
  memory/lessons.md           cross-project lessons, append-only (seeded from templates/lessons.md)
  memory/digests/ logs/ .history/ work/
  orchestrate/roster.md       your workers and routing table (seeded from templates/roster.md)
  orchestrate/learnings.md    your delegation log
  runs/                       one folder per delegated task (brief, result, logs)
  skills/<name>/SKILL.md      your own skills; install.ps1 links each into Claude, Codex and agy (uninstall keeps them)
  backups/                    anything install.ps1 -Force moved out of the way
```

Every script imports `lib/AgentKit.psm1`, which resolves kit home and merges `KIT/config.json` over the example defaults, the way a program imports a settings module. Nothing in the repo is specific to one person; `tools/check-public.ps1` enforces that.

## Quick start

Requirements: Windows 10/11, PowerShell 5.1+, git, and at least one of `claude` (Claude Code), `codex` (Codex CLI), `agy` (Antigravity CLI) installed and logged in. Python 3 and Node.js only if you use claude-mem.

Don't have the CLIs yet? [docs/INSTALL-CLIS.md](docs/INSTALL-CLIS.md) has the official install and login commands for Windows, macOS and Linux. The installer also prints the Windows command for any CLI it does not find.

### One command

Paste in PowerShell (you can open the URL in a browser first to read the script):

```powershell
irm https://raw.githubusercontent.com/sahaveer/agent-kit/main/bootstrap.ps1 | iex
```

`bootstrap.ps1` clones the repo (default `~\agent-kit`; it asks), turns on auto-refresh after `git pull`, then runs `install.ps1`, which asks a few questions:

- where to keep your data (default `~/.agents`)
- which apps to set up (detected ones are pre-selected), and the CLI path for any that are not on PATH
- the default model for each worker
- whether to register the scheduled memory tasks, and at what times
- whether to connect claude-mem (only if it is installed)

It shows the answers and asks before changing anything. Answers are saved in your `config.json` (never in the repo), so later runs do not ask again.

### Manual

```powershell
git clone <repo-url> $HOME\agent-kit
cd $HOME\agent-kit
powershell -ExecutionPolicy Bypass -File .\install.ps1 -WhatIf   # dry run: lists every change, makes none
powershell -ExecutionPolicy Bypass -File .\install.ps1           # asks the setup questions, then installs
git config core.hooksPath .githooks                             # optional: auto-refresh after git pull
```

`-ExecutionPolicy Bypass` is needed because Windows blocks unsigned scripts by default.

### After installing

1. Edit `~/.agents/memory/core.md` (who you are, how you like to work).
2. Check `~/.agents/orchestrate/roster.md` (model ids, routing table). Model ids change often; verify them with `codex debug models`, `agy models`, `claude --help`.
3. Open Claude Code, Codex or agy **in any project folder** and ask for what you want built. The skills are installed per user, not per project, so nothing needs setting up in each project. The app you talk to orchestrates; workers run in that project; it keeps `HANDOFF.md` there so any app can resume.

### Recommended skills

Interactive setup offers to install Caveman, Superpowers and Humanizer together. See the [skill catalog](docs/SKILLS.md) for background and [install-skills.ps1](tools/install-skills.ps1) for the installable entries.

```powershell
.\tools\install-skills.ps1 -List
.\tools\install-skills.ps1 -List -For web
.\tools\install-skills.ps1 -Tier research -DryRun
.\tools\install-skills.ps1 -Tier research
.\tools\install-skills.ps1 -Ids viral-content -Project .
.\tools\install-skills.ps1 -Update
```

Skills use progressive disclosure. The global rules hold only triggers and pointers, apps see each installed skill's short description, and `-List` prints a one-line summary of every catalog entry. Full skill text and its `references/` files are read only when a task needs them.

When you start a project, the orchestrator checks which skills suit its type (for example grill-me, Impeccable or Material 3, Graphify, Archify, NVIDIA SkillSpector). It tells you what each missing one adds and asks before installing. The kit bundles none of them, and you can say no to any. Then it begins with a grilling interview. See [which skills each project type needs](docs/SKILLS.md#which-skills-each-project-type-needs).

To share a skill you wrote, or a copy you keep yourself, across all three apps, put its folder in `KIT/skills` and re-run `install.ps1`. Claude and Codex get a junction, agy a pointer stub. A name that matches a kit skill is refused.

Read third-party skills before using them. Checkouts and their recorded revisions live under `KIT/vendor`. `-Update` fast-forwards existing checkouts. Project-scoped skills link into the project's Claude skills folder.

### Updating

`git pull` in the code folder. With auto-refresh on, the `post-merge` hook re-runs `install.ps1 -Unattended` with your saved answers. Without it, run `install.ps1` again. If you move the code folder, run `install.ps1` from the new place; it repoints every link.

### Installer options

| Switch | Effect |
|---|---|
| `-Reconfigure` | Ask the setup questions again |
| `-Unattended` | Never ask: use saved answers, then detection and defaults |
| `-Apps claude,codex` | Only these apps |
| `-KitHome D:\agents` | Non-default data folder (remembered in this clone's local git config; the installer offers to set `AGENT_KIT_HOME` for your user so agents find it) |
| `-NoSchedule` | Do not register scheduled tasks |
| `-ConnectClaudeMem` | Wire an installed claude-mem into Codex (MCP server via a version-agnostic launcher), agy (`claude-mem antigravity-cli install`) and enable Codex transcript ingestion |
| `-Force` | Replace an existing skill folder or task that is not from agent-kit (folders are moved to `KIT/backups`, links removed without touching their targets) |
| `-Yes` | Skip the final confirmation |
| `-WhatIf` | Dry run |

Re-running `install.ps1` is safe; it never overwrites your data files.

### What the installer changes

- `~/.claude/skills/{orchestrate,memory}` and `~/.codex/skills/{orchestrate,memory}`: directory junctions into this repo.
- `~/.gemini/config/skills/{orchestrate,memory}/SKILL.md`: generated pointer stubs (agy does not follow junctions).
- `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/config/GEMINI.md`: one block between `<!-- agent-kit:begin -->` and `<!-- agent-kit:end -->`. Claude imports core memory with `@~/.agents/memory/core.md`; Codex and agy are told to read it at session start. Your other content in those files is untouched.
- Scheduled tasks `AgentKit-HealthCheck` (daily) and `AgentKit-Consolidate` (weekly), unless `-NoSchedule`.

## Uninstall

```powershell
.\uninstall.ps1 -WhatIf
.\uninstall.ps1                  # removes links, stubs, rules blocks, tasks; keeps your data
.\uninstall.ps1 -RemoveData      # also deletes config.json, memory, orchestrate, runs, backups in kit home
```

It also turns off auto-refresh after `git pull`. Junctions are removed with `cmd /c rmdir` (the link only, never the target). `-DisconnectClaudeMem` also removes the Codex MCP entry if it points at the agent-kit launcher.

## Configuration reference (`KIT/config.json`)

Missing keys fall back to `config/agent-kit.example.json`. Paths may start with `~`; relative paths are under kit home.

| Key | Meaning |
|---|---|
| `workers.<claude\|codex\|agy>.enabled` | Worker may be used (routing and consolidation skip disabled ones) |
| `workers.<name>.cli` | Command name on PATH, or a full path |
| `workers.<name>.defaultModel`, `defaultEffort` | Used by the runners when `-Model` / `-Effort` are omitted |
| `workers.claude.defaultMode`, `workers.agy.defaultMode` | `acceptEdits`/`plan`, `accept-edits`/`plan` |
| `workers.codex.defaultSandbox`, `ephemeral` | `workspace-write`/`read-only`; `--ephemeral` keeps worker runs out of transcript-based memory |
| `workers.agy.showQuotaBeforeRun`, `lowWeeklyQuotaPercent` | Print `agy usage` before a run; threshold mentioned in the output |
| `apps.<name>.skillsDir`, `rulesFile` | Where each app reads skills and global rules |
| `paths.runs`, `orchestrateData`, `memoryData` | Data folders under kit home |
| `memory.coreMaxLines`, `coreSanityMinLines`, `coreSanityMaxLines` | Core size target; consolidation restores the backup outside the sanity range |
| `memory.backupsToKeep`, `consolidateDays`, `exportMaxChars` | Consolidation settings |
| `memory.consolidationOrder`, `consolidationModels` | Which worker consolidates first, and with which model/effort |
| `memory.python` | Python used to read the claude-mem database (read-only) |
| `memory.staleObservationDays`, `consolidationMaxAgeDays` | Health-check thresholds |
| `memory.claudeMem.enabled`, `dataDir` | Use claude-mem as the recall layer |
| `schedule.taskPrefix`, `healthCheckTime`, `consolidateDay`, `consolidateTime` | Scheduled tasks |

No API keys are stored anywhere: each CLI handles its own login. Environment variables: `AGENT_KIT_HOME` (kit home), `AGENT_KIT_REPO` and `AGENT_KIT_DIR` (bootstrap repo URL and code folder), `CLAUDE_MEM_PLUGIN_DIR` (claude-mem plugin cache, if not in the default place).

## Safety

- The repo must never contain personal data. Before publishing or committing run:
  ```powershell
  Copy-Item tools\denylist.example.txt tools\denylist.local.txt   # then add your own names, emails, hosts
  .\tools\check-public.ps1
  ```
  It flags user-profile paths with real names, email addresses, private IPs, token-like strings and every denylist entry. `.\tools\install-hooks.ps1` runs it on staged files before every commit.
- Workers run with the CLIs' normal permission modes (`workspace-write`, `acceptEdits`, `accept-edits`); the skills tell orchestrators never to use permission-bypass flags unless you ask, and never to commit or push for you.
- Consolidation backs up `core.md` before every run and never deletes claude-mem rows.
- See [SECURITY.md](SECURITY.md).

## Tests

Run the offline installer and memory tests with `powershell -ExecutionPolicy Bypass -File tests\run-tests.ps1`.

## License

[MIT](LICENSE)
