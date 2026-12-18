# ADR-0008 — Authored per-axis street plan

- **Status:** Accepted
- **Date:** 2026-12-18
- **Deciders:** Project lead
- **Related:** [World generation](../03-technical/world-generation.md), [World design](../02-game-design/world-design.md), [ADR-0004](0004-procedural-city-generation.md)

## Context

The 31 × 31 city shipped as a uniform grid: every block 40 m square, every road 14 m wide, a
54 m pitch. It was cheap to generate and easy to test, but it read as a spreadsheet from the
street and from the map. E6-3 needs a third district with its own identity, and district identity
starts with the shape of the streets, not only with palette and props.

A fully irregular plan with diagonal avenues would be the most realistic option, but diagonals
cut across slabs, curbs, lane paint, the sidewalk graph, traffic lanes, the map, and cell
clipping at the same time. That is a much larger change than the content milestone can absorb.
Doing nothing would leave every district on the same grid and weaken the third-district work.

## Decision

Generate the city from **authored per-axis tables**: one block-centre list and block-width list
for X, one for Z, and a carriageway width per road. The plan still indexes as 31 × 31 blocks and
keeps `block_center()`, `road_centers`, and the existing mission anchors. `road_centers_x`,
`road_centers_z`, and the width arrays are authoritative; `road_centers` remains a sorted union
alias for probes and older tools.

District membership becomes an authored spatial table (`DISTRICT_ROWS`) instead of radius rings,
and building massing follows district typology: downtown towers with rear annexes, commercial
perimeter walls around service courts, residential rowhouse terraces, and industrial sheds with
yards. Roads remain axis-aligned.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Keep the uniform grid | Cheapest; all probes and tools already fit | Every district reads the same; weakens E6-3 | Rejected |
| Full irregular plan with diagonal avenues | Most realistic street hierarchy | Touches slabs, curbs, paint, graph, traffic, map, and cells together | Deferred |
| Authored per-axis tables (chosen) | Real variation in block depth and road width; contained change; anchors preserved | More authored data to maintain; still axis-aligned | Chosen |
| Hand-author the whole map | Highest quality control | Slow, locks the layout before systems settle | Rejected for now |

## Consequences

### Positive

- Arterial roads, narrow side streets, and varied block depths now read as a survey rather than a
  spreadsheet.
- Districts have different block silhouettes before materials and props: towers, perimeter courts,
  terraces, and sheds.
- The 31 × 31 indexing API and every pinned slice anchor survive, so missions, safehouse, traffic,
  police, and tests do not need a coordinate migration.
- Lane offsets scale with carriageway width, so narrow streets no longer force a boulevard lane.

### Negative / accepted costs

- The tables must tile exactly; a bad width creates an overlap or gap that the acceptance suites
  catch only after generation.
- Block and road dimensions are no longer a single constant. `BLOCK_SIZE`, `ROAD_WIDTH`, `PITCH`,
  and `LANE_OFFSET` remain as compatibility aliases for synthetic probes, not as descriptions of
  the whole city.
- The plan is still axis-aligned. Triangular blocks and diagonal avenues remain later work.

### Follow-ups

- Add diagonal avenues and triangular blocks only as a cross-subsystem change with its own ADR.
- Weight traffic and pedestrian density by district character.
- Refresh the map styling now that road widths and block sizes vary.
- Keep the census and screenshot scenarios in the acceptance loop whenever the tables move.

## Review date

Revisit when E6-3's third district is playable. If the authored tables make district authoring
slower than hand-placing blocks, or if the map still reads as a grid at street level, reconsider
the balance between authored tables and procedural variation.
