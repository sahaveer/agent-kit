# Starting a project

Follow in order. The user never has to name a skill.

## 1. Pick the project type

Work it out from the request: `web`, `mobile`, `desktop`, `backend`, `video`, `writing` or `launch`. Ask only if it is unclear. A project can have two types, for example a web app that is also being launched.

## 2. Check the skill set

```powershell
$kit = if ($env:AGENT_KIT_HOME) { $env:AGENT_KIT_HOME } else { Join-Path $HOME '.agents' }
powershell -NoProfile -File (Join-Path $kit 'kit\tools\install-skills.ps1') -List -For web
```

Each line shows `must` or `useful`, and whether each app has the skill. Read the column for the app you are running in. The mapping is the `projects` field in `config/skills.json`.

- `must` and `yes`: use it in this project.
- `must` and `no`: tell the user what it adds in one line and offer to install it. Put all missing skills in one question. On yes, run the same script with `-Ids <id>,<id>` and no `-List`.
- `must` and `disabled`: offer `claude plugin enable <pluginId> --scope project`. The plugin id is in `config/skills.json`.
- `unknown`: check your own list of available skills. `n/a`: not offered for that app, so continue without it.
- `useful`: mention it only when the request calls for it.
- User declines: continue without it, note that in `HANDOFF.md`, and do not ask again in this project.

A new skill may not appear until the next session. Until then, read its `SKILL.md` directly from `KIT/vendor/<id>/`, in the folder that `skillDirs` names.

## 3. Grill first

Load the `grilling` skill and interview the user about the project before any design, plan or code. `grill-me` is only the command the user types; agents load `grilling`.

- Grilling leads the interview. If `brainstorming` or a design skill also has questions, add them to the same rounds. Never ask for something already settled.
- Skip it when the user says to skip questions or just build. State your assumptions instead.
- When the user confirms the shared understanding, record the decisions in `docs/REQUIREMENTS.md`.

## 4. Use the type's lead skill

Load a skill only when its step begins.

- `web`: `impeccable` leads design. Use it for the direction before building and for critique and polish before calling the UI done.
- `mobile`: `material-3` leads design for Android and Flutter.
- `desktop`: `impeccable` when the interface is HTML and CSS. Otherwise follow the toolkit's own conventions.
- `writing` and `launch`: run `humanizer` on the final text.
- Any type with a screen: load the `app-design` skill too. It sets the design steps, turns on a disabled design plugin for the project, and runs the finish check.

Then continue with Stage in `SKILL.md`. Name the skills to use in each worker brief, and include the rules that matter, because the worker's app may not have them.
