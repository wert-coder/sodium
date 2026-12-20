# Mission Design

**Status:** Active
**Last updated:** 2026-12-20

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

## Authored contract catalog — E5-2 / E6-1 / E6-3 / E6-5

**Status:** Implemented (data-driven catalog, thirty contracts, branching approaches)
**Selection:** Phone → `CONTRACTS`
**Progression:** Sequential; finishing a contract unlocks the next
**Save:** `missions.completed` and `missions.active`; the `mission` block still owns the live run

The first six contracts form the 0.5 Lowline arc. Six Ash Row contracts and eight Kilnworks
contracts extended the catalog in 0.6, and ten Meridian contracts extend it again in 0.8, so the
phone carries thirty authored situations in one fixed order. They are not procedural jobs: every location resolves from the generated city through
a named interior or district anchor, and the same seed produces the same rooms, doors, and
counters.

| # | Contract | Giver | Goal | Pressure | Reward |
| --- | --- | --- | --- | --- | --- |
| 1 | **First Job** | Rosa | Collect a package and deliver it across the block | Tutorial pace; traffic is the only hazard | $500 |
| 2 | **The Short Straw** | Rosa | Leave a sealed envelope at a café counter, then vanish | 150 s delivery, 12 heat, 60 s escape | $650 |
| 3 | **Heavy Weather** | Kade | Move a hot car through the lock-up before a police sweep | 75 s to the bay, 100 s in the car, 15 heat | $700 |
| 4 | **The Quiet Part** | Rosa | Watch a skimming collector, follow him, and make him talk | 45 s watch, 150 s tail, 20 heat | $800 |
| 5 | **Rain Check** | Kade | Carry a waterproof case to a nervous buyer | 180 s delivery, 10 heat, 75 s escape | $900 |
| 6 | **Last Light** | Rosa | Recover the ledger before the city gets louder | 120 s pickup, 35 heat, 90 s escape | $1,200 |
| 7 | **Rent Day** | Mara | Lift a tenant's rent envelope from the Ash Clock bench and hand it over | 90 s pickup, 8 heat, 150 s hand-over, 80 s escape | $950 |
| 8 | **Thin Walls** | Mara | Follow a loose-lipped lodger home and make him understand | 45 s watch, 150 s tail, 18 heat, 75 s escape | $1,050 |
| 9 | **Second Bell** | Mara | Walk an outside collector off Ash Row before his round ends | 90 s cut-off, 150 s escort, 12 heat, 75 s escape | $1,150 |
| 10 | **Cold Wash** | Nell | Recover a second rent ledger washing a debt clean | 180 s pickup, 6 heat, 120 s return, 75 s escape | $1,250 |
| 11 | **Paper Trail** | Nell | Move the terrace rent book before the council auditor arrives | 150 s delivery, 8 heat, 70 s escape | $1,350 |
| 12 | **Clock Out** | Nell | Take a dead-drop satchel from the Ash Clock before the buyer returns | 90 s pickup, 10 heat, 150 s delivery, 60 s escape | $1,500 |
| 13 | **Night Shift** | Hollis | Move the night crate from the Kilnworks warehouse to the workshop | 150 s pickup, 5 heat, 150 s delivery, 75 s escape | $1,350 |
| 14 | **Hot Lot** | Hollis | Move a mis-tagged load from the north dock to the south dock | 100 s load, 10 heat, 120 s hand-over, 70 s escape | $1,450 |
| 15 | **Stack Watch** | Hollis | Check the stack's chalk marks and run the climber off the yard | 90 s watch, 90 s cut-off, 8 heat, 75 s escape | $1,500 |
| 16 | **Last Load** | Hollis | Store the season's last crate in the warehouse | 160 s pickup, 6 heat, 150 s store, 75 s escape | $1,800 |
| 17 | **Waybill** | Wren | Recover a missing waybill between the gatehouse and the warehouse | 150 s search, 5 heat, 120 s return, 75 s escape | $1,300 |
| 18 | **Paper Cut** | Wren | Catch a clerk altering freight tonnage and recover the page | 90 s catch, 8 heat, 90 s pickup, 75 s escape | $1,400 |
| 19 | **Freight Line** | Wren | Follow a runner from the north dock to the east dock | 110 s follow, 6 heat, 100 s report, 75 s escape | $1,550 |
| 20 | **Closing Book** | Wren | Move the closing ledger from the warehouse to the gate | 160 s pickup, 6 heat, 120 s drop, 75 s escape | $1,750 |
| 21 | **Opening Bell** | Sable | Walk the exchange position sheet to the Spire gate before the bell | 150 s pickup, 5 heat, 140 s drop, 75 s escape | $1,500 |
| 22 | **Margin Call** | Sable | Recover a short margin envelope from the trading floor | 150 s pickup, 6 heat, 140 s drop, 75 s escape | $1,600 |
| 23 | **Quiet Tape** | Sable | Move a concourse recording to the exchange before it is wiped | 140 s pickup, 5 heat, 140 s drop, 75 s escape | $1,700 |
| 24 | **Short Position** | Sable | Pull a short ledger off the trading floor before settlement | 150 s pickup, 6 heat, 140 s drop, 75 s escape | $1,800 |
| 25 | **Closing Bell** | Sable | Move the closing book to the Spire gate before the last bell | 150 s pickup, 6 heat, 145 s drop, 75 s escape | $1,900 |
| 26 | **Spare Key** | Ivo | Recover a missing service key from the concourse | 140 s pickup, 4 heat, 130 s return, 75 s escape | $1,450 |
| 27 | **Service Lift** | Ivo | Carry a stuck service parcel from the trading floor to the concourse | 150 s pickup, 5 heat, 140 s drop, 75 s escape | $1,550 |
| 28 | **After Hours** | Ivo | Take an active keycard off the exchange floor | 145 s pickup, 5 heat, 135 s drop, 75 s escape | $1,650 |
| 29 | **Lost Property** | Ivo | Recover a guest's case between the trading floor and the concourse | 150 s pickup, 6 heat, 135 s return, 75 s escape | $1,750 |
| 30 | **Last Guest** | Ivo | Move the last guest ledger to the concourse before lock-up | 150 s pickup, 6 heat, 140 s drop, 75 s escape | $1,850 |

