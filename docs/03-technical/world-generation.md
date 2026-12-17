# World Generation

**Status:** Implemented through R9-3; district identity, LOD impostors, and production kits pending
**Last updated:** 2026-12-06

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
| Ambient traffic | 48 cars (20-slot class mix: 13 sedan, 3 coupe, 1 muscle, 1 van, 1 bike) |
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
| Lowline (commercial) | 3.5–8.5 | 18–55 m | Mid-rise offices and shops, brightest storefronts, dense signage |
| Residential | 8.5–14 | 9–28 m | Low apartments, water tanks, more parks, sparse neon |
| Industrial | > 14 | 8–18 m | Wide sheds, few windows, plain facades, no storefronts |

Each district owns a colour palette (`DOWNTOWN_COLORS`, `COMMERCIAL_COLORS`, and so on). Colours
are pre-created as shared materials so cells never multiply material resources.

`DISTRICT_STREET_STYLE` adds street dressing per district: awning and sign-box palettes, how often
a bay gets one, and the neon colours. Lowline runs denser awnings and sign boxes, magenta, cyan,
violet, and amber neon, a continuous band above the shopfronts, and projecting blade lightboxes.
The style changes colours and thresholds only, so the block RNG keeps the same draw count and the
city layout stays stable. The band and blade gates are hashed from the building footprint instead
of drawn from the block RNG.

## Block kinds

Every block is planned once at startup from its own seed:

| Kind | Chance | Contents |
| --- | --- | --- |
| `buildings` | Most blocks | 1–6 buildings depending on district, plus two sidewalk benches |
| `park` | 2–8% by district | Grass, crossed paths, trees, benches, planters |
| `plaza` | 1–5% by district | Paved square, fountain, trees, benches |
| Landmark | Fixed block `(16, 15)` | A single 30 × 30 m, 150 m tower |
| Ash Clock plaza | Fixed block `(6, 16)` | Residential plaza with a 43.5 m clock tower in place of the fountain |
| Spawn plaza | Fixed block `(15, 16)` | The safehouse plaza, kept clear to the north |

The landmark, Ash Clock plaza, and spawn plaza are fixed so the opening view, Ash Row's centre,
and the safehouse approach stay readable.
Every other block is seeded, so two runs of the same build produce the same city. The landmark
tower carries two oversized 14 m sign boards on its first tier — gold facing south toward the
plaza, teal facing west — each with a neon underline, plus a four-band neon crown around the top
tier. The boards reuse the procedural shop-sign batch, so they need no extra material and no
extra draw call.

## Buildings

A building spec contains its base centre, footprint, height, colour, tiers, roof props, window
settings, and an optional storefront.

- **Tiers.** Buildings over 32 m get two tiers and buildings over 80 m get three. Each tier steps
  in by 16%, producing a simple setback silhouette instead of a single extruded box. Podiums,
  parapets, cornices, floor belts, corner quoins, pilasters, balconies, and roof caps carry the
  massing beyond the extrusion.
- **Windows.** Floors are 3.1 m downtown and 3.4 m elsewhere; three facade styles use 3.15–3.35 m
  storeys. Window spacing is 2.2 m downtown and 2.8 m elsewhere. Each window is independently
  warm, cool, or dark; industrial blocks are mostly dark or have no windows.
- **Storefronts.** Non-industrial buildings have a 3.0–3.9 m podium with a darker cladding band,
  framed display glazing, batched pilasters, a fascia, and procedural sign lettering. Downtown
  always gets one. This is the main street-level detail and the reason the sidewalk reads as a
  city rather than a wall.
- **Roofs.** Rooftop boxes appear on every building. Tall buildings may get an antenna; residential
  buildings may get a water tank.
- **Neon.** Downtown and commercial blocks may get a roof-edge band and one or two vertical strips.
  Neon is emissive and unshaded, batched per cell by colour.
- **Streetlights.** Four poles per block. Two diagonal corners carry the pooled `OmniLight3D`
  practicals, each independently working, flickering, broken, or manually switched off; the other
  two corners keep a glowing fixture but no light, batched into one emissive MultiMesh per cell.
  Working and flickering practicals cast pools; broken heads stay dark and offer an inspection
  prompt. Practicals follow the world clock and the flicker phase derives from the pole position,
  not from extra RNG.
- **Street benches.** Every building block gets two benches on one hashed sidewalk edge. The
  corner choice uses the block coordinate rather than the block RNG, so adding seating never
  reshuffles buildings, trees, or lights. Street benches are collected separately from park and
  plaza benches so only the park paths create decorative lamps; the crowd queries the combined
  bench list for seats and the enterable-door list for rain shelter.
