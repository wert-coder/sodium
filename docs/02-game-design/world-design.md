# World Design

**Status:** Active
**Last updated:** 2026-12-17

This document covers city structure, districts, the vertical-slice map, and generation rules.

## Design goals

1. **Legible:** the player can navigate by landmarks and street hierarchy without a minimap.
2. **Dense:** every block has a reason to exist.
3. **Layered:** main roads, side streets, alleys, rooftops, and the waterfront offer different
   routes and different risks.
4. **Alive:** traffic, pedestrians, and schedules make the city work without the player.

## Full-game city concept

Nightfall City sits on a harbour. The map is bounded by water to the west, hills to the east, and
a rail corridor to the north. A diagonal avenue cuts the grid from the port to uptown, creating
triangular blocks and memorable intersections.

### Districts

| District | Identity | Economy | Landmark | Risk |
| --- | --- | --- | --- | --- |
| **The Docks** | Industrial, fog, cranes, containers | Smuggling, labour | Harbour crane "Old Maud" | High police presence at night |
| **Ash Row** | Working-class terraces, pubs, laundries | Protection, debt | The Ash Clock tower | Tight streets, high witnesses |
| **Meridian** | Corporate towers, glass, plazas | Espionage, white-collar crime | Meridian Spire | Private security, cameras |
| **Lowline** | Clubs, neon, hotels, rain | Drugs, extortion, nightlife | The Lowline sign | Crowds, rivals, noise |
| **The Cut** | Elevated rail, market, pawn shops | Fencing, courier work | Rail viaduct | Verticality, trains |
| **Sable Point** | Old money, mansions, cliffs | Heists, blackmail | Sable House | Gated, isolated, lethal response |

The playable slice spans **Lowline**, **Ash Row**, **Kilnworks**, and **Meridian**: mixed mid-rise
buildings, neon signage, and through-traffic. It is a test bed, not canon geography. In game the
commercial district carries the Lowline name on the HUD, map, and police panel, plus the street
kit: a neon band over the shopfronts, projecting blade signs, denser awnings, and rain-slick
streets. Its enterable frontages include a nightclub and hotel lobbies, and the fixed landmark
tower carries oversized lit boards and a neon crown. The west and north residential terraces carry
the Ash Row name and a second landmark, the 43.5 m **Ash Clock** tower on its central plaza, with
terrace streets dressed by wheelie bins, notice boards, post boxes, bike racks, and utility
cabinets. The east and south rail belt carries the **Kilnworks** name and a third landmark, a 68 m
brick stack on the industrial plaza at block `(25, 16)`, with oil drums, pallet stacks, and tyre
stacks on the kerbs and a warehouse and workshop that the player can enter. The north-east belt
carries the **Meridian** name and the district's 168 m **Meridian Spire** on block `(20, 12)`,
ringed by curtain-wall towers, clipped planters, directory totems, bollard clusters, and an
enterable exchange reception, open trading floor, and transit concourse.

### Map size target

- Full game: approximately **2.0 km × 2.0 km** of playable land (4 km²), plus water.
- Road network: one diagonal avenue, 6 arterial roads, ~40 side streets.
- Blocks: 120–160, with 30–40 enterable interiors.
- Streaming cell: 128 m × 128 m, with a 256 m loaded radius.

## Current map (0.3–0.6)

The playable city is a 31 × 31 plan with an authored street survey: block widths run 34–47 m and
road widths 9.5–21.5 m, with each block centre and road width coming from per-axis tables instead
of a fixed pitch. The footprint is about **1.66 km × 1.66 km** (roughly 2.8 km²) and tiles exactly
from −830 m to +830 m. Block `(15, 15)` sits at world origin, so the original 5 × 5 slice — and
every spawn and mission coordinate — remains the centre of the larger city. The original core
keeps its 14 m roads and pinned block centres.

