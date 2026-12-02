# Firearms

**Status:** Implemented (E3-2 first slice; police targets and feedback follow-up 2026-12-02)
**Last updated:** 2026-12-02
**Code:** `game/scripts/combat/firearm_controller.gd`,
`game/scripts/player/punch_animator.gd`, `game/scripts/combat/training_dummy.gd`,
`game/scripts/ai/pedestrian.gd`, `game/scripts/ai/police_officer.gd`
**Acceptance:** `game/tests/firearm_test.tscn` (138 checks) and the firearm block in
`smoke_test.tscn`

## Scope

E3-2 adds the first ranged verb: a semi-automatic pistol with a 12-round magazine, reserve ammo,
hip fire, aim, manual and automatic reload, hitscan damage, body/headshot multipliers, and hit
reactions on every existing melee target. Firearms deliberately reuse the melee target contract
instead of introducing a second health system.

Not in this slice: multiple guns, weapon pickups, ammunition economy, reload cancellation into
another action beyond weapon switching, cover, and save persistence for ammo. Hostile police
gunfire was added with the E3-5 response; other enemy shooters, suppression, and ballistics remain
future work.

## Controls

| Verb | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Draw pistol / equip fists | `2` / `1` | D-pad Right / Left |
| Fire | `LMB` | `RB` / `R1` |
| Aim (hold) | `RMB` | `LB` / `L1` |
| Reload | `R` | D-pad Up |

`block` is contextual: with fists it is the melee guard, and with the pistol drawn it is aim.
Melee attack, grab, and block are disabled while a firearm is drawn, so one button cannot start
two combat actions. Pressing `1` / D-pad Left holsters the pistol and restores melee immediately.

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
  auto-fire, and the 0.22 s fire interval rejects presses that arrive too early.
- Empty magazine: the trigger plays `pistol_empty`, refuses the shot, and starts a reload when
  reserve ammo exists.
- Reload transfers `min(missing, reserve)` after 1.35 s. Switching to fists cancels the timer
  without moving ammo; switching back does not resume it.
- Entering a vehicle cancels aim and reload, and firing/reloading are refused while driving.
- The pistol stays drawn across respawn/teleport but transient aim/reload state is cleared.

## Aim and movement

- Holding aim raises the pistol arm, tightens the crosshair, locks the visual body to the camera
  yaw, and scales movement to 45%. Hip-ready movement is 92%.
- Spread is 0.045 rad at the hip and 0.008 rad while aiming. Shots still travel from the camera
  centre through the crosshair, so cover and target geometry are respected.
- Reload drops the arms to a workspace pose; jumping is refused during the reload.

## Hitscan

Each shot:

1. Reads the camera ray through the centre of the viewport.
2. Applies the current spread cone with a seeded RNG (`0x5EED`), so tests are repeatable.
3. Casts one `intersect_ray` against world 1, drivable cars 4, traffic 8, pedestrians 16,
   melee targets 32, and police 128, excluding the player body.
4. Uses the first collider. World and vehicle hits only spawn an impact spark and tracer.
5. For a target, classifies a headshot when the hit point is at least `firearm_head_height()`
   above the target origin. The dummy reports 1.55 m, pedestrians report 1.08 m, and officers
   report 1.45 m.
6. Calls `take_firearm_hit(damage, impulse, hit_point)`, falling back to `take_melee_hit` for
   older targets. Damage is 26 body / 52 headshot; impulse is 4.5 / 7.0.
7. Emits `shot_fired(hit, headshot)` and, on a hit, `hit_landed(target, damage, point, headshot)`.
   `last_shot_usec` records only the `intersect_ray` query; the acceptance budget is 3 ms
   (measured around 0.55 ms, including the warm query path).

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
- The pistol is a procedural greybox mesh parented to `Visual/ArmPivotR/FistR`. Its barrel points
  along the arm, so the aim pose naturally points the muzzle forward. The script builds the slide,
  grip, sight, muzzle marker, emissive flash, and a short-range `OmniLight3D`. The slide cycles
  backward for 0.055 s on every shot.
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
| `FIRE_INTERVAL` | 0.22 s | Minimum time between shots |
| `RELOAD_TIME` | 1.35 s | Magazine swap |
| `BODY_DAMAGE` | 26 | Damage per body shot |
| `HEADSHOT_MULTIPLIER` | 2.0 | Headshot damage multiplier |
| `RANGE` | 120 m | Maximum hitscan distance |
| `HIP_SPREAD` / `AIM_SPREAD` | 0.045 / 0.008 rad | Accuracy cone |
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

`game/tests/firearm_test.tscn` boots the real main scene and runs 138 checks:

- Bindings: pistol/fists/reload on keyboard and gamepad; attack/block remain on mouse and
  shoulder buttons.
- Initial state: fists equipped, full magazine/reserve, hidden gun and ammo panel, normal speed.
- Equip/aim: visible gun and HUD, melee lockout, aim state, camera facing lock, slower movement,
  tight reticle, raised arm, release.
- Fire/damage: one round per press, fire-interval rejection without ammo loss, 26 body damage,
  HUD strip, tracer/impact FX, ejected casing, camera recoil, three-shot dummy defeat.
- Headshots: classification, double damage, two-shot defeat, counter.
- Reload: manual, automatic on empty, full-magazine refusal, partial transfer, cancel on switch,
  unarmed refusal, fire lockout, HUD text.
- Pedestrians: body knockdown then flee, lethal headshot, collision removal, defeat counter,
  timed recovery.
- Police: hitscan includes layer 128, officer takes body damage, HUD names the target, two body
  shots put the officer down, downed officer stops blocking, revive restores the target.
- Wall blocking and vehicle lockout.
- Animation: aim pose, recoil kick and settle, reload pose.
- Switch back to fists and restore 12-damage melee.
- Audio registration and a 3 ms shot-query budget.

The smoke suite adds 14 wiring checks: controller/HUD attachment, draw, ammo, melee lockout, aim
reticle, one damaging shot, target strip, and reload state.

## Known limitations

- One pistol, no pickups, shops, or ammo economy.
- No cover system, suppression, or bullet penetration. Police pistols are the only hostile
  firearm in this pass.
- Tracers are straight debug lines, not ballistics with travel time or drop.
- Ammo is not stored in the save file yet; reloading the game restores the starting load.
- Physical-controller aim and trigger feel still need the manual controller pass.
