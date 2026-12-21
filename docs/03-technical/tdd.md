# Technical Design Document — Sodium

**Status:** Active
**Version:** 0.1
**Engine:** Godot 4.7.2 (standard, GDScript)
**Last updated:** 2026-12-21

This document describes how the game is built. Gameplay intent lives in the
[GDD](../02-game-design/gdd.md). Decisions with long-term consequences are recorded as
[ADRs](../06-adr/).

---

## 1. Technical goals

1. **Playable at every commit.** `main` always launches and can complete the slice mission.
2. **Small, understandable systems.** A new contributor can read any script in under ten minutes.
3. **Data over hard-coding.** Tuning values are exported or defined as named constants.
4. **Deterministic world generation.** The same seed produces the same city.
5. **Save safety.** A save never loses the player's progress silently.
6. **60 FPS at 1080p** on the development machine, with headroom for production content.
7. **Redistributable.** Code MIT, original assets CC BY 4.0, no unlicensed dependencies.

## 2. Constraints

- Single-player offline game. No server, accounts, or telemetry.
- Desktop-first: macOS (development), Windows and Linux (export targets).
- No native extensions in the slice; pure GDScript and engine primitives.
- No art dependencies: the slice generates all geometry and materials at runtime.
- Repository size stays small; binary assets enter only with a recorded license.

## 3. Engine decision

Godot 4.7.2 was chosen for:

- Zero licensing cost and an MIT-licensed runtime.
- Fast iteration (open project → press F5, no compile step for GDScript).
- Built-in 3D renderer, physics, navigation, audio, and UI.
- First-class scene composition, which maps well to a modular city.
- Reliable desktop export from macOS.
- A large, current documentation base and an active community.

Alternatives and trade-offs: [ADR-0001](../06-adr/0001-use-godot-4.md).

## 4. Technology stack

| Layer | Technology | Notes |
| --- | --- | --- |
| Engine | Godot 4.7.2 | Standard build (not .NET) |
| Language | GDScript 2.0 | Static typing used for public APIs |
| Renderer | Forward+ | Glow, fog, shadows; Metal on macOS |
| Physics | Godot Physics 3D | CharacterBody3D controllers |
| UI | Godot Control nodes | Built in code for the slice |
| Persistence | JSON via `FileAccess` | Versioned schema |
| Version control | Git + GitHub | Trunk-based, CI on every push |
| CI | GitHub Actions | Headless import and acceptance tests |
| Art (future) | Blender → glTF | Source files outside the Godot project |
| Audio (future) | Ogg Vorbis / WAV | Licensed or original only |

## 5. Repository layout

```
game/
├── project.godot
├── icon.svg
├── scenes/
│   ├── title.tscn             # Entry scene; title menu, Continue, and shared Settings modal
│   ├── main.tscn              # Gameplay scene; builds world and wires systems
│   ├── player/player.tscn     # CharacterBody3D + camera rig + visual
│   └── vehicles/car.tscn      # Drivable raycast-chassis sedan
├── data/missions/            # JSON definitions and the thirty-contract catalog
├── data/story/               # Data-driven story act definitions (act1.json, act2.json)
├── scripts/
│   ├── autoload/
│   │   ├── input_setup.gd     # Keyboard + gamepad action registration
│   │   ├── input_glyphs.gd    # Active-device tracking and prompt glyphs
│   │   ├── game_state.gd      # Money, signals, session state
│   │   ├── save_manager.gd    # Slots, atomic writes, migration, autosave
│   │   ├── audio_manager.gd   # Buses, mute, audio settings
│   │   ├── camera_settings.gd # Sensitivity, invert Y, FOV
│   │   ├── accessibility_settings.gd # Subtitle scale/background, colour-blind cues, reduced motion
│   │   ├── sfx.gd             # Pooled sounds and engine loop
│   │   └── radio.gd           # Car stereo, two-station registry, per-station playlists and resume
│   ├── player/
│   │   ├── player.gd          # Movement, vehicle enter/exit
│   │   └── camera_rig.gd      # Mouse orbit + spring arm
│   ├── vehicles/
│   │   ├── vehicle_class.gd   # Class registry, handling scales, prices, theft bonuses, save ids
│   │   ├── vehicle_body.gd    # Procedural coupe/muscle/van/bike kits, rider, fork, class layouts
│   │   ├── vehicle.gd         # Driven chassis loop, condition, crash damage, stall/smoke, repair
│   │   ├── car.gd             # Parked paint, driven rig, suspension rays, body motion
│   │   ├── engine_smoke.gd    # Lazy bonnet plume for a damaged engine
│   │   ├── skid_fx.gd         # World-space tyre marks and billboard smoke
│   │   └── vehicle_garage.gd  # Owned-car state, class, wreck recovery, spawn, and save data
│   ├── combat/
│   │   ├── melee_controller.gd   # Combo/block/grab/throw state
│   │   ├── firearm_controller.gd # Pistol aim/fire/reload and hitscan
│   │   ├── training_dummy.gd     # Melee/firearm target with reset
│   │   ├── cover_query.gd        # Cover sampling and sight-line classification
│   │   ├── cover_agent.gd        # Seek/cover/pinned/return state machine
│   │   ├── cover_barrier.gd      # Low/high concrete cover prop
│   │   └── cover_drill.gd        # Safehouse training bay
│   ├── core/
│   │   ├── death_penalty.gd   # Medical bill, knockout overlay, respawn autosave
│   │   ├── arrest_penalty.gd  # Arrest fine, BUSTED overlay, safehouse return, autosave
│   │   ├── drivetrain.gd      # Pure torque curve, five-speed automatic, reverse
│   │   ├── vehicle_damage.gd  # Pure directional zone mapping and damage curve
│   │   ├── vehicle_impact.gd  # Pure car-to-car closing speed, push, stun, and spin
│   │   └── vehicle_dynamics.gd # Pure bicycle tyre model, load transfer, handbrake
│   ├── world/
│   │   ├── main.gd            # Composition root
│   │   ├── city_generator.gd  # Block specs, global roads/props, ambient spawns
│   │   ├── city_cell_plan.gd  # Pure, thread-safe cell data
│   │   ├── city_cell.gd       # Builds one cell's static geometry
│   │   ├── city_streamer.gd   # Async planning, hysteresis, load/unload
│   │   ├── world_clock.gd     # Time, sky, weather, practicals, thunder
│   │   ├── ambient_director.gd # City beds and scheduled street events
│   │   ├── safehouse.gd       # Entry trigger and autosave request
│   │   ├── contact_book.gd    # Rosa/Kade trust, tier math, saved relationships
│   │   └── service_point.gd   # Walk-up ammo, repair, and used-car services
│   ├── ai/
│   │   ├── traffic_car.gd     # Ambient lane-graph traffic
│   │   ├── sidewalk_graph.gd  # Deterministic sidewalk and crossing graph
│   │   └── pedestrian.gd      # Graph-navigating sidewalk walkers
│   ├── missions/
│   │   ├── mission_definition.gd # JSON schema and validation
│   │   ├── mission_catalog.gd    # Ordered contracts, unlocks, completion state
│   │   └── mission_manager.gd    # Data-driven objective runner
│   ├── story/
│   │   └── story_director.gd     # Multi-act schema/progress, narrations, VO hooks, per-act rewards, save block
│   └── ui/
│       ├── title_screen.gd    # Entry menu, Continue state, shared Settings modal, procedural skyline
│       ├── settings_panel.gd  # Shared live audio/camera/accessibility panel for title and pause
│       ├── guided_start.gd    # One-time non-blocking New Game coach (Move/Look/Sprint/Pickup/Vehicle)
│       ├── prompt_manager.gd  # Pure priority arbitration for one HUD text channel
│       ├── hud.gd             # HUD composition facade and public field contract
│       ├── hud_*.gd           # Status, clock, objective, interaction, vitals, vehicle, combat, feed, damage, death widgets
│       ├── ui_style.gd        # Shared 9-slice panel skins, menu buttons, sliders, and vector glyphs
│       ├── segmented_bar.gd   # Notched health/heat/target bar
│       ├── city_map.gd        # Shared map geometry and icon drawing
│       ├── minimap.gd         # 10 Hz north-up minimap
│       ├── map_screen.gd      # Full map with pan/zoom
│       ├── shop_menu.gd       # Paused walk-up shop panel and ammo count
│       ├── job_log.gd         # Contract desk, contacts tab, and notification log
│       ├── phone.gd            # Contracts, jobs, story, contacts, messages, and map device
│       └── pause_menu.gd      # Pause overlay: session rail, shared SettingsPanel, save slots, controls
├── tests/
│   ├── smoke_test.gd          # Headless integration checks
│   ├── title_test.gd          # Title entry, newest-save Continue, startup guard, shared settings
│   ├── guided_start_test.gd   # New Game handoff, five coach steps, skip, profile persistence
│   ├── prompt_manager_test.gd # Prompt tiers, ties, clearing, freed owners, HUD, failure priority
│   ├── hud_test.gd            # Widget composition, facade fields, HUD rendering and timers
│   ├── death_test.gd          # Death, respawn, and medical-bill acceptance
│   ├── cover_test.gd          # Cover query, agent, and drill acceptance
│   ├── economy_test.gd        # Shops, repairs, rest, car purchase, persistence
│   ├── radio_test.gd          # Two-station radio acceptance
│   ├── story_test.gd          # Two-act story acceptance
│   ├── vehicle_class_test.gd  # Five vehicle classes, bodies, rigs, garage, lot, traffic, payouts
│   ├── streaming_test.gd      # 60 s cell-boundary acceptance sweep
│   └── traffic_soak.gd        # Traffic and pedestrian soak
├── tools/screenshot_tool.gd   # Dev-only PNG capture autoload
├── tools/demo_tool.gd         # Dev-only scripted demo capture autoload
├── tools/perf_probe.gd        # Dev-only frame-time probe autoload
└── assets/audio/              # Original generated WAV prototypes
```

## 6. Runtime architecture

```mermaid
flowchart TD
    Title[title.tscn / title_screen.gd] -->|New Game / Continue| Main[main.tscn / main.gd]
    Title --> SaveChoice[SaveManager.latest_slot + startup intent]
    Title --> Settings[SettingsPanel]
    Settings --> AudioSettings[AudioManager / CameraSettings]
    Settings --> AccessSettings[AccessibilitySettings]
    Main --> Env[WorldEnvironment + Sun]
    Main --> City[CityGenerator]
    Main --> Player[Player]
    Main --> Mission[MissionManager]
    Main --> Police[PoliceDirector]
    Main --> HUD[HUD CanvasLayer]

    Mission --> Definition[MissionDefinition JSON]

    City --> Buildings[Ground + lane paint + global actors]
    City --> Streamer[CityStreamer]
    Streamer --> Cells[CityCell × 4 static cells]
    City --> Cars[Drivable cars]
    City --> Traffic[Traffic cars]
    City --> Peds[Pedestrians]

    Police --> Officers[PoliceOfficer × 6]
    Player --> Police

    Player --> Camera[CameraRig]
    Player --> Car[Current vehicle]

    Mission --> Player
    Mission --> HUD
    Mission --> Markers[Pickup / delivery markers]

    HUD --> GameState[(GameState autoload)]
    SaveManager[(SaveManager autoload)] --> Player
    SaveManager --> Mission
    SaveManager --> GameState
```

### Composition root

`main.gd` is the only place that knows about every system. It:

1. Builds the environment (sky, fog, sun).
2. Instantiates `CityGenerator`, which precomputes the static world and ambient actors.
3. Instantiates the player at a fixed spawn.
4. Starts cell streaming around the player; the initial load ring (six cells at spawn) loads synchronously.
5. Instantiates the HUD.
6. Instantiates `PoliceDirector`, spawns the patrols, and wires crime signals, the safehouse clear,
   and the HUD heat readout.