### Contract beats

| Contract | Beats |
| --- | --- |
| The Short Straw | North office reception → east café counter → safehouse |
| Heavy Weather | Chop-shop meet → garage bay → lock-up in a vehicle → safehouse |
| The Quiet Part | East-side watch of the collection board → west café tail → confrontation inside → safehouse |
| Rain Check | East market case → south boutique buyer → safehouse |
| Last Light | North office contact → east open office ledger → safehouse |
| Rent Day | Ash Clock meet → north bench envelope → west boarding house → safehouse |
| Thin Walls | North clock watch → east terrace tail → press inside or at the kerb → safehouse |
| Second Bell | West boarding-house meet → clock north/kerb cut-off → east terrace kerb escort → safehouse |
| Cold Wash | Nell's north front room → south terrace ledger → return north → safehouse |
| Paper Trail | Nell's north front room → east terrace hand-off → safehouse |
| Clock Out | Ash Clock meet → north/kerb satchel → west terrace drop → safehouse |
| Night Shift | Kilnworks gate meet → warehouse crate (inside/kerb) → workshop bench → safehouse |
| Hot Lot | Stack north meet → north/west dock load → south dock hand-over → safehouse |
| Stack Watch | Gate meet → stack north chalk → east dock/kerb cut-off → safehouse |
| Last Load | Warehouse meet → workshop crate (bench/kerb) → warehouse store → safehouse |
| Waybill | Workshop meet → warehouse waybill (inside/kerb) → workshop return → safehouse |
| Paper Cut | Gate meet → north dock/kerb catch → kerb corrected page → safehouse |
| Freight Line | North dock meet → east dock follow → gate report → safehouse |
| Closing Book | Workshop meet → warehouse ledger (inside/kerb) → gate drop → safehouse |
| Opening Bell | Spire gate meet → exchange sheet (desk/kerb) → gate drop → safehouse |
| Margin Call | Spire kerb meet → trading floor envelope (floor/kerb) → exchange drop → safehouse |
| Quiet Tape | Concourse meet → concourse recording (desk/kerb) → exchange drop → safehouse |
| Short Position | Spire north meet → trading floor ledger (floor/kerb) → gate drop → safehouse |
| Closing Bell | Exchange meet → exchange closing book (desk/kerb) → gate drop → safehouse |
| Spare Key | Concourse meet → concourse key (desk/kerb) → gate return → safehouse |
| Service Lift | Spire north meet → trading floor parcel (floor/kerb) → concourse drop → safehouse |
| After Hours | Spire gate meet → exchange keycard (desk/kerb) → concourse drop → safehouse |
| Lost Property | Concourse meet → trading floor case (floor/kerb) → concourse return → safehouse |
| Last Guest | Spire gate meet → exchange ledger (desk/kerb) → concourse drop → safehouse |

