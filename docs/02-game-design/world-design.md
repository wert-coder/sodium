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

The slice represents a generic **central block** of Lowline/Ash Row: mixed mid-rise buildings,
neon signage, and through-traffic. It is a test bed, not canon geography. In game the commercial
ring carries the Lowline name on the HUD, map, and police panel, plus the street kit: a neon band
over the shopfronts, projecting blade signs, denser awnings, and rain-slick streets. Its enterable
frontages include a nightclub and hotel lobbies, and the fixed landmark tower carries oversized lit
boards and a neon crown. The residential ring carries the Ash Row name and a second landmark, the
43.5 m **Ash Clock** tower on its central plaza, with terrace streets dressed by wheelie bins,
notice boards, post boxes, bike racks, and utility cabinets.

### Map size target

- Full game: approximately **2.0 km × 2.0 km** of playable land (4 km²), plus water.
- Road network: one diagonal avenue, 6 arterial roads, ~40 side streets.
- Blocks: 120–160, with 30–40 enterable interiors.
- Streaming cell: 128 m × 128 m, with a 256 m loaded radius.

## Current map (0.3–0.6)

The playable city is a 31 × 31 grid of 40 m blocks separated by 14 m roads, with block centres
spaced 54 m apart. The footprint is about **1.66 km × 1.66 km** (roughly 2.8 km²). Block
`(15, 15)` sits at world origin, so the original 5 × 5 slice — and every spawn and mission
coordinate — remains the centre of the larger city.

```
   31 × 31 blocks, 54 m pitch, 128 m streaming cells

   industrial ring        residential        commercial        downtown
   ┌──────────────────────────────────────────────────────────────┐
   │  low sheds   ·   apartments / parks   ·   shops   ·  towers  │
   └──────────────────────────────────────────────────────────────┘
                              ↑
                     block (15,15) = world origin
                     spawn, safehouse, dummy, missions unchanged
```

### Generation rules

- **Grid:** 31 × 31 blocks, deterministic seed `20261114`.
- **Block plot:** 40 × 40 m, with a 4 m sidewalk margin. Buildings occupy the inner 32 × 32 m.
- **Road:** a 14 m boulevard between blocks with one wide 6.15 m marked travel lane per direction,
  double-solid centre line, edge lines, zebra crossings, and fixed-time signals at every
  intersection.
- **Districts:** downtown (≤ 3.5 blocks), commercial (≤ 8.5), residential (≤ 14), industrial
  (outer ring), each with its own palette, height range, window density, and neon chance.
- **Block kinds:** buildings (with two sidewalk benches on a hashed edge), parks (grass, paths,
  trees, benches), plazas (paving, fountain, benches), one fixed landmark tower, one fixed Ash
  Clock plaza (paving, clock tower, trees, benches, planters), and one fixed spawn plaza.
- **Buildings:** 1–6 per block, 8–150 m tall, tiered setbacks above 32 m and 80 m, articulated
  podiums, cornices, balconies, rooftop boxes, antennas, water tanks, warm/cool/dark window grids,
  ground-floor storefronts, and neon bands.
- **Interiors:** 528 enterable ground-floor frontages across three archetypes and nine floor
  plans, with a real doorway, interior collision, batched furniture, and practical lighting. Ten
  frontages also carry a real stair and upper room, dressed as an apartment or office workroom.
- **Street furniture:** two streetlights per block plus hydrants, bins, benches, bollards, bus
  stops, planters, lane dashes, double-yellow centre lines, white edge lines, zebra crosswalks,
  and raised curbs. Lowline adds a wider street prop kit — poster columns, newspaper boxes, bike
  racks with parked bikes, utility cabinets, and chalk-lined sandwich boards — clustered on each
  block's curb hub. Ash Row adds its own residential kit — a news box, bike rack, utility cabinet,
  two wheelie bins, a notice board, and a post box per block. Street benches sit on every building
  block and are crafted into the same batched seat/back/leg geometry as park benches; only park
  benches spawn the slim path lamps.
- **Lighting and weather:** a full day-night cycle drives sun/moon, sky, exposure, window glow, and
  practicals; five weather states add rain, fog, wet streets, deterministic gutter puddles,
  lightning, and thunder. Wet asphalt cuts grip, acceleration, steering response, and braking;
  ambient traffic brakes earlier and dims its spot beams in daylight.
- **Ambient population:** 48 traffic cars, a 160-walker pedestrian pool (24 kept around the
  spawn and safehouse, 48 active near the player through distance LOD), plus parked drivable
  cars. The `CitySchedule` rules hurry commuters during rush hour, let the crowd linger at
  night, send walkers indoors when it rains, and slow the traffic flow after dark and on wet
  roads. Idle walkers mix look-arounds with talk, phone, smoke, lean, and bench-sit beats, or
  shelter under an enterable doorway in heavy rain.
- **Landmarks:** the 150 m Lowline tower on block `(16, 15)`, the 43.5 m Ash Clock on residential
  block `(6, 16)` at `(-486, 0, 54)`, and the safehouse plaza on `(15, 16)`.

### Spawn and mission geography

| Point | Coordinates (x, y, z) | Purpose |
| --- | --- | --- |
| Player spawn | (0, 0.2, 27) | On the road south of the central block, facing north |
| Drivable car 1 | (−8, 0, 27) | 8 m west of spawn |
| Drivable car 2 | (27, 0, −40) | North-east road |
| Drivable car 3 | (−27, 0, 60) | South-west road |
| Package pickup | (18, 0.3, 18) | Sidewalk, south-east corner of central block |
| Delivery | (72, 0.3, 18) | Sidewalk, south-west corner of the block at (54, 0) |

Distances are tuned so the first mission is a 1–2 minute walk or a 30-second drive.

Ash Row's authored contracts resolve these anchors rather than hand-placed coordinates:

| Anchor | Coordinates (x, y, z) | Purpose |
| --- | --- | --- |
| `ash_clock` | (−486, 0.14, 63) | Paving south of the Ash Clock tower |
| `ash_clock_north` | (−486, 0.14, 45) | North bench of the clock plaza |
| `ash_clock_kerb` | (−486, 0.14, 67.5) | Kerb drop on the clock plaza |
| `home_ash_row_west` | (−552.1, 0.12, 108) | West terrace front room (kerb at −558.3) |
| `home_ash_row_east` | (−441, 0.12, 93.8) | East terrace front room (kerb at 87.6) |
| `home_ash_row_north` | (−477, 0.12, −13.6) | North terrace front room (kerb at −19.6) |
| `home_ash_row_south` | (−474.3, 0.12, 216) | South terrace front room (kerb at −468.1) |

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
