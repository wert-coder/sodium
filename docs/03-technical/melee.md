# Melee Combat

**Status:** Implemented (E3-1 + E3-1a world reactions)
**Last updated:** 2026-11-20
**Code:** `game/scripts/combat/melee_controller.gd`, `game/scripts/player/punch_animator.gd`,
`game/scripts/combat/training_dummy.gd`, `game/scripts/ai/pedestrian.gd`
**Acceptance:** `game/tests/melee_test.tscn` (144 checks) and the melee block in
`smoke_test.tscn`

## Scope

E3-1 adds the first combat verb on foot: a three-hit punch combo, held block, grab, and throw,
plus stamina, hit feedback, and one stationary target. E3-1a extends the same contract to every
pedestrian, gives every swing a visible procedural arm animation, and lets the player carjack
ambient traffic so its driver leaves the car as a hittable walker. Firearms live in their own
controller; cover and formal enemy AI are later steps.

## Controls

| Verb | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Punch / throw | `LMB` | `RB` / `R1` |
| Block (hold) | `RMB` | `LB` / `L1` |
| Grab / drop | `G` | D-pad Down |

Interact stays on `E` / `X` and vehicle stays on `F` / `Y`. The melee test asserts those bindings
are not stolen. Input is action-based, so remapping does not touch combat code.

## State machine

```
IDLE ──attack──▶ WINDUP ──▶ ACTIVE ──▶ RECOVERY ──▶ IDLE
  ▲                              │            │
  │                              │            └─ buffered attack ─▶ WINDUP (next combo hit)
  │                              └─ one strike query per swing
  ├──block held────────────────── BLOCK (stamina drain)
  └──guard break───────────────── STAGGER (0.6 s) ──▶ IDLE
```

- **Wind-up** gives the swing a readable tell. **Active** runs the hit query. **Recovery** cannot
  be cancelled except by buffering the next combo hit.
- Pressing attack during wind-up, active, or recovery sets `_buffered_attack`; it consumes at the
  end of recovery and advances the combo. Pressing attack after the combo window starts a fresh
  combo at hit 1.
- Only one strike query runs per swing. `_hit_targets` records instance IDs so a target cannot be
  hit twice by the same swing, even if it stays in the arc.
- Blocking is a held state, not a toggle. It is cancelled by attacking, grabbing, holding a
  target, staggering, entering a vehicle, or running out of stamina.
- Attack is refused while driving and while staggered. Entering a vehicle calls `cancel_action()`,
  which drops any held target and clears transient state.

## Hand animation

The greybox player has no skeleton. `PunchAnimator` poses two shoulder pivots directly from the
melee state machine every rendered frame:

- `Visual/ArmPivotL` and `Visual/ArmPivotR` sit at shoulder height; `ArmL`/`ArmR` and the fist
  spheres hang from each pivot.
- Wind-up rotates the attacking shoulder back. The active window drives it forward and stretches
  the arm capsule from 1.0 to 1.85× while the fist follows the capsule tip. Recovery blends back
  to guard, and idle adds a small breathing bob.
- Combo hit 1 leads with the right arm, hit 2 with a left hook, and hit 3 with a heavier right
  straight. Block raises both fists, grab/hold reaches forward with both hands, and stagger opens
  the arms.
- `MeleeController.phase_progress()` exposes 0–1 progress through the real wind-up, active, and
  recovery windows, so the fist reaches full extension during the same frames that can land a
  hit. The animation does not run on its own timer.
- While driving, the rig stays relaxed and the player visual is hidden.

## Tuning