Every contract maps its giver name to a relationship id: Mara's three contracts credit
Mara, Nell's three credit Nell, Hollis's four Kilnworks contracts credit Hollis, Wren's four
credit Wren, Sable's five Meridian exchange contracts credit Sable, Ivo's five concourse contracts
credit Ivo, and the Lowline contracts keep crediting Rosa or Kade. The mission JSON owns the
`giver` field; `ContactBook` resolves it on completion instead of assuming Rosa.

The catalog is ordered. Only the first contract starts active; each completion writes the finished
id and unlocks the next entry. `LOCKED`, `AVAILABLE`, `ACTIVE`, `FAILED`, and `COMPLETE` are derived
from the runner and the saved completion set, so the phone can never offer work that is already
running, failed, or finished. A failed contract is retried from the HUD, not restarted from the
phone.

`MissionCatalog` owns unlock order, completion state, and the active catalog id. `MissionManager`
still owns the active definition, step, timer, checkpoint, markers, failure, retry, and payout.
Starting from the phone changes the definition through the same `start_mission(path)` entry point
the runner already used, so there is no second mission system.

Every contract carries contact dialogue at its opening, key beats, and close. Rosa, Kade, Mara,
Nell, Hollis, Wren, Sable, and Ivo speak through the same sub-title band, and each line names a
logical VO cue (`rosa_short_straw_counter`, `kade_heavy_weather_deliver`,
`mara_rent_day_start`, `nell_cold_wash_ledger`, `hollis_night_shift_start`,
`wren_waybill_collect`, `sable_opening_bell_start`, `ivo_spare_key_meet`) so recorded audio can
be dropped into `assets/audio/vo/` later without editing mission JSON. Recorded VO is still a
production task; the subtitle is the source of truth, and a missing recording plays nothing.

### Methods and pressure

Each contract uses real interiors or named district anchors and at least two approaches. The Short
Straw can be walked or driven; Heavy Weather needs a car for its final leg but the player chooses
which car and route; The Quiet Part can be tailed on foot or by car; Rain Check rewards a fast
route through traffic; Last Light turns a short interior pickup into a district-wide escape. The
Ash Row contracts use the clock plaza and four terraces: Rent Day offers a front-room hand-over or
a kerb drop, Thin Walls tails on foot or by car and presses inside or at the kerb, Second Bell cuts
the collector off at the north bench or the clock kerb, Cold Wash takes the ledger from the front
room or the doorstep, and Paper Trail and Clock Out switch their escapes between foot and car.
Kilnworks uses the stack plaza, the warehouse and workshop front rooms, and four loading-bay
anchors: Night Shift, Last Load, Waybill, and Closing Book offer an indoor room or a kerbside
hand-off, Hot Lot starts at the north dock or cuts through the west dock, Stack Watch and Paper Cut
choose between the east dock and the Kilnworks kerb, and Freight Line follows the dock line or
cuts through the yard. Meridian uses the Spire forecourt and its north side plus the exchange,
trading floor, and concourse rooms: every exchange contract offers an indoor desk or a kerbside
hand-off, and the concourse contracts offer the information desk or the concourse kerb.

Approaches are data, not a scripted choice. A step can declare an `approaches` array; each entry
has its own `id`, target (`position`, optionally an `anchor`), and may override the prompt,
objective, toast, radius, timer, heat, marker colour, and `next` beat. An optional
`when: {"in_vehicle": true|false}` limits an approach to that player state. The runner tracks the
nearest approach whose condition matches, shows that target on the HUD and map, and accepts a
completion at any of them. Completing an approach follows its `next` id, so a branch can run its
own beats and dialogue before rejoining the shared tail; `next: "complete"` closes the contract
directly.

The shipped branches:

| Contract | Approach A | Approach B | Consequence |
| --- | --- | --- | --- |
| The Short Straw | Café counter inside (12 heat) | Kerbside drop outside the café (4 heat) | The escape objective also switches between on foot (60 s) and by car (50 s) |
| Heavy Weather | Reach the garage on foot | Pull up at the garage by car | The lock-up leg still requires a vehicle; the walk-away beat switches between foot and car |
| The Quiet Part | Tail on foot (150 s) | Shadow by car (90 s) | Confront inside the café (20 heat) or cut him off at the kerb (12 heat) |
| Rain Check | Hand the case over at the boutique counter (10 heat) | Pass it off at the boutique kerb (5 heat) | The storm escape runs 75 s on foot or 60 s by car |
| Last Light | Reach the safehouse directly (75 s) | Cut through the west café block (60 s), then reach the safehouse | The long route has its own dialogue and a fresh 75 s final leg |
| Rent Day | Hand the envelope over inside the west boarding house (4 heat) | Leave it at the boarding-house kerb (2 heat) | Either hand-over closes the rent beat; the escape is the same |
| Thin Walls | Tail on foot (150 s), then press inside (18 heat) | Shadow by car (90 s), then cut him off at the kerb (10 heat) | The tail and the confrontation each pick their own target |
| Second Bell | Catch the collector at the north bench (90 s) | Cut him off at the Ash Clock kerb (75 s) | Both routes feed the east-terrace escort |
| Cold Wash | Take the ledger from the south terrace front room (6 heat) | Lift it from the doorstep (3 heat) | The return to Nell keeps its own 120 s timer |
| Paper Trail | Hand the book over inside the east terrace (8 heat) | Pass it over at the east terrace kerb (4 heat) | The escape switches between foot (70 s) and car (55 s) |
| Clock Out | Take the satchel from the north side (10 heat) | Lift it from the clock kerb drop (5 heat) | The escape switches between foot (60 s) and car (50 s) |
| Night Shift | Lift the crate inside the warehouse bay (5 heat) | Take it from the warehouse kerb (120 s, 3 heat) | Both routes deliver to the workshop bench |
| Hot Lot | Load at the north dock (100 s, 10 heat) | Cut through the west dock (80 s, 6 heat) | Both hand the lot over at the south dock |
| Stack Watch | Corner the climber at the east dock (90 s, 8 heat) | Cut him off at the Kilnworks kerb (75 s, 4 heat) | Both are arrival beats that end the chase |
| Last Load | Take the crate from the workshop bench (6 heat) | Load it from the workshop kerb (130 s, 3 heat) | Both store the crate in the warehouse |
| Waybill | Find the waybill inside the warehouse (5 heat) | Recover it from the warehouse kerb (120 s, 3 heat) | Both return it to Wren in the workshop |
| Paper Cut | Catch the clerk at the north dock (90 s, 8 heat) | Cut him off at the Kilnworks kerb (80 s, 4 heat) | Both lead to the corrected page at the kerb |
| Freight Line | Follow the runner along the dock line (110 s, 6 heat) | Cut through the yard to the east dock (95 s, 9 heat) | Both end at the east dock and report at the gate |
| Closing Book | Take the ledger inside the warehouse (6 heat) | Lift it from the warehouse kerb (130 s, 3 heat) | Both carry the ledger to the gate drop |
| Opening Bell | Lift the sheet from the exchange desk (150 s, 5 heat) | Take it from the exchange kerb (120 s, 3 heat) | Both carry it to the Spire gate |
| Margin Call | Collect the envelope on the trading floor (150 s, 6 heat) | Lift it from the floor kerb (120 s, 4 heat) | Both deliver to the exchange |
| Quiet Tape | Take the recording from the concierge desk (140 s, 5 heat) | Lift it from the concourse kerb (115 s, 3 heat) | Both deliver to the exchange |
| Short Position | Pull the ledger from the trading floor (150 s, 6 heat) | Lift it from the floor kerb (120 s, 4 heat) | Both deliver to the Spire gate |
| Closing Bell | Take the book from the exchange reception (150 s, 6 heat) | Lift it from the exchange kerb (120 s, 4 heat) | Both deliver to the gate |
| Spare Key | Find the key behind the concierge desk (140 s, 4 heat) | Lift it from the concourse kerb (115 s, 2 heat) | Both return it to the gate |
| Service Lift | Collect the parcel from the trading floor (150 s, 5 heat) | Lift it from the floor kerb (120 s, 3 heat) | Both deliver to the concourse |
| After Hours | Take the keycard from the exchange desk (145 s, 5 heat) | Lift it from the exchange kerb (115 s, 3 heat) | Both deliver to the concourse |
| Lost Property | Recover the case from the trading floor (150 s, 6 heat) | Lift it from the floor kerb (120 s, 4 heat) | Both return it to the concourse |
| Last Guest | Take the ledger from the exchange desk (150 s, 6 heat) | Lift it from the exchange kerb (120 s, 4 heat) | Both deliver to the concourse |