- **Lowline street props.** `DISTRICT_PROP_STYLE` enables a wider prop kit on the commercial
  ring: one poster column (coloured band and steel cap), a pair of coloured newspaper boxes, a
  bike rack with two parked bikes, a utility cabinet with vents, and up to two shopfront sandwich
  boards with chalk lines. Placement runs on its own seeded RNG after the shared furniture, so
  the block RNG draw count never moves. The poster column picks the block's curb edge and the
  shared fixtures try that edge first, so most blocks read as one street hub. The kit places 185
  poster columns, 370 newspaper boxes, 185 bike racks, 185 cabinets, and 114 sandwich boards
  city-wide, all at least 0.65 m off the walking line. Columns and racks weld into the
  street-furniture batch; boxes, cabinets, boards, bikes, and kiosk bands ride per-instance colour
  MultiMeshes. Every family contributes one coarse collision box to the shared prop body.
- **Ash Row street props.** The same `DISTRICT_PROP_STYLE` table gives the residential ring its
  own six-piece kit: one news box, one bike rack, one utility cabinet, two wheelie bins, one
  notice board, and one post box per block. Notice boards carry pinned paper sheets, wheelie bins
  use a coloured lid and dark body, and post boxes are a deep red pillar. The new families reuse
  the same welded bodies and per-instance colour MultiMeshes, keep the same 0.65 m walking-line
  clearance, and add one coarse collision box per family. The layout digests and other districts'
  kits stay unchanged.
- **Ash Clock.** Block `(6, 16)` is forced to a residential plaza at `(-486, 0, 54)`; its
  fountain is replaced by a 43.5 m freestanding clock tower. The cell builds a brick plinth and
  shaft, stone lower and upper cornices, four corner pinnacles, a clock stage with four emissive
  cream faces (metal rim, minute and hour hands, hub), a pyramidal slate roof, and a finial. One
  solid collision box covers the full 8.4 m base, and the tower is a fixed landmark rather than
  an interior anchor. The three plaza anchors (`ash_clock`, `ash_clock_north`, `ash_clock_kerb`)
  resolve to the paving, north bench, and kerb around it.

## Interiors

A subset of street frontages is genuinely enterable. The plan stores an interior spec with the
building; the owning cell carves the ground floor when it builds:

- **Carving.** The first-tier mesh and collision split at the storefront band. Solid side and rear
  masses close the shell, a lintel closes the facade above a **1.8 × 2.35 m** doorway, and two
  glazed infills frame the opening. A plaster room with floor, ceiling, skirting, threshold, a
  propped glass leaf, and one practical light is batched into the cell.
- **Entry chance.** Commercial blocks 34%, downtown 22%, residential 28%. Industrial blocks are
  not enterable. The frontage across from the spawn plaza is forced to a reception office facing
  +Z so the First Job always starts indoors.
- **Ground plans.** Shops use market, boutique, or café floor plans; offices use reception or
  open-plan; residential buildings use a lobby bank or a home entry hall. Lowline also turns a
  small slice of its market frontages into a **club** (bar, back-bar bottles, dance floor, DJ booth
  and speakers, booth seating) or a **hotel lobby** (reception desk and bell, key cubbies, luggage
  cart, waiting bench, elevator). The roll reuses the stored interior seed, so the city layout is
  unchanged. Counters, desks, shelving, coolers, benches, mailboxes, plants, and elevators differ
  per plan, and solid fittings get coarse collision boxes on the building body.
- **Upper rooms.** Ten frontages currently qualify for a real upper floor: a straight stair with
  ramp collision, handrail, guard, landing, floor slab, practical light, and a carved room inside
  the first tier. The room is dressed as an **apartment** above shops and residential lobbies
  (mixed-use and housing) or as a **workroom** above offices. Home halls are skipped because their
  rear furniture occupies the stair strip.
- **Services.** Café, market, and club counters sell coffee and snacks, office front desks open
  the contract desk, and mailbox banks return flavour. The full map marks these interior services
  with amber dots; mission JSON can target a semantic anchor such as `focus_reception`.
- **Mission anchors.** `CityGenerator.interior_anchor()` resolves named room centres for authored
  contracts. A `<anchor>_kerb` suffix resolves the pavement outside that same frontage, so a beat
  can offer an indoor counter and a kerbside hand-off as two real approaches. Ash Row adds the
  clock anchors above and four terrace anchors (`home_ash_row_west`, `_east`, `_north`, `_south`)
  chosen by dominant axis around the clock, so the four always resolve to distinct residential
  homes.
- **No seam.** There is no loading screen, trigger volume, or teleport. The doorway is a real hole
  in the collision shell, the floor is within 5 cm of the sidewalk, and the player walks in under
  the normal movement controller.

