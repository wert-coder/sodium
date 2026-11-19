# Design Pillars

**Status:** Active
**Last updated:** 2026-11-14

Pillars are the four rules every feature is measured against. If a feature violates a pillar, it
does not ship, no matter how cool it is. Each pillar has a **test**: a question we can ask in a
design review.

---

## 1. A city with a pulse

The world must be legible and alive without the player. Streets have traffic logic; pedestrians
have destinations; shops have hours; the radio reacts to the district. The player should be able
to stand still for two minutes and see the city continue.

**Design implications**

- Simulate cheaply and consistently: lane-based traffic, sidewalk graphs, schedule-driven props.
- Prioritise **readability** over fidelity: silhouettes, lighting, signage, sound.
- Every district gets one landmark visible from most of the map.
- No empty filler blocks. If a block exists, it has a purpose (shops, homes, industry, park,
  landmark, or a mission location).

**Test:** Stand still in a random spot for two minutes. Can you describe what the city was doing?

---

## 2. Crime is a toolkit

Missions provide goals and constraints, not choreography. The same systems — vehicles, locks,
pockets, phones, reputation, violence, stealth — combine differently per job. The player should
be able to solve a problem in at least two meaningful ways.

**Design implications**

- Build verbs, not set pieces. Every mission uses verbs that also work in free roam.
- Design missions as **situations**: target, location, obstacles, escape routes.
- Failure states are recoverable and interesting: lose the cargo, not the save.
- The world reacts (police heat, NPC memory, prices) but does not moralise.

**Test:** Can this mission be completed in two ways that feel different? If not, redesign it.

---

## 3. Every trip is a story

The commute is content. Driving handling, radio, weather, shortcuts, and random encounters must
be enjoyable with no objective active. We will spend as much care on traversal as on missions.

**Design implications**

- Vehicle handling is a first-class feature with per-class character.
- The map rewards knowledge: shortcuts, alleys, ramps, secret parking.
- Ambient events (breakdowns, chases, deals, street races) can interrupt free roam.
- Fast travel exists but is never required and never free of cost.

**Test:** Can a player have a good 20-minute session without starting a mission?

---

## 4. Earn the view

Progression is visible and grounded. The player starts with a cheap car and a rented room; success
is measured in safehouses, vehicles, contacts, and access — not in numbers that go up. The city
should physically open up as reputation grows.

**Design implications**

- Money is tight early; jobs pay enough to matter but not enough to skip the game.
- Major purchases change how you move through the city (garage, boat, helicopter pad).
- Reputation unlocks **access**, not raw power: better jobs, better prices, safer routes.
- No level-up screen. The world is the character sheet.

**Test:** After four hours, can the player point at something in the world and say "I earned that"?

---

## Anti-pillars

These are explicitly *not* goals. They keep the project honest.

| Anti-pillar | Why not |
| --- | --- |
| Photoreal simulation | Cost, team size, and it dates quickly. Mood beats fidelity. |
| Endless map size | Density is more valuable than square kilometres at our scale. |
| Movie pretension | Cutscenes serve missions. The player is the camera. |
| Irony-first parody | We want investment, not detachment. |
| Punishing realism | Fun handling, forgiving checkpoints, clear feedback. |
| Live service / battle pass | A finished single-player game is the product. |

## How pillars are used

- Every epic in the backlog names the pillar it serves.
- Every milestone review asks: which pillar is strongest, which is weakest?
- Every cut feature is checked against the pillars before removal.
- If two pillars conflict, **pillar 1 (city) and pillar 2 (toolkit)** win over scope ambitions.
