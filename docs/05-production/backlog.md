# Backlog

**Status:** Active
**Last updated:** 2026-12-21

The backlog is ordered by value, not by ease. Priority: **P0** blocks the current milestone,
**P1** required for the next milestone, **P2** valuable but deferrable, **P3** idea parking lot.
Estimates: S (< 1 day), M (1–3 days), L (1 week), XL (> 1 week).

GitHub issues are the live tracker; this file is the curated view and planning record.
**Tracker state (2026-11-30):** the curated backlog is authoritative until issues are filed during
milestone grooming. Later epics stay in this view rather than being opened early.

## Epic E0 — Foundation ✅

| ID | Story | Priority | Est. | Status |
| --- | --- | --- | --- | --- |
| E0-1 | Document vision, pillars, GDD, TDD | P0 | M | ✅ |
| E0-2 | Set up git, shared remote, licensing, templates | P0 | S | ✅ |
| E0-3 | Install Godot and scaffold project | P0 | S | ✅ |
| E0-4 | CI headless import check | P0 | S | ✅ |

## Epic E1 — Vertical slice 0.1 ✅

| ID | Story | Priority | Est. | Status |
| --- | --- | --- | --- | --- |
| E1-1 | Player movement, sprint, jump | P0 | M | ✅ |
| E1-2 | Third-person camera with collision | P0 | M | ✅ |
| E1-3 | Procedural city | P0 | L | ✅ |
| E1-4 | Drivable arcade car + enter/exit | P0 | L | ✅ |
| E1-5 | Ambient traffic and pedestrians | P1 | M | ✅ |
| E1-6 | Mission "First Job" | P0 | M | ✅ |
| E1-7 | HUD | P0 | M | ✅ |
| E1-8 | Save/load v1 | P0 | M | ✅ |
| E1-9 | Tag v0.1.0 + release notes | P0 | S | ✅ |
| E1-10 | Demo capture + release asset | P0 | S | ✅ |
| E1-11 | Three first-time playtests + findings | P0 | S | ⬜ |

## Epic E2 — Core sandbox foundations (0.2)

**Status:** all E2 stories are shipped; E6-4 story act 1 and the second radio station are
complete, E6-5 (Meridian and ten missions) is complete, and E6-6 (story act 2 and the pursuit
pass) is complete. A ten-step presentation and onboarding pass now runs ahead of E6-7 in roadmap
order; step 1 (title entry scene, newest-save Continue, and the shared Settings panel), step 2
(one-time New Game guided start), step 3 (priority-managed HUD prompt and objective
arbitration), step 4 (HUD split into focused widgets behind the existing facade), and step 5
(subtitle size/background, colour-blind cues, and reduced motion in the shared Settings panel)
are complete, while E6-7 boats and waterfront remains parked until that pass finishes. Epic E2
through E5 are shipped: audio,
pause/settings, data-driven missions, checkpoints, save v2, minimap/map, traffic and pedestrian
navigation, controller support, streaming, the district-scale city, melee, firearms, death,
cover, police heat and pursuit, combat audio, shops, garage, safehouse, owned vehicles, courier,
theft, intimidation, ambient events, radio, vehicle damage, traffic crash reactions, six authored
missions, two contacts, Lowline art and interiors, the HUD/UI art pass and phone, rain, and the
unsigned demo pipeline. E6-1 now adds Ash Row, the Ash Clock, the residential prop kit, six Ash
Row contracts, Mara and Nell, and the `giver` credit path. E6-2 adds five drivable vehicle classes
(sedan, coupe, muscle, van, bike), procedural class bodies, class-aware handling/damage, a
multi-class garage and car lot, ambient class mixing, and scaled theft payouts. E6-3 adds
Kilnworks, the 68 m brick stack, the industrial street kit, enterable warehouse and workshop
frontages, Hollis and Wren, and eight yard contracts. E6-4 adds story act 1 *The Clearing House*
(three chapters, fifteen narrator beats, epilogue, 16 VO cue hooks with silent fallback, $2,500
one-time reward, phone `STORY` tab, HUD strip, `story` save block) and KILN FM 101.9 (ident plus
three generated works-yard tracks, station cycling, per-station resume). Recorded VO,
signing/notarisation, platform launch checks, and the public release remain.

| ID | Story | Priority | Est. | Milestone |
| --- | --- | --- | --- | --- |
| E2-1 | Audio buses + settings (master/music/SFX) | P0 | M | 0.2 ✅ |
| E2-2 | Footsteps, engine loop, UI sounds | P0 | M | 0.2 ✅ |
| E2-3 | Pause menu + settings (sensitivity, invert Y, FOV) | P0 | M | 0.2 ✅ |
| E2-4 | Data-driven mission definitions + runner | P0 | L | 0.2 ✅ |
| E2-5 | Mission checkpoints and fail/retry | P0 | L | 0.2 ✅ |
| E2-6 | Save v2: slots, atomic write, autosave | P0 | L | 0.2 ✅ |
| E2-7 | Minimap + map screen | P1 | L | 0.2 ✅ |
| E2-8 | Traffic lane graph, turns, lights | P0 | XL | 0.2 ✅ |
| E2-9 | Sidewalk graph + pedestrian navigation | P1 | L | 0.2 ✅ |
| E2-10 | Controller support and glyphs | P1 | M | 0.2 ✅ |
| E2-11 | Streaming prototype: 128 m cells with worker planning | P1 | XL | 0.2 ✅ |
| E2-12 | District-scale city: 31 × 31 blocks, districts, parks, storefronts | P0 | XL | 0.2 ✅ |

