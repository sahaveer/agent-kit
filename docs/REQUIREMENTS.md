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