7. Instantiates `MissionManager` and calls `setup(player, hud)`.
8. Adds the one-time `GuidedStart` layer, hands it the player and mission, and consumes the
   title's New Game handoff after wiring (Continue loads the save instead).
9. Connects global signals.

No other script may reach across the tree to find a sibling. Dependencies are passed explicitly
or discovered through groups at well-defined points.

## 7. Scenes

### 7.1 `title.tscn` and `main.tscn`

- `title.tscn` is the project entry scene (`application/run/main_scene`). Root: a full-rect
  `Control` with `TitleScreen`. It draws its night-skyline backdrop in `_draw()` (no image
  assets), builds the menu in code, and lists New Game, Continue, Settings, and Quit. Continue
  reflects `SaveManager.latest_slot()` and only enables when a readable save exists; choosing it
  records a startup intent and changes to `main.tscn`. Settings opens a modal containing the
  shared `SettingsPanel`; opening removes the title buttons from keyboard focus and closing
  restores focus to Settings. The title scene has no gameplay nodes.
- `main.tscn` is the gameplay scene. Root: `Node3D` with `main.gd`.
- Children are created at runtime to keep the scene files small and reviewable.
- `main.gd` owns the gameplay lifetime; changing away from it unloads the city and systems. On
  entry with a pending title Continue intent, it finishes wiring, consumes the intent, clears
  fresh-start notifications, and calls `SaveManager.load_game(slot)`.
- Capture, demo, and perf tools explicitly switch to `main.tscn` when they launch through the
  title (see their `--screenshot`, `--demo`, and `--perf` flags); `--screenshot=title` captures
  the entry scene instead.

### 7.2 `player.tscn`

```
Player (CharacterBody3D, player.gd)
├── Collision (CollisionShape3D, capsule 0.4 × 1.8)
├── Visual (Node3D)
│   ├── Body (capsule)
│   ├── Head (sphere) + Face (small box)
│   ├── Legs and shoes
│   └── Arms
├── Melee (Node, melee_controller.gd)
├── Firearm (Node, firearm_controller.gd)
├── PunchAnimator (Node, punch_animator.gd)
└── CameraRig (Node3D, camera_rig.gd)
    └── SpringArm3D
        └── Camera3D (current)
```

- The body never rotates; the `Visual` rotates toward movement. This keeps the camera stable.
- On foot: collision layer 2, mask 1 + 4 + 8 (world, drivable cars, traffic).
- In a vehicle: layer and mask set to 0, visual hidden, position follows the car.

### 7.3 Driven sedan

```
Car (CharacterBody3D, car.gd)
├── Collision (BoxShape3D 1.8 × 1.2 × 4.2)
├── Visual
│   ├── ParkedSedan (CC0 LOD2 GLB while parked)
│   └── DrivenRig (built on first entry)
│       ├── steer_FL / steer_FR (front wheel pivots)
│       │   └── wheel_FL / wheel_FR (spin meshes)
│       ├── wheel_RL / wheel_RR (rear wheel pivots)
│       └── BodyPivot
│           └── DrivenSedan (CC0 LOD1 body)
└── SuspensionFL / FR / RL / RR (RayCast3D, world layer)
```

- Layer 4 (drivable cars), mask 1 + 2 + 4 + 8 (world, player, other drivable cars, traffic).
- The driver is tracked by the player script; the car never reparents the player.
- The collision body stays a `CharacterBody3D` so ambient traffic and parked cars share one
  cheap, stable mover. The driven car layers a raycast chassis on top: four downward rays find
  the road under the wheel pivots, the body pivot takes average heave plus terrain and
  weight-transfer tilt, and the collision shape never moves with the cosmetic body.
- `Drivetrain` is pure: torque curve, five-speed automatic, downshift/upshift hysteresis, engine
  braking, and reverse engagement. `VehicleDynamics` is pure: a bicycle model with front/rear
  slip angles, load-sensitive lateral force, a friction circle, longitudinal weight transfer,
  speed-sensitive steering, wet grip, and a rear-only handbrake. Both are driven at 60 Hz from
  `Vehicle._drive()`, which converts the resulting forward/lateral speeds into a
  collision-checked velocity.

## 8. Systems

### 8.1 Input

`InputSetup` registers actions at startup with physical keycodes plus gamepad buttons and axes:

- `move_forward`, `move_back`, `move_left`, `move_right` — `WASD`/arrows + left stick
- `look_left`, `look_right`, `look_up`, `look_down` — right stick only (mouse look is event-driven)
- `sprint`, `jump`, `interact`, `enter_vehicle`, `retry_mission`, `cancel`
- `attack`, `block` — left/right mouse buttons + `RB`/`LB` (`R1`/`L1`)
- `grab` — `G` + D-pad Down
- `accelerate`, `brake_reverse` — driving only, `W`/`S` + analogue triggers
- `handbrake` — driving only, `Space` + `LB` (`L1`), drops rear grip for a readable slide
- `toggle_map`, `release_mouse`, `cancel`
- `map_zoom_in`, `map_zoom_out` — map only, `+`/`-` + triggers
- `save_game`, `load_game`, `toggle_traffic_debug` — keyboard only

Deadzones are registered per action: 0.20 for movement, 0.25 for the camera stick, and 0.15 for
triggers. `InputGlyphs` tracks the last device used (any key/mouse press versus any gamepad button
or stick deflection) and owns the keyboard/Xbox/PlayStation strings. UI and mission text call
`InputGlyphs.format()`, which resolves tokens such as `{interact}`; the HUD keeps the raw text so a
device change re-renders the visible objective and prompt.

Gameplay reads actions only. See [controls.md](../02-game-design/controls.md).

### 8.2 Player controller

- Camera-relative movement using `Input.get_vector`.
- Ground acceleration and deceleration with `move_toward`.
- Gravity from project settings; jump impulse; floor snap 0.5 m.
- Visual yaw uses `lerp_angle` toward movement direction.
- `enter_vehicle` checks the nearest node in group `cars` within 4.5 m.
- While driving, the player body is collisionless and follows the car; camera yaw follows car yaw.
- Exiting places the player 2.2 m to the car's left, restores collision, and zeroes velocity.
- A `test_move` step assist lifts the body up to 0.35 m when forward motion is blocked at foot
  height but clear at knee height. Walls still block; curbs and low steps are walkable.
- `hit_by_vehicle()` locks input for 0.5 s, sets the launch velocity, and subtracts health with a
  0.55 s cooldown. `take_melee_hit()` and traffic damage can reach zero health.
- Zero health starts a 2.2 s death hold: `dead` disables input, combat, damage, and collision, the
  mission fails via the `died` signal, and `DeathPenalty` fades in a knockout overlay. `respawn()`
  wakes the player at `RESPAWN_POSITION` on the safehouse sidewalk with full health, a 2 s grace
  period, and a `respawned` signal. `DeathPenalty` charges a medical bill of 10% of cash on hand
  capped at $500, hides the overlay, toasts the amount, and autosaves. `arrest()` is the non-lethal
  counterpart: it leaves any seat or vehicle, cancels a ride transition, returns the player to the
  same safehouse sidewalk with health and inventory intact, cancels melee/firearm actions, grants
  the 2 s grace, refreshes the HUD, and emits `arrested`; the mission runner and side jobs listen
  to that signal. `get_save_data()` stores the safehouse respawn and full health while the hold is
  active.

### 8.3 Camera

- `CameraRig` yaw from mouse X, pitch from mouse Y, clamped to [−1.2, 0.4] rad.
- Right-stick look applies 2.8 rad/s yaw and 2.0 rad/s pitch at 100% sensitivity; the pause
  slider scales both stick and mouse look, and invert Y applies to both.
- `SpringArm3D` length 5 m on foot, 7 m driving; sphere shape radius 0.25 m.
- Collision mask 1 (world only), margin 0.2 m, so buildings pull the camera in.
- Mouse capture is enabled on start; `Esc` releases; clicking recaptures. Gamepad look works with
  the cursor released, so the camera never depends on mouse state.

### 8.4 City generation

- Deterministic `RandomNumberGenerator` seeded with `20261114`. All random decisions (buildings,
  neon, ambient spawns) happen once during `generate()`, before any cell can be requested, so load
  order cannot change the city.
- 31 × 31 blocks within a 1.66 km × 1.66 km footprint, tiling exactly from −830 m to +830 m.
  Block centres and widths come from per-axis authored tables (34–47 m blocks, 9.5–21.5 m roads,
  core roads 14 m), so the plan is irregular while the 31 × 31 indexing API stays fixed. Block
  (15, 15) is anchored at the origin so the original slice coordinates do not move.
- Static block content is split into 196 128 m × 128 m cells (14 × 14) around the origin.
  `CityGenerator` stores immutable block specs; `plan_cell()` clips sidewalks and curbs with
  `Rect2.intersection` and assigns buildings, streetlights, and neon by centre position. Planning
  is pure and runs on `WorkerThreadPool` threads.
- `CityStreamer` loads a cell when its AABB is within 120 m of the player and unloads it beyond
  160 m, giving 40 m of hysteresis. The 96 m visibility threshold is covered by the 24 m load
  lead. At most one cell is attached per frame, and only while the 7 ms p95 streaming budget has
  room.
  A cell is fully built while detached, then added, so partial cells are never visible.
