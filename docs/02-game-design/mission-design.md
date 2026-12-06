# Mission Design

**Status:** Active
**Last updated:** 2026-12-05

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

**Status:** Implemented (data-driven; checkpoints/retry; marker occlusion open)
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
2. **Locate** the yellow marker on the sidewalk 20 m away. The marker floats and pulses.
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

The mission has no scripted timer, but the city can still end it: traffic damage can reduce health
to zero. Leaving a step that declares `vehicle_required` after entering a vehicle, and exceeding a
step `time_limit`, are also failures.

Failure freezes progress, hides markers, and shows the reason with `R — Retry mission`. A
knockout also fades in a death screen, charges a medical bill of 10% of cash on hand (capped at
$500) on respawn, and wakes the player at the safehouse after 2.2 s; retry is blocked during the
hold. Retry restores the player at the last checkpoint with full health, the active step, and a
reset step timer. Checkpoints are the mission-start position and then each completed objective. Retrying never
creates extra markers or pays the reward.

The slice remains forgiving: there is no scripted enemy and no mission-specific failure state.

### Reward and consequence

- **$500** added to cash once per completion.
- Objective becomes *"Mission complete — explore the city."*
- State persists in the save file as `mission.mission_id`, `mission.state` (`"done"`), the
  checkpoint, and whether the reward was paid.

### Technical hooks

- Definitions: `game/data/missions/*.json`, parsed by `MissionDefinition`.
- Runner: `MissionManager.start_mission(path)` loads and runs any valid definition.
- Markers: one per step, created from the step `position` and `marker_color`; only the active step
  is visible.
- Interaction: `E` within the step `radius` (default 3 m) advances exactly once.
- Checkpoints: the mission-start position, then each completed objective. The checkpoint stores the
  active step id and the position used by retry.
- Failure: player death, leaving a vehicle-required step, or a step timeout. Progress freezes and
  markers hide until retry.
- Retry: `R` restores the checkpoint position, full health, the active step, and the step timer.
- HUD: definition title, step objective, live distance, prompt, toast, completion text, failure
  reason, and retry prompt.
- Audio: each step names a sound from the `Sfx` library; unknown names warn without blocking.
- Save keys: `mission.mission_id`, `mission.state`, `mission.checkpoint`, `mission.reward_paid`,
  `mission.failed`, `mission.failure_reason`, and `mission.time_left`.

### Definition schema

Missions are plain JSON so content can be edited without touching GDScript:

```json
{
  "id": "first_job",
  "title": "First Job",
  "reward": 500,
  "complete_objective": "Mission complete\nExplore Nightfall City.",
  "start_step": 0,
  "steps": [
    {
      "id": "pickup",
      "objective": "Pick up the package",
      "prompt": "{interact} — Pick up package",
      "toast": "Package secured",
      "sound": "ui_confirm",
      "position": [0.0, 0.12, 2.5],
      "anchor": "focus_reception",
      "radius": 3.0,
      "marker_color": "#FFC857"
    }
  ]
}
```

| Field | Required | Rules |
| --- | --- | --- |
| `id` | yes | Stable identifier; saved with progress |
| `title` | yes | HUD heading |
| `reward` | no | Cash added on the final step; default 0 |
| `complete_objective` | no | HUD text after completion; default "Mission complete" |
| `start_step` | no | Index into `steps`; default 0 |
| `steps` | yes | Non-empty array of step objects |
| `steps[].id` | yes | Unique within the mission; saved as the state |
| `steps[].objective` | yes | HUD objective after the title |
| `steps[].prompt` | yes | Interaction prompt shown inside the radius; `{interact}` / `{retry_mission}` tokens resolve to the active device glyph |
| `steps[].toast` | no | Toast shown when the step completes |
| `steps[].sound` | no | Name from the `Sfx` library |
| `steps[].position` | yes | `[x, y, z]` fallback world position; an anchor replaces it when it resolves |
| `steps[].anchor` | no | Semantic interior anchor resolved against the generated city. `focus_reception` targets the forced spawn-office reception; unknown anchors keep the authored position |
| `steps[].radius` | no | Positive interaction radius; default 3 m |
| `steps[].time_limit` | no | Seconds allowed for the step; omitted/0 disables the timer |
| `steps[].vehicle_required` | no | Boolean. Once the player enters a vehicle, exiting fails the step; default false |
| `steps[].marker_color` | no | HTML colour; default gold |

`MissionDefinition.validate()` rejects malformed definitions and logs every error with the file
path; the runner refuses to start an invalid mission instead of crashing. `test_run.json` is a
one-step example used by the smoke test to prove a second mission runs through the same code;
`checkpoint_run.json` adds a vehicle-required step, a timed step, and a reward for the
failure/retry checks.

