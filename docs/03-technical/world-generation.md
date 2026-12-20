# World Generation

**Status:** Implemented through E6-5; LOD impostors and production kits pending
**Last updated:** 2026-12-20

## Shape of the city

Nightfall City is a deterministic 31 × 31 plan built from authored per-axis street tables rather
than a uniform grid. Each block owns its centre and width on X and Z, and each road keeps its own
carriageway width, so the survey reads like a real city: a few wide arterials, narrower side
streets, and block depths that vary with what was built on them. Blocks run 34–47 m wide and roads
9.5–21.5 m; the original core streets keep their 14 m width. The plan tiles exactly from −830 m to
+830 m on both axes — about **1.66 km × 1.66 km**, roughly 2.8 km². Block `(15, 15)` remains centred
on world origin, which keeps the original vertical-slice spawn, safehouse, training dummy, and
mission coordinates unchanged. The 31 × 31 indexing and `block_center()` API are unchanged;
`road_centers_x`, `road_centers_z`, and the matching width arrays are authoritative, while
`road_centers` stays a sorted union alias for probes.

The growth kept the slice anchors pinned: blocks 12–19 on X and blocks 12–17 on Z retain their old
centres, block 6 stays at `-486` m with a 40 m width, the core roads and the spawn road at centre
`27` keep 14 m carriageways, block `(15, 15)` stays at `(0, 0)`, the safehouse lot stays at
z 34.3–43.3, and the landmark `(16, 15)`, Ash Clock `(6, 16)`, and `(19, 17)` centre `(216, 108)`
do not move.

| Parameter | Value |
| --- | --- |
| Blocks | 31 × 31 (961) |
| Block width | 34–47 m (per axis, authored table) |
| Road width | 9.5–21.5 m (core roads 14 m) |
| Block pitch | Variable |
| Plan extent | −830 m to +830 m per axis |
| Streaming cell | 128 m |
| Streaming cells | 14 × 14 (196) |
| Seed | `20261114` |
| Buildings | 3,289 |
| Block kinds | 887 buildings, 38 plazas, 36 parks |
| Sidewalk graph | 3,844 nodes, 7,444 edges, 3,600 crossings |
| Ambient traffic | 48 cars (20-slot class mix: 13 sedan, 3 coupe, 1 muscle, 1 van, 1 bike) |
| Pedestrians | 160 pooled |
| Active pedestrians | 32 target within 115 m of the player |
| Spawn-area walkers | 24 on the centre block and its four neighbours |

The old 5 × 5 slice is the centre of the plan. Nothing about the mission layout moved; the city
grew around it.

## Districts

District membership is an authored spatial table (`DISTRICT_ROWS`, one row per Z block) rather
than distance rings. Downtown grew around the old crossing, Ash Row holds the west terraces,
industry owns the east and south rail belt, and commercial streets fill the seams. The borders no
longer read as circles; `(17, 15)` and `(17, 17)` are both downtown while `(30, 15)` is industrial.

| District | Blocks | Buildings | Height range | Character |
| --- | --- | --- | --- | --- |
| Downtown | 130 | 185 | 45–110 m | Towers, deep street canyons, dense lit windows, frequent neon |
| Lowline (commercial) | 199 | 401 | 18–55 m | Mid-rise offices and shops, brightest storefronts, dense signage |
| Residential | 374 | 2,391 | 9–28 m | Low rowhouse terraces, water tanks, more parks, sparse neon |
| Industrial | 235 | 270 | 8–18 m | Wide sheds, few windows, plain facades, no storefronts |
| Meridian | 23 | 42 | 14–140 m | Glass curtain-wall towers, low annexes, cool neon, dense windows |

Each district owns a colour palette (`DOWNTOWN_COLORS`, `COMMERCIAL_COLORS`, and so on). Colours
are pre-created as shared materials so cells never multiply material resources.

`DISTRICT_STREET_STYLE` adds street dressing per district: awning and sign-box palettes, how often
a bay gets one, and the neon colours. Lowline runs denser awnings and sign boxes, magenta, cyan,
violet, and amber neon, a continuous band above the shopfronts, and projecting blade lightboxes.
The style changes colours and thresholds only, so the block RNG keeps the same draw count and the
city layout stays stable. The band and blade gates are hashed from the building footprint instead
of drawn from the block RNG. Meridian uses the same table with a cool cyan, white, and pale-gold
palette, sparse awnings, no blade signs, and strips added to the roof-edge pass.

## Block kinds

