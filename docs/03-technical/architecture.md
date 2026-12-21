# Architecture

**Status:** Active
**Last updated:** 2026-12-21

This is the map of the codebase: what exists, who owns what, and which direction dependencies may
flow. Keep it current when modules move.

## Module map

```mermaid
flowchart LR
    subgraph Autoloads
        IS[InputSetup]
        IG[InputGlyphs]
        GS[GameState]
        SM[SaveManager]
        AM[AudioManager]
        CS[CameraSettings]
        ACCSET[AccessibilitySettings]
        SX[Sfx]
    end

    subgraph Composition
        MAIN[main.gd]
    end

    subgraph Services
        DEATH[death_penalty.gd]
    end

    subgraph Gameplay
        PLAYER[player.gd]
        CAM[camera_rig.gd]
        CAR[car.gd]
        MELEE[melee_controller.gd]
        FIREARM[firearm_controller.gd]
        COVERQ[cover_query.gd]
        COVERA[cover_agent.gd]
        COVERD[cover_drill.gd]
        POLICE[police_director.gd]
        POFF[police_officer.gd]
        PCRUISER[police_cruiser.gd]
        DUMMY[training_dummy.gd]
        MISSION[mission_manager.gd]
        MDEF[mission_definition.gd]
        MCAT[mission_catalog.gd]
        STORY[story_director.gd]
    end

    subgraph World
        CITY[city_generator.gd]
        STREAMER[city_streamer.gd]
        CELL[city_cell.gd]
        PLAN[city_cell_plan.gd]
        TRAFFIC[traffic_car.gd]
        DIRECTOR[traffic_director.gd]
        SIGNALS[traffic_signals.gd]
        TDEBUG[traffic_debug.gd]
        GRAPH[sidewalk_graph.gd]
        PED[pedestrian.gd]
        PACT[PedestrianActivity]
        POSE[PedestrianPoseModifier]
        SAFE[safehouse.gd]
    end

    subgraph Presentation
        TITLE[title_screen.gd]
        SETTINGS[settings_panel.gd]
        GUIDE[guided_start.gd]
        HUD[hud.gd]
        HUDW[hud_* widgets]
        PM[prompt_manager.gd]
        MINIMAP[minimap.gd]
        MAP[map_screen.gd]
        CITYMAP[city_map.gd]
        PAUSE[pause_menu.gd]
    end

    MAIN --> CITY
    MAIN --> PLAYER
    MAIN --> MISSION
    MAIN --> HUD
    MAIN --> GUIDE
    MAIN --> PAUSE
    TITLE --> SETTINGS
    TITLE --> MAIN
    GUIDE --> PLAYER
    GUIDE --> MISSION
    HUD --> HUDW
    HUDW --> PM
    MAIN --> MINIMAP
    MAIN --> MAP
    MAIN --> SAFE
    MAIN --> GS
    MAIN --> DEATH
    MAIN --> POLICE
    POLICE --> POFF
    POLICE --> PCRUISER
    POLICE --> GRAPH
    PED --> PACT
    PED --> POSE
    CITY --> PACT

    HUD --> MINIMAP
    MINIMAP --> CITYMAP
    MAP --> CITYMAP
    MINIMAP --> PLAYER
    MINIMAP --> MISSION
    MAP --> PLAYER
    MAP --> MISSION
    HUD --> IG
    HUDW --> IG
    MAP --> IG
    PAUSE --> IG

    PLAYER --> CAM
    PLAYER --> CAR
    PLAYER --> SX
    PLAYER --> MELEE
    PLAYER --> FIREARM
    DEATH --> PLAYER
    DEATH --> HUD
    DEATH --> GS
    DEATH --> SM
    MELEE --> SX
    FIREARM --> SX
    MAIN --> COVERD
    COVERD --> COVERA
    COVERA --> COVERQ
    MAIN --> DUMMY
    CAR --> SX
    CAM --> CS
    CAM --> ACCSET
    MISSION --> HUD
    MISSION --> SX
    MISSION --> MDEF
    PAUSE --> AM
    PAUSE --> CS
    PAUSE --> ACCSET
    PAUSE --> SX
    HUD --> ACCSET
    MISSION --> GS
    MISSION --> PLAYER
    STORY --> MISSION
    STORY --> HUD
    STORY --> GS
    HUD --> GS
    SM --> PLAYER
    SM --> MISSION
    SM --> GS
    SAFE --> SM
    CITY --> TRAFFIC
    CITY --> STREAMER
    STREAMER --> CELL
    STREAMER --> PLAN
    STREAMER -.-> CITY
    CITY --> DIRECTOR
    CITY --> SIGNALS
    CITY --> TDEBUG
    TRAFFIC --> DIRECTOR
    SIGNALS --> DIRECTOR
    TDEBUG --> DIRECTOR
    TDEBUG --> TRAFFIC
    TDEBUG --> GRAPH
    CITY --> GRAPH
    CITY --> PED
    PED --> GRAPH
    CITY --> CAR
```

