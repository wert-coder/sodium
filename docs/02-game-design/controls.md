# Controls

**Status:** Active
**Last updated:** 2026-12-21

## Principles

- One action, one control. No hidden modifier combos for core verbs.
- Context is shown, not guessed: prompts appear when an action is available.
- Keyboard/mouse and controller are peers. Every gameplay verb has both bindings.
- Glyphs follow the device that was used last; prompts never show the wrong button.
- Bindings are remappable in production; the slice uses fixed bindings registered at runtime.

## Slice bindings (implemented)

| Action | Keyboard / mouse | Gamepad | Notes |
| --- | --- | --- | --- |
| Move | `W` `A` `S` `D` | Left stick | Camera-relative |
| Look | Mouse | Right stick | Captured cursor |
| Sprint | `Shift` (hold) | `RT` / `R2` (hold) | 8.6 m/s vs 5.0 m/s; never gated by a resource |
| Jump | `Space` | `A` / Cross | 4.8 m/s launch; disabled while crouched |
| Crouch | `C` | L3 | 2.8 m/s, lower camera, quieter footsteps, no jump |
| Cycle view | `V` | R3 | Third → second (close shoulder) → first; the weapon auto-switch respects the choice |
| Jobs & log | `J` | Pause menu → Jobs & Log | Read-only contract desk with category filters, live distances, contact trust, and notification history |
| Phone | `P` | Pause menu → Phone | Read-only jobs, contacts, messages, and a city-map shortcut |
| Bandage | `H` | D-pad Up | Stops bleeding and clears recordable wounds; two carried |
| Enter / exit vehicle | `F` | `Y` / Triangle | Within 4.5 m of a car |
| Interact | `E` | `X` / Square | Mission markers, benches, bins, hydrants, and streetlight switches |
| Punch / throw | `LMB` | `RB` / `R1` | Three-hit combo; throws a held target; fists only |
| Block | `RMB` (hold) | `LB` / `L1` (hold) | Front damage reduced by 85%; unlimited while held; fists only |
| Grab / drop | `G` | D-pad Down | Light targets within 2.2 m and in front |
| Draw pistol / equip fists | `2` / `1` | D-pad Right / Left | Drawing blends into first person; holstering returns to the chase camera, unless the player has explicitly chosen a view with `V` |
| Fire | `LMB` | `RB` / `R1` | Semi-automatic; one round per press, 0.16 s minimum interval |
| Aim | `RMB` (hold) | `LB` / `L1` (hold) | Zooms the first-person view, tightens spread, locks facing, slows movement |
| Reload | `R` | D-pad Up | Retry keeps priority while a mission is failed |
| Retry after mission failure | `R` | D-pad Up | Checkpoint retry; only active while failed |
| Map | `M` | View / Create | Opens the full city map |
| AI debug | `F3` | — | Developer overlay: lane lines, car paths, signal state, sidewalk graph, pedestrian routes |
| Save | `F5` | — | Quick save to the selected slot (1–3) |
| Load | `F9` | — | Quick load; falls back to autosave if the selected slot is empty |
| Pause | `Esc` | Menu / Options | Opens the pause menu |
| Skip guided start | `Backspace` | `B` / Circle | Closes the first-run coach without pausing; only while its card is active |
| Close menu / map | `Esc` | `B` / Circle | Resume gameplay; `Esc` closes the map instead of opening pause |

The HUD hint, mission prompts, pause menu, and map footer all switch between keyboard and
controller text on the next input. Prompts are authored with tokens such as
`{interact} — Pick up package`; the HUD resolves them through `InputGlyphs`, so the same data
renders `E — Pick up package` or `X — Pick up package` without a scene change.

## Driving bindings

| Action | Keyboard | Gamepad | Notes |
| --- | --- | --- | --- |
| Accelerate | `W` | `RT` / `R2` | 22 m/s top speed (≈79 km/h), analogue trigger |
| Brake / reverse | `S` | `LT` / `L2` | Brake first, then reverse |
| Steer | `A` `D` | Left stick X | Speed-sensitive and analogue |
| Handbrake | `Space` | `LB` / `L1` | Drops rear grip for a readable handbrake turn |
| Radio on/off | `T` | D-pad Right | Only while driving; remembers the station, track position, and power state across cars in the session |
| Next station | `Y` | D-pad Left | Only while driving with the stereo on; cycles SODIUM FM 88.4 and KILN FM 101.9 and remembers each station's track position |
| Exit vehicle | `F` | `Y` / Triangle | Places player on the left side |