**E2-10 QA follow-up:** the gameplay path is covered by simulated joypad events in the smoke suite;
a physical Xbox/DualSense pass (glyph family, trigger feel, focus order) remains as CT1–CT12 in
[the test plan](../07-qa-release/test-plan.md).

**E2-11 QA follow-up:** the automated 60-second sweep crosses every cell boundary and verifies
pop coverage, budgets, memory, and entity identity. A manual drive (ST1–ST5 in the test plan)
remains for visual pop review on minimum-spec hardware.

**E2-12 QA follow-up:** the expanded city is covered by 494 smoke checks, the 60-second streaming
sweep, and 194/144 combat checks. The 160-walker crowd is distance-tiered with a 48-active local
target, and hidden walkers recycle across districts. Remaining work is visual rather than
functional: industrial sawtooth roofs, silos, fences, loading bays, district-weighted
traffic/pedestrian density, and a 1080p frame-time pass across all five districts (WT1–WT8 in the
test plan).

## Epic E3 — Combat and consequences (0.3)

| ID | Story | Priority | Est. | Milestone |
| --- | --- | --- | --- | --- |
| E3-1 | Melee: punch, block, grab, throw | P0 | L | 0.3 ✅ |
| E3-1a | World reactions: hand animation, carjacking, pedestrian targets | P0 | L | 0.3 ✅ |
| E3-2 | Firearms: aim, fire, reload, hit reactions | P0 | XL | 0.3 ✅ |
| E3-3 | Damage/health/death/respawn + cash penalty | P0 | M | 0.3 ✅ |
| E3-4 | Cover system and cover AI | P1 | L | 0.3 ✅ |
| E3-5 | Police heat model, patrols, foot pursuit, and officer combat | P0 | L | 0.3 ✅ |
| E3-6 | Pursuit director (first pass) | P1 | XL | 0.3 ✅ |
| E3-7 | Combat audio and feedback | P1 | M | 0.3 ✅ |

**E3-1 QA follow-up:** melee and world reactions are covered by 144 headless acceptance checks
plus smoke wiring checks. A physical-controller melee feel pass and a manual visual review of the
dummy's impact flash, punch arm extension, throw arc, carjacking, pedestrian reactions, and HUD
target strip remain (ME1–ME20 in [the test plan](../07-qa-release/test-plan.md)).

**E3-2 QA follow-up:** firearms are covered by 194 headless acceptance checks plus smoke wiring
checks, including the first-person viewmodel, camera blend, 55° aim zoom, and 0.16 s fire interval.
A manual pass remains for physical-controller trigger/shoulder feel, first-person motion comfort,
reticle legibility at 1080p, tracer lifetime at distance, muzzle-light flicker on nearby geometry,
and the failed-mission reload/retry priority (FA1–FA20 in
[the test plan](../07-qa-release/test-plan.md)). Ammo persistence now ships with E4-1.

**E3-3 QA follow-up:** death, respawn, and the medical bill are covered by 76 headless acceptance
checks. A manual pass remains for knockout-screen legibility at 1080p, the 2.2 s hold's readability
with the pause menu, and bill/toast timing on a physical controller (DE1–DE10 in
[the test plan](../07-qa-release/test-plan.md)).

**E3-4 QA follow-up:** cover queries and the simple agent are covered by 48 headless acceptance
checks plus manual drill scenarios. Remaining work is visual and feel: legibility of the low/high
barriers, whether crouch reads clearly at 1080p, and whether a 6 s alert timeout feels right
(CO1–CO8 in [the test plan](../07-qa-release/test-plan.md)). Direct steering is intentional for
this slice; navmesh pursuit moves to E3-6, and player cover snapping remains future work.

**E3-5 QA follow-up:** heat, foot pursuit, officer combat, and loot drops remain covered by the
police acceptance suite (190 checks including E3-6), 494 smoke checks, and the HUD/readout wiring. The accuracy model, 0.35 s aim
wind-up, forced hit/miss branches, and muzzle-cover blocking are covered automatically. A manual
pass remains for tier readability at 1080p, patrol silhouettes at distance, whether 8 s of
searching feels long enough, whether the 30–85% accuracy curve and time-to-down feel fair at
wanted/lockdown, health-strip legibility, and whether the safehouse clear is signposted clearly
(PL1–PL14 in [the test plan](../07-qa-release/test-plan.md)). Vehicle pursuit and the lockdown
roadblock were implemented in E3-6; E6-6 later added PIT manoeuvres and compliance arrests, while
squad tactics remain future work.

**E3-6 QA follow-up:** wanted and lockdown pursuit cruisers and the roadblock are covered by 190
headless police checks, including fleet composition, lane spawning, signal bypass, light-bar
state, siren start/stop, parked physics, cross-lane yaw, and retirement. E3-7 completed the siren
loop and the hard-stop tyre cue. Active cruisers now show on the minimap and full map as red/blue
diamonds, with edge clamping on the minimap and a crossbar for a roadblock. E6-6 added PIT
manoeuvres and arrests; remaining work is feel and readability: PIT contact at speed, arrest
timing, and a manual 1080p pass on whether a roadblock is visible in time to avoid it (PL15–PL25
in [the test plan](../07-qa-release/test-plan.md)).

**E3-7 QA follow-up:** combat audio and feedback are covered by 494 smoke checks, 194 firearm
checks, and 190 police checks. Coverage includes source-attached 3D sirens with cleanup on
carjack/retirement, positional bullet and flesh impacts, the body/headshot HUD hitmarker, and the
cruiser hard-stop tyre cue. A manual headphone pass remains for 3D panning and falloff, siren
loudness at distance, hitmarker legibility at 1080p, and whether the roadblock reads in time at
night (A12a–A12c and PL15–PL18 in [the test plan](../07-qa-release/test-plan.md)).