`ScreenshotTool` and `DemoTool` (`game/tools/`) are dormant development-only autoloads. They do
nothing unless `--screenshot=<scenario>` or `--demo` is passed on the command line; when active
they position the player, play a scripted sequence, write a PNG/video, and quit. They are excluded
from the gameplay dependency map above.

## Responsibility table

| Script | Owns | Must not |
| --- | --- | --- |
| `main.gd` | Wiring, environment, spawn order | Contain gameplay rules |
| `world_clock.gd` | Accelerated clock, celestial lighting, weather fronts, rain field, wetness, practical scheduling, positional thunder | Own city geometry or gameplay actors |
| `ambient_director.gd` | Day/night/rain/construction beds on the Ambience bus, clock-and-weather-weighted street event scheduling, positional off-screen cues | Own gameplay state or create one-shot pools |
| `death_penalty.gd` | Medical bill, knockout overlay, respawn autosave | Own health, movement, or mission state |
| `character_anim_state.gd` | Shared idle/walk/run/aim/hit/death thresholds, hysteresis, blend weights, and speed-matched cycle rate | Own nodes, clips, or gameplay state |
| `foot_grounding.gd` | Pure foot-plant maths: stance windows, curb/sidewalk lift, slope tilt, ankle targets, and two-bone IK | Own nodes, raycasts, or animation state |
| `fall_reaction.gd` | Authored fall/recovery timeline: local fall axis, eased angle, pavement lift, and pure impact tilt | Own nodes, raycasts, damage, or AI state |
| `vehicle_transition.gd` | Pure door-glide path, easing, seat/door/exposed-exit geometry, and candidate exit directions | Own nodes, raycasts, or vehicle state |
| `drivetrain.gd` | Pure torque curve, five-speed automatic ratios, shift hysteresis, engine braking, reverse gating, rpm and wheel force | Own nodes, input, or world state |
| `vehicle_dynamics.gd` | Pure bicycle tyre model, friction circle, load transfer, wet grip, speed-sensitive steering, handbrake and stability clamps | Own nodes, raycasts, or audio |
| `vehicle_damage.gd` | Pure impact-zone classification, damage curve, per-zone accumulation, severity, and patch sizing | Own nodes, vehicle state, or audio |
| `vehicle_impact.gd` | Pure car-to-car closing speed, crash gate, separation push, stun window, yaw kick, and speed retention | Own nodes, physics bodies, or audio |
| `player.gd` | Movement, camera input, enter/exit door glide, doorway camera tuck, health, death hold, safehouse respawn | Know about missions or money |
| `punch_animator.gd` | Procedural shoulder/fist poses driven by melee phases | Own combat state or input |
| `melee_controller.gd` | Combo/block/grab/throw state, hit arc, strike query | Own target health or UI |
| `firearm_controller.gd` | Weapon selection, aim/fire/reload, ammo, hitscan, gun visual and shot FX | Own target health or UI |
| `cover_query.gd` | Ring sampling, floor/body clearance, sight-line classification, scoring, dedupe | Move actors or own AI state |
| `cover_agent.gd` | Alert timeout, seek/cover/pinned/return state machine, crouch, re-checks | Shoot, pathfind, or own cover geometry |
| `cover_drill.gd` | Training-bay layout, trainee, sign, player shot wiring | Contain cover rules |
| `police_director.gd` | Per-district heat, decay, tier thresholds, officer dispatch, clear/recall | Own movement, combat, or HUD state |
| `police_officer.gd` | Six-foot patrol routes, dressed uniforms and liveries, investigate/search/return state machine, search label | Shoot, arrest, or own heat |
| `police_cruiser.gd` | Cruiser visuals/light bar/siren, lane pursuit steering, signal and reservation bypass, roadblock pose | Spawn itself, own heat, or dispatch the fleet |
| `training_dummy.gd` | Melee/firearm-target health, stagger, grab/throw response, reset | Handle input or global combat rules |
| `pedestrian.gd` | Sidewalk routing, avoidance, melee/firearm-target health/reactions | Handle input or global combat rules |
| `camera_rig.gd` | Yaw/pitch, spring arm behaviour, doorway tuck, drive FOV/arm stretch, impact shake, reduced-motion shake/lean/slip suppression | Move the player |
| `vehicle.gd` | Driven-car loop: action mapping, pure drivetrain/dynamics step, collision-checked velocity, rpm engine/tyre/skid audio, directional condition damage, car-to-car push/spin/stun, crash feedback | Spawn itself, run AI, or charge the player |
| `car.gd` | Parked paint, `cars` registration, built-on-entry `DrivenRig`, four suspension rays, wheel steer/spin, body heave/pitch/roll, dent patches, light dimming, skid FX | Spawn itself; manage traffic; move the collision shape with the cosmetic body |
| `skid_fx.gd` | World-space tyre-mark ring buffer and capped billboard smoke pool | Own vehicle state or audio |
| `city_generator.gd` | 31 × 31 immutable block specs from authored per-axis street tables, spatial districts, global ground/paint, ambient spawns, cell planning API, hashed browse/break errands, and bounded street-vendor staffing | Hold gameplay state or build cells directly |
| `city_cell_plan.gd` | Pure per-cell data (slabs, buildings, windows, storefronts, curbs, lights, neon, park/street benches, café furniture, vendor carts and services) | Create nodes or resources |
| `city_cell.gd` | One cell's static geometry and collision | Own gameplay actors or global systems |
| `city_streamer.gd` | Load/unload policy, worker planning, frame budget, streaming stats | Modify cells, actors, or mission state |
| `safehouse.gd` | House visuals, porch entry trigger, `player_entered` signal, and autosave request | Own save data, write files, heat, or healing |
| `service_point.gd` | Walk-up ammo/garage range, prompt text, prices, shop rows, and revalidated transactions | Own save data, HUD layout, or vehicle physics |
| `shop_menu.gd` | Paused shop panel: rows, ammo quantity, focus, cash display, and panel lifecycle | Own prices, transactions, or world state |
| `traffic_car.gd` | Lane-graph driving, turns, signal braking, carjack transition, impact response | Use player input while unoccupied |
| `traffic_director.gd` | First-come-first-served reservations and fixed-time signal phases | Move cars |
| `traffic_signals.gd` | Emissive signal masts and 10 Hz lamp colours | Change signal timing |
| `traffic_debug.gd` | Dormant F3 lane/light/sidewalk/pedestrian overlay | Cost anything while hidden |
| `sidewalk_graph.gd` | Deterministic 3,844-node sidewalk and 3,600-crossing graph, A* paths, slab heights | Own agents or move anything |
| `pedestrian.gd` | Graph routing, seeded destinations/idle, secondary activity choice and local bench/doorway approach, permanent vendor posts with panic return, carried props plus foreground hand props, local avoidance, car collision | Leave the sidewalk graph or block cars/player |
| `pedestrian_activity.gd` | Pure activity kind (including vendor and browse), deterministic roll, rain priority, labels, prop/pose flags, bench and shelter reach | Touch nodes or consume RNG |
| `pedestrian_pose_modifier.gd` | Additive phone/smoke/talk/lean/sit/shelter/vendor/browse bone poses on the imported skeleton, weighted by activity blend | Own walk state or spawn props |
| `mission_manager.gd` | Active definition, checkpoints, failure/retry, markers, rewards, dialogue beats and VO cues, autosave requests | Hardcode mission content |
| `mission_definition.gd` | JSON parsing and schema validation, including dialogue beats and voice cues | Run missions or touch the HUD |
| `mission_catalog.gd` | Ordered authored contracts, unlock/completion state, active catalog id | Run a step, pay a reward, or own the runner |
| `hud.gd` | `CanvasLayer` composition facade: builds the widget tree under `Root`, preserves every public field and method, wires global signals, forwards state | Own game state, layout nodes, or timers |
| `hud_status.gd`, `hud_clock.gd` | Wallet, district heat, and story strip; top-centre clock, weather phase, and view readout | Own game state or arbitrate prompts |
| `hud_objective.gd`, `hud_interaction.gd` | Objective card and interaction prompt, each owning its `PromptManager`; controls hint | Format glyphs, touch game state, or capture input |
| `hud_feed.gd`, `hud_vehicle.gd`, `hud_combat.gd` | Dialogue band and toast; speed, body strip, and radio readout; target strip, weapon/ammo card, reticle, and hitmarker | Read gameplay state directly, capture input, or own the player |
| `hud_vitals.gd`, `hud_damage.gd`, `hud_death.gd` | Health/condition readout; incoming-fire and crash flash; knockout/busted overlay | Own death/respawn state or capture input |
| `prompt_manager.gd` | Pure priority arbitration for one HUD text channel: base line, source-keyed claims, tiers, registration-order ties, freed-owner pruning | Touch nodes, format glyphs, or own game state |
| `title_screen.gd` | Title menu, Continue state from `SaveManager.latest_slot()`, Settings modal, procedural skyline | Own settings, save data, or gameplay |
| `settings_panel.gd` | Shared live audio, camera, and accessibility controls (subtitle size/background, colour-blind cues, reduced motion) and reset | Own settings state or persistence |
| `guided_start.gd` | One-time New Game coach: card, step progression from observed player/mission state, device text, skip, profile file | Move the player, advance the mission, pause, or take focus |
| `city_map.gd` | Shared map projection, city grid, and icon drawing | Read game state or handle input |
| `minimap.gd` | 10 Hz north-up minimap above the health bar | Pause the tree or own mission state |
| `map_screen.gd` | Full-map pause overlay, pan/zoom, legend | Write save data or own mission state |
| `pause_menu.gd` | Pause overlay, slot selection, audio controls | Own audio state or write save files |
| `audio_manager.gd` | Bus volumes, mute, settings persistence | Play sounds or know scenes |
| `camera_settings.gd` | Look sensitivity, invert Y, FOV, settings persistence | Move the camera or know scenes |
| `accessibility_settings.gd` | Subtitle scale/solid background, colour-blind cues, reduced motion, settings persistence | Touch nodes, gameplay state, or save slots |
| `sfx.gd` | One-shot voice pool, positional pool with selectable bus, engine and siren loops, ambient bed lifecycle, sound library | Know gameplay state or scenes |
| `radio.gd` | In-world car stereo, two-station registry, track/ident playlists, power, station cycling, and per-station resume state | Own save state or UI |
| `story_director.gd` | Act schema/validation, chapter and beat progression, narration queue behind contract dialogue, VO cue hook player, story notifications, one-time reward, story save block and legacy reconciliation | Run contracts, start side jobs, own HUD layout, or write files |
| `game_state.gd` | Money, global signals | Reference scene nodes |
| `save_manager.gd` | Slot files, atomic writes, migration, metadata, autosave | Contain gameplay logic |
| `input_setup.gd` | Action registration | Handle gameplay input |
| `input_glyphs.gd` | Active-device tracking, glyph strings, prompt token formatting | Handle gameplay input or scene state |