The handbrake is a rear-only brake: it locks the rear wheels, reduces their lateral grip, and
lets the tail rotate. It is not a park brake, so the car still needs the service brake to stop
and hold.

## Melee

Combat is on foot only; attacking while driving is ignored. A training dummy stands on the
sidewalk east of the south road at `(7, 36)`.

| Action | Keyboard / mouse | Gamepad | Notes |
| --- | --- | --- | --- |
| Punch | `LMB` | `RB` / `R1` | Starts a three-hit combo: 12, 12, 18 damage |
| Block | `RMB` (hold) | `LB` / `L1` (hold) | Absorbs 85% of front damage while held; chip damage still lands |
| Grab / drop | `G` | D-pad Down | Grabs a light target within 2.2 m and in front; press again to drop |
| Throw | `LMB` while holding | `RB` / `R1` while holding | Launches the held target; it deals impact damage when it lands |

- A valid hit registers once per swing and requires the target to be within 2.0 m and inside a
  facing cone. Whiffs still play the full swing.
- A held guard never breaks: blocking absorbs 85% of front damage until released, while chip
  damage still applies.
- The HUD shows a target strip after a landed hit.
- The target contract is a duck-typed `melee_targets` group. Every sidewalk pedestrian and every
  driver ejected from a carjacked traffic car implements it, so all of them can be punched,
  grabbed, thrown, and knocked out.

## Firearms

Weapon slots are contextual: `LMB`/`RB` throws a punch with fists out and fires the pistol when
it is drawn. `RMB`/`LB` blocks with fists and aims with the pistol.

| Action | Keyboard / mouse | Gamepad | Notes |
| --- | --- | --- | --- |
| Draw pistol | `2` | D-pad Right | Melee attack, grab, and block are locked out |
| Equip fists | `1` | D-pad Left | Holsters the pistol and restores melee |
| Fire | `LMB` | `RB` / `R1` | 26 body / 52 headshot; 0.16 s between shots |
| Aim | `RMB` (hold) | `LB` / `L1` (hold) | 55° FOV, 0.0025 rad spread instead of 0.045, 45% movement |
| Reload | `R` | D-pad Up | 1.35 s; auto-starts when firing an empty magazine |

- The pistol starts with a 12-round magazine and 48 reserve rounds. Switching to fists cancels a
  reload without losing ammo.
- Drawing the pistol switches to a first-person camera and viewmodel; holstering, entering a
  vehicle, dying, or teleporting returns to the third-person chase camera.
- A headshot is classified by hit height and deals double damage: two headshots or three body
  shots defeat the training dummy; one headshot defeats a pedestrian.
- Shots are hitscan from the camera crosshair and stop on the first world, vehicle, pedestrian, or
  melee target collider. Walls fully block shots.
- The ammo panel only appears while the pistol is drawn. The reticle tightens while aiming and
  flashes gold for a body hit, red for a headshot.
- `R` reloads during normal play. While a mission is failed, the same input retries the mission
  instead, so the failure prompt is never stolen by the weapon.

## Deadzones and sensitivity

- Movement stick: 0.20 deadzone.
- Camera stick: 0.25 deadzone (drift below a quarter deflection is ignored).
- Triggers: 0.15 deadzone.
- The pause menu's **Sensitivity** slider scales mouse look (rad/px) and right-stick look
  (rad/s). At 100%, the stick turns at 2.8 rad/s and pitches at 2.0 rad/s.
- **Invert Y** applies to both the mouse and the right stick.
- Aim sensitivity uses the same sliders as look sensitivity; there is no separate scoped
  multiplier in this slice.

## Pause and settings

`Esc` or Menu/Options opens a pause overlay, pauses the simulation, and releases the mouse. From
there the player can resume, change Master/Music/SFX volume with live feedback, mute everything,
adjust look sensitivity, invert Y, and FOV, save or load the game, reset settings, or quit to
desktop. `Esc`, Menu/Options, or `B`/Circle resumes.

Controller users navigate the pause menu with the d-pad or left stick and activate controls with
`A`/Cross. Focus starts on **Resume** each time the menu opens.

