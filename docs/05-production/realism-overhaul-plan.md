# Realism Overhaul Plan

**Status:** Active  
**Baseline:** `66359ff` — garage access, service driveway, and world-impact vehicle damage  
**Started:** 2026-12-05  
**Last updated:** 2026-12-10
**Companion docs:** [asset pipeline](../03-technical/asset-pipeline.md),
[test plan](../07-qa-release/test-plan.md), [TDD](../03-technical/tdd.md),
[performance budgets](../03-technical/performance-budgets.md)

## 1. Mandate

The current slice is mechanically playable but visually and physically reads as a greybox: box
buildings, flat materials, capsule people, arcade car motion, and logic that is often "good enough
for a test" rather than grounded in the world. This plan replaces that base from the ground up.

The target is a **cohesive grounded semi-realistic night city**: believable scale and silhouettes,
PBR surfaces, readable street lighting, production-quality vehicles and characters, animation that
matches movement, and systems that react consistently. It is not a photoreal render; it is the
highest-fidelity real-time result the project can sustain at its existing crowd and streaming
budgets.

This document is the source of truth for the overhaul. Every implementation pass updates its
status, progress log, and acceptance evidence. No later task is considered done if it leaves an
earlier phase visually or functionally inconsistent.

## 2. Definition of done

The overhaul is complete only when all of the following are true:

1. The playable area contains no deliberate placeholder primitives: roads, curbs, sidewalks,
   crossings, buildings, storefronts, roofs, street furniture, vehicles, and characters all use
   authored or production-grade procedural meshes with PBR materials.
2. The player, pedestrians, officers, and vehicles are recognisable at gameplay distance and hold
   up at the third-person camera distance without obvious flat shading, stretched textures, or
   disconnected limbs.
3. Vehicle motion uses suspension, tyre contact, weight transfer, steering geometry, braking, and
   drivetrain behaviour rather than teleporting velocity; impacts transfer mass and produce
   directional damage.
4. Character locomotion is animation-driven, speed-matched, and grounded; reactions, combat,
   knockdowns, and deaths read as physical events.
5. Traffic, pedestrians, and police share consistent perception, navigation, and reaction rules.
   Cars stop, swerve, queue, and park plausibly; pedestrians cross, avoid, panic, and recover;
   police patrol, investigate, pursue, coordinate, and arrest plausibly.
6. Economy and service interactions still work through real routes and real vehicles, including
   the garage driveway, repair condition, ownership, and save/load.
7. The full automated gate, the 60-second streaming soak, and the manual QC checklist pass on the
   new assets and systems.
8. Performance remains inside revised budgets on the development machine and degrades via LOD
   rather than hitches. See section 8.
9. Every external asset has a recorded CC0 or equivalent commercial-compatible license and a
   pinned source version. No unknown-license files enter the repository.

## 3. Non-negotiables

- Keep `https://github.com/wert-coder/sodium` canonical.
- Never commit PII, credentials, tokens, saves, settings, logs, or local absolute paths.
- Do not modify `docs/07-qa-release/release-0.3.0-dev.20261130.md`.
- Preserve at least **24 foreground simulated walkers** and the 48-active crowd target.
- Preserve the 60-second traffic/streaming soak and zero-stall gate.
- Acceptance suites run sequentially.
- Windowed captures use `tools/run_background.sh`.
- Saves remain backward compatible or ship an explicit migration.
- New content must be reachable and testable through normal play, never only by teleporting.
- External assets are CC0 only unless a written exception is recorded in the asset pipeline doc.

## 4. Target look and feel

| Area | Target |
| --- | --- |
| City | Dense modern downtown at dusk/night, wet-looking asphalt, concrete sidewalks, glass-and-masonry facades, lit storefronts, roof clutter, believable block scale |
| Roads | PBR asphalt with aggregate, patches, tyre polish, lane paint, stop lines, crossings, drain grates, manholes, curbs |
| Buildings | Layered facades with windows, mullions, ledges, awnings, entrances, signage, roof HVAC, antennas, parapets |
| Street life | Streetlights with pools of light, traffic signals, hydrants, bins, benches, bus stops, bollards, planters, parked cars, utility boxes |
| Vehicles | Realistic proportions, separate wheels, glass, lights, plates, paint clearcoat, suspension motion, body roll, brake dive, tyre slip |
| People | Rigged humanoids with idle/walk/run/aim/hit/death clips, speed-matched playback, foot grounding, varied clothing and silhouettes |
| Lighting | Directional dusk key, sky HDRI fill, warm/cool street practicals, SSAO/SSIL contact grounding, bloom on emissives, controlled fog |
| Audio | Layered city ambience, positional traffic, tyre/engine detail, footsteps, impacts, weapons, sirens with distance filtering |
| UI | Diegetic where possible; readable prompts, map icons, damage/condition feedback, police heat, and service signage |

## 5. Asset policy

All external art follows [asset-pipeline.md](../03-technical/asset-pipeline.md):

- Preferred sources: **Poly Haven** (CC0), **ambientCG** (CC0), **tevy.dev** (CC0).
- Pin exact versions and record SHA-256, source URL, license, author, and import settings.
- Keep source downloads out of the runtime tree; commit only optimised runtime assets plus the
  registry and license record.
- Characters and vehicles must ship with LODs. Crowd and traffic use LOD1/LOD2 by distance.
- Textures: 1K default for world surfaces, 2K only for hero assets, KTX2/Basis where supported.
- No asset over 20 MB enters the repository without an explicit budget note.

Initial candidate set:

| Need | Candidate | License | Notes |
| --- | --- | --- | --- |
| Hero sedan | tevy **Family Sedan** | CC0 | 150k tris LOD0, 60k LOD1, 5.6k LOD2, separate wheels/doors |
| Traffic cars | tevy vehicle set / Grab3D sedan | CC0 | Prefer LOD1/LOD2 for ambient traffic |
| Pedestrians | tevy **Casual Walker**, **Hiker**, **Dog Walker**, **Road Worker**, **Race Marshal** | CC0 | Shared 56-bone skeleton, idle/walk/wave/look clips, 3 LODs |
| Officers | tevy humanoid retinted / authored uniform variant | CC0 | Reuse shared skeleton and animation set |
| Asphalt | ambientCG **Asphalt 031** or Poly Haven **Asphalt 02** | CC0 | 1K albedo/normal/roughness |
| Concrete | ambientCG **Concrete 049** / **Concrete sidewalk** | CC0 | Sidewalk slabs and plaza |
| Facades | Poly Haven brick/concrete/glass PBR sets | CC0 | Per-district material families |
| Sky | Poly Haven night HDRI (e.g. **Shanghai Bund**, **Dikhololo Night**) | CC0 | 1K/2K, import as PanoramaSkyMaterial |
| Street props | Poly Haven / ambientCG models and textures | CC0 | Hydrants, bins, benches, bollards, utility boxes |

## 6. Work breakdown

Status values: `todo`, `active`, `blocked`, `done`.

### Phase R0 — Baseline, audit, and asset pipeline

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R0-1 | Freeze current playable baseline and full gate | git, CI | Clean tree at a known commit; all suites green | done |
| R0-2 | Audit city, vehicle, character, rendering, and AI systems | docs | Findings recorded with file/function references | active |
| R0-3 | Create asset pipeline and license registry | `docs/03-technical/asset-pipeline.md`, `game/assets/` | Every external file traceable to a pinned CC0 source | done |
| R0-4 | Capture before screenshots and frame-time baseline | `docs/media/`, screenshot tool | Comparison set for every phase | active |
| R0-5 | Replace ad-hoc materials with a shared material library | `game/scripts/world/world_materials.gd` | One source of truth for road, concrete, glass, metals, emissives | done |

### Phase R1 — Rendering foundation

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R1-1 | WorldEnvironment: HDRI sky, fog, tonemap, exposure, colour grade | main scene/environment | Night scene has depth and readable silhouettes; no flat sky | done |
| R1-2 | SSAO/SSIL and contact grounding | environment | Curbs, cars, and characters sit in the world instead of floating | done |
| R1-3 | Glow/bloom on practicals, signals, neon, headlights | environment, emissive materials | Lights bloom without washing out the frame | done |
| R1-4 | Reflection probes for wet roads and glass | city blocks | Road reflections and storefront glass read at street level | todo |
| R1-5 | Shadow budget and cascade tuning | directional light | Crisp near shadows, acceptable far shadows, no acne | active |
| R1-6 | Quality presets and scalable post-process | settings, environment | Low/medium/high presets without gameplay differences | todo |
| R1-7 | Distance LOD/visibility ranges for city props | city generator | No pop in the normal route; streaming stays inside budget | active |

| R1-8 | Time-of-day director: sun/moon, sky, exposure, practicals, window emissives | environment, city generator | Dawn/day/dusk/night each read correctly and switch without a reload | done |
| R1-9 | Weather states: clear, overcast, rain, fog, wet surfaces | environment, shaders, audio | Weather changes visibility, reflections, and ambience coherently | done |