```
   31 × 31 blocks, authored per-axis street tables, 128 m streaming cells

   west terraces / Ash Row      downtown core / Lowline      industry / rail belt
   ┌──────────────────────────────────────────────────────────────┐
   │  rowhouse terraces  ·   towers, shops, service courts  · sheds│
   └──────────────────────────────────────────────────────────────┘
                              ↑
                     block (15,15) = world origin
                     spawn, safehouse, dummy, missions unchanged
```

### Generation rules

- **Grid:** 31 × 31 blocks, deterministic seed `20261114`. X and Z each have authored block-centre
  and width tables, and every road keeps its own width; the 31 × 31 indexing API is unchanged.
- **Block plot:** 34–47 m wide per axis, with a 4 m sidewalk margin. Core slice blocks stay 40 m.
- **Road:** 9.5–21.5 m carriageways (core roads 14 m) with one wide marked travel lane per
  direction, double-solid centre line, edge lines, zebra crossings, and fixed-time signals at every
  intersection. The traffic lane offset scales with the carriageway width.
- **Districts:** an authored spatial table, not radius rings — 130 downtown blocks around the old
  crossing, 199 commercial blocks along the south seam, 374 residential blocks across the west and
  north, 235 industrial blocks on the east and south rail belt, and 23 corporate blocks on the
  north-east belt for Meridian. Each district has its own palette, height range, window
  density, and neon chance.
- **Block kinds:** 887 building blocks (with two sidewalk benches on a hashed edge), 36 parks
  (grass, paths, trees, benches), 38 plazas (paving, fountain, benches), one fixed landmark tower,
  one fixed Ash Clock plaza (paving, clock tower, trees, benches, planters), one fixed Kilnworks
  plaza (paving, brick stack, trees, benches, planters), one fixed Meridian plaza (paving, Spire,
  directory totems, planters), and one fixed spawn plaza. The four blocks facing the Ash Clock are
  forced to buildings so the home terraces exist, the two blocks beside the Kilnworks stack are
  forced to buildings so the warehouse and workshop frontages exist, and three Meridian blocks
  around the Spire are forced to buildings so the exchange, trading floor, and concourse exist.
- **Buildings:** 3,289 total, 8–150 m tall, massed by typology — downtown towers with rear annexes,
  commercial perimeter walls around service courts, residential rowhouse terraces, industrial
  sheds with working yards, and Meridian curtain-wall towers with low annexes or mirrored twin
  towers. Tiered setbacks above 32 m and 80 m, articulated podiums, cornices, balconies, rooftop
  boxes, antennas, water tanks, warm/cool/dark window grids, ground-floor storefronts, and neon
  bands; Meridian facades use cool glass bands, vertical fins, and a denser window grid.
- **Interiors:** 577 enterable ground-floor frontages across four archetypes and twelve floor
  plans, with a real doorway, interior collision, batched furniture, and practical lighting.
  Twelve frontages also carry a real stair and upper room: seven apartments above shops
  (mixed-use) and five office workrooms. The two authored Kilnworks frontages add a warehouse
  with steel racking and a roller door and a workshop with a bench, lockers, and parts shelves.
  The three authored Meridian frontages add an exchange reception, an open trading floor, and a
  transit concourse with a working concierge desk.
- **Street furniture:** four streetlight poles per block (two carrying practical lights) plus
  hydrants, bins, benches, bollards, bus stops, planters, lane dashes, double-yellow centre lines,
  white edge lines, zebra crosswalks, and raised curbs. Lowline adds a wider street prop kit — 199
  poster columns, 398 newspaper boxes, 199 bike racks with parked bikes, 199 utility cabinets, and
  53 chalk-lined sandwich boards — clustered on each block's curb hub. Ash Row adds 374 news boxes,
  374 bike racks, 374 utility cabinets, 748 wheelie bins, 374 notice boards, and 374 post boxes.
  Kilnworks adds 705 oil drums, 470 pallet stacks, and 235 tyre stacks. Meridian adds 46 clipped
  planter boxes, 23 illuminated directory totems, and 69 steel bollards in 23 clusters. Street
  benches sit on every building block and are crafted into the same batched seat/back/leg geometry
  as park benches; only park benches spawn the slim path lamps.