- The initial resident set (six cells at spawn) loads synchronously before the first frame.
- One ground body (3,000 × 3,000 m) whose visual top matches its collision surface at y = 0.
- One sidewalk slab per block (the block's own width and depth, 0.12 m above the road) with
  matching static collision and a raised curb ring. Slabs and curbs that cross a cell boundary are
  clipped to each cell.
- 1–8 tiered buildings per block, 8–150 m tall, massed by district typology (towers, commercial
  perimeter courts, rowhouse terraces, industrial sheds), with matching static collision, window
  grids, ground-floor storefronts, rooftop props, and optional neon.
- Neon facade strips on downtown/commercial blocks (emissive material), batched by colour.
  Lowline adds a continuous neon band above its shopfronts and projecting blade lightboxes.
- `DISTRICT_STREET_STYLE` owns the per-district awning and sign palettes, their odds, and the neon
  colours. Bay dressing reads the building's district, and the band and blade gates hash the
  footprint, so changing the look never consumes an extra block RNG draw.
- Double-yellow centre lines, white edge lines, and zebra crosswalks as MultiMesh paint.
  Centre and edge paint stops at every intersection; crosswalks occupy the gap. Lane paint is
  global and never streamed.
- Streetlights as lightweight MeshInstance3D nodes plus a small OmniLight3D, owned by their cell.
- Spawns eight drivable cars, 48 traffic cars, and a 160-walker pedestrian pool. Pedestrians start
  on sidewalk-graph corner nodes; twenty-four start on the centre block and its four neighbours so
  the opening view and safehouse have visible walkers, 45% of the remainder spawn within nine
  blocks of the centre, and the rest fill the citywide grid. Cars, traffic, pedestrians, signals,
  the sidewalk graph, mission markers, and the ground stay outside cells and therefore survive
  unload/reload.

Buildings, ground, and sidewalks share collision layer 1. All generated meshes use shared materials
to keep material count low.

### 8.5 Vehicles

- The driven car keeps a `CharacterBody3D` collision body and now runs a raycast-style chassis.
  `Vehicle._drive()` samples throttle, brake, steering, and handbrake, advances a pure
  `Drivetrain` and `VehicleDynamics` at the physics rate, rotates the body, converts forward and
  lateral speed into a collision-checked velocity, calls `move_and_slide()`, and feeds the
  corrected velocity back into the model. Ambient traffic keeps its cheap lane-following AI and a
  stolen car runs the same loop as a parked one.
- Throttle/brake read `accelerate`/`brake_reverse` (`W`/`S` or right/left trigger); steering
  reads `move_left`/`move_right` (`A`/`D` or left-stick X), and the handbrake reads
  `handbrake` (`Space` or `LB`/`L1`), so triggers stay analogue.
- `Drivetrain` owns a torque curve with idle, peak, and redline, five forward ratios
  `[3.45, 2.08, 1.42, 1.05, 0.82]`, a 3.73 final drive, 0.334 m wheels, upshift at 4700 rpm,
  downshift at 1650 rpm, a 0.26 s shift, engine braking, and a reverse gate that engages after
  the brake is held at rest and caps at 7 m/s.
- `VehicleDynamics` owns a bicycle model with front/rear slip angles, load-sensitive lateral
  force, a friction circle, longitudinal weight transfer, 1350 kg mass, 2.83 m wheelbase, 1.30 m
  CG to front, 0.50 m CG height, dry/wet `mu` 1.10/0.74, handbrake rear grip 0.55, and steering
  lock that tightens from 0.56 rad at rest to 0.12 rad at speed. Each axle's velocity is
  projected into its steered wheel frame before the slip angle is taken, so reverse steering
  swings the nose the correct way instead of double-flipping the yaw moment. A handbrake force
  plus reduced rear lateral grip rotates the tail; yaw, forward speed, and lateral speed are
  clamped so a slide stays readable instead of snapping.
- Forward is `-global_transform.basis.z`; steering rotates the body around Y. Gravity is applied
  for ground contact. Top speed remains 22 m/s (19.8 m/s in full rain).
- `car.gd` builds its `DrivenRig` on first entry: four wheel pivots, four downward `RayCast3D`
  suspension probes, and a `BodyPivot` under the cosmetic body. Wheels follow the contact height
  and spin/steer; the body takes average heave plus terrain and weight-transfer pitch/roll. The
  collision shape never moves with the cosmetic body.
- `Vehicle.condition` starts at 100 and is reduced when a car hits another car or static
  world geometry (walls, buildings, and curbs). Collision checks gate on the velocity carried into
  the move, because `move_and_slide()` clips the body speed to near zero on the impact frame.
  Static hits scale with closing speed. Car-to-car hits compare both bodies' pre-move velocity
  along the contact normal, so two cars travelling together do not damage each other and a head-on
  arrives with the sum of both speeds. Both paths use 1.2 damage per m/s, clamp to 4–28 per hit,
  and share a 0.7 s crash cooldown. Floor and driveway-ramp contacts are ignored, and only
  `StaticBody3D` counts as a world hit, so the player and pedestrians never apply car damage.
- E4-9 resolves one car-to-car contact through `VehicleImpact` and both bodies. The helper keeps
  the pure numbers: a 5 m/s gate, closing-speed damage cap, 7 m/s separation push, 0.30–1.05 s
  stun, 2.2 rad/s spin cap, and heavier-hit speed retention. The first body to reach
  `_check_vehicle_crash()` sets the shared cooldown, damages the panel at the contact point on
  both cars, pushes each away from the other, and adds the corner yaw kick. Three short-lived
  emissive sparks mark the point. A player-involved shunt uses the non-positional crash mix and
  shakes the chase camera through the existing `impact_registered` signal; an ambient shunt uses
  positional voices. A hit player car loses throttle for the stun window while steering and brakes
  stay live. A hit traffic car releases its reservation and detour, coasts through the slide, then
  resumes AI routing; a driverless parked car takes the same `_coast_crash()` path when shoved.
  Recycled traffic repairs before returning to the near ring, so ambient damage stays session-only.
- E4-8 turns condition into performance. `VehicleDamage.engine_power()` stays at 1.0 down to 62%
  and then fades toward 0.55; `top_speed_scale()` fades below 70% toward 0.70, and
  `brake_scale()` below 55% toward 0.70. The power and brake scales are passed into
  `VehicleDynamics.step()` as `power_scale` and `brake_scale`, and the top-speed scale multiplies
  the ceiling before it is passed as `top_speed`, so the pure handling model remains the only place
  engine output becomes tyre forces. Uneven left/right totals feed `steer_pull()`, clamped to
  ±0.16, and add to the steering input toward the bent side. The floors keep a wrecked-looking car
  able to limp to the bay.
- `Vehicle` owns the stall state. A hit of at least 8 damage at 26% or lower and off cooldown cuts
  the engine, zeroes throttle for 2.4 s, silences the engine loop, and plays `engine_stall`; the
  restart is automatic and plays `engine_restart`. Steering, brakes, and all tyre beds keep
  working, so the car coasts and the player is never asked to press a restart key. The restart
  timer only advances while the car is driven, so leaving a stalled car freezes the silence and
  re-entering resumes it.
- `VehicleDamage.smoke_level()` is 0 at 46% and above, ramps through the 46–22% band, and reaches
  1.0 at zero. A hit of 10 or more puffs the bonnet even before the continuous band. `Vehicle`
  builds one `EngineSmoke` node lazily on the first such hit; the node is duplicated and buffered
  only by that car, so the 31 parked cars in the opening scene pay nothing. Exiting, repair, and
  destruction clear the plume. `Car` still owns the tyre-smoke node; the two pools are separate.
- `Vehicle.engine_state_changed` drives the HUD state and one stall notice. The body strip appends
  `STEAMING` once smoke begins, `SMOKING` at the heavy band, or `STALLED` while the engine is
  cut, after the worst panel name.
- `Vehicle.explode()` clears any stall and plume. Repairs reset condition, all four zones, power,
  and smoke. `VehicleGarage` stores the saved condition and all four panels, restores them before
  the car is first driven, and lets `Car._on_damage_restored()` rebuild one dent per damaged zone
  from a representative panel point. A destroyed owned car sets `wrecked`, removes it from the
  lot spawn path, and can be reported on foot at the garage for the $150 recovery; the shell is
  freed and a clean car respawns at the lot.
- `VehicleDamage` maps an impact point in car-local space to `front`, `rear`, `left`, or `right`
  using body half extents of 2.35 m by 0.98 m. `Vehicle.apply_impact_damage()` classifies the hit,
  applies the shared damage curve to that zone, emits `impact_registered`, and hands the local
  point to `Car`, which keeps one flattened, paint-tinted dent patch per zone. Front damage also
  dims the headlight emission. Zones accumulate independently to 100 and garage repair clears the
  patches, zones, and lamp energy.
- `Car` owns a `SkidFx` node. Above the skid threshold it lays a 192-instance ring of thin
  world-space tyre marks, one per rear contact, oriented along that wheel's travel so a slide
  draws two curved trails rather than a ladder of body-aligned rectangles. Smoke is a capped pool
  of 36 soft billboard puffs that rise, expand, and fade in 0.55 s. Marks stay on the road after
  the car leaves; the ring buffer bounds the cost.
- `CameraRig` adds a speed-scaled drive FOV (+9°), a longer chase arm (1.15×), and a decaying
  impact shake fed by the crash signal. `Sfx.start_engine()` owns engine, tyre-roll, and skid
  loops together; `update_tyres(speed, skid, wetness)` mixes the rolling bed and skid squeal, and
  `play_crash(strength, wetness)` adds the impact layer. The HUD swaps to throttle/brake, steer,
  handbrake, and exit prompts while driving.
- The safehouse plaza is a 0.12 m raised slab. A `ServiceDriveway` at `(-20, 0, 45)` covers a 9 m
  curb cut with a 2 m ramp and 2 m apron, and carries a lit "SERVICE ENTRANCE" sign plus a painted
  arrow. This is the only vehicle entrance to the garage and used-car lot; the other curbs stay
  solid.

### 8.6 Ambient traffic and pedestrians

- Traffic: lane-graph travel with random turns and wrap-around at ±842 m (city extent + 12 m).
  Layer 8, mask 1 + 2 + 4 + 8 (world, player, drivable cars, other traffic).
- `CityGenerator` passes its road centres to each car. The car drives to a lane point short of the
  next intersection, then goes straight (55%) or turns right (25%) / left (20%).
- Corners are quadratic Beziers through the lane-line corner, sampled at three points, which keeps
  turns on the asphalt.
- `TrafficDirector` grants first-come-first-served intersection reservations. A car requests one
  20 m out, holds it until it clears the exit, and creeps to the stop line while denied.
- Signals run a fixed 24 s cycle per intersection (9 s green, 2 s yellow, 1 s all-red per axis)
  with a deterministic phase offset per intersection. Cars stop 1.6 m before the stop line on
  red, release their reservation while waiting, and commit through yellow within 13 m.
- `TrafficSignals` reads the director at 10 Hz and colours two emissive lamps per mast (top
  north-south, bottom east-west). Poles and heads use `MultiMesh`; masts have no collision.
- `TrafficDebug` is a dormant overlay toggled by `F3` or `--traffic-debug`. It draws lane centre
  lines, remaining car paths, per-intersection light markers, blue sidewalk edges, violet
  crossings, and cyan pedestrian routes, and builds nothing while off.
- Each traffic car has a 9 m forward `RayCast3D`; it coasts to a stop for the world, drivable
  cars, and other traffic and emits brighter brake lights while slowing. The sensor masks out the
  player layer so cars do not pre-brake for someone on foot.
- A stationary obstruction confirmed for 0.15 s starts a local detour. The car probes beside the
  obstruction on the centre-line side first, then the curb side, and swings 2.6 m over at 6 m/s
  before rejoining 8 m later. Cars stopped too close reverse once after a clear rear-sensor check,
  and cars holding a signal or reservation are treated as a queue and never overtaken. A detour
  only starts when it can finish before the stop line.
- Traffic bodies collide with the player. `hit_by_vehicle()` applies knockback, 0.55 s of damage
  invulnerability, and an impulse-scaled hit; at zero health the player respawns at the south
  street spawn.
- A city soak test (`res://tests/traffic_soak.tscn`) first forces a car-sized obstruction in an
  isolated lane and requires the car to detour and pass. It then fails if fewer than three cars or
  six pedestrians move in any half-second window, fewer than three turns happen, no car stops for a
  signal or no pedestrian crosses on runs of a minute or longer, a car or pedestrian escapes the
  bounds, or a pedestrian enters a building footprint. The default gate is 30 s; pass
  `-- --soak-seconds=600` for the 10-minute unattended acceptance run. `--fixed-fps 60` makes the
  same physics ticks run without real-time waiting.
- Pedestrians are `CharacterBody3D` agents on a shared `SidewalkGraph`: four corner nodes per
  block (3,844 total), ring edges, and crossing edges only at painted crosswalks (7,444 edges,
  3,600 crossings). Paths come from `AStar3D`; destinations and idle pauses come from a per-agent
  seeded RNG. Layer 16, mask 4 + 8, so cars are solid but walkers never block the player or a
  car. Local steering avoids the player (2.2 m) and cars (3.0 m), and the feet follow sidewalk
  height 0.12 m versus road height 0.0 m. See [ai-traffic.md](ai-traffic.md).
- The 160-walker pool is distance-tiered. `CityGenerator.refresh_crowd()` runs at 2 Hz and marks
  walkers within 115 m active, walkers past 165 m dormant, and walkers past 220 m invisible.
  Dormant walkers keep their route but skip physics, perception, animation, and collision; hidden
  walkers can be recycled onto sidewalk nodes 90–112 m from the player, six per refresh, until 32
  are active. Walkers held by melee, defeated, or placed by a debug helper are exempt from
  recycling. `crowd_stats()` exposes total/active/visible/relocation counts to the smoke test.
- All three humanoid bodies feed `CharacterAnimState` once per frame. The shared machine applies
  walk (0.18 m/s) and run (3.40 m/s) entry thresholds with lower exit thresholds, then resolves
  the pose priority death → hit → aim → locomotion. Owners only translate the result into their
  own body: the player and crowd select imported `idle`/`walk` clips and scale the walk cycle from
  real speed, while the police pose procedural pivots. The player adds a sprint lean, a guard and
  weapon arm overlay, a backward flinch, and a death pitch; the crowd adds a run lean and a faster
  walk cadence; the officer leans into pursuit, rocks back when staggered, and lies down when
  downed. Aiming while running keeps the run legs and reports AIM, so the upper-body pose never
  stops the feet.
- The human bodies share the imported Tevy walker base. The crowd picks from five silhouettes
  (casual, hiker, road worker, race marshal, dog walker), eight jacket tints, and a 0.94–1.04
  height scale. Officers swap in one of three liveried textures, add the procedural duty kit, and
  scale the visual body 0.97–1.04 without moving collision or aim. The player uses the casual
  walker with a cool tint.

### 8.7 Mission system

`MissionManager` is a data-driven objective runner:

```
definition → step → active approach → next step → … → done
```

- Definitions live in `game/data/missions/*.json`; `MissionDefinition` parses and validates them.
- `data/missions/catalog.json` orders the thirty authored contracts. `MissionCatalog` owns the
  unlocked/completed set and the active catalog id; it listens to the runner's started/completed
  signals and never pays or runs a step itself.
- Every definition names a `giver`. On completion, `ContactBook` maps that name to a relationship
  id (Rosa, Kade, Mara, Nell, Hollis, or Wren) and credits that contact, so district contracts do
  not always build Rosa's trust.
- `start_mission(path)` can switch definitions at runtime; `first_job.json` is the default and the
  first catalog entry. The phone's `CONTRACTS` tab starts an available entry through the catalog.
- The runner creates one marker per step from data and shows only the active step. A step with
  `approaches` keeps one marker per beat; the visible marker moves to the tracked approach's
  target and takes its colour.
- An approach is an alternate valid method for the same beat: its own target, prompt, objective,
  radius, timer, heat, toast, and `next`. An optional `when: {"in_vehicle": bool}` restricts it to
  that state. The runner tracks the nearest matching approach; any approach target completes the
  beat. The beat's `next` (or the approach's own `next`) selects the following step id, so branches
  can run their own beats and dialogue before rejoining the shared tail. `next: "complete"` ends
  the mission directly, and the schema rejects unknown, self-referential, or empty branch targets.
