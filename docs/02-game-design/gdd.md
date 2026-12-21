# Game Design Document — Sodium

**Status:** Active (living document)
**Version:** 0.1
**Owner:** Design
**Last updated:** 2026-12-20

This is the master design reference. It describes the intended game, not only the current build.
Where the slice differs, it is called out explicitly. Technical implementation lives in the
[Technical Design Document](../03-technical/tdd.md).

---

## 1. Overview

| Item | Value |
| --- | --- |
| Genre | Third-person open-world crime sandbox with a first-person pistol view |
| Fantasy | Rise from nobody to somebody in a corrupt harbour city |
| Tone | Neon-noir; grounded, tense, occasionally warm |
| Perspective | Third person, over-the-shoulder on foot; chase camera in vehicles |
| Camera | Mouse/right-stick orbit on foot; auto-follow while driving |
| Target rating | ESRB M / PEGI 18 |
| Platforms | Windows, macOS, Linux first; web/console later if justified |
| Session | 20–90 minutes |
| Engine | Godot 4.7.2 |

## 2. Player experience goals

1. **Orientation within 60 seconds.** The player knows where they are, what they can do, and what
   to do next.
2. **A city that reads.** Landmarks, lighting, and district identity make navigation intuitive.
3. **Competence fantasy.** Controls respond immediately; failure is understandable; mastery is
   visible.
4. **Stories worth retelling.** Systems collide in ways that produce anecdotes, not just outcomes.

## 3. Core loop

```
Explore → Notice opportunity → Prepare → Execute → Get paid → Upgrade → Explore
```

- **Explore:** walk, drive, observe. Discover jobs, shops, shortcuts, ambient events.
- **Notice:** a marker, a phone call, a conversation, a suspicious truck.
- **Prepare:** choose vehicle, route, tools, approach.
- **Execute:** travel, infiltrate, steal, negotiate, escape, fight if needed.
- **Get paid:** cash, items, contacts, access, reputation.
- **Upgrade:** safer cars, better tools, new safehouse, new jobs.

The full breakdown is in [core-loop.md](core-loop.md).

## 4. World and traversal

### 4.1 City identity

Nightfall City is a fictional harbour metropolis on the north-east coast. It rains often. The
economic core is the port; the money lives uptown; the music lives in the clubs; the drugs move
through the docks. The game begins at dusk and the slice holds that moment permanently.

### 4.2 Structure

The city is a grid of blocks separated by roads, interrupted by a diagonal avenue, a waterfront,
a rail corridor, and elevated highways. The full game targets **five districts** within roughly
**4 km²**. The current build is a **31 × 31-block greybox city** (~1.66 km across) with an
authored, irregular street plan; the diagonal avenue remains a full-game target. It already
contains all five district characters — see [world-design.md](world-design.md).

### 4.3 Traversal

| Method | Status | Notes |
| --- | --- | --- |
| Walking / sprinting | Slice | 6 m/s walk, 10 m/s sprint, jump |
| Cars | Slice | Arcade handling, enter/exit |
| Motorbikes | Planned | Faster, more fragile, lane-splitting |
| Boats | Planned | Waterfront district |
| Trains | Planned | Scripted rail line, no driving |
| Helicopters | Late | Mission-specific, expensive |
| Fast travel | Planned | Taxi/train, costs money and time |

Traversal must remain fun without a destination. Handling and camera comfort are reviewed as
features, not as polish.

## 5. Player character

### 5.1 Fantasy

The player is an ambitious outsider with a useful skill set and no reputation. They are not a
superhero. They get tired, bleed, and can be talked out of a job.

### 5.2 Verbs (on foot)

| Verb | Slice | Full game |
| --- | --- | --- |
| Walk / sprint / jump | ✅ | ✅ |
| Enter / exit vehicle | ✅ incl. carjacking | ✅ |
| Interact (pick up, talk, use) | ✅ basic | Context actions |
| Melee attack | ✅ punch combo, animated arms | Punch, grab, throw, counters |
| Block | ✅ hold | Directional guard, parry |
| Firearms | ✅ pistol aim/fire/reload; cover drill | Multiple guns, enemy fire, player cover snapping |
| Stealth | — | Crouch, takedown, visibility meter |
| Phone | ✅ authored contracts, jobs, contacts, messages, map shortcut | Contacts, jobs, map, camera |
| Inventory | — | Small, diegetic (pockets, trunk) |

