# Agent-kit requirements

## R1 · Preserve project requirements (2026-12-19)

The shared instructions must direct agents to record initial and subsequent requirements and corrections in each project's `docs/REQUIREMENTS.md`, track progress, and preserve prior decisions unless explicitly superseded by the user.

## R2 · Prevent regressions (2026-12-19)

Before every change, consult active requirements. Verify affected behavior and earlier fixes even when replacing an implementation.

Both checks apply to the installed Codex, Claude and agy instructions and the orchestrate workflow. Verify that all three managed blocks contain the same rules and that the workflow covers worker briefs and regression checks.

R1 and R2 implemented 2026-12-19. Verified installer syntax, all three installed rule blocks and the workflow by inspection.