| Constant | Value | Meaning |
| --- | --- | --- |
| `MAX_STAMINA` | 100 | Full stamina pool |
| `ATTACK_DAMAGE` | 12 / 12 / 18 | Combo hit damage |
| `ATTACK_COST` | 12 / 12 / 18 | Combo stamina cost |
| `ATTACK_WINDUP` | 0.10 / 0.10 / 0.16 s | Pre-hit delay |
| `ATTACK_ACTIVE` | 0.07 / 0.07 / 0.10 s | Hit window |
| `ATTACK_RECOVERY` | 0.16 / 0.16 / 0.30 s | Post-hit lockout |
| `ATTACK_KNOCKBACK` | 2.2 / 2.2 / 4.5 | Impulse passed to the target |
| `COMBO_WINDOW` | 0.55 s | Time after recovery to chain |
| `ATTACK_RANGE` | 2.0 m | Reach plus target radius |
| `ATTACK_HALF_ANGLE` | 0.96 rad (55°) | Facing cone |
| `VERTICAL_REACH` | 1.8 m | Ignore targets far above/below |
| `BLOCK_DRAIN` | 5/s | Held block drain |
| `BLOCK_HIT_COST` | 18 | Stamina per absorbed hit |
| `BLOCK_DAMAGE_SCALE` | 0.15 | 85% reduction |
| `STAGGER_TIME` | 0.6 s | Guard-break lockout |
| `GRAB_COST` / `GRAB_RANGE` / `GRAB_HALF_ANGLE` | 14 / 2.2 m / 0.62 rad | Grab envelope |
| `THROW_COST` / `THROW_SPEED` / `THROW_LIFT` | 10 / 11 m/s / 3.2 m/s | Throw arc |
| `STAMINA_REGEN_DELAY` / `RATE` | 0.9 s / 32 per s | Recovery when idle |
| `MOVEMENT_*_SCALE` | 0.35 / 0.42 / 0.55 | Attack / block / hold movement |

All values are named constants in `melee_controller.gd`. Change them there; tests assert the
combo arithmetic and phase outcomes rather than duplicating every tuning number.

## Strike query

The controller computes `origin = player position + 1.0 m up` and a flat forward vector from the
camera rig (`-camera_rig.global_basis.z`), falling back to `Vector3.FORWARD`. For each node in
`melee_targets`:

1. Skip invalid nodes, nodes already hit this swing, and nodes without `take_melee_hit`.
2. Add the target's `melee_target_radius()` to the 2.0 m reach.
3. `target_in_arc()` rejects targets outside 1.8 m vertically, outside reach, or outside the
   facing cone. It is a static pure function so tests verify range and facing without a scene.
4. A 1 m-radius-free ray from the player to the target chest checks line of sight against the
   world layer; walls block punches.
5. `take_melee_hit(damage, impulse, hit_point)` returns `false` for defeated or grabbed targets.
6. A successful hit emits `hit_landed`, plays `melee_hit`, spawns a short impact flash, and
   emits `target_health_changed` for the HUD.
7. `last_strike_usec` records the whole query. The test budget is 2 ms; measured runs are
   **0.02–0.15 ms** for the query on the development machine.

The arc is camera-relative, not movement-relative. If the player is moving away while looking at
a target, the punch still faces the camera direction; the visual yaw snaps toward the camera when
an action starts.

## Blocking and guard break

`try_block_hit(source_position)` is the damage entry point used by tests and any future attacker.
It returns `false` (full damage) when the player is not blocking, the source is behind the player
(horizontal dot product `< 0.15`), or stamina is already zero. A valid block spends 18 stamina and
returns `true`; the caller scales damage by `BLOCK_DAMAGE_SCALE` (15% through). If the block spends
the last point of stamina, the guard breaks: blocking ends, the full hit goes through, and the
player enters a 0.6 s stagger.

Blocking drains 5 stamina/s while held and faces the player toward the camera. It does not stop
movement, but movement runs at 42% speed.

## Grab, hold, and throw

- Grab requires an idle state, a target with `is_grabbable() == true`, a target centre within
  2.2 m, inside a 0.62 rad half-angle, and line of sight. It costs 14 stamina.
- `begin_grab(holder)` clears the target's collision layer and mask and sets `velocity = zero`.
  The controller places it 1.15 m in front at 0.3 m above the player origin every physics tick.
- Attacking while holding calls `throw_held()`: 10 stamina, velocity = forward × 11 m/s plus 3.2
  m/s upward. The target restores its collision and becomes `_thrown`.
- The dummy applies 8 impact damage on its first floor contact after a throw, then friction stops
  the slide. A throw that never leaves the ground (drop) does not deal impact damage.
- Grabbing again drops the target with zero velocity. The dummy returns to its home mark after
  defeat, not after a normal throw.

## Target contract

Targets are duck-typed, not subclasses. A node in `melee_targets` can be hit when it implements:

```gdscript
func take_melee_hit(damage: float, impulse: Vector3, hit_point: Vector3) -> bool
func melee_health() -> float
func melee_max_health() -> float
func melee_display_name() -> String
func melee_target_radius() -> float
func is_grabbable() -> bool
func begin_grab(holder: Node3D) -> void
func release_from_grab(velocity: Vector3) -> void
```

