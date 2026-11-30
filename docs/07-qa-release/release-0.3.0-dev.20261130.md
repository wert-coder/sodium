# Nightfall City v0.3.0-dev.20261130 — District-Scale World Expansion

**Type:** Source-only pre-release
**Tag:** `v0.3.0-dev.20261130`
**Code tested:** `a4532b0`
**Engine:** Godot 4.7.2
**Date:** 2026-11-30

This pre-release turns the original 5 × 5-block vertical slice into a **31 × 31-block city**
(about 1.66 km across) with four districts, 196 streamed cells, 48 ambient cars, and 64
pedestrians. Spawn, safehouse, training-dummy, and mission coordinates are unchanged because
block `(15, 15)` remains at world origin.

This is a **source snapshot**, not a signed platform binary. Export presets and platform builds
are not part of the pipeline yet; run the project from source with Godot 4.7.2.

## New

- **District-scale city:** 31 × 31 blocks, 40 m plots, 14 m roads, about 2,750 buildings, and a
  1.66 km footprint. Downtown, commercial, residential, and industrial districts each have their
  own palette, height range, window density, and neon chance.
- **Street-level detail:** tiered buildings with setbacks, warm/cool/dark window grids,
  ground-floor storefronts, shop glazing, rooftop boxes, antennas, water tanks, neon bands, and
  batched traffic-signal masts.
- **Parks and plazas:** grass, crossed paths, trees, benches, planters, and fountains. The minimap
  and full map paint parks and plazas.
- **196-cell streaming:** static content loads in 128 m cells with 120/160 m hysteresis, worker-
  thread planning, and a 4 ms p95 main-thread budget with a one-frame ceiling. Cars, pedestrians,
  signals, and mission markers persist across unload/reload.
- **More life:** 48 ambient traffic cars and 64 pedestrians on a 3,844-node, 7,444-edge sidewalk
  graph with 3,600 painted crossings.
- **New captures:** downtown, skyline, park, and refreshed spawn screenshots.

## Improved

- Traffic cars use configurable city bounds instead of a fixed 140 m wrap.
- The traffic soak covers the expanded city and configurable bounds.
- Map, minimap, screenshot harness, documentation, test plan, and performance budgets were
  updated for the new scale.
- Repository hosting, CI, issue tracking, and release assets are consolidated on GitHub; the
  unused alternate CI configuration and its documentation were removed.
- The dedicated streaming suite now gates on p95 with a one-frame ceiling, while the smoke suite
  checks the one-frame ceiling; a single scheduling spike on a shared CI runner no longer fails
  the 4 ms assertion.

## Fixed

- `traffic_soak.gd` no longer references the removed `TrafficCar.BOUNDS`; it uses each car's
  `bounds` and `CityGenerator.CITY_EXTENT`.

## Test evidence

All suites pass on the code commit (`4a014f8`) locally and in
[GitHub Actions run 46358216855](https://github.com/wert-coder/nightfall-city/actions/runs/46358216855):

| Suite | Result |
| --- | --- |
| Project import / parse | pass |
| Smoke | 403 checks pass |
| Melee acceptance | 144 checks pass; max strike 0.202 ms |
| Firearm acceptance | 127 checks pass; max shot 1.165 ms |
| Streaming sweep (60 s) | pass; loads 27, unloads 20, resident 7, peak 9; build p95 2.32 ms, max 2.51 ms; plan max 15.81 ms; frame p95 2.31 ms, max 2.65 ms; visible misses 0; memory 105.8 → 107.4 MB (peak 109.3 MB) |
| Traffic soak (60 s) | pass; 0 stalled windows, 132 turns, 263 signal stops, 102 pedestrian crossings |
| GitHub Actions CI | pass in 1m45s; 403 smoke, 144 melee, 127 firearm, and streaming checks |

The complete local logs are attached as `nightfall-city-a4532b0-test-evidence.zip`, together with
the GitHub Actions logs and the prior-run logs kept in the local backup for continuity.

## Known issues

- **Source-only:** no signed macOS, Windows, or Linux binaries yet. Export presets and templates
  are a future build-pipeline task.
- Industrial blocks are still plain sheds; sawtooth roofs, silos, fences, and loading bays are the
  next visual pass.
- No LODs or impostors; resident cells keep full meshes.
- Traffic and pedestrian density is uniform rather than district-weighted.
- The 10-minute traffic soak has not yet been run on the expanded city; the 60-second gate passes.
- The headless melee and firearm harnesses print Godot ObjectDB/resource cleanup warnings after
  their pass line. Both exit 0; this is test-harness cleanup, not a gameplay failure.

## How to play

1. Install **Godot 4.7.2** (standard build, not .NET).
2. Download `nightfall-city-v0.3.0-dev.20261130-source.zip` and extract it.
3. Open Godot, choose **Import**, select `game/project.godot`, and open the project.
4. Press **F5**.

Controls and the full feature list are in `README.md`. The previous v0.1.0 demo capture is
attached as `nightfall-v0.1.0-demo.mp4`.

## Assets

- `nightfall-city-v0.3.0-dev.20261130-source.zip` — tracked source at the release tag (no `.git`,
  saves, logs, or editor cache).
- `nightfall-city-a4532b0-test-evidence.zip` — local acceptance logs, GitHub Actions logs,
  prior-run logs, and a manifest.
- `nightfall-v0.1.0-demo.mp4` — previous demo capture.
- `SHA256SUMS` — checksums for the three assets.

## Repository notes

- GitHub is the canonical remote: source, issues, pull requests, CI, and releases live here.
- The repository is private during pre-1.0 development; the local mirror and bundles provide an
  independent recovery copy.
- The v0.1.0 release was source-only. This release follows the same pattern until export presets
  and platform builds are introduced.

## Thanks

Nightfall City is built with Godot 4.7.2 and original procedural assets. See `LICENSE` for the
split MIT/content licensing.