- Each frame, updates the objective distance in the HUD from the step radius.
- `E` inside the active step radius advances exactly once; an `arrive` step advances on entry
  without a second press; `in_vehicle` withholds the prompt and advance until the player is in a
  car. The final step pays `reward`.
- Each completed objective becomes a checkpoint (active step plus resume position); mission start
  also records the player's position.
- Death (`PlayerController.died`), arrest (`PlayerController.arrested`), leaving a
  `vehicle_required` step after entering a vehicle, or a `time_limit` step reaching zero fails the
  run. An arrest reports `You were arrested` and also cancels an active courier, theft, or
  shakedown run.
- A step `heat` value calls `PoliceDirector.report_crime()` at the completed position before the
  next beat starts. The response is real district pressure, not a scripted chase.
- Authored `dialogue` lines fire on `start`, a step id, and `complete`. The runner shows the
  subtitle and tries the line's optional voice cue; a step without a line clears the previous one.
  Loading a save clears the band instead of replaying a beat.
- Failure hides markers and shows the reason with `{retry_mission} — Retry mission`.
- `R` or D-pad Up restores the checkpoint position, full health, the active step, and a fresh
  step timer.
- A `reward_paid` flag prevents retries or reloads from paying the completion reward twice.
- Save state is `mission_id`, title, active step id, checkpoint, timer, failure state, and reward
  flag, plus a `missions` block with completed ids and the active contract. Legacy saves without
  either block load normally; the catalog reconciles a finished runner state into the completed set.
- `StoryDirector` (`scripts/story/story_director.gd`) layers acts 1 and 2 over the catalog without
  owning contracts. It validates `data/story/act1.json` and `data/story/act2.json` (in order via
  `ACT_PATHS`), flattens their chapters with per-act ownership, opens each chapter on the previous
  chapter's `completes_on` contract completion, fires each beat once on
  `mission_started`/`mission_completed`, posts `GameState.record` / `GameState.notify` entries
  under the `STORY` category, and pays each act's reward once when its closing contract completes
  ($2,500 for act 1 on Closing Book, $4,000 for act 2 on Last Guest). Crossing an act boundary
  closes the outgoing act first — its epilogue queues and its reward pays — before the next act's
  first chapter opens; `story_completed` fires only after the final act. Narrator lines queue
  behind any visible HUD dialogue (8.0 s hold, 0.6 s gap, processed only while `dialogue_panel` is
  hidden) and play a matching `assets/audio/vo/<cue>.wav|ogg` through the director's shared `Voice`
  player on the SFX bus when the file exists. Per-act progress saves in a `story` block
  (`act_index`, `story_complete`, `acts[]`, plus the shared chapter/beat lists). After a restore,
  queued lines and the dialogue band are cleared, and legacy saves reconcile silently from the
  catalog (chapter opens, starts, and completions inferred from completed/active contracts; a
  completed act 1 lands in act 2 chapter one; no narration, epilogue, or reward replays).
- Mission start and completion request an autosave; load, retry, and failure do not.
- Invalid definitions log every schema error and never start. The catalog rejects duplicate ids,
  missing paths, and an id that disagrees with its definition.

`test_run.json` proves a second one-step mission runs through the same code. `checkpoint_run.json`
adds a vehicle-required step and a timed step for failure/retry coverage. The five E5-2 contracts
add `arrive` escape beats, a timed vehicle leg, heat reports, authored dialogue at their opening,
key beats, and close, and branching approaches with foot/car and counter/kerb variants. The six
E6-1 Ash Row contracts add clock-plaza and terrace beats, a `giver` field, residential anchors,
and their own foot/car, inside/kerb, bench/kerb, and doorstep branches. The eight E6-3 Kilnworks
contracts add stack-plaza, warehouse, workshop, and loading-bay beats with inside/kerb and
dock-line branches. The ten E6-5 Meridian contracts add Spire-plaza, exchange, trading-floor, and
concourse beats with desk/kerb branches. All thirty resolve named interior or district anchors
through `CityGenerator.interior_anchor()`, including `_kerb` anchors that resolve the pavement
outside a frontage. Dialogue voice cues are logical names that resolve
to `assets/audio/vo/<cue>.wav` or `.ogg`; a missing recording is a silent placeholder.

### 8.8 HUD and maps

Built in code as a `CanvasLayer` with a full-rect `Control`: `hud.gd` is a composition facade
over ten focused `Control` widgets under `Root` (`Damage`, `Status`, `Objective`, `Clock`,
`Vitals`, `Vehicle`, `Combat`, `Interaction`, `Feed`, `Death`). Each widget builds and owns its
nodes, timers, and styles; the facade keeps the public fields and methods as aliases and
forwards and wires the global signals. Step 4 changed no anchors, offsets, styles, or timing.
See [ADR-0012](../06-adr/0012-hud-composition-facade.md).

- Cash label (top-left), objective panel (top-right), segmented health bar (bottom-left),
  interaction prompt (bottom-centre), speed (bottom-right), toast (top-centre), mission dialogue
  (above the prompt), controls hint, and a red-accent target card above the prompt.
- `UIStyle` owns the shared art: a cached 9-slice panel texture with clipped top-right and
  bottom-left corners, a dark vertical wash, a hairline edge, a left accent rail, and corner ticks;
  colour constants; and `UIStyle.Glyph`, a vector icon for cash, heat, objective, clock phase, and
  ammo. `SegmentedBar` draws the beveled ten-cell track used by health, heat, and the target strip.
  Both are pure geometry, so the UI adds no image or font assets.
- The health fill ramps teal above 60%, blends through amber, and reaches red under 30%; the bar
  length carries the value so colour is never the only signal. The police heat bar uses the tier
  colour and pulses at tier 2 and above.
- The pause, city map, contract desk, shop, and phone shells use the same panel skin and accent
  rail, so paused layers match the HUD instead of keeping a second visual language.
- Mission dialogue is a separate band from the toast: `show_dialogue(speaker, text)` holds for
  5.5 s, `clear_dialogue()` hides it, and a missing VO cue leaves the subtitle in place. The band
  never captures input and clears on a line-less beat, failure, or save load.
- Police panel under the cash label: current district and tier, a 0–100 heat bar, and numeric heat.
  `set_police_heat()` ignores districts other than the one currently displayed.
- A full-rect `DamageOverlay` under the HUD labels flashes red for 0.3 s when police fire lands.
- Connects to `GameState.money_changed` and `GameState.toast`.
- Objective, prompt, and hint text pass through `InputGlyphs`, so `{interact}` tokens and the
  hint line follow the active keyboard or controller; raw strings are retained for live swaps.
- Prompt and objective text are arbitrated by one `PromptManager` each, owned by
  `HudInteraction` and `HudObjective` and exposed as `hud.prompt_manager` and
  `hud.objective_manager`. A manager stores a base line plus source-keyed claims carrying
  text, priority, and registration order. Higher priority wins (`PRIORITY_CONTEXT = 10` for
  street furniture and vehicle hints, `PRIORITY_ACTIVITY = 20` default for shops, boards, and
  side jobs, `PRIORITY_CRITICAL = 30` for mission failure and retry); equal priorities prefer
  the most recently registered source, a source updating its own claim keeps its order, and
  claims whose owner was freed are pruned before every read. `HUD.set_prompt_override()` and
  `set_objective_override()` take an optional priority and return whether the raw state changed;
  the HUD formats the winning text on every change and on `device_changed`.
- All text uses theme overrides; no external font or UI texture in the slice.

The minimap is a 200 × 200 `Control` child of the HUD, anchored 24 px from the left and above the
health bar. `CityMap` owns the projection (`Vector2(x, z)` metres to pixels), the block grid, and
the icon silhouettes so the minimap and full map cannot drift apart. The minimap is north-up and
player-centred; the player triangle rotates with `PlayerController.get_facing_yaw()`. It redraws at
10 Hz (`REFRESH_INTERVAL = 0.1`), so the per-frame path is one float comparison and no node
lookups; objective, safehouse, and active police cruiser icons clamp to the map edge when
off-screen. Cruisers use a red/blue diamond, with a pale crossbar for a roadblock; both maps read
the `police_cruisers` group, so a carjacked cruiser disappears from the map when it leaves the
response fleet.

`MapScreen` is a separate `CanvasLayer` at layer 15. `M` or View/Create opens it, pauses the tree,
releases the mouse, and fits the city to the canvas; drag or the left stick/d-pad pan, the wheel
or `+`/`-`/triggers zoom, and `M`/`Esc`/`B` closes and resumes. Zoom is clamped to 1–12 px/m and
the centre to ±`CityMap.EXTENT`. The map and pause menu are mutually exclusive: each checks the
other's group before opening, and the map consumes `Esc` before the pause menu sees it.

`get_active_marker()` on `MissionManager` returns the step id, world position, and colour, or an
empty dictionary when no step is active. Both maps render from that single API.

### 8.9 Save system

- `F5` saves to the selected manual slot; `F9` loads it and falls back to the autosave when the
  slot is empty. The pause menu selects slots and can load the autosave explicitly.
- Schema version 2. Slots live in `user://saves/slot_0.json` (autosave) and `slot_1.json`–`slot_3.json`
  (manual), with `.bak` and `.png` sidecars. See [save-system.md](save-system.md).
- Save data: player position/rotation/health, firearm magazine and reserve, money, mission
  id/title/state, checkpoint, timer, failure state, reward flag, the `missions` catalog block, the
  `story` act block (act id, active chapter, completed chapters, fired beats, epilogue, reward, and
  complete flags), owned vehicle id/class/paint/condition, its four panel totals and wreck flag,
  the active side-job blocks, contacts, world clock, playtime, timestamp, and a metadata mirror.
- Loading restores the catalog and runner between `StoryDirector.begin_restore()` and
  `end_restore()`, then applies the save's `story` block (or reconciles from the catalog when the
  block is missing or names another act) so story progress never observes a half-restored catalog.
