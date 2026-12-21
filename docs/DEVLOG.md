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

### 2026-12-15 | claude (orchestrator) + codex | recommended skills installer
- Tried: Codex gpt-6.2-sol/medium built `config/skills.json` and `tools/install-skills.ps1` (plugin, skills and note methods; vendor clones in KIT/vendor with vendor.lock.json; project scope via .claude/skills plus .git/info/exclude). Tests passed first run.
- Result: fixed by orchestrator. Two bugs on the first real run: `powershell -File ... -Ids a,b` arrives as one string (now split on commas), and the origin check compared `https://github.com/x/y.git` to `https://github.com/x/y` (now ignores a trailing `.git` and `/`).
- Decisions: last30days installed as a skill, not a plugin, because the plugin adds a Stop hook that runs python3 every turn. claude-seo, claude-blog and hormozi-skills are Claude plugins installed disabled, enabled per project with `--scope project`, because claude-seo hooks every Read/Edit/Grep. Plugins are added from the reviewed local vendor clone (`claude plugin marketplace add <path>`) so the installed code is the code that was read.
- Tags: skills, plugins, installer, powershell-5.1, junctions, claude-plugin-cli

### 2026-12-15 | claude (orchestrator) | skills for every app + self-install rule
- Tried: caveman and superpowers moved from `note` to `plugin` entries with `alsoSkills` and `marketplaceSource` (their Claude marketplaces are `juliusBrussee/caveman` and `anthropics/claude-plugins-official`, not the vendor clone), so Codex gets junctions and agy gets stubs. install.ps1 rules block now tells every app to check `docs/SKILLS.md` and run `install-skills.ps1 -Ids <id>` when a catalog skill is missing.
- Result: worked after one regression. The new rules code reused `$kitCode`, which install.ps1 already uses for the kit code path; the claude-mem launcher and scheduled task paths became `~\.agents\...`. Five F1 tests caught it; a real `install.ps1 -Unattended -Yes` run had already re-registered both AgentKit scheduled tasks with `~` paths. Renamed to `$kitShown`, re-ran the installer, tasks verified with full paths.
- Also: Invoke-Tool now stringifies native stderr per line, so PowerShell 5.1 no longer prints NativeCommandError blocks for `git clone` progress.
- Tags: powershell, variable-collision, scheduled-tasks, skills, installer

### 2026-12-19 | Codex | Preserve project requirements
Updated the shared installer paragraph and orchestrate workflow. Inserted the same rule into existing managed blocks to avoid rerunning unrelated installation steps. PowerShell parsing, three installed text checks, workflow inspection and targeted diff checks passed.

### 2026-12-19 | Codex | Catalog release review
Corrected two setup descriptions to match the three default skills. The sandbox blocked PowerShell script authorization. The approved offline run passed all 14 checks, including install and uninstall.

### 2026-12-19 | Project discovery
Sandbox blocked GitHub. Approved CLI access confirmed metadata changes. Cloudveer sitemap and URL returned HTTP 200. Search Console reported successful crawl without indexing.

### 2026-12-20 | claude | grill-me added to the skill catalog
- Tried: catalog entry `grill-me` from `mattpocock/skills` (MIT, pinned at 6634aff in vendor.lock.json), installed with `tools/install-skills.ps1 -Ids grill-me`.
- Result: worked. Files resolve in Claude, Codex and agy. The catalog test failed first because it hardcodes the entry count (now 10).
- Decisions: install only `grill-me` and `grilling`. `grill-me` only calls `grilling`, so both are required. The rest of the repo overlaps superpowers.
- Tags: skills, catalog, grill-me

### 2026-12-20 | claude | Progressive disclosure of skills
- Result: worked. Skill bodies already loaded on demand. The always-loaded cost was the global rules block and the size of `orchestrate/SKILL.md`.
- Change: each global rules file is 901 bytes smaller. `orchestrate/SKILL.md` went from 12616 to 9267 bytes, with detail in `references/`. `install-skills.ps1 -List` prints one summary line per catalog skill.
- Decision: keep short R1 and R2 rules in the block, because a rule that lives only in a skill is missed when the skill is not opened. Rejected: listing the catalog in the block, because apps already show descriptions of installed skills.
- Not covered: Claude plugins add their own skill descriptions and session-start hooks. agent-kit does not control those.
- Tags: skills, tokens, progressive disclosure