Audio settings are stored in `user://settings.json`, camera settings are stored in
`user://camera_settings.json`, and accessibility options are stored in
`user://accessibility_settings.json`. All three are separate from the save game. See
[settings.md](../03-technical/settings.md) and [audio.md](../03-technical/audio.md).

## Map

`M` or View/Create opens a full-screen, north-up city map and pauses the simulation.
Keyboard/mouse: drag with the left mouse button to pan, scroll to zoom around the cursor, or use
`+`/`-` to zoom around the centre. Gamepad: left stick or d-pad pans, `RT`/`R2` zooms in, and
`LT`/`L2` zooms out around the view centre. `M`, `Esc`, View/Create, or `B`/Circle closes the map
and resumes. Zoom and pan are clamped to the city footprint. The pause menu and map screen cannot
be open at the same time: whichever is open keeps the close input, and the other refuses to open.

The minimap above the health bar is always visible during play. It redraws 10 times per second,
centres on the player, and shows the objective, drivable cars, the safehouse, and a rotating
player arrow with `N` at the top. Ambient traffic is deliberately not shown.

## Phone

`P` or the pause menu's **PHONE** button opens the phone and pauses the simulation. `CONTRACTS`
lists the thirty authored contracts with their giver, step count, pay, brief, and status; an
`AVAILABLE` contract has a **START CONTRACT** button, while active, failed, locked, and completed
contracts explain why they cannot start. Starting one switches the mission runner and closes the
phone. `JOBS` lists the three repeatable side jobs with live status, distance, and pay; `CONTACTS`
shows Rosa, Kade, Mara, Nell, Hollis, Wren, Sable, and Ivo with their tier, trust bar, next threshold, lifetime counts, and last reason;
`MESSAGES` lists the notification feed newest first. The footer's **CITY MAP** button closes the
phone and opens the full map, and `M` does the same. `P`, `Esc`, or `B`/Circle closes the phone
and resumes. The phone never accepts a side job, pays money, or changes a run without the explicit
contract action, and it refuses to stack on the pause menu, contract desk, shop panel, or map.

## Developer tools

`F3` toggles the AI overlay. It draws the lane centre lines, each car's remaining path
(green moving, yellow braking, red waiting), and a colour-coded marker at every intersection:
the left marker is the north-south state, the right marker the east-west state. It also draws
the sidewalk graph (blue ring edges, violet crossings) and each pedestrian's remaining route in
cyan. The overlay is off by default and does no work while hidden. `--traffic-debug` enables it
at launch for captures.

## Mission retry

When the active mission fails (death, leaving a vehicle-required step, or a timeout), the HUD shows
the reason and markers hide. `R` or D-pad Up retries from the last checkpoint with full health and
the same step; it does nothing when no mission is failed. The input is ignored after completion.

## Mission dialogue

Contact lines appear automatically as subtitles above the interact prompt; there is no dialogue
key and no choice prompt. A line holds for about 5.5 s, is replaced by the next authored beat, and
clears when a beat has nothing to say, when the mission fails, or when a save loads. Recorded VO is
optional: a missing cue leaves the subtitle and never interrupts play.

## Saving

`F5` writes the slot selected in the pause menu. `F9` loads that slot, or the autosave if the slot
is empty. Saving and loading stay keyboard-only in the slice; the pause menu exposes both actions
to controller users as focusable buttons. The pause menu lists slots 1–3 with mission, cash,
playtime, timestamp, and a thumbnail, and offers an explicit "Load autosave" action. Autosave runs
when a mission starts or completes and when the player steps onto the safehouse porch near spawn.
Audio and camera settings use separate files; see [settings.md](../03-technical/settings.md).

## Input implementation

Actions are registered in `game/scripts/autoload/input_setup.gd` using physical keycodes and
gamepad events, so they work on AZERTY and other layouts. Gameplay code never reads raw keys; it
reads actions.

```gdscript
Input.get_vector("move_left", "move_right", "move_forward", "move_back")
Input.get_vector("look_left", "look_right", "look_up", "look_down")
Input.get_action_strength("accelerate")
```

`input_glyphs.gd` tracks the last device and owns the keyboard/Xbox/PlayStation strings. Any key or
mouse press switches to keyboard; any gamepad button or stick deflection above 0.5 switches to
gamepad. A connected DualSense/DualShock controller selects PlayStation shapes; otherwise Xbox
letters are used. UI reads `InputGlyphs.glyph(action)` or formats token text with
`InputGlyphs.format(text)`.

