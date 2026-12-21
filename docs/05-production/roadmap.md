# Roadmap

**Status:** Active
**Last updated:** 2026-12-21
**Planning assumption:** one developer working 10–15 hours/week with AI assistance. Calendar
estimates are ranges, not promises. Content scope may shrink; quality gates may not.

## Phase overview

```mermaid
timeline
    title Sodium — production phases
    Phase 0 : Foundation : repo, docs, toolchain, CI
    Phase 1 : Vertical slice 0.1 : greybox city, drive, mission, save
    Phase 2 : Core sandbox 0.2–0.4 : streaming, combat, police, shops, audio
    Phase 3 : Production district 0.5 : art pass, 6 missions, characters
    Phase 4 : Content build 0.6–0.9 : 5 districts, 30 missions, story, radio
    Phase 5 : Polish and release 1.0 : performance, accessibility, certification
```

| Phase | Version | Duration (part-time) | Exit criterion |
| --- | --- | --- | --- |
| 0 — Foundation | — | 1 week | Repo, docs, engine, CI, first push |
| 1 — Vertical slice | 0.1 | 1–2 weeks | Walk → drive → mission → save, 60 FPS |
| 2 — Core sandbox | 0.2–0.4 | 6–10 weeks | Combat, police, shops, streaming prototype, audio, 3 mission types |
| 3 — Production district | 0.5 | 8–12 weeks | One art-passed district, 6 authored missions, 2 contacts |
| 4 — Content build | 0.6–0.9 | 4–8 months | 5 districts, 30 missions, story campaign, radio |
| 5 — Polish & release | 1.0 | 2–3 months | 60 FPS, accessibility pass, QA, store build |

**Total to 1.0:** realistically **9–15 months** part-time. A smaller "1.0" (one district, 8
missions, 4–6 hours) is a valid de-scope and is the recommended fallback.

## Phase 0 — Foundation ✅

**Goal:** a place to build that will not collapse under its own history.

- [x] Git repository, MIT/CC BY split licensing
- [x] Production bible: vision, GDD, TDD, art, audio, QA
- [x] Godot 4.7.2 installed and project scaffolded
- [x] Shared repository, issue/PR templates, CI (now GitHub Actions)
- [x] First commit and push

**Exit:** a new contributor can clone, read the docs, and run the project.

## Phase 1 — Vertical slice (0.1) — released as preview

**Goal:** prove the spine of the game: a city you can walk and drive through, a mission you can
complete, and progress you can save.

**In scope**

- Greybox 5×5-block city with dusk lighting and neon accents
- Third-person movement, sprint, jump, camera
- Arcade vehicle with enter/exit
- Ambient traffic and pedestrians
- One delivery mission with reward
- HUD and save/load
- CI validation

**Out of scope:** combat, police, shops, interiors, audio, minimap, story, production art.

**Exit criteria** (see [milestone doc](milestone-0.1-vertical-slice.md)):

1. A new player can complete the mission without external help.
2. Save → quit → load restores position, cash, and mission state.
3. 60 FPS at 1080p on the development machine.
4. No crash in a 30-minute session.
5. Changelog and docs updated; tagged `v0.1.0`.

## Phase 2 — Core sandbox (0.2–0.4)

**Goal:** the game becomes a sandbox, not a demo. One district can be played for an hour without
running out of things to do.

### 0.2 — Systems foundations (2–3 weeks)

- ✅ Audio buses, persistent volume/mute settings, pause mixer
- ✅ Footsteps, engine loop, UI sounds (ambience pending)
- ✅ Pause menu with save slots/load/quit, audio and camera settings, mouse sensitivity, invert Y, FOV
- ✅ Data-driven mission definitions, schema validation, and objective runner (E2-4)
- ✅ Mission checkpoints, death/timeout/vehicle failure, and `R` retry (E2-5)
- ✅ Save v2: three slots, metadata/thumbnails, atomic writes, v1 migration, autosave, safehouse trigger
- ✅ North-up minimap and full map screen with pan, zoom, and one shared icon set (E2-7)
- ✅ Traffic lane graph with turns, intersection reservations, fixed-time signals, debug drawing,
  and a 10-minute unattended soak (E2-8)