### 2026-12-20 | claude | Skill set per project type, grilling first
- Result: worked. A fresh headless Claude session asked for a web app opened `orchestrate`, read `project-start.md`, loaded `grilling` and asked its first round before any code. It named impeccable as available.
- Limit: that trial blocked the `-List -For web` command because of its own headless permissions. The command works when run directly. The install offer for a missing skill, and Codex and agy, are not tried live.
- Decision: the mapping lives in the `projects` field of `config/skills.json`, not in the global rules, so agents load only the matching type.
- Decision: grilling leads the interview and other skills add their questions to it, so the user is asked once.
- Tags: skills, project start, grill-me, impeccable

### 2026-12-21 | claude | impeccable and material-3 installed for Codex and agy
- Result: worked with `tools/install-skills.ps1 -Ids impeccable,material-3`. Links and stubs resolve, and the list shows both in all three apps.
- Note: impeccable downloads an engine program the first time its command runs, then checks it against `engine-checksums.txt`. A sandbox without network access will block that first run.
- Tags: skills, impeccable, material-3

### 2026-12-21 | claude | Claude plugins trimmed for token cost
- Review: 781 sessions from 30 days. 9 plugins had no uses or duplicated built-ins: understand-anything, visual-explainer, ralph-loop, code-review, skill-creator, context7, i-have-adhd, aip, remotion. All are switched off at user scope.
- Project-only: impeccable, modern-web-guidance, web-quality-skills, chrome-devtools-mcp, material-3, ui-ux-pro-max and frontend-design are switched off at user scope. aip and remotion stay on in the video project only.
- Still on everywhere: superpowers, claude-mem, caveman, humanizer. Settings backups are in `~/.agents/backups/`.
- Catalog: impeccable and material-3 now install switched off, like claude-seo. Project start offers to switch them on per project.
- Not checked: token count in a fresh session.
- Tags: plugins, tokens, claude

### 2026-12-21 | claude | app-design skill and rule in all three apps
- Before: `app-design` lived only in `~/.claude/skills` and no rules file told any app to load it.
- Tried: moved it to `skills/app-design`, added it to the installer's kit skills, the uninstaller and the smoke test, and added an `## App design` paragraph to the managed rules block. The old Claude folder is in `~/.agents/backups/`.
- Changed: skill names are now app-neutral (Claude plugin prefixes noted once), the personal skills path became a generic `.agents/skills` lookup, and a missing or disabled lead skill is switched on per project or installed from the catalog.
- Result: worked. 17 offline tests pass, `install.ps1 -Unattended -Yes` made the junctions, the agy stub and the rule in all three files; scheduled tasks kept full paths.
- Not checked: a fresh Codex or agy session building a UI.
- Tags: skills, design, app-design, rules

### 2026-12-21 | claude | Personal skills shared across all three apps
- Before: archify and archify-pr were only in Claude, product-launch only in Codex, universal-downloader only in agy.
- Decision: a private `KIT/skills` folder instead of catalog entries. product-launch and universal-downloader are personal and must not go in the public repo. archify's upstream repo is about 1.7 GB, so the existing 25 MB copy is reused instead of a clone.
- Tried: install.ps1 builds its skill list from the kit skills plus every `KIT/skills/<name>` with a `SKILL.md`; links into that folder count as kit-owned. uninstall.ps1 removes those links and stubs and keeps the skills.
- Result: worked. 18 offline tests pass, and a real install made 8 junctions and 4 agy stubs; every app now sees all four `SKILL.md` files.
- Note: archify no longer updates from upstream. To update, replace `KIT/skills/archify` and `archify-pr` with a newer release.
- Tags: skills, personal skills, install
