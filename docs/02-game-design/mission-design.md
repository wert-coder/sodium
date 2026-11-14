# Mission Design

**Status:** Active
**Last updated:** 2026-11-14

## Philosophy

A mission is a **situation with a goal**, not a sequence of scripted events. The designer defines:

- **Goal:** what success means, in one sentence.
- **Location:** a space with multiple approaches.
- **Pressure:** time, witnesses, fragility, heat, weather, rivals.
- **Consequence:** money, reputation, world state, new access.
- **Escape:** at least two viable routes.

The player defines the method. If a mission only works one way, it is a cutscene with a driving
section, and it should be rewritten.

## Mission template

Every mission document uses this template:

| Field | Description |
| --- | --- |
| ID / name | Stable identifier and display name |
| Giver | Contact and location |
| Unlock | What the player must have done |
| Goal | One-sentence success condition |
| Setup | The situation and stakes |
| Beats | 3–6 major steps, each with a player decision |
| Approaches | At least two meaningfully different methods |
| Failure | What can go wrong, and how the player recovers |
| Reward | Cash, item, reputation, access |
| Consequence | Persistent change in the world |
| Content needs | Art, audio, animation, VO, scripting |
| Test plan | How QA proves it works |

## Slice mission — "First Job"

**Status:** Implemented
**Type:** Delivery / tutorial
**Pillar:** Crime is a toolkit; every trip is a story
**Length:** 1–3 minutes

### Story

A contact named **Rosa** texts the player: a package is waiting on the corner of Vane and 8th.
Deliver it across the neighbourhood to a lock-up. No questions. The slice has no dialogue UI; the
HUD objective carries the fiction.

### Goal

Pick up the package, deliver it, and collect $500.

### Beats

1. **Spawn** on the road at dusk. HUD shows: *"First Job — pick up the package"* and a distance.
2. **Locate** the yellow marker on the sidewalk 26 m away. The marker floats and pulses.
3. **Collect** by pressing `E` within 3 m. The marker disappears, a confirmation toast appears,
   and the objective changes.
4. **Travel** to the green delivery marker 54 m east. The player can walk or take one of three
   cars.
5. **Deliver** by pressing `E` within 3 m. Cash increases by $500, the HUD confirms completion,
   and the mission ends.

### Approaches

| Approach | Player behaviour | Why it is valid |
| --- | --- | --- |
| On foot | Walk the sidewalk, cross roads | Slow but simple; tests basic movement |
| Drive | Take the car 8 m from spawn | Fast; tests enter/exit and traffic |
| Explore first | Ignore the marker, drive around, then return | Freedom; the mission waits |

### Failure and recovery

The slice mission cannot fail. There is no timer, combat, or damage. This is intentional: the
first mission must prove the interaction loop, not punish the player.

### Reward and consequence

- **$500** added to cash.
- Objective becomes *"Mission complete — explore the city."*
- State persists in the save file (`mission_state: "done"`).

### Technical hooks

- Markers: yellow pickup, green delivery, created by `MissionManager`.
- Interaction: `E`, distance ≤ 3 m, only in the relevant state.
- HUD: objective text, distance, prompt, toast.
- Save keys: `mission_state`, `money`.

### Acceptance criteria

- [x] Objective appears on spawn with a readable distance.
- [x] `E` within 3 m collects the package once, and only once.
- [x] Delivery marker appears only after pickup.
- [x] Delivery adds exactly $500 once.
- [x] HUD updates at every state change.
- [x] Save during pickup state, reload, and continue correctly.
- [x] Save after completion, reload, and the mission does not restart.
- [ ] Marker is readable from 30 m and does not clip through buildings. *(visual tuning open)*

## Mission types for the full game

### Delivery

- **Goal:** move cargo A to B intact.
- **Pressure:** fragile cargo, timer, rival couriers, police checks.
- **Approaches:** main roads (fast, visible) vs alleys (slow, safe) vs water (mission-specific).
- **Failure:** cargo destroyed → no payout, but the contact offers a recovery job.

### Theft

- **Goal:** steal a specific vehicle or item and reach a lock-up.
- **Pressure:** locked lot, guard patrol, owner tracking.
- **Approaches:** hotwire quietly, intimidate the guard, trigger the alarm and outrun the response.
- **Failure:** vehicle destroyed → debt, replacement job later.

### Intimidation

- **Goal:** make a target agree to something without killing them.
- **Pressure:** witnesses, time, target's courage.
- **Approaches:** threats, property damage, a staged show of force, negotiation with a favour.
- **Failure:** target calls police or a rival; mission becomes a chase or a defense.

### Heist

- **Goal:** acquire a high-value target from a secure location.
- **Structure:** scout → acquire tool → execute → escape → launder.
- **Approaches:** stealth, social engineering, brute force, inside help.
- **Failure:** any stage can fail forward; the target moves, security increases, the payout drops.

### Favour

- **Goal:** help a contact with a personal problem.
- **Pressure:** emotional stakes, not difficulty.
- **Purpose:** character development and relationship building.
- **Failure:** the contact remembers; access to their jobs is delayed.

## Mission pacing rules

1. **No mission longer than 15 minutes** without a checkpoint.
2. **First 60 seconds** must contain a verb, not a cutscene.
3. **At least one quiet moment** for orientation.
4. **Failure is fast:** respawn within 5 seconds of a fail state.
5. **Payout is immediate** and visible.
6. **The escape is part of the mission**, not an afterthought.
7. **No mission requires a specific vehicle** unless the vehicle is the point.

## Mission content checklist

Before a mission enters production:

- [ ] One-sentence goal written.
- [ ] Blockout exists and is walkable.
- [ ] Two approaches tested with a placeholder player.
- [ ] Failure and retry defined.
- [ ] Reward and consequence defined.
- [ ] Content list estimated (art, VO, audio, animation).
- [ ] QA test cases written.
- [ ] Performance impact measured.
- [ ] Save state defined for mid-mission checkpoints.
- [ ] Accessibility considered (no colour-only cues, subtitles, no rapid QTE).