- Title screen: `SaveManager.latest_slot()` picks the newest readable save across the autosave
  and manual slots by `saved_at_unix` (a tie prefers the manual slot; corrupt slots are
  skipped). `request_startup_load(slot)` records the Continue intent; every `autosave()` refuses
  while it is pending so the fresh mission-start save cannot overwrite the target. `main.gd`
  consumes the intent after wiring and calls `load_game(slot)`, which clears the guard and
  restores normally. `begin_new_game()` resets session counters without deleting saves.
- Writes go to `.tmp`, are flushed and parsed back, then the old slot is copied to `.bak` and the
  temp file renames over the slot. A kill before the replace leaves the old slot loadable; a
  corrupt primary recovers from `.bak` and is repaired on load.
- Metadata (title, state, cash, playtime, timestamp, thumbnail) is derived from the save file, not
  a separate index. Thumbnails are 320×180 and best-effort; headless saves skip them.
- v1 `user://savegame.json` is upgraded into slot 1 at startup and archived as `.migrated`.
- Load validates version and types; on failure it shows a toast and leaves the session untouched.
- Known limitation: saving while driving restores the player on foot at the car's position. The
  owned car itself is returned to its lot; ambient cars keep no condition across a load.

### 8.10 Audio and accessibility settings

- `game/default_bus_layout.tres` defines Master, Music, SFX, Dialogue, Radio, and Ambience.
  Radio sends to Music; everything else sends to Master.
- `AudioManager` autoload owns bus volumes, master mute, and `user://settings.json`. It is the
  only script that calls `AudioServer`.
- Volumes are stored linear 0–1, clamped on read/write, converted with `linear_to_db()`, and
  applied immediately. Zero mutes the bus at −80 dB.
- Changes debounce-save after 0.4 s and flush on exit. Missing or malformed settings fall back to
  defaults without affecting the save game.
- `AccessibilitySettings` autoload owns subtitle scale (100–150%) and solid background,
  colour-blind HUD cues, and reduced motion in `user://accessibility_settings.json`, separate
  from the save slots. Changes debounce-save and emit `changed(key, value)`; the HUD widgets and
  camera rig reapply immediately.
- `HudFeed` scales the dialogue text/speaker type and grows the subtitle band upward from its
  fixed bottom edge; `HudStatus` swaps the heat ramp to a blue/yellow/orange/magenta palette and
  `HudVitals` swaps health to blue/yellow/vermillion when colour-blind cues are on. The state
  name, district name, and numeric health remain the primary cues. `CameraRig` drops impact
  shake, body lean, and driving slip roll under reduced motion, while `HudDamage` keeps its flash
  timing but softens the brightness to 0.35.
- `SettingsPanel` (`game/scripts/ui/settings_panel.gd`) owns the audio sliders, mute toggle,
  sensitivity, invert Y, FOV, subtitle size, solid subtitles, colour-blind cues, reduced motion,
  value labels, and reset action. Both the title Settings modal and `PauseMenu` embed it;
  `PauseMenu` keeps its older field names as aliases to the same controls.
- `PauseMenu` (`Esc`) pauses the tree, releases the mouse, and exposes the shared settings, save
  slots, and control reference. The car radio runs two original stations through one stream on
  the Radio bus, cycling with `radio_next` while driving with stereo power on and remembering
  each station's track and position across cars. See [audio.md](audio.md).

### 8.11 Melee combat

- `MeleeController` is a child of the player. It owns the combo window, the
  wind-up/active/recovery phase machine, grab/held state, and VFX/sound calls. See
  [melee.md](melee.md).
- Three-hit combo: 12/12/18 damage, 0.10/0.10/0.16 s wind-up,
  0.07/0.07/0.10 s active, 0.16/0.16/0.30 s recovery, and a 0.55 s chain window. Pressing attack
  during recovery buffers the next hit; the third hit is the finisher.
- A swing strikes at most once per target. Acceptance is a 2.0 m radius, 1.8 m vertical reach, and
  a 55°-half-angle arc around camera-forward; the hit query runs once at the start of the active
  window and records the strike microsecond cost.
- Blocking is a held state with an 85% damage reduction against attacks inside the front arc.
  A held guard never breaks; chip damage still applies until the player releases block.
- Grab needs a `melee_targets` node within 2.2 m and a 0.62 rad half-angle and disables the
  target's collision. Attack while holding throws at 11 m/s plus 3.2 m/s lift; landing applies
  8 impact damage. Grab again drops the target.
- Movement is scaled to 35% while attacking, 42% while blocking, and 55% while holding a target.
- Targets are duck-typed, not a base class: `take_melee_hit`, `melee_health`,
  `melee_max_health`, `melee_display_name`, `melee_target_radius`, `is_grabbable`, `begin_grab`,
  and `release_from_grab`. `TrainingDummy` implements the contract with 60 health, impact
  stagger, and a 6 s reset. Every `Pedestrian` also implements it with 30 health, a 4.5 s flee,
  grab/throw support, a 12 s knockout recovery, and the same `Civilian` HUD name.
- `PunchAnimator` poses the two shoulder pivots from `is_attacking()`, `is_blocking()`,
  `is_holding()`, `combo_index`, and `phase_progress()`. The active arm
  stretches during the real active window, and combo hits alternate right/left/right.
- Ambient `TrafficCar` shares the `Vehicle` driving loop with parked `Car`. Entering one releases
  the AI path and intersection reservation, disables the forward sensor, swaps the body to the
  drivable layer/group, ejects a fleeing `Pedestrian` driver, and lets the player drive away.
- Signals drive the HUD target strip, hit flash, and refusal feedback.
- The controller ignores attack input while driving, pauses cleanly with the tree, and returns to
  `IDLE` after a throw or a completed combo.

### 8.12 Firearms

- `FirearmController` is a sibling of `MeleeController` under the player. It owns weapon selection,
  the magazine and reserve, the fire interval, the reload timer, the hitscan, both pistol meshes,
  and tracer/impact feedback. See [firearms.md](firearms.md).
- One pistol: 12-round magazine, 48 reserve, 0.16 s between shots, 1.35 s reload, 26 body damage,
  and a 2.0 headshot multiplier. Empty triggers attempt an automatic reload when reserve exists.
  A press inside the interval is buffered and fires when it expires.
- Drawing the pistol asks `CameraRig` for first person. The camera blends to the eye over 0.65 s,
  the body hides, and a camera-mounted viewmodel replaces the world pistol. Holstering, driving,
  and death return to third person over 0.35 s; a teleport keeps the draw. Driving always wins over
  the request.
- Aim is contextual on the existing `block` action and only while armed. It zooms the first-person
  FOV to 55°, tightens spread from 0.045 to 0.0025 rad, scales movement to 45% (hip-ready is 92%),
  and locks `Visual` yaw to the camera. Melee attack, grab, and block return `false` while the
  pistol is armed.
- A shot casts one `intersect_ray` from the camera centre with a seeded spread offset against
  mask 189 (world, drivable cars, traffic, pedestrians, melee targets, police) and excludes the
  player body. The first collider absorbs the shot; walls block completely.
- Targets may implement `take_firearm_hit(damage, impulse, hit_point)` and
  `firearm_head_height()`. Missing methods fall back to `take_melee_hit` and a 1.35 m head
  threshold, so the melee target contract stays valid on its own.
- `TrainingDummy` adds a heavy stagger and 1.55 m head height. `Pedestrian` uses 30 health, a
  0.55 s knockdown before fleeing on a survivable hit, and the normal defeat/recovery path on a
  lethal one; head height is 1.08 m. Ammo is stored in the player save; the economy acceptance
  scene covers the magazine/reserve round-trip and legacy defaults.

### 8.13 Cover

- `CoverQuery` is a static helper, not a node. Callers pass the physics space, the actor's ground
  position, and the threat's eye position. See [cover.md](cover.md).
- Sampling uses two rings (2.0 m and 3.5 m, 16 steps each). A downward ray must find floor on
  mask 1, and a 0.38 m overlap test on mask 13 must be empty, so points inside walls, barriers,
  cars, or traffic are rejected.
- The threat eye traces to crouch height (0.85 m) and standing height (1.65 m) on mask 13. Low ray
  blocked plus high ray clear is low cover; both blocked is high cover; a clear low ray is not
  cover. Threats closer than 2.5 m are ignored.
- Score rewards proximity to the actor and distance from the threat, with a small high-cover
  bonus. Results sort by score, drop points within 1.0 m of a better point, and cap at six.
- `is_protected()` re-traces the crouch ray for an existing point, letting an agent cheaply detect
  a threat that has moved around cover.
- `CoverAgent` is a `CharacterBody3D` state machine: `IDLE`, `SEEK`, `COVER`, `PINNED`, `RETURN`.
  It queries every 0.55 s, moves at 4.5 m/s, re-checks cover every 0.75 s, re-queries when the
  threat eye moves more than 2.5 m, crouches via visual scale for low cover, and emits
  `cover_selected`, `cover_reached`, `cover_abandoned`, and `home_reached`.
- `alert(target, duration)` starts or refreshes a threat with a timeout; `clear_threat()` returns
  the agent home. `PINNED` crouches in place when no cover exists.
- `CoverBarrier` builds a low (1.05 m) or high (2.2 m) static concrete box on layer 1.
  `CoverDrill` assembles two barriers, a trainee, a billboard, and a `shot_fired` connection at
  `(12, 0.13, 42)`; `main.gd` only instantiates the drill and binds the player.
- Agents are on layer 64, mask 13, so they do not collide with the player or firearm hits.
- The demo is direct steering, not navmesh pathfinding, and has no peeking, suppression, or squad
  coordination. Player cover snapping is not implemented.

### 8.14 Police heat and response

See [police-heat.md](police-heat.md) for the full model.

- `PoliceDirector` owns four heat values, one per district. Gunshots add 20, non-lethal
  pedestrian assaults add 12, lethal assaults add 35, non-lethal officer hits add 30, and a down
  adds 60, capped at 100. Heat holds for 8 s, then decays at 3/s.
- Tier thresholds are 20 / 50 / 80. Tiers dispatch two / three / six officers, preferring officers
  whose home district matches the crime, then the nearest officers in the pool. Tier 1
  investigates; tiers 2 and 3 pursue with pistols.
- Six `PoliceOfficer` bodies spawn on fixed centre sidewalk corners. They use the shared
  `SidewalkGraph`, walk at 1.5 m/s on patrol and 3.1 m/s to a scene, search for 7 s, chase at
  4.4 m/s, and return home. Tier 1 uses a baton; tiers 2 and 3 use a pistol. Officers have 52
  health, down for 25 s, and revive at their home corner.
- Police pistols wind up for 0.35 s before firing and roll accuracy from distance, target speed,
  and a seeded per-officer bias, clamped to 30–85%. Misses trace past the target and increment
  `shots_missed`; the muzzle ray lets cover block the round. `debug_accuracy_override` is a test
  seam for deterministic hit/miss checks.
- `main.gd` reports player gunshots, pedestrian hits, and officer hits, clears heat on respawn,
  and clears heat when the safehouse reports `player_entered`. Officer downs are reported by the
  director's own `downed` connection so a killing blow is not also counted as an assault.
- The HUD district/tier panel reads `heat_changed` and `district_changed`; it ignores heat events
  for districts other than the player's current one. Police fire calls
  `PlayerController.take_firearm_hit()` and flashes the HUD damage overlay.
- Officers are on collision layer 128 with mask 15. They collide with the player, buildings, and
  vehicles, but not with pedestrians.

### 8.15 Economy services

See [economy.md](../02-game-design/economy.md) for the prices and open design questions.

