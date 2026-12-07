# Firearms

**Status:** Implemented (E3-2 first slice; first-person, feedback, and ammo economy 2026-12-04)
**Last updated:** 2026-12-04
**Code:** `game/scripts/combat/firearm_controller.gd`,
`game/scripts/player/camera_rig.gd`, `game/scripts/player/punch_animator.gd`,
`game/scripts/combat/training_dummy.gd`, `game/scripts/ai/pedestrian.gd`,
`game/scripts/ai/police_officer.gd`
**Acceptance:** `game/tests/firearm_test.tscn` (195 checks) and the firearm block in
`smoke_test.tscn`

## Scope

E3-2 adds the first ranged verb: a semi-automatic pistol with a 12-round magazine, reserve ammo,
hip fire, aim, manual and automatic reload, hitscan damage, body/headshot multipliers, and hit
reactions on every existing melee target. The follow-up adds a first-person camera and viewmodel
whenever the pistol is drawn, plus a faster 0.16 s fire interval. Firearms deliberately reuse the
melee target contract instead of introducing a second health system.

Not in this slice: multiple guns, a full shop menu, reload cancellation into another action
beyond weapon switching, cover, and ballistic travel. The E4-1 ammo counter sells whole packs from
a walk-up prompt, and the reserve is stored in the player save. Hostile police gunfire was added
with the E3-5 response; other enemy shooters, suppression, and ballistics remain future work.

## Controls

| Verb | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Draw pistol / equip fists | `2` / `1` | D-pad Right / Left |
| Fire | `LMB` | `RB` / `R1` |
| Aim (hold) | `RMB` | `LB` / `L1` |
| Reload | `R` | D-pad Up |

`block` is contextual: with fists it is the melee guard, and with the pistol drawn it is aim.
Melee attack, grab, and block are disabled while a firearm is drawn, so one button cannot start
two combat actions. Pressing `1` / D-pad Left holsters the pistol, restores melee immediately, and
blends back to the third-person camera.

Reload intentionally shares `R` / D-pad Up with mission retry. `FirearmController` ignores the
input while the mission manager reports a failed mission, so retry keeps priority; during normal
play the same input reloads.

## State

`FirearmController` is a sibling of `MeleeController` under the player. It owns weapon selection,
ammo, cooldowns, reload timing, the hitscan, and the greybox gun visual. The player and HUD only
receive signals.

```
FISTS ──2──▶ PISTOL READY ──fire──▶ COOLDOWN ──▶ PISTOL READY
                  │  ▲
          hold aim │  │ release
                  ▼  │
                AIMING
                  │
             R / empty
                  ▼
               RELOADING ──timer──▶ PISTOL READY
                  │
             1 / switch
                  ▼
                FISTS
```

- Semi-automatic: one `attack` press fires at most one round. Holding the button does not
  auto-fire. A press that arrives inside the 0.16 s interval is buffered and fires as soon as the
  interval expires, so fast clicking is not silently dropped; a press with no ammo still plays the
  empty click.
- Empty magazine: the trigger plays `pistol_empty`, refuses the shot, and starts a reload when
  reserve ammo exists.
- Reload transfers `min(missing, reserve)` after 1.35 s. Switching to fists cancels the timer
  without moving ammo; switching back does not resume it.
- Entering a vehicle cancels aim and reload, swaps the viewmodel out, and forces the chase camera;
  firing and reloading are refused while driving.
- The pistol stays drawn across respawn/teleport but transient aim/reload state is cleared.
  Death drops back to third person for the knockout and respawn; a teleport keeps the drawn pistol
  and first-person view.
- Police loot is the first ammo source outside the starting load. A downed officer drops one
  `LootPickup`: 65% ammo (12 reserve rounds) and 35% a pistol (24 reserve rounds, auto-equipped).
  The glowing pickup bobs and spins, collects on proximity, and expires after 45 s.

## Aim and movement

- Holding aim raises the pistol arm, tightens the crosshair, locks the visual body to the camera
  yaw, scales movement to 45%, zooms the first-person FOV to 55°, and scales look input to 62% so
  the sights can settle on a distant target. Hip-ready movement is 92%.