## Epic E4 — Economy and city life (0.4)

| ID | Story | Priority | Est. | Milestone |
| --- | --- | --- | --- | --- |
| E4-1 | Shops, garage, safehouse, repairs | P0 | L | 0.4 ✅ |
| E4-2 | Vehicle purchase and persistence | P0 | L | 0.4 ✅ |
| E4-3 | Repeatable delivery job | P0 | M | 0.4 ✅ |
| E4-4 | Repeatable theft job | P0 | M | 0.4 ✅ |
| E4-5 | Intimidation job | P1 | M | 0.4 ✅ |
| E4-6 | Ambient events (race, mugging, breakdown) | P1 | L | 0.4 ✅ |
| E4-7 | Radio framework + one station | P1 | L | 0.4 ✅ |
| E4-8 | Vehicle damage and repair | P1 | L | 0.4 ✅ |
| E4-9 | Traffic crash reactions: car-to-car impulse, spin-out, damage, sparks | P1 | M | 0.4 ✅ |

**E4-1 QA follow-up:** the safehouse plaza now has a walk-up ammo counter ($80 for 24 rounds,
240-round cap) and a garage repair bay ($1.50 per missing condition point with a $40 minimum,
rounded up to $10). Collisions with cars, walls, and curbs remove condition, repairs are instant, the
safehouse restores health and clears heat, and ammo now survives save/load. A marked service
driveway on the plaza's west edge at `(-20, 45)` is the only vehicle entrance; the economy suite
drives a car through it from the road into the bay instead of teleporting. The rules are covered by
the 650-check economy suite (now including E4-2 through E4-5 and E5-4) plus the 541-check smoke
suite. A
manual pass remains for 1080p sign legibility, whether $80 per pack and $40–$150 repairs feel right
against the $500 payout, prompt readability at the plaza, whether the service entrance reads from
the west road, and how easy the repair bay is to drive into. The E5-4 shop panel and map glyphs
now sit on top of these counters.

**E4-2 QA follow-up:** the used-car lot at `(-15.5, 47.5)` sells the Marrow 4-door for $600 to a
player on foot and spawns it at `(-15.5, 43)`. Ownership, paint, and condition are saved in a root
`garage` block; older saves without the block load with an empty lot. Loading always returns the
owned car to the lot, including after a save taken while driving, and the player still restores on
foot at the saved position. The lot is reached through the marked service driveway on the plaza's
west edge. The rules are covered by the 650-check economy suite and the 541-check smoke suite. A
manual pass remains for whether $600 feels right after the First Job payout, lot and sign legibility
at 1080p, whether the spawned car is easy to find and enter, and whether returning the car to the
lot on load reads clearly (EC12–EC17 in
[the test plan](../07-qa-release/test-plan.md)).

**E4-3 QA follow-up:** an amber courier board at `(8, 48)` on the east side of the safehouse plaza
offers a repeatable $200 delivery run with a 180-second limit and six sidewalk drop points around
the centre. The board refuses a second run while a parcel is held, the objective panel is replaced
by a live drop/distance/countdown readout, and the world marker plus minimap/full-map blips follow
the drop. Delivery pays once; expiry or death loses the parcel. The active run, remaining time,
destination, and completed/expired counters are saved in a root `delivery` block, and older saves
load with an idle board. The rules are covered by the 650-check economy suite and the 541-check
smoke suite. A manual pass remains for whether $200 and three minutes feel right, whether the six
drops are readable and reachable on foot or by car, board and marker legibility at 1080p, and
whether the objective override reads clearly beside the mission objective (EC19–EC25 in
[the test plan](../07-qa-release/test-plan.md)).

**E4-4 QA follow-up:** a gold chop-shop shutter at `(18.5, 60)` offers a repeatable $350 car theft
with a 240-second limit and six curb spawns around the centre. Entering the marked Vulture GT trips
a 25-heat alarm; the player must drive it into the 7 m lock-up and hand it over. Expiry, a lost car,
or a knockout drops the run without pay, and the active target, timer, alarm, condition, and
position are saved in a root `theft` block. The rules are covered by the 650-check economy suite and
the 541-check smoke suite. A manual pass remains for whether $350 and four minutes feel right,
curb-spawn visibility, alarm pressure at 25 heat, lock-up and sign legibility at 1080p, and
objective/marker clarity (EC26–EC33 in [the test plan](../07-qa-release/test-plan.md)).

**E4-5 QA follow-up:** a violet shakedown board at `(-18.5, 60)` offers a repeatable $300
intimidation job with a 150-second limit and six sidewalk debtors. The player must draw the pistol,
aim, and hold the debtor at gunpoint inside 5 m for three seconds; pressure decays when the aim or
range breaks. Completion pays once, reports 20 heat, and the debtor leaves. Shots, hurting the
debtor, expiry, or a lost mark cancel without pay; a knockout also pays nothing but does not count
as a failed run. The shakedown, courier, and theft boards are mutually exclusive. The active debtor,
timer, pressure, and counters are saved in a root `intimidation` block, and older saves load with an
idle board. The rules are covered by the 650-check economy suite and the 541-check smoke suite. A
manual pass remains for whether $300 and 150 seconds feel right, whether the three-second hold and
5 m radius are readable, debtor and board legibility at 1080p, the 20-heat police pressure, and
whether the violet marker reads distinctly from the courier and theft markers (EC34–EC42 in
[the test plan](../07-qa-release/test-plan.md)).