- `ServicePoint` is one script with an `AMMO`, `GARAGE`, or `CAR_LOT` kind. Three instances sit in
  the safehouse plaza: the ammo counter at `(-8, 36)` with a 3 m radius, the garage bay at
  `(-8, 44)` with a 4.5 m radius, and the used-car lot at `(-15.5, 47.5)` with a 3 m radius. The
  radii do not overlap.
- The script polls the player each idle frame, owns the prompt text, and writes it through
  `HUD.set_prompt_override()`. The override wins over the mission prompt only while in range;
  clearing it returns the base prompt without either system writing every frame.
- Interacting opens the shared paused `ShopMenu` (layer 17) instead of buying immediately. The
  service hands the menu a list of rows with an action id, title, detail, price, enabled flag, and
  refusal reason; the menu never reads player or garage state itself. `commit_offer()` revalidates
  and runs the transaction, so a stale panel cannot buy something the current state no longer
  offers. A walk-up with no enabled row keeps the old denial toast and does not open the panel.
- Ammo: 24 rounds for $80, 240-round shop cap, whole packs only. A reserve with fewer than 24
  free slots reports "nearly full" and refuses the sale. The menu shows a box stepper capped by
  free reserve and cash, and the buy row totals `boxes × $80`. The transaction checks the whole
  order's capacity, then its cash, then mutates money and reserve before emitting one
  `purchased(kind, total)`.
- Garage: requires the player to be driving. The quote is `max($40, missing condition × $1.5)`
  rounded up to $10; a clean car has no quote. The transaction repairs to 100 and emits
  `purchased`. The bay is reached through the marked service driveway on the plaza's west edge.
- Used car: the lot sells five classes to a player on foot — sedan ($600, row id `buy`), coupe
  ($3,200), muscle ($4,500), van ($2,400), and bike ($900), with class rows `buy_<class>`. The
  panel shows every class, price, and category, disabling unaffordable rows with a reason;
  confirming charges once, calls `VehicleGarage.purchase(class_id)`, and spawns the chosen class
  at `(-15.5, 43)` on the plaza. The owned prompt replaces the offers, and a repeat purchase is
  refused before the panel opens. `VehicleGarage` joins the `vehicle_garage` group so
  `SaveManager` can gather its ownership, class, paint, and condition.
- All services deny with the error cue, a toast, and `interaction_denied`; successful purchases
  play the cash/confirmation cue and a toast. Interact is consumed so the mission handler does not
  also process it. The panel closes when the service has nothing left to sell and otherwise stays
  open for another box or repaint.
- The minimap draws the three shop glyphs only inside its 180 m window; the full map always draws
  all three. `CityMap.draw_service()` uses shape as well as colour: a round for ammo, an open bay
  for the garage, and a sedan silhouette for the lot. `ServicePoint.map_kind()` keeps CityMap
  decoupled from the service enum.
- The safehouse restores health and clears heat on entry, then shows the combined summary after
  the autosave toast. Ammo is in the player save, the owned car is in the root `garage` block, and
  ambient vehicle condition is session-only.

### 8.16 Story director

- `game/data/story/act1.json` holds *The Clearing House*: id `act1`, number 1, tagline, summary,
  `reward` 2500, an `epilogue` line, and three chapters (`lowline` First Mile, `ash_row` The Rent
  Roll, `kilnworks` The Closing Book) with fifteen beats and sixteen cues. `act2.json` holds *The
  Collateral*: id `act2`, number 2, `reward` 4000, an epilogue, and three Meridian chapters
  (`meridian_exchange` The Opening Position, `meridian_margin` The Short Side,
  `meridian_last_guest` The Last Guest) with sixteen beats and seventeen cues. Each chapter has
  `number`, `title`, `district`, `summary`, `completes_on`, and a `beats` array;
  `StoryDirector.validate_act()` rejects malformed acts and a bad file fails closed. See
  [mission-design.md](../02-game-design/mission-design.md#story-act-1--the-clearing-house-e6-4).
- `StoryDirector` is created by `main.gd` after `mission_catalog` and before `job_log`, joins the
  `story_director` group, and is passed to `phone.setup()`. `setup(mission, catalog, hud, path)`
  loads every act in `ACT_PATHS` when given the default `STORY_PATH` (a single act file loads just
  that file for content probes), validates that act ids are unique and act numbers count up from
  1, connects `mission_started` and `mission_completed`, and opens chapter 1 on a fresh catalog.
  Because `MissionManager.setup()` already shows First Job's start line before the director exists,
  the chapter-open narration queues behind it instead of replacing the visible line.
- Beat kinds are `chapter_open`, `start`, and `complete`. A beat fires at most once; finishing a
  chapter's `completes_on` contract closes the chapter and opens the next chapter (queuing its
  chapter-open line and posting a `STORY` notification). Crossing into the next act closes the
  outgoing act first: its epilogue queues, its reward pays once through `GameState.add_money()`,
  and `act_completed` fires before the new act's first chapter opens. After the final act's
  chapters complete and its reward and epilogue land, `story_completed` fires.
- Presentation: `_process` only runs while the HUD dialogue panel is hidden. Pending lines advance
  with an 8.0 s hold (`STORY_DIALOGUE_SECONDS`) and a 0.6 s gap (`PRESENT_GAP_SECONDS`); tests can
  call `present_next_line()` / `flush_presentation()`. Presenting shows the subtitle through
  `hud.show_dialogue()`, emits `line_presented`, records `last_presented_beat` and
  `last_voice_cue`, and plays `res://assets/audio/vo/<cue>.wav|ogg` on the shared `Voice` player
  (SFX bus) if present. `has_voice(cue)` reports whether a cue has a file.
- Signals: `chapter_opened`, `chapter_completed`, `beat_delivered`, `act_completed`,
  `story_completed`, `line_presented`, and `story_changed`. `act_snapshot()`, `act_entries()`,
  `chapter_entries()` (current act), `fired_beat_ids()`, `has_fired()`, `pending_line_count()`,
  `reward_paid()`, `is_act_complete()`, `is_story_complete()`, `act_count()`, and
  `total_chapter_count()` feed the phone `STORY` tab, HUD strip, and tests.
- `GameState.CATEGORY_STORY := "STORY"` colours the HUD, contract desk, and phone (`#E8C56B`);
  `infer_category()` classifies `story`, `act 1`, and `chapter ` wording as story. Narration beats
  post a feed record; chapter opens and act completion post a notification.
- Save/restore follows the `story` block rules in [save-system.md](save-system.md): `SaveManager`
  brackets the restore with `begin_restore()`/`end_restore()` and calls `load_save_data()` or
  `reconcile_from_catalog()` after the catalog and runner settle. `get_save_data()` writes the
  active act id/index, `story_complete`, the shared chapter/beat lists, active-act convenience
  flags, and per-act `acts[]` entries.