## Dependency rules

1. **Downward only.** Composition (`main`) may depend on gameplay; gameplay may depend on
   autoloads and the engine; autoloads may not depend on scene nodes.
2. **No sibling spelunking.** Do not `get_node("../../SomeSibling")`. Pass references or use
   groups at the composition root.
3. **Signals for broadcast, calls for ownership.** A child calling its owner is fine; a global
   event uses a signal.
4. **Autoloads are infrastructure.** They may not assume a specific scene is loaded.
5. **One public entry point per system.** `setup()`, `generate()`, `save_game()`, etc.

## Groups

| Group | Members | Used for |
| --- | --- | --- |
| `player` | Player body | Save/load, mission distance |
| `cars` | Drivable cars (parked and carjacked traffic) | Nearest-car lookup on `F`, map vehicle icons |
| `mission` | MissionManager | Save/load, minimap and map objective |
| `safehouse` | Safehouse area | Autosave trigger, map safehouse icon |
| `minimap` | Minimap | HUD-local lookups and tests |
| `shop_menu` | ShopMenu | Paused shop input, pause-menu/contract-desk exclusion |
| `service_points` | ServicePoint instances | Walk-up range, map shop glyphs |
| `map_screen` | MapScreen | Pause/map input coordination |
| `traffic` | Ambient TrafficCar | Soak counters, debug paths |
| `pedestrians` | Pedestrian | Soak counters, debug paths |
| `police` | PoliceOfficer | Tests and future dispatch queries |
| `traffic_director` | TrafficDirector | Signal/debug lookup |
| `traffic_debug` | TrafficDebug | Screenshot and manual debugging |
| `melee_targets` | TrainingDummy and Pedestrian | Melee strike queries and target lookup |
| `gun_fx` | Tracer and impact meshes | Firearm visual checks and cleanup |
| `world` | Ground and buildings | Future queries |