`TrainingDummy` is the reference implementation:

- 60 health, 0.38 m target radius, `Training Dummy` display name.
- Hit flash decays over 0.35 s; heavy hits (≥ 18) use a longer stagger than light hits.
- Weighted base: hits move it only 12% of the impulse, so a combo stays in range.
- Defeat clears collision, tips the visual over, shows a toast, and resets after 6 s at its home
  position and facing with full health.
- Collision layer 32 (melee targets), mask 1 (world). The player masks 45 (world 1 + cars 4 +
  traffic 8 + targets 32).

`Pedestrian` is the second implementation, and every spawned walker joins `melee_targets`:

- 30 health, 0.35 m target radius, `Civilian` display name.
- Light hits flash and push the walker into a 4.5 s flee; the player can grab, carry, drop, or
  throw them. Landing after a throw costs 8 health.
- Zero health knocks the walker down, disables collision, tips the visual over, and respawns at
  the nearest sidewalk node after 12 s at full health.
- A driver ejected from a carjacked traffic car is an ordinary `Pedestrian` with the same
  contract, spawned at the driver door already fleeing.

Pedestrians stay on collision layer 16 so they never block the player or a car. Melee is resolved
by group membership and distance/arc, not by the player's collision mask.

## Feedback

| Event | HUD | Audio |
| --- | --- | --- |
| Swing starts | — | `melee_swing` (pitch rises per combo hit) |
| Hit lands | Crosshair flashes gold; target strip shows name and health for 3 s | `melee_hit` |
| Hit blocked | Stamina bar drops; stays gold unless broken | `melee_block` |
| Guard breaks | Stamina bar flashes red; "Guard broken" toast | `melee_block` |
| Grab | — | `melee_grab` |
| Throw | — | `melee_swing` at lower pitch |
| Refused | Stamina flash for stamina; "Out of stamina" / "Nothing to grab" toast | — |

All melee sounds are original synthesized WAVs produced by `tools/generate_audio.py`; no
third-party samples are used. See [audio.md](audio.md).

## Tests

`game/tests/melee_test.tscn` boots the real main scene, finds the player, dummy, HUD, animator,
and input autoload, and runs 144 checks:

- Bindings: mouse, keyboard, and controller; interact/vehicle are not stolen.
- Arc: ahead/in range accepted; beyond range, behind, and outside the cone rejected.
- One hit per swing; 12/12/18 combo arithmetic; buffered chaining; whiffs out of range and facing
  away.
- Block: entered state, movement slow, 85% reduction, back hits unblocked, guard break at zero
  stamina, automatic stagger recovery.
- Grab/hold/throw: hold follows the player, lift, throw state, landing damage, drop, second grab.
- Dummy: defeat, zero health, one defeat count, collision removed, dead target ignores hits, reset
  restores health and position.
- Animation: wind-up pulls the punching fist back, the active window extends it, recovery returns
  to rest, the second combo hit leads with the other arm, and block raises both fists.
- Pedestrians: every walker joins the group and implements the contract; punch damage, HUD name,
  flee reaction, grab/drop, knockout, and timed recovery are covered.
- Carjacking: a traffic car enters, ejects a driver, leaves the traffic group, disables its
  sensor, accelerates under player input, stays drivable after exit, and the ejected driver can
  be punched.
- Robustness: attack spam returns to idle, pause mid-swing freezes then completes, driving cannot
  attack, all four sounds register, and the strike query stays under 2 ms.

The smoke suite adds 21 integration checks (controller attached, stamina bar, input actions,
training dummy in the group, one damaging punch, HUD target strip, stamina spend, clean reset,
pedestrian target contract, and a traffic carjack/ejection/re-entry pass), for **387 total smoke
checks**.

Run:

```bash
~/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/melee_test.tscn
```

CI runs the same command after the smoke suite.

## Known limitations

- Pedestrians flee and recover but have no attacks, blocking, or group reactions yet.
- The arc is camera-relative; there is no lock-on or soft targeting.
- Block is binary and front-facing; there are no perfect parries, directional guards, or stamina
  break windows beyond the guard break.
- Throws use simple velocity plus floor contact, not ragdolls or collision damage to other actors.
- Combat audio is synthesized placeholder quality, not final sound design.
- Manual gamepad feel is still covered by the pending physical controller pass (CT1–CT12).