Every block is planned once at startup from its own seed. 887 blocks build, 36 are parks, and 38
are plazas:

| Kind | Chance | Contents |
| --- | --- | --- |
| `buildings` | Most blocks (887) | 1–8 buildings depending on district, plus two sidewalk benches |
| `park` | 2–8% by district (36) | Grass, crossed paths, trees, benches, planters |
| `plaza` | 1–5% by district (38) | Paved square, fountain where planned, trees, benches |
| Landmark | Fixed block `(16, 15)` | A single 30 × 30 m, 150 m tower |
| Ash Clock plaza | Fixed block `(6, 16)` | Residential plaza with a 43.5 m clock tower in place of the fountain |
| Kilnworks plaza | Fixed block `(25, 16)` | Industrial plaza with a 68 m brick stack in place of the fountain |
| Meridian plaza | Fixed block `(20, 12)` | Corporate plaza with the 168 m Meridian Spire in place of the fountain |
| Spawn plaza | Fixed block `(15, 16)` | The safehouse plaza, kept clear to the north |

The landmark, Ash Clock plaza, Kilnworks plaza, Meridian plaza, and spawn plaza are fixed so the
opening view, Ash Row's centre, Kilnworks' gate, Meridian's exchange, and the safehouse approach
stay readable. The four blocks facing the Ash Clock — `(5, 16)`, `(7, 16)`, `(6, 15)`, and
`(6, 17)` — are forced to `buildings` so the authored home terraces and their mission anchors always
exist. The warehouse `(24, 16)` and workshop `(25, 17)` blocks are forced to `buildings` and their
first shed is forced enterable, so the Kilnworks frontages always exist. The exchange `(19, 12)`,
trading floor `(21, 12)`, and concourse `(20, 13)` blocks are forced to `buildings`, and each
front hall is forced enterable with its authored layout, so the Meridian frontages always exist.
Every other block is seeded, so two runs of the same build produce the same city. The landmark
tower carries two oversized 14 m sign boards on its first tier — gold facing south toward the
plaza, teal facing west — each with a neon underline, plus a four-band neon crown around the top
tier. The boards reuse the procedural shop-sign batch, so they need no extra material and no
extra draw call.

## Buildings

A building spec contains its base centre, footprint, height, colour, tiers, roof props, window
settings, and an optional storefront.

- **Massing by typology.** Downtown parcels get one or two towers with a rear annex; commercial
  blocks build perimeter street walls around a service court; residential blocks build attached
  rowhouse terraces in runs of three or four; industrial blocks build one shed with a working yard,
  or two sheds split along the long axis; Meridian blocks build a single glass tower with a low
  annex across a service court, or mirrored twin towers. The block silhouette differs by district
  before materials, signage, or props are applied.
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
- **Neon.** Downtown, commercial, and Meridian blocks may get a roof-edge band and one or two
  vertical strips.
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
  shared fixtures try that edge first, so most blocks read as one street hub. Across the commercial
  ring the kit places 199 poster columns, 398 newspaper boxes, 199 bike racks, 199 cabinets, and
  53 sandwich boards, all at least 0.65 m off the walking line. Columns and racks weld into the
  street-furniture batch; boxes, cabinets, boards, bikes, and kiosk bands ride per-instance colour
  MultiMeshes. Every family contributes one coarse collision box to the shared prop body.
- **Ash Row street props.** The same `DISTRICT_PROP_STYLE` table gives the residential blocks their
  own six-piece kit: one news box, one bike rack, one utility cabinet, two wheelie bins, one
  notice board, and one post box per block. Across the 374 residential blocks that comes to 374
  notice boards, 748 wheelie bins, 374 post boxes, 374 news boxes, 374 bike racks, and 374
  cabinets (772 news boxes, 573 bike racks, and 573 cabinets city-wide once Lowline is included).
  Notice boards carry pinned paper sheets, wheelie bins use a coloured lid and dark body, and post
  boxes are a deep red pillar. The new families reuse the same welded bodies and per-instance
  colour MultiMeshes, keep the same 0.65 m walking-line clearance, and add one coarse collision box
  per family. The layout digests and other districts' kits stay unchanged.
- **Kilnworks street props.** The industrial style adds three working-yard families: a run of
  three oil drums with painted bands, a pair of pallet stacks with a crate, and one tyre stack.
  Across the 235 industrial blocks the kit places 705 oil drums, 470 pallet stacks, and 235 tyre
  stacks, all at least 0.65 m off the walking line. Drums use a shared cylinder batch with
  per-instance colour, pallets weld into a board batch, and tyres ride a shared cylinder batch;
  each family contributes one coarse collision shape. The industrial style deliberately omits the
  residential and commercial props so the Ash Row and Lowline locality checks stay meaningful.