**E4-6 QA follow-up:** the city now stages one ambient street incident at a time near the player: a
two-car street race, a sidewalk mugging, or a car broken down at the kerb. Events are not jobs: they
never appear on the HUD or map, never fail, never write save state, and resolve whether or not the
player watches. A deterministic scheduler picks the family from the hour and weather (muggings by
day, races at night, more breakdowns in rain) 48–88 s apart by day, 62–112 s at night, and 44–80 s
in rain, never repeats the previous family, and stages 24–84 m ahead on the road or sidewalk the
player is facing. Placement retries away from junctions, crossings, the opening plaza, and occupied
lanes; road scenes get extra lead distance while the player is driving.

The race puts two scripted cars in the near lane, sounds a horn, and launches them down a 120 m
straight at 23.5–24.7 m/s. `AmbientRacer` keeps its lane, brakes for queued traffic, and leaves no
mission marker or payout. The mugging posts a cornered victim with both hands raised and a mugger
facing them; walking within 5.5 m or waiting 16 s sends the mugger running, and the pair clears
within 8 s. Stopping the mugger before he escapes pays $40 once with a cash cue and toast, while the
assault adds the normal police heat. The breakdown parks a car at the kerb clear of junctions with
the driver on a phone beside it; after 14 s a door cue plays and the car pulls away 70 m. Death
dismisses the live event, and a reload never resumes one.

The rules are covered by the 54-check ambient acceptance suite (new to CI) alongside the smoke,
world, economy, melee, firearm, death, cover, police, streaming, and traffic-soak gates. Three
deterministic captures (`--screenshot=ambient_race|ambient_mugging|ambient_breakdown`) document
staging. A manual pass remains for the 48–112 s cadence, whether a race reads from a block away, the
$40 reward against the police heat, the cornered pose at 1080p, and whether a blocked racer ever
disappears in view (AE1–AE9 in [the test plan](../07-qa-release/test-plan.md)).

**E4-7 QA follow-up:** every enterable car now has a working stereo tuned to one original station,
SODIUM FM 88.4. The station carries a five-second tuning/static/signature ident and three
synthesized tracks (*Lowline Nights* 92 BPM, *Meridian Glass* 114 BPM, *Ash Row Rain* 82 BPM),
all rendered deterministically by `tools/generate_audio.py` at 22.05 kHz mono. Entering a car starts
the station through `Vehicle.set_driver`; exiting stops it and remembers the track and position so
the next car resumes mid-song. Power is a session switch: `T` or D-pad Right toggles it, and a
station switched off stays off in later cars until switched back on. A finished track plays the
ident and then the next song, wrapping without an immediate repeat. The HUD adds one dim
`88.4 SODIUM FM · title` line above the body strip while driving, and the pause menu gains a Radio
slider on the Radio bus (which sends to Music). Weapon switching now ignores input while driving so
D-pad Right is unambiguous. The station rides the tree pause with the engine loops and never writes
save state. The rules are covered by the 72-check radio acceptance suite (new to CI) and the
534-check smoke suite. A manual pass remains for the engine/tyre/radio mix at speed, HUD legibility
at 1080p, whether cross-car resume feels natural, ident frequency during long drives, and the
default Radio level (RA1–RA9 in [the test plan](../07-qa-release/test-plan.md)).

**E4-8 QA follow-up:** body condition now also changes how the car drives. Power stays full to
62%, then fades toward a 55% floor; top speed fades below 70% toward a 70% floor; service brakes
fade below 55% toward 70%. Uneven left/right panel damage adds up to a 0.16 steer pull toward the
bent corner, so a square hit tracks straight. Steam starts at 46% and thickens into a darker
plume below 22%; a 10+ damage hit puffs the bonnet even while parked. A hard hit (8+) at 26% or
lower can stall the engine while driving: throttle drops for 2.4 s while steering and brakes keep
working, a stall and crank cue bookend the silence, and the restart needs no input. The HUD body
strip appends `STEAMING`, `SMOKING`, or `STALLED` to the worst panel, and the stall posts one
self-resolving notice. All four panel totals and a wreck flag now ride the garage save block; a
reload rebuilds dents and lamp wear. A wrecked owned car stays a shell in the street, cannot be
entered, and no fresh car spawns at the lot until the player reports it on foot at the garage.
Recovery costs the $150 maximum quote, removes the shell, clears the wreck flag, and returns a
full-condition car to the lot. Damage and recovery are covered by the damage acceptance suite
(now 196 checks with E4-9) alongside the smoke, world, and economy gates. A manual pass remains
for the wear thresholds at speed, smoke and plume readability at 1080p, stall audio and notice
frequency, steering pull in traffic, and recovery wording (DM1–DM10 in
[the test plan](../07-qa-release/test-plan.md)).

**E4-9 QA follow-up:** car-to-car contact now resolves from the closing speed along the contact
normal, not either car's absolute speed. A pair only reacts at 5 m/s, so two cars travelling
together do not wear each other down, while a head-on carries the sum. The first body to reach
the post-move check damages both struck panels with the shared 4–28 curve, gives each body an
opposite separation impulse capped at 7 m/s, and adds a yaw kick from the contact lever capped at
2.2 rad/s; both cars share the existing 0.7 s crash cooldown. A square hit tracks straight, a
corner hit spins the nose away, and the struck car loses control for 0.30–1.05 s. A player hit
loses throttle for that window while steering, brakes, and chase-camera shake stay live. A struck
traffic car releases its intersection reservation and detour, coasts out of the spin, then resumes
the lane AI; a parked car can be shoved with no driver. Three short-lived sparks mark the point,
the player-involved crash keeps the non-positional mix, and ambient shunts use positional voices.
Recycled traffic is repaired before it returns to the near ring, so ambient condition remains
session-only. The damage suite grew 143→196 with pure closing-speed/push/stun/spin checks, a live
two-car shunt, spark and shared-cooldown checks, driverless recovery, and cap coverage. A manual
pass remains for shunt feel at low and high speed, whether the spin is catchable, spark and crash
readability in traffic, and whether ambient wrecking is too frequent (V8 and DM11–DM14 in
[the test plan](../07-qa-release/test-plan.md)).

