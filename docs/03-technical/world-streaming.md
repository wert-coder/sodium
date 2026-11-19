# World Streaming

**Status:** Prototype implemented (E2-11); production cell pipeline pending
**Last updated:** 2026-11-19

## Implemented prototype (0.2)

The vertical slice now streams its static block content in four 128 m × 128 m cells. The footprint
is deliberately 2×2: it proves the cell boundary, asynchronous load, unload/reload, and entity
persistence rules without changing the map or mission layout.

### Ownership

| Owner | Content |
| --- | --- |
| `CityCell` | Sidewalks, buildings, curb visuals, streetlights, neon |
| `CityGenerator` (global) | Ground, lane paint, signals, sidewalk graph, business managers |
| Gameplay (global) | Drivable cars, ambient traffic, pedestrians, mission markers, player |

Cells never own gameplay actors. A mission marker or car whose position falls inside an unloaded
cell remains alive and keeps its identity; only static geometry disappears.

### Data flow

1. `CityGenerator.generate()` computes road centres, materials, and immutable block specs once.
   Buildings, neon, and ambient spawns use the same seeded stream as the original slice, so the
   streaming refactor does not reshuffle the city.
2. `CityStreamer` chooses cells by the distance from the player to each cell's XZ AABB.
3. `CityGenerator.plan_cell(coord)` clips the block specs to the cell rectangle. It is pure and
   thread-safe: no nodes, materials, or random decisions. `WorkerThreadPool` runs it.
4. The streamer builds the `CityCell` on the main thread while the cell is detached, then adds it
   in one step. A partially built cell is never visible.
5. `queue_free()` unloads a cell; global actors are untouched.

### Implemented parameters

| Parameter | Value | Rationale |
| --- | --- | --- |
| Cell size | 128 m | Matches the reference design and divides the slice cleanly |
| Footprint | 2×2 cells (256 m) | One full cell along each city edge |
| Visibility threshold | 96 m | No visible pop inside this distance |
| Load distance (AABB) | 120 m | Geometry is resident 24 m before it can be seen |
| Unload distance (AABB) | 160 m | 40 m of hysteresis prevents boundary thrash |
| Planning | `WorkerThreadPool` | Keeps clip work off the main thread |
| Attach limit | 1 cell per frame | Bounds main-thread work |
| Streaming frame budget | 4 ms | Existing performance budget |
| Scan interval | 0.2 s | Cheap; also refreshed on cell change and by tests |
| Cold load | Synchronous | The first frame always shows the spawn city |

At the south-west city corner `(-120, 120)`, the far south-east cell is 169.7 m away and evicts;
the resident set drops to three. Walking back restores all four.

### Instrumentation

`CityStreamer.get_stats()` reports:

- `loads`, `unloads`, and dropped plans;
- last/max build time and last/max planning time;
- last/max main-thread streaming time;
- cold-load duration, maximum resident cells, and a bounded list of load samples;
- static-memory high-water.

The streamer prints one line per load/unload, prefixed `[Stream]`.

### Verification

- `res://tests/smoke_test.tscn` covers cell partitioning (every building and every square metre of
  sidewalk appears exactly once), the cold resident set, unload/reload at both far corners, node
  count returning to baseline, stable car and marker instance IDs, and the frame/build budgets.
- `res://tests/streaming_test.tscn` drives a 122 m square at 20 m/s for 60 s, crossing cell
  boundaries on every edge, and checks visible-cell coverage, resident bounds, build p95/p100,
  4 ms streaming work, node/memory high-water, entity survival, and mission state.

Measured on the target machine (Apple silicon, Godot 4.7.2 headless):

| Metric | Result |
| --- | --- |
| Cold load, 4 cells | ~3.5 ms |
| Cell build p95 / max | 1.6 ms / 1.6 ms |
| Plan max | 0.28 ms |
| Streaming main-thread max | 1.72 ms |
| Resident cells, peak | 3 during the corner sweep, 4 at spawn |
| Missing visible cells | 0 frames |
| Node count, 60 s sweep | 1141 → 1141 (peak 1037 while cells are evicted) |
| Static memory, 60 s sweep | 55.8 → 55.9 MB |

### Known limits

- Only four cells exist; the streamer is ready for a larger grid but the map is still the slice.
- No LOD or impostors yet: distant resident cells keep full meshes.
- Cells rebuild plans on each load. That is cheap now; baked cell scenes are the production path.
- Global lane paint and ground are not streamed, so they do not yet scale to a 4 km² city.
- Cell state (doors, props, destruction) is not persisted; only gameplay actors survive.
- Cell scans allocate transient arrays. The 0.2 s interval keeps this negligible.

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

Cells are authored or procedurally assembled from kits, then baked. Runtime planning is retained
for tests and the slice.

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

- Asynchronous `ResourceLoader.load_threaded_request()` for baked cell scenes.
- A cell is added to the tree only when fully loaded; no partial pop-in. The prototype already
  enforces this by building detached.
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
| Thrashing | Repeated load/unload at boundary | Hysteresis (load 120 m, unload 160 m) |
| Missing collision | Player falls through | Partition test: every slab and building once |
| Light leaks | Bright seams at dusk | Shared environment; no per-cell lights except streetlights |
| Material explosion | Thousands of draw calls | Pre-created shared materials |
| Save key drift | Objects reset | Stable IDs from the authoring tool |

## Implementation milestones

1. **S1 — Cell format:** four 128 m cells planned from immutable block data. ✅
2. **S2 — Streaming manager:** load/unload radius, hysteresis, worker planning, 4 ms budget,
   instrumentation, and persistence checks. ✅
3. **S3 — LOD:** two levels + impostors for buildings and props. ⬜
4. **S4 — Collision/navmesh:** per-cell collision and navigation, validated. ⬜
5. **S5 — State:** persistent object IDs and per-cell state save/load. ⬜
6. **S6 — Districts:** stream a full district with traffic and pedestrians. ⬜

## Metrics

- Cell load p95: **< 150 ms** on the target machine. Prototype: ~1.6 ms.
- Streaming main-thread cost p95: **< 4 ms/frame**. Prototype max: 1.72 ms.
- Pop-in: no visible geometry within 100 m. Prototype: 96 m visibility / 120 m load, 0 misses.
- Memory: under budget after 30 minutes of driving. Prototype: +0.1 MB over 60 s.
- Cell crossing: no frame over 33 ms attributable to streaming.