- **Meridian street props.** The Meridian style adds three corporate-plaza families: two clipped
  planter boxes with low hedges, one directory totem with a glowing cyan panel, and one cluster of
  three steel bollards with lit caps. Across the 23 Meridian blocks that comes to 46 planter boxes,
  23 directory totems, and 69 bollards (23 clusters). They reuse the shared box and metal batches,
  keep 0.65 m clearance from the sidewalk walking line, and contribute coarse collision shapes to
  the shared prop body. The blocks are appended after the existing district kits and gated by
  district counts, so no legacy district's RNG stream or layout digest moves.
- **Ash Clock.** Block `(6, 16)` is forced to a residential plaza at `(-486, 0, 54)`; its
  fountain is replaced by a 43.5 m freestanding clock tower. The cell builds a brick plinth and
  shaft, stone lower and upper cornices, four corner pinnacles, a clock stage with four emissive
  cream faces (metal rim, minute and hour hands, hub), a pyramidal slate roof, and a finial. One
  solid collision box covers the full 8.4 m base, and the tower is a fixed landmark rather than
  an interior anchor. The three plaza anchors (`ash_clock`, `ash_clock_north`, `ash_clock_kerb`)
  resolve to the paving, north bench, and kerb around it.
- **Kilnworks stack.** Block `(25, 16)` is forced to an industrial plaza at `(533.88, 0, 54)`; its
  fountain is replaced by a 68 m brick stack. The cell builds a square plinth and stone cap, a
  tapered brick shaft with three stone bands, a metal crown, an emissive ember throat, two shorter
  brick flues with metal caps, and a brick boiler house with a slate roof and three dark windows.
  A cylinder collision covers the shaft and a box collision covers the boiler house. The gate,
  north, and kerb anchors (`kilnworks_gate`, `kilnworks_north`, `kilnworks_kerb`) resolve to the
  paving around it; four `kilnworks_dock_*` anchors resolve the nearest industrial loading bay on
  each compass side.
- **Meridian Spire.** Block `(20, 12)` is forced to a plaza at `(267.62, 0, -162)`; its fountain is
  replaced by a 168 m glass tower, taller than the 150 m Lowline tower. The cell builds three
  stepped glass tiers with horizontal floor bands, vertical corner fins, a lit entrance canopy, a
  neon crown, and a mast with a beacon, with one coarse collision box covering the base. The
  directory totems, planters, paths, trees, and benches stay on the surrounding paving. The plaza
  anchors (`meridian_spire`, `meridian_gate`, `meridian_north`, `meridian_kerb`) and the exchange,
  trading floor, and concourse anchors with their `_kerb` variants resolve around it.

## Interiors

A subset of street frontages is genuinely enterable. The plan stores an interior spec with the
building; the owning cell carves the ground floor when it builds:

- **Carving.** The first-tier mesh and collision split at the storefront band. Solid side and rear
  masses close the shell, a lintel closes the facade above a **1.8 × 2.35 m** doorway, and two
  glazed infills frame the opening. A plaster room with floor, ceiling, skirting, threshold, a
  propped glass leaf, and one practical light is batched into the cell.
- **Entry chance.** Commercial blocks 32%, downtown 22%, residential 26%. Industrial blocks never
  enter through the generic roll; the two authored Kilnworks sheds are forced to a warehouse and a
  workshop. The frontage across from the spawn plaza is forced to a reception office facing +Z so
  the First Job always starts indoors. The four terraces facing the Ash Clock are forced to home
  halls for the Ash Row anchors. Meridian's exchange, trading floor, and concourse frontages are
  forced enterable with a reception, open office, and concourse layout respectively; heights and
  facades use the real Meridian district while legacy districts keep their historical style path.
- **Ground plans.** Shops use market, boutique, or café floor plans; offices use reception or
  open-plan; residential buildings use a lobby bank or a home entry hall; Kilnworks uses a
  **warehouse** (steel racking, pallet stacks, roller door, painted walk line) or a **workshop**
  (bench, pegboard, lockers, parts shelves, drums). Meridian adds a **concourse** variant of the
  lobby with the bank, bench, elevator, and plant plus a central wood-and-metal information desk
  and a `concierge` work service. Lowline also turns a
  small slice of its market frontages into a **club** (bar, back-bar bottles, dance floor, DJ booth
  and speakers, booth seating) or a **hotel lobby** (reception desk and bell, key cubbies, luggage
  cart, waiting bench, elevator). The roll reuses the stored interior seed, so the city layout is
  unchanged. Counters, desks, shelving, coolers, benches, mailboxes, plants, and elevators differ
  per plan, and solid fittings get coarse collision boxes on the building body.
