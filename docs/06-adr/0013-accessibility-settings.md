# ADR-0013 — Accessibility settings and HUD application

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Project lead
- **Related:** [UI/UX](../02-game-design/ui-ux.md), [Controls](../02-game-design/controls.md), [Architecture](../03-technical/architecture.md), [TDD](../03-technical/tdd.md), [Test plan](../07-qa-release/test-plan.md), [ADR-0009](0009-title-entry-and-shared-settings.md), [ADR-0012](0012-hud-composition-facade.md)

## Context

The project's accessibility commitments (subtitles with size and background options,
colour-blind-safe HUD cues, and camera-motion options) were documented in `controls.md`,
`ui-ux.md`, and the GDD, but only audio and camera preferences were actually persisted or
exposed in the shared `SettingsPanel`. HUD labels were fixed at one subtitle size with a
translucent backing, the police heat and health ramps were colour-only teal/amber/red, and
camera impact shake and full-screen damage pulses had no off switch.

Step 5 is a presentation and onboarding pass, not the full E7-2 remapping milestone. The pass
therefore covers the options that can be applied live through the existing HUD widgets, camera
rig, and shared settings panel without changing gameplay state, mission arbitration, or the
save format. `settings.md` previously suggested consolidating once a third settings group
arrived; this step instead adds a third file matching `CameraSettings`, leaving consolidation
as a follow-up if a fourth group appears.

## Decision

1. **`AccessibilitySettings` is its own autoload.** `game/scripts/autoload/accessibility_settings.gd`
   follows `CameraSettings`: values are clamped at the boundary, saved with a 0.4 s debounce to
   `user://accessibility_settings.json` (outside the save slots), and emitted as
   `changed(key, value)` so every open surface reapplies at once. Defaults are subtitle scale
   `1.0`, solid subtitles `false`, colour-blind cues `false`, and reduced motion `false`.
   Subtitle scale is clamped to 100–150%. A test-storage switch mirrors `GuidedStart`.
2. **The shared `SettingsPanel` gains an `ACCESSIBILITY` card.** It holds a three-step subtitle
   size slider (100/125/150%), plus `Solid subtitles`, `Colour-blind cues`, and `Reduce motion`
   toggles. It is applied live, synced from signals, and covered by the existing Reset button.
   `PauseMenu` re-exposes the controls as aliases beside its audio/camera fields; the title
   Settings modal embeds the same panel. The heading shares the subtitle row so the 720p pause
   panel stays inside the viewport.
3. **Subtitles (`HudFeed`).** Subtitle scale multiplies the dialogue text and speaker font
   sizes, grows the dialogue band upward from its fixed bottom edge while staying clear of the
   interact prompt, and leaves the toast unchanged. Solid subtitles raise the dialogue band
   backing from 0.93 to 1.0 alpha. Defaults reproduce the pre-step geometry exactly.
4. **Colour-blind cues (`HudStatus`, `HudVitals`).** With cues on, the district heat ramp uses an
   Okabe-Ito-style blue/yellow/orange/magenta palette and the health ramp uses
   blue/yellow/vermillion, with the critical health readout switching to yellow. State names,
   district names, and numeric health remain the primary cues, so nothing is conveyed by colour
   alone in either mode. Defaults keep the original ramps.
5. **Reduced motion (`CameraRig`, `HudDamage`).** Reduced motion stops new impact shake, clears
   live shake, and zeroes body lean and driving slip roll while keeping aiming recoil, aiming
   FOV, and explicit view changes. The incoming-fire and crash screen flash keeps its timing and
   edge colour but drops to `REDUCED_FLASH_SCALE` (0.35) of its default brightness. Defaults
   reproduce the existing shake and flash behaviour exactly.
6. **No gameplay, save, or arbitration changes.** Nothing in missions, jobs, police, movement,
   or damage reads the new settings; only presentation and camera cosmetics do.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Put accessibility keys in `CameraSettings` | No new autoload | Mixes movement/camera preferences with UI, subtitle, and colour options in one file and payload | Rejected |
| One `AccessibilitySettings` autoload with its own profile file (chosen) | Mirrors `CameraSettings`; live `changed` signal; no save-slot migration | One more `user://` file and autoload | Chosen |
| Store everything in `GameState`/save slots | One storage location | Accessibility preferences would reset with New Game and travel with saves | Rejected |
| Full remapping, text scale for every label, and marker-shape presets | Covers all of E7-2 at once | Too large for the presentation pass and would touch input and every menu widget | Deferred to E7-2 |
| HUD-only customisation panel | Keeps `SettingsPanel` narrow | Splits settings between two screens and drifts from the shared panel contract | Rejected |

## Consequences

### Positive

- Subtitle size/background, colour-blind heat and health cues, and reduced camera motion are
  adjustable from both title and pause, persist automatically, and apply live.
- Defaults are untouched, so existing HUD, world, and camera suites keep their exact
  assertions.
- The camera rig and damage overlay keep gameplay feedback (recoil, aiming FOV, flash timing)
  while removing the motion patterns most likely to cause discomfort.

### Negative / accepted costs

- The pause settings panel grows by one compact card; the heading shares the subtitle row to
  keep the 720p modal inside the viewport.
- Subtitle scaling covers the dialogue band (which carries mission, story, and fallback
  subtitles) but not the toast, prompt, objective, or menu type; full text scaling remains
  E7-2 work.
- Colour-blind cues cover the heat and health ramps; notification category colours still rely
  on their category tags for disambiguation.
- Reduced motion softens rather than removes the damage flash, preserving the hit feedback.

### Follow-ups

- E7-2 (accessibility): remapping, full text scale, marker-shape presets, and a screen-reader
  pass for menus.
- Step 6/7: judge subtitle sizing and reduce-motion defaults against outside playtest notes.
- Consolidate the three settings files into one transactional store if a fourth group arrives.

## Review date

Revisit during E7-2 (accessibility) and after the step 6 playtest pass.