**E5-4 QA follow-up:** every walk-up service now opens a paused shop panel instead of buying on
the first press. The panel shows current cash and one row per action; disabled rows keep their
reason visible. The ammo counter's box stepper caps at free reserve room and cash, and the row
total updates with the count before a single atomic charge. The garage offers the quoted repair,
the owned-car repaint, or the $150 wreck recovery as applicable; the lot confirms the Marrow
purchase. A successful sale keeps the panel open while another action remains and closes it when
the service is sold out. The panel refuses to stack on the pause menu or contract desk, and `Esc`
closes it before either. The minimap shows ammo, garage, and car-lot glyphs only while the shops
sit inside its window; the full map always shows all three, and the legend names them. The
economy suite grew 586→650 checks with menu opening/closing, pause state, row text and disabled
reasons, multi-box totals and caps, recovery through the panel, and unknown-row refusal. A manual
pass remains for panel readability at 1080p, focus order on keyboard and gamepad, the box stepper
at the reserve cap, and whether the three map glyphs read apart at minimap size (EC2–EC2b,
EC11b, and DM11 in [the test plan](../07-qa-release/test-plan.md)).

**E5-3:** two contacts now remember how the player works. Rosa (fixer) starts at 12 trust and
gains 4 for a delivered parcel and 10 for a completed mission, losing 2 when a parcel expires.
Kade (fence) starts at 8 and gains 6 for a car handed to the chop shop and 5 for a collected
debt, losing 2 for an expiry, a shot, a beaten debtor, or a lost run. Scores clamp to 0–100 and
read as `STRANGER`, `KNOWN` (20), `TRUSTED` (50), or `INNER CIRCLE` (80). A new `ContactBook`
node listens to the existing mission and side-job signals, so it never polls a run, pays money,
or starts work; the job boards remain the authority. The contract desk gains a `CONTACTS` tab
with two cards and a detail panel showing role, score, next threshold, completed/failed counts,
and the last reason the score moved. A tier reached during a job is written to the notification
log without replacing that job's payout or failure toast; a direct tier change still flashes.
Trust saves as a `contacts` block, and an older save without it restores both authored starting
scores. The economy suite grew 650→683 checks with real delivery/theft/shakedown signal
accumulation, clamping and tier math, log-versus-toast behavior, and contact save/load with a
missing-block fallback; the world suite grew 536→586 with the book, tier math, live signals, and
the contacts tab. A manual pass remains for card and detail readability at 1080p, five-button
filter spacing, keyboard/gamepad focus order, and whether the disabled map button on a person
reads as intentional (CO1–CO7 in
[the test plan](../07-qa-release/test-plan.md)).

## Epic E5 — Production district (0.5)

**E5-1:** the Lowline street kit is in. The commercial district is named Lowline in the HUD, city map,
and police panel. Every district now has a street-dressing style: awning and sign-box palettes, how
often a bay gets one, and its neon colours. Lowline runs denser awnings and sign boxes, magenta,
cyan, violet, and amber neon, a continuous band above the shopfronts, and projecting blade
lightboxes. The band and blade gates are hashed from the footprint so the deterministic block RNG
keeps its draw sequence. A small slice of Lowline's market frontages is now a club (bar, back-bar
bottles, dance floor, DJ booth) or a hotel lobby (reception, key cubbies, luggage cart, bench,
elevator), chosen from the stored interior seed so the city layout does not move. The landmark tower
carries two 14 m lit boards with neon underlines and a four-band crown. The wider street prop kit
adds poster columns, paired newspaper boxes, bike racks with parked bikes, utility cabinets, and
chalk-lined sandwich boards, clustered on each commercial block's curb hub. Poster columns,
boxes, racks, cabinets, and boards ride the existing batched/welded prop paths with coarse
collision boxes; placement uses its own seeded RNG so the city layout and other digests stay
put. The world suite grew from 786 to 792 checks and a `street_props` capture joined the media
set.

**E5-5:** characters are built on the imported Tevy casual walker base. The crowd picks from five
silhouettes (casual, hiker, road worker, race marshal, dog walker), eight jacket tints, and a
0.94–1.04 height scale, with LOD1 within 28 m and LOD2 beyond. Officers use three liveried
textures (patrol, traffic, sergeant), the procedural duty kit, and a 0.97–1.04 visual height
scale that leaves collision and aim on the shared rig. The player uses the casual walker with a
cool tint. That gives nine human looks across the player, crowd, and police.

**E5-2:** six authored missions are built. `catalog.json` orders First Job, The Short Straw, Heavy
Weather, The Quiet Part, Rain Check, and Last Light; each completion unlocks the next, and the
phone's `CONTRACTS` tab starts an available contract. The five new missions use named office,
market, boutique, and café anchors, step timers, a vehicle leg, and heat reports. Every contract
also carries Rosa or Kade dialogue at its opening, key beats, and close, with a logical VO cue per
line; a missing recording is a silent placeholder behind the subtitle. The catalog saves its
completed set and active id separately from the runner's step/checkpoint state, and a finished
contract is never restored as active. The world suite covers the catalog, unlocking, starting,
phone refusal states, dialogue beats, branching approaches, and save/load progression. Steps and
approaches can declare `next`; an approach can override the target, prompt, heat, timer, and
marker colour, and an optional `when: {"in_vehicle": bool}` selects the tracked method. The five
authored contracts use counter/kerb hand-offs, foot/car tails and escapes, and a timed café-block
route. Recorded VO remains.

