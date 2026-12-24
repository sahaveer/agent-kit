---
name: app-design
description: Use when building, starting, planning or changing anything with a user interface - web app, website, webapp, landing page, dashboard, admin panel, new page or screen, form, desktop or Windows GUI app, Android, iOS, Expo or Flutter app - even when the user only describes features and never mentions design, UI, UX or looks.
---

# App design

Every app with a screen gets a design pass, run by you. The user should never have to type a design command. This skill picks the design skills and the order; those skills hold the detail.

It runs alongside process skills. `brainstorming` and `orchestrate` decide what to build and who builds it; this decides how it looks and how that is checked. Load it in the same turn as them.

## 1. Pick the lead

One skill leads the visual direction. Others are reference only, because competing style advice gives muddled results.

| Target | Lead | Also load |
|---|---|---|
| Web app, site, dashboard | `impeccable` | `modern-web-guidance` before writing HTML, CSS or client JS |
| Android, Kotlin/Compose | `material-3` | `adaptive`, `edge-to-edge` |
| Flutter | `material-3` | `flutter-build-responsive-layout` |
| Expo / React Native | `expo-design-system` | `expo-native-ui`, `expo-animation` |
| Windows native C# | `winui-app` | |
| Desktop with a web UI (Tauri, Electron, pywebview) | same as web | `tauri-desktop` for Tauri |

Names are skill names. In Claude, a plugin skill has a prefix: `impeccable:impeccable`, `material-3:material-3`, `modern-web-guidance:modern-web-guidance`. Other skills live in the app's skills folder or in a `.agents/skills/<name>/SKILL.md` folder of the project or its parent folders.

Lead skill missing: say what it adds and ask before installing or enabling it. Ask once per project, together with any other setup question, and note a no in `HANDOFF.md`.
- Claude plugin installed but disabled: on yes, run `claude plugin enable <pluginId> --scope project` (`impeccable@impeccable`, `material-3@material-3-skill`). It loads in the next session; for this one, read the plugin's `SKILL.md` from its install folder.
- Not installed: on yes, install it from the agent-kit catalog (`install-skills.ps1 -Ids impeccable` or `material-3`).
- User says no, or it cannot be installed: follow this skill without it, and do the finish check yourself.

Charts or dashboards: also load `dataviz` when available. Palette or font ideas: `ui-ux-pro-max`, as reference.

**New desktop GUI, no toolkit named:** the first reply asks one question, before any code: HTML/CSS interface in a desktop window (recommended, looks better and gets the full web design track) or plain Tkinter/PyQt (fewer dependencies). If the user already said to just build it, use the HTML/CSS interface. Existing app: keep its toolkit.

## 2. Follow the track

**New app, new screen or redesign**
1. Product context. Web: if `PRODUCT.md` is missing, run Impeccable's `init` flow yourself. Merge its questions with the brainstorming or grilling questions, so the user is asked once.
2. Ask for screenshots or names of apps the user likes. Optional: continue without them.
3. Put a **Look and feel** part in the plan or design: lead skill, direction, palette, type, main layout, phone and desktop behavior. For a new app or redesign, offer 2 or 3 directions and let the user pick. A new screen in an existing app follows that app's look.
4. Build with the lead skill loaded. Include empty, loading and error states.
5. Finish with section 3.

**Small UI change** (one component, spacing, a copy fix): load the lead skill, match the existing look, then check the changed screen. No questions, no directions.

**No screen touched** (backend, script, CLI): this skill does not apply.

## 3. Finish check

Do this before saying the UI is done:
1. Run the app and take screenshots at phone (375 px) and desktop (1440 px) width. Android: phone and tablet previews or emulator.
2. Run the review yourself. Web: Impeccable `critique`, then `audit`. Android and Flutter: the Material 3 audit.
3. Fix the blocking and major findings. Web: finish with Impeccable `polish`.
4. Screenshot again and look at the result.
5. Report the lead skill used, what was fixed, what is left, and any check that could not run.

When delegating UI work, copy the lead skill, the chosen direction and this check into the worker's brief. Workers may not have these skills installed.
