# World Streaming

**Status:** Proposed (post-slice)
**Last updated:** 2026-11-14

## Current state (0.1)

The slice is a single scene with all geometry generated at startup. It is ~270 m across and
contains roughly 100 buildings. There is no streaming, LOD, or unloading. This is the right choice
for a vertical slice: it removes an entire class of bugs and lets design be tested immediately.

Known limits:

- Startup generation blocks for a fraction of a second.
- All collision and meshes are resident.
- The approach does not scale to a 4 km² city.

## Target design (core sandbox onward)

### Cell grid

- Cell size: **128 m × 128 m** in X/Z.
- Loaded radius: **2 cells** (256 m) around the player, with hysteresis to avoid thrashing.
- Collision active: **1 cell** beyond the player's cell (96–128 m).
- High-detail props: **64 m**.
- Traffic simulation: **150 m**; statistical approximation beyond.

### Cell content

Each cell is a `PackedScene` produced by the level pipeline containing:

- Static mesh instances (merged by material where possible).
- Collision shapes (trimesh for unique geometry, boxes for buildings).
- Navmesh chunk for pedestrians and AI.
- Ambient spawn points (parked cars, pedestrians, props).
- Occluder definitions for interiors and large buildings.

Cells are authored or procedurally assembled from kits, then baked. Runtime generation is
reserved for tests and the slice.

### LOD strategy

| Distance | Buildings | Props | Vehicles | Pedestrians |
| --- | --- | --- | --- | --- |
| 0–40 m | LOD0 | Full | Full | Full + animation |
| 40–100 m | LOD1 (50%) | LOD1 | LOD1 | Full |
| 100–200 m | LOD2 / impostor | Billboard | LOD2 | Simple |
| 200–400 m | Impostor | Culled | Culled | Statistical |
| > 400 m | Culled / skyline card | Culled | Culled | None |

- LODs are generated in Blender or via Godot's mesh simplification where acceptable.
- Impostors are baked billboards with lighting matched to time of day.
- Fade distances are tuned per asset class, not globally.

### Occlusion and culling

- OccluderInstance3D for large building interiors and block corners.
- Portal culling for enterable interiors.
- Frustum culling is automatic; verify draw calls with the debugger.
- Do not rely on occlusion for correctness; only for performance.

### Loading

- Asynchronous `ResourceLoader.load_threaded_request()` for cell scenes.
- A cell is added to the tree only when fully loaded; no partial pop-in.
- Budget: ≤ 4 ms main-thread work per frame for streaming.
- Preload the next cell while the player is within 64 m of its boundary.
- On teleport/fast travel, fade to black, load, then fade in.

### Memory budget

| Category | Target |
| --- | --- |
| Loaded cell geometry | 350 MB |
| Textures | 700 MB |
| Audio | 150 MB |
| Runtime/heap | 300 MB |
| **Total** | **≤ 1.5 GB** |

### Persistence across cells

- World state (doors, mission props, destroyed objects) is stored in a global dictionary keyed by
  a stable object ID, not by scene node path.
- Cells read state on load and write on unload.
- Mission-critical objects are owned by the mission layer, not the streaming cell, and are never
  unloaded mid-mission.

## Failure modes and mitigations

| Failure | Symptom | Mitigation |
| --- | --- | --- |
| Cell too large | Hitch when crossing boundary | Split by block; budget 4 ms |
| Thrashing | Repeated load/unload at boundary | Hysteresis (load radius 2, unload 3) |
| Missing collision | Player falls through | Bake validation test per cell |
| Light leaks | Bright seams at dusk | Shared environment, no per-cell lights |
| Material explosion | Thousands of draw calls | Material atlases and shared libraries |
| Save key drift | Objects reset | Stable IDs from the authoring tool |

## Implementation milestones

1. **S1 — Cell format:** author one 128 m cell, load/unload it in a test scene.
2. **S2 — Streaming manager:** load radius, hysteresis, async load, budget instrumentation.
3. **S3 — LOD:** two levels + impostors for buildings and props.
4. **S4 — Collision/navmesh:** per-cell collision and navigation, validated.
5. **S5 — State:** persistent object IDs and per-cell state save/load.
6. **S6 — Districts:** stream a full district with traffic and pedestrians.

## Metrics

- Cell load p95: **< 150 ms** on the target machine.
- Streaming main-thread cost p95: **< 4 ms/frame**.
- Pop-in: no visible geometry within 100 m.
- Memory: under budget after 30 minutes of driving.
- Cell crossing: no frame over 33 ms attributable to streaming.
