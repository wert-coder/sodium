# ADR-0009 — Title screen entry and shared settings panel

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Project lead
- **Related:** [UI/UX](../02-game-design/ui-ux.md), [Save system](../03-technical/save-system.md), [Settings](../03-technical/settings.md), [Test plan](../07-qa-release/test-plan.md)

## Context

The project opened straight into `main.tscn`: a new player landed in the city with no front door,
no Continue path, and no place to adjust audio or camera before a session began. At the same
time, the pause menu owned the only audio and camera controls, built inline inside its 900-line
script. The presentation pass needs a proper entry screen without adding a gameplay system, a
second save format, or a duplicate settings UI that could drift from the pause menu.

Putting the menu inside `main.gd` would keep one scene but force the whole city to generate
behind the title, and every gameplay tool and test would keep loading a live session to reach
the front door. Adding "Continue" is also not just `load_game(0)`: the game scene starts the
default mission during construction, and its mission-start autosave would overwrite slot 0
before the selected save could be restored.

## Decision

1. **`game/scenes/title.tscn` is the project entry scene.** It hosts `TitleScreen`, a full-rect
   `Control` with New Game, Continue, Settings, and Quit over an original procedural night
   skyline drawn from geometry (no new image assets). `game/scenes/main.tscn` remains the sole
   gameplay composition root and loads when New Game or Continue is chosen.
2. **Continue uses the existing save files.** `SaveManager.latest_slot()` reads metadata for the
   autosave slot and manual slots 1–3 and returns the readable slot with the newest
   `saved_at_unix`; a timestamp tie prefers the manual slot (higher slot number wins), and
   corrupt or unreadable slots are skipped. With no readable save, Continue is disabled with
   the visible reason "No saved game yet — start a new one." No save-format field is added.
3. **Continue restores after the game scene is wired, with autosave guarded.** Choosing
   Continue calls `SaveManager.request_startup_load(slot)` before changing scenes. While
   `startup_load_slot >= 0`, `SaveManager.autosave()` refuses to write. `main.gd` constructs
   the world and systems as usual, then consumes the pending slot, clears fresh-start
   notifications, and calls `load_game(slot)`; `load_game()` also clears the intent so normal
   autosaves resume. New Game calls `SaveManager.begin_new_game()`, which resets session
   counters and cancels any pending intent without deleting save files.
4. **Audio and camera controls are one shared `SettingsPanel`.** The cards and slider/toggle
   logic move out of `PauseMenu` into `game/scripts/ui/settings_panel.gd`, used by both the
   pause menu and the title's Settings modal. Both write through `AudioManager` and
   `CameraSettings` and apply live. `PauseMenu` keeps its existing public fields (`sliders`,
   `mute_button`, `sensitivity_slider`, `invert_check`, `fov_slider`) aliased to the panel's
   controls so existing callers and tests do not change. Shared button skins live in
   `UIStyle.menu_button()`.
5. **The title modal traps focus and follows the active device.** Opening Settings removes the
   underlying title buttons from keyboard/controller focus and places focus on Back; closing
   with Back, Esc, or B restores the menu focus and returns to Settings. Hints use
   `InputGlyphs` (`menu_accept` and `menu_back` glyphs were added) so they switch between
   keyboard, Xbox, and PlayStation labels.
6. **Capture, demo, and perf tools load the game scene explicitly.** Their command-line flags
   remain the trigger; when they see `TitleScreen` as the entry scene they change to
   `main.tscn` and wait for the player. `--screenshot=title` captures the title itself.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Title overlay inside `main.gd` | One scene; no scene transition | City generates behind the menu; tools/tests still boot a live world; couples UI to composition root | Rejected |
| Continue loads only the autosave slot 0 | Trivial | Ignores a newer manual save; contradicts how players expect Continue to work | Rejected |
| Continue calls `load_game()` during `main._ready` before `mission.setup()` | Simple order | Groups and systems do not exist yet; would need per-system restore hooks | Rejected |
| Title entry scene + startup intent guard (chosen) | Keeps `main.tscn` composition intact; one restore path; testable guard | One deferred restore ordering in `main.gd`; tools must bypass the title for gameplay captures | Chosen |
| Duplicate settings cards on the title | No shared code | Two copies of audio/camera logic and styles that drift | Rejected |
| New title music/art assets | More produced feel | Adds licensed/generated assets and scope beyond the step | Deferred |

## Consequences

### Positive

- Players get a clear front door with New Game, newest-save Continue (with a live recap of the
  slot, mission, and cash), Settings, and Quit, navigable by mouse, keyboard, and controller.
- Continue cannot clobber the save it is about to load: the mission-start autosave is
  suppressed while the intent is pending and the save files remain byte-for-byte unchanged.
- The pause menu and title share one settings implementation and button skin, so a future
  audio or camera option lands in both places at once.
- The title adds no third-party or image assets; its skyline is drawn procedurally.

### Negative / accepted costs

- `main.gd` owns one branch for a pending startup load (clear fresh-start notifications, then
  restore after wiring). Its ordering is covered by the title suite.
- Gameplay screenshot/demo/perf runs now load the title briefly before switching to the game
  scene. The tools wait for `Player` explicitly instead of assuming a fixed startup scene.
- New Game does not delete or archive existing saves; the first mission-start autosave in slot
  0 replaces the previous autosave as it always has. Manual slots stay untouched until saved.
- Title music and a credits/version detail pass remain out of scope.

### Follow-ups

- Add an explicit title-save picker only if playtests show players want to choose a slot
  before entering the city; today Continue always picks the newest readable save.
- Title music, credits sequence, and onboarding prompts can be raised as later presentation
  steps, subject to the current scope lock.
- Keep the pause menu's public settings aliases until every caller migrates to
  `settings_panel`; do not add new fields to the aliases.

## Review date

Revisit after the onboarding step lands. If playtests show Continue's newest-save rule is
confusing, evaluate a slot picker or a confirmation summary before changing the save format.