- Spread is a moving cone: 0.028 rad at a still hip and 0.060 rad at a run; aiming tightens that to
  0.0015 rad at rest and 0.008 rad while moving. Each shot adds 0.009 rad of bloom for 0.10 s,
  capped at 0.027 rad and recovering at 0.085 rad/s, so paced fire stays accurate while a fast
  burst opens up. The HUD reticle reads the same value through `spread_changed`.
- The three-dot iron sights sit on the camera ray while aiming: the front lamp and both rear lamps
  frame the reticle. Shots still travel from the camera centre through the crosshair, so cover and
  target geometry are respected.
- Reload drops the arms to a workspace pose; jumping is refused during the reload.

## First-person view

Drawing the pistol is the view switch. `CameraRig` blends a 0.65 s enter and 0.35 s exit between
the chase spring arm and an eye at the player's head; the spring arm closes to zero while the blend
is high, and the pitch range widens to ±1.35 rad so the player can look up and down without the
third-person clamps. Unarmed play stays third person, and entering any vehicle overrides the request
so the chase camera always returns while driving. Death clears the request for the knockout and
respawn; a teleport keeps the draw.

`FirearmController` builds a second, camera-mounted viewmodel under `CameraRig/Camera/AimPivot`.
It reuses the pistol mesh builder at 0.44 scale and positions the rig low-right at
`(0.215, -0.20, -0.46)`; aiming blends it to `(0.0, -0.030, -0.50)` so the iron sights centre on
the camera ray. The procedural pistol has a slide with a crown, rails, rear plate, ejection port,
serrations, sights, a textured frame with grip panels, trigger and guard, and a two-tone steel
finish. A 128px procedural slide texture adds brushed-steel noise, edge wear, cocking serrations,
and a recessed breech panel, so the rear face reads as a slide rather than a flat block. The hand has separate palm, finger, knuckle, and thumb pieces, with a dark short sleeve and
cuff that fall away at the frame edge instead of reading as a bright tube. The world pistol under
`Visual/ArmPivotR/FistR/Gun` is hidden while the viewmodel is active; the third-person body
(`Visual`) is hidden at the same time so the player does not see their own torso. The viewmodel
gets:

- camera fill and rim lights so the pistol reads against dark streets without washing out;
- reduced muzzle-flash scale (0.35) and light energy (0.5), with a cone-and-spike flash rather
  than a glowing ball, so the flash does not blind the view;
- recoil kick, aim-position blend, walk bob, and linear recoil recovery; the barrel yaws toward
  the camera centre as the aim blend rises;
- a muzzle marker that the hitscan, tracer, and flash all share, so the visible barrel is the
  authoritative shot origin.

The viewmodel only becomes active once the camera blend passes 0.65, and deactivates below 0.35.
That hysteresis prevents flicker when the player taps the weapon key. While active, the shot ray
still comes from the camera centre through the crosshair, matching where the reticle points.

## Hitscan

Each shot:

1. Reads the camera ray through the centre of the viewport.
2. Applies the current spread cone with a seeded RNG (`0x5EED`), so tests are repeatable.
3. Casts one `intersect_ray` against world 1, drivable cars 4, traffic 8, pedestrians 16,
   melee targets 32, and police 128, excluding the player body.
4. Uses the first collider. World and vehicle hits spawn an impact spark, tracer, and a positional
   `bullet_impact` cue at the hit point.
5. For a target, classifies a headshot when the hit point is at least `firearm_head_height()`
   above the target origin. The dummy reports 1.55 m, pedestrians report 1.08 m, and officers
   report 1.45 m.
6. Calls `take_firearm_hit(damage, impulse, hit_point)`, falling back to `take_melee_hit` for
   older targets. Damage is 26 body / 52 headshot; impulse is 4.5 / 7.0. A landed hit plays a
   positional `flesh_hit` cue.
