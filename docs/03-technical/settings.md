# Settings

**Status:** Active (audio, camera, and accessibility settings implemented; shared SettingsPanel used by the title screen and pause menu, presentation steps 1 and 5)
**Last updated:** 2026-12-21

Player preferences are stored outside the save game. Deleting or migrating save files never resets
the mix, camera, or accessibility options.

| File | Owner | Contents |
| --- | --- | --- |
| `user://settings.json` | `AudioManager` | Six bus volumes and master mute |
| `user://camera_settings.json` | `CameraSettings` | Look sensitivity, invert Y, FOV |
| `user://accessibility_settings.json` | `AccessibilitySettings` | Subtitle scale and solid background, colour-blind cues, reduced motion |

All three files use `version` plus a named section, so future settings can be added without
touching gameplay code. Writes are debounced by 0.4 s and flushed on exit. Missing files, unknown
keys, and out-of-range values fall back to defaults or clamp to the documented range.

## Camera settings

`CameraSettings` (`game/scripts/autoload/camera_settings.gd`) is the only writer. `CameraRig`
reads it and listens for `changed(key, value)`, so edits apply while the pause menu or the
title Settings modal is open.

| Setting | Range | Default | Effect |
| --- | --- | --- | --- |
| `mouse_sensitivity` | 0.1–3.0 | 1.0 | Multiplies the base 0.0025 rad/pixel mouse look and the 2.8/2.0 rad/s stick look |
| `invert_y` | on/off | off | Reverses vertical mouse and right-stick look |
| `fov` | 50–100° | 70° | Camera field of view, applied immediately |

The JSON key keeps its original `mouse_sensitivity` name for save compatibility, but the value
now scales both mouse and gamepad look. A connected controller does not need a second setting.

Persistence format:

```json
{
  "version": 1,
  "camera": {
    "mouse_sensitivity": 1.0,
    "invert_y": false,
    "fov": 70.0
  }
}
```

Audio persistence is documented in [audio.md](audio.md).

## Accessibility settings

`AccessibilitySettings` (`game/scripts/autoload/accessibility_settings.gd`) is the only writer.
`HudFeed`, `HudStatus`, `HudVitals`, `HudDamage`, and `CameraRig` read it and listen for
`changed(key, value)`, so edits apply live from either the title Settings modal or the pause menu.

| Setting | Range | Default | Effect |
| --- | --- | --- | --- |
| `subtitle_scale` | 1.0–1.5 | 1.0 | Multiplies the dialogue band's text and speaker font sizes (100/125/150% steps) and grows the band upward from its fixed bottom edge |
| `solid_subtitles` | on/off | off | Raises the dialogue band backing from 0.93 to 1.0 alpha |
| `colorblind_cues` | on/off | off | Switches the district heat ramp to blue/yellow/orange/magenta and the health ramp to blue/yellow/vermillion; state names, district names, and numeric health stay visible |
| `reduce_motion` | on/off | off | Stops impact shake, body lean, and driving slip roll and softens the full-screen damage flash to 0.35 of its default brightness; aiming recoil and aiming FOV stay |

Persistence format:

```json
{
  "version": 1,
  "accessibility": {
    "subtitle_scale": 1.0,
    "solid_subtitles": false,
    "colorblind_cues": false,
    "reduce_motion": false
  }
}
```

The shared `SettingsPanel` (`game/scripts/ui/settings_panel.gd`) exposes audio, camera, and
accessibility in one layout: the title screen embeds it in a focus-trapped modal, and the pause
menu embeds it above saves and controls (with its older public field names aliased to the panel's
controls). Both screens sync from the autoloads on open, write through the managers, and never own
settings state. The accessibility card's heading shares the subtitle row so the pause panel stays
within a 720p viewport.

## Title and pause actions

| Screen / Action | Behavior |
| --- | --- |
| Title Settings | Opens the shared audio/camera/accessibility modal; Back, Esc, or B closes and restores focus |
| Title New Game | Resets session slots/playtime and loads the game scene without deleting saves |
| Title Continue | Loads the newest readable save with autosave suppressed until it restores |
| Title New Game (first run) | Opens the one-time guided start; Backspace, B, or Circle skips it |
| Guided start | Display-only, non-blocking; no settings change and no input capture except `skip_guide` |
| Title Quit | Exits the game |
| Pause Resume | Unpauses the tree and recaptures the mouse |
| Slot selector | Chooses manual slot 1–3; metadata and thumbnail update immediately |
| Save slot | Writes the selected slot atomically, keeps the menu open, reports success or failure |
| Load slot | Restores the selected slot, keeps the menu open, reports success or failure |
| Load autosave | Restores the autosave slot |
| Quit to desktop | Exits without an implicit save |
| Reset settings | Restores audio, camera, and accessibility defaults |

## Why three files

Audio, camera, and accessibility settings have different owners and failure modes. Keeping
separate files means one group cannot clobber another's preferences, and each autoload mirrors the
same small debounced-save `changed(key, value)` pattern. Presentation step 5 added accessibility as
its own group per [ADR-0013](../06-adr/0013-accessibility-settings.md) instead of folding it into
`CameraSettings`. If a fourth group arrives, consolidate them into one settings manager with an
atomic write rather than adding another file.

## Tests

The headless smoke test checks camera defaults, clamping, disk round-trip, live FOV application,
sensitivity scaling, invert-Y pitch, every pause control, slot selection, and save/load actions
from the menu. `title_test` covers the shared Settings panel from the title (live audio and
camera, mute, reset, modal focus trapping and close, and device-following hints).
`guided_start_test` covers the first-run card, its device-following text, and the `skip_guide`
action. `accessibility_test` covers accessibility defaults, clamping, disk round-trip, the shared
panel controls and reset, pause aliases, subtitle scale/band growth and solid backing,
colour-blind heat and health ramps, softened damage flash, and reduced-motion shake suppression.
Manual persistence checks are in the [test plan](../07-qa-release/test-plan.md).
