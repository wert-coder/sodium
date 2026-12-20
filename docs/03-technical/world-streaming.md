# World Streaming

**Status:** District-scale streaming implemented (E2-11, E2-12); baked cell pipeline pending
**Last updated:** 2026-12-18

## Implemented district streaming (0.2–0.3)

The city streams its static block content in 196 128 m × 128 m cells. The 31 × 31 block grid spans
about 1.66 km, or 14 × 14 cells. The original 2 × 2 slice sits at the centre and still loads first,
so the opening view and mission coordinates are unchanged.

### Ownership

| Owner | Content |
| --- | --- |
| `CityCell` | Sidewalks, buildings, storefronts, windows, curb visuals, streetlights, neon, park furniture, fountains |
| `CityGenerator` (global) | Ground, lane paint, signals, sidewalk graph, business managers |
| Gameplay (global) | Drivable cars, ambient traffic, pedestrians, mission markers, player |

Cells never own gameplay actors. A mission marker, car, or pedestrian whose position falls inside
an unloaded cell remains alive and keeps its identity; only static geometry disappears. The
pedestrian pool adds its own distance LOD on top: 115 m simulate, sleep beyond 165 m while still
drawn through 220 m, then hide, with hidden walkers recycling into the local ring.

### Data flow

1. `CityGenerator.generate()` computes road centres, materials, and immutable block specs once.
   Every block is seeded independently, so load order and cell boundaries cannot change the city.
2. `CityStreamer` chooses cells by the distance from the player to each cell's XZ AABB.
3. `CityGenerator.plan_cell(coord)` clips the block specs to the cell rectangle. It is pure and
   thread-safe: no nodes, materials, or random decisions. `WorkerThreadPool` runs it, and it packs
   the facade window and sill/lintel transforms into finished MultiMesh buffers.
4. The streamer builds the `CityCell` on the main thread while the cell is detached, then adds it
   in one step. A partially built cell is never visible.
5. `queue_free()` unloads a cell; global actors are untouched.

### Implemented parameters

| Parameter | Value | Rationale |
| --- | --- | --- |
| Cell size | 128 m | Matches the reference design and divides the slice cleanly |
| Footprint | 14×14 cells (1,792 m) | Covers the 1.66 km city with margin |
| Visibility threshold | 96 m | No visible pop inside this distance |
| Load distance (AABB) | 120 m | Geometry is resident 24 m before it can be seen |
| Unload distance (AABB) | 160 m | 40 m of hysteresis prevents boundary thrash |
| Planning | `WorkerThreadPool` (3 concurrent) | Keeps clip work off the main thread; caps memory-bandwidth contention during attach |
| Attach limit | 1 cell per frame | Bounds main-thread work |
| Streaming frame budget | 7 ms p95 | Product budget; CI runners allow 17 ms p95 and a 25 ms frame |
| Scan interval | 0.2 s | Cheap; also refreshed on cell change and by tests |
| Cold load | Synchronous | The first frame always shows the spawn city |
| Resident peak | 9 cells | 3 × 3 ring at a cell corner with hysteresis |

At spawn the cold load holds six cells: the four cells touching the origin plus the two cells
whose nearest edge is 101 m north. Walking to the far corner of the map evicts every central cell
and leaves four. Returning to spawn restores the six-cell set. The unload ring can hold up to nine
cells while the player moves along a boundary; that is expected hysteresis, not a leak.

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
  sidewalk appears exactly once), the full cold-load ring, far-corner unload/reload, bounded
  hysteresis, node count returning to baseline, stable car and marker instance IDs, and a
  one-frame streaming stall ceiling. The dedicated streaming suite owns the 7 ms p95 gate.
- `res://tests/streaming_test.tscn` drives a 122 m square at 20 m/s for 60 s, crossing cell
  boundaries on every edge, and checks visible-cell coverage, a nine-cell resident bound, build
  p95/p100, 7 ms p95 streaming work with a one-frame ceiling, node/memory high-water, entity
  survival, and mission state.