7. Emits `shot_fired(hit, headshot)` and, on a hit, `hit_landed(target, damage, point, headshot)`.
   `last_shot_usec` records only the `intersect_ray` query; the acceptance budget is 3 ms
   (measured around 0.55 ms, including the warm query path).
8. `PlayerController` turns `hit_landed` into HUD feedback: a four-tick hitmarker and a short
   `hitmarker` tick, red and longer for a headshot.

Targets return `false` when already defeated or grabbed, so a corpse or held body cannot be
damaged twice by a shot. A wall is a complete shield: the ray stops on the first collider.

## Hit reactions

- **Training dummy:** takes the damage, flashes, and rocks with the heavy stagger. Three body
  shots or two headshots defeat it; the existing 6 s reset restores it.
- **Pedestrian:** a surviving body shot applies damage, drops them into the existing `DOWN` state
  for 0.55 s, then they get up and flee for the normal 4.5 s. A lethal shot uses `DEFEATED`,
  disables collision, and the normal 12 s recovery brings them back.
- **Police officer:** a surviving body shot staggers the officer for 0.25 s, shows its health
  strip, and turns it onto the attacker. Two body shots or one headshot put it down for 25 s; a
  down disables collision and adds 60 district heat.
- **Driver ejected by carjacking:** an ordinary pedestrian, so bullets use the same reaction path.

The melee health strip is reused: shooting shows the target's name and remaining health for 3 s.

## Animation and feedback

- `PunchAnimator` checks `Firearm.is_armed()` before the melee poses. It blends between a
  low-ready two-hand pose, a raised aim pose, and a lowered reload pose. Recoil raises both
  shoulders, with the gun arm moving further, and settles in about 0.17 s.
- `CameraRig.add_recoil()` adds a small independent camera pitch/yaw kick, clamped and decayed
  without changing the player's look pitch, so the reticle settles back onto the sight line.
- The pistol is a procedural greybox mesh. In third person it is parented to
  `Visual/ArmPivotR/FistR`; in first person the camera-mounted copy is used instead. Both barrels
  point along the sight line. The script builds the slide, grip, sight, muzzle marker, emissive
  flash, and a short-range `OmniLight3D`. The slide cycles backward for 0.055 s on every shot.
- Confirmed hits show a four-tick hitmarker around the reticle. Body hits are pale and fade in
  0.2 s; headshots are larger, red, and hold for 0.24 s, with a higher-pitched confirmation tick.
- Firing spawns a thin emissive tracer from the muzzle to the impact point for 0.08 s, four
  tweened impact sparks, and a brass casing that spins out for 0.7 s. All live in the world under
  `gun_fx` and free themselves.
- HUD: an ammo panel shows the weapon name and `magazine / reserve`; it hides with fists. Reload
  replaces the count with `RELOADING`. The reticle tightens cyan while aiming, flashes gold on a
  body hit and red on a headshot.
- Audio: `pistol_shot` (noise crack plus low thump), `pistol_reload` (magazine and slide clicks),
  and `pistol_empty` (dry click) are original synthesized WAVs in `game/assets/audio/`.

## Tuning

| Constant | Value | Meaning |
| --- | --- | --- |
| `MAGAZINE_SIZE` / `STARTING_RESERVE` | 12 / 48 | Starting ammo |
| `FIRE_INTERVAL` | 0.16 s | Minimum time between shots |
| `VIEW_ENTER` / `VIEW_EXIT` | 0.65 / 0.35 | First-person blend thresholds |
| `VIEW_BASE` / `VIEW_AIM` | `(0.215, -0.20, -0.46)` / `(0.0, -0.030, -0.50)` | Viewmodel hip / aim position under the camera |
| `VIEWMODEL_SCALE` | 0.44 | Camera pistol scale |
| `AIM_FOV` | 55° | First-person aim zoom (`CameraRig`) |
| `RELOAD_TIME` | 1.35 s | Magazine swap |
| `BODY_DAMAGE` | 26 | Damage per body shot |
| `HEADSHOT_MULTIPLIER` | 2.0 | Headshot damage multiplier |
| `RANGE` | 120 m | Maximum hitscan distance |
| `HIP_SPREAD` / `AIM_SPREAD` | 0.045 / 0.0025 rad | Accuracy cone |
| `AIM_MOVE_SCALE` / `ARMED_MOVE_SCALE` | 0.45 / 0.92 | Movement while aiming / armed |
| `HIT_MASK` | 189 | World, cars, traffic, pedestrians, targets, police |
| `IMPULSE` / `HEADSHOT_IMPULSE` | 4.5 / 7.0 | Target knockback |
| `DEFAULT_HEAD_HEIGHT` | 1.35 m | Fallback for targets without a height method |