**E5-6:** the HUD/UI art pass and phone are built. The HUD now uses a shared procedural style
module: 9-slice panels with clipped corners and an accent rail, segmented health/heat/target bars, a
teal-to-amber-to-red health ramp, vector cash/heat/objective/clock/ammo glyphs, a red-accent target
card, and a framed minimap. The pause, city map, contract desk, shop, and phone panels reuse the same
skin, so the paused layers match the in-game HUD. The phone opens with `P` on `CONTRACTS`, `JOBS`,
`CONTACTS`, and `MESSAGES` tabs plus a city-map shortcut; the pause menu exposes it for controller
users. It reuses the contract desk's job and contact snapshots, the mission catalog, and the
notification feed, refuses to stack on the other paused layers, and starts only an available
authored contract — never a side job or a direct money change.

**E5-7:** rain weather and wet materials are built. The clock drives a rain particle field, wet
street and puddle materials, reduced vehicle grip and braking, an ambience rain bed, fog, and
pedestrian shelter routing, all covered by the world and ambient suites.

**E5-8:** the three-platform demo pipeline is built. `game/export_presets.cfg` exports Linux
x86_64, Windows x86_64, and a universal macOS app, with test scenes and fixtures excluded; Linux and
Windows embed the PCK and macOS ships it in the bundle. `tools/build_demo.sh` reads
`application/config/version`, renders the player README,
bundles `LICENSE` and `CREDITS.md`, zips each platform, and writes `SHA256SUMS`; it also supports a
single-platform build. The manual/tag `demo-build.yml` workflow downloads the Godot 4.7.2 editor and
templates, builds all three archives, and uploads them as one artifact. The pause menu shows the
same version string. The packages are unsigned, so Gatekeeper and SmartScreen warn on first launch;
signing, notarisation, a Windows/Linux launch pass, and attaching the archives to a public release
remain.

**E6-1:** Ash Row is built as the second named district. The west and north residential terraces
now display `ASH ROW` on the HUD, map, and police panel; its central plaza at block `(6, 16)`
carries a 43.5 m freestanding Ash Clock tower (brick plinth and shaft, stone cornices, corner
pinnacles, four
emissive cream clock faces with hands, slate roof, finial, and one solid collision box) instead of
a fountain. The residential kerb kit adds one news box, one bike rack, one utility cabinet, two
wheelie bins, one notice board, and one post box per block, all at least 0.65 m off the walking
line and batched into the existing welded and per-instance-colour draws. Four terrace anchors
(`home_ash_row_west/east/north/south`) resolve by dominant axis around the clock so contracts
always reach four distinct homes, with `_kerb` variants. Six new contracts extend the catalog:
Rent Day, Thin Walls, Second Bell (Mara), Cold Wash, Paper Trail, and Clock Out (Nell), each with
at least two steps, one branching beat, start/beat/complete dialogue, and logical VO cues. The
`MissionDefinition.giver` field now credits the authored contact instead of always Rosa. The
phone and contract desk show twelve contracts and four contacts. The world suite grew from 792 to
878 checks, police from 253 to 254, and an `ash_clock` capture joined the media set.

**E6-2:** vehicle classes and bikes are built. `VehicleClass` registers the sedan ($600, Marrow
4-door), coupe ($3,200, Vesper GT), muscle car ($4,500, Rook V8), van ($2,400, Hauler), and
motorbike ($900, Wasp) with per-class top speed, power, brake, grip, steering, damage-taken, and
theft payout modifiers; the sedan keeps every legacy stat and save contract, and unknown classes
fall back to it. `VehicleBody` builds original procedural bodies and shared layouts (collision,
wheels, seats, ride height, door width, lamps, plate mounts, damage extents, lean limits) with a
rider and turning fork on the bike. The eight drivable street cars cover all five classes, the
48-car ambient fleet uses a deterministic 20-slot mix, the garage persists the owned class and
maps legacy `vehicle_id` saves, and the used-car lot sells all five classes in a five-row shop
panel with the sedan row first. The driving HUD names the class, entry/exit geometry follows each
body, and chop-shop payouts scale from $350 to $530. The new `vehicle_class_test` suite adds 374
checks.

**E6-3:** Kilnworks is built as the third named district. The east and south rail belt now
displays `KILNWORKS` on the HUD, map, and police panel. Its plaza at block `(25, 16)` replaces the
fountain with a 68 m brick stack — square plinth and stone cap, tapered shaft with three stone
bands, metal crown and ember throat, two shorter flues, and a brick boiler house with a slate roof
and three windows — with collision on the shaft and boiler house. The industrial street kit adds
705 oil drums, 470 pallet stacks, and 235 tyre stacks at least 0.65 m off the walking line. Blocks
`(24, 16)` and `(25, 17)` are forced to a warehouse and a workshop with new `industrial`
interiors: steel racking, a roller door, and a painted walk line in the warehouse; a bench,
pegboard, lockers, parts shelves, and drums in the workshop. Hollis the foreman (9 trust) and Wren
the rail clerk (7 trust) join the contact book at six contacts. Eight contracts — Night Shift, Hot
Lot, Stack Watch, and Last Load from Hollis, then Waybill, Paper Cut, Freight Line, and Closing
Book from Wren — extend the catalog to twenty, each with two approaches and start/beat/complete
dialogue. Anchors resolve the gate, north paving, kerb, both frontages and their kerbs, and the
nearest industrial loading bay on each compass side. The city now generates 3,280 buildings, 576
enterable frontages, and 11 upper floors. The world suite grew from 878 to 990 checks; police
stays at 254 and smoke at 551.