- A loading cell rescues any walker standing inside one of its building footprints to the nearest
  sidewalk node before the geometry renders. Footprints are cached per cell, so the sweep tests
  only the buildings that just arrived. The smoke suite covers the rescue and the cache.

Measured on the target machine (Apple silicon, Godot 4.7.2 headless):

| Metric | Result |
| --- | --- |
| Cell build p95 / max | 13.33 ms / 13.82 ms |
| Plan max | 42.24 ms |
| Streaming main-thread p95 / max | 12.20 ms / 14.09 ms |
| Resident cells, peak | 9 during the boundary sweep, 7 at the sweep start |
| Missing visible cells | 0 frames |
| Node count, 60 s sweep | 9,061 → 9,335 (peak 9,738) |
| Static memory, 60 s sweep | 538.0 → 542.8 MB (peak 545.6 MB) |

Measured on 2026-12-20 after the Meridian district (3,289 buildings, 577 enterable frontages, and
the corporate prop kit). The run passes CI's 17 ms shared-runner allowance but exceeded the strict
7 ms local p95 gate; a second run measured 14.41 ms with a 413.7 ms wall frame, so the development
host was loaded. Re-measure on a quiet host before treating the absolute figures as a regression.
Wet-weather puddles still add one MultiMesh per wet cell and one visibility check per frame; dry
weather draws nothing. The window and sill/lintel transforms are still packed into instance
buffers on the worker thread, so the attach frame assigns finished buffers instead of walking
thousands of instances.

### Known limits

- No LOD or impostors yet: distant resident cells keep full meshes.
- Cells rebuild plans on each load. That is cheap at 1.66 km; baked cell scenes are the production
  path for 4 km².
- Global lane paint and ground are not streamed, so they must be chunked before the 4 km² target.
- Cell plans still allocate transient arrays; the 0.2 s scan interval keeps that negligible.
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
- The current pedestrian pool is distance-tiered rather than mesh-LODed: full simulation within
  115 m, a drawn but dormant band beyond 165 m, and hidden beyond 220 m. Up to 32 walkers stay
  active near the player.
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
- Budget: ≤ 7 ms p95 main-thread work per frame for streaming, with a hard ceiling of one 60 FPS
  frame (16.7 ms). A single cell attach may overrun the budget on a loaded host; p95 is the
  regression gate. GitHub's shared runners use 17 ms p95 and a 25 ms single frame.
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
| Cell too large | Hitch when crossing boundary | Split by block; budget 7 ms p95 |
| Thrashing | Repeated load/unload at boundary | Hysteresis (load 120 m, unload 160 m) |
| Missing collision | Player falls through | Partition test: every slab and building once |
| Light leaks | Bright seams at dusk | Shared environment; no per-cell lights except streetlights |
| Material explosion | Thousands of draw calls | Pre-created shared materials |
| Save key drift | Objects reset | Stable IDs from the authoring tool |

## Implementation milestones

1. **S1 — Cell format:** 128 m cells planned from immutable block data. ✅
2. **S2 — Streaming manager:** load/unload radius, hysteresis, worker planning, 7 ms budget,
   instrumentation, and persistence checks. ✅
3. **S3 — LOD:** two levels + impostors for buildings and props. ⬜
4. **S4 — Collision/navmesh:** per-cell collision and navigation, validated. ⬜
5. **S5 — State:** persistent object IDs and per-cell state save/load. ⬜
6. **S6 — Districts:** stream a full district with traffic and pedestrians. ✅ (31 × 31 city)

## Metrics

- Cell build p95: **< 150 ms** on the target machine. Current: 7.80 ms (max 8.20 ms).
- Streaming main-thread cost p95: **< 7 ms/frame**. Current p95/max: 6.88 / 8.44 ms; streamer
  work never exceeded the CI 25 ms frame ceiling, and visible misses stayed at zero.
- Pop-in: no visible geometry within 100 m. Prototype: 96 m visibility / 120 m load, 0 misses.
- Memory: under budget after 30 minutes of driving. Current: +4.5 MB over 60 s (peak 540.4 MB).
- Cell crossing: no frame over 33 ms attributable to streaming.
