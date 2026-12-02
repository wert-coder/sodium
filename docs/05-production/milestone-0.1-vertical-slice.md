# Milestone 0.1 — Vertical Slice

**Status:** Release published — playtest follow-up open
**Target version:** 0.1.0
**Started:** 2026-11-14
**Owner:** Project lead
**Pillar focus:** A city with a pulse; every trip is a story

> **Repository note (2026-11-30, updated 2026-12-02):** this milestone shipped on an earlier
> GitHub account. The project now lives at `wert-coder/sodium`; links to the original account are
> historical.

## Goal

Prove the core spine end-to-end: **walk → drive → take a job → get paid → save → reload**. The
city is deliberately made of primitives so that no art decision can hide a gameplay problem.

## In scope

| Area | Requirement | Status |
| --- | --- | --- |
| World | Deterministic 5×5-block city, roads, sidewalks, buildings | ✅ |
| Lighting | Fixed dusk sky, sun, fog, neon accents | ✅ |
| Player | Third-person movement, sprint, jump, mouse camera | ✅ |
| Camera | Spring arm with collision, sensitivity | ✅ |
| Vehicles | Arcade car, enter/exit, 3 drivable instances | ✅ |
| Traffic | 14 ambient cars on lane loops | ✅ |
| Pedestrians | 14 sidewalk walkers | ✅ |
| Mission | "First Job" pickup → delivery → $500 | ✅ |
| HUD | Cash, health, objective, prompt, speed, toast | ✅ |
| Save | F5/F9, JSON v1, mission state restored | ✅ |
| Input | Actions registered at runtime, physical keys | ✅ |
| CI | Headless import/parse validation + integration smoke test | ✅ |
| Docs | GDD, TDD, roadmap, ADRs, QA | ✅ |
| Tag | `v0.1.0` on GitHub | ✅ |

## Out of scope (explicit)

Combat, police, wanted system, shops, interiors, audio, minimap, story, dialogue, character art,
production buildings, vehicle damage, weather, mission variety, controller support, settings menu,
localisation, accessibility remapping. These belong to later milestones and must not creep in.

## Acceptance criteria

A milestone is accepted only when all of these are true:

1. **Launch:** the project opens in Godot 4.7.2 and runs with F5 from a clean clone.
2. **Movement:** WASD moves camera-relative; sprint and jump work; the player cannot fall through
   the ground.
3. **Camera:** mouse look is stable; the spring arm does not clip through buildings; `Esc`
   releases the mouse.
4. **Vehicles:** the player can enter a car with `F`, drive with WASD, and exit with `F` without
   getting stuck or duplicated.
5. **City:** roads, sidewalks, buildings, traffic, pedestrians, and dusk lighting are all present
   and visibly coherent from the spawn.
6. **Mission:** the full pickup → deliver → reward flow completes exactly once; the HUD reflects
   every state.
7. **Economy:** cash starts at $250 and ends at $750 after the mission.
8. **Save/load:** save at each mission state, quit, relaunch, load, and continue correctly.
9. **Performance:** 60 FPS at 1080p on the development machine during a drive through the centre.
10. **Stability:** 30-minute session without a crash or script error.
11. **Repository:** CI passes; changelog updated; docs match the build; `v0.1.0` tagged.
12. **Demo:** a 60-second capture shows walking, driving, mission completion, and save/load.

## Demo script (record this)

1. Launch. Hold on the dusk skyline for 2 seconds.
2. Walk forward, pan the camera, sprint, jump.
3. Approach the yellow marker. Show the prompt. Press `E`.
4. Turn, walk to the parked car, press `F`. Drive through traffic.
5. Exit, approach the green marker, press `E`.
6. Show `+$500` and the objective completion.
7. Press `F5`, quit, relaunch, press `F9`.
8. Show cash, position, and mission state restored.

## Task breakdown

| # | Task | Status |
| --- | --- | --- |
| 1 | Scaffold repo and docs | ✅ |
| 2 | Install Godot and create project | ✅ |
| 3 | Input setup and player controller | ✅ |
| 4 | Camera rig | ✅ |
| 5 | City generator | ✅ |
| 6 | Vehicle scene and driving | ✅ |
| 7 | Traffic and pedestrian loops | ✅ |
| 8 | Mission manager and markers | ✅ |
| 9 | HUD | ✅ |
| 10 | Save/load | ✅ |
| 11 | Headless validation and fixes | ✅ |
| 12 | Push commits to GitHub | ✅ |
| 13 | Tag `v0.1.0` and publish release notes | ✅ |
| 14 | Record demo capture | ✅ |
| 15 | Playtest with 3 people and log findings | ⬜ |
| 16 | Verify spawn, pickup, and driving views with screenshots | ✅ |

## Known issues / accepted shortcuts

| Issue | Impact | Decision | Tracking |
| --- | --- | --- | --- |
| Traffic passed through the player and other cars | Immersion break | Fixed after v0.1.0 with solid player/car collision and forward-sensor braking; mutual traffic collision stays deferred to the lane graph | E2-8 (#11) |
| Save while driving restores player on foot | Minor | Documented; save v2 will store vehicle state | E2-6 (#9) |
| No audio | Quiet, less feedback | Accepted; audio in 0.2 | E2-1 (#4), E2-2 (#5) |
| Sidewalk had no step collision | Player clipped through the curb | Fixed after v0.1.0: sidewalk bodies, curb step-up, and a functional regression check | #22 |
| Mission markers render through walls | Can reveal location | Accepted; occlusion pass in 0.2 | #23 |
| No pause menu | `Esc` only releases mouse | Accepted; menu in 0.2 | E2-3 (#6) |
| Health is static | HUD layout test only | Accepted; damage in 0.3 | E3-3 (#17) |

## Exit review checklist

- [ ] All acceptance criteria verified manually.
- [ ] Test plan smoke checklist passes.
- [ ] Performance numbers recorded in
  [`performance-budgets.md`](../03-technical/performance-budgets.md).
- [x] Known issues entered as GitHub issues with milestone 0.2.
- [ ] Changelog `0.1.0` is accurate.
- [x] `v0.1.0` tag pushed; GitHub Release created with the demo capture.
- [x] Retrospective note written: what worked, what to change.
  See [retrospective-0.1.md](retrospective-0.1.md).