**City plan (E6-3 prerequisite):** the uniform grid is gone. Each axis now carries authored
block-centre and width tables plus per-road carriageway widths, tiling exactly from −830 to
+830 m; blocks run 34–47 m and roads 9.5–21.5 m while the 31 × 31 indexing and all pinned slice
anchors stay fixed. District membership moved from radius rings to a spatial table (153 downtown,
199 commercial, 374 residential, 235 industrial blocks). Building massing follows typology —
downtown towers, commercial perimeter courts, residential rowhouse terraces, industrial sheds and
yards. The prerequisite pass produced 3,281 buildings, 574 enterable frontages, and 11 upper floors
(7 mixed-use apartments above shops, 4 office workrooms). Street props totalled 199 poster columns,
772 news boxes, 573 bike racks, 573 cabinets, 748 wheelie bins, 374 notice boards, 374 post boxes,
and 53 sandwich boards. Traffic lane offsets scale with carriageway width, and the sidewalk graph
rebuilt to 3,844 nodes, 7,444 edges, and 3,600 crossings. The world suite grew to 878 checks and
smoke 551 at that point.

**E6-4:** story act 1 and the second radio station are built. `game/data/story/act1.json` defines
*The Clearing House* over the twenty-contract catalog: First Mile (Lowline, closes on Last Light),
The Rent Roll (Ash Row, closes on Clock Out), and The Closing Book (Kilnworks, closes on Closing
Book), with five beats per chapter (a chapter-open beat plus contract start/complete beats),
fifteen beats total, an epilogue, and sixteen distinct lowercase `story_*` VO cue hooks. No VO
recording ships; each beat presents as a silent subtitle, and a matching
`assets/audio/vo/<cue>.wav|ogg` plays through the director's shared `Voice` player (SFX bus) when
present. `StoryDirector` validates the act and fails closed on malformed content, opens each
chapter on the previous chapter's `completes_on` contract, listens to
`mission_started`/`mission_completed`, fires each beat once, queues narration behind the visible
HUD contract dialogue band (8.0 s hold, 0.6 s gap) so Rosa's or a contact's line is never
overwritten, posts narration beats to the feed and chapter-open/act-complete notifications under a
new `STORY` category (`#E8C56B` in the HUD, contract desk, and phone), and pays the $2,500 reward
once when Closing Book completes. The HUD gains an act/chapter strip
(`ACT 1 · THE CLEARING HOUSE · CH n/3`); the phone gains a fifth `STORY` tab (body widened to
500×660, tab font 9, separation 4) showing the act title, tagline, summary, reward state, chapter
cards with ACTIVE/COMPLETE/LOCKED status, beat count, closing contract, latest narrator thread, and
an epilogue card when complete. Saves add a `story` block (`act_id`, `active_chapter`,
`completed_chapters`, `fired_beats`, `epilogue_played`, `reward_paid`, `act_complete`), restored
between `begin_restore()` and `end_restore()` after the catalog and runner settle; older saves
without the block reconcile silently from the catalog without replaying narration, epilogue, or
reward. On the radio, KILN FM 101.9 ("Furnace shift") joins SODIUM FM with a 5.08 s ident and
three generated works-yard tracks (*Slag & Steam* 126 BPM E minor, *Gatehouse Static* 100 BPM D
minor, *Stack Light* 138 BPM A minor) using inharmonic clank percussion; `Radio` gains
`cycle_station`/`set_station`, `radio_next` on `Y`/D-pad Left cycles stations only in a car with
the stereo on, each station remembers its own track and resume position across cars, power stays
locked across cars, and the driving hint and pause control card list the station row. Radio
remains session-only. The radio suite grew 72→131 checks, the new `story_test` suite adds 249
checks to CI, and `story`, `radio`, and `radio_kiln` captures plus a refreshed `phone` capture
join the media set; smoke stays 551 and world 990. A manual pass remains for story pacing and
narration hold in play, phone `STORY` legibility at 1080p, five-tab focus order, KILN FM's mix
against SODIUM FM at speed, and whether station cycling while driving feels natural (RA1–RA14,
ST1–ST15, PH1–PH14 in [the test plan](../07-qa-release/test-plan.md)).

**E6-5:** Meridian is built as the fourth named district on the north-east belt, 23 corporate
blocks around the 168 m Meridian Spire on forced plaza `(20, 12)` at `(267.62, 0, -162)`. The
Spire replaces the fountain with three stepped glass tiers, horizontal floor bands, corner fins, a
lit entrance canopy, a neon crown, and a mast beacon, with one coarse collision box. The corporate
street kit adds 46 clipped planter boxes, 23 directory totems, and 69 steel bollards in 23
clusters, all at least 0.65 m off the walking line. Blocks `(19, 12)`, `(21, 12)`, and `(20, 13)`
are forced to the exchange reception, open trading floor, and transit concourse, each forced
enterable with an authored layout; the concourse adds an information desk and a `concierge` work
service. The Spire plaza anchors and the three room/kerb anchor pairs resolve from the generated
city. Sable the broker (6 trust) and Ivo the concierge (8 trust) join at eight contacts, and ten
contracts — Opening Bell, Margin Call, Quiet Tape, Short Position, and Closing Bell from Sable,
then Spare Key, Service Lift, After Hours, Lost Property, and Last Guest from Ivo — extend the
catalog to thirty, each with a desk/kerb branch, six dialogue lines with lowercase VO cues, and a
safehouse close. The city now generates 3,289 buildings, 577 enterable frontages, and 12 upper
floors. The world suite grew from 990 to 1,109 checks, police from 254 to 256, story stays 249,
and smoke 551. A `meridian` capture joins the media set and the `phone` capture is refreshed for
thirty contracts and eight contacts.