- **Upper rooms.** Twelve frontages currently qualify for a real upper floor: a straight stair
  with ramp collision, handrail, guard, landing, floor slab, practical light, and a carved room
  inside the first tier. Seven are apartments above shops, which makes them the city's mixed-use
  case; five are office workrooms above offices. Home halls and the concourse are skipped because
  their rear furniture occupies the stair strip.
- **Services.** Café, market, and club counters sell coffee and snacks, office front desks open
  the contract desk, and mailbox banks return flavour. The full map marks these interior services
  with amber dots; mission JSON can target a semantic anchor such as `focus_reception`.
- **Mission anchors.** `CityGenerator.interior_anchor()` resolves named room centres for authored
  contracts. A `<anchor>_kerb` suffix resolves the pavement outside that same frontage, so a beat
  can offer an indoor counter and a kerbside hand-off as two real approaches. Ash Row adds the
  clock anchors above and four terrace anchors (`home_ash_row_west`, `_east`, `_north`, `_south`)
  chosen by dominant axis around the clock, so the four always resolve to distinct residential
  homes. Kilnworks adds the gate, north, and kerb anchors around the stack, the warehouse and
  workshop front-room anchors, and four `kilnworks_dock_*` anchors that resolve the nearest
  industrial loading bay on each compass side. Meridian adds the Spire plaza anchors and the
  exchange, trading floor, and concourse room anchors with `_kerb` doorways.
- **No seam.** There is no loading screen, trigger volume, or teleport. The doorway is a real hole
  in the collision shell, the floor is within 5 cm of the sidewalk, and the player walks in under
  the normal movement controller.

Generated totals for seed `20261114`: **577 enterable frontages** — 455 residential (239 lobby
banks, 215 home halls, 1 concourse), 87 shops (34 cafés, 25 markets, 24 boutiques, 3 hotel
lobbies, 1 club), 33 offices (19 open-plan rooms, 14 receptions), and 2 industrial frontages
(1 warehouse, 1 workshop). Twelve have upper floors: seven apartments above shops (all
mixed-use) and five office workrooms.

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
| `CityCell` (streamed) | Sidewalk slabs, buildings, curbs, streetlights, neon, windows, shopfronts, interior shells and batched dressing, park furniture, street props, fountains, the Ash Clock tower, the Kilnworks stack, wet-weather puddle batches |
| `CityGenerator` (global) | Ground plane, lane paint, traffic signals, sidewalk graph, traffic director |
| Gameplay (global) | Player, drivable cars, ambient traffic, pedestrians, mission markers |

Global content survives every cell boundary. A car parked in an unloaded cell keeps its identity;
only the static geometry disappears. The pedestrian pool is global too: its distance LOD reads
only the player position, so cell churn never despawns a walker. Hidden walkers recycle onto
sidewalk nodes around the player as the local working set empties.

## Budgets and measured results

Measured on the target Apple-silicon machine with Godot 4.7.2 headless (2026-12-18, E6-2 city-plan
gate):

| Metric | Result |
| --- | --- |
| Cell plan max | 19.52 ms |
| Cell build p95 / max | 7.80 ms / 8.20 ms |
| Streaming main-thread p95 / max | 6.88 ms / 8.44 ms (local budget 7 ms p95; CI allows 17 ms p95 and a 25 ms frame) |
| Resident cells, peak | 9 (3 × 3 ring with hysteresis) |
| Missing visible cells | 0 frames |
| Node count, 60 s sweep | 9,053 → 9,330 (peak 9,706) |
| Static memory, 60 s sweep | 533.2 → 537.7 MB (peak 540.4 MB) |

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

- The street plan varies block and road widths but remains axis-aligned. True diagonal avenues and
  triangular blocks would touch slabs, curbs, paint, the sidewalk graph, traffic lanes, the map,
  and cell clipping together, so they remain deferred.
- Industrial sheds carry sawtooth roofs, silos, loading doors, canopies, and the Kilnworks stack
  cluster, but fences and bespoke yard dressing are still a future pass.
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
- [ADR-0008: authored per-axis street plan](../06-adr/0008-authored-irregular-street-plan.md)