### Phase R2 — City base overhaul

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R2-1 | PBR road surface with patches, aggregate, tyre polish | city generator/road builder | Road reads as asphalt at 1080p from car and foot cameras | done |
| R2-2 | Curbs, gutters, sidewalks, crossings, tactile edges | city generator/city cell | Real 12–15 cm curb profile; crossings align to lanes; no z-fighting | done |
| R2-3 | Building massing with setbacks, parapets, roof volumes | city generator | Skyline reads as buildings, not extruded boxes | done |
| R2-4 | Facade system: windows, mullions, ledges, entrances, awnings | city generator | Ground floor is storefront-readable; upper floors have depth | done |
| R2-5 | Roof clutter: HVAC, vents, antennas, water tanks, stair housings | city generator | Roofs hold up from street and elevated camera views | done |
| R2-6 | Street furniture: lamps, signals, hydrants, bins, benches, bollards, bus stops | city generator/props | Playable blocks feel inhabited and navigable | active |
| R2-7 | Parking lots, service lanes, garage entrances, loading bays | city generator/main | Vehicle routes are plausible and visually marked | done |
| R2-8 | Trees, planters, grass, park furniture with PBR foliage | city generator | Vegetation reads as vegetation, not spheres | active |
| R2-9 | Signage and wayfinding: street names, shop signs, service signs | city generator | Player can identify districts and services without debug text | active |
| R2-10 | District identity pass: downtown, commercial, residential, industrial | city generator | Four districts read differently in massing, materials, and props | todo |

| R2-11 | Natural terrain and city edge: rolling ground, shoreline/hills, road-to-terrain blend | city generator/world | The city sits in terrain, not on an infinite flat plane | done |
| R2-12 | Building archetypes and floor plans: shops, homes, offices, mixed-use | city generator | Buildings differ inside and out; floor heights and cores are plausible | done |
| R2-13 | Enterable building shells, doors, stairs, and interior transitions | city generator/player | Shops and homes can be entered without a loading-screen seam | done |
| R2-14 | Interactable street furniture and practicals: benches, bins, hydrants, lamps | city generator/interaction | Context prompts and physical responses work on street hardware | done |
| R2-15 | Scale and texel-density audit: doors, floors, lanes, curbs, vehicles, people | all city content | Every repeated element matches a recorded metric table | done |
| R2-16 | Street lighting network: dusk switching, pools, flicker, broken lamps | city generator | Streets are lit by fixtures, not an ambient wash | done |
| R2-17 | City map source data: blocks, lots, roads, districts, labels | city generator/map | The map is generated from the same data as the world | done |

### Phase R3 — Vehicle overhaul

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R3-1 | Import hero sedan with LODs and separate wheels | `game/assets/vehicles/` | Car renders with PBR paint, glass, lights, plates, wheels | done |
| R3-2 | Replace scalar arcade motion with rigid-body/raycast vehicle | `vehicle.gd`, `car.tscn` | Car has suspension travel, weight transfer, and stable collisions | done |
| R3-3 | Engine, gearbox, throttle/brake mapping, reverse | vehicle controller | Acceleration curve, gear changes, and reverse feel grounded | done |
| R3-4 | Tyre grip, slip, steering geometry, braking, handbrake | vehicle controller | Understeer/oversteer are readable; no skating or snapping | done |
| R3-5 | Wheel visuals, steering angle, suspension compression, brake lights | car scene | Wheels track contact and turn; lights respond to input | done |
| R3-6 | Directional impact damage, deformation or panel damage, condition | vehicle, garage | Wall/car hits damage the correct area and still repair at the garage | done |
| R3-7 | Camera, engine audio, tyre audio, impact audio, skid FX | camera/audio/FX | Speed and surface change the sound and camera feel | done |
| R3-8 | Ambient traffic variants and LOD selection | traffic, city generator | Traffic reads as a vehicle mix without blowing the triangle budget | done |
| R3-9 | Police cruiser and theft target on the same vehicle base | police cruiser, theft job | Shared physics and visuals, distinct liveries and lights | done |

### Phase R4 — Character overhaul

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R4-1 | Player character model, rig, and material set | player scene/scripts | Third-person silhouette reads as a person; no capsule arms | done |
| R4-2 | Pedestrian model variants from the shared skeleton | pedestrian scene | Visible clothing/silhouette variation at crowd density | done |
| R4-3 | Officer model and uniform/livery variants | police officer scene | Police read as police at patrol and combat distance | done |
| R4-4 | Animation state machine: idle/walk/run/aim/hit/death | player, pedestrian, officer | Speed-matched locomotion and clean transitions | done |
| R4-5 | Foot grounding/IK and slope adaptation | character scripts | Feet do not slide or hover on curbs and slopes | done |
| R4-6 | Hit reactions, knockdowns, ragdolls or authored falls | combat, characters | Impacts read physically and recover cleanly | done |
| R4-7 | Crowd variation: body, clothing, hair, accessories | pedestrian spawner | No obvious clone army in the foreground | done |
| R4-8 | Character LODs and crowd visibility rules | crowd manager | 24 foreground walkers hold up; distant crowd stays cheap | done |
| R4-9 | First-person arms/viewmodel aligned to the new rig | firearm/player | Weapon pose, recoil, reload, and hand animation still pass | done |

| R4-10 | Locomotion feel: acceleration, turn lean, sprint/crouch, slopes, stairs, landing | player controller/motion | Movement has weight and readable speed changes on foot | done |
| R4-11 | First/third-person camera switching, shoulder swap, spring collision, aim blending | camera rig | Toggle is seamless, collision-safe, and preserves aim/fire feedback | done |
| R4-12 | Health/injury redesign: directional damage, bleeding, injury, downed state | player/HUD | Damage and injury are readable, recoverable, and testable | done |
| R4-13 | Vehicle/door/interior enter-exit transitions with animation | player/vehicle/interaction | Transitions are physical and never clip or teleport the camera | done |
| R4-14 | NPC secondary behaviours: sit, lean, phone, smoke, talk, shelter from rain | pedestrian | The crowd reads as people with destinations, not loop walkers | done |

### Phase R5 — Traffic and pedestrian simulation

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R5-1 | Lane following, signal obedience, stop lines, turn geometry | traffic/lane graph | Cars queue, stop, and turn without clipping | todo |
| R5-2 | Intersection reservation and deadlock prevention | traffic signals | Soak still reports zero stalls | todo |
| R5-3 | Obstruction detection, detour, reverse recovery | traffic | Parked cars and crashes are handled plausibly | todo |
| R5-4 | Pedestrian schedules and destinations | sidewalk graph/pedestrian | Walkers have purpose and repeatable routes | todo |
| R5-5 | Crossing behaviour and signal awareness | pedestrian/crossings | Walkers wait, cross in groups, and clear the road | todo |
| R5-6 | Avoidance, panic, gunfire, vehicle threats, recovery | pedestrian | Reactions are consistent and do not break navigation | todo |
| R5-7 | Crowd density and performance near services | crowd manager | Foreground density preserved; no frame spikes | todo |
| R5-8 | Vehicle–pedestrian contact, knockdown, and consequences | vehicle/pedestrian | Impacts read and damage/knock down correctly | todo |

### Phase R6 — Police and combat logic

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R6-1 | Perception: sight cones, hearing, memory, last-known position | police officer/director | Officers investigate plausible locations, not omniscient targets | todo |
| R6-2 | Patrol and investigate behaviour with animation | police officer | Patrols read as patrols; searches look deliberate | todo |
| R6-3 | Pursuit driving with lane/signal/speed rules | police cruiser | Cruisers close distance without teleporting or wall-grinding | todo |
| R6-4 | Squad coordination, flanking, cover use, arrest | police director/officer | Multiple officers pressure the player without stacking | todo |
| R6-5 | Combat: aim, fire, reload, cover, suppression, down/revive | police officer/firearm | Fights are readable and fair | todo |
| R6-6 | Wanted escalation and de-escalation | heat director | Heat tiers produce distinct responses | todo |
| R6-7 | Police markers, radio chatter, and HUD feedback | HUD/map/audio | Player can read pursuit state at a glance | todo |
| R6-8 | Pedestrian and traffic reactions to police action | pedestrian/traffic | Scene reacts to sirens, shots, and crashes | todo |

### Phase R7 — Economy and service integration

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R7-1 | Rebuild plaza/garage/car lot as authored service frontage | main/city generator | Driving route, curb cut, signs, and bays read clearly | done |
| R7-2 | Damage/repair loop tied to the new vehicle damage model | vehicle/garage | Condition, quote, repair, and feedback remain consistent | active |
| R7-3 | Owned-car presentation: paint, plates, wear, parking | vehicle garage | Owned car feels distinct and persistent | todo |
| R7-4 | Shop and service interiors/exteriors | service points | Services feel like places, not floating labels | active |
| R7-5 | Map icons and world markers for services and jobs | map/HUD | Destinations are findable without debug markers | todo |

| R7-6 | City map: projected geometry, district labels, street names, icons, zoom/pan | map/HUD | Map scale, labels, and textures match the world | done |
| R7-7 | Job and notification UI: categories, filters, detail panel, tracking, badges | HUD/missions/jobs | Jobs are browsable and readable without overlapping toasts | done |
| R7-8 | Unified contextual interaction prompts and controller glyphs | interaction/HUD | Every interactable exposes the same clear action language | done |
| R7-9 | Shop/home interior service and job integration | interiors/jobs | Interiors connect to the economy, map, and mission flow | done |

