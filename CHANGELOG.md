# Changelog

All notable changes to Nightfall City are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/). While the game is pre-1.0, minor versions may break
save compatibility; migrations are documented in `docs/03-technical/save-system.md`.

## [Unreleased]

### Added

- Deterministic demo capture driver (`--demo`) and the 34-second v0.1.0 demo video, published as
  a release asset.
- Forward obstacle sensor and brake lights on ambient traffic.
- Headlight beams on ambient traffic.
- Raised curbs, double-yellow centre lines, white edge lines, and zebra crosswalks. Lane paint
  stops at intersections.
- Layered car silhouettes (hood, trunk, roof, bumpers, skirts) and a player model with legs, arms,
  and shoes.
- Physical sidewalk slabs and curb steps, with player step-up assistance.
- Cross-traffic yielding at intersections and a 30-second traffic soak test.

### Changed

- Ambient traffic is now solid against the player, drivable cars, and other traffic. Traffic on
  the priority road keeps moving while cross traffic yields, so intersections cannot deadlock.
- Brighter asphalt, sidewalk, curb, and lane-paint materials for dusk readability.

### Fixed

- The ground mesh sat 0.4 m above its collision surface, burying sidewalks, curbs, lane paint,
  and vehicle wheels.
- Curbs and sidewalks were visual only; the player and cars now collide with them and the player
  steps onto the slab instead of clipping through it.
- Player and drivable-car collision masks now include the traffic layer.

## [0.1.0] — 2026-11-14

### Added

- Professional production documentation set: vision, GDD, TDD, art/audio direction, roadmap,
  risk register, QA plan, and architecture decision records.
- Playable greybox vertical slice of Nightfall City.
- Procedural 5×5-block city with roads, sidewalks, buildings, neon signs, and dusk lighting.
- Third-person character controller with mouse-look, sprint, and jump.
- Arcade vehicle with enter/exit (`F`).
- Ambient traffic and pedestrian loops.
- Mission "First Job": pick up a package, deliver it, earn $500.
- HUD: money, health, objective tracker, interaction prompts, speed readout, notifications.
- Save/load via `F5` / `F9` using a versioned JSON save.
- GitHub Actions validation workflow and issue/PR templates.
- Headless integration smoke test (24 checks) covering mission flow, economy, save/load, and
  vehicle transitions; wired into CI.
- Development screenshot harness (`--screenshot=spawn|pickup|car`) and verified captures in
  `docs/media/`.

### Changed

- Lighting polish for the dusk slice: higher ambient exposure, readable player fill, and working
  headlight beams on drivable cars.
- Corrected spawn-to-pickup distance in design docs from 26 m to 20 m.