## Signals

| Signal | Emitted by | Consumed by | Payload |
| --- | --- | --- | --- |
| `money_changed` | `GameState` | HUD, mission | `int` new total |
| `toast` | `GameState` | HUD | `String` message |
| `died` | `PlayerController` | `MissionManager` | none |
| `armed_changed` / `ammo_changed` | `FirearmController` | Player, HUD | armed flag; magazine/reserve |
| `hit_landed` | `MeleeController`, `FirearmController` | Player, HUD | target, damage, point (+ headshot for firearms) |
| `cover_selected` / `cover_reached` / `cover_abandoned` / `home_reached` | `CoverAgent` | HUD, tests, future audio | none |
| `heat_changed` / `district_changed` / `heat_cleared` | `PoliceDirector` | HUD, main, tests | district, value, tier; district; none |
| `officer_dispatched` | `PoliceDirector` | Tests, future audio | district, officer |
| `cruiser_dispatched` / `roadblock_deployed` | `PoliceDirector` | Tests, future audio | district, cruiser |
| `purchased` / `interaction_denied` | `ServicePoint` | ShopMenu, tests | service kind, total cost; denial reason |
| `dialogue_line` | `MissionManager` | Tests, future VO routing | speaker, text, cue name |
| `investigation_started` / `investigation_finished` / `patrol_resumed` | `PoliceOfficer` | Tests, future audio | none |
| `player_entered` | `Safehouse` | Main (heat clear), tests | none |