Anchors keep mission content independent of the city layout: the First Job pickup asks for
`focus_reception`, and the runner resolves it to the reception room centre before building markers
or checkpoints. An unknown anchor leaves the authored fallback in place.

Each mission starts with a checkpoint at the player's position. Completing an objective moves the
checkpoint to that objective and records the next active step. Death, leaving a vehicle-required
step, or a timeout fails the run; `R` retries from the checkpoint with full health. The save file
stores the checkpoint, timer, failure state, and reward-paid flag.

### Acceptance criteria

- [x] Objective appears on spawn with a readable distance.
- [x] `E` within 3 m collects the package once, and only once.
- [x] Delivery marker appears only after pickup.
- [x] Delivery adds exactly $500 once.
- [x] HUD updates at every state change.
- [x] Save during pickup state, reload, and continue correctly.
- [x] Save after completion, reload, and the mission does not restart.
- [x] First Job content lives in JSON, with no hardcoded coordinates in the runner.
- [x] A malformed definition is rejected at load time.
- [x] A second mission runs through the same runner and pays its own reward.
- [x] Death fails the active mission; `R` retries at the last checkpoint.
- [x] Retry restores position, full health, active step, and timer.
- [x] A `vehicle_required` step fails after the player exits a vehicle.
- [x] A `time_limit` step fails when its timer reaches zero.
- [x] A mid-mission save restores the active step and checkpoint.
- [x] Failing and retrying never duplicates markers or pays the reward twice.
- [ ] Marker is readable from 30 m and does not clip through buildings. *(issue #23)*

## Repeatable side job — Courier Board

**Status:** Implemented (E4-3)
**Type:** Delivery / systemic side job
**Pillar:** Crime is a toolkit; every trip is a story
**Length:** 1–2 minutes

### Goal

Take a parcel from the plaza board, reach the marked drop within three minutes, and collect $200.
The board immediately offers another run.

### Beats

1. Walk to the amber courier board at `(8, 48)` on the safehouse plaza. The prompt reads
   `E — Start courier run ($200)`.
2. Accept the run. The mission objective is replaced by a live `Courier run — $200` panel with the
   drop name, distance, and countdown. A blue world marker appears at one of six sidewalk drops
   around the centre, and the minimap and full map show the same drop.
3. Reach the drop and press `E` within 3 m. Cash increases by $200, the toast confirms the run, and
   the objective returns to the active mission.
4. Start another run. The board avoids repeating the previous drop, so back-to-back trips vary.

### Rules

- The board refuses a second run while a parcel is held; the prompt says "deliver the parcel
  first" and the denial cue plays.
- The 180-second timer is visible in the objective. Expiry drops the parcel with no payout and
  returns the board to idle. Death drops it too.
- The board is a side job, not the mission runner. It writes an objective override that wins over
  the mission objective only while a run is active, and its world marker and map blips are separate
  from mission markers.
- Active runs, remaining time, destination, and completed/expired counters live in the optional
  root `delivery` save block. Loading resumes the same drop without paying early; a missing block
  leaves the board idle.
- The $200 payout and three-minute limit are slice values. A full-game courier job should add
  fragile cargo, police checks, or rival pressure rather than lengthening this loop.

### Acceptance criteria

- [x] The board starts a run and pays exactly $200 once at the drop.
- [x] The objective, timer, world marker, minimap, and full map follow the active drop.
- [x] The board refuses a duplicate run and an off-drop interact pays nothing.
- [x] Expiry and death drop the parcel without pay or a completed-run count.
- [x] Back-to-back runs choose different drops.
- [x] An active run, timer, and counters survive save/load; a missing block leaves the board idle.
- [x] Every drop point sits outside a building and outside the board radius.

## Repeatable side job — Chop Shop

**Status:** Implemented (E4-4)
**Type:** Vehicle theft / systemic side job
**Pillar:** Crime is a toolkit; every trip is a story
**Length:** 2–3 minutes

### Goal

Steal the marked Vulture GT from a city curb and hand it over at the chop-shop shutter within four
minutes for $350. The shutter immediately offers another car.

### Beats

1. Walk to the gold shutter at `(18.5, 60)` on the east sidewalk of the safehouse plaza. The prompt
   reads `E — Start theft job ($350)`.
2. Accept the job. A gold Vulture GT spawns at one of six curb spots around the centre. A gold world
   marker and minimap/full-map blips follow the car, and the objective becomes
   `Theft — $350` with the target name, distance, and countdown.
3. Enter the car. Its alarm trips once, reports 25 heat to the local district, and the objective
   switches to the lock-up distance.
4. Drive the car into the 7 m lock-up zone and press `E`. Cash increases by $350, the car leaves the
   scene, and the shutter offers another job.

### Rules

- The shutter refuses a second theft while one is active, and refuses while a courier run is active.
  The courier board likewise refuses during a theft.
- Target spawns avoid repeating the previous curb. Every spawn sits outside a building and at least
  two lock-up radii away from the shutter, so the trip is real.
- Hand-over requires both the player and the target inside the lock-up radius. It pays once, removes
  the car, and clears the marker and objective.
- The 240-second timer is visible in the objective. Expiry, a lost target, or a knockout cancels the
  run with no payout and no completed-run count, and removes the car.
- The alarm reports heat exactly once per run. A police response is pressure, not a completion gate.
- The active target, curb index, remaining time, alarm state, condition, saved car position/yaw, and
  completed/expired counters live in the optional root `theft` save block. Loading resumes the same
  car and timer; a missing or corrupt block leaves the shutter idle. A save taken while driving
  restores the player on foot and nudges the car aside if the two would overlap.
- The $350 payout and four-minute limit are slice values. A full-game theft should add locks,
  guards, or owner tracking rather than lengthening this loop.

### Acceptance criteria

- [x] The shutter starts a run, spawns a valid target, and pays exactly $350 once at the lock-up.
- [x] Entering the target trips the alarm once and reports 25 heat.
- [x] The objective, timer, world marker, minimap, and full map follow the target and lock-up.
- [x] The shutter refuses a duplicate theft and a theft during a courier run; the courier board
      refuses during a theft.
- [x] Expiry, a lost target, and knockout remove the car without pay or a completed-run count.
- [x] Back-to-back thefts choose different curbs.
- [x] Active target, timer, alarm, condition, position, and counters survive save/load; missing or
      corrupt blocks leave the shutter idle.
- [x] Every target spawn sits outside a building and is a real trip from the lock-up.

## Repeatable side job — Shakedown Board

**Status:** Implemented (E4-5)
**Type:** Intimidation / systemic side job
**Pillar:** Crime is a toolkit; every trip is a story
**Length:** 1–2 minutes

### Goal

Lean on a debtor at gunpoint until they pay $300, then leave before the police response arrives.

### Beats

1. Walk to the violet collection board at `(-18.5, 60)` on the west sidewalk of the safehouse
   plaza. The prompt reads `E — Start shakedown ($300)`.
2. Accept the job. A debtor spawns at one of six sidewalk spots around the centre. A violet world
   marker and minimap/full-map blips follow the mark, and the objective becomes
   `Shakedown — $300` with the debtor distance and countdown.
3. Reach within 5 m, draw the pistol (`2`), and aim (`RMB` / `LB`). The objective switches to a live
   `Hold at gunpoint — n%` readout. Sustained pressure for three seconds completes the shakedown.
4. The debtor hands over $300 and calls the police, reporting 20 heat. The board immediately offers
   another run with a different debtor.

### Rules

- The board refuses a second shakedown while one is active, and refuses while a courier or theft run
  is active. The courier and chop-shop boards likewise refuse during a shakedown.
- Debtor spawns avoid repeating the previous spot. Every spawn sits on a raised sidewalk, outside a
  building, and at least 30 m from the board so the trip is real.
- Pressure builds only while the player is on foot, the pistol is drawn, the player is aiming, and
  the debtor is within 5 m. Lowering the pistol, leaving range, or entering a vehicle lets courage
  recover at 1.5× the fill rate; it does not cancel the run.
- Firing a shot, damaging the debtor, the debtor leaving the idle state, or the 150-second timer
  expiring cancels the run with no payout and increments the failed counter. A knockout also
  cancels with no payout, but does not count as a failed run.
- Completion pays once, removes the debtor, clears the marker and objective, and reports 20 heat.
  Police response is escape pressure, not a completion gate.
- The active debtor, remaining time, pressure, and completed/failed counters live in the optional
  root `intimidation` save block. Loading resumes the same debtor and pressure; a missing or corrupt
  block leaves the board idle. A save taken during a shakedown restores the player on foot.
- The $300 payout, 150-second limit, three-second hold, and 20 heat are slice values. A full-game
  intimidation job should add witnesses, negotiation, or property damage rather than lengthening
  the hold.

### Acceptance criteria

- [x] The board starts a run, spawns a valid debtor, and pays exactly $300 once after the hold.
- [x] Pressure builds only with the pistol drawn, aimed, on foot, and within 5 m; it decays
      otherwise.
- [x] The objective, timer, world marker, minimap, and full map follow the active debtor.
- [x] The board refuses a duplicate shakedown and a shakedown during a courier or theft run; the
      courier and chop-shop boards refuse during a shakedown.
- [x] Shots, hurting the debtor, expiry, and knockout cancel without pay; shots, violence, and
      expiry increment the failed counter, while a knockout does not.
- [x] Back-to-back shakedowns choose different debtors.
- [x] Active debtor, timer, pressure, and counters survive save/load; missing or corrupt blocks
      leave the board idle.
- [x] Every debtor spawn sits on a raised sidewalk, outside a building, and is a real trip from the
      board.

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