**E6-6:** Story act 2 *The Collateral* adds `game/data/story/act2.json` over Meridian's ten
contracts: The Opening Position (closes on Quiet Tape), The Short Side (closes on After Hours),
and The Last Guest (closes on Last Guest), with sixteen narrator beats, an epilogue, seventeen
lowercase VO cue hooks, and a $4,000 one-time reward. `StoryDirector` loads both acts in order,
flattens chapters with per-act ownership, closes and pays the outgoing act before opening the next
act's chapter, emits `story_completed` only after the final act, and saves per-act
`reward_paid`/`epilogue_played` flags in a `story` block that also carries `act_index`,
`story_complete`, and `acts`. A legacy save with act 1 complete reconciles into act 2 chapter one
with no narration replay or second payout. The phone `STORY` tab shows one card per act (active,
complete, or locked) with each act's chapters. The pursuit pass adds `PoliceCruiser.try_pit()` and
a director PIT tick: wanted-tier cruisers behind the suspect car with a 2 m/s speed advantage and
a rear-quarter offset within 2–9 m yaw the suspect car with crash feedback on a 6 s cooldown. A
wanted suspect on foot, unarmed, nearly stationary, and within 2.6 m of an active officer for
1.5 s is arrested; the director clears heat, computes a fine of 15% of cash on hand capped at
$750, emits `player_arrested`, and counts the arrest. `ArrestPenalty` returns the player to the
safehouse sidewalk with health and inventory intact, shows a BUSTED overlay with its own release
line, charges the fine once, toasts it, and autosaves; the mission runner and the courier, theft,
and shakedown jobs fail or cancel on arrest. Saves gain a `police` block (five-district heat,
district, crimes, arrests, PITs); loading clears any live chase, restores heat, and reopens the
response, while older saves load calm. Police grows from 256 to 313 checks, story from 249 to 347,
and the media set gains an `arrest` capture beside a refreshed `story` capture showing the act 1
epilogue handing off to act 2.

| ID | Story | Priority | Est. | Milestone |
| --- | --- | --- | --- | --- |
| E5-1 | Art-pass Lowline district with kits (street kit landed) | P0 | XL | 0.5 |
| E5-2 | Six authored missions | P0 | XL | 0.5 ✅ |
| E5-3 | Two contacts + relationship state | P0 | L | 0.5 ✅ |
| E5-4 | Safehouse, garage, three shops | P0 | L | 0.5 ✅ |
| E5-5 | Character base mesh + NPC variants | P0 | XL | 0.5 ✅ |
| E5-6 | Full HUD/UI art pass + phone | P0 | L | 0.5 ✅ |
| E5-7 | Rain weather + wet materials | P1 | L | 0.5 ✅ |
| E5-8 | Public demo build | P0 | M | 0.5 ✅ |

## Epic E6 — Content build (0.6–0.9)

| ID | Story | Priority | Est. | Milestone |
| --- | --- | --- | --- | --- |
| E6-1 | Second district + 6 missions (Ash Row, Ash Clock, Mara/Nell) | P0 | XL | 0.6 ✅ |
| E6-2 | Vehicle classes + bikes | P1 | XL | 0.6 ✅ |
| E6-3 | Third district + 8 missions (Kilnworks, Hollis/Wren) | P0 | XL | 0.6 ✅ |
| E6-4 | Story act 1 + radio stations | P0 | XL | 0.7 ✅ |
| E6-5 | Fourth district + 10 missions (Meridian, Sable/Ivo) | P0 | XL | 0.8 ✅ |
| E6-6 | Story act 2 + pursuit | P0 | XL | 0.8 ✅ |
| E6-7 | Boats and waterfront | P1 | XL | 0.8 |
| E6-8 | Story act 3, endings | P0 | XL | 0.9 |
| E6-9 | Collectibles, activities, 20+ missions | P1 | XL | 0.9 |

## Epic E7 — Polish and release (1.0)

| ID | Story | Priority | Est. | Milestone |
| --- | --- | --- | --- | --- |
| E7-1 | Performance pass + streaming stability | P0 | XL | 1.0 |
| E7-2 | Accessibility: remap, subtitles, colour-blind | P0 | L | 1.0 |
| E7-3 | Localisation string pass | P1 | L | 1.0 |
| E7-4 | Full QA + bug zero | P0 | XL | 1.0 |
| E7-5 | Store pages, trailer, press kit, credits | P0 | L | 1.0 |
| E7-6 | Windows/macOS/Linux builds | P0 | M | 1.0 |
| E7-7 | Release candidate + soak test | P0 | M | 1.0 |

## Idea parking lot (P3)

- Replay-guided-start entry in the pause menu if outside playtests ask for it; completion lives
  in `user://guided_start.json`, so deleting the profile file re-arms the coach today.
- Hide the permanent controls hint after first input using outside-playtest notes (raised from
  `ui-ux.md` open question 1; the guided start teaches verbs but the legend stays for now).
- Recorded VO for guided-start lines (silent device-glyph text ships today).
- Optional timed expiry for HUD prompt claims if playtests show a contextual prompt lingering;
  the manager currently relies on owners clearing their own claims.
- Title music and credits sequence (title screen ships without new audio or art assets).
- Save-slot picker on the title screen if playtests want to choose a slot before Continue.
- Photo mode with depth of field and filters.
- Taxi passenger mode (sit in the back, skip driving).
- Dynamic gang territory changes.
- Fishing minigame at the docks.
- Retro arcade cabinet in a safehouse playing a mini-game.
- New Game+ with increased heat and payouts.
- Mod support via data packs.

These are not scheduled and must not be started without an ADR and a milestone change.