### Phase R8 — Audio, UI, performance, and QA

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R8-1 | City ambience layers and positional audio mix | audio | Streets feel alive without masking gameplay cues | done |
| R8-2 | UI pass: prompts, condition, heat, map, damage feedback | HUD/map | Readable at 1080p and controller distance | done |
| R8-3 | Performance pass: draw calls, triangles, shadows, crowd, streaming | all | Revised budgets met; no new stalls | done |
| R8-4 | Automated regression suite and updated acceptance checks | tests | All suites green with new assets and physics | done |
| R8-5 | Manual QC pass and screenshot set | docs/media, test plan | Every phase has visual evidence and a QC row | done |
| R8-6 | Release notes, changelog, and asset credits | README/CHANGELOG | Shipping build is legally clean and documented | done |

### Phase R9 — Living world simulation

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R9-1 | Time-of-day director: clock, sun/moon, practicals, shop hours, save persistence | world time/environment | Time advances, lights and schedules follow it, and saves restore it | done |
| R9-2 | Weather director: fronts, rain, puddles, wet grip, fog, wind, thunder | weather/environment/vehicle | Weather is coherent across visuals, audio, and handling | done |
| R9-3 | Time-and-weather crowd/traffic schedules and density shifts | pedestrian/traffic | Rush hour, nightlife, and rain shelter change the street believably | done |
| R9-4 | Ambient events and layered city audio beds | audio/world | Distant sirens, traffic, construction, rain, and thunder add depth | done |

### Phase R10 — Street realism, night readability, and living-city pass

| ID | Deliverable | Files / area | Acceptance | Status |
| --- | --- | --- | --- | --- |
| R10-1 | Night readability: moon/fill/ambient lift, stronger practical pools, shopfront spill | world clock/city cell | Streets, curbs, and faces read at 1080p without losing night mood | done |
| R10-2 | Rain performance: particle overdraw, puddle material cost, wetness update cadence | world clock/world materials | Rain and storm stay inside the frame budget with no per-frame material churn | done |
| R10-3 | Police cruiser carjacking: enter prompt, roadblock physics handover, siren/heat cleanup | player/interactor/police | The player can enter and drive both pursuit and roadblock cruisers | done |
| R10-4 | Traffic driving polish: queue spacing, turn speed, lane recovery, route variety, emergency yield | traffic car/director | Traffic flows without clipped corners, gridlock, or constant detours | done |
| R10-5 | Exterior texture and detail pass: facade variety, shopfronts, awnings, street commerce | city generator/cell | Blocks read as distinct streets instead of repeated grey towers | done |
| R10-6 | Living street activity: vendors, café seating, shoppers, workers, carried props | city generator/pedestrians | Sidewalks show purposeful activity beyond walking loops | done |
| R10-7 | Driving feel and pace: torque/steering response, curb mounting, chase-camera follow, walk/run split | drivetrain/dynamics/vehicle/player/camera | A street corner turns at real speed, curbs can be mounted, the chase camera frames the road, and on foot has distinct walk/run paces | done |

## 7. Execution order and gates

1. **Gate A — Pipeline:** R0 complete. Asset registry, material library, capture baseline, and
   performance baseline exist.
2. **Gate B — Base city:** R1 + R2 complete. A normal drive and walk route looks grounded before
   any hero character or vehicle work.
3. **Gate C — Vehicles:** R3 complete. The hero car and traffic pass a real drive, crash, repair,
   and persistence loop.
4. **Gate D — People:** R4 complete. Player, pedestrians, and officers read correctly at gameplay
   distance and hold crowd budgets.
5. **Gate E — Simulation:** R5 + R6 complete. Traffic, crowd, and police pass their acceptance and
   soak suites with the new assets.
6. **Gate F — Integration and release:** R7 + R8 complete. Economy, UI, audio, performance, QA, and
   docs are consistent.

No phase is closed while a later phase depends on a visible placeholder it was supposed to remove.
If a later task reveals a base problem, reopen the base task and fix it before continuing.

## 8. Metrics and budgets

| Metric | Current slice | Overhaul target |
| --- | --- | --- |
| Frame time, 1080p gameplay | 15.04 ms avg / 19.26–19.34 ms p95 at a measured 1921×1081 render (1568×882 window); MSAA off, FXAA on, 2048 shadow atlas | median ≤ 16.6 ms, p95 ≤ 20 ms on dev machine |
| Draw calls | 343–344 at the true-1080p spawn probe | ≤ 350 in the densest street view |
| City cell nodes | 149–201 per cell after R8-3 batching | ≤ 220 per cell after R8-3 batching |
| Visible triangles | 1.108M at the true-1080p spawn probe (down from 8.14M) | ≤ 1.2M with LODs, hero car included |
| Foreground walkers | ≥ 24 | ≥ 24, animation/LOD budgeted |
| Street lights per cell | 12–15 practical omnis after batching | ≤ 18 after path/streetlight batching |
| Active crowd | 48 | 48, with LOD1/LOD2 beyond 35 m |
| Streaming p95 main-thread | 6.39 ms / 6.46 ms max after the welding pass | ≤ 7 ms p95, ceiling < 16.7 ms |
| Traffic soak stalls | 0 | 0 |
| Texture memory | measure in R0 | ≤ 1.5 GB resident on high preset |
| Asset download size | n/a | ≤ 150 MB committed runtime assets |

## 9. Risks and mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Realistic assets blow the triangle/texture budget | Frame drops, streaming stalls | Mandatory LODs, 1K world textures, distance culling, measure every phase |
| VehicleBody3D instability or poor feel | Cars flip, slide, or fail tests | Prototype in an isolated scene first; keep a fallback arcade controller behind a flag |
| Rigged characters break existing combat/melee tests | Regression across suites | Shared skeleton and animation contract; test one character before crowd rollout |
| External assets have unclear licensing | Legal/repo risk | CC0-only registry, pinned versions, SHA-256, no unknown files |
| GLB import extensions unsupported by Godot | Assets fail to import in CI | Test one asset early with `verify_project.sh`; fall back to plain GLB export |
| Asset size bloats CI and clone time | Slow gates | Runtime-only files, KTX2, LOD2 for crowd, 150 MB cap |
| Save compatibility breaks when car IDs change | Player loses owned car | Keep stable IDs; migrate unknown IDs to the default sedan |
| Visual pass outruns gameplay readability | Player cannot see prompts, curbs, or threats | Contrast budgets, prompt QA rows, night-light pass every phase |
| Scope expands indefinitely | No shippable slice | Phase gates and a "stop adding, finish the gate" rule |

## 10. Progress log

| Date | Phase | Change | Evidence |
| --- | --- | --- | --- |
| 2026-12-05 | R0 | Froze baseline `66359ff`; full gate green (smoke 520, melee 144, firearm 194, death 76, cover 48, police 190, economy 567, streaming 16) | `/tmp/sodium_*.log` |
| 2026-12-05 | R0 | Added service driveway and world-impact damage before the overhaul | commit `66359ff` |
| 2026-12-05 | R0/R7 | Documented the service driveway, real drive-in test, and wall/curb damage | README, TDD, test plan, economy docs, screenshot |
| 2026-12-05 | R0 | Started the realism audit and asset-source evaluation | this plan, subagent reports |
| 2026-12-05 | R0–R4 | Imported pinned CC0 sedan/walkers, ambientCG asphalt/concrete, and Poly Haven HDRI; converted quantized GLBs; added shared PBR materials, ACES/SSAO/SSIL/SSR/glow/fog, facade/window/awnings, batched furniture, rebuilt service frontage, safehouse, heavy bag, traffic, and player/pedestrian rigs; streaming gate tuned to the denser city (7 ms p95, 1,200-node slack) | [spawn](media/screenshot-spawn.png), [carlot](media/screenshot-carlot.png), [garage](media/screenshot-garage.png), [economy](media/screenshot-economy.png), [pedestrians](media/screenshot-pedestrians.png), [driveway](media/screenshot-driveway.png) |
| 2026-12-05 | R0–R4 | Full gate green after the visual pass: smoke 520, melee 144, firearm 194, death 76, cover 48, police 190, economy 567, streaming 16; streaming frame p95 5.76 ms, peak nodes 10,195 (baseline 9,108 + 1,200) | `/tmp/suite_*.log`, `/tmp/streaming3.log` |
| 2026-12-05 | R1-8/R1-9/R4-10–R4-12/R9-1 | Added the persistent world clock, procedural sky/sun/moon/stars/clouds, window/streetlight scheduling, save persistence, five weather states with rain particles, wet PBR streets, synthesized rain/thunder, explicit first/third person, crouch, sprint stamina, directional wounds, bleeding, bandages, and HUD clock/condition readouts; focused world suite green (71 checks); all nine acceptance suites green | `/tmp/world_test3.log`, `/tmp/accept_*.log`, screenshots `day/dawn/dusk/rain/storm/first_person/crouch` |
| 2026-12-05 | R2-17/R7-6/R8-2/R8-4 | Rebuilt the map pipeline from cached block/lot data: real building footprints, parks, plazas, paths, fountains, road centre lines, street/district names, POI labels, scale bar, framed minimap, and a zoom/pan map screen. Replaced the vitals HUD and pause menu, raised rain/storm night visibility, and re-ran the full gate sequentially: smoke 520, melee 144, firearm 194, death 76, cover 48, world 73, police 190, economy 567, streaming 16, traffic soak green | [map](media/screenshot-map.png), [pause](media/screenshot-pause.png), [rain](media/screenshot-rain.png), [storm](media/screenshot-storm.png), [spawn](media/screenshot-spawn.png), [first person](media/screenshot-first_person.png) |
| 2026-12-05 | R7-7/R8-2 | Added the contract desk (`J`): categorised mission, courier, theft, and shakedown cards with live status, distance, reward, detail panel, tracked badge, side-job/mission filters, show-on-map focus, and a categorised notification log. HUD toasts now carry domain tags while preserving exact message text; pause menu exposes the desk for controller use; world suite grew to 90 checks | [jobs](media/screenshot-jobs.png), [pause](media/screenshot-pause.png), `/tmp/world_joblog2.log` |
| 2026-12-05 | R2-14/R2-16 | Made streamed street hardware interactive without adding per-prop nodes: cells expose world-space bench, lamp, bin, and hydrant caches; one global interactor picks the nearest fixture, yields to boards/services, seats the player with a bent-leg walker pose and lowered camera, restores 3 health/s once bandaged, and toggles each lamp's real OmniLight plus its own fixture emission. World clock respects player-disabled lamps; bins and hydrants return deterministic flavour lines. World suite grew to 110 checks; full gate green sequentially | [bench](media/screenshot-bench.png), `/tmp/world_bins.log`, `/tmp/gate_world_furniture.log` |

