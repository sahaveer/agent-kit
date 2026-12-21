# Agent-kit requirements

## R1 · Preserve project requirements (2026-12-19)

The shared instructions must direct agents to record initial and subsequent requirements and corrections in each project's `docs/REQUIREMENTS.md`, track progress, and preserve prior decisions unless explicitly superseded by the user.

## R2 · Prevent regressions (2026-12-19)

Before every change, consult active requirements. Verify affected behavior and earlier fixes even when replacing an implementation.

Both checks apply to the installed Codex, Claude and agy instructions and the orchestrate workflow. Verify that all three managed blocks contain the same rules and that the workflow covers worker briefs and regression checks.

R1 and R2 implemented 2026-12-19. Verified installer syntax, all three installed rule blocks and the workflow by inspection.

## R3 · Project discovery (2026-12-19)

Improve the GitHub description and topics, review Cloudveer coverage and assess Search Console. Check live metadata, page content and indexing prerequisites. In progress.

2026-12-19 R3 verified GitHub description and ten topics. Cloudveer guide checked locally, publication pending. Search Console connected, crawled but unindexed.

## R4 · Grill-me skill (2026-12-20)

The catalog must offer a grill-me skill and install it for Claude, Codex and agy. Check with `tools/install-skills.ps1 -List` and the `Recommended skills catalog` test.

R4 implemented 2026-12-20. Installed in all three apps. A live grilling session is not yet tested.

## R5 · Progressive disclosure of skills (2026-12-20)

Global rules files must not carry full skill content. Agents see a short description of each skill and open the full text only when a task needs it, to save tokens. R1 and R2 rules stay in the block in short form, with detail in `skills/orchestrate/references/requirements.md`.

Check with the `Global rules stay short` and `Skill list shows a one-line summary` tests.

R5 implemented 2026-12-20. Both tests pass, and the live rules of all three apps were refreshed. R1 and R2 recheck: the same short rules are in all three blocks. Not yet tried in a fresh session.

## R6 · Skill set per project type (2026-12-20)

The kit must list which skills each kind of project needs. When the user starts a project, the agent checks that list, uses installed skills and offers to install missing must-haves. Grill-me is mandatory and comes first for every project. Web apps must also use impeccable.

Check with the `Project type list shows needed skills` test, and by asking for a new web app in a fresh session: the agent should run the check and start with grilling.

R6 implemented 2026-12-20. Test passes. A fresh Claude session started a web app with grilling. Not tried live: the offer to install a missing skill, and project start in Codex and agy. R1, R2, R4 and R5 rechecked by the test suite and the live skill list.

## R7 · App design in every app (2026-12-21)

Any request that builds or changes a user interface loads the `app-design` skill in the first message, with `brainstorming` or `orchestrate`, even when the user does not mention design. The skill picks the lead design skill (Impeccable for web, Material 3 for Android and Flutter, the Expo or WinUI skills for those apps), runs Impeccable `init` itself, offers 2 or 3 directions for a new app or redesign, takes phone and desktop screenshots and runs its own review and fixes. Small UI tweaks skip the questions. A new Windows GUI defaults to an HTML/CSS interface and asks before plain Tkinter. Skill and rule must exist in Claude, Codex and agy, and everything the kit adds must be there when any of the three apps opens.

Check with the `Global rules stay short` test (it requires the App design rule in all three blocks) and the `Smoke install and uninstall round trip` test (it requires the `app-design` junction).

R7 implemented 2026-12-21. Skill moved into the kit, installed as a Claude and Codex junction and an agy stub, and the rule is in all three live rules files. 17 offline tests pass. R1, R2, R5 and R6 rechecked by the same suite. Not tried in a fresh Codex or agy session.

2026-12-21 R7 extended: the user asked that every skill they use exist in all three apps. Personal skills now live in `~/.agents/skills` and `install.ps1` links each into Claude, Codex and agy. archify, archify-pr (Claude only before), product-launch (Codex only) and universal-downloader (agy only) moved there and are visible in all three apps. Check with the `Personal skills in kit home link into every app` test. 18 offline tests pass. project-git-workflow stays Codex only because it belongs to one project.