`heat` is a report to `PoliceDirector.report_crime()`, not a scripted chase. It raises the local
meter and lets the existing patrol, wanted, and lockdown response react. A player can still finish
the escape by breaking line of sight, changing vehicle, or reaching the safehouse; heat never gates
completion by itself.

## Story act 1 — The Clearing House (E6-4)

**Status:** Implemented (data-driven first act, three chapters, fifteen beats, epilogue, $2,500 reward; plays before act 2 in the multi-act `StoryDirector`)
**Data:** `game/data/story/act1.json`, loaded first by `StoryDirector` (`ACT_PATHS`)
**Selection:** Phone → `STORY` (read-only; narration follows contract start/completion signals)
**Save:** the `story` block; act 1's multi-act fields are `act_id`, `act_index`, `story_complete`, and `acts[0]`, sharing `active_chapter`, `completed_chapters`, `fired_beats`, `epilogue_played`, `reward_paid`, and `act_complete`

The act layers over the contract catalog without adding or replacing contracts. Each chapter opens
when the previous chapter's `completes_on` contract is finished, plays its `chapter_open` beat, and
fires contract beats when `mission_started` or `mission_completed` names the contract. A beat fires
at most once. Story narration queues behind contract dialogue in the HUD band (8.0 s hold, 0.6 s
gap), and a matching WAV in `game/assets/audio/vo/` for the beat's `voice` cue plays through the
shared Voice player; without a file the subtitle still presents silently.

| Chapter | District | Opens | Beats | Closes on |
| --- | --- | --- | --- | --- |
| 1 — First Mile | Lowline | New run | Chapter open; complete `first_job`, `the_short_straw`, `heavy_weather`, `last_light` | `last_light` |
| 2 — The Rent Roll | Ash Row | After Last Light | Chapter open; start and complete `rent_day`; complete `cold_wash`, `clock_out` | `clock_out` |
| 3 — The Closing Book | Kilnworks | After Clock Out | Chapter open; complete `night_shift`, `waybill`; start and complete `closing_book` | `closing_book` |

Act definition schema:

```json
{
  "id": "act1",
  "number": 1,
  "title": "The Clearing House",
  "tagline": "Every district keeps a book.",
  "summary": "…",
  "reward": 2500,
  "epilogue": {"speaker": "Narrator", "text": "…", "voice": "story_act1_complete"},
  "chapters": [
    {
      "id": "lowline",
      "number": 1,
      "title": "First Mile",
      "district": "LOWLINE",
      "summary": "…",
      "completes_on": "last_light",
      "beats": [
        {"id": "act1_ch1_open", "at": "chapter_open", "speaker": "Narrator", "text": "…", "voice": "story_act1_ch1_open"},
        {"id": "act1_ch1_first_job", "contract": "first_job", "at": "complete", "speaker": "Narrator", "text": "…", "voice": "story_act1_ch1_first_job"}
      ]
    }
  ]
}
```

- `at` is `chapter_open`, `start`, or `complete`; every non-open beat names a catalog contract.
- `voice` is a logical cue (`story_*`); sixteen distinct act 1 cues are referenced (thirty-three
  across both acts).
- `StoryDirector.validate_act()` rejects malformed content — non-object data, missing
  id/title/tagline/summary/number or epilogue, a negative reward, an empty chapter list, missing
  or duplicated chapter ids, non-positive chapter numbers, missing chapter fields, a
  `completes_on` contract outside the catalog, empty beat lists, duplicate or reserved
  (`epilogue`) beat ids, unknown `at` kinds, a chapter-open beat that names a contract, a beat with
  an unknown contract or missing speaker/text/voice, a non-lowercase cue name, a missing
  chapter-open beat, or no `complete` beat for `completes_on` — and a bad file fails closed without
  loading.
- Loading a save with no `story` block reconciles silently from the catalog: chapters whose
  `completes_on` contracts are complete stay complete, the first unfinished chapter opens with its
  chapter-open beat marked fired, its `start` beats count as fired when their contract is complete
  or is the active catalog contract, its `complete` beats count as fired when their contract is
  complete, and no narration, epilogue, or reward replays (a completed act restores as already
  paid); because both acts' chapters flatten in play order, a legacy save with all act 1 contracts
  complete lands in act 2 chapter 1. The HUD strip and phone STORY tab carry that state forward.

