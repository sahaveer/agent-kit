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
