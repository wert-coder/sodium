# World Generation

**Status:** Implemented (E2-12); production kits and interiors pending
**Last updated:** 2026-11-30

## Shape of the city

Nightfall City is a deterministic 31 × 31 grid of 40 m blocks separated by 14 m roads. The pitch
is 54 m, so the walkable footprint is about **1.66 km × 1.66 km** — roughly 2.8 km². Block
`(15, 15)` sits at world origin, which keeps the original vertical-slice spawn, safehouse,
training dummy, and mission coordinates unchanged.

| Parameter | Value |
| --- | --- |
| Blocks | 31 × 31 (961) |
| Block size | 40 m |
| Road width | 14 m |
| Block pitch | 54 m |
| City extent (half-width) | 830 m |
| Streaming cell | 128 m |
| Streaming cells | 14 × 14 (196) |
| Seed | `20261114` |
| Buildings | ~2,750 |
| Ambient traffic | 48 cars |
| Pedestrians | 160 pooled |
| Active pedestrians | 48 target within 135 m of the player |
| Spawn-area walkers | 24 on the centre block and its four neighbours |

The old 5 × 5 slice is the centre of the grid. Nothing about the mission layout moved; the city
grew around it.

## Districts

Distance from the centre, plus a small deterministic wobble, selects a district. The wobble keeps
the borders from reading as perfect circles.

| District | Radius (blocks) | Height range | Character |
| --- | --- | --- | --- |
| Downtown | ≤ 3.5 | 45–110 m | Towers, deep street canyons, dense lit windows, frequent neon |
| Commercial | 3.5–8.5 | 18–55 m | Mid-rise offices and shops, brightest storefronts and signage |
| Residential | 8.5–14 | 9–28 m | Low apartments, water tanks, more parks, sparse neon |
| Industrial | > 14 | 8–18 m | Wide sheds, few windows, plain facades, no storefronts |

Each district owns a colour palette (`DOWNTOWN_COLORS`, `COMMERCIAL_COLORS`, and so on). Colours
are pre-created as shared materials so cells never multiply material resources.

## Block kinds

Every block is planned once at startup from its own seed:

| Kind | Chance | Contents |
| --- | --- | --- |
| `buildings` | Most blocks | 1–6 buildings depending on district |
| `park` | 2–8% by district | Grass, crossed paths, trees, benches, planters |
| `plaza` | 1–5% by district | Paved square, fountain, trees, benches |
| Landmark | Fixed block `(16, 15)` | A single 30 × 30 m, 150 m tower |
| Spawn plaza | Fixed block `(15, 16)` | The safehouse plaza, kept clear to the north |

The landmark and spawn plaza are fixed so the opening view and safehouse approach stay readable.
Every other block is seeded, so two runs of the same build produce the same city.

## Buildings

A building spec contains its base centre, footprint, height, colour, tiers, roof props, window
settings, and an optional storefront.

- **Tiers.** Buildings over 32 m get two tiers and buildings over 80 m get three. Each tier steps
  in by 16%, producing a simple setback silhouette instead of a single extruded box.
- **Windows.** Floors are 3.1 m downtown and 3.4 m elsewhere. Window spacing is 2.2 m downtown and
  2.8 m elsewhere. Each window is independently warm, cool, or dark; industrial blocks are mostly
  dark or have no windows.
- **Storefronts.** Non-industrial buildings have a 3.0–3.9 m podium with a darker facade and a row
  of bright ground-floor shop windows. Downtown always gets one. This is the main street-level
  detail and the reason the sidewalk reads as a city rather than a wall.
- **Roofs.** Rooftop boxes appear on every building. Tall buildings may get an antenna; residential
  buildings may get a water tank.
- **Neon.** Downtown and commercial blocks may get a roof-edge band and one or two vertical strips.
  Neon is emissive and unshaded, batched per cell by colour.
- **Streetlights.** Two per block; roughly 40% cast an actual `OmniLight3D`. The lamp itself is
  always emissive, so unlit poles still read at dusk.

## Determinism and threading

`CityGenerator.generate()` runs once on the main thread and produces immutable block dictionaries.
All random decisions happen there, using `SEED` plus a per-block hash. Cell planning never rolls
random numbers: it clips the stored rectangles, assigns buildings by their centre point, and
expands windows from a stored per-building seed.

That contract lets `CityStreamer` plan cells on `WorkerThreadPool` threads without locks around
the city data. A plan contains only arrays, transforms, and plain dictionaries — no nodes or
engine resources. The main thread builds the `CityCell` while it is detached and attaches it in
one step.

## What is global and what is streamed

| Owner | Content |
| --- | --- |
| `CityCell` (streamed) | Sidewalk slabs, buildings, curbs, streetlights, neon, windows, shopfronts, park furniture, fountains |
| `CityGenerator` (global) | Ground plane, lane paint, traffic signals, sidewalk graph, traffic director |
| Gameplay (global) | Player, drivable cars, ambient traffic, pedestrians, mission markers |

Global content survives every cell boundary. A car parked in an unloaded cell keeps its identity;
only the static geometry disappears. The pedestrian pool is global too: its distance LOD reads
only the player position, so cell churn never despawns a walker. Hidden walkers recycle onto
sidewalk nodes around the player as the local working set empties.

## Budgets and measured results

Measured on the target Apple-silicon machine with Godot 4.7.2 headless (2026-12-02):

| Metric | Result |
| --- | --- |
| Cold load at spawn | 6 cells, 40.9 ms |
| Cell plan max | 13.2 ms |
| Cell build p95 / max | 1.8 ms / 2.3 ms |
| Streaming main-thread p95 / max | 1.9 ms / 2.4 ms (budget 4 ms p95) |
| Resident cells, peak | 9 (3 × 3 ring with hysteresis) |
| Missing visible cells | 0 frames |
| Node count, 60 s sweep | 2,867 → 3,027 (peak 3,380) |
| Static memory, 60 s sweep | 107.8 → 109.4 MB (peak 111.3 MB) |

The 60-second acceptance sweep still runs on a 122 m square in the centre, so it exercises cell
boundaries without spending the whole test crossing the map. A separate manual drive is still the
right way to judge pop-in at speed across districts.

## Extending the generator

1. Add any new block content as plain data in `_plan_block()`; never create nodes there.
2. Add a matching array to `CityCellPlan` and a clipped append in `plan_cell()`.
3. Batch repeated props with `MultiMesh` in `CityCell`; share materials from `CityGenerator`.
4. Keep the building-centre ownership rule. A building belongs to exactly one cell, which keeps
   collision and window counts partitionable by tests.
5. Update `smoke_test.gd` partitioning checks and the screenshot scenarios if the new content is
   visible from the street.

## Known limits

- Industrial blocks are still plain sheds. Sawtooth roofs, silos, fences, and loading bays are the
  next visual pass.
- No interiors, LODs, or impostors yet. Every resident cell keeps full meshes.
- Ground and lane paint are global meshes, which is fine at 1.66 km but will need chunking before
  a 4 km² city.
- Traffic spawns uniformly across the grid, and pedestrian spawns use a 45% central / 55%
  citywide split; density is not yet weighted by district character.
- Storefronts are emissive boxes, not authored shopfront kits.

## Related

- [World streaming](world-streaming.md)
- [Architecture](architecture.md)
- [World design](../02-game-design/world-design.md)
- [ADR-0004: procedural city generation](../06-adr/0004-procedural-city-generation.md)