This makes remapping and additional controller families a data change, not a gameplay change.

## Camera

| Setting | Default | Range |
| --- | --- | --- |
| Look sensitivity | 100% | 10–300% |
| Invert Y | Off | On/Off |
| Field of view | 70° | 50–100° |
| Third-person distance | 5.5 m | fixed in the slice |
| Driving distance | 7.5 m | fixed in the slice |
| First-person view | Pistol drawn | blend in 0.65 s, out 0.35 s |
| Aim zoom | 55° | fixed in the slice |

Camera collision is enabled against world geometry only. The spring arm pulls in smoothly and
recovers with a short delay. Drawing the pistol closes the arm and moves the camera to the eye;
holstering, driving, death, and teleport restore the chase camera.

## Accessibility commitments

### Slice

- `Esc` or Menu/Options opens pause and releases the mouse; `Esc` or `B`/Circle closes the map.
- `M` or View/Create opens the map from gameplay; the close hint is always visible on the map.
- Every core verb has a controller binding; glyphs always match the active device.
- Objective uses text + shape, not colour alone.
- HUD text is high-contrast and scalable in code.
- Subtitle size (100/125/150%) and a solid subtitle background are adjustable and persist.
- Colour-blind cues switch the heat and health ramps while names and numbers stay visible.
- Reduced motion removes impact shake, body lean, and driving slip roll and softens damage
  flashes; aiming recoil and FOV stay.
- Master, Music, and SFX volumes plus a master mute are available at any time.
- Look sensitivity, invert Y, and FOV are adjustable from pause and persist.

### Core sandbox

- Full remapping for keyboard and controller.
- Invert Y, sensitivity, and FOV are implemented; reduced motion covers shake, lean, and flash.
- Subtitles have size, a solid-background toggle, and speaker labels; full text scale remains.
- Colour-blind heat/health cues and marker shapes are implemented; full presets remain.
- Hold-to-press alternatives for any rapid input.
- Pause always available.

### Release

- Steam Input / XInput glyph swapping.
- One-handed layout support where feasible.
- Screen-reader pass for menus (Godot accessibility plugin evaluation).
- Motion sickness options: FOV, camera bob off, motion blur off, vignette off.

## Testing checklist

- [x] Every core action has a keyboard and a gamepad binding (smoke test).
- [x] Stick and trigger deadzones are registered (smoke test).
- [x] Glyphs switch on a key press and on a gamepad press (smoke test).
- [x] Mission prompt tokens re-render when the device changes (smoke test).
- [x] Right-stick look uses the shared sensitivity and invert setting (smoke test).
- [x] `B`/Circle closes the pause menu and the map (smoke test).
- [x] Punch, block, grab, throw, combo buffering, and guard break are covered headlessly (`melee_test.tscn`).
- [x] Punch arm extension, combo alternation, pedestrian targets, and traffic carjacking are covered
      headlessly (`melee_test.tscn`).
- [x] Melee bindings do not steal interact (`X`) or vehicle (`Y`) (melee test).
- [ ] Land three punches on the training dummy with mouse and with `RB`/`R1`; the attacking arm
      visibly animates and the HUD strip matches.
- [ ] Punch a sidewalk pedestrian and an ejected traffic driver; both react, flee, and recover.
- [ ] Carjack a moving traffic car with `F`/`Y`; the driver leaves and the car handles like a
      parked car after entry.
- [ ] Hold block and take a hit from the dummy's direction; chip damage lands and the guard stays up.
- [ ] Grab the dummy with `G`/D-pad Down, walk, then throw it; it lands and deals impact damage.
- [ ] Spam attack and block while pausing mid-swing; the player returns to idle with no stuck state.
- [ ] Complete First Job with only an Xbox or DualSense controller (manual, pending hardware pass).
- [ ] Drive with triggers and stick at the same pace as keyboard, with no steering dead zone surprises.
- [ ] Prompt text matches the actual control on both device families.
- [ ] No action fires twice on one press.
- [ ] Input works after load.
- [ ] Keyboard layout independence verified on AZERTY (physical keycodes).
- [ ] Alt-tab releases the mouse (Godot default) and refocus recaptures on click.
