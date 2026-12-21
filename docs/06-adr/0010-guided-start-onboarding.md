# ADR-0010 — One-time guided start for New Game

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Project lead
- **Related:** [UI/UX](../02-game-design/ui-ux.md), [Save system](../03-technical/save-system.md), [Settings](../03-technical/settings.md), [TDD](../03-technical/tdd.md), [Test plan](../07-qa-release/test-plan.md), [ADR-0009](0009-title-entry-and-shared-settings.md)

## Context

The title screen gave the project a front door, but a first-time player who chose New Game still
met the HUD with no explanation of move, camera, sprint, interacting, or vehicles. The controls
hint under the HUD is a permanent legend; it does not teach the order of play or point at the
first job. At the same time, onboarding must not invent a tutorial district, gate movement, take
control away, or re-explain itself to every returning player, every Continue, or every capture
and test run.

Two constraints shape the solution. First, the session's real state already exists: the player
controller owns position, camera, and vehicle state, and `MissionManager` owns the First Job
steps. A coach can observe those instead of driving them. Second, a coach that runs on every
direct `main.tscn` load would appear in tools, demos, and tests; only the title's explicit New
Game should arm it.

## Decision

1. **A separate non-blocking `GuidedStart` layer owns the coach.** `game/scripts/ui/guided_start.gd`
   is a `CanvasLayer` on layer 9 (under the HUD's layer 10) added by `main.gd` after the mission
   is wired. It draws a `PanelContainer` card top-centre below the clock from `UIStyle`, makes
   it mouse-ignore, takes no focus, never pauses the tree, and adds itself to the
   `guided_start` group. It is invisible and processing-off until begun.
2. **Five steps advance from real play, in order.** Move: 4 m of planar displacement from the
   start position. Look: camera yaw or pitch past a small threshold. Sprint: real `sprint` input
   while planar speed exceeds jog speed. Pickup: the real First Job leaving `pickup` (the
   contract desk tracks `state`). Vehicle: entering any car, or finishing First Job on foot. A
   player who enters a car early ends the lesson rather than being told to get out. The coach
   reads player and mission state only; it does not advance the mission, change cash, rewrite the
   HUD objective, or inject input.
3. **Only title New Game arms it, and only once per profile.** `SaveManager.begin_new_game()`
   sets a `new_game_start_pending` session flag; `request_startup_load()` and `load_game()` clear
   it so Continue and loaded saves never show the coach. `main.gd` consumes the flag once after
   wiring and calls `begin_if_eligible()`. Eligibility also requires a profile that has not
   completed or skipped the coach. Completion or a skip writes `version: 1, completed: true` to
   `user://guided_start.json`, outside `user://saves/`, so deleting or replacing saves does not
   reset onboarding and no save-format field is added. Tests swap the path with
   `use_test_storage()`.
4. **Instructions follow the active device and skip consumes only its own input.** Step bodies
   are format strings over `{move}`, `{look}`, `{sprint}`, `{interact}`, and `{enter_vehicle}`
   rendered through `InputGlyphs.format()`, and the card refreshes on `device_changed`.
   `skip_guide` (Backspace, B, Circle on the Xbox/PlayStation sets) is registered in `InputSetup`
   and `InputGlyphs`; when the coach is active its `_unhandled_input` handles that action and
   marks the event handled, closing and persisting the profile without touching the mission.
5. **Captures open the coach directly.** `--screenshot=guided_start` looks up the
   `GuidedStart` child of the game scene and calls `begin()`, so the still documents the card
   without depending on profile state or title timing. Direct scene loads, demos, and existing
   suites still see no active coach.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Coach inside `HUD` | HUD owns the card position | Bloats the 1,200-line HUD that step 4 splits; couples onboarding to layout code | Rejected |
| Blocking modal tutorial with scripted movement | Deterministic timing | Violates "never block control"; steals input; needs its own state machine and pause rules | Rejected |
| Store completion in each save | Travels with a save | New Game and other slots would re-show or hide it unpredictably; changes save format | Rejected |
| Separate `GuidedStart` layer + New Game session flag + profile file (chosen) | Observes existing state; cannot appear in Continue/tools/tests; reset is one profile file; small, testable surface | One more composition-root child and two session flags in `SaveManager` | Chosen |
| Timed auto-advance | Simple | Punishes players who read slowly or look around; does not confirm a verb was used | Rejected |

## Consequences

### Positive

- A first-time New Game now teaches move, look, sprint, the first pickup, and vehicles from the
  player's real actions without pausing or changing gameplay, mission, or payout behaviour.
- Continue, direct loads, captures, demos, and tests never show the coach; a completed profile
  stays quiet across saves and sessions until `user://guided_start.json` is removed.
- Device-following hints reuse `InputGlyphs` and the `skip_guide` action is testable in isolation.

### Negative / accepted costs

- `SaveManager` carries a second transient handoff flag beside the startup-load slot; both are
  cleared on New Game, Continue, and load, and `guided_start_test` covers the handoff.
- Onboarding progress is profile-local rather than per-save: a player who completes it once will
  not see it on a later New Game unless the profile file is deleted. This is intentional.
- A player who enters a car immediately ends the lesson before the other verbs; the coach is
  optional help, not a gate.
- The permanent controls hint under the HUD stays for now; its hiding rule moves to the
  accessibility/playtest pass.

### Follow-ups

- Recorded VO for coach lines remains out of scope; the card is text with device glyphs.
- Revisit a settings toggle to replay the guided start if playtests ask for it.
- Decide whether the permanent controls hint hides after first input using outside playtest
  notes (step 6) rather than guessing now.

## Review date

Revisit after the outside-playtest step (step 6) and the accessibility step (step 5). If new
players still miss controls when the guide is skipped or finished, consider replay entry in the
pause menu before adding new tutorial scenes.