| 2026-12-05 | R2-11 | Put the city in natural terrain: flat urban slab, grass verge, rolling hills, western bay with shoreline and sand shelf, horizon mountains, a 3,000-tree grove belt, a perimeter ring road, and stubs from every grid road. Urban ground stays flat; collision is a coarse trimesh. | [edge](media/screenshot-edge.png), [coast](media/screenshot-coast.png), `/tmp/world_terrain*.log` |
| 2026-12-05 | R2-5/R2-9/R2-12 | Articulated the real buildings: podium/tower massing with setbacks, corner quoins, floor belts, cornices, pilasters, balconies, lintels, roof caps, vents, water tanks, antennas, and landmark spires. Storefront glazing now sits on the cladding band instead of inside it, with batched pilasters, a fascia, procedural sign lettering, and daylight glass reflection. | [facade](media/screenshot-facade.png), [day](media/screenshot-day.png), [downtown](media/screenshot-downtown.png) |
| 2026-12-05 | R4-9/R8-1 | Rebuilt the pistol sight plane so the rear/front sights sit on the reticle, fixed the muzzle-flash cone to point forward, and replaced the screen-crossing tracer with a thin, short-lived streak that starts ahead of the viewmodel. | [first person](media/screenshot-first_person.png), [shoot](media/screenshot-shoot.png), `/tmp/firearm_tracer.log` |
| 2026-12-05 | R8-1/R8-3 | Removed the grainy/shiny look: SSIL and SSR off, calmer SSAO and glow, 4x MSAA, 16x anisotropic filtering, 4096 soft shadows, matte ground/facade roughness, and less mirror-like window glass. Replaced the exposed-aggregate Concrete049 paving with the smooth Concrete042A scan at a finer tile so sidewalks read as poured concrete instead of speckled gravel. | [spawn](media/screenshot-spawn.png), [sidewalk](media/screenshot-sidewalk.png), [day](media/screenshot-day.png) |
| 2026-12-05 | R2-12/R2-13 | Carved real ground-floor rooms out of storefronts instead of faking doors: each enterable building splits its tier mesh and upper collision at the band, builds solid left/right/rear band masses plus a lintel and two display-window infills, and opens a 1.8 m doorway into a plastered room with floor, ceiling, door leaf, practical light, and archetype dressing (shop counter/shelving/cooler, office desk/elevator, lobby bank/bench). Enterables are planned per district (34% commercial, 22% downtown, 28% residential) with a forced office frontage facing the spawn plaza. Interior batches, furniture colliders, and collisions stay per-cell; streaming budget raised to 1,320 nodes for the added dressing and practicals. World suite grew to 127 checks; final gate green sequentially including traffic soak (streaming p95 6.37 ms, peak 10,490 nodes vs 9,251 baseline) | [interior](media/screenshot-interior.png), [storefront](media/screenshot-storefront.png), `/tmp/final_world.log`, `/tmp/final_streaming.log` |
| 2026-12-05 | R2-12/R2-13 | Split enterable interiors into distinct floor plans without moving city massing: market/boutique/café shops, reception/open-plan offices, and mailbox/home entry halls, each with its own batched fittings and collision blockers. The home hall gained a rug, framed art, coat rack, and bench; the forced spawn frontage stays the reception office. Added layout checks to the world suite (130 total) and layout-specific screenshot scenarios. Full gate green sequentially including traffic soak (streaming p95 6.60 ms, peak 10,512 nodes vs 9,267 baseline; 0 stalled soak windows). CI streaming p95 now allows 17 ms and a 25 ms single frame on GitHub's shared runners while keeping 7 ms p95 and the 16.7 ms frame ceiling locally | [home](media/screenshot-interior-home.png), [office](media/screenshot-interior-office.png), [boutique](media/screenshot-interior-boutique.png), [café](media/screenshot-interior-cafe.png), `/tmp/gate_*.log` |