## Story act 2 — The Collateral (E6-6)

**Status:** Implemented (data-driven second act, three Meridian chapters, sixteen beats, epilogue, $4,000 reward)
**Data:** `game/data/story/act2.json`, loaded by `StoryDirector` after `act1.json` (`ACT_PATHS`)
**Selection:** Phone → `STORY` (one act card per act; narration follows contract start/completion signals)
**Save:** the `story` block's per-act fields (`act_id`, `act_index`, `story_complete`, `acts[]`)
plus the shared `completed_chapters`, `fired_beats`, and active-act flags described in
[save-system.md](../03-technical/save-system.md)

The second act layers over Meridian's ten contracts and opens automatically when Closing Book
finishes the first act. The outgoing act closes first — its closing beat, epilogue, and $2,500
reward land before act 2's opening beat is queued — and the phone marks act 1 `COMPLETE` while act
2 becomes `ACTIVE`. Act 2 uses the same beat rules, narration queue, silent-subtitle VO cue hooks,
and schema validation as act 1.

| Chapter | District | Opens | Beats | Closes on |
| --- | --- | --- | --- | --- |
| 1 — The Opening Position | Meridian | After Closing Book (act handoff) | Chapter open; complete `opening_bell`, `margin_call`; start and complete `quiet_tape` | `quiet_tape` |
| 2 — The Short Side | Meridian | After Quiet Tape | Chapter open; complete `short_position`, `closing_bell`, `spare_key`, `service_lift`; start and complete `after_hours` | `after_hours` |
| 3 — The Last Guest | Meridian | After After Hours | Chapter open; complete `lost_property`; start and complete `last_guest` | `last_guest` |

- 16 beats, an epilogue, and 17 lowercase `story_act2_*` VO cues (33 cues across both acts).
- Completing The Last Guest delivers act 2's epilogue and pays $4,000 once, emits `act_completed`
  for act 2, and then sets `story_complete` and emits `story_completed`; act 1 is not re-paid.
- The chapter-open beat uses the act number in its story toast (`Act 2 · Chapter 1: …`), and the
  HUD strip reads `ACT 2 · THE COLLATERAL · CH n/3`, ending at `ACT 2 · THE COLLATERAL · COMPLETE`.
- A save made in act 2 restores act 1 as complete and paid. A legacy save with act 1 complete in
  the catalog opens act 2 at The Opening Position with its chapter-open beat already fired, and
  replays no narration, epilogue, or reward.

## Slice mission — "First Job"

**Status:** Implemented (first catalog entry; data-driven; checkpoints/retry; marker occlusion open)
**Type:** Delivery / tutorial
**Pillar:** Crime is a toolkit; every trip is a story
**Length:** 1–3 minutes

### Story

A contact named **Rosa** texts the player: a package is waiting on the corner of Vane and 8th.
Deliver it across the neighbourhood to a lock-up. No questions. Rosa calls the beats over a secure
line; subtitles carry the fiction while recorded VO is still a placeholder.

### Goal

Pick up the package, deliver it, and collect $500.

### Beats

1. **Spawn** on the road at dusk. HUD shows: *"First Job — pick up the package"* and a distance.
2. **Locate** the yellow marker through the reception doorway across the road, about 14 m north.
   The marker floats and pulses.
3. **Collect** by pressing `E` within 3 m. The marker disappears, a confirmation toast appears,
   and the objective changes.
4. **Travel** to the green delivery marker about 72 m east. The player can walk or take one of
   three cars.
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