## Target contract extension

A target can opt into firearm-specific reactions by adding:

```gdscript
func take_firearm_hit(damage: float, impulse: Vector3, hit_point: Vector3) -> bool
func firearm_head_height() -> float
```

Both are duck-typed. Targets without them still work: the shooter falls back to
`take_melee_hit` and a 1.35 m head threshold. `TrainingDummy`, `Pedestrian`, and `PoliceOfficer`
implement both.

## Tests

`game/tests/firearm_test.tscn` boots the real main scene and runs 195 checks:

- Bindings: pistol/fists/reload on keyboard and gamepad; attack/block remain on mouse and
  shoulder buttons.
- Initial state: fists equipped, third-person camera, visible body, full magazine/reserve, hidden
  gun and ammo panel, normal speed.
- Equip/aim: visible gun and HUD, melee lockout, first-person blend, camera-mounted viewmodel,
  hidden body, muzzle in front of the camera and down the sight line, aim state, camera facing lock,
  slower movement, tight reticle, 55° aim FOV, raised arm, release.
- Sight alignment: front and two rear lamps sit under the reticle when aiming, and aim scales look
  input for precision without leaking into hip fire.
- Fire/damage: one round per press, faster fire-interval gating with buffered presses, 26 body
  damage, HUD strip, four-tick hitmarker, tracer/impact FX, positional bullet/flesh cues, ejected
  casing, camera recoil, three-shot dummy defeat, shot bloom with a matching reticle bloom, and
  recovery after the burst.
- Headshots: classification, double damage, two-shot defeat, counter.
- Reload: manual, automatic on empty, full-magazine refusal, partial transfer, cancel on switch,
  unarmed refusal, fire lockout, HUD text.
- Pedestrians: body knockdown then flee, lethal headshot, collision removal, defeat counter,
  timed recovery.
- Police: hitscan includes layer 128, officer takes body damage, HUD names the target, two body
  shots put the officer down, downed officer stops blocking, revive restores the target.
- Wall blocking and vehicle lockout.
- Driving: viewmodel swap, forced chase camera, restored third-person distance, and first-person
  return after the 0.34 s exit glide finishes.
- Animation: aim pose, recoil kick and settle, reload pose.
- Switch back to fists: third-person blend, restored body and spring arm, world pistol back in the
  hand, 12-damage melee, then redraw into first person.
- Audio registration: pistol shot/reload/empty, positional bullet and flesh cues, and the
  hitmarker tick, plus a 3 ms shot-query budget.

The smoke suite adds a firearm wiring block: controller/HUD attachment, draw into first person,
viewmodel visibility, hidden body, ammo, melee lockout, aim reticle, one damaging shot, target
strip, reload state, the return to third person with the body restored, and aimed-pistol crowd
panic. Police drops themselves are covered by `police_test.tscn`, and pickup collection by
`firearm_test.tscn`.

## Known limitations

- One pistol; police drops and the plaza ammo counter are the ammo sources. The counter is a
  walk-up prompt, not a shop menu.
- No cover system, suppression, or bullet penetration. Police pistols are the only hostile
  firearm in this pass.
- Tracers are straight debug lines, not ballistics with travel time or drop.
- Ammo is stored in the player save, including magazine and reserve. The owned car's paint and
  condition are stored in the save garage block; ambient vehicle condition is session-only.
  Breakdowns and deeper damage remain E4-8 work.
- Physical-controller aim and trigger feel still need the manual controller pass.