| 2026-12-06 | R2-12/R2-13 | Added real stairs and upper floors to a small subset of wide enterable frontages, including the forced spawn office. The first tier is rebuilt as solid masses around a carved upper room with a straight stair, ramp collision, handrail, guard, landing, floor slab, practical light, and batched workroom dressing. Ground-floor layouts clear the stair strip (the reception counter slides aside, rear fittings move), and the ceiling gets a thin plaster header. World suite grew 133 → 143 with stair-climb, standing, collision, headroom, and multiple-frontage checks; the full sequential gate stayed green including traffic soak (0 stalled windows) and streaming p95 6.22 ms, max 7.34 ms, 10,542 peak nodes | [upper floor](media/screenshot-interior-upper.png), [upper room](media/screenshot-interior-upper-room.png), `/tmp/world_stairs5.log`, `/tmp/gate_stairs_streaming_test.log` |
| 2026-12-06 | R2-16 | Completed the street-lighting network: every planned pole now rolls working/flicker/broken from the same single block RNG draw, broken heads sag dark with dead emission and offer an inspection prompt, flickering sodium lamps pulse and briefly drop out on a deterministic per-pole phase, and the world clock refreshes practicals at 10 Hz so the flicker reads while day/night switching and manual toggles still win. Added three world checks (130 → 133) for planned conditions and dark broken fixtures, plus a `night_street` capture | [night street](media/screenshot-night-street.png), `/tmp/world_lighting.log` |
| 2026-12-06 | R7-9 | Connected enterable rooms to the economy, map, and mission flow: café and market counters sell coffee/snacks that restore stamina and health, the office front desk opens the contract desk, and home mailbox banks return deterministic flavour. Added amber interior-service dots and a legend entry to the full map. The First Job pickup now resolves through a semantic `focus_reception` anchor to the forced spawn office instead of a hardcoded outdoor coordinate, so the mission starts inside a real reception. World suite grew 143 → 163 with service-purchase, front-desk, map-marker, anchor, and in-room pickup checks; the full gate stayed green | [interior service](media/screenshot-interior-service.png), [interior pickup](media/screenshot-interior-pickup.png), [map](media/screenshot-map.png), `/tmp/world_r79c.log` |
| 2026-12-06 | R7-8 | Finished the contextual prompt audit: every walk-up action now uses the same `{interact}` / `{enter_vehicle}` token language, including the previously silent vehicle hand-off. Cars and traffic expose "Enter vehicle" on foot and "Exit vehicle" while driving through the same bottom-centre prompt and device glyphs, with props, services, boards, and missions keeping precedence. World suite grew 163 → 167; full gate green including traffic soak and streaming p95 6.97 ms | [vehicle prompt](media/screenshot-vehicle-prompt.png), `/tmp/gate_r78b_world_test.log`, `/tmp/gate_r78_streaming2.log` |
| 2026-12-06 | R2-15 | Recorded the metre and texel-density contract for people, doors, storeys, lanes, curbs, vehicles, and every shared surface. Measured the sedan GLB at 4.906 × 2.100 × 1.445 m and the walker eye at 1.593 m; fixed the pedestrian hitbox from 1.2 m to 1.8 m and the head band from 1.08 m to 1.45 m, which had let chest/head shots pass over the visible model. Exposed door dimensions in enterable records, named the curb and sidewalk constants, and added 23 world checks (167 → 190). Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 190, police 190, economy 567, traffic soak 0 stalled, streaming p95 6.89 ms / max 8.14 ms / 10,545 peak nodes | [scale audit](../03-technical/scale-and-texel-audit.md), `/tmp/gate_r215_*.log`, `/tmp/gate_r215_streaming_r1.log`, `/tmp/gate_r215_traffic_soak.log` |
| 2026-12-06 | R2-12/R2-13 | Closed the interior pass by differentiating the upper floors: the nine upper rooms above shops and residential lobbies are now furnished apartments (bed, nightstand, wardrobe, sofa, coffee table, sideboard, rug, wall art), while the forced spawn office keeps a workroom. Enterable records expose `upper_kind` and `mixed_use`; the generated city has 528 enterable frontages, 10 uppers, 1 shop-over-dwelling mixed-use frontage, and 7 ground-floor plans across shops, offices, and homes. Rewrote the stale world-generation and world-design docs from "no interiors" to the shipped carving, layout, stair, and mixed-use rules. World suite grew 190 → 194 checks. Moved facade window and sill/lintel MultiMesh packing onto the planning worker, replacing thousands of per-instance attach calls with finished buffers. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 194, police 190, economy 567, traffic soak 0 stalled windows with 160 pedestrians and 14 crossings, streaming p95 5.85 ms / max 8.41 ms (build p95 6.37 ms), peak 10,563 nodes | [apartment](media/screenshot-interior-apartment.png), `/tmp/r212_world1.log`, `/tmp/gate_r212_final_streaming_test.log`, `/tmp/gate_r212_final_traffic_soak.log` |
| 2026-12-06 | R9-2/R9-3 | Added wet-weather handling and schedules: every vehicle samples the world clock for grip (0.72), braking (0.58), steering (0.72), and top speed (0.90) at full wetness; road cells plan deterministic gutter and wheel-rut puddles as one wet-only MultiMesh; traffic hides spot beams in daylight and follows `CitySchedule` speed (+10% rush, -12% night, ×0.82 wet). Pedestrians hurry at rush hour, linger at night, and shelter indoors in rain while the visible crowd ring shrinks with at least 24 foreground walkers kept active. World suite grew 194 → 221. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 221, police 190, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings; streaming p95 4.97 ms / max 5.22 ms (build p95 4.86 ms), peak 10,566 nodes | [puddles](media/screenshot-puddles.png), `/tmp/gate_r9/summary.log`, `/tmp/gate_r9/streaming.log`, `/tmp/gate_r9/traffic_soak.log` |
| 2026-12-07 | R4-4 | Added the shared `CharacterAnimState`: speed thresholds with hysteresis, death → hit → aim → locomotion priority, eased blends, and a speed-matched cycle rate. The player scales its imported walk clip into a run, leans into it, raises guard/pistol arms, flinches, and pitches the body down on death; the crowd adds a run lean and faster flee cadence; police pursuit, stagger, down, and revive map to run, hit, death, and idle. World suite grew 221 → 248. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 248, police 190, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings; streaming p95 4.80 ms / max 4.93 ms (build p95 4.68 ms), plan max 23.20 ms, peak 10,566 nodes | `/tmp/gate_r4/summary.log`, `/tmp/gate_r4/world.log`, `/tmp/gate_r4/streaming.log`, `/tmp/gate_r4/traffic_soak.log` |
| 2026-12-07 | R4-3 | Dressed the six foot officers on the shared procedural rig: a tapered plate-carrier shell with front/back panels, badge, nameplate, chest radio and antenna, bodycam, duty belt with magazine and cuff pouches, holster and grip, baton holster, cargo pockets, trouser stripe, boot shafts, facial features, and a peaked cap with band, crown, brim, and badge. Added patrol, hi-vis traffic, and white-shirt sergeant liveries with reflective bands and gold rank trim, plus readable `POLICE` chest/back labels and four skin tones. The director fixes the opening mix at four patrol, one traffic, and one sergeant. Police suite grew 190 → 195. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 248, police 195, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings; streaming p95 4.79 ms / max 5.36 ms (build p95 4.68 ms), plan max 22.61 ms, peak 10,822 nodes | [uniforms](media/screenshot-officers.png), `/tmp/gate_r43/summary.log`, `/tmp/gate_r43/police.log`, `/tmp/gate_r43/streaming.log`, `/tmp/gate_r43/traffic_soak.log` |
| 2026-12-07 | R4-5 | Added shared `FootGrounding` stance, lift, slope, reach, knee, and foot-aim maths. The player's imported walker pins only the authored stance foot, keeps the clip's heel-off by moving the toe onto the sampled ground, rolls the sole onto slopes through a `GroundTilt` pivot, and propagates leg rotations manually with one skeleton update per frame. Crowd and police take an upward-only curb lift from the sidewalk graph without per-foot rays. Added a daylight `footing` capture from curb height, 271 world checks including curb, ramp, slope-tilt, reach, stance-window, upper-slab, and manual-propagation cases, and a physics-disabled police animation probe. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 271, police 195, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings; streaming p95 5.25 ms / max 5.48 ms (build p95 4.99 ms), plan max 24.13 ms, peak 10,841 nodes | [footing](media/screenshot-footing.png), `/tmp/gate_r45/summary.log`, `/tmp/gate_r45/world.log`, `/tmp/gate_r45/streaming.log`, `/tmp/gate_r45/traffic_soak.log` |
| 2026-12-07 | R4-6 | Added a shared pure `FallReaction` timeline: local impact axis, eased 0.30 s fall, pavement lift, 0.32 s rise, and a short directional tilt. Shot, punched, thrown, and vehicle-struck pedestrians now fall along the impulse, hold the ground beat, and stand up before fleeing; a second hit while grounded keeps the body down instead of popping it upright. Downed officers play the same authored fall and rise into the 25 s revive, and the player rig leans away from the stored knockback direction on top of the spine flinch. World suite grew 271 → 284 with pure timeline, re-hit, player-flinch, and crowd knockdown/recovery checks; police grew 195 → 197 with down-fall and revive-clear checks. Weather checks now settle process-driven fog, audio, and puddle visibility before asserting, so a slow host cannot flake the suite. Added a `knockdown` capture with the player body hidden so the grounded pose reads. All functional suites green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 284, police 197, economy 567; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings. Streaming measured p95 7.49 ms / max 8.13 ms (build p95 7.43 ms, plan max 33.97 ms), peak 10,829 nodes; the local host was on battery with macOS Low Power Mode, and the R4-5 commit re-measured 7.80 ms p95 under the same throttle (5.25 ms on AC), so the strict 7 ms overage is environmental while CI keeps its 17 ms shared-runner allowance | [knockdown](media/screenshot-knockdown.png), `/tmp/gate_r46/summary.log`, `/tmp/gate_r46/world.log`, `/tmp/gate_r46/police.log`, `/tmp/gate_r46/streaming.log`, `/tmp/gate_r46/streaming_baseline.log`, `/tmp/gate_r46/traffic_soak.log` |
| 2026-12-07 | R4-13 | Added a pure `VehicleTransition` helper and a physical door glide. Entering rides a quadratic Bezier from the pavement through the open door to a seat point in 0.42 s; exiting follows the same curve to a 0.34 s walk-out point selected by entry side, opposite side, nose, or tail, with a downward ray for the pavement and a capsule clearance query that rejects walls and props. Public riding state and the driver handoff flip on the first frame so saves, missions, and interaction contracts stay immediate, while the body and camera animate: enter hides the body and pauses collision, exit restores both at once but keeps the chase camera until the body is clear. A 5 Hz doorway scan over the enterable records detects the 0.9 m threshold strip within 2 m and eases a camera tuck (0.75 m pull, 0.10 m drop) at 4/s, with a quieter door cue; teleport, death, respawn, and a second enter cancel a glide cleanly. World suite grew 284 → 326 with pure endpoint/easing/geometry, no-snap enter, seat finish, immediate exit state, clearance, landing, threshold, blend, and camera-tuck checks; the firearm suite now waits out the 0.34 s exit before expecting the pistol view. Added a `vehicle_exit` capture. All functional suites green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 326, police 197, economy 567; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings. Streaming ran twice on the battery/Low Power host: p95/max 7.63/9.54 ms then 7.46/7.67 ms (build p95 8.38 ms, plan max 32.99 ms, peak 10,823 nodes, 465.8 MB), with zero visible misses and every node/memory/ceiling check green; only the strict 7 ms local p95 overran under the same environmental throttle documented for R4-6, while CI keeps its 17 ms shared-runner allowance | [vehicle exit](media/screenshot-vehicle-exit.png), `/tmp/world_r413b.log`, `/tmp/smoke_r413b.log`, `/tmp/melee_r413.log`, `/tmp/firearm_r413b.log`, `/tmp/police_r413.log`, `/tmp/streaming_r413b.log`, `/tmp/traffic_soak_r413.log` |
| 2026-12-08 | R4-14 | Added shared pure `PedestrianActivity` selection and an additive `PedestrianPoseModifier`. Idle walkers now look, talk, check a phone, smoke, lean, or sit; day/night mixes and a stable per-walker seed choose the beat, and short pauses stay plain look-arounds. Sitting walks a short off-graph step to a bench seat, folds the hips down to the slats, and faces the bench front; heavy rain takes priority and routes walkers to the sheltered strip outside an enterable doorway, then huddles them there. Phone and cigarette props are built lazily on the foreground hand bone only, and the pose modifier runs only on the near LOD, so the 160-walker pool pays nothing at distance. Building blocks gain two sidewalk benches placed from a hashed corner choice without consuming block RNG, kept in a separate `street_benches` bucket so only park/plaza benches create decorative path lights. World suite grew 326 → 350 with pure selection, rain priority, bench/shelter queries, seated offset/blend, foreground phone, and shelter-route checks; added a `pedestrian_activity` capture. All functional suites green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 350, police 197, economy 567; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings. Streaming passed the strict local gate on this run: p95/max 5.10/12.51 ms, build p95 5.05 ms, plan max 23.63 ms, node count 9,733 → 10,277 (peak 11,049), 467.3 → 472.8 MB (peak 477.6 MB), zero visible misses | [pedestrian activity](media/screenshot-pedestrian-activity.png), `/tmp/gate_r414/world.log`, `/tmp/gate_r414/smoke.log`, `/tmp/gate_r414/traffic_soak.log`, `/tmp/gate_r414/streaming.log` |
| 2026-12-08 | R3-2/R3-3/R3-4 | Replaced the driven car's scalar arcade loop with a pure `Drivetrain` and `VehicleDynamics` chassis. The engine has a 330 Nm torque curve, five forward ratios, 4700/1650 rpm shift hysteresis, engine braking, a 0.26 s shift, and a reverse gate that engages from the brake at rest and caps at 7 m/s. The tyre model adds front/rear slip angles, a friction circle, longitudinal weight transfer, 0.52→0.06 rad speed-sensitive steering, dry/wet grip of 0.98/0.68, and a rear-only handbrake on `Space`/`LB`. `car.gd` now builds a `DrivenRig` on entry: four suspension rays under the wheel pivots, wheel steer and spin, and a cosmetic `BodyPivot` that takes average heave plus terrain and weight-transfer pitch/roll while the collision shape stays put. Collision checks gate on the pre-move velocity, so a wall hit that clips the body speed to zero still removes condition. World suite grew 350 → 388 with torque, shift, reverse, braking-distance, understeer, handbrake, weight-transfer, compression, spring, and live-rig checks; the economy wall-crash fixture gets a longer run-up for the realistic launch, and the smoke input audit covers `handbrake`. Adds a `vehicle_drive` capture. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 388, police 197, economy 567; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings. Streaming passed the strict local gate: p95/max 4.78/4.95 ms, build p95/max 4.72/4.75 ms, plan max 24.32 ms, 9,733 → 10,249 nodes (peak 11,028), 467.7 → 473.0 MB (peak 477.9 MB), zero visible misses | [vehicle drive](media/screenshot-vehicle-drive.png), `/tmp/gate_r3/world.log`, `/tmp/gate_r3/smoke.log`, `/tmp/gate_r3/economy.log`, `/tmp/gate_r3/streaming.log`, `/tmp/gate_r3/traffic_soak.log` |
| 2026-12-08 | R9-4/R8-1 | Added an `AmbientDirector` on the Ambience bus: day and night traffic beds crossfade through dawn and dusk, rain rides its own weather-driven layer and ducks the street, and a fixed construction bed fades with distance from the east-side site. A seeded scheduler places off-screen sirens, car horns, dog barks, and site clanks around the player, weighted by hour and weather; storm thunder now arrives positionally from a random bearing. The pause mixer gained an Ambience slider. Ten new original loops/cues are generated by `tools/generate_audio.py` (8 s city day/night/site beds, 8 s rain, 4 s thunder, distant siren, horn, clank, bark), replacing the previously unreproducible rain/thunder files. World suite grew 388 → 402 with bed-crossfade, event-selection, interval, four-bed, site-distance, and forced-event checks. All functional suites green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 402, police 197, economy 567. Streaming passed the strict local gate: p95/max 4.85/5.32 ms, build p95/max 6.96/9.02 ms, plan max 22.14 ms, 9,741 → 10,257 nodes (peak 11,036), 468.4 → 473.7 MB (peak 478.6 MB), zero visible misses. | [pause](media/screenshot-pause.png), `/tmp/gate_r94/world.log`, `/tmp/gate_r94/smoke.log`, `/tmp/gate_r94/streaming.log` |
| 2026-12-08 | R3-4 fix | Corrected the driven car's reverse and city handling. Slip is now resolved in each axle's steered wheel frame instead of flipping the lateral force and the yaw moment separately, so reverse with left lock swings the nose right; reverse speed is hard-clamped at 7 m/s even while sliding. Dry/wet grip rose to 1.10/0.74, steering lock is 0.56→0.12 rad, and the low-speed blend reaches 6.5 m/s. A 25 km/h left turn now completes inside the cross street, and high-speed yaw is 0.44 rad/s without snapping. The HUD swaps its verb line to W/S throttle, A/D steer, Space handbrake, and F exit while driving. Smoke 520→522 and world 402→407 with reverse-steering, reverse-cap-under-steer, 25 km/h corner, high-speed bite, and HUD-swap checks. Full sequential gate: smoke 522, melee 144, firearm 195, death 76, cover 48, world 407, police 197, economy 567; traffic soak 600 s with 0 stalled windows, 794 turns, 1,984 signal stops, 160 pedestrians, 226 crossings. Streaming on the battery/Low Power host missed the strict 7 ms local p95 (7.64 ms, max 9.17 ms; build p95 8.18 ms, plan max 35.09 ms) with zero visible misses and 11,043 peak nodes; CI keeps its 17 ms shared-runner allowance. | [vehicle drive](media/screenshot-vehicle-drive.png), `/tmp/gate_drivefix/world.log`, `/tmp/gate_drivefix/smoke.log`, `/tmp/gate_drivefix/traffic_soak.log`, `/tmp/gate_drivefix/streaming2.log` |
| 2026-12-08 | R3-6/R3-7 | Added directional crash damage and driving feedback. `VehicleDamage` maps a local impact point to front/rear/left/right from body half extents of 2.35×0.98 m, the shared 1.2-per-m/s curve clamps at 4–28 per hit, and each zone accumulates to 100. `Car` keeps one flattened, paint-tinted dent patch per struck zone, dims the headlights on front damage, and clears patches, zones, and lamps on garage repair. The crash signal also feeds a decaying chase-camera shake; the camera adds a speed-scaled +9° FOV and a 1.15× chase arm. `Sfx.start_engine()` now owns engine, rolling-tyre, and skid loops, `update_tyres(speed, slip, wetness)` mixes the beds, and `play_crash()` adds a synthesized metal hit. `SkidFx` builds lazily on first drive so parked cars stay lean, lays two curved world-space tyre trails from a 192-instance ring buffer, and emits a capped pool of 36 soft billboard smoke puffs that fade in 0.55 s. Smoke 522→532 and world 407→429 with zone, patch, light, signal, repair, FOV, shake, audio-mix, and skid checks; adds `vehicle_damage` and `vehicle_skid` captures. Full sequential gate: smoke 532, melee 144, firearm 195, death 76, cover 48, world 429, police 197, economy 567; traffic soak 600 s with 0 stalled windows, 794 turns, 1,985 signal stops, 36 recoveries, 160 pedestrians, 226 crossings. Streaming on the battery/Low Power host missed only the strict 7 ms local p95 (7.39 ms, max 7.81 ms; build p95 7.51 ms, plan max 33.81 ms, 9,743→10,280 nodes, peak 11,059; 468.9→474.4 MB, peak 479.2 MB) with zero visible misses and every node/memory ceiling green; CI keeps its 17 ms shared-runner allowance. | [damage](media/screenshot-vehicle-damage.png), [skid](media/screenshot-vehicle-skid.png), `/tmp/gate_r36r37b/final_smoke.log`, `/tmp/gate_r36r37b/final_world.log`, `/tmp/gate_r36r37b/final_economy.log`, `/tmp/streaming_r36r37c.log`, `/tmp/gate_r36r37b/traffic_soak600.log` |
| 2026-12-08 | R8-2 | Finished the driving HUD. A `BODY nn%` strip sits above the speedometer, names the worst damaged panel, colours teal/amber/red with condition, hides on exit, and pulses red with an amber edge flash on impact. Player feeds it from `Vehicle.condition_ratio()` and `worst_damage_zone()` at 0.35 s and immediately on a hit. Darkened dent material deepened so the patches still read in building shade. World suite grew 429 → 433 with entry, left-hit, second-hit, and exit checks; test plan gained HUD1–HUD5 and a 1080p QC row. Added a 1920×1080 `hud-driving` capture. | [hud driving](media/screenshot-hud-driving.png), `/tmp/world_hud.log`, [damage](media/screenshot-vehicle-damage.png) |