- **Lighting and weather:** a full day-night cycle drives sun/moon, sky, exposure, window glow, and
  practicals; five weather states add rain, fog, wet streets, deterministic gutter puddles,
  lightning, and thunder. Wet asphalt cuts grip, acceleration, steering response, and braking;
  ambient traffic brakes earlier and dims its spot beams in daylight.
- **Ambient population:** 48 traffic cars, a 160-walker pedestrian pool (24 kept around the spawn
  and safehouse, 32 active near the player through distance LOD), plus parked drivable cars. The
  `CitySchedule` rules hurry commuters during rush hour, let the crowd linger at night, send walkers
  indoors when it rains, and slow the traffic flow after dark and on wet roads. Idle walkers mix
  look-arounds with talk, phone, smoke, lean, and bench-sit beats, or shelter under an enterable
  doorway in heavy rain.
- **Landmarks:** the 150 m Lowline tower on block `(16, 15)`, the 43.5 m Ash Clock on residential
  block `(6, 16)` at `(-486, 0, 54)`, the 68 m Kilnworks brick stack on industrial block
  `(25, 16)` at `(533.88, 0, 54)` with its two flues and boiler house, the 168 m Meridian Spire on
  block `(20, 12)` at `(267.62, 0, -162)` with three glass tiers, fins, a neon crown, and a
  mast beacon, and the safehouse plaza on `(15, 16)`.

### Spawn and mission geography

| Point | Coordinates (x, y, z) | Purpose |
| --- | --- | --- |
| Player spawn | (0, 0.2, 27) | On the road south of the central block, facing north |
| Drivable car 1 | (−8, 0, 27) | 8 m west of spawn |
| Drivable car 2 | (27, 0, −40) | North-east road |
| Drivable car 3 | (−27, 0, 60) | South-west road |
| Package pickup | `focus_reception` anchor | Indoors at the forced reception facing the safehouse plaza |
| Delivery | (72, 0.13, 18) | Sidewalk, south-east corner of the landmark block at (54, 0) |

Distances are tuned so the first mission is a 1–2 minute walk or a 30-second drive.

Ash Row's authored contracts resolve these anchors rather than hand-placed coordinates:

| Anchor | Coordinates (x, y, z) | Purpose |
| --- | --- | --- |
| `ash_clock` | (−486, 0.14, 63) | Paving south of the Ash Clock tower |
| `ash_clock_north` | (−486, 0.14, 45) | North bench of the clock plaza |
| `ash_clock_kerb` | (−486, 0.14, 67.5) | Kerb drop on the clock plaza |
| `home_ash_row_west` | (−526.75, 0.12, 44.53) | West terrace front room |
| `home_ash_row_east` | (−445.37, 0.12, 44.96) | East terrace front room |
| `home_ash_row_north` | (−492.70, 0.12, 14.02) | North terrace front room |
| `home_ash_row_south` | (−495.77, 0.12, 94.26) | South terrace front room |

Kilnworks' contracts resolve the stack plaza, the two authored frontages, and the nearest
industrial loading bay on each compass side. Dock and front-room coordinates below are for seed
`20261114`; they are resolved from the generated city rather than pinned:

| Anchor | Coordinates (x, y, z) | Purpose |
| --- | --- | --- |
| `kilnworks_gate` | (533.88, 0.14, 63) | Paving south of the stack |
| `kilnworks_north` | (533.88, 0.14, 45) | Paving north of the stack |
| `kilnworks_kerb` | (533.88, 0.14, 67.5) | Kerb drop at the gate |
| `kilnworks_warehouse` | (481.86, 0.12, 54.19) | Warehouse front room |
| `kilnworks_workshop` | (544.70, 0.12, 106.89) | Workshop front room |
| `kilnworks_warehouse_kerb` | (488.06, 0.12, 54.19) | Warehouse kerb |
| `kilnworks_workshop_kerb` | (550.90, 0.12, 106.89) | Workshop kerb |
| `kilnworks_dock_north` | (549.56, 0.12, 6.98) | Nearest loading bay north of the stack |
| `kilnworks_dock_south` | (582.14, 0.12, 121.83) | Nearest loading bay south of the stack |
| `kilnworks_dock_east` | (602.55, 0.12, 40.35) | Nearest loading bay east of the stack |
| `kilnworks_dock_west` | (487.28, 0.12, 97.01) | Nearest loading bay west of the stack |

Meridian's contracts resolve the Spire forecourt, its north side, and the three authored
frontages. Coordinates below are for seed `20261114`; the anchors are resolved from the generated
city rather than pinned:

| Anchor | Coordinates (x, y, z) | Purpose |
| --- | --- | --- |
| `meridian_spire` / `meridian_gate` | (267.62, 0.14, -152) | Plaza paving south of the Spire |
| `meridian_north` | (267.62, 0.14, -172) | Paving north of the Spire |
| `meridian_kerb` | (267.62, 0.14, -147.5) | Kerb drop at the gate |
| `meridian_exchange` | (228.85, 0.12, -161.17) | Exchange reception desk |
| `meridian_exchange_kerb` | (235.05, 0.12, -161.17) | Exchange kerb |
| `meridian_floor` | (308.65, 0.12, -161.22) | Open trading floor |
| `meridian_floor_kerb` | (302.45, 0.12, -161.22) | Trading floor kerb |
| `meridian_concourse` | (267.12, 0.12, -120.85) | Concourse information desk |
| `meridian_concourse_kerb` | (267.12, 0.12, -127.05) | Concourse kerb |

## Streets and movement rules

- **Sidewalks** are visual in the slice (no step collision) so the player never gets stuck on a
  curb. Production will use ramps and step-up logic.
- **Roads** are flat and open; the player can walk anywhere.
- **Buildings** block movement and camera. The camera spring arm pulls in when obstructed.
- **World bounds:** the slice has no invisible walls; the ground extends beyond the blocks and the
  player can walk into the empty outskirts. Production will use water, hills, or fences.

## Points of interest (full game)

| Type | Function | Example |
| --- | --- | --- |
| Safehouse | Save, wardrobe, garage, bed (time skip) | A rented room above a laundromat |
| Shop | Buy tools, food, clothes | 24/7 corner store |
| Garage | Store, repair, customise vehicles | Dockside workshop |
| Contact | Give and receive jobs | A fixer in a hotel bar |
| Activity | Optional systemic fun | Street race, fight club, courier route |
| Landmark | Navigation and identity | Meridian Spire, Ash Clock |
| Interior | Mission or social space | Club, warehouse, apartment |

## Level design rules

1. **Every street is a set:** it must have a clear entrance, exit, and at least one shortcut.
2. **Cover and climb:** production blocks need waist-high cover, ledges, and fire escapes.
3. **Landmark visibility:** from any street, a player should see at least one landmark or a
   distinctive sign.
4. **Readable junctions:** no blind T-junctions without signage or a sightline.
5. **Mission-first, then decorate:** blockouts are tested with the player before art passes.
6. **No copy-paste blocks:** reuse kits, vary composition, colour, signage, and props.

## Streaming and LOD

The city already streams 128 m cells: 196 cells cover the 14 × 14 grid with a 3 × 3 resident
ring, hysteresis at the edges, and a 7 ms main-thread p95 budget. Buildings and interiors load and
unload with their cell; cars, pedestrians, and mission state stay global.

Still ahead:
- 3 LOD levels for buildings (full, simplified, impostor).
- Collision only within 96 m.
- Traffic/pedestrian simulation within 150 m; statistical simulation beyond.
- Occlusion and portal culling for interiors.

See [world-streaming.md](../03-technical/world-streaming.md).