Signals are connected in `_ready` and disconnected automatically when nodes are freed. Do not
connect the same signal twice; guard with `is_connected` if a system re-initialises.

## Collision layers (authoritative)

| Layer name | Bit value | Nodes | Collides with |
| --- | --- | --- | --- |
| World | 1 | Ground, buildings | Everything that masks it |
| Player | 2 | Player | World, drivable cars, traffic, melee targets |
| Vehicles | 4 | Drivable cars | World, player, drivable cars, traffic |
| Traffic | 8 | Ambient traffic | World, player, drivable cars, traffic |
| Pedestrians | 16 | Pedestrian | Drivable cars, traffic |
| Melee targets | 32 | Training dummy (pedestrians use layer 16) | World |
| Cover agents | 64 | Cover trainee | World, drivable cars, traffic |
| Police | 128 | Police officers | World, drivable cars, traffic |
Godot layer checkboxes correspond to bits: layer 1 = value 1, layer 3 = value 4, layer 5 = value
16. Set both `collision_layer` and `collision_mask` explicitly on every physics body.

## Scene ownership and lifetime

- `title.tscn` is the project entry scene; it hosts the title menu, Continue selection, and the
  shared `SettingsPanel` modal, then changes to `main.tscn` for New Game or Continue.
- `main.tscn` is the gameplay root scene. Everything below it dies with it (scene changes free
  the city, player, HUD, and systems).