- ✅ Pedestrian sidewalk graph and graph-navigating walkers, crosswalk routing, car collision,
  avoidance, and the extended AI debug overlay (E2-9)
- ✅ Controller parity for movement, camera, driving, interaction, pause, and map, with deadzones,
  Xbox/PlayStation glyphs, and device-following prompts (E2-10)
- ✅ Streaming prototype: four 128 m static cells with worker-thread planning, 120/160 m
  load/unload hysteresis, a 4 ms p95 frame budget, and persistent cars, pedestrians, and markers
  (E2-11)
- ✅ District-scale city: 31 × 31 blocks (~1.66 km), 196 streamed cells, downtown/commercial/
  residential/industrial palettes, parks and plazas, tiered buildings with window grids and
  storefronts, batched signals, 48 traffic cars, and a streamed 160-walker crowd with a
  48-active LOD target (E2-12)

### 0.3 — Combat and consequences (2–3 weeks)

- ✅ Melee: punch, block, grab, throw
- ✅ World reactions: visible hand animation, carjackable traffic with an ejected driver, and
  every pedestrian as a melee target
- ✅ Firearms: pistol aim, fire, reload, hit reactions, and the body/headshot damage model
- ✅ Cover queries and simple cover AI, with a visible safehouse drill
- ✅ Health, death, respawn, and a 10% capped cash medical bill
- ✅ Police heat model, foot patrols, foot pursuit, baton/pistol response, wanted-level pursuit
  cruisers, a lockdown roadblock, and a district HUD readout

### 0.4 — Economy and city life (2–4 weeks)

- ✅ Walk-up ammo shop, garage repair bay, used-car lot, safehouse rest, session vehicle condition,
  and owned-car purchase/persistence
- ✅ Repeatable delivery, car-theft, and intimidation jobs
- ✅ Ambient events: street race, mugging, breakdown
- ✅ Radio framework and one station (original/CC0 music)
- ✅ Progressive vehicle damage: power/top-speed/brake loss, smoke, stall/restart, saved panel damage,
  and $150 owned-car wreck recovery

**Exit criteria:** one district, 45–60 minutes of self-directed play, 60 FPS, save/load of owned
vehicles and world state. Playtest with 5 people outside the project.

## Phase 3 — Production district (0.5)

**Goal:** prove the visual and narrative quality bar.

- Art-pass one district (Lowline) with kits, signage, props, and interiors (street kit, wider
  prop kit, club and hotel interiors, and landmark sign landed)
- ✅ Six authored missions with dialogue, VO placeholders, and branching approaches (six-contract
  catalog, sequential unlocks, phone start, save progression, dialogue, VO cue hooks, and
  foot/car and counter/kerb branches done; recorded VO remains)
- ✅ Two contacts with relationship state (Rosa and Kade, saved trust tiers, contract-desk
  contacts tab done)
- One safehouse, one garage, three shops (safehouse, garage, shops, panels, and map icons done)
- ✅ Full HUD art pass, map polish, and phone art (shared chamfered panels, segmented bars, and vector glyphs)
- Dynamic weather (rain) and reflections
- ✅ Character base mesh and 8–10 NPC variants (Tevy walker base, five pedestrian silhouettes, eight jacket tints, three officer liveries, per-actor height variation)
- Performance pass and memory budget validation
- ✅ Three-platform demo export pipeline (unsigned archives, checksums, CI artifact)

**Exit:** a 30-minute vertical slice of the *final* game that can be shown publicly. This is the
first good trailer moment.

## Phase 4 — Content build (0.6–0.9)

**Goal:** enough city and story to be a game.

| Build | Content |
| --- | --- |
| 0.6 | Second and third districts (Ash Row, Kilnworks), 14 more missions, 4 contacts, vehicle classes |
| 0.7 | Story act 1 complete, radio stations 1–2 |
| 0.8 | Fourth district, 10 missions, story act 2, police tactical response, boats |
| 0.9 | Story act 3, endings, 20+ missions, full radio, collectibles, activities |