The slice remains forgiving: there is no scripted enemy and no mission-specific failure state. An
arrest by police fails the active contract with `You were arrested` and cancels any active courier,
theft, or shakedown run; unlike a knockout, the player keeps health and inventory and is released at
the safehouse sidewalk after a 15%-of-cash fine (capped at $750; see
[police-heat.md](../03-technical/police-heat.md#arrests)).

### Reward and consequence

- **$500** added to cash once per completion.
- Objective becomes *"Mission complete — explore the city."*
- State persists in the save file as `mission.mission_id`, `mission.state` (`"done"`), the
  checkpoint, and whether the reward was paid.

### Technical hooks

- Definitions: `game/data/missions/*.json`, parsed by `MissionDefinition`.
- Catalog: `game/data/missions/catalog.json`, loaded by `MissionCatalog`; ordered ids, paths,
  givers, and briefs. Completion and the active catalog id save under `missions`.
- Runner: `MissionManager.start_mission(path)` loads and runs any valid definition. The phone's
  `START CONTRACT` action calls the catalog, which calls the same runner entry point.
- Markers: one per step, created from the step `position` and `marker_color`; only the active step
  is visible.
- Interaction: `E` within the step `radius` (default 3 m) advances exactly once. An `arrive` step
  advances on entry instead, so escape and drive legs do not ask for a second keypress.
- Vehicle legs: `in_vehicle` blocks the prompt and advance until the player is inside a car;
  `vehicle_required` fails the step if the player exits after entering.
- Pressure: `time_limit` fails the step at zero; `heat` reports a one-off crime at the completed
  step's position and is applied before the next beat begins.
- Checkpoints: the mission-start position, then each completed objective. The checkpoint stores the
  active step id and the position used by retry.
- Failure: player death, leaving a vehicle-required step, or a step timeout. Progress freezes and
  markers hide until retry.
- Retry: `R` restores the checkpoint position, full health, the active step, and the step timer.
- Dialogue: a mission may author lines for `start`, any step id, and `complete`. The runner emits
  `dialogue_line(speaker, text, voice)` at the beat and the HUD shows a speaker/line band above the
  interact prompt. A step without a line clears the previous band; loading a save clears it too.
- Voice: the optional `voice` cue resolves to `assets/audio/vo/<cue>.wav`, then `.ogg`. A missing
  file is a silent placeholder, not an error; the subtitle is always the fallback.
- HUD: definition title, step objective, live distance, prompt, toast, dialogue subtitle, completion
  text, failure reason, and retry prompt.
- Audio: each step names a sound from the `Sfx` library; unknown names warn without blocking.
- Save keys: `mission.mission_id`, `mission.state`, `mission.checkpoint`, `mission.reward_paid`,
  `mission.failed`, `mission.failure_reason`, `mission.time_left`, `missions.completed`, and
  `missions.active`. Dialogue itself is transient and is not saved.

### Definition schema

Missions are plain JSON so content can be edited without touching GDScript:

```json
{
  "id": "first_job",
  "title": "First Job",
  "giver": "Rosa",
  "reward": 500,
  "complete_objective": "Mission complete\nExplore Nightfall City.",
  "start_step": 0,
  "dialogue": [
    {
      "at": "start",
      "speaker": "Rosa",
      "text": "Package's at the front desk. Don't open it.",
      "voice": "rosa_first_job_start"
    },
    {
      "at": "complete",
      "speaker": "Rosa",
      "text": "Clean work. $500 is yours.",
      "voice": "rosa_first_job_complete"
    }
  ],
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
    },
    {
      "id": "deliver",
      "objective": "Deliver the package",
      "prompt": "{interact} — Deliver package",
      "toast": "+$500 — job complete",
      "sound": "cash",
      "position": [72.0, 0.13, 18.0],
      "radius": 3.0,
      "time_limit": 150.0,
      "heat": 12.0,
      "marker_color": "#45E0D0"
    },
    {
      "id": "vanish",
      "objective": "Reach the safehouse",
      "prompt": "{interact} — Enter safehouse",
      "position": [0.0, 0.2, 34.5],
      "radius": 3.0,
      "arrive": true,
      "marker_color": "#45E0D0"
    }
  ]
}
```

| Field | Required | Rules |
| --- | --- | --- |
| `id` | yes | Stable identifier; saved with progress |
| `title` | yes | HUD heading |
| `giver` | no | Contact credited on completion; matches a `ContactBook` id or name, default `Rosa` |
| `reward` | no | Cash added on the final step; default 0 |
| `complete_objective` | no | HUD text after completion; default "Mission complete" |
| `start_step` | no | Index into `steps`; default 0 |
| `dialogue` | no | Array of authored lines; omitted/empty means the mission says nothing |
| `dialogue[].at` | yes | `start`, `complete`, or a step id. Each beat may appear once |
| `dialogue[].speaker` | yes | Name shown in the subtitle tag (for example `Rosa`) |
| `dialogue[].text` | yes | Subtitle line; held for 5.5 s and replaced by the next beat |
| `dialogue[].voice` | no | Lowercase cue name. The runner tries `assets/audio/vo/<cue>.wav` then `.ogg`; a missing file is a silent placeholder |
| `steps` | yes | Non-empty array of step objects |
| `steps[].id` | yes | Unique within the mission; saved as the state |
| `steps[].objective` | yes | HUD objective after the title |
| `steps[].prompt` | yes | Interaction prompt shown inside the radius; `{interact}` / `{retry_mission}` tokens resolve to the active device glyph |
| `steps[].toast` | no | Toast shown when the step completes |
| `steps[].sound` | no | Name from the `Sfx` library |
| `steps[].position` | yes | `[x, y, z]` fallback world position; an anchor replaces it when it resolves |
| `steps[].anchor` | no | Semantic interior or district anchor resolved against the generated city. `focus_reception` targets the forced spawn-office reception. Other named anchors select the nearest matching building to the plaza: `office_reception_north`, `office_open_east`, `shop_market_east`, `shop_boutique_south`, `shop_cafe_east`, and `shop_cafe_west`. Ash Row adds the clock plaza anchors `ash_clock`, `ash_clock_north`, and `ash_clock_kerb`, and the four residential terrace anchors `home_ash_row_west`, `home_ash_row_east`, `home_ash_row_north`, and `home_ash_row_south` (with `_kerb` variants). Kilnworks adds `kilnworks_gate`, `kilnworks_north`, `kilnworks_kerb`, `kilnworks_warehouse`, `kilnworks_workshop` (with `_kerb` variants), and `kilnworks_dock_north`, `kilnworks_dock_south`, `kilnworks_dock_east`, and `kilnworks_dock_west`. Unknown anchors keep the authored position |
| `steps[].radius` | no | Positive interaction radius; default 3 m |
| `steps[].time_limit` | no | Seconds allowed for the step; omitted/0 disables the timer |
| `steps[].vehicle_required` | no | Boolean. Once the player enters a vehicle, exiting fails the step; default false |
| `steps[].in_vehicle` | no | Boolean. The step only prompts or advances while the player is inside a vehicle; default false |
| `steps[].arrive` | no | Boolean. The step advances automatically on entering the radius, with no `E` press; default false |
| `steps[].heat` | no | Zero or positive float. Reports that much heat at the completed step position; default 0 |
| `steps[].marker_color` | no | HTML colour; default gold |

`MissionDefinition.validate()` rejects malformed definitions and logs every error with the file
path; the runner refuses to start an invalid mission instead of crashing. The validator also rejects
an unknown `dialogue[].at`, two lines on the same beat, an empty speaker or text, an empty `giver`,
and a voice cue that is not a lowercase identifier. `catalog.json` lists the thirty authored
contracts in order and validates that each id matches its definition. `test_run.json` is a
one-step example used by the smoke test to prove a second mission runs through the same code;
`checkpoint_run.json` adds a vehicle-required step, a timed step, and a reward for the
failure/retry checks.

Anchors keep mission content independent of the city layout. The First Job pickup asks for
`focus_reception`; the Lowline contracts use the named office, market, boutique, and café anchors
above, the Ash Row contracts use the clock plaza and four terrace anchors, and the Kilnworks
contracts use the stack plaza, the warehouse and workshop, and the four dock anchors. The runner
resolves each anchor to the nearest matching room, terrace, or loading bay before building markers
or checkpoints. An unknown anchor leaves the authored fallback in place.

Each mission starts with a checkpoint at the player's position. Completing an objective moves the
checkpoint to that objective and records the next active step. Death, leaving a vehicle-required
step, or a timeout fails the run; `R` retries from the checkpoint with full health. The save file
stores the checkpoint, timer, failure state, and reward-paid flag. The catalog separately stores
which contracts are finished and which one is active, so loading a save restores the same unlocked
set and the same live contract.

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
- [x] The catalog holds thirty contracts in a fixed unlock order.
- [x] Completing a contract records it, unlocks the next, and offers it in the phone.
- [x] Starting an available contract switches the runner to its definition and first beat.
- [x] The phone refuses to start a locked, active, failed, or completed contract.
- [x] Save/load restores the completed set and the active contract, including its step.
- [x] A finished contract is not restored as active work.
- [x] `arrive` steps advance on entry; `in_vehicle` steps wait for a car; `heat` reports once.
- [x] All thirty contracts resolve their named interior or district anchors and pass the same validator.
- [x] Each contract's authored giver credits the matching `ContactBook` contact on completion.
- [x] Each contract opens and closes with dialogue; every line names a speaker and a VO cue.
- [x] Dialogue shows on the beat, clears on a line-less beat and on load, and never captures input.
- [x] Unknown beats, duplicate lines, and malformed voice cues are rejected by the validator.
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
