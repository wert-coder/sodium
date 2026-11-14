# Controls

**Status:** Active
**Last updated:** 2026-11-14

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
| Save | `F5` | — | Quick save |
| Load | `F9` | — | Quick load |
| Release mouse | `Esc` | Start | Click window to recapture |

## Driving bindings

| Action | Key | Notes |
| --- | --- | --- |
| Accelerate | `W` | 22 m/s top speed (≈79 km/h) |
| Brake / reverse | `S` | Brake first, then reverse |
| Steer | `A` `D` | Speed-sensitive |
| Exit vehicle | `F` | Places player on the left side |

A handbrake is planned for the core sandbox phase (`Space` while driving).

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

- Mouse capture can be released with `Esc`.
- Objective uses text + shape, not colour alone.
- HUD text is high-contrast and scalable in code.

### Core sandbox

- Full remapping for keyboard and controller.
- Invert Y, sensitivity, FOV, camera shake toggle.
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
- [ ] `Esc` always returns the mouse, even during driving.
- [ ] Input works after load.
- [ ] Keyboard layout independence verified on AZERTY (physical keycodes).
- [ ] Alt-tab releases the mouse (Godot default) and refocus recaptures on click.
