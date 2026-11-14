# World Design

**Status:** Active
**Last updated:** 2026-11-14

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
neon signage, and through-traffic. It is a test bed, not canon geography.

### Map size target

- Full game: approximately **2.0 km × 2.0 km** of playable land (4 km²), plus water.
- Road network: one diagonal avenue, 6 arterial roads, ~40 side streets.
- Blocks: 120–160, with 30–40 enterable interiors.
- Streaming cell: 128 m × 128 m, with a 256 m loaded radius.

## Vertical slice map

The slice is a 5×5 grid of 40 m blocks separated by 14 m roads. Block centres are spaced 54 m
apart. Overall playable extent is roughly 270 m × 270 m.

```
        -108   -54     0     54    108          X →
   -108  ┌────┬────┬────┬────┬────┐
         │ B  │ B  │ B  │ B  │ B  │
    -54  ├────┼────┼────┼────┼────┤
         │ B  │ B  │ B  │ B  │ B  │
      0  ├────┼────┼────┼────┼────┤   ← player spawns on the road at (0, 27)
         │ B  │ B  │ ★  │ B  │ B  │      pickup at (18, 18)
     54  ├────┼────┼────┼────┼────┤      delivery at (72, 18)
         │ B  │ B  │ B  │ B  │ B  │
    108  └────┴────┴────┴────┴────┘
          B = building block, ★ = central block
```

### Slice generation rules

- **Grid:** 5×5 blocks, deterministic seed `20261114`.
- **Block plot:** 40 × 40 m, with a 4 m sidewalk margin. Buildings occupy the inner 32 × 32 m.
- **Road:** 14 m wide between blocks, two lanes, no traffic lights in the slice.
- **Buildings:** 1–4 boxes per block, 8–40 m tall, muted concrete palette, occasional neon facade
  sign. All buildings are solid.
- **Street furniture:** one streetlight per block corner, lane dashes on every road.
- **Lighting:** fixed dusk. Warm directional sun, cool ambient sky, light purple fog, glowing
  neon and headlights.
- **Ambient population:** 14 traffic cars, 14 pedestrians.
- **Drivable vehicles:** 3, parked on roads near the spawn.
- **Landmarks (slice):** the tallest building (central block, north-east corner) and a magenta
  neon sign on the block east of spawn.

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

## Future: streaming and LOD

The slice loads one small scene at once. The full city will stream 128 m cells with:
- 3 LOD levels for buildings (full, simplified, impostor).
- Collision only within 96 m.
- Traffic/pedestrian simulation within 150 m; statistical simulation beyond.
- Occlusion and portal culling for interiors.

See [world-streaming.md](../03-technical/world-streaming.md).