Generated totals for seed `20261114`: **528 enterable frontages**, comprising 180 lobby, 202 home,
42 market, 49 boutique, 41 café, 3 hotel lobbies, 1 club, 5 reception, and 5 open-plan rooms. Ten
have upper floors: nine apartments and one office, including one shop-over-dwelling mixed-use
frontage.

## Determinism and threading

`CityGenerator.generate()` runs once on the main thread and produces immutable block dictionaries.
All citywide random decisions happen there, using `SEED` plus a per-block hash. Cell planning never
consumes the shared city RNG: it clips the stored rectangles, assigns buildings by their centre
point, and expands windows from a stored per-building seed. Puddle placement is the one exception
that rolls its own local RNG, seeded from the cell coordinate, so the result is deterministic and
safe to run on any worker thread.

That contract lets `CityStreamer` plan cells on `WorkerThreadPool` threads without locks around
the city data. A plan contains only arrays, transforms, and plain dictionaries — no nodes or
engine resources. Planning also packs the window and sill/lintel transforms into MultiMesh
buffers, so the main thread copies one finished buffer per facade batch instead of issuing
thousands of per-instance transform calls. The main thread builds the `CityCell` while it is
detached and attaches it in one step.

Wet-weather puddles are planned with the road paint: each cell gets a handful of flattened
ellipses in the gutters and wheel ruts, packed into one MultiMesh. The shared puddle material is
a low-roughness dielectric with the asphalt normal map, and the cell hides the whole batch when
`WorldMaterials.current_wetness` is below 0.45. Clear weather therefore pays one visibility check
per cell and no puddle draw calls.

## Vehicle classes and traffic mix

The eight drivable street cars cover all five current classes (three sedans, two coupes, two
vans, two muscle cars, and one bike across the spawn and outer streets). The 48-car ambient fleet
uses `CityGenerator.traffic_class_for(index)`: a deterministic 20-slot pattern resolves to 13
sedans, 3 coupes, 1 muscle car, 2 vans, and 1 bike per cycle. `TrafficCar` builds its procedural
class body with the matching collision box and lamps, while the sedan keeps its imported GLB path.
Class stats, prices, and theft bonuses live in `VehicleClass`; procedural bodies and layouts live
in `VehicleBody`.

## What is global and what is streamed

| Owner | Content |
| --- | --- |
| `CityCell` (streamed) | Sidewalk slabs, buildings, curbs, streetlights, neon, windows, shopfronts, interior shells and batched dressing, park furniture, street props, fountains, the Ash Clock tower, wet-weather puddle batches |
| `CityGenerator` (global) | Ground plane, lane paint, traffic signals, sidewalk graph, traffic director |
| Gameplay (global) | Player, drivable cars, ambient traffic, pedestrians, mission markers |

Global content survives every cell boundary. A car parked in an unloaded cell keeps its identity;
only the static geometry disappears. The pedestrian pool is global too: its distance LOD reads
only the player position, so cell churn never despawns a walker. Hidden walkers recycle onto
sidewalk nodes around the player as the local working set empties.

## Budgets and measured results

Measured on the target Apple-silicon machine with Godot 4.7.2 headless (2026-12-06, R9-2/R9-3 gate):

| Metric | Result |
| --- | --- |
| Cell plan max | 24.83 ms |
| Cell build p95 / max | 4.86 ms / 4.98 ms |
| Streaming main-thread p95 / max | 4.97 ms / 5.22 ms (budget 7 ms p95, 16.7 ms ceiling) |
| Resident cells, peak | 9 (3 × 3 ring with hysteresis) |
| Missing visible cells | 0 frames |
| Node count, 60 s sweep | 9,297 → 9,789 (peak 10,566) |
| Static memory, 60 s sweep | 448.2 → 453.5 MB (peak 458.5 MB) |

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
- Building LODs and impostors are not implemented; every resident cell keeps full meshes.
  Interiors are batched per cell but are not portal-culled.
- Ground and lane paint are global meshes, which is fine at 1.66 km but will need chunking before
  a 4 km² city.
- Traffic spawns uniformly across the grid, and pedestrian spawns use a 45% central / 55%
  citywide split; density is not yet weighted by district character. Vehicle classes are mixed
  citywide with the same deterministic pattern.
- Storefronts are procedural assemblies rather than authored kits; more sign shapes and bespoke
  frontages remain.

## Related

- [World streaming](world-streaming.md)
- [Scale and texel audit](scale-and-texel-audit.md)
- [Architecture](architecture.md)
- [World design](../02-game-design/world-design.md)
- [ADR-0004: procedural city generation](../06-adr/0004-procedural-city-generation.md)
