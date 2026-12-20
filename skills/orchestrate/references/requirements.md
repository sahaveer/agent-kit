# Keeping docs/REQUIREMENTS.md

Read this when creating the file, or when adding, changing or superseding an entry.

## Rules

At project start, record the initial instructions in `docs/REQUIREMENTS.md` before coding. Read it on resume and before every change. If missing, create it from confirmed requests, existing specifications and documented corrections. Link authoritative specs and flag uncertainties.

Update the file as requests arrive and development progresses. Date each requirement or correction, describe the expected behavior and how to check it, and record implementation status and test references. Preserve the original history. Only explicit user direction can supersede a requirement. Link its replacement and ask before proceeding with a conflicting change if intent is unclear.

Check every feature, fix, refactor, upgrade and engine swap against all active requirements. Include affected requirements in worker briefs. Before completion, verify affected behavior, including past fixes, with regression tests where feasible or documented manual checks. Report any unverified requirements.

## In an orchestrated project

Read `docs/REQUIREMENTS.md` before planning and before every change. Create it at project intake from the initial instructions. For existing projects, recover confirmed requirements and previous corrections from specs, requests and DEVLOG, linking sources and marking open questions. Keep it across handoffs.

Record each new request or correction when received, with date, expected behavior, acceptance check and status. Update status and test references as work progresses. Keep superseded entries with a dated link to the user-directed replacement. Resolve ambiguous conflicts with the user before changing the affected behavior.

Compare the plan against all active requirements. Put affected entries in each worker brief and verify them before completion. Add or run regression tests where feasible, otherwise document manual checks and flag gaps. For example, when replacing a transcription engine, replay cases that exposed earlier transcript errors and check the corrected output against the same expectations.
