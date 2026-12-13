# Weekly memory consolidation brief

You are consolidating shared agent memory. The working directory is the memory data folder (it holds `core.md`). Only edit files inside it. No git, no network, no other files.

Inputs (paths are given in the prompt that sent you here):
- `work/recent.md` - recent memory export (observations and session summaries), read-only. May be missing if no recall store is connected; then work from the learnings file only.
- `core.md` - current core memory.
- The orchestrate `learnings.md` - read the last ~20 entries only (do not edit it).

Do:
1. Write `digests/<YYYY>-W<ww>.md` (ISO week of today): at most 60 lines. Sections: Projects touched (one line each: what changed, state), Decisions, Lessons, Open threads. Facts only, no filler.
2. Update `core.md`:
   - Promote a fact only if it is stable and user-level: the user stated it, or it recurred in 2+ sessions. Add as a dated one-line bullet under "Preferences and decisions" (or the matching section).
   - Remove or correct bullets contradicted by newer evidence. Merge duplicates.
   - Keep the file under the line limit given in the prompt. Do not touch the `Memory health:` line or the HTML comment under it.
   - Never add secrets, tokens, passwords, email addresses or other personal identifiers beyond what is already there.
3. If an orchestration lesson recurs 3+ times in learnings.md but the routing table does not reflect it, do not edit roster.md; list it under "Suggested routing changes" in the digest.

Final message (plain text, under 15 lines): digest file name, bullets added/changed/removed in core.md (one line each), core.md line count, anything you were unsure about.