The player, crowd, and police share one animation state machine: idle, walk, run, aim, hit, and
death are resolved against real speed and combat state, with hysteresis so a body does not flicker
between clips at a threshold. The player's imported walk cycle speeds up into a sprint and leans
into it, the third-person body raises its guard or pistol arms, a hit rocks the torso back, and a
knockout pitches the body to the ground before the safehouse respawn stands it back up.

### 5.3 Health and failure

- Health regenerates only outside combat after a delay (full game).
- Slice: benches are the first safe recovery: sitting stops sprinting and fighting, and once
  bleeding is bandaged a seat restores 3 health per second. Standing up or taking a hit ends it.
- Slice: 100 max health; traffic impacts damage and can knock the player out. Melee uses a
  three-hit punch combo (12/12/18 damage), grabs, and throws with no resource pool; a held block
  absorbs 85% of front damage while chip damage still lands.
- Melee damage is front-loaded through a 2.0 m, 110°-wide arc. A training dummy east of the south
  road at `(7, 36)` has 60 health and resets after 6 s. Every pedestrian is also a target with 30
  health, flee and grab/throw reactions, knockout, and a 12 s recovery. Punches pose a procedural
  shoulder/arm rig through wind-up, active, and recovery so the hands visibly strike.
- Ambient traffic can be carjacked: the driver leaves through the near door as a fleeing
  pedestrian, and the stolen car stays drivable after the player exits.
- Firearms (slice): a 12-round pistol with 48 reserve, 0.16 s between shots, and a 1.35 s reload.
  Body shots deal 26, headshots 52. Drawing the pistol switches to a first-person viewmodel;
  holstering or driving returns to the chase camera. Aiming is held, zooms the view, tightens
  spread, slows movement, and locks the body to the camera. Shots are hitscan from the crosshair
  and walls stop them completely. Pedestrians shot but not killed are knocked down, then get up and
  flee.
- Cover (slice): a cover query samples nearby barriers and cars, preferring points that break an
  attacker's sight line. A trainee in the safehouse drill bay demonstrates it: firing alerts the
  trainee, who runs to a low or high barrier, crouches when needed, and returns home after 6 s.
  Player cover snapping, blind fire, and squad tactics are full-game work.
- Death: the active mission fails; the player respawns on the south street and can retry from the
  last mission checkpoint.
- Full game: respawn at the nearest safehouse or hospital and lose a percentage of carried cash.
- Mission failure: retry from a checkpoint, not the beginning.

## 6. Vehicles

### 6.1 Handling philosophy

Arcade-first. Cars should feel heavy enough to matter, light enough to drift, and predictable at
speed. A sedan is not a sports car; a sports car is not a tank. Surface and weather change grip.

### 6.2 Vehicle classes (full game)

| Class | Role | Example |
| --- | --- | --- |
| Sedan | Starter, cheap, stable | "Marrow 4-door" |
| Coupe | Fast, fragile | "Vesper GT" |
| Muscle | Drift, loud | "Rook V8" |
| Van | Cargo missions | "Hauler" |
| Truck | Heavy, slow, ramming | "Bison" |
| Motorbike | Agility, risk | "Wasp" |
| Boat | Waterfront | "Skipjack" |

**Built (E6-2):** the sedan, coupe, muscle, van, and motorbike are drivable, parked, sold at the
car lot, and mixed into ambient traffic. The coupe trades durability for top speed, the muscle car
sits between sedan and coupe with heavy damage and a louder presence, the van is slower and tougher
with a longer body, and the bike is quick and narrow with a rider, a turning fork, and higher
damage taken. Truck and boat remain later milestones.