- `SaveManager` holds the startup-load intent between the two scenes so Continue restores the
  chosen slot only after `main.gd` has wired its groups, and a transient `new_game_start_pending`
  flag so the one-time guided start runs only for title New Game; nothing else crosses the scene
  change. Onboarding completion lives in `user://guided_start.json` outside the save slots.
- `GuidedStart` is a `CanvasLayer` (layer 9) added by `main.gd` after the mission, under the HUD
  (layer 10). It observes the player and mission, never pauses, takes no focus, and finishes by
  writing its profile file.
- The player is instantiated once and never freed during a session.
- Cars are owned by the city generator. The player only holds a reference while driving.
- Mission markers are owned by `MissionManager`, one per step, and freed when a mission restarts.
  Markers hide while a mission is failed or complete.
- `CityStreamer` owns static cells. Cells contain sidewalks, buildings, curbs, streetlights,
  neon, café furniture, and vendor carts only; cars, traffic, pedestrians, signals, police
  officers, and markers are global and survive cell unload/reload.
- HUD is a `CanvasLayer` owned by `main` and persists for the session; the minimap is its child.
  Under its full-rect `Root`, `hud.gd` composes ten widgets in fixed order — `Damage`, `Status`,
  `Objective`, `Clock`, `Vitals`, `Vehicle`, `Combat`, `Interaction`, `Feed`, `Death` — and keeps
  the public fields and methods as aliases/forwards. `hud_objective.gd` owns the objective
  card's `PromptManager` (`hud.objective_manager`) and `hud_interaction.gd` owns the prompt's
  (`hud.prompt_manager`); both widgets format their winning text through `InputGlyphs` on
  change and `device_changed`. See [ADR-0012](../06-adr/0012-hud-composition-facade.md).
  Mission dialogue is a
  transient HUD band above the interact prompt: the runner calls
  `show_dialogue()` with the authored speaker/text, and the optional voice cue plays through the
  runner's `Voice` player from `assets/audio/vo/`. The band owns no dialogue state and clears on a
  line-less beat, failure, or save load.
- `PoliceDirector` and its six `PoliceOfficer` children are global like traffic. They are created
  after the city and player, never streamed, and cleared/reused only through director calls.
  Pursuit cruisers are children of the same director in group `police_cruisers`; they are pooled
  and retired rather than streamed, and never join `traffic` or `cars`.
- `MapScreen` is a separate `CanvasLayer` (layer 15) owned by `main`, below the pause menu
  (layer 20). It pauses the tree while open and refuses to open over the pause menu or phone; the
  pause menu and phone refuse to open over it.
- `ShopMenu` is a `CanvasLayer` (layer 17) shared by all three walk-up services. It builds its
  panel on first use, pauses the tree, releases the mouse, and refuses to open over the pause
  menu, map screen, contract desk, or phone; those layers check `shop_menu` before opening in turn.
  The minimap and full map read `service_points` for their glyphs and do not own shop state.
- `JobLog` is the read-only contract desk `CanvasLayer` (layer 16). It reads the mission runner,
  the three side jobs, the contact book, and `GameState.notifications`; it never accepts work or
  mutates run state. `J` opens it during play and the pause menu exposes the same panel.
- `Phone` is the phone `CanvasLayer` (layer 18). It reuses `JobLog`'s job and contact snapshots,
  the mission catalog, `StoryDirector`, and `GameState.notifications`, and adds a
  contracts/jobs/story/contacts/messages device frame plus a map shortcut. `CONTRACTS` may start
  an available authored contract through `MissionCatalog`; `STORY` is read-only and shows the act
  card, chapters, beats, reward, and epilogue. It never accepts a side job, pays money, or
  mutates a run directly. `P` opens it during play, the pause menu exposes it for controller
  users, and it refuses to stack on the other paused layers.