**Exit:** campaign playable start to finish (8–12 hours), all districts art-passed, no placeholder
gameplay. Content lock.

## Phase 5 — Polish and release (1.0)

- Performance: 60 FPS minimum-spec, 30 FPS floor, streaming stable
- Accessibility: remapping, subtitles, colour-blind modes, motion options
- Localisation: English first; string table ready for more
- QA: full pass, bug triage to zero blockers
- Store pages, trailer, press kit, credits, EULA/privacy
- Platform builds: Windows, macOS, Linux
- Release candidate and post-launch patch plan

**Exit:** 1.0 tagged, store builds approved, 30-minute soak test clean, no open blocker bugs.

## De-scope ladder

If time runs short, cut in this order — never quality:

1. Fourth district → three districts.
2. Boats and helicopters.
3. 20 missions → 12 missions.
4. Radio stations 4 → 2.
5. Console/web ports.
6. Full voice acting → text with barks.

**Never cut:** save reliability, 60 FPS target, accessibility basics, mission quality, licensing
compliance.

## Cadence

- **Weekly:** one playable build, one changelog entry, one risk review.
- **Per milestone:** demo capture, retrospective note, roadmap update.
- **Per release:** tag, GitHub Release, release checklist.

## Current focus

**Phase 4 — Content build (0.6 in progress).** Phase 3 shipped the Lowline vertical slice: six
authored contracts with dialogue, VO cue hooks, and branching approaches; two contacts with saved
trust; the Lowline street and wider prop kits; club and hotel interiors; the lit landmark tower;
and the unsigned demo pipeline. **E6-1 is complete** on 0.6.0-dev: Ash Row holds the west and north
residential terraces, with the 43.5 m Ash Clock tower replacing its plaza fountain, a residential
kerb kit (wheelie bins, notice boards, post boxes, plus news boxes, bike racks, and utility
cabinets), six new contracts from Mara and Nell (`Rent Day` through `Clock Out`), a `giver` field
that credits the right contact on completion, four contacts in the phone, and a twelve-contract
catalog. **E6-2 is complete** on 0.6.0-dev: five
drivable vehicle classes (sedan, coupe, muscle, van, and motorbike) with original procedural
bodies, class-aware handling and damage scales, a turning bike fork and rider, multi-class parked
and ambient traffic mixes, a five-row used-car lot and class-persisting garage, class-named
driving HUD, class door geometry, scaled chop-shop payouts, and the 374-check `vehicle_class_test`
suite. The uniform grid has been replaced by an authored street survey: per-axis block and road
tables (34–47 m blocks, 9.5–21.5 m roads), a spatial district table, typology massing (towers,
perimeter courts, rowhouse terraces, sheds), width-aware traffic lanes, and all pinned slice
anchors intact. **E6-3 is complete** on 0.6.0-dev: Kilnworks is the third named district on the
east and south rail belt, with a 68 m brick stack on block `(25, 16)`, 235 industrial blocks
dressed with sawtooth roofs, silos, loading canopies, and 705 oil drums / 470 pallet stacks / 235
tyre stacks, plus forced warehouse and workshop frontages with their own interiors. Hollis the
foreman and Wren the rail clerk join the contact book at 9 and 7 trust, and eight contracts
(`Night Shift` through `Closing Book`) extend the catalog to twenty. The city now generates 3,280
buildings, 576 enterable frontages, and 11 upper floors. The world suite holds 990 checks and
police 254. **E6-4 is complete** on 0.6.0-dev: story act 1 *The Clearing House* layers three
chapters, fifteen narrator beats, an epilogue, sixteen VO cue hooks with silent-subtitle fallback,
a $2,500 one-time reward, a HUD act strip, and a phone `STORY` tab over the twenty-contract
catalog, saved in a `story` block with silent legacy reconciliation; the car radio adds KILN FM
101.9 ("Furnace shift") beside SODIUM FM 88.4, with `Y`/D-pad Left station cycling and per-station
resume. The radio suite grew from 72 to 131 checks, a new 249-check `story_test` suite joined CI,
and the media set gains `story`, `radio`, and `radio_kiln` captures plus a refreshed `phone`
capture. **E6-5 is complete** on 0.8.0-dev: Meridian is the fourth named district on the
north-east belt, 23 corporate blocks around the 168 m Meridian Spire on block `(20, 12)`. The
forced plaza replaces its fountain with a three-tier glass tower with fins, a neon crown, and a
mast beacon; the exchange reception, open trading floor, and transit concourse are forced
enterable with desk/kerb anchors. Sable the broker (6 trust) and Ivo the concierge (8 trust) join
at eight contacts, and ten contracts (`Opening Bell` through `Last Guest`) extend the catalog to
thirty. The city now generates 3,289 buildings, 577 enterable frontages, and 12 upper floors;
world holds 1,109 checks, police 256, story 249, and smoke 551. **E6-6 is complete** on
0.8.0-dev: story act 2 *The Collateral* adds three Meridian chapters, sixteen narrated beats, an
epilogue, seventeen VO cue hooks with silent-subtitle fallback, and a $4,000 one-time reward;
`StoryDirector` plays act 1 then act 2 in order, closes and pays the outgoing act before opening
the next, and saves per-act state while legacy saves reconcile silently. The pursuit pass adds
rear-quarter PIT manoeuvres on a 6 s cruiser cooldown, compliance arrests that clear heat, charge
a 15% (capped $750) fine, return the player to the safehouse, fail the active contract or side
job, and flash a BUSTED overlay, and a `police` save block that reloads per-district heat and
reopens the response; the police suite grows to 313 checks, story to 347, and the media set gains
an `arrest` capture beside a refreshed `story` capture. **Presentation steps 1, 2, and 3 are
complete** on 0.6.0-dev: `game/scenes/title.tscn` is the project entry scene with New Game,
newest-save Continue, shared live Settings, and Quit over an original procedural skyline; the
audio and camera cards are extracted into `SettingsPanel` for both the title and the pause menu;
Continue restores the newest readable save across the autosave and manual slots after the game
scene is wired while a startup-load guard suppresses autosave during construction; a new 82-check
`title_test` suite joins CI and the media set gains a `title` capture beside a refreshed `pause`
capture. Step 2 adds a non-blocking, one-time guided start for title New Game (`GuidedStart` on
its own layer under the HUD) that teaches Move, Look, Sprint, the First Job pickup, and taking a
car from real player and mission state, follows the active device, skips with
Backspace/B/Circle, and stores completion in `user://guided_start.json` outside the save slots so
Continue, tools, and later sessions stay quiet; a new 76-check `guided_start_test` suite joins CI
and the media set gains a `guided_start` capture. Step 3 extracts HUD prompt and objective
arbitration into `PromptManager`, adds context, activity, and critical tiers, keeps the existing
registration-order tie rule and freed-source cleanup, and raises mission failure and retry above
nearby shops and active side jobs; a new 85-check `prompt_manager_test` suite joins CI. Step 4
splits the 1,491-line HUD into ten focused widgets (status, clock, objective, interaction,
vitals, vehicle, combat, feed, damage, and death) under the same `HUD` facade, keeps every public
field and method, and moves the prompt and objective managers onto their widgets without changing
layout or timing; a new 181-check `hud_test` suite joins CI. Step 5 adds an `AccessibilitySettings`
autoload and a shared Settings card for subtitle size (100/125/150%) and solid subtitles,
colour-blind heat and health cues, and reduced motion (no impact shake, body lean, or driving
slip roll; softened damage flash), all synced live and persisted outside saves; a new 58-check
`accessibility_test` suite joins CI. A ten-step
presentation and onboarding pass sequences the next work in order; boats and waterfront
(**E6-7**) remain parked while that pass runs.
Recorded mission and story VO, signing/notarisation, platform launch checks, and the public release remain.