### 6.3 Vehicle systems

- Fuel: **no** (busywork without fun).
- Damage: visual deformation and performance loss. The slice removes condition on car, wall, and
  curb impacts, fades power, top speed, and brakes as the body wears, starts bonnet smoke, and can
  stall a low-condition engine for an automatic 2.4 s restart; the garage repairs it.
- Persistence: owned vehicles stored in garages; damaged cars can be repaired for a fee.
  Current: the safehouse plaza lot sells five classes from the $600 Marrow 4-door to the $4,500
  Rook V8; the garage stores one owned vehicle of any class, with ownership, class, paint,
  condition, and directional panel damage saved, a wreck waiting for a $150 recovery, and loading
  returning a drivable car to the lot. The raised plaza is entered by car from the west road
  through a marked service driveway.
- Radio: two original stations play in every enterable car — SODIUM FM 88.4 (night-drive
  synthwave: *Lowline Nights*, *Meridian Glass*, *Ash Row Rain*) and KILN FM 101.9 (furnace-shift
  industrial: *Slag & Steam*, *Gatehouse Static*, *Stack Light*). Each station plays its ident
  before its playlist; `T`/D-pad Right toggles power and `Y`/D-pad Left cycles stations while
  driving. Every ident and track is project-owned synthesis, and radio state is session-only;
  more stations and DJ voice remain later work.
- Enter/exit: anywhere, with a short animation in production. Slice: instant.

## 7. City life

### 7.1 Pedestrians

- Walk a sidewalk graph, wait at crossings, react to danger and horns.
- Current: a 160-walker pool on a 3,844-node sidewalk graph with 3,600 painted crossings, seeded
  destinations and idle pauses, local avoidance around the player and cars, aimed-weapon panic,
  and solid collision against cars. Twenty-four start around the spawn and safehouse. Walkers
  within 115 m simulate, walkers beyond 165 m sleep, walkers beyond 220 m hide, and hidden walkers
  recycle into the local ring to hold a 32-active target.
- Full game: schedule-based destinations, small group conversations, phone use, umbrellas in rain,
  and signal-aware crossing queues.

### 7.2 Traffic

- Lane-based, right-hand traffic, intersections with right-of-way.
- Slice: lane graph with random turns, fixed-time signals, visible masts, and cars that stop at
  red and clear on green. Traffic wraps at the city edge. Cars exchange crash impulses from their
  closing speed: a shunt pushes both bodies apart, off-centre hits spin the nose, struck panels
  take condition damage, and a short spark and audio burst marks the contact. The player's car
  and ambient traffic share the same 5 m/s crash gate, 0.7 s pair cooldown, and 4–28 damage curve.
- Full game: demand-actuated lights, jams, pedestrians crossing on signals, and police response.

See [AI and traffic](../03-technical/ai-traffic.md).

### 7.3 Ambient events

- Street races, mugging in progress, delivery breakdown, police stop, shop robbery, stray dog.
- Ambient events are **not** quests; they can be ignored and they resolve themselves.

## 8. Missions and crime systems

### 8.1 Mission philosophy

A mission is a **situation**, not a script:

1. A goal the player understands.
2. A location with multiple approaches.
3. Constraints that create pressure (time, witnesses, cargo fragility, heat).
4. A consequence that persists (money, reputation, police heat, world state).

Missions should be completable in at least two meaningfully different ways.

### 8.2 Mission types

| Type | Core verb | Example |
| --- | --- | --- |
| Delivery | Drive / protect | Take a package across town without losing it |
| Theft | Steal / escape | Lift a car from a locked lot |
| Intimidation | Threaten / brawl | Convince a shopkeeper to pay |
| Heist | Plan / execute | Multi-stage, high payout, high heat |
| Favour | Help / negotiate | Drive a contact's relative to the hospital |
| Race | Drive / optimise | Point-to-point through traffic |
| Investigation | Observe / follow | Tail a target without being seen |

### 8.3 Slice mission: "First Job"