- `MissionCatalog` is a plain node in group `mission_catalog`. It loads
  `data/missions/catalog.json`, owns the ordered unlock set and completed ids, listens to the
  runner's started/completed signals, and saves a `missions` block. It calls the runner's existing
  `start_mission(path)` entry point; it does not own steps, timers, markers, or rewards.
- `StoryDirector` is a plain node in group `story_director`. It loads and validates
  `data/story/act1.json`, listens to the runner's started/completed signals, owns chapter/beat
  progress and the one-time act reward, queues narrator lines behind the HUD dialogue band, plays
  a matching WAV/OGG cue from `assets/audio/vo/` through its shared `Voice` player when present,
  and saves a `story` block. `SaveManager` calls `begin_restore()` before restoring the catalog and
  either `load_save_data()` or `reconcile_from_catalog()` after the runner settles, so loading a
  save never replays narration, an epilogue, or a reward.
- `ContactBook` is a plain node in group `contact_book`. It listens to `mission_completed` and the
  side-job delivered/collected/expired/failed signals, owns the two saved trust scores, and emits
  `relationship_changed` for UI. It pays no money and starts no work; the job boards remain the
  authority for those.
- Ambient traffic is not shown on either map; only drivable cars in group `cars` are icons.
- Signal masts, pedestrians, and the debug overlay are owned by `CityGenerator` or its children.
  Masts are decorative and have no collision; the overlay is hidden and does no work until `F3`
  enables it. Pedestrians are created after the sidewalk graph finishes building. None of these
  are cell-owned.

## Data and save boundaries

Systems expose two methods for persistence:

```gdscript
func get_save_data() -> Dictionary
func load_save_data(data: Dictionary) -> void
```

`SaveManager` composes the root dictionary and owns versioning, slot files, atomic replacement,
backup recovery, and migration. Systems never write files. Mission saves include the checkpoint,
active step, timer, failure state, and reward-paid flag; the catalog adds a `missions` block with
completed ids and the active contract. Legacy saves without those fields still load. Saves live in
`user://saves/slot_0.json` (autosave) and `slot_1.json`–`slot_3.json` (manual),
with a `.bak` beside each slot. Mission start/completion and safehouse entry request an autosave;
the runner and the safehouse never touch the filesystem. See
[save-system.md](save-system.md).

## Naming and files

- One script per file, file name matches the primary class (`mission_manager.gd`).
- Scenes mirror script paths: `scenes/player/player.tscn` ↔ `scripts/player/player.gd`.
- Domain folders (`player`, `vehicles`, `world`, `ai`, `missions`, `ui`, `autoload`).
- New global behaviour goes in an autoload only if it truly outlives scenes.

## Extension points (planned)

| Need | Extension point |
| --- | --- |
| New mission | Add `game/data/missions/<id>.json` and list it in `catalog.json`; the runner and phone read the catalog — no runner edits |
| New story act | Add `game/data/story/actN.json` in the same schema and point `StoryDirector` at it; the HUD strip, phone `STORY` tab, save block, and reward path read the loaded act — no director rewrites |
| New vehicle class | `VehicleSpec` Resource (mass, speed, grip, model) |
| Streaming | `WorldChunk` scenes + `StreamingManager` in `main` |
| Combat | `melee_controller.gd` + `firearm_controller.gd` over the duck-typed `melee_targets` contract |
| Cover | `CoverQuery` for point selection; `CoverAgent` for behaviour; extend with perception or squad roles |
| Police | `PoliceDirector` heat/dispatch + `PoliceOfficer`/`PoliceCruiser` states; extend with SWAT or aerial support |
| Remapping | Input map persisted in `user://settings.cfg` |
| Localisation | `TranslationServer` + CSV keys |

## Review checklist

- [ ] New dependency follows the downward rule.
- [ ] No hard-coded scene paths outside the composition root.
- [ ] Collision layer/mask documented if changed.
- [ ] Public methods typed.
- [ ] Signal connections cleaned up or scene-lifetime safe.
- [ ] Architecture doc and TDD updated.
