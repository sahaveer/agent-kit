# FEATURES

Updated: <YYYY-MM-DD> by <app> | Graph: graphify <version>, <nodes> nodes / <edges> edges | Commit: <short sha>

What this app does and where each part lives, written from the code (not from plans). Overwritten on each refresh; history of how it got here is in `docs/DEVLOG.md`.

## Overview
<two or three lines: what the app is, who uses it, how it runs (web app, CLI, bot, service, scheduled job)>

## Features
One block per user-visible feature. Only what the code actually does today; mark partial or broken features.

### <Feature name> - <working | partial | broken>
- What it does: <one or two lines, from the user's point of view>
- Frontend: <pages, components, screens; file paths>
- Backend: <routes/endpoints, handlers, services, jobs; file paths>
- Data: <tables, models, files, caches it reads or writes>
- External: <APIs, services, auth providers it calls, or none>
- Notes: <limits, known issues, config it needs>

## Architecture
- Frontend: <framework, entry point, routing, state, styling, build tool>
- Backend: <language, framework, entry point, main modules>
- Data and storage: <database, ORM, migrations, files, caches>
- Integrations: <third-party APIs, auth, payments, messaging>
- Background work: <schedulers, queues, workers, cron>
- Config: <env vars and config files by name only, never values>
- Core modules: <the most connected parts from GRAPH_REPORT.md "God Nodes", with what each does>

## Run, test, deploy
- Run locally: <command>
- Tests: <command, what they cover>
- Deploy: <command or "see project rules">

## Gaps and risks
<missing tests, dead code, TODOs, fragile areas the graph or reading turned up; link DEVLOG entries where relevant>
