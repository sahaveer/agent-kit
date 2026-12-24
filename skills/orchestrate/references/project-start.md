# Starting a project

Follow in order. The user never has to name a skill.

## 1. Pick the project type

Work it out from the request: `web`, `mobile`, `desktop`, `backend`, `video`, `writing` or `launch`. Ask only if it is unclear. A project can have two types, for example a web app that is also being launched.

## 2. Check the skill set

```powershell
$kit = if ($env:AGENT_KIT_HOME) { $env:AGENT_KIT_HOME } else { Join-Path $HOME '.agents' }
powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $kit 'kit\tools\install-skills.ps1') -List -For web
```

`-ExecutionPolicy Bypass` applies to this one run; without it, a default Windows setup blocks the script. If the list still cannot run, read `config/skills.json` and check your own skill list instead. Do not skip this step silently.

Each line shows `must` or `useful`, whether each app has the skill, and what it does. Read the column for the app you are running in. The mapping is the `projects` field in `config/skills.json`.

The kit does not bundle these skills. Guide the user to the ones that make this project better, and let them choose:

1. Use what is already installed (`yes`). Do not mention it.
2. Collect what is missing (`no`) or switched off (`disabled`): every `must`, plus each `useful` one that helps with this request. Skip a `useful` one you cannot give a reason for, except `skillspector`: always offer it when missing, because it checks every skill the user adds later. `unknown`: check your own list of available skills. `n/a`: not offered for that app.
3. If anything is left, ask about it in your first reply, before the grilling questions, even when every `must` is installed. Ask one question that names each skill, says what it adds to this project, and marks the `must` ones as recommended. For example:

   > This project would go better with these. Shall I install them?
   > - **grill-me** (recommended): settles the open decisions before any code.
   > - **impeccable** (recommended): design direction and a UI review.
   > - **graphify**: maps the code so later sessions find things faster.
   > - **NVIDIA SkillSpector**: scans third-party skills for malicious code before they are installed.
   >
   > All, only some, or none?

4. Never install, enable or download anything before the user says yes. Install only what they picked:
   - Run the same script with `-Ids <id>,<id>` and no `-List`. An entry with method `note` prints its own install commands: run those for the enabled apps.
   - `disabled` Claude plugin: `claude plugin enable <pluginId> --scope project`. The plugin id is in `config/skills.json`.
5. Skills can run code on the user's machine. If `skillspector` is installed, scan each picked repository first: `skillspector scan <repo URL> --no-llm`. Exit code 1 or 2: do not install, show the finding and ask. If the user picks it together with other skills, install it first and scan the rest. The scan is a check, not a guarantee.
6. User declines: continue without it, note that in `HANDOFF.md`, and do not ask again in this project. No skill is required to start.

The same rule applies later: when a task would clearly go better with a catalog skill the user does not have, say so in one line and ask.

A new skill may not appear until the next session. Until then, read its `SKILL.md` directly from `KIT/vendor/<id>/`, in the folder that `skillDirs` names.

## 3. Grill first

Load the `grilling` skill (if the user declined it, interview without it) and interview the user about the project before any design, plan or code. `grill-me` is only the command the user types; agents load `grilling`.

- Grilling leads the interview. If `brainstorming` or a design skill also has questions, add them to the same rounds. Never ask for something already settled.
- Skip it when the user says to skip questions or just build. State your assumptions instead.
- When the user confirms the shared understanding, record the decisions in `docs/REQUIREMENTS.md`.

## 4. Use the type's lead skill

Load a skill only when its step begins.

- `web`: `impeccable` leads design. Use it for the direction before building and for critique and polish before calling the UI done.
- `mobile`: `material-3` leads design for Android and Flutter.
- `desktop`: `impeccable` when the interface is HTML and CSS. Otherwise follow the toolkit's own conventions.
- `writing` and `launch`: run `humanizer` on the final text.
- Any type with a screen: load the `app-design` skill too. It sets the design steps and runs the finish check.

Then continue with Stage in `SKILL.md`. Name the skills to use in each worker brief, and include the rules that matter, because the worker's app may not have them.
