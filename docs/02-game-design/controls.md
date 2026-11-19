# Controls

**Status:** Active
**Last updated:** 2026-11-19

## Principles

- One action, one key. No hidden modifier combos for core verbs.
- Context is shown, not guessed: prompts appear when an action is available.
- Keyboard/mouse and controller are peers. The slice is keyboard/mouse only.
- Bindings are remappable in production; the slice uses fixed bindings registered at runtime.

## Slice bindings (implemented)

| Action | Keyboard / mouse | Gamepad (planned) | Notes |
| --- | --- | --- | --- |
| Move | `W` `A` `S` `D` | Left stick | Camera-relative |
| Look | Mouse | Right stick | Captured cursor |
| Sprint | `Shift` | Left stick click / B | 10 m/s vs 6 m/s |
| Jump | `Space` | A / Cross | 5 m/s launch |
| Enter / exit vehicle | `F` | Y / Triangle | Within 4.5 m of a car |
| Interact | `E` | X / Square | Mission markers |
| Retry after mission failure | `R` | — | Checkpoint retry; only active while failed |
| Map | `M` | — | Opens the full city map; `M` or `Esc` closes |
| AI debug | `F3` | — | Developer overlay: lane lines, car paths, signal state, sidewalk graph, pedestrian routes |
| Save | `F5` | — | Quick save to the selected slot (1–3) |
| Load | `F9` | — | Quick load; falls back to autosave if the selected slot is empty |
| Pause / release mouse | `Esc` | Start | Opens the pause menu; `Esc` again resumes. While the map is open, `Esc` closes the map instead |

## Driving bindings

| Action | Key | Notes |
| --- | --- | --- |
| Accelerate | `W` | 22 m/s top speed (≈79 km/h) |
| Brake / reverse | `S` | Brake first, then reverse |
| Steer | `A` `D` | Speed-sensitive |
| Exit vehicle | `F` | Places player on the left side |

A handbrake is planned for the core sandbox phase (`Space` while driving).

## Pause and settings

`Esc` opens a pause overlay, pauses the simulation, and releases the mouse. From there the player
can resume, change Master/Music/SFX volume with live feedback, mute everything, adjust mouse
sensitivity, invert Y, and FOV, save or load the game, reset settings, or quit to desktop.

Audio settings are stored in `user://settings.json`; camera settings are stored in
`user://camera_settings.json`. Both are separate from the save game. See
[settings.md](../03-technical/settings.md) and [audio.md](../03-technical/audio.md).

## Map

`M` opens a full-screen, north-up city map and pauses the simulation. Drag with the left mouse
button to pan; scroll to zoom around the cursor. `M` or `Esc` closes the map and resumes. Zoom and
pan are clamped to the city footprint. The pause menu and map screen cannot be open at the same
time: whichever is open keeps `Esc`, and the other refuses to open.

The minimap above the health bar is always visible during play. It redraws 10 times per second,
centres on the player, and shows the objective, drivable cars, the safehouse, and a rotating
player arrow with `N` at the top. Ambient traffic is deliberately not shown.

## Developer tools

`F3` toggles the AI overlay. It draws the lane centre lines, each car's remaining path
(green moving, yellow braking, red waiting), and a colour-coded marker at every intersection:
the left marker is the north-south state, the right marker the east-west state. It also draws
the sidewalk graph (blue ring edges, violet crossings) and each pedestrian's remaining route in
cyan. The overlay is off by default and does no work while hidden. `--traffic-debug` enables it
at launch for captures.

## Mission retry

When the active mission fails (death, leaving a vehicle-required step, or a timeout), the HUD shows
the reason and markers hide. `R` retries from the last checkpoint with full health and the same
step; it does nothing when no mission is failed. The key is ignored after completion.

## Saving

`F5` writes the slot selected in the pause menu. `F9` loads that slot, or the autosave if the slot
is empty. The pause menu lists slots 1–3 with mission, cash, playtime, timestamp, and a thumbnail,
and offers an explicit "Load autosave" action. Autosave runs when a mission starts or completes
and when the player enters the cyan safehouse ring near spawn. Audio and camera settings use
separate files; see [settings.md](../03-technical/settings.md).

## Input implementation

Actions are registered in `game/scripts/autoload/input_setup.gd` using physical keycodes, so they
work on AZERTY and other layouts. Gameplay code never reads raw keys; it reads actions.

```gdscript
Input.get_vector("move_left", "move_right", "move_forward", "move_back")
```

This makes remapping and controller support a data change, not a code change.

## Camera

| Setting | Default | Range (planned) |
| --- | --- | --- |
| Mouse sensitivity | 0.0025 rad/px | 0.0005–0.006 |
| Invert Y | Off | On/Off |
| Field of view | 70° | 60–90° |
| Third-person distance | 5.0 m | 3.5–7.0 m |
| Driving distance | 7.0 m | 5.5–9.0 m |

Camera collision is enabled against world geometry only. The spring arm pulls in smoothly and
recovers with a short delay.

## Accessibility commitments

### Slice

- `Esc` opens pause and releases the mouse; while the map is open, `Esc` closes the map.
- `M` opens the map from gameplay; the close hint is always visible on the map.
- Objective uses text + shape, not colour alone.
- HUD text is high-contrast and scalable in code.
- Master, Music, and SFX volumes plus a master mute are available at any time.
- Mouse sensitivity, invert Y, and FOV are adjustable from pause and persist.

### Core sandbox

- Full remapping for keyboard and controller.
- Invert Y, sensitivity, and FOV are implemented; camera shake toggle remains.
- Subtitles with size, background, and speaker labels.
- Colour-blind presets and marker shapes.
- Hold-to-press alternatives for any rapid input.
- Pause always available.

### Release

- Steam Input / XInput glyph swapping.
- One-handed layout support where feasible.
- Screen-reader pass for menus (Godot accessibility plugin evaluation).
- Motion sickness options: FOV, camera bob off, motion blur off, vignette off.

## Testing checklist

- [ ] Every action can be triggered without touching a debug key.
- [ ] Prompt text matches the actual key.
- [ ] No action fires twice on one press.
- [ ] `Esc` always opens pause and returns the mouse, even during driving.
- [ ] Input works after load.
- [ ] Keyboard layout independence verified on AZERTY (physical keycodes).
- [ ] Alt-tab releases the mouse (Godot default) and refocus recaptures on click.