- The phone `STORY` tab renders one card per act with active, complete, or locked state, then each
  act's chapter cards with `ACTIVE`/`COMPLETE`/`LOCKED`, beat counts, closing contract, latest
  thread line, and the epilogue card when complete. The HUD story strip sits at `(24, 210)`
  (`ACT 2 · THE COLLATERAL · CH n/3`, or the active act's title and chapter count).

### 8.17 Guided start

- `game/scripts/ui/guided_start.gd` is a `CanvasLayer` on layer 9, added by `main.gd` after the
  mission and before the remaining UI. It builds a top-centre `PanelContainer` from `UIStyle`
  with a progress tag, title, wrapped body, and skip line, all mouse-ignore; it takes no focus,
  never pauses, and stays hidden/processing-off until begun.
- `SaveManager.begin_new_game()` sets `new_game_start_pending`; `request_startup_load()` and
  `load_game()` clear it, and `main.gd` consumes it once after wiring. `begin_if_eligible()` also
  requires `user://guided_start.json` to lack `version: 1, completed: true`; tests use
  `use_test_storage()` (`user://test_guided_start.json`) and `clear_storage()`.
- Steps advance from observation only: 4 m planar travel (`MOVE_DISTANCE`), camera yaw/pitch
  (`LOOK_YAW`/`LOOK_PITCH`), real `sprint` input above jog speed (`SPRINT_SPEED`), First Job
  leaving `pickup`, and entering any car or finishing First Job on foot. The coach never calls
  mission, economy, HUD objective, or player input APIs. Entering a car early ends the lesson.
- Step text is a `{move}`/`{look}`/`{sprint}`/`{interact}`/`{enter_vehicle}` template rendered by
  `InputGlyphs.format()` and refreshed on `device_changed`. `skip_guide` (Backspace/B/Circle) is
  handled in `_unhandled_input` only while active and marks the event handled; it closes and
  persists the profile without touching the mission.
- `_finish()` hides the card, stops processing, writes the completion profile, and emits
  `finished(skipped)`; `step_changed` reports each new step. A completed profile suppresses later
  New Game coaches until the profile file is removed.

## 9. Collision layers

| Bit | Layer | Used by | Mask |
| --- | --- | --- | --- |
| 1 (1) | World | Ground, buildings | — |
| 2 (2) | Player | Player body | world, drivable cars, traffic, melee targets, police |
| 3 (4) | Drivable cars | `car.tscn`, carjacked `traffic_car.gd` | world, player, drivable cars, traffic |
| 4 (8) | Traffic | Ambient `traffic_car.gd` | world, player, drivable cars, traffic |
| 5 (16) | Pedestrians | `pedestrian.gd` | drivable cars, traffic |
| 6 (32) | Melee targets | `training_dummy.gd` | world |
| 7 (64) | Cover agents | `cover_agent.gd` | world, drivable cars, traffic |
| 8 (128) | Police | `police_officer.gd` | world, player, drivable cars, traffic |

Camera mask: world only (1). Traffic bodies collide with each other, and `TrafficDirector`
reserves each intersection for one car at a time so turns cannot deadlock. Pedestrians are solid
to cars in one direction only: the walker masks cars, while cars and the player do not mask
pedestrians, so walkers never block a vehicle or the player. The player masks 173 (world, drivable
cars, traffic, melee targets, police); melee still finds pedestrians through the `melee_targets`
group and arc query even though they stay on layer 16. A grabbed target clears both layer and
mask, and a defeated target clears them until it resets. A carjacked traffic car switches from
layer 8 to layer 4 so the player can enter it again after exiting. Police officers use layer 128
with mask 15 (world, player, drivable cars, traffic): they are solid to the player, stop at
buildings and vehicles, and walk through pedestrians.

## 10. Data flow

- **Input → player/car:** actions are polled in `_physics_process` for movement, camera stick, and
  driving; discrete actions use `_unhandled_input`.
- **InputGlyphs → UI:** the autoload listens to raw events, emits `device_changed`, and UI pulls
  glyph strings for hints and prompts.
- **Player ↔ car:** direct calls (`car.set_driver(true)`) plus player state flags. Any node in
  `cars` or `traffic` that extends `Vehicle` is a valid target; a carjacked `TrafficCar` swaps
  groups and hands control to the shared driving loop.
- **Mission → HUD:** direct method calls (`hud.set_objective`, `set_objective_override`,
  `set_prompt_override`), because the mission owns the HUD reference. Failure text and the retry
  prompt are critical claims owned by `MissionManager`, released on retry, completion, start,
  and load.
- **Melee → HUD/player:** signals (`hit_landed`, `target_health_changed`, `attack_refused`).
  `player.gd` forwards them to the HUD and toasts; the melee
  state machine never reads the HUD.
- **Melee → target:** `MeleeController` finds `melee_targets` once per swing, calls
  `take_melee_hit`, and emits `hit_landed` / `target_health_changed` for the HUD and audio. The
  target owns its own health, stagger, reset, and throw landing.
- **Firearm → HUD/player:** `armed_changed`, `aim_changed`, `ammo_changed`, `reload_state_changed`,
  and `hit_landed(target, damage, point, headshot)`. `player.gd` forwards the hit to the HUD and
  flashes gold or red. The controller never reads HUD state.
- **GameState → HUD:** signals (`money_changed`, `toast`) for global events.
- **Combat/police → director:** `main.gd` forwards `shot_fired`, pedestrian `hit_landed`, and
  officer `hit_landed` into `PoliceDirector`; the director emits `heat_changed` /
  `district_changed` to the HUD and `officer_dispatched` / `officer_down` /
  `pit_attempted` / `player_arrested` to tests. Officer `downed` also adds down heat and dispatches
  reinforcements. `respawned` and `Safehouse.player_entered` clear heat. `ArrestPenalty` listens to
  the director's `player_arrested`, calls `player.arrest()`, and owns the fine, BUSTED overlay, and
  autosave; `player.arrested` reaches the mission runner and the three side jobs.
- **SaveManager → systems:** group lookup once per save/load, then public `get_save_data` /
  `load_save_data` methods.
- **TitleScreen → SaveManager → Main:** the title asks `SaveManager.latest_slot()` for the
  Continue state; Continue stores a startup intent, and `main.gd` consumes it after wiring to
  restore the chosen slot. New Game resets session counters through `begin_new_game()`.
- **AudioManager → AudioServer:** one-way application of persisted volumes and mute.
- **SettingsPanel → AudioManager/CameraSettings:** shared UI by title and pause writes live
  settings and never owns state; both screens pull current values on open.

## 11. Performance

Targets and measurement method are in [performance-budgets.md](performance-budgets.md). Slice
expectations: < 250 draw calls, < 300k triangles, 48 traffic cars + 160 pooled / 32 active
pedestrians, one shadowed directional light, no real-time GI. Streaming is limited to one cell per
frame and 7 ms p95 of main-thread work, with a one-frame ceiling; planning runs on workers.

## 12. Testing and CI

| Suite | Scene | Covers |
| --- | --- | --- |
| Smoke | `tests/smoke_test.tscn` | Boot, world, traffic, missions, save, pause menu and build version, melee/firearm/police wiring, economy wiring |
| Title | `tests/title_test.tscn` | Entry scene, no-save Continue reason, newest-save selection with ties/corruption, New Game leaving saves, guarded Continue restore, shared Settings live/reset/focus, quit, device hints |
| Guided start | `tests/guided_start_test.tscn` | New Game handoff, direct-load/Continue suppression, profile storage, five steps from real play, device text, skip, non-blocking UI, completed profile |
| Prompt manager | `tests/prompt_manager_test.tscn` | Base/override/clearing, priority tiers, registration-order ties, updates, null sources, freed-owner pruning, HUD glyph re-rendering, street context vs activity vs critical, live failure over shop and courier job then retry restore |
| HUD | `tests/hud_test.tscn` | Widget composition under Root, facade field aliases, manager ownership on objective/interaction widgets, legacy hooks, money/heat/story/clock/weather/view rendering, vitals ramp, driving hint, vehicle strip and crash flash, radio readout and power, weapon/ammo/reticle/hitmarker/target, prompt/objective device glyphs, toast width/category colours, dialogue band, death/busted fade |
| Accessibility | `tests/accessibility_test.tscn` | Persisted defaults/clamping/save round-trip, shared panel controls and reset, pause aliases, subtitle scale/band growth/solid backing, colour-blind heat and health ramps, softened damage flash, reduced-motion shake suppression |
| Melee | `tests/melee_test.tscn` | Combo, block, grab/throw, target reactions, audio |
| Firearm | `tests/firearm_test.tscn` | Bindings, equip/aim, fire rate, damage, headshots, reload, reactions, walls, vehicle lockout |
| Death | `tests/death_test.tscn` | Lethal/non-lethal damage, death hold, bill cap/floor, safehouse respawn, invulnerability, mission retry, save snapshot |
| Cover | `tests/cover_test.tscn` | Low/high classification, sight lines, scoring, agent states, drill wiring |
| Police | `tests/police_test.tscn` | Per-district heat, thresholds, decay, dispatch, patrol/investigate/search/chase, baton/pistol combat, officer health/down/revive, pursuit cruisers, crew deployment, PITs, compliance arrests, wanted persistence, HUD, main wiring |
| Ambient | `tests/ambient_test.tscn` | Deterministic scheduling, race/mugging/breakdown staging, interrupt and reward, cleanup |
| Radio | `tests/radio_test.tscn` | Two-station registry (SODIUM FM 88.4, KILN FM 101.9), generated audio, Radio bus/send, enter/exit and resume, power persistence, station cycling and per-station memory, sequencing, HUD/hint, pause, slider, save exclusion, death cleanup |
| Story | `tests/story_test.tscn` | Two-act schema validation, chapter/beat sequencing over the thirty contracts, narration queueing behind contract dialogue, VO cues and silent fallback, HUD strip, story notifications, phone STORY tab with per-act cards, $2,500 and $4,000 one-time rewards and epilogues, act handoff, save round-trip, idempotency, legacy reconciliation |
| Damage | `tests/damage_test.tscn` | Wear curves and floors, steering pull, live smoke, stall/cooldown/restart, HUD states, stall/restart audio, directional repair, car-to-car closing speed/push/spin, live two-car shunt, wreck recovery, save round-trip |
| Economy | `tests/economy_test.tscn` | Ammo packs, multi-box quantities and cap, shop panel rows/refusals, repair quotes, garage drive-in and transactions, car/wall crash condition, car purchase and persistence, safehouse rest, prompt precedence, contact trust changes and save/load, ammo persistence |
| World | `tests/world_test.tscn` | Clock/weather, layered ambience and street events, schedules, animation state, foot grounding/IK, view modes, injury, furniture, interiors, scale contract, contract catalog/progression, dialogue, phone tabs, save round-trip |
| Streaming | `tests/streaming_test.tscn` | Cell coverage, budgets, entity persistence |
| Traffic soak | `tests/traffic_soak.tscn` | Traffic deadlock/stall soak |

- Local smoke test: [test plan](../07-qa-release/test-plan.md).
- CI: GitHub Actions caches the Godot 4.7.2 headless download, imports with `--editor --quit`,
  then runs `res://tests/smoke_test.tscn`, `res://tests/title_test.tscn`,
  `res://tests/guided_start_test.tscn`, `res://tests/prompt_manager_test.tscn`,
  `res://tests/hud_test.tscn`, `res://tests/accessibility_test.tscn`,
  `res://tests/melee_test.tscn`,
  `res://tests/firearm_test.tscn`, `res://tests/death_test.tscn`,
  `res://tests/cover_test.tscn`, `res://tests/police_test.tscn`,
  `res://tests/ambient_test.tscn`, `res://tests/radio_test.tscn`,
  `res://tests/story_test.tscn`, `res://tests/damage_test.tscn`,
  `res://tests/economy_test.tscn`, `res://tests/vehicle_class_test.tscn`, and the 60-second
  `res://tests/streaming_test.tscn` sweep; any failed check exits non-zero, and the logs are
  uploaded as a workflow artifact.
- The smoke test covers mission flow, cash, save v2 slots (metadata, backup recovery, interrupted
  writes, migration), autosave, the safehouse, vehicle enter/exit, traffic collision, the lane
  graph, intersection reservation grants and releases, signal phases and offsets, the red/yellow
  stop rule, a probe car stopping on red and proceeding on green, a detour around a car-sized
  obstruction, signal masts and the debug overlay, traffic impacts on the player, the sidewalk
  graph (node/edge/crossing counts,
  connectivity, clearance, determinism), pedestrian routing, movement, spawn-area density,
  crowd LOD tiers, hidden-walker recycling, park-car collision,
  idle transitions, avoidance, physical sidewalks, curb step-up, audio
  buses/settings, positional combat audio, cruiser siren lifecycle, the HUD hitmarker, the pause
  menu, camera settings and look behavior, map
  projection/icons/police blips/open-close/zoom/pan, pause/map input precedence, controller
  bindings and deadzones, glyph switching and token formatting, right-stick look, controller map
  navigation,
  world streaming (cell partition, cold load, hysteresis, unload/reload, entity identity,
  node/memory bounds), melee wiring (controller, HUD, input, dummy damage), pedestrian target
  contracts, traffic carjacking/ejection, delayed death respawn, police director/patrol/combat/HUD
  wiring, ammo-shop/garage/used-car/courier/chop-shop/shakedown wiring, and three data-driven
  mission fixtures, plus a simulated gamepad-only First Job run (551 checks).
- The dedicated world acceptance scene adds 1,109 checks: clock/weather state, day/night/rain/site
  bed mixing, street-event selection and pacing, deterministic puddle
  and wet-grip behaviour, `CitySchedule` crowd/traffic rules, the shared animation state on the
  player/crowd/police, toe-based player stance planting with slope tilt, crowd and police curb
  lift, pure directional hit-reaction and authored-fall timelines plus player flinch, crowd
  knockdown/recovery, the five-speed drivetrain (torque curve, shift hysteresis, reverse
  engagement, reverse steering, and cap), longitudinal weight transfer, raycast suspension
  compression and spring
  force, tyre slip and grip-limited cornering, dry/wet stopping distance, handbrake oversteer and
  the yaw clamp, high-speed understeer, the driving HUD hint swap, and a live driven-sedan rig
  probe, directional panel damage (zone classification, damage curve, per-zone accumulation,
  dent patches, headlight dimming, impact signal, and garage repair), skid marks and smoke,
  drive FOV/arm/shake, the HUD body strip and crash panel pulse, vehicle enter/exit door
  glides (pure curve endpoints, no-snap start, seat
  finish, immediate state handoff, walk-out clearance, and pavement landing), the doorway threshold
  camera tuck, NPC secondary activities (deterministic look/talk/phone/smoke/lean/sit selection,
  rain priority, street-bench and doorway queries, seated offset/blend, foreground phone prop, and
  shelter routing), view-mode and crouch switching, running pace, bleeding/bandaging,
  street-furniture interaction, Lowline, Ash Row, Kilnworks, and Meridian street-prop planning,
  clustering, and collision, the Ash Clock tower plan and collision, the Kilnworks stack plan and
  collision, the Meridian Spire plan and collision, enterable warehouse, workshop, exchange,
  trading-floor, concourse, ground-floor, and upper-floor rooms, interior services and mission
  anchors, the contract desk's four job cards and contacts tab, the thirty-contract catalog with
  sequential unlock, phone contract start, arrival and heat steps, dialogue beats and voice cues,
  save/load progression, the phone's contracts, jobs, contacts, messages, modal, and map-shortcut
  checks, relationship tier math and giver-to-contact wiring for eight contacts, the scale/texel
  contract, and the save round-trip.
- The dedicated title acceptance scene adds 82 checks: project entry scene, no-save Continue
  disabled with its reason, newest-save selection across the autosave and manual slots with
  timestamp ties and corrupt-slot fallback, New Game leaving saves intact, a real Continue
  restore with the mission-start autosave guarded during game-scene construction, shared
  Settings live audio/camera changes and reset, focus-trapped modal close, quit signal, and
  device-following hints.
- The dedicated guided-start acceptance scene adds 76 checks: skip-key registration, hidden
  start state, direct-load and Continue suppression, New Game handoff consumption, first-run
  profile storage, Move/Look/Sprint/Pickup/Vehicle advancing from real player and First Job
  state without mission, cash, or objective side effects, device-following text, skip input,
  non-blocking presentation (layer, mouse-ignore, no focus, no pause), profile persistence, and
  the completed profile staying quiet.
- The dedicated melee acceptance scene adds 143 checks: bindings and collision guards, hit arc and
  facing, one-hit-per-swing, 12/12/18 combo and buffering, whiffs, block reduction and back hits,
  unlimited guard absorption and chip damage, grab/hold/throw/landing damage, dummy defeat and reset, input
  spam, pause mid-swing, driving lockout, hand-animation pose/extension/alternation, pedestrian
  punch/grab/knockout/recovery, traffic theft and driver ejection, audio registration, and a 2 ms
  strike-query budget.
- The dedicated firearm acceptance scene adds 195 checks: weapon/reload bindings, initial state,
  first-person blend and viewmodel, hidden body, muzzle alignment, aim FOV and pose, iron-sight
  alignment with the reticle, aimed look-speed scaling, fire-interval gating and buffering, body
  and headshot damage, shot bloom and recovery, reticle bloom, tracers and impact FX, ejected
  casings, camera recoil, manual/automatic/partial reloads, switch cancellation and third-person
  restore, pedestrian knockdown/flee/defeat/recovery, aimed-pistol panic, police loot pickup
  amounts and auto-arm, police target damage and down/revive, wall blocking, driving
  viewmodel/camera override, arm animation and recoil, positional impact audio, the body/headshot
  HUD hitmarker, and a 3 ms shot-query budget.
- The dedicated death acceptance scene adds 76 checks: lethal and non-lethal melee/traffic
  damage, the death hold, one-shot `died`/`respawned` signals, HUD overlay fade, mission failure and
  retry blocking, the 10%/$500 medical bill with cap and empty-wallet floor, safehouse respawn,
  2 s invulnerability, collision restoration, save snapshots during the hold, and overlay cleanup.
- The dedicated cover acceptance scene adds 48 checks: low/high classification, sight-line
  protection, result cap, score ordering, dedupe, floor and body clearance, direction changes,
  the 2.5 m threat buffer, the 4 ms query budget, agent alert/movement/crouch/arrival/signals,
  pinned fallback with no cover, return home, and main-scene drill/barrier/trainee/shot wiring.
- The dedicated police acceptance scene adds 313 checks: tier math and names, world-to-block
  clamping, six patrol spawns and shared graph, the shared walker body, the three liveries and full
  duty kit, heat accumulation/cap/cross-district routing, quiet delay and decay, dispatch counts
  and signals, patrol/investigate/search/return states, chase movement, two-handed aim with the
  firing hand at chest height and the barrel on the sight line, aim wind-up, distance/speed accuracy
  falloff, forced hit/miss branches, muzzle-cover blocking, `shots_missed`, baton and pistol
  damage, officer health, down/revive, one loot drop per down and its placement, health strip,
  wanted and lockdown cruiser dispatch, pursuit closing distance, close-range holding and facing,
  crew deployment and the twelve-officer roster cap, shunted-cruiser spin cap, lane spawning,
  signal bypass, light bar, siren start/stop and carjack silencing, hard-stop tyre cue, roadblock
  parking and cross-lane yaw, fleet retirement, clear/recall, rear-quarter PIT gating, yaw,
  cooldown, and counters, compliance-arrest gating, hold timing, fine rate and cap, heat clear,
  arrest signal, wanted-state save/load with calm fallback, HUD district filtering, and main-scene
  gunshot, pedestrian-assault, officer-assault, officer-down, player-damage, safehouse, arrest
  penalty, BUSTED overlay, mission-failure, save round-trip, and HUD wiring.
- The dedicated economy acceptance scene adds 684 checks: walk-up range and prompt precedence,
  source-keyed override ownership, the shop panel opening/closing and pause state, per-service
  rows and disabled reasons, multi-box ammo totals and caps, whole-pack ammo pricing and reserve
  cap, insufficient-cash refusal, HUD ammo/toast feedback, scaled and rounded repair quotes, a
  real drive from the west road through the marked service driveway into the garage,
  driveway-clearance damage checks,
  on-foot and clean-car refusals, paid repair, car/wall crash-condition clamps, used-car pricing
  and purchase refusals, owned-car spawn and paint, ownership/condition save/load with
  missing-garage fallback, driving-save car return, courier board range and prompt, random drops
  clear of buildings,
  start/timer/marker/objective, duplicate-run and off-drop refusals, single payout, back-to-back
  drop variation, expiry and knockout drops, delivery save/load and legacy fallback, chop-shop
  range and spawns, target marker and alarm heat, lock-up hand-over, courier/theft/shakedown
  exclusion, theft expiry/knockout/lost-car drops, theft save/load with corrupt and legacy
  fallback, shakedown board range and debtor spawns, pressure build/decay, marker and objective,
  duplicate/off-debtor refusals, payout, back-to-back debtor variation, shot/violence/expiry/
  knockout drops, shakedown save/load with corrupt and legacy fallback, safehouse health/heat
  rest, relationship accumulation from real job signals, tier thresholds and clamps, contact
  save/load with missing-block fallback, and firearm save/load including the legacy default block.
- The dedicated radio acceptance scene holds 131 checks: two-station registry (SODIUM FM 88.4 and
  KILN FM 101.9), generated idents and all six tracks, the Radio bus and its send, car enter/exit
  and cross-car resume, power persistence, station cycling and per-station track/position memory,
  inert cycling/toggling outside a car or with the stereo off, track/ident sequencing and wrap,
  the HUD readout and driving hint, tree pause, the pause-menu Radio slider and station row,
  session-only save exclusion, and death cleanup.
- The dedicated story acceptance scene adds 347 checks: two-act schema validation and
  malformed-content rejection, both acts' 6-chapter/31-beat/33-cue shape, chapter opens and beat
  firing across all thirty contracts, narration queueing behind contract dialogue so contract lines
  are never overwritten, VO cue hooks and silent-subtitle fallback, the HUD story strip,
  story-category notifications and feed entries, the phone `STORY` tab with one card per act and
  locked/active/complete states, the $2,500 and $4,000 one-time rewards and epilogues, the
  act-to-act handoff ordering, `story_completed` only after the final act, duplicate-completion
  idempotency, save/load round-trip across both acts, and legacy-save reconciliation (including a
  completed act 1 landing in act 2 chapter one).
- The dedicated damage acceptance scene adds 196 checks: damage-curve and zone contracts, power,
  top-speed and brake curves with their floors, monotonic wear, steering pull and clamp, smoke
  levels and the heavy band, stall thresholds and cooldown, the performance dictionary, pure
  acceleration and stopping comparisons, generated stall/restart audio, live crash wear, panel
  accumulation, the lazy plume, live stall/restart and HUD states, repair reset, wreck cleanup,
  car-to-car closing-speed and impulse maths, a live two-car shunt with shared damage and sparks,
  the traffic subclass response, driverless crash coasting and self-recovery, owned-car purchase
  and wreck, the $150 on-foot recovery prompt and transaction, clean respawn, directional damage
  save/load with dent rebuild, and wrecked-save reload/recovery.
- The dedicated vehicle-class acceptance scene adds 374 checks: the five-class registry, order,
  names, prices, categories, save ids, handling/damage multipliers, two-wheeler flags, and
  unknown-class fallback, the exact sedan legacy contract, theft payout scaling for every class,
  the procedural body layouts (collision boxes, wheel pivots, ride height, door width, lean
  limits, lamp mounts), effective top-speed ordering and wet penalties, pure grip/steer scaling,
  parked and driven car construction for every class (collision shape, paint, lamps, wheel rigs,
  suspension contact, bike fork and rider), the class-named driving HUD, deterministic ambient
  traffic and drivable class mixes with matching bodies and collisions, vehicle transition door
  and seat geometry, garage purchase/ownership/class persistence and legacy/unknown save
  fallbacks, the five-row car-lot panel with the legacy sedan row, affordable/disabled reasons,
  panel purchases and toasts, and chop-shop payout scaling.
- Mission checks include definition validation, two missions sequentially, checkpoints, vehicle
  abandonment, timeout failure, death failure, retry restoring position/health/step/timer, marker
  and reward duplication guards, and a mid-mission save restoring the checkpoint.
- Save checks include a v1 fixture migration, independent slots, metadata matching the file,
  overwrite backups, corrupt-primary recovery and repair, a simulated pre-replace kill, autosave
  on mission start/completion, safehouse entry/re-entry, and manual slots staying untouched.
- Map checks include player-centred projection, objective projection and colour, open/close pause
  state, zoom limits, pan clamping, and both directions of pause/map exclusion.
- Manual save/load test is mandatory for any persistence change.
- New gameplay systems should extend `game/tests/smoke_test.gd` where they can be exercised
  headlessly, and add a dedicated probe when the feature has its own rules. World streaming also
  has a dedicated acceptance probe: `res://tests/streaming_test.tscn` (60 s sweep, configurable
  with `--duration=`).

## 13. Build and export

| Target | Preset | Status |
| --- | --- | --- |
| macOS | `macOS` | Universal unsigned demo package; signing/notarisation open |
| Windows | `Windows` | x86_64 unsigned demo package; launch pass open |
| Linux | `Linux` | x86_64 unsigned demo package; launch pass open |
| Web | Compatibility renderer | Evaluated later |

`game/export_presets.cfg` is committed. The Linux and Windows presets embed the PCK, macOS ships
`Sodium.pck` inside the app bundle (Godot does not embed on macOS); all three use Forward+ and
exclude `tests/*` plus the two test-only mission fixtures. `game/project.godot` owns
`application/config/version`; the pause menu and the packaged README read the same value.

`tools/build_demo.sh` exports to `build/demo/<version>/`, bundles `LICENSE`, `CREDITS.md`, and the
rendered player README, zips each platform, and writes `SHA256SUMS`. The `Demo build` workflow runs
the script on a manual dispatch or a `v*` tag and uploads the archives. Exports are not committed.
Release builds are produced from tagged commits and attached to GitHub Releases. See
[demo-build.md](../05-production/demo-build.md) and the
[release checklist](../07-qa-release/release-checklist.md).

## 14. Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Scope explosion | Project never ships | Hard milestone gates, pillar tests |
| GDScript performance at city scale | Frame drops | Budgets, profiling, C# or GDExtension escape hatch |
| Procedural city feels repetitive | Weak pillar 1 | Hand-authored kits and district rules in production |
| Save corruption | Lost progress | Versioning, temp+rename, backup recovery, migration tests |
| Asset licensing | Legal block | Asset register, license gate in PRs |
| Solo/AI knowledge gaps | Rework | Documentation-first, small vertical slices |

## 15. Future architecture

1. **World streaming:** cell prototypes are implemented for the slice; next are baked cell scenes,
   LOD/impostors, per-cell navmesh, and persistent cell state. See
   [world-streaming.md](world-streaming.md).
2. **Data-driven missions:** resource-based mission definitions and a runner.
3. **AI:** lane graph, NavigationAgent3D, traffic lights, crowd simulation.
4. **Combat:** weapon resources, hit reactions, cover queries, damage events.
5. **Police:** arrests, tactical squads, and wanted-level persistence; the heat model, foot
   patrols, pursuit cruisers, and roadblocks are implemented.
6. **Save hardening:** checksum, optional compression, and encrypted payloads for release builds.
7. **Localisation:** CSV translation keys from the start of production dialogue.
8. **Modding:** exported data packs after 1.0, never a launch requirement.

## 16. Change log

| Version | Date | Change |
| --- | --- | --- |
| 0.1 | 2026-11-14 | Initial TDD for the vertical slice. |
| 0.2 | 2026-11-18 | Mission checkpoints/failure/retry; save v2 slots, atomic writes, migration, autosave, and safehouse. |
| 0.3 | 2026-12-02 | District city and streaming, melee, firearms, death/respawn, cover, police heat/patrols, and foot pursuit/officer combat. |
| 0.4 | 2026-12-05 | Safehouse plaza ammo/garage services, marked service driveway, car/wall crash condition and repair, safehouse rest, and firearm-ammo persistence. |
| 0.6 | 2026-12-21 | Title entry scene and shared Settings panel (presentation step 1); one-time New Game guided start (presentation step 2); priority-managed HUD prompts and objectives (presentation step 3); HUD split into focused widgets behind a facade (presentation step 4); subtitle size/background, colour-blind cues, and reduced motion (presentation step 5); title, guided-start, prompt-manager, HUD, and accessibility suites in CI. |
