# Performance Budgets

**Status:** Active
**Last updated:** 2026-11-14

## Target hardware

| Tier | Spec | Target |
| --- | --- | --- |
| Minimum | 4-core CPU, GTX 1050 / M1, 8 GB RAM | 1080p, 30 FPS, low preset |
| Recommended | 6-core CPU, RTX 2060 / M1 Pro, 16 GB RAM | 1080p, 60 FPS, high preset |
| Development | Current macOS machine | 1080p, 60 FPS, high |

## Frame budget (60 FPS = 16.67 ms)

| Category | Budget | Notes |
| --- | --- | --- |
| Gameplay scripts | 3.0 ms | Player, vehicles, mission, input |
| AI | 3.5 ms | Traffic, pedestrians, future police |
| Physics | 3.0 ms | Rigid/character bodies, queries |
| Rendering (CPU) | 3.0 ms | Culling, draw submission |
| Audio | 0.5 ms | Mixing, streaming |
| Streaming | 4.0 ms | Post-slice; only on cell boundaries |
| **Headroom** | **3.0 ms** | Absorbs spikes |

GPU frame target: **≤ 13 ms** at 1080p on recommended hardware, leaving 20% headroom.

## Rendering budgets

| Metric | Slice | Core sandbox | Release |
| --- | --- | --- | --- |
| Draw calls | < 250 | < 800 | < 1,500 |
| Visible triangles | < 300k | < 1.5M | < 3M |
| Material changes | < 80 | < 300 | < 500 |
| Shadowed lights | 1 | 2 (sun + scripted) | 4 |
| Real-time lights | 2 | 8 | 16 |
| Particles | 0 | 200 | 2,000 |
| Texture memory | ~0 | 500 MB | 700 MB |

The slice is intentionally far below budget. Do not use the headroom to add unmeasured content.

## CPU and memory

| Metric | Budget |
| --- | --- |
| Main-thread frame | < 12 ms |
| Physics step | < 5 ms |
| Active physics bodies | < 150 |
| Nodes in tree | < 5,000 |
| Managed heap | < 300 MB |
| Total process memory | < 2.0 GB |

## Loading

| Operation | Budget |
| --- | --- |
| Cold launch to main menu | < 3 s |
| Load save to playable | < 2 s |
| Cell load p95 | < 150 ms |
| Scene transition (fade) | < 1 s |
| Save write | < 50 ms |

## Measurement method

1. Run from the editor with **Debug → Visible Collision Shapes** off.
2. Use **Debugger → Monitor** for FPS, frame time, process/physics time, draw calls, nodes.
3. Use **Debugger → Profiler** for script hotspots.
4. Capture 60 seconds of representative play: walking a busy street, driving through traffic,
   entering/exiting a car.
5. Record p50, p95, and max frame time. Averages hide hitches.
6. Never profile in a debug build for release decisions; use an exported build.

## Regression policy

- A PR that adds > 5% to frame time in a representative scene must justify it or be reworked.
- Budget violations are bugs, not polish items.
- Performance work is scheduled every milestone, not deferred to the end.
- The release candidate must hold 60 FPS for 30 minutes in the densest district.

## Slice baseline (to be filled after profiling)

| Scene | FPS | Frame ms | Draw calls | Triangles | Notes |
| --- | --- | --- | --- | --- | --- |
| Spawn, on foot | TBD | TBD | TBD | TBD | Measure on dev machine |
| Driving through centre | TBD | TBD | TBD | TBD | 14 traffic + 14 peds |
| Looking at skyline | TBD | TBD | TBD | TBD | Worst-case draw distance |

Update this table whenever the slice changes significantly. Numbers are evidence; estimates are
not.

## Future considerations

- **Streaming:** must fit in the 4 ms budget; never block the main thread on file I/O.
- **Crowds:** use multimesh/instancing for far pedestrians and parked cars.
- **Lighting:** no real-time GI; baked or probe-based lighting for production.
- **Shadows:** one cascade for the sun; local lights mostly unshadowed.
- **Post-processing:** glow and fog only; avoid heavy SSAO/SSR on minimum spec.