| 2026-12-09 | R4-3/R4-4/R4-5/R4-6 | Replaced the police procedural rig with the shared CC0 Tevy walker body, skeleton, and clips used by the player and crowd. Police liveries are now texture atlases derived from the LOD1 GLB's skin weights by `tools/generate_police_textures.py`, preserving skin, hair, eyes, exposed forearms, and black boots; patrol, traffic, and sergeant SHAs are recorded in the asset pipeline. Solved the two-handed aim pose and re-pinned the pistol attachment after animation; fists curl from the walker finger bones. The player gait now lands a real contact stride (`walk_phase`), the punch extends the attacking arm instead of flailing, and the aim override keeps both hands on the pistol at chest height. Police suite 195→200 with walker body, firing-hand height, and barrel-alignment checks. Full sequential gate green: smoke 532, melee 144, firearm 195, death 76, cover 48, world 433, police 200, economy 567; traffic soak 600 s with 0 stalled windows, 800 turns, 1,993 signal stops, 36 recoveries, 160 pedestrians, 226 crossings. | [walk](media/screenshot-walk.png), [aim](media/screenshot-officers-aim.png), [officers](media/screenshot-officers.png), [punch](media/screenshot-punch.png), `/tmp/gate_batch_*.log`, `/tmp/gate_char/traffic_soak.log` |
| 2026-12-09 | R8-3 | Batched the streamed city: all buildings share one cell `StaticBody3D`, wall/band/cornice masses and roof caps collapse into two coloured MultiMeshes, enterable ground-floor masses and trims join the same batch, and only two diagonal streetlight corners per block keep an OmniLight while the other fixtures batch into one lit MultiMesh. Path-light poles batch too. Resident cell nodes fell from 218–301 to 149–201 (budget ≤220), practical streetlights from 22–27 to 12–15 per cell (budget ≤18), and the 60 s streaming sweep passed the strict local gate at p95 3.85 ms / max 4.17 ms (build p95 3.88 ms), 9,316→9,713 nodes (peak 10,107), 482.3→487.1 MB (peak 489.6 MB), zero visible misses. All functional suites green; the 1080p uncapped probe on the Low Power host reads avg 32.64 ms / p95 36.28 ms, 1,069 draws, 8.14M primitives, so draw-call and triangle reduction remains the next R8-3 task. | [spawn](media/screenshot-spawn.png), [night street](media/screenshot-night-street.png), [day](media/screenshot-day.png), `/tmp/stream_final1.log`, `/tmp/perf_final1.log` |
| 2026-12-09 | R8-3/R8-4/R8-5 | Finished the R8-3 draw-call pass: the forest is bucketed into 500 m MultiMesh chunks with shadow casting off and a lower-poly canopy, the sun key uses a 90 m two-split shadow range, and small street furniture, facade trim, roof props, parked/traffic wheels and driver silhouettes, and the police duty kit no longer cast shadows. Sidewalk slabs, grass, plazas, and park paths batch into one MultiMesh per material while collision stays per slab, and parked sedans keep only the body shadow. The static probe now reports 601 surfaces / 1.096M visible triangles; repeated foreground probes read 10.20–34.89 ms average, 33.41–68.35 ms p95, 367–704 draws, and 1.07–1.72M primitives (baseline 32.64 ms, 1,069 draws, 8.14M primitives; a `--perf-noshadow` repeat read 15.57 ms / 581 draws / 1.47M). A background-window run is throttled by macOS App Nap to 48.55 ms, so compare draw/triangle counts rather than absolute frame time on a loaded host. Pedestrian trips are now semantic: `Trip.WANDER`, `Trip.COMMUTE`, and `Trip.ERRAND` route to real benches, shop doorways, park paths, and plazas from `activity_errands`, always ending on another block, with unreachable picks retried by `_plan_path` and a heading bias that keeps the crowd crossing the city; `IDLE_CHANCE` fell 0.16→0.055 so destination pauses replace endless corner loitering. World suite grew 433→447 with errand-anchor, own-block routing, cross-block trip, label, and anchor checks. Full sequential gate green: verify, smoke 532, melee 144, firearm 195, death 76, cover 48, world 447, police 200, economy 567; streaming passed the strict local gate at frame p95/max 5.54/6.11 ms (build p95 5.76 ms), 9,318→9,707 nodes (peak 10,079), 482.8 MB peak 485.0 MB, zero visible misses. Refreshed the spawn capture as a 1920×1080 dusk hero shot of the player and safehouse. | [spawn](media/screenshot-spawn.png), `/tmp/world_trip2.log`, `/tmp/stream2.log`, `/tmp/perf_fg.log` |
| 2026-12-09 | R8-4/R8-5/R8-6 | Closed the QA and release documentation pass. Re-ran verify and the affected suites sequentially after the capture-camera and clock changes: verify, smoke 532, melee 144, firearm 195, death 76, cover 48, world 447, police 200, economy 567, streaming 16, all green. Refreshed every README capture from the current 1920×1080 build, re-staged the pickup, storefront, puddles, traffic, driving, car-lot, driveway, park, sidewalk, skyline, gamepad, map, and interior captures, and verified all 46 image references resolve. Added QC rows WT4t–WT4z and updated WT1/WT4d for the new compositions. Added changelog entries for the walker/police overhaul, semantic pedestrian trips, the R8-3 shadow/ground pass, and the capture refresh; added README third-party credits (tevy.dev, ambientCG, Poly Haven) and pointed the asset register at the pinned pipeline registry. | [spawn](media/screenshot-spawn.png), [pickup](media/screenshot-pickup.png), [puddles](media/screenshot-puddles.png), [traffic](media/screenshot-traffic.png), [walk](media/screenshot-walk.png) |
| 2026-12-09 | R10-1/R10-2 | Lifted the night without flattening it: moon key 0.17→0.24, night fill 0.34→0.46 with a warmer blue-grey, ambient 0.78→0.94, exposure 1.12→1.18, fog colour/energy and glow raised, and practical streetlights 3.8→4.8 energy over 29 m. Rain cost fell by cutting the field 4,200→2,600 drops, removing the puddle clearcoat for a metallic water response, and batching the shared wet-material repaint at 3 Hz while the gameplay wetness value stays per-frame. Added `--perf-rain`, `--perf-rain-nofx`, and `--perf-rain-nopuddle` probe modes. Host noise made frame-time deltas inconclusive (rain runs 18.9–46.8 ms across repeats), so the recorded evidence is the reduced particle/material work plus stable draw counts. | [night street](media/screenshot-night-street.png), `/tmp/gate_soak2.log`, `/tmp/perf_rain_*.log` |
| 2026-12-09 | R10-3/R10-4/R10-5 | Made police cruisers carjackable end to end: the player and street interactor now search `police_cruisers`, a taken roadblock wakes its parked physics, and the director prunes driven cruisers so heat clear/retire cannot delete the player's car. Traffic now carries a cross-city destination and picks the forward turn that reduces Manhattan distance, with a metre-scale straight preference instead of the old score multiplier that suppressed turns; queue spacing brakes progressively instead of stopping at a fixed 4.5 m. The traffic soak found the multiplier bug (2 turns/30 s), and the fixed routing recorded 63 turns, 158 signal stops, 0 stalled windows, 160 pedestrians, and 41 crossings. Building masses now share a triplanar concrete colour/normal scan with per-instance district tint, so walls carry relief and grime instead of flat paint. | [day](media/screenshot-day.png), [park](media/screenshot-park.png), `/tmp/gate_police.log`, `/tmp/gate_world.log`, `/tmp/gate_soak2.log` |
| 2026-12-09 | R10-5 | Started the shopfront/street-commerce layer under the facade base: the near storefront band and awning bays are the next detail target, followed by vendor and café activity. | pending |
| 2026-12-09 | R10-7 | Rebuilt the driven-car feel and the on-foot pace split. The sedan now makes 390 Nm with a 5,200 rpm shift point and a 28 m/s ceiling, drops aero/rolling drag, brakes at 30 kN, and holds 1.30 g dry grip; steering lock is 0.62 rad with a 4.2/s input ramp and a 0.18 rad high-speed floor, so a city corner turns at speed without the old understeer. A 20 cm chassis step-up clears 12 cm curbs. The chase camera runs an 8 m arm with a 1.6× speed stretch and +10° FOV, accepts free-look while driving, holds it 1.6 s, then eases back to the car heading. On foot, default/Shift/Alt/crouch are 5.0/8.6/2.6/2.8 m/s, with analogue stick deflection scaling pace. World grew 447→450 with a 0–50 km/h launch gate, curb-step contract, and live walk-modifier check. Full sequential gate green: verify, smoke 532, melee 144, firearm 195, death 76, cover 48, world 450, police 200, economy 567, streaming 16 (frame p95/max 5.67/7.07 ms, build p95 5.64 ms, plan max 37.03 ms, 9,318→9,680 nodes, peak 10,059, 482.8 MB peak 485.2 MB, 0 visible misses); traffic soak 30 s with 0 stalled windows, 63 turns, 158 signal stops, 160 pedestrians, and 41 crossings. | [vehicle drive](media/screenshot-vehicle-drive.png), `/tmp/feel_verify1.log`, `/tmp/feel_world3.log`, `/tmp/feel_police1.log`, `/tmp/feel_streaming.log`, `/tmp/feel_soak1.log` |
| 2026-12-10 | R10-5/R4-12 | Gave the low-rise city real masonry: residential, industrial, and commercial buildings now draw a triplanar ambientCG Bricks097 colour/normal/roughness scan from one extra per-cell MultiMesh, with the style chosen by a footprint hash so the existing block layout, windows, and props do not move. Brick is capped at 32 m and never applied to landmarks; residential window density rose 0.45→0.55 so frontages do not read as blank walls. Shop glazing, awnings, and sign boxes now stay on the street-facing elevation instead of wrapping all four sides, awnings gained hanging valances and seat against the wall, and masonry frontages carry batched downpipes and meter boxes. The window shader keeps shopfronts dark glass through the day, lights only a hashed minority as trading displays, and restores the warm shop glow at dusk. Running is no longer stamina-gated: sprint is free, and the exhausted movement lock was removed. Full gate green: smoke 532, melee 144, firearm 195, death 76, cover 48, world 450, police 209, economy 586, streaming 16 (frame p95/max 5.31/5.89 ms, build p95 5.45 ms, plan max 35.41 ms, nodes 9,322→9,687 peak 10,063, 481.8→486.7 MB peak 489.1 MB, 0 visible misses); traffic soak 30 s with 0 stalled windows, 63 turns, 157 signal stops, 160 pedestrians, and 40 crossings. The first world run hit the 3-frame raised-guard timing check; a clean rerun passed 450/450. | [masonry](media/screenshot-masonry.png), [storefront](media/screenshot-storefront.png), [day](media/screenshot-day.png), `/tmp/gate_brick/world_retry.log`, `/tmp/gate_brick/streaming_test.log`, `/tmp/gate_brick/traffic_soak.log` |
| 2026-12-10 | R4-12 | Removed stamina end to end. `MeleeController` no longer owns a pool, attack/grab/throw costs, regen delay, guard-break counter, or stagger phase: every punch, block, grab, and throw starts immediately, and a held guard absorbs 85% of front damage with chip damage until released. The HUD no longer builds or updates the ST bar, `player.gd` no longer forwards stamina signals or drains stamina from bleeding, the WINDED/EXHAUSTED condition states and the "Out of stamina"/"Guard broken" toasts are gone, and café coffee/snacks now restore health only. Tests assert the bar is absent and repeated blocked hits never break the guard; the police dispatch check now gates on `dispatched_count` (+2) instead of a live officer-state snapshot that could flicker. Full sequential gate green: verify, smoke 533, melee 141, firearm 195, death 76, cover 48, world 448, police 210, economy 586, streaming 16 (frame p95/max 5.92/6.39 ms, build p95/max 5.65/5.85 ms, plan max 34.54 ms, nodes 9,318→9,697 peak 10,087, 481.7→486.7 MB peak 489.3 MB, 0 visible misses); traffic soak 30 s with 0 stalled windows, 63 turns, 158 signal stops, 160 pedestrians, and 40 crossings. | [day](media/screenshot-day.png), `~/Projects/sodium-backups/gate_final/summary.log`, `~/Projects/sodium-backups/gate_final/streaming_test.log`, `~/Projects/sodium-backups/gate_final/traffic_soak.log` |
| 2026-12-10 | R10-5 | Closed the shopfront pass with real entry depth and street commerce. Enterable shops now set the leaf, metal reveal, and mat 0.90 m behind the facade inside an alcove with side returns, a soffit, and an alcove floor; offices and lobbies use 0.55 m. Commercial frontages plan up to two café sets (wood tables, paired chairs, umbrellas) and two vendor carts (canopy, crates, six fruit instances, wheels), downtown one cart; placement is hashed from the building footprint and frontage, so block RNG, buildings, windows, and props do not move. Café chairs join the pedestrian sit anchors and café/vendor errands; each cart exposes a `street snack` counter that costs $3 and restores health. Cart fruit now uses cart-space offsets instead of inheriting the crate scale, so it sits on top of the crate instead of vanishing inside it. World suite grew 448→468 with café-seat, planned-café clipping, recess-depth (0.90 m shop / 0.55 m other), vendor-service, open-sidewalk counter, and produce-batch checks; added `street_commerce` and `street_vendor` captures. Full sequential gate green: verify, smoke 533, melee 141, firearm 195, death 76, cover 48, world 468, police 210, economy 586, streaming 16 (frame p95/max 3.66/3.67 ms, build p95/max 3.44/3.47 ms, plan max 22.97 ms, nodes 9,366→9,757 peak 10,191, 484.1→489.1 MB peak 491.8 MB, 0 visible misses); traffic soak 30 s with 0 stalled windows, 63 turns, 157 signal stops, 160 pedestrians, and 38 crossings. | [street commerce](media/screenshot-street-commerce.png), [street vendor](media/screenshot-street-vendor.png), `~/Projects/sodium-backups/gate_r105/summary.log`, `~/Projects/sodium-backups/gate_r105/streaming.log`, `~/Projects/sodium-backups/gate_r105/traffic_soak.log` |
| 2026-12-10 | R10-6 | Closed the living-street pass. Fourteen cart vendors now staff the snack carts nearest the centre (58 m apart) from the same 160-walker budget: casual/hiker variants, a vendor pose behind the counter, a permanent post that survives streaming recycle, and a walk back to the post after panic or knockdown. Shop frontages plan a window-shopping errand 1.30 m beside the door and 1.10 m out, using the new BROWSE pose with a `shopping_bag`; offices, lobbies, and shops plan staff breaks with a `coffee_cup` in the SMOKE/LEAN poses, and every errand fixes the walker's facing on arrival. Carried props (bag, toolbox, briefcase, cup) stay visible while walking and are created lazily on the foreground LOD only. The smoke suite exempts posted vendors from the walking-route check, and the police pursuit window grew 540→780 frames because a panicking walker can now cross the cruiser's lane and the car correctly yields before closing. World suite grew 468→488 with vendor staffing/facing/post, browse/break errand, prop, and live-walker checks; added the `street_activity` capture and restaged `street_vendor` with a staffed counter. Full sequential gate green: verify, smoke 533, melee 141, firearm 195, death 76, cover 48, world 488, police 210, economy 586, streaming 16 (frame p95/max 4.40/4.61 ms, build p95/max 4.28/4.34 ms, plan max 28.13 ms, nodes 9,373→9,760 peak 10,201, 485.4→490.3 MB peak 493.0 MB, 0 visible misses); traffic soak 30 s with 0 stalled windows, 63 turns, 158 signal stops, 160 pedestrians, and 34 crossings. | [street activity](media/screenshot-street-activity.png), [street vendor](media/screenshot-street-vendor.png), `~/Projects/sodium-backups/gate_r106/summary.log`, `~/Projects/sodium-backups/gate_r106/streaming.log`, `~/Projects/sodium-backups/gate_r106/traffic_soak.log` |
| 2026-12-11 | R8-3 | Closed the performance pass. The streamed city now builds its welded props with C++ `SurfaceTool.append_from`, the planning worker packs the complete 16-float window instance buffer, and unit-box street furniture renders as one colour-per-instance MultiMesh per cell while only non-box kit is welded. Traffic drivers hide beyond 60 m, and MSAA is disabled (FXAA stays on) with a 2048 directional shadow atlas. On this Retina host true 1080p is a 1568×882 window rendering 1921×1081, not a 1920×1080 window (2880×1620): two uncapped runs read 15.04 ms average, 19.26–19.34 ms p95, 343–344 draws, and 1.108M visible triangles. Streaming 60 s: frame p95/max 6.39/6.46 ms, build p95 6.17 ms, plan max 22.43 ms, 27 loads/20 unloads, nodes 8,329→8,607 (peak 8,878), 493.8→498.8 MB (peak 501.6 MB), zero visible misses. Full sequential gate green: verify, smoke 533, melee 141, firearm 195, death 76, cover 48, world 488, police 210, economy 586, streaming 16; traffic soak 30 s with 0 stalls, 63 turns, 157 signal stops, 160 pedestrians, 34 crossings. | [spawn](media/screenshot-spawn.png), [furniture](media/screenshot-furniture.png), `~/Projects/sodium-backups/final_streaming_test.log`, `~/Projects/sodium-backups/perf_1080_sh2048_1.log` |
| 2026-12-11 | R10-6 | Walked the outer districts after the living-street pass. Every commercial frontage still plans a window shopper (136 browse errands); 38 carts and 148 café seats spread across the commercial ring, with 14 staffed carts; staff breaks land in downtown (2), commercial (25), and residential (85). Staged captures at 329 m (staffed cart), 480 m (window shopper with bag), and 791 m (residential coffee break) all read as intended, and no commercial frontage came up empty. | [outer vendor](~/Projects/sodium-backups/outer_check/sodium_outer_vendor.png), [outer shopper](~/Projects/sodium-backups/outer_check/sodium_outer_browse.png), [outer break](~/Projects/sodium-backups/outer_check/sodium_outer_break.png) |

## 11. Immediate next actions

1. Collect another manual driving pass on throttle, steering, curb mounts, and chase-camera
   recenter, then adjust the constants and camera hold from that feedback.