The complete specification is in [mission-design.md](mission-design.md). Summary: pick up a
package from a corner, deliver it across the neighbourhood, earn $500. It validates objective
tracking, interaction, markers, money, and save/load.

The 0.5 arc adds five authored contracts behind First Job: **The Short Straw**, **Heavy Weather**,
**The Quiet Part**, **Rain Check**, and **Last Light**. The phone's `CONTRACTS` tab offers the next
available contract, only a finished contract unlocks its successor, and the completed set plus the
active contract save with the game. The contracts use named office, market, boutique, and café
interiors, step timers, a vehicle leg, heat reports, and Rosa/Kade dialogue with VO cue hooks. The
runner and schema gained `arrive`, `heat`, and `dialogue` fields; the core step model is unchanged.

### 8.3.1 Story act 1 — *The Clearing House*

The 0.7 story layer runs over the thirty-contract catalog as a separate data-driven act
(`game/data/story/act1.json`). Three chapters follow the districts: **First Mile** (Lowline),
**The Rent Roll** (Ash Row), and **The Closing Book** (Kilnworks). Each chapter opens with a
Narrator beat, fires four narration beats across its contracts (start and completion hooks), and
closes on a specific contract — Last Light, Clock Out, and Closing Book. Fifteen beats and an
epilogue are voiced through logical cue hooks (`story_*`) that play a matching WAV from
`game/assets/audio/vo/` if present and otherwise present as a silent subtitle. Story lines queue
behind contract dialogue so a contract's own line is never overwritten. Closing Book pays a
$2,500 reward once and closes the act with the epilogue. Progress lives in its own `story` save
block; older saves derive chapter state from completed contracts without replaying narration or
reward. Chapters, beats, reward, and save rules are specified in
[mission-design.md](mission-design.md#story-act-1--the-clearing-house-e6-4).

### 8.3.2 Story act 2 — *The Collateral*

Act 2 (`game/data/story/act2.json`) opens when Closing Book closes act 1, so the outgoing act's
epilogue and $2,500 reward land before the new act's first chapter announces itself. Three Meridian
chapters follow the exchange: **The Opening Position** (closes on Quiet Tape), **The Short Side**
(closes on After Hours), and **The Last Guest** (closes on Last Guest). Sixteen narrator beats and
an epilogue use the same logical `story_act2_*` cue hooks and silent fallback, and The Last Guest
pays a $4,000 reward once before the story marks complete. `StoryDirector` loads both acts in order,
tracks per-act reward and epilogue flags in the `story` block, and the phone `STORY` tab renders
one card per act with each act's chapters. A legacy save whose catalog has act 1 complete opens
act 2 at The Opening Position silently, with no replay or second payout. See
[mission-design.md](mission-design.md#story-act-2--the-collateral-e6-6).

### 8.4 Wanted / police

- Heat is a per-district meter, not a universal star count.
- Police escalate from patrol → pursuit → roadblocks → PITs → arrests.
- A wanted or lockdown cruiser behind the suspect car can PIT its rear quarter, yawing it out of
  the chase line on a 6 s cooldown.
- A wanted suspect on foot who stays unarmed and nearly still within 2.6 m of an officer for 1.5 s
  is arrested: heat clears, a 15% (capped at $750) cash fine is charged, the BUSTED overlay
  appears, the player returns to the safehouse sidewalk, and the active contract or side job fails.
- Escape by breaking line of sight, changing vehicle, reaching a safehouse, or letting heat decay;
  wanted district heat and counters save in a `police` block and reload with a fresh response.
- The slice implements the heat meter, six foot patrols, an investigate/search response, wanted
  and lockdown pursuit cruisers, a lockdown roadblock, rear-quarter PITs, compliance arrests, and
  safehouse/death/arrest clears. Squad formations and tactical squads remain future work. See
  [police-heat.md](../03-technical/police-heat.md).

## 9. Progression and economy

### 9.1 Currencies

| Currency | Meaning | Slice |
| --- | --- | --- |
| Cash | Spendable money; lost on death | ✅ |
| Reputation | Access and job quality per contact/faction | ✅ Contacts (trust saved; job tiers not yet gated) |
| Favours | One-use social currency | — |

### 9.2 Progression axes

1. **Money** — buy tools, cars, safehouses, clothes.
2. **Access** — districts, contacts, job tiers, shops.
3. **Skill (player)** — driving, shooting, route knowledge. No stat grind.
4. **Story** — the city's power map changes after key missions.

### 9.3 Slice economy

Start with **$250**. One mission pays **$500**. The 0.4 slice adds a walk-up ammo counter
($80 for 24 rounds, 240-round shop cap), instant garage repairs scaled to vehicle condition,
a free safehouse rest that restores health, clears heat, and autosaves, a $600 used car sold
from the lot beside the garage, a repeatable courier board paying $200 for a three-minute
delivery, a gold chop-shop shutter paying $350 for a marked car delivered within four minutes,
and a violet shakedown board paying $300 for a three-second gunpoint hold within 150 seconds.
The car's ownership, paint, condition, and directional panel damage are saved; loading returns it
to the lot, and a wreck must be recovered for $150. Every walk-up service opens a paused panel:
the ammo counter sells one or more whole 24-round boxes with a live total, the garage offers the
quoted repair, a repaint, or wreck recovery, and the lot confirms the Marrow purchase. Disabled
rows explain a full reserve or a short wallet. An active courier, theft, or shakedown run also
survives save/load, while expiry or death loses the parcel, car, or debtor without pay.
Numbers are placeholders for testing feedback and save persistence. See
[economy.md](economy.md).

### 9.4 Contacts

Eight contacts remember how the player works. **Rosa** (fixer) starts at 12 trust and gains 4 for
each delivered parcel, 10 for a completed contract she gave, and loses 2 when a parcel expires.
**Kade** (fence) starts at 8 and gains 6 for each car handed to the chop shop, 10 for a completed
contract he gave, and 5 for each collected debt, losing 2 for an expiry, a shot, a beaten debtor,
or a lost run. **Mara** (landlady) starts at 10 and **Nell** (bookkeeper) starts at 6; each gains
10 when one of her three Ash Row contracts completes. **Hollis** (foreman) starts at 9 and
**Wren** (rail clerk) starts at 7; each gains 10 when one of their four Kilnworks contracts
completes. **Sable** (broker) starts at 6 and **Ivo** (concierge) starts at 8; each gains 10 when
one of their five Meridian contracts completes. A contract credits the contact named by its
`giver` field. Trust is clamped to 0–100
and reads as `STRANGER`, `KNOWN` (20), `TRUSTED` (50), or `INNER CIRCLE` (80). The contract desk's
`CONTACTS` tab shows each score, the next threshold, lifetime completed/failed counts, and the
last reason it moved. The book listens to job signals, so it can never pay twice or drift from the
run that changed it. Trust saves with the game and blank saves start all eight contacts at their
authored values. Gating job tiers, prices, or protection on these scores is future work.

## 10. UI and UX

- Minimal, diegetic where possible, readable at 1080p and on a TV.
- HUD: money, health, objective, interaction prompt, vehicle speed, north-up minimap.
- Full map (`M`) with pan, zoom, mission objective, drivable cars, and safehouse; the map pauses
  the world and never stacks with the pause menu.
- Contract desk (`J`) with mission and side-job cards, a contacts tab, and the notification log;
  it is read-only and never accepts work. The phone (`P`) carries `CONTRACTS`, `JOBS`, `STORY`,
  `CONTACTS`, and `MESSAGES` tabs; only `CONTRACTS` can start the next available authored
  contract, while side jobs still start only at their world boards. `STORY` shows the act card,
  chapter status, beat progress, latest narrator thread, reward state, and epilogue.
- Full rules in [ui-ux.md](ui-ux.md).

## 11. Audio

- Diegetic-first: city hum, distant sirens, rain, radio, engine.
- Music is sparse and reactive; silence is a tool.
- The slice uses original synthesized footsteps, engine, UI, mission, and impact sounds; layered
  city ambience and two radio stations now ship as original synthesis, while story and mission VO
  remain cue hooks with silent-subtitle fallback. Direction in
  [audio-direction.md](../04-art-audio/audio-direction.md).

## 12. Accessibility

Target baseline from day one:

- Remappable keyboard and controller bindings (E7-2; core verbs already have pad bindings).
- Subtitles for all dialogue with speaker labels, 100–150% size, and a solid-background option.
- Colour-blind-safe objective markers (shape + text, not colour alone) and colour-blind heat and
  health ramps.
- Adjustable camera sensitivity, invert Y, FOV.
- No quick-time events that require rapid repeated presses.
- Pause always available in single-player.
- Reduced motion removes camera shake, body lean, and driving slip roll and softens damage
  flashes; motion blur is not used.

Slice: keyboard and controller parity for every core verb, device-following glyphs, adjustable
look sensitivity (mouse and stick), invert Y, FOV, shape+text markers, and pause. Remapping,
subtitles, and motion toggles are not yet present. See [controls.md](controls.md).

## 13. Technical constraints that shape design

- Single-player only; no server dependency.
- 60 FPS at 1080p on a 4-year-old mid-range GPU.
- Streaming city chunks; never load the whole map at once (post-slice).
- Quick save anywhere; mid-mission saves record the active step and checkpoint.
- Content must be authorable by a small team; prefer modular kits and data files.

## 14. Slice vs full game

| Area | Slice (0.1) | Full game target |
| --- | --- | --- |
| Map | 31×31 greybox blocks, ~1.66 km across | 4 districts, ~4 km² |
| Missions | 1 delivery | 20+ authored + systemic jobs |
| Vehicles | 3 drivable + ambient traffic | 25+ models, 7 classes |
| Combat | Melee + pistol + cover drill + police patrols | Full weapon set, player cover, pursuit |
| Police | District heat, foot patrols, investigate/search, pursuit cruisers, roadblock, PITs, arrests, wanted persistence | Heat, PIT, arrests, tactical squads |
| Characters | None | 12+ speaking roles |
| Audio | None | Full SFX, radio, score |
| Art | Primitives | Stylised realistic, custom assets |
| Save | JSON quick save | Slots, autosave, migration |
| Platforms | Desktop | Desktop first, console/web evaluated |

## 15. Content plan (post-slice)

1. **Core sandbox:** combat, police, shops, garage, three mission types, one art-passed district.
2. **Vertical content:** six authored missions, two contacts, one safehouse, radio station.
3. **City build:** Ash Row, Kilnworks, and Meridian as the second, third, and fourth districts
   with twenty-four more contracts and six contacts, bringing the catalog to 30 missions, then
   further districts and dynamic weather.
4. **Story:** 8–12 hour campaign, endings, credits.
5. **Polish:** accessibility, performance, localisation, certification.

## 16. Open design questions

| # | Question | Owner | Status / needed by |
| --- | --- | --- | --- |
| D1 | Silent protagonist or voiced? | Narrative | Core sandbox |
| D2 | Fixed dusk vs day-night cycle? | Design | Core sandbox |
| D3 | Wanted system scope? | Design | Core sandbox |
| D4 | Mission checkpoints: manual or automatic? | Design | ✅ Automatic at mission start and each objective (0.2) |
| D5 | How much interior space? | Level design | City build |
| D6 | Melee depth vs firearm focus? | Combat | Core sandbox |

## 17. Change log

| Version | Date | Change |
| --- | --- | --- |
| 0.1 | 2026-11-14 | Initial GDD created from the vertical-slice plan. |
| 0.2 | 2026-11-18 | Automatic mission checkpoints, failure, and retry; slice health reflects traffic damage. |
| 0.2 | 2026-11-19 | Lane-graph traffic with turns, fixed-time signals, signal masts, and an F3 lane/light overlay. |
| 0.2 | 2026-11-19 | Sidewalk graph and graph-navigating pedestrians; F3 overlay extended to sidewalks and pedestrian routes. |
