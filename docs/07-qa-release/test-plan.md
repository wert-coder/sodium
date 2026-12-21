# Test Plan

**Status:** Active
**Version:** 0.6-dev
**Last updated:** 2026-12-21

## Test levels

| Level | What | When | Who |
| --- | --- | --- | --- |
| L0 — Parse/import | Project imports, scripts parse, resources resolve | Every push (CI) | Automated |
| L1 — Smoke | Launch, move, drive, mission, save | Every PR | Author |
| L2 — Acceptance | Milestone criteria | Milestone end | Author + playtesters |
| L3 — Regression | Previously fixed bugs stay fixed | Before release | Author |
| L4 — Soak | 30-minute continuous session | Milestone end / RC | Author |
| L5 — Platform | Clean-machine launch, export | Release | Author |

## L0 — Automated (CI)

GitHub Actions runs the `CI` workflow on every push to `main`, every pull request, and every
`v*` tag:

1. Caches or downloads Godot 4.7.2 headless for Linux.
2. Imports `game/` with `--editor --quit`.
3. Runs `res://tests/smoke_test.tscn` headlessly (551 checks); the test quits non-zero on any
   failed check.
4. Runs `res://tests/title_test.tscn` headlessly; 82 acceptance checks cover the
   project entry scene, the disabled Continue state and its reason, newest-save
   selection across the autosave and manual slots (ties and corrupt-slot fallback),
   New Game leaving saves intact, a real Continue restore with the mission-start
   autosave guarded during game-scene construction, the shared Settings panel
   applying audio/camera live and resetting, the focus-trapped modal closing with
   focus returned, the quit signal, and device-following hints.
5. Runs `res://tests/guided_start_test.tscn` headlessly; 76 acceptance checks cover the
   explicit New Game handoff, direct-load and Continue suppression, first-run profile storage
   outside the save slots, each coach step advancing from real player and mission state,
   device-following text, skip input, non-blocking presentation with no input capture or pause,
   and a completed profile staying quiet.
6. Runs `res://tests/prompt_manager_test.tscn` headlessly; 85 acceptance checks cover the
   context/activity/critical tiers, registration-order ties, per-source clearing, freed-source
   pruning, HUD glyph re-rendering, street furniture yielding to a shop, and a real game scene
   where mission failure and retry outrank an ammo counter and active courier run, a failed-save
   load restores the critical pair, and retry restores both lower-tier channels.
7. Runs `res://tests/hud_test.tscn` headlessly; 181 acceptance checks cover the HUD composition
   facade and its ten widgets: composition under `Root`, public field aliases, manager ownership
   on the objective and interaction widgets, legacy hooks, status/clock/weather/view rendering,
   vitals ramp, driving hint, vehicle condition strip and crash flash, radio readout and power,
   weapon/ammo reticle/hitmarker/target, prompt and objective device glyphs, toast width and
   category colours, dialogue band, and death/busted fade.
8. Runs `res://tests/accessibility_test.tscn` headlessly; 58 acceptance checks cover
   persisted defaults, clamping and save round-trip, shared settings controls and reset,
   pause aliases, subtitle scale and band growth, solid subtitles, colour-blind heat and
   health ramps, softened damage flash, and reduced-motion shake suppression.
9. Runs `res://tests/melee_test.tscn` headlessly; 143 acceptance checks cover the full E3-1 and
   E3-1a contract.
10. Runs `res://tests/firearm_test.tscn` headlessly; 195 acceptance checks cover E3-2, including the
   first-person viewmodel, faster fire interval, positional impacts, and hitmarker.
11. Runs `res://tests/death_test.tscn` headlessly; 76 acceptance checks cover E3-3.
12. Runs `res://tests/cover_test.tscn` headlessly; 48 acceptance checks cover E3-4.
13. Runs `res://tests/world_test.tscn` headlessly; 1,109 acceptance checks cover the live clock,
   weather, layered city ambience and scheduled street events, wet-road grip and puddles,
   time-and-weather crowd/traffic schedules, the shared
   idle/walk/run/aim/hit/death animation state on the player, crowd, and police, player toe-based
   foot IK and slope tilt plus crowd/police curb lift, directional hit reactions and authored
   falls, the five-speed drivetrain and torque curve, longitudinal weight transfer, raycast
   suspension compression, tyre slip and grip-limited cornering, wet and dry stopping distance,
   reverse engagement, reverse steering, and cap, handbrake oversteer, high-speed understeer, the
   live driven-sedan suspension rig, the driving HUD hint swap, directional panel damage (zone
   classification, damage curve, per-zone accumulation, dent patches, headlight dimming, impact
   signal, and garage repair), skid marks and smoke, drive FOV/arm/shake, HUD body condition
   and crash panel pulse, vehicle enter/exit door glides
   with exit clearance, the doorway threshold camera tuck,
   NPC secondary idles (deterministic look/talk/phone/smoke/lean/sit selection, street-bench and
   rain-shelter lookups, seated offset and blend, foreground hand props, and shelter routing),
   view-mode, crouch, running pace, bleeding/bandage, save round-trip, street-furniture
   interaction (including planned broken and flickering streetlights that stay dark), job/
   notification log and the contacts tab, the thirty-contract catalog with sequential unlock,
   phone contract start, arrival and heat steps, dialogue beats and voice cues, the Ash Row clock
   tower and its four terrace anchors, the Kilnworks stack, industrial props, and dock anchors,
   the Meridian Spire, exchange, trading floor, and concourse anchors, Meridian planters,
   directory totems, and bollard clusters, residential wheelie bins/notice boards/post boxes,
   industrial oil drums/pallet stacks/tyre stacks,
   save/load progression, enterable ground-floor rooms (open doorway, room volume,
   batched dressing,
   practical lighting, solid furniture, walkable floor, distinct shop/office/lobby floor plans,
   and the 0.90 m shop / 0.55 m office entry recess), street commerce (planned café tables,
   paired chairs, umbrellas, and hash-placed vendor carts with a $3 street-snack counter),
   living street activity (posted cart vendors with a fixed stance and facing, planned
   window-shopping and staff-break errands, and lazily built carried props),
   stairs and upper floors (climb, standing, carved volume, practical light, more than
   one frontage, and apartment/office dressing that matches the ground-floor use), the scale and
   texel-density contract (player and pedestrian envelopes, doorway and room dimensions,
   lane/curb/sidewalk heights, sedan GLB bounds, and shared material tile sizes), and the terrain
   and building contracts (R1-8, R1-9, R2-11–R2-15, R3-2–R3-7, R4-4, R4-5, R4-10, R4-12,
   R4-13, R4-14, R7-7, R9-2, R9-3).
14. Runs `res://tests/police_test.tscn` headlessly; 313 acceptance checks cover E3-5 through E3-7,
   E6-5, and E6-6, including the three officer liveries, duty kit, aim wind-up, accuracy model,
   pursuit cruisers, rear-quarter PIT manoeuvres, compliance arrests and the BUSTED overlay,
   wanted-state save/load, siren lifecycle, roadblock, and the Ash Row, Kilnworks, and Meridian
   district readouts and five-district heat tables.
15. Runs `res://tests/ambient_test.tscn` headlessly; 54 acceptance checks cover E4-6, including
    deterministic scheduling, road and sidewalk placement, scripted race and breakdown motion, the
    mugging interrupt and reward, single-event gating, and actor cleanup.
16. Runs `res://tests/radio_test.tscn` headlessly; 131 acceptance checks cover E4-7 and E6-4,
    including the two-station registry (SODIUM FM 88.4 and KILN FM 101.9), generated idents and
    six tracks, the Radio bus and send, car enter/exit and cross-car resume, power persistence,
    station cycling and per-station memory, track/ident sequencing and wrap, the HUD readout,
    driving-hint and pause-menu station rows, tree pause, the pause-menu slider, session-only save
    state, active/inert controls outside a car, and death cleanup.
17. Runs `res://tests/story_test.tscn` headlessly; 347 acceptance checks cover E6-4 story act 1
    and E6-6 story act 2, including two-act schema validation and malformed-content rejection,
    chapter and beat sequencing across all thirty contracts, narration queueing behind the HUD
    contract dialogue band, VO cue hooks with silent-subtitle fallback, the HUD story strip,
    story-category notifications, the phone `STORY` tab with one card per act, the one-time $2,500
    and $4,000 rewards and epilogues, act-to-act handoff ordering, duplicate-completion
    idempotency, save/load round-trip across both acts, and legacy-save reconciliation from the
    catalog.
18. Runs `res://tests/damage_test.tscn` headlessly; 196 acceptance checks cover E4-8 and E4-9,
    including the wear curves and floors, steering pull, live smoke, stall/cooldown/restart, HUD
    engine states, generated stall/restart audio, directional repair, car-to-car closing-speed
    and impulse maths, a live two-car shunt, the traffic subclass response, driverless crash
    recovery, wreck recovery, and save round-trips.
19. Runs `res://tests/economy_test.tscn` headlessly; 684 acceptance checks cover E4-1 through
    E4-5, the E5-4 shop panel, and E5-3 relationship state: ammo sales, reserve caps, multi-box
    quantities, repair quotes, a
    real drive through the service driveway into the garage, car/wall crash condition, used-car
    purchase and owned-vehicle persistence, courier runs and payout/persistence, theft spawns,
    alarm heat, lock-up hand-over and persistence, shakedown pressure/payout/persistence,
    contact trust from real job signals and save/load, safehouse rest, prompt precedence, and ammo
    persistence.
20. Runs `res://tests/streaming_test.tscn`; the 60-second sweep quits non-zero on any failed check.
21. Runs `res://tests/vehicle_class_test.tscn` headlessly; 374 acceptance checks cover E6-2, the
    five vehicle classes, procedural bodies and rigs, garage/class persistence, the five-row
    car-lot panel, class-named HUD, traffic/drivable class mixes, door geometry, and theft payout
    scaling.
22. Runs `res://tests/traffic_soak.tscn`; ambient traffic and the 24+ walker crowd must keep moving.
23. Fails the job if any process exits non-zero.
24. Uploads the import and test logs as the `test-logs` workflow artifact.

The separate `Demo build` workflow runs on a manual dispatch or a `v*` tag, exports the three
desktop presets, and uploads the archives; see [demo-build.md](../05-production/demo-build.md).

This catches syntax errors, missing resources, broken scene references, import failures, and
regressions in the mission/economy/save/vehicle spine. It does **not** replace visual and feel
testing; manual testing is still mandatory.

## L1 — Smoke checklist (every PR)

Run from the editor with F5.

- [ ] Title scene loads within 5 seconds over the skyline with no red errors in Output.
- [ ] With no saves, Continue is disabled and the note reads "No saved game yet — start a new
      one."; with a save present, Continue is enabled and recaps the newest slot, mission, and
      cash. New Game enters the city without deleting saves; Continue restores the recap's
      save.
- [ ] Title Settings opens the same audio/camera/accessibility panel as pause, applies live,
      resets, and closes with Back/Esc/B returning focus to Settings; hints follow
      keyboard/controller.
- [ ] Subtitle size (100/125/150%) and Solid subtitles change the mission dialogue band live and
      survive a restart; the band grows upward and never covers the interact prompt.
- [ ] Colour-blind cues switch the district heat and health ramps while state names and numbers
      stay readable; Reduce motion removes impact shake and softens damage flashes without
      changing aiming recoil, FOV, or damage.
- [ ] On a profile that has not seen it, New Game opens the guided start card at Move; moving 4 m,
      turning the camera, sprinting, completing the First Job pickup, and entering a car each
      advance it, and Backspace/B/Circle skips it. Continue and a second New Game after completion
      do not show it, and the game never pauses or steals movement input.
- [ ] Player spawns on the road, visible, facing the city.
- [ ] WASD moves camera-relative; Shift runs at full speed without a resource gate, crouch (`C`) changes height and speed, and jump works.
- [ ] `V` toggles first/third person; drawing the pistol with no explicit choice enters first person,
      and an explicit third-person choice survives drawing and holstering.
- [ ] The top-centre clock advances, the phase label changes, and weather fronts bring rain, fog,
      wet streets, rain audio, and occasional lightning/thunder.
- [ ] City ambience layers day and night traffic beds under the street, distant sirens, horns, dogs,
      and construction clanks arrive from off-screen, and the pause menu exposes an Ambience slider.
- [ ] Rain leaves bright puddles in the gutters and wheel ruts; they disappear in clear weather.
- [ ] Driving in rain feels heavier: acceleration and top speed drop, the wheel answers later, and
      braking needs noticeably more room than the same manoeuvre on a dry road.
- [ ] At 08:00 the crowd walks briskly and traffic moves faster; after 22:00 walkers linger and
      traffic slows; in heavy rain most loitering stops and the distant crowd thins out while the
      foreground stays populated.
- [ ] Sprinting leans the body into the run and speeds the walk cycle; releasing settles back to a
      walk then idle. A guard raises the hands, a hit rocks the torso back, and a downed body stays
      collapsed until it revives.
- [ ] A heavy hit records a wound and starts bleeding; `H` consumes a bandage, stops the bleeding,
      and the HUD condition strip reports BLEEDING, LIMPING, EXHAUSTED, and CROUCHED correctly.
- [ ] `J` opens the contract desk; the mission and three side jobs are categorised, the active one is
      marked tracked, `Show on map` centres its marker, and the log records categorised notifications.
- [ ] A bench shows `E — Sit on bench`; sitting lowers the body onto the seat, the vitals read
      `SEATED`, bleeding must be stopped first, health recovers at 3/s, and `E` stands the player
      back on the pavement.
- [ ] A streetlight shows `E — Toggle streetlight`; toggling kills both the bulb and its light
      pool, and toggling again restores them. Bins and hydrants show search/inspect prompts with
      short flavour lines and no economy change.
- [ ] Mouse look works; `Esc` opens the pause menu and releases the mouse.
- [ ] Pause menu sliders change volume live; mute silences the game; `Esc` resumes.
- [ ] Minimap shows roads, the yellow objective, drivable cars, police cruisers, the safehouse, and a rotating player arrow.
- [ ] `M` opens the full map and pauses; drag pans, wheel zooms, `M`/`Esc` close and resume.
- [ ] Camera does not clip through buildings when backed into a wall.
- [ ] A car can be entered with `F` and exited with `F`; no duplicate player or stuck state.
- [ ] A car starts SODIUM FM 88.4; the HUD track readout appears above the body strip, `T`/D-pad
      Right toggles `RADIO OFF`, `Y`/D-pad Left switches to KILN FM 101.9, and exiting stops the
      stereo while re-entering resumes the station and song.
- [ ] The lower-left HUD shows `ACT 1 · THE CLEARING HOUSE · CH 1/3`; after First Job's opening
      line fades the narrator's chapter line queues into the same band instead of overwriting Rosa,
      and the phone's `STORY` tab lists the act, chapters, beats, and $2,500 reward.
- [ ] Driving accelerates, brakes, reverses, and steers; car does not fall through ground.
- [ ] The bottom hint line switches to throttle/steer/handbrake/exit while driving; reverse with
      left lock swings the nose right, not left.
- [ ] Traffic and pedestrians are visible and moving; cars turn at intersections; walkers stay on
      sidewalks and cross at zebra crossings.
- [ ] Standing in a traffic lane gets the player hit and knocked back, not pre-braked for.
- [ ] Yellow pickup marker is visible; `E` within 3 m collects it.
- [ ] Objective and distance update; delivery marker appears.
- [ ] Delivery adds $500 exactly once; objective becomes complete.
- [ ] Punch the training dummy east of spawn with `LMB`; the attacking arm visibly pulls back,
      extends into the hit, and returns to guard; the HUD shows its name and health.
- [ ] Watch the player and a pedestrian from the side while walking; the imported cycle plants the
      feet and swings the opposite arm through a full stride instead of gliding in an idle pose.
- [ ] Raise heat to `WANTED` and watch an officer aim; both hands meet on the pistol at chest
      height, the barrel points at the player, and neither arm hangs at the hip.
- [ ] Land the three-hit combo and confirm the second punch leads with the other arm and the third
      is visibly heavier.
- [ ] Walk up to any moving traffic car and press `F`; the driver leaves the car, the car becomes
      drivable, and the ejected driver can be punched.
- [ ] Punch, grab, and throw an ordinary sidewalk pedestrian; they react, flee, and recover after
      being knocked out.
- [ ] Hold block and take a hit; the guard absorbs 85% and stays up. Grab with `G`, walk, and throw
      with `LMB`; the dummy lands and takes impact damage.
- [ ] Spam attack and block, and pause mid-swing; after resuming the player returns to idle.
- [ ] `F5` shows "Game saved to slot N"; `F9` restores position, cash, and mission state from the selected slot.
- [ ] Walk to the yellow ammo counter west of the safehouse, press `E`, and confirm $80 leaves the wallet and 24 rounds enter the reserve.
- [ ] Ram another car or a wall hard, then drive from the west road through the marked service entrance into the blue garage bay and confirm the prompt shows condition and price; pressing `E` repairs it.
- [ ] Take damage or build heat, then step into the safehouse; health refills, heat clears, and the summary toast appears.
- [ ] Buy ammo, save, spend it, and load; the saved magazine and reserve return.
- [ ] Wait on a sidewalk for an ambient scene: a two-car race pulls away and clears, a mugger and victim face off and the mugger runs when approached or after ~16 s, and a driver at a kerbed car ends a call and pulls away. Nothing appears on the HUD or map, and no actors remain after each scene.
- [ ] Stop a mugging with a punch or a shot; the cash cue plays, a $40 "Mugging stopped" toast appears once, and the hit adds police heat.
- [ ] No crash or script error in the Output panel.

## L2 — Milestone acceptance tests

### Movement

| ID | Steps | Expected |
| --- | --- | --- |
| M1 | Spawn, press W for 3 s | Player moves forward relative to camera |
| M2 | Hold Shift + W | Speed noticeably increases |
| M3 | Press Space on flat ground | Player jumps and lands without jitter |
| M4 | Walk into a building | Player stops; no clipping |
| M5 | Rotate camera 180°, press W | Player moves toward camera-forward |
| M6 | Run off the sidewalk edge | Player remains grounded, no fall |
| M7 | Walk along a curb, up a ramp, and across the sloped park lawn in third person | The stance foot stays planted while the body passes over it; feet do not sink into or hover above the curb or slope, and the foot rolls with the incline |
| M8 | Climb the stairs into an upper room and stop | Both soles settle flat on the upper slab within 7 cm and the feet stay grounded while turning |

### Camera

| ID | Steps | Expected |
| --- | --- | --- |
| C1 | Move mouse horizontally | Camera orbits; player does not spin |
| C2 | Move mouse to extremes | Pitch clamps; no flip |
| C3 | Back into a wall | Camera moves closer, then returns smoothly |
| C4 | Press Esc | Pause menu opens; mouse released; game paused |
| C5 | Press Esc again or click Resume | Menu closes; mouse recaptured; game resumes |

### Title screen and shared settings (presentation step 1)

| ID | Steps | Expected |
| --- | --- | --- |
| T1 | Delete saves and launch | The title screen appears over the procedural night skyline; Continue is disabled and the note reads "No saved game yet — start a new one."; New Game has focus |
| T2 | Save in slot 1, the autosave, and slot 3 with different timestamps, then relaunch | Continue is enabled after the newest save, recaps its slot/mission/cash, and takes focus |
| T3 | Make a manual save tie the autosave timestamp; corrupt the newest slot JSON and relaunch each time | The tie prefers the manual slot; the corrupt slot is ignored and Continue falls back to the next readable save |
| T4 | Enable autosave, choose Continue, and compare slot 0 and the source slot bytes before and after the city loads | Money, position, mission, catalog, and story restore; no fresh-start welcome/chapter notification or dialogue shows; both save files are byte-for-byte unchanged; the next autosave works normally |
| T5 | With saves present, choose New Game; then check slot files | Session playtime and slot reset, the city starts fresh, and every save file remains unchanged |
| T6 | Open Settings from the title, move audio/mute/sensitivity/invert/FOV, press Reset, and close with Back, Esc, and B | Sliders and camera change live through the managers, Reset restores defaults, focus stays inside the modal and returns to Settings; pause shows the same values |
| T7 | Press a key, then move a stick/press a pad button on the title | Hints switch between Enter/Esc and A/B (or PlayStation symbols) |
| T8 | Launch `--screenshot=title` | Captures the title menu over the skyline with the latest-save recap and device hint; `--screenshot=spawn` and other gameplay captures still load the game scene |

### Guided start (presentation step 2)

| ID | Steps | Expected |
| --- | --- | --- |
| G1 | Delete `user://guided_start.json` and every save, launch, and choose New Game | The card reads `GUIDED START · 1 / 5`, **Move**, a WASD hint, and `Backspace — Skip guide`; the game runs, the First Job objective and welcome toast still appear, and the card takes no focus |
| G2 | Walk 4 m, then turn the camera, then hold Shift while moving | The card advances through Move, Look, and Sprint on the real actions; it never advances the mission, changes cash, or rewrites the objective |
| G3 | Follow the gold marker into reception and press `E` to pick up the package | The real First Job advances to Deliver and the card advances to **Take a car** |
| G4 | Press `F` beside a car, or finish the delivery on foot | Entering the car (or completing the job) closes the card; completion is written to `user://guided_start.json` and the mission/payout behave normally |
| G5 | Relaunch and choose Continue, then New Game again | Neither path shows the card once the profile is complete; deleting `user://guided_start.json` re-arms it for the next New Game |
| G6 | Start New Game, switch between keyboard and gamepad | Move, Look, Sprint, Interact, Enter vehicle, and Skip hints switch to WASD/Mouse/Shift/E/F/Backspace or the Xbox/PlayStation equivalents |
| G7 | Start New Game and press Backspace, B, or Circle | The card closes immediately without pausing; the mission, cash, and objective are untouched, and the profile records the skip |
| G8 | Launch `--screenshot=guided_start`, and run a direct `main.tscn` load or `--screenshot=spawn` | The capture shows the Move card over the spawn avenue; direct loads, Continue, demos, and tests show no card |

### Prompt priority (presentation step 3)

| ID | Steps | Expected |
| --- | --- | --- |
| P1 | Stand in range of the ammo counter or garage and let the active mission fail | The failure objective and retry prompt replace the shop prompt; `R` retries, and the shop prompt returns if the player is still in range |
| P2 | Start a courier run, then fail the mission | Failure text and the retry prompt hide the courier objective and any job prompt; after retry the courier objective returns and keeps counting down |
| P3 | Stand at an ammo counter, then at a board and side job; walk near street furniture with no shop, board, or mission trigger | Activity prompts outrank street furniture; street furniture yields to shops, boards, and mission triggers and returns when they clear |
| P4 | While the retry prompt is visible, switch between keyboard, Xbox, and PlayStation input | The visible critical prompt re-renders its glyph (`R` / D-pad Up / D-pad Up); after retry the base or job prompt uses the new device |
| P5 | Save while the mission is failed, relaunch, and choose Continue | The failure objective and retry prompt restore at the critical tier; retry clears both, and the job/shop claims return |
| P6 | Complete or restart the mission while a shop or side-job claim exists | The failure claim disappears on completion or start; the remaining lower-tier claim or mission base stays visible |

### Pause, audio, and camera

| ID | Steps | Expected |
| --- | --- | --- |
| A1 | Press Esc | Game pauses; Master, Music, SFX, Radio, and Ambience sliders and Mute all appear |
| A2 | Drag each slider | Value updates; the matching bus level changes immediately |
| A3 | Enable Mute all | Master reaches silence without errors; disabling restores the mix |
| A4 | Change volumes, quit, relaunch | Sliders and levels match the previous session |
| A5 | Press Reset settings | Audio and camera defaults restore and persist |
| A6 | Open pause while driving | Game pauses; Resume returns to the same driving state |
| A7 | Walk on the road and sidewalk | Footsteps play about every 2.2 m, audible but not harsh |
| A8 | Enter a car and accelerate, then brake and exit | Engine loop starts, rises in pitch with speed, and stops on exit |
| A8a | Drive at speed, then hold Space and steer into a slide | The rolling-tyre bed rises with speed and wetness; the skid squeal follows slip; engine, roll, and skid all stop on exit |
| A12d | Crash into a wall or another car at speed | A metal crash layer plays at the impact, louder and brighter for a faster hit, with no loop left running |
| A9 | Complete the pickup and delivery | Confirmation and cash cues play; no clipping |
| A10 | Let traffic hit the player | Impact cue plays with knockback; no missing-sound warnings |
| A11 | Trigger an unavailable action (no car nearby) | Error cue plays and the HUD toast still appears |
| A12 | Press F5, then F9 | Confirmation cue plays on both; saved and loaded toasts name the slot |
| A12a | Fire the pistol at a wall, a car, and a pedestrian | World/vehicle hits crack at the impact point; a fleshy hit and a short high tick confirm the character hit; the HUD flashes four ticks, red for a headshot |
| A12b | Draw heat until a cruiser responds, then carjack it | A seamless siren approaches, pans with the camera, and falls off with distance; the loop stops when the car is stolen |
| A12c | Watch a pursuit cruiser settle behind the player | A tyre screech plays once as it stops, then the siren continues while the car holds |
| A13 | Change Sensitivity, then look around | Look speed changes immediately; persists after relaunch |
| A14 | Enable Invert Y and move the mouse up | Camera pitch reverses immediately; persists after relaunch |
| A15 | Drag Field of view | Camera FOV changes live; persists after relaunch |
| A16 | Select slot 2, press Save slot, then Load slot | Status names slot 2; metadata shows mission, cash, playtime, timestamp, and thumbnail |
| A17 | Select an empty slot and press Load slot | "No save in slot N" status appears; no crash; other slots stay intact |
| A18 | Press Quit to desktop | Game exits cleanly; no implicit manual save is written |
| A19 | Save different mission states in slots 1, 2, and 3, then load each | Each slot restores its own state; slot metadata matches the loaded result |
| A20 | Step onto the safehouse porch near spawn | "Safehouse — game autosaved" toast; Load autosave restores that position |
| A21 | Start and complete a mission, then Load autosave | Autosave slot holds the completed state and paid reward |
| A22 | Stand near spawn at 21:30 with no traffic nearby | The night bed is quiet and airy; within ~30 s a distant siren, horn, or dog bark pans across the street |
| A23 | Wait for rain, then listen from under a storefront | The rain layer rises with the weather, dulls the street bed, and storm thunder arrives from a bearing away from the player |
| A24 | Set Ambience to 0, then restore it | City beds and scheduled events silence and return without touching SFX or music |
| A25 | Change volumes and FOV in title Settings, start a game, then open pause | Pause shows the same values; changes from either screen apply live and persist across relaunch |

### Radio

| ID | Steps | Expected |
| --- | --- | --- |
| RA1 | Enter any car and look at the lower-right HUD | The station starts with a song, and a dim `88.4 SODIUM FM · <title>` line appears above the body strip |
| RA2 | Press `T` (or D-pad Right), then press it again | The first press stops the music and changes the line to `RADIO OFF`; the second resumes the same song |
| RA3 | Drive with the stereo on, exit, then enter a different car | The station resumes the same track near where it stopped instead of restarting |
| RA4 | Switch the radio off, exit, and enter another car | The next car shows `RADIO OFF` until the stereo is switched back on |
| RA5 | Stay in a car through a track ending | The ident plays once, then the next track starts; the previous song does not repeat immediately |
| RA6 | Press `2` or D-pad Right while driving | No pistol or viewmodel appears; D-pad Right only toggles the stereo |
| RA7 | Press Esc, `M`, and `J` while a song plays, then close each overlay | The music pauses with the game and resumes at the same point |
| RA8 | Drag the pause-menu Radio slider to 0 and back, then relaunch | The stereo silences and returns independently of SFX and Music; the new level persists while the station resets to track one |
| RA9 | Launch `--screenshot=radio` | The sedan sits on the avenue with `88.4 SODIUM FM · Lowline Nights` over the body strip, the driving hint reads `T radio · Y station`, and the HUD strip reads `ACT 1 · THE CLEARING HOUSE · CH 1/3` |
| RA10 | Press `Y` (or D-pad Left) while driving with the stereo on | The station plays its ident and switches to `101.9 KILN FM · Slag & Steam`; pressing it again wraps to SODIUM FM and restores the track each station left on |
| RA11 | Cycle to KILN FM, advance to Gatehouse Static, exit, enter another car, cycle away and back | KILN FM resumes Gatehouse Static near where it stopped; with the stereo off, `Y` does nothing and the dial stays locked |
| RA12 | Press `Y` or `T` on foot | Neither changes the radio; the dial and power state are unchanged |
| RA13 | Open the pause menu while driving | The control card lists Radio and Station rows; the Radio slider sits on the Radio bus |
| RA14 | Launch `--screenshot=radio_kiln` | The readout above the body strip reads `101.9 KILN FM · Slag & Steam` and the driving hint reads `T radio · Y station` |

### Story acts 1–2 (E6-4, E6-6)

| ID | Steps | Expected |
| --- | --- | --- |
| ST1 | Launch a new run, then check the lower-left HUD and the phone `STORY` tab | The strip reads `ACT 1 · THE CLEARING HOUSE · CH 1/3`; the story tab shows the act 1 card (title, tagline, summary, `REWARD $2,500 · ON COMPLETION`) with First Mile `ACTIVE` at 1/5 beats, later chapters `LOCKED`, and the act 2 card *The Collateral* `LOCKED` |
| ST2 | Let First Job's opening line play out | Rosa's line stays in the band until it fades; the narrator's opening line then presents in the band instead of overwriting it, and the story feed lists the chapter-open notification and opening line under `STORY` |
| ST3 | Complete First Job | The narrator beat queues behind Rosa's closing line; the closing line stays visible, the beat presents once the band frees, and cash is unchanged until the act closes |
| ST4 | Complete The Short Straw, Heavy Weather, The Quiet Part, and Rain Check | Each matching contract fires its beat once; re-emitting a completion or finishing an unrelated contract posts no duplicate beat |
| ST5 | Complete Last Light | First Mile turns `COMPLETE`, The Rent Roll opens `ACTIVE`, a chapter-open notification appears, the HUD strip advances to `CH 2/3`, and $2,500 is still unpaid |
| ST6 | Start Rent Day, then complete it | The Narrator's start beat queues behind Mara's start line and presents after the band frees; completing Rent Day fires its completion beat |
| ST7 | Complete Thin Walls, Second Bell, Cold Wash, Paper Trail, then Clock Out | The Closing Book opens in Kilnworks with a chapter-open notification, the HUD strip reads `CH 3/3`, and the story tab shows two complete chapters and one active at 2/5 beats |
| ST8 | Save mid-act, relaunch, and load | The `story` block restores completed chapters, active chapter, fired beats, and unpaid reward; the catalog matches, no narration is queued, no subtitle or contract line is stale, and loading pays nothing |
| ST9 | Load a legacy save with no `story` block | Completed chapters derive from the catalog, the active chapter opens silently, completed beats count as fired, and no narration or reward replays |
| ST10 | Start and complete Closing Book | The closing beat and epilogue deliver, act 1 reads `COMPLETE` on the phone with `REWARD $2,500 · CLAIMED` and its epilogue card, $2,500 is paid exactly once, and — after the epilogue and payout — Act 2 *The Collateral* opens `ACTIVE` with The Opening Position at its chapter-open beat, the HUD strip reading `ACT 2 · THE COLLATERAL · CH 1/3`, and a story notification for Act 2 Chapter 1 |
| ST11 | Re-emit completion after act 1 is complete | No second reward, beat, notification, or duplicate act-completion event is produced |
| ST12 | Load a completed act 1 save and a legacy completed act 1 save | The act 1 save restores three chapters, 15 fired beats, and act-1 reward/epilogue flags; the legacy save (no `story` block, all act 1 contracts complete) restores act 1 complete and paid and opens act 2 at The Opening Position with its chapter-open beat fired, with no narration, epilogue, or reward replay |
| ST13 | Validate malformed act data (empty chapters, negative reward, missing epilogue, unknown beat kind, malformed cue, duplicate beat id, missing open/close beat, non-catalog contract) | `StoryDirector.validate_act` rejects every case and a bad file fails closed |
| ST14 | Drop a matching WAV in `game/assets/audio/vo/` for a story cue, then trigger that beat; remove it and repeat | The cue plays through the director's shared Voice player; without the file the subtitle still presents silently with no error |
| ST15 | Launch `--screenshot=story` | The phone opens on the `STORY` tab with five tabs, scrolled across the act handoff: Act 1's final chapter The Closing Book `COMPLETE` at 5/5 beats with its epilogue card, then `ACT 2 · 0 / 3 CHAPTERS`, *The Collateral* with its tagline, summary, and `REWARD $4,000 · ON COMPLETION`, and CH 1 The Opening Position `ACTIVE`; the HUD strip reads `ACT 2 · THE COLLATERAL · CH 1/3` |
| ST16 | Complete Opening Bell, Margin Call, and Quiet Tape in Meridian | Each beat fires once; completing Quiet Tape closes The Opening Position and opens The Short Side with a chapter-open notification and the HUD strip advancing to `CH 2/3`; the act 2 reward stays unpaid |
| ST17 | Complete Short Position, Closing Bell, Spare Key, Service Lift, and After Hours | Each beat fires once; completing After Hours opens The Last Guest at `CH 3/3` with its chapter-open notification |
| ST18 | Complete Lost Property, then start and complete Last Guest | The Last Guest's start beat queues behind the contract start line; completing it delivers act 2's epilogue and pays $4,000 once, emits `act_completed`, sets `story_complete`, and emits `story_completed`; the phone shows both acts `COMPLETE` with `CLAIMED` rewards, and act 1 is not paid again |
| ST19 | Save mid-act-2, relaunch, and load; then finish Last Guest, save, and reload | The `story` block restores the active act-2 chapter, act 1's paid/epilogue flags, and act-2 fired beats with no queued narration; after completion all six chapters restore complete with both rewards paid once and `story_complete` true, and the phone shows both acts `COMPLETE` |

### Vehicle damage, repair, and crash reactions

| ID | Steps | Expected |
| --- | --- | --- |
| DM1 | Crash repeatedly until BODY passes about 62%, then drive | Acceleration fades progressively; the car still reaches traffic speed with no hard cut |
| DM2 | Continue to about 70% and hold full throttle on a straight | Top speed is visibly lower than a clean car but stays above roughly 70% |
| DM3 | Continue to about 55% and brake hard from speed | Stopping distance grows while the car still stops straight and controllably |
| DM4 | Dent only the left side, then drive on a straight | The car pulls left; a square front or rear hit tracks straight |
| DM5 | Watch the bonnet from outside at about 46%, then below 22% | Faint steam starts at 46% and thickens into a dark plume below 22%; a clean car shows nothing |
| DM6 | Take a hard hit at 26% or lower while driving | The engine cuts, the car coasts, a stall cue plays, and it restarts itself after 2.4 s with a crank; steering and brakes stay live |
| DM7 | Watch the HUD body strip while damaged | `STEAMING`, `SMOKING`, or `STALLED` appears after the panel name and clears after repair |
| DM8 | Drive a damaged car to the garage and repair | The plume stops, condition and all panels reset, and the car drives at full power |
| DM9 | Wreck the owned car, exit, and walk to the garage | The shell cannot be entered; the prompt offers `Recover Marrow 4-door ($150)`; paying replaces it with a clean car at the lot |
| DM10 | Save with dents and panel damage, relaunch, and load; separately save a wreck | Dents and body percentage restore; a wrecked save spawns no shell at the lot until recovery |
| DM11 | Rear-end a stopped car at about 10–15 m/s | Both cars lose body condition on the struck panels, separate with a visible shove, throw three sparks, and play the crash cue; neither takes the hit twice |
| DM12 | Hit another car on a front corner at speed and stay on the throttle | The struck car's nose kicks away and it coasts through a short spin before recovering; the player car loses throttle briefly but keeps steering and brakes |
| DM13 | Meet an oncoming car head-on at speed | Closing speed adds both cars' speeds, so damage is heavier than the same-speed rear-end; both bodies stop or deflect without clipping and the pair cooldown prevents a second immediate hit |
| DM14 | Watch two ambient cars collide from a distance, then keep driving for a minute | The crash audio is positional and fades with distance, the struck car leaves its lane and resumes traffic, and a recycled car later returns without dents or a plume |

### HUD and readability

| ID | Steps | Expected |
| --- | --- | --- |
| HUD1 | Play on foot at 1080p | Money, district/heat, clock/weather/view, vitals, minimap, objective, prompt, and hint stay inside the safe area and do not overlap |
| HUD2 | Take damage, run, and get a leg wound | The health bar drops smoothly; the red damage vignette flashes once; the condition strip reports BLEEDING or LIMPING in the right colour |
| HUD3 | Enter a car and drive | The body strip above the speed readout reads `BODY 100%`; throttle, brake, steer, handbrake, and exit prompts replace the on-foot verbs |
| HUD4 | Hit the front-left at speed, then watch the strip | The strip drops to the new percentage, names `LEFT`/`FRONT`, and pulses red while an amber edge flash marks the hit; an undamaged car shows no zone |
| HUD5 | Pull up the map, job desk, and pause menu at 1080p | Panels fit the screen, text is legible from controller distance, and only one full-screen panel is open at a time |
| HUD6 | Drain health through 100%, 60%, 30%, and 5% | The segmented health bar shortens and its fill ramps teal → amber → red; the numeric value stays readable, and the low-health warning is not carried by colour alone |
| HUD7 | Strike a dummy, a pedestrian, and an officer from the street | A red-accent target card names the target and shows a segmented health bar; it stays readable against a lit storefront, then hides about 3 s after the last hit |
| HUD8 | Open pause, the city map, the contract desk, the shop panel, and the phone at 1080p | Every full-screen panel uses the same clipped-corner card with a left accent rail, keeps its content inside the margins, and shows no clipped glyphs or bars |
| HUD9 | Launch `--screenshot=hud_driving` at 1920x1080 | The damaged sedan rolls with the segmented vitals, body strip and speed readout at the lower right, cash and heat at the upper left, objective at the upper right, minimap at the lower left, and driving hints along the bottom |

### Map and minimap

| ID | Steps | Expected |
| --- | --- | --- |
| MP1 | Spawn and look at the bottom-left HUD | 200 × 200 north-up minimap above the health bar, centred on the player |
| MP2 | Walk, then drive, changing heading | Player triangle rotates to the facing direction; the map stays north-up |
| MP3 | Follow the objective until it is off-screen | Diamond tracks the mission step; when off-screen it clamps to the map edge |
| MP4 | Compare map squares with nearby parked cars | One square per drivable car; ambient traffic is not shown |
| MP4a | Build heat until a cruiser responds, then check the minimap | A red/blue diamond tracks the cruiser; when it is beyond the minimap it clamps to the edge and fades |
| MP4b | Raise heat to lockdown and find the roadblock | The parked roadblock keeps a red/blue blip with a pale crossbar; clearing heat removes every police blip |
| MP5 | Approach the safehouse | The safehouse ring icon sits on the porch |
| MP6 | Press `M` | Full map opens, world pauses, mouse is visible, city fits the panel |
| MP7 | Drag with the left mouse button | Map pans; it stops at the city edge |
| MP8 | Scroll up/down over the map | Zoom changes around the cursor and clamps at the minimum and maximum |
| MP9 | Press `M` while the map is open | Map closes; world resumes; mouse is captured |
| MP10 | Press `Esc` while the map is open | Map closes; pause menu does not open; world resumes |
| MP11 | Open pause, then press `M`; then open the map and try to open pause | The second screen never opens; `Esc` only affects the top screen |
| MP12 | Open the map at 1080p and pan/zoom | Holds 60 FPS (≤16.6 ms) with no hitch when panning |

### Traffic and signals

| ID | Steps | Expected |
| --- | --- | --- |
| TS1 | Approach an intersection showing red | Traffic stops 1–2 m before the stop line; no car enters the box |
| TS2 | Watch a queued car through the red | It holds, releases the intersection reservation, and does not creep through |
| TS3 | Watch when the light turns green | Queued cars accelerate; the top lamp matches their axis |
| TS4 | Watch a car reach yellow close to the line | It clears; a car with room stops instead of entering |
| TS5 | Watch two perpendicular approaches over a full cycle | One axis moves at a time; an all-red gap separates them |
| TS6 | Stand in a moving lane | Traffic still hits the player instead of pre-braking (0.1 acceptance) |
| TS7 | Press `F3`, then `F3` again | Lane lines, car paths, light markers, blue sidewalk edges, violet crossings, and cyan pedestrian routes appear with a legend; an active detour path is magenta; the overlay then disappears |
| TS8 | Run `traffic_soak.tscn -- --soak-seconds=600` | 10 minutes simulated; the forced obstruction is detoured and passed; 0 stalled windows; turns, signal stops, 6+ moving pedestrians per window, and crossings recorded; no car or pedestrian outside the city extent (cars ±842 m, pedestrians ±830 m); no pedestrian inside a building |
| TS9 | Run `--perf` and `--perf-map` at 1080p uncapped | Average frame time stays within the 16.6 ms budget on a quiet machine; the 160-walker crowd LOD A/B stays within noise of the fixed-crowd baseline |
| TS10 | Park a car in a traffic lane, then watch from a safe distance | Approaching cars confirm the block, shift toward the centre line (or the curb when that side is occupied), pass at reduced speed, and rejoin; cars behind a red-light queue do not overtake into the junction |

### Pedestrians

| ID | Steps | Expected |
| --- | --- | --- |
| PD1 | Watch a pedestrian walk a full block | It follows the slab, turns at the four corners, and faces its direction of travel |
| PD2 | Follow one across a road, with `F3` on | It uses a violet crossing edge at a painted zebra; it never cuts diagonally across the road |
| PD3 | Stand in a walker's path | It steers around the player instead of overlapping or stopping forever |
| PD4 | Park a car across the crosswalk ahead of a walker | The walker cannot pass through it; it stops or steps around |
| PD5 | Watch several walkers for 30 s | Some pause at corners and destinations; idle walkers face slightly different directions and mix look-arounds with talk, phone, smoke, lean, or a bench sit |
| PD6 | Walk into a building, then check a nearby pedestrian's route | No pedestrian enters a building footprint; routes stay on sidewalks and crossings |
| PD7 | Run the smoke test | 551 checks pass, including 3,844 sidewalk nodes, 7,444 edges, 3,600 crossings, graph determinism, building clearance, spawn-area density, crowd LOD tiers, hidden-walker recycling, park-car collision, idle, controller input, melee/firearm/police wiring, economy/courier/chop-shop/shakedown wiring, and streaming |
| PD8 | Launch `--screenshot=pedestrians` | Five walkers appear on a zebra crossing with the sidewalk graph and cyan routes visible |
| PD9 | Load the game and look around the spawn and safehouse | At least six walkers start within 55 m; the opening street is not empty |
| PD10 | Travel from the centre to the outer districts, then return | Walkers near the player stay simulated, distant walkers sleep and hide, and hidden walkers recycle into the local ring; the destination street refills without an empty district or a visible pop at the 220 m draw edge |
| PD11 | Launch `--screenshot=pedestrian_activity` | A seated walker folds onto a street bench, while nearby walkers hold a phone to the ear, raise a cigarette, gesture mid-conversation, and stand with a relaxed hip lean; props are attached to the correct hand |
| PD12 | Set heavy rain and watch a sidewalk with enterable frontages | Idle walkers route to the nearest doorway and huddle under the awning in a shelter pose; the distant crowd thins and at least 24 foreground walkers stay active |

### Ambient events

| ID | Steps | Expected |
| --- | --- | --- |
| AE1 | Stand on a sidewalk in daylight for a few minutes, then repeat at night and in rain | A street race, mugging, or kerbed breakdown arrives within roughly 1–2 minutes; only one plays at a time; nothing is added to the HUD, minimap, or full map; the family mix shifts toward muggings by day, races by night, and breakdowns in rain |
| AE2 | Follow the horn to a street race | Two cars wait in the near lane clear of a junction and crosswalk, a horn sounds, both launch away from the player, brake behind queued traffic, and are gone before the next event without a mission marker or payout |
| AE3 | Walk up to a mugging on a sidewalk | The victim faces the mugger with both hands raised; closing inside about 5.5 m makes the mugger run and the victim flee, and the scene clears itself within about 8 s |
| AE4 | Punch or shoot the mugger before he escapes | The mugger reacts or goes down, the cash cue plays, `Mugging stopped — $40` appears once, the wallet gains exactly $40, and the assault adds police heat |
| AE5 | Watch a mugging from across the street without approaching | After about 16 s the mugger takes the purse and runs; the victim flees; the event clears within about 8 s and no actors remain |
| AE6 | Find a car stopped at the kerb with a driver on the phone | The car is clear of the junction and traffic, the driver stands on the sidewalk beside it, and after about 14 s a door cue plays and the car pulls away down the lane without the player |
| AE7 | Save while an ambient event is playing, then load | The reloaded session has no leftover racers, victim, mugger, driver, or half-finished event; the scheduler starts fresh and can stage the next scene |
| AE8 | Launch `--screenshot=ambient_race`, `--screenshot=ambient_mugging`, and `--screenshot=ambient_breakdown` | The race grid sits on a clear lane with both cars visible, the mugging pair reads on the sidewalk, and the breakdown car and driver are framed together at the kerb |
| AE9 | Play through several events, including one interrupted and one timed out | No actor or event node is left behind, no duplicate reward is paid, the frame time stays at the 60 FPS budget, and the Output panel shows no script errors |

### Streaming

| ID | Steps | Expected |
| --- | --- | --- |
| ST1 | Drive across every cell boundary at speed | No visible hole or late building pop; the 96 m visibility ring is always covered |
| ST2 | Drive to the far corner of the outermost road ring, then back to spawn | Central cells unload (four resident at the corner), the six-cell spawn ring reloads on return, and no hitch is attributable to streaming |
| ST3 | Leave a mission marker and a drivable car inside a cell that unloads, then return | Both survive with the same identity; objective state is unchanged |
| ST4 | Run `streaming_test.tscn` | 60 s sweep passes: 0 visible misses, ≤9 resident cells (3 × 3 hysteresis ring), build p95 under 150 ms, streaming p95 under 7 ms and no frame over 16.7 ms on the development host (17 ms p95 / 25 ms single frame on GitHub's shared runner), bounded nodes/memory, cars and markers intact |
| ST5 | Run `traffic_soak.tscn -- --soak-seconds=600` after a long drive | 0 stalled windows; traffic and pedestrians are unaffected by cell churn |
| ST6 | Teleport to the far corner of the outermost road ring, then the opposite corner, then spawn | Resident set follows the load ring, never exceeds nine, and returns to the six-cell spawn set |
| ST7 | Inspect the city plan in the debugger | 196 cells cover 961 blocks and 3,289 buildings; every building and every slab belongs to exactly one cell |

### World variety

| ID | Steps | Expected |
| --- | --- | --- |
| WT1 | Launch `--screenshot=spawn` | A dusk hero view of the player on the plaza with the lit SAFEHOUSE, GARAGE, and AMMO stalls, surrounding towers with lit window grids, and a minimap showing more than the immediate 3 × 3 blocks |
| WT2 | Launch `--screenshot=downtown` | A deep street canyon of 45–110 m towers with dense windows, setbacks, pilasters, balconies, and neon strips |
| WT3 | Launch `--screenshot=skyline` | A long avenue with layered mid-rise buildings and the downtown towers in the distance |
| WT4 | Launch `--screenshot=park` | Grass, crossed paths, trees, benches, planters, and a fountain framed by the surrounding district |
| WT4a | Launch `--screenshot=facade` | The Lowline shopfront at the tower base reads with its lit doorway, glazing, neon band, pilasters, and bollards, with the tower rising above |
| WT4b | Launch `--screenshot=edge` | The urban slab meets grass, the perimeter ring road, and the tree belt without a hard seam |
| WT4c | Launch `--screenshot=coast` | The western bay, shoreline, sand shelf, water plane, and horizon hills read as one landscape |
| WT4d | Launch `--screenshot=storefront` | The plaza frontage has a set-back shop doorway with side returns and a soffit opening into a lit room; awning, sign boards, pilasters, and upper-floor windows read in daylight |
| WT4e | Launch `--screenshot=interior` | Inside the shop, the counter, shelving, products, ceiling fixtures, and open street doorway read as a walk-in room |
| WT4f | Launch `--screenshot=interior_boutique` | Side clothing rails, hanging stock, the folded-stock table, mirror, and doorway read as a boutique |
| WT4g | Launch `--screenshot=interior_cafe` | The service bar, pastry case, menu board, tables, and street doorway read as a café |
| WT4h | Launch `--screenshot=interior_home` | Mailbox bank, console, coat rack, bench, framed art, and elevator read as a residential entry hall |
| WT4i | Launch `--screenshot=interior_office` | Reception desk, whiteboard, waiting bench, plant, and elevator read as an office frontage |
| WT4j | Launch `--screenshot=interior_upper` | The ground-floor room shows the open stair, handrail, ceiling slot, and a clear path past the reception counter |
| WT4k | Launch `--screenshot=interior_upper_room` | The upper workroom shows the desk, lamp, crates, cabinet, rug, guard rail, and stair opening |
| WT4l | Launch `--screenshot=interior_service` | The café bar shows the coffee counter and the `Buy coffee ($6)` prompt |
| WT4m | Launch `--screenshot=interior_pickup` | The focus reception shows the open doorway, stairs, front desk, pickup marker, and `Pick up package` prompt |
| WT4n | Launch `--screenshot=vehicle_prompt` | The player stands beside a car with the `Enter vehicle` prompt in the shared bottom-centre language |
| WT4o | Launch `--screenshot=knockdown` | A civilian lies on the pavement after a shot, tilted along the impact direction with boots clear of the slab instead of sinking or snapping flat |
| WT4p | Launch `--screenshot=vehicle_exit` | The body is caught mid-step out of the sedan with the chase camera still framing the car, proving the exit glide runs instead of teleporting |
| WT4q | Launch `--screenshot=vehicle_damage` | The front-left three-quarter view shows separate dark dents on the front bumper and left door, with the HUD still readable |
| WT4r | Launch `--screenshot=vehicle_skid` | Two curved tyre trails leave the rear wheels and a soft smoke puff hangs over the road behind the car |
| WT4s | Run `--screenshot=vehicle_damage` at 1920×1080 | The driving HUD keeps every panel inside the safe area; the body strip and vitals stay legible at full-screen size |
| WT4t | Launch `--screenshot=pickup` | A first-person street view through the open reception door shows the glowing pickup marker and the `First Job — Pick up the package` objective at 9 m |
| WT4u | Launch `--screenshot=puddles` | A rainy dusk avenue reflects streetlights and shop windows in the wet asphalt, with lane paint and falling rain, and no pedestrian blocks the camera |
| WT4v | Launch `--screenshot=traffic` | A detached aerial view of a night junction with the lane/lane-light debug overlay, crosswalk stripes, signals, and a passing car |
| WT4w | Launch `--screenshot=walk` | The player is caught mid-stride in profile with one leg extended, the opposite arm swung forward, and the stance foot planted on the road |
| WT4x | Launch `--screenshot=lowline` at 1920x1080 | A rainy Lowline street shows the HUD and police panel labelled LOWLINE, a continuous neon band above the shopfronts, awnings and lit shop windows, and the minimap |
| WT4y | Launch `--screenshot=officers_aim` | All three officers hold a two-handed aim at chest height with both hands on the pistol and the barrels pointed forward |
| WT4z | Launch `--screenshot=punch` | The player's right cross extends the attacking arm toward the training dummy, the guard hand stays at the jaw, and a target card with a segmented health bar is visible |
| WT4aa | Launch `--screenshot=street_commerce` | A café frontage shows two wood tables, paired chairs, an umbrella, and a deep recessed shop doorway, with two walkers seated at one table |
| WT4ab | Launch `--screenshot=street_vendor` | A snack cart with a coloured canopy, crates, and fruit stands on the sidewalk with a walker at the counter, and the `E — Buy street snack ($3)` prompt is shown |
| WT4ac | Launch `--screenshot=street_activity` | A shopfront in daylight shows a window shopper holding a shopping bag and a worker on a coffee break, both facing the storefront instead of walking past |
| WT4ad | Launch `--screenshot=officers` | Patrol, traffic, and sergeant officers stand side by side with human proportions, readable `POLICE` tabs, badges, radios, duty belts, holsters, and black boots |
| WT4ae | Launch `--screenshot=interior_club` | A magenta-lit club shows the underlit bar counter and back-bar bottle row, dance-floor light strips, DJ booth and speaker towers, booth seating, and the street doorway |
| WT4af | Launch `--screenshot=interior_hotel` | A hotel lobby shows the reception desk and bell, the key-cubby board, luggage cart, waiting bench, plant, and elevator doors |
| WT4ag | Launch `--screenshot=landmark` | A first-person view up the Lowline landmark tower shows the oversized gold south-face board with its neon underline, lit windows, and the four-band neon crown |
| WT4ah | Launch `--screenshot=street_props` | A dusk Lowline kerb shows a poster column, utility cabinet, bike rack with two parked bikes, paired coloured newspaper boxes, a snack cart, and a sandwich board by an open shop door |
| WT4ai | Launch `--screenshot=ash_clock` | A dusk Ash Row street shows the brick Ash Clock tower with a cream clock face, the HUD and police panel labelled ASH ROW, the Rent Day objective, and residential kerb props including a wheelie bin |
| WT4aj | Launch `--screenshot=kilnworks` | A dusk Kilnworks street shows the tall brick stack with its dark crown and two shorter flues over the boiler house, the HUD and police panel labelled KILNWORKS, the Night Shift objective, and the yard sheds around the plaza |
| WT4ak | Launch `--screenshot=meridian` | A raised three-quarter view shows the slender 168 m Meridian Spire above the surrounding towers, the HUD and police panel labelled MERIDIAN, and the Opening Bell objective |
| WT4al | Launch `--screenshot=interior_concourse` | The transit concourse shows the central information desk before the elevator, the side plant, the HUD labelled MERIDIAN, and the `Ask about work` prompt |
| WT5 | Walk or drive from downtown to the outer districts | Building heights drop, palettes shift, storefronts disappear, and industrial sheds replace towers |
| WT6 | Open `M` and the minimap | The full map fits the 1.66 km city; parks are green, plazas grey, amber interior-service dots mark cafés/markets/clubs/receptions, and the player/objective/car/police icons stay on their world positions |
| WT7 | Run `--perf` at 1080p in each district | Record avg/p95/max; investigate anything above the 16.7 ms budget before the next milestone |
| WT8 | Run the 30 s traffic soak | 48 cars and the 160-walker pool still produce ≥3 moving cars and ≥6 moving pedestrians per window, with no gridlock |

### Controller

| ID | Steps | Expected |
| --- | --- | --- |
| CT1 | Connect an Xbox or DualSense controller and move the left stick | The player moves camera-relative and the HUD hint switches to controller glyphs |
| CT2 | Move the right stick; change Sensitivity and Invert Y in pause | Camera yaw/pitch respond at 2.8/2.0 rad/s at 100%; both settings apply to the stick; slight drift below 25% does nothing |
| CT3 | Hold `RT` while moving; press `A` | Player sprints at 10 m/s; jump launches at 5 m/s |
| CT4 | Press `Y` near a car; hold `RT`; steer with the left stick; press `LT` | Player enters/exits; car accelerates to ~79 km/h and brakes/reverses; steering is analogue and speed-sensitive |
| CT5 | Complete First Job using only the controller: stick to walk, `X` at each marker | Both steps advance, the reward is paid, and no keyboard or mouse input is needed |
| CT6 | Fail a mission, then press D-pad Up | Mission retries from the checkpoint with full health |
| CT7 | Press Menu/Options; navigate with d-pad or left stick; press `A`; reopen and press `B`/Circle | Pause opens with Resume focused; `A` activates the focused control; `B` closes and resumes |
| CT8 | Press View/Create; pan with the left stick; zoom with `RT`/`LT`; close with `B` | Map opens, pans/zooms around the centre, and closes; world resumes |
| CT9 | While a mission prompt is visible, press a key, then a controller button | The prompt and hint swap between `E` and `X` (or Square) immediately without restarting |
| CT10 | Test on both an Xbox pad and a DualSense | Xbox shows A/X/Y/B letters; DualSense shows Cross/Square/Triangle/Circle |
| CT11 | Launch `--screenshot=gamepad` | Pickup prompt shows the controller face button and the footer shows stick/trigger/d-pad glyphs |
| CT12 | Run the smoke test | 551 checks pass, including bindings, deadzones, glyph switching, stick look, a simulated gamepad-only First Job, melee/firearm/police wiring, economy/courier/chop-shop/shakedown wiring, and streaming |

### Melee (E3-1)

The training dummy stands on the east sidewalk of the south road at `(7, 36)`.

| ID | Steps | Expected |
| --- | --- | --- |
| ME1 | Walk to the dummy, press `LMB` once | The right arm pulls back, extends into the hit, and returns to guard; swing sound plays; dummy flashes and loses 12 of 60 health; crosshair flashes |
| ME2 | Press `LMB` three times at a steady rhythm | 12 + 12 + 18 damage; second punch leads with the left arm; third hit is visibly heavier |
| ME3 | Press `LMB` while outside 2 m, then while facing away | Swing and arm animation play, but the target takes no damage |
| ME4 | Spam `LMB` during the swing | Exactly one hit per swing; one buffered click chains the next combo hit; no double hits |
| ME5 | Hold `RMB` and walk | Both fists raise, movement slows, and releasing restores normal movement |
| ME6 | Block several hits in a row | The guard keeps absorbing each front hit while chip damage lands; no stagger or lockout |
| ME7 | Review blocked-hit handling in `melee_test.tscn` | 20 damage becomes 3 (85% absorbed) from the front, full damage from behind; automated until an attacking enemy exists |
| ME8 | Stand near the dummy and press `G` | Dummy is grabbed at chest height; the player reaches forward; walking carries it; the grab action again drops it |
| ME9 | While holding the dummy, press `LMB` | Dummy is thrown forward, lands, takes 8 impact damage, and slides to a stop |
| ME10 | Punch the dummy until it is defeated | Health reaches zero, collision turns off, it tips over, resets after 6 s at its mark |
| ME11 | Use a gamepad for ME1–ME10 | `RB`/`R1` punch, `LB`/`L1` block, D-pad Down grab/drop; glyphs match the device |
| ME12 | Try to attack while driving | No swing; the vehicle controls stay responsive |
| ME13 | Pause mid-swing, resume, then spam attack | The swing completes or cancels cleanly; the player returns to idle and can act |
| ME14 | Run `melee_test.tscn` | 143 checks pass; strike query stays under 2 ms |
| ME15 | Run the smoke test | 551 checks pass, including melee controller/HUD/input wiring, economy/courier/chop-shop/shakedown wiring, and the hand rig |
| ME16 | Punch a walking pedestrian | They flash, lose 12 health, turn and flee; HUD reads `Civilian` |
| ME17 | Grab, carry, then throw a pedestrian | They leave the ground, land, take impact damage, and flee when they recover |
| ME18 | Punch a pedestrian until they are knocked out | Health reaches zero, collision turns off, they tip over, and respawn after 12 s |
| ME19 | Enter a moving traffic car with `F` | The AI driver leaves through the near door as a fleeing pedestrian, the car becomes drivable with capped speed, and the player can drive away |
| ME20 | Exit and re-enter a stolen traffic car; punch its ejected driver | The car stays parked and drivable, does not rejoin ambient traffic, and the driver takes punch damage |

### Firearms (E3-2)

The pistol starts holstered with a full 12-round magazine and 48 reserve rounds.

| ID | Steps | Expected |
| --- | --- | --- |
| FA1 | Press `2` / D-pad Right | The camera blends into first person, the third-person body hides, the viewmodel pistol appears low-right, the ammo panel reads `PISTOL 12 / 48`, and the reticle becomes a gun reticle |
| FA2 | Press `LMB` / `RB` once | One shot, viewmodel muzzle flash, tracer to the impact point, shot sound, recoil kick, and magazine drops to 11 |
| FA3 | Hold `LMB` / `RB` | No automatic fire; each press after 0.16 s fires one round; fast clicks inside the interval are buffered, not dropped |
| FA4 | Hold `RMB` / `LB` | The view zooms to 55°, the reticle tightens, movement slows, and the body turns with the camera |
| FA5 | Shoot the dummy in the chest three times | 26 damage each; dummy flashes and rocks, HUD shows `Training Dummy` and its health, and it falls at zero |
| FA6 | Shoot the dummy in the head twice | 52 damage each, red reticle flash, and it falls after the second hit |
| FA7 | Shoot a wall next to a pedestrian | The tracer stops at the wall, an impact spark appears, and the pedestrian takes no damage |
| FA8 | Press `R` / D-pad Up with a partial magazine | Arms drop, `RELOADING` appears for 1.35 s, then the magazine is full and reserve is reduced |
| FA9 | Fire the last round and keep pulling the trigger | Dry click; an automatic reload starts if reserve ammo remains |
| FA10 | Start a reload, then press `1` / D-pad Left | Reload cancels, the pistol holsters, and ammo is unchanged; drawing it again does not resume the reload |
| FA11 | Press `1` / D-pad Left, then punch the dummy | Melee is restored; the third hit still deals 18 damage; drawing the pistol locks melee out again |
| FA12 | Shoot a walking pedestrian in the body | They flash, fall for 0.55 s, get up, and flee; two body shots or one headshot defeat them; they respawn after 12 s |
| FA13 | Enter a car with the pistol drawn | The viewmodel swaps out, the chase camera returns, and firing/reloading are refused; exiting restores first person and the viewmodel |
| FA14 | Die or retry a mission with the pistol drawn | The pistol stays drawn after respawn, aim and reload are cleared, first person returns while armed, and ammo persists for the session |
| FA15 | Use a gamepad for FA1–FA14 | D-pad Right/Left draws/holsters, `RB`/`R1` fires, `LB`/`L1` aims, D-pad Up reloads; glyphs match the device |
| FA16 | Run `firearm_test.tscn` | 195 checks pass; shot query stays under 3 ms; ADS sight alignment, spread bloom, positional impacts, and the HUD hitmarker are covered |
| FA17 | Run the smoke test | Firearm controller/HUD/input wiring, first-person draw, viewmodel, one damaging shot, reload state, hitmarker, positional audio, aimed-pistol panic, and the return to third person pass |
| FA18 | Wait for a failed mission, then press `R` / D-pad Up | The mission retries; the pistol does not start a reload while the failure prompt is active |
| FA19 | Draw the pistol, then press `1` / D-pad Left | The camera blends back to the chase rig, the spring arm restores its third-person distance, the body reappears, and the world pistol returns to the hand |
| FA20 | Draw the pistol, holster, and redraw quickly | The viewmodel does not flicker at the blend thresholds; each state settles cleanly |

### Health and death (E3-3)

The player has 100 health. Melee and traffic are the damage sources until enemies arrive.

| ID | Steps | Expected |
| --- | --- | --- |
| DE1 | Let traffic hit the player once | Health drops by the impact damage, knockback plays, the red bar updates, and the next 0.55 s cannot be hit again |
| DE2 | Take non-lethal melee damage | Health drops by the full unblocked damage; a front block still absorbs 85% |
| DE3 | Take lethal damage on foot | Health reaches 0; the `KNOCKED OUT` overlay fades in with the bill preview and safehouse line; the active mission fails |
| DE4 | Inspect the death hold | Input, combat, and retry are ignored; the body stays put; no bill is charged until respawn |
| DE5 | Wait for the timer | After 2.2 s the screen clears, the player wakes on the safehouse sidewalk at full health, and the bill is deducted |
| DE6 | Check the bill | 10% of cash on hand, capped at $500, never below $0; the overlay and toast show the amount |
| DE7 | Take a hit immediately after waking | The two-second grace period absorbs it; damage works again after it expires |
| DE8 | Die during First Job, then press `R` | The mission fails during the hold; after respawn, retry restores the checkpoint, step, and full health; the bill is never charged twice |
| DE9 | Press `F5` during the death hold | The save records the safehouse respawn and full health, never a dead body |
| DE10 | Run `death_test.tscn` | 76 checks pass; lethal/non-lethal damage, bill cap/floor, overlay fade, respawn, invulnerability, mission retry, and save snapshot are covered |

### Cover (E3-4)

The drill is southeast of the safehouse at `(12, 42)`. The trainee is non-hostile and does not collide
with the player or bullets.

| ID | Steps | Expected |
| --- | --- | --- |
| CO1 | Walk to the training bay and read the sign | Two concrete barriers (one low, one high) and an idle trainee are visible; no red errors |
| CO2 | Fire the pistol once near the drill | The trainee alerts and runs to the low barrier, then crouches behind it |
| CO3 | Circle around the low barrier while the trainee is in cover | The trainee re-queries and shifts to a point that still breaks the sight line |
| CO4 | Fire several times while moving | Each shot refreshes the 6 s alert; the trainee stays in cover rather than resetting |
| CO5 | Wait 6 s without firing | The trainee stands, walks home, and returns to its original yaw |
| CO6 | Alert the trainee with no usable cover (open arena debug scene) | It crouches in place as `PINNED` instead of running through geometry |
| CO7 | Trigger melee against the trainee | Nothing happens; it is not in the melee target mask and has no target contract |
| CO8 | Run `cover_test.tscn` | 48 checks pass; skip frame errors; query averages well under the 4 ms gate |

### Police heat and response (E3-5/E3-6, E6-6)

Six officers patrol the sidewalks around the centre. The HUD panel under the cash readout names
the current district and tier. Foot pursuit, baton and pistol attacks, officer health, down/revive,
wanted-level pursuit cruisers, a lockdown roadblock, rear-quarter PIT manoeuvres, compliance
arrests with the BUSTED overlay, and wanted-state persistence are part of this pass; tactical
squads and squad formations remain future work.

| ID | Steps | Expected |
| --- | --- | --- |
| PL1 | Launch the game and look at the top-left HUD | `DOWNTOWN · CALM`, an empty heat bar, and `0 / 100 HEAT`; six officers are visibly walking the nearby sidewalks |
| PL1a | Find the patrol, traffic, and sergeant officers | Patrol wears navy with silver trim, traffic wears the hi-vis lime vest with reflective bands, and the sergeant wears a white shirt with a gold cap band and epaulettes; every officer carries a badge, radio, bodycam, duty belt, holster, and readable `POLICE` tab |
| PL2 | Fire the pistol once | Heat rises to 20 and the panel changes to `DOWNTOWN · INVESTIGATING`; two officers turn and move toward the shot |
| PL3 | Follow the responding officers with the pistol holstered | They reach the nearest sidewalk node, search for about 7 s with a `SEARCHING` label, then walk home and the label disappears |
| PL4 | Fire again while an officer can see you | The officer switches to `POLICE`, chases you, and swings a baton at close range; your health drops and the screen edge flashes red |
| PL5 | Fire until heat reaches 50, or down an officer | The panel changes to `WANTED`; three officers pursue with pistols drawn, pause about 0.35 s to aim, then return fire from up to 24 m; some rounds visibly miss |
| PL6 | Keep firing until heat reaches 80 | The panel changes to `LOCKDOWN`; all six officers respond and the nearest ones chase |
| PL7 | Aim at an officer and fire twice at the body | A health strip appears over the officer, the officer staggers, then falls; collision clears and district heat jumps by 60 |
| PL8 | Wait near a downed officer for 25 s | The officer gets up at full health on its home corner and resumes patrol |
| PL9 | Stop committing crimes and wait in the district | Heat holds for 8 s, then falls at about 3/s until the panel returns to `CALM` and officers recall |
| PL10 | Build heat, then step into the safehouse | Heat clears immediately, the HUD returns to `CALM`, and the matching safehouse summary toast appears |
| PL11 | Build heat, then die | Respawning at the safehouse clears heat before the next crime |
| PL12 | Run `police_test.tscn` | 313 checks pass; tier math, district mapping and clamping, decay, dispatch, patrol/investigate/search/chase, the shared walker body, the three liveries and duty kit, two-handed aim with the pistol on the sight line, aim wind-up, accuracy falloff, forced misses/hits, cover blocking, baton/pistol damage, officer health/down/revive with an authored directional fall, loot drops, cruiser composition, crew deployment and roster cap, lane spawning, signal bypass, siren lifecycle, roadblock physics and yaw, fleet retirement, PIT gating/yaw/cooldown, compliance-arrest gating/hold/fine/cap and heat clear, wanted-state save/load with calm fallback, HUD filtering including Ash Row, Kilnworks, and Meridian, and main-scene arrest penalty, BUSTED overlay, mission-failure, and save round-trip wiring are covered |
| PL13 | Stand still at close range under police fire, then sprint at long range | Close, slow targets are hit most of the time; a sprinting target at range sees more misses, and every miss traces visibly past the player |
| PL14 | Break line of sight for a second while an officer is winding up | The officer's aim decays and the shot is lost; staying behind cover prevents damage even when the officer had a clear chest-level check before the player moved |
| PL15 | Commit crimes until heat reaches 50, then look down the street | A black-and-white cruiser with a flashing roof bar enters the lane within a few seconds and closes on the player instead of stopping at red lights |
| PL16 | Drive away from the cruiser at speed | The cruiser follows the lane graph, takes turns toward the player, and a replacement enters from a nearby lane if the first is left more than 260 m behind |
| PL17 | Raise heat to 80, ideally while driving or facing a clear avenue | A second cruiser joins the chase and one cruiser parks across the lane ahead with its light bar still flashing; it does not move when bumped |
| PL18 | Clear heat at the safehouse or by dying | Every cruiser leaves the scene immediately and no police car remains parked on the road |
| PL19 | Raise heat to 50 while driving, let a cruiser close behind, and slow slightly | The cruiser pulls onto the player's rear quarter between 2 and 9 m with a speed advantage, the suspect car yaws out of line with crash feedback and a tyre screech, and the same cruiser does not PIT again for 6 s |
| PL20 | With wanted heat, step out, holster the pistol, stand still within about 2 m of an approaching officer, and do not move for 1.5 s | The suspect is arrested: heat clears to `CALM`, officers and cruisers retire, a `BUSTED` overlay shows `Fine $N — heat cleared` (15% of cash, capped at $750) and `Released at the safehouse — heat cleared`, the fine is charged once with a toast, and the player reappears on the safehouse sidewalk with health and inventory intact |
| PL21 | Repeat PL20 but run, stay in the car, or keep the pistol drawn | No arrest triggers while the suspect moves faster than 0.9 m/s, is in a vehicle, or is armed; the compliance timer resets |
| PL22 | Trigger an arrest during an active contract or an active courier, theft, or shakedown run | The contract fails with `You were arrested` and the side job cancels with its dropped message; no payout is made |
| PL23 | Raise heat, save in a manual slot, reload, then load an older save without a `police` block | The `police` block restores the per-district heat, tier, and crime/arrest/PIT counters, the HUD shows the restored tier, and a fresh response reopens from the hottest district; the older save loads `CALM` with no live chase resumed |
| PL24 | Launch `--screenshot=arrest` | The BUSTED overlay reads `Fine $37 — heat cleared` and `Released at the safehouse — heat cleared`, the HUD shows `DOWNTOWN · CALM`, `0 / 100 HEAT`, $213 cash, and the First Job objective `Mission failed — You were arrested` |

### Economy and services (E4-1, E4-2, E4-3, E4-4, E4-5, E5-4)

The safehouse plaza has a yellow ammo counter at `(-8, 36)`, a blue garage bay at `(-8, 44)`,
an orange used-car lot at `(-15.5, 47.5)`, an amber courier board at `(8, 48)`, a gold chop-shop
shutter at `(18.5, 60)` on the east sidewalk, and a violet shakedown board at `(-18.5, 60)` on the
west sidewalk. All are walk-up triggers: the prompt replaces the mission prompt while in range.
There is no shop menu yet. The purchased car spawns at `(-15.5, 43)`. The plaza is a raised slab,
so its only vehicle entrance is the marked service driveway at `(-20, 45)` on the west edge; drive
east from the west road over the curb cut to reach the garage and used-car lot.

| ID | Steps | Expected |
| --- | --- | --- |
| EC1 | Walk to the ammo counter with a partly filled reserve | Prompt becomes "`E` — Buy 24 rounds ($80)"; the counter and sign are legible |
| EC2 | Press `E` / gamepad X, then confirm the box | The shop panel opens paused with the cash total and one `BUY 24-ROUND BOX — $80` row; confirming leaves $80, adds 24 rounds, updates the ammo HUD, and plays the cash cue plus "Bought 24 rounds — $80" toast |
| EC2a | In the ammo panel, raise the box count with `+` before buying | The row total rises with the count, the count caps at the free reserve and on-hand cash, and confirming charges the multiplied price in one transaction |
| EC2b | Press `Esc` / `B` in any shop panel | The panel closes, the world resumes, and the mouse is captured again; `Esc` does not open the pause menu underneath |
| EC3 | Try to buy with less than $80 | Error cue and "Need $80 for 24 rounds"; no panel opens; cash and reserve stay unchanged |
| EC4 | Fill the reserve to 240, then try again | "Ammo reserve full"; no charge. At 217–239 the prompt says "nearly full" because only whole packs are sold |
| EC5 | Stand in the garage bay on foot | "Garage — drive a vehicle in"; interacting does not charge |
| EC6 | Drive a damaged car from the west road at `(-27, 45)` east through the marked service entrance into the bay | The car climbs the curb cut without taking driveway damage; the prompt shows condition and quote; interacting opens the repair panel with the condition and price, and confirming charges exactly the quote and restores full condition with the confirmation cue and toast |
| EC7 | Drive a clean car into the bay | "Vehicle in good condition"; interacting does nothing |
| EC8 | Step into the safehouse wounded and wanted | Health refills, the health bar fills, heat reaches 0, and "Safehouse — rested, heat cleared" appears |
| EC9 | Buy ammo, save in slot 1, spend it, then load | The saved magazine and reserve return; a save without a firearm block falls back to 12 / 48 |
| EC10 | Run `economy_test.tscn` | 684 checks pass; prices, reserve cap, multi-box quantities, the shop panel, refusals, repair quotes, a real drive from the west road through the service driveway into the garage, driveway-clearance damage, wall/curb crash condition, used-car purchase, owned-car persistence, courier runs, theft spawns/alarm/lock-up/persistence, shakedown pressure/payout/persistence, contact trust changes and persistence, missing-garage fallback, prompt precedence, safehouse rest, and ammo persistence are covered |
| EC11 | Review `docs/media/screenshot-economy.png` | The ammo prompt, both signs, garage bay, and safehouse frontage read at 1080p; report sign legibility |
| EC11a | Review `docs/media/screenshot-driveway.png` | The lit service entrance sign, painted arrow, car on the curb cut, garage bay, and used-car lot read at 1080p; report whether the entrance is findable from the west road |
| EC11b | Open the minimap near the plaza and the full map from the pause menu | The minimap shows gold ammo, blue garage, and orange car-lot glyphs only while nearby; the full map always shows all three and the legend names them |
| EC12 | Walk to the orange used-car lot with less than $600 | Prompt reads "`E` — Buy used car ($600)"; pressing `E` shows "Need $600 for the car" and spawns nothing |
| EC13 | Return with at least $600, press `E` on foot, and confirm the purchase | The panel names the Marrow 4-door and its price; confirming leaves exactly $600, plays "Bought used car — $600", closes the panel, and spawns the car in the painted stall, enterable and drivable |
| EC14 | Drive up before buying, then try again after owning | An unowned driver sees "Used car lot — step out to buy" and is refused; after purchase the prompt reads "Owned car — Marrow 4-door" and a repeat purchase is refused; cash does not change |
| EC15 | Damage the owned car, save in slot 1, spend cash, then load | Ownership, paint, condition, and cash return; the car is back in its stall and remains repairable at the garage |
| EC16 | Save while driving the owned car, then load | The player restores on foot at the saved position, the car returns to the lot without a driver, and no duplicate car exists |
| EC17 | Load a save made before E4-2, or remove the `garage` block | The lot is empty, no owned car spawns, and loading does not error |
| EC18 | Review `docs/media/screenshot-carlot.png` | The lot sign, starting price, painted stall, and spawned car read at 1080p; report sign legibility |
| EC19 | Walk to the amber courier board on the east side of the plaza | Prompt reads "`E` — Start courier run ($200)"; the board and price are legible at 1080p |
| EC20 | Press `E` / gamepad X | A run starts with a blue drop marker, a "$200" toast, and a `Courier run — $200` objective naming the drop, distance, and countdown; cash does not change yet |
| EC21 | Press `E` again at the board while the parcel is held | "Deliver the parcel first" toast and denial cue; the drop and timer do not reroll or reset |
| EC22 | Reach the marked drop and press `E` within 3 m | Exactly $200 is added once, the completion cue/toast play, the marker and objective clear, and the board immediately offers another run with a different drop |
| EC23 | Start a run and let the timer reach zero; separately, start a run and die | Expiry shows "Courier run expired — no payout"; death drops the parcel; neither pays nor increments completed runs, and the board returns to idle |
| EC24 | Save during an active run, quit, and load | The same drop, remaining time, objective, and marker return; delivering pays once. A save without a `delivery` block loads with an idle board |
| EC25 | Review `docs/media/screenshot-courier.png` | The courier board, start prompt, and the untouched mission objective read at 1080p; report sign legibility |
| EC26 | Walk to the gold chop-shop shutter on the east sidewalk | Prompt reads "`E` — Start theft job ($350)"; the sign and price are legible at 1080p |
| EC27 | Press `E` / gamepad X | A gold Vulture GT spawns at a curb away from the lock-up, a gold marker and map blip follow it, and the objective shows the target, distance, and 240-second countdown |
| EC28 | Enter the marked car | The alarm sounds once, reports 25 heat to the current district, a toast warns about the police, and the objective switches to the lock-up distance |
| EC29 | Drive into the 7 m lock-up and press `E` | Exactly $350 is added once, the car leaves the scene, the marker/objective clear, and the shutter immediately offers another theft with a different curb |
| EC30 | Interact at the shutter while a theft is active, off the lock-up, or during a courier run | Duplicate, off-lock-up, and courier-run interactions are refused with the right toast and no payout; the courier board likewise refuses during a theft |
| EC31 | Let the timer expire, lose the target, and separately get knocked out | Each run ends with no payout and no completed-run count; the target disappears and the shutter returns to idle |
| EC32 | Save during an active theft, quit, and load; also load a save without the `theft` block | The same car, curb, timer, alarm, condition, objective, and marker return, and a hand-over still pays once; the legacy save leaves the shutter idle without errors |
| EC33 | Review `docs/media/screenshot-theft.png` | The chop-shop sign, shutter, marked car, target marker, and theft objective read at 1080p; report sign legibility |
| EC34 | Walk to the violet shakedown board on the west sidewalk | Prompt reads "`E` — Start shakedown ($300)"; the sign and price are legible at 1080p |
| EC35 | Press `E` / gamepad X | A debtor spawns on a sidewalk away from the board, a violet marker and map blip follow them, and the objective shows `Shakedown — $300`, the debtor distance, and the 150-second countdown |
| EC36 | Reach within 5 m and press `2` / gamepad right | The prompt reads "Draw the pistol", then "Aim at the debtor" after the pistol is drawn; the debtor faces the player and stays idle |
| EC37 | Hold aim (`RMB` / `LB`) inside 5 m | Pressure climbs toward 100% over three seconds and the objective shows the live percentage; lowering the aim or stepping outside 5 m lets it decay without cancelling the run |
| EC38 | Complete the hold | Exactly $300 is added once, the debtor leaves, the marker/objective clear, the board immediately offers another shakedown with a different debtor, and the toast warns that the police were called |
| EC39 | Fire a shot, hit the debtor, let the timer expire, and separately get knocked out | Each run ends with no payout and no completed-run count; shots, violence, and expiry increment the failed count, while a knockout does not |
| EC40 | Interact at the board while a shakedown is active, off the debtor, or during a courier/theft run | Duplicate, off-debtor, and courier/theft interactions are refused with the right toast and no payout; the courier and chop-shop boards likewise refuse during a shakedown |
| EC41 | Save during an active shakedown, quit, and load; also load a save without the `intimidation` block | The same debtor, timer, pressure, objective, and marker return, and the hold still pays once; the legacy save leaves the board idle without errors |
| EC42 | Review `docs/media/screenshot-intimidation.png` | The shakedown board, debtor, violet marker, draw-pistol prompt, and hold-at-gunpoint objective read at 1080p; report sign legibility |

### Contacts

| ID | Steps | Expected |
| --- | --- | --- |
| CO1 | Press `J` and choose the `CONTACTS` filter | Eight cards appear — Rosa (Fixer), Kade (Fence), Mara (Landlady), Nell (Bookkeeper), Hollis (Foreman), Wren (Rail Clerk), Sable (Broker), and Ivo (Concierge) — each with a trust score out of 100, tier, next-tier threshold, completed/failed counts, and the last recorded reason |
| CO2 | Deliver a parcel, hand over a stolen car, collect a debt, then finish a Mara contract, a Nell contract, a Hollis contract, a Wren contract, a Sable contract, and an Ivo contract | Rosa gains 4 trust per parcel, Kade gains 6 per car and 5 per debt, and each district contract credits its authored giver; a matching `LAST` reason appears on the right card, and the contract list stays exactly the mission plus three side jobs |
| CO3 | Let a parcel expire, lose a theft car, or fail a shakedown, then reopen the tab | The contact loses 2 trust and the failure count rises; the job's own failure toast is not replaced by a tier message |
| CO4 | Cross 20, 50, and 80 trust | The card and detail panel read `KNOWN`, `TRUSTED`, and `INNER CIRCLE`; a direct tier change shows "Rosa is now KNOWN" and a job-driven tier change is recorded in the notification log without replacing the payout toast |
| CO5 | Save with trust and counters, reset the contacts, then load; also load a save without a `contacts` block | The saved trust, completed/failed counts, and last reason return; the legacy save restores the authored starting trust and zero counters |
| CO6 | Run `world_test.tscn` and `economy_test.tscn` | 1,109 and 684 checks pass, including the contact book, tier math, live job-signal wiring, contacts tab, contract catalog progression, dialogue beats, branching approaches, and save round-trip |
| CO7 | Review the contacts tab at 1080p with keyboard and gamepad | Five filter buttons, eight cards, and the detail card fit without clipping; focus order reaches the cards; the map button is disabled for a contact because a person has no world marker |

### Phone

| ID | Steps | Expected |
| --- | --- | --- |
| PH1 | Press `P` during play, then `P` again | The phone opens over a paused, dimmed world with `CONTRACTS`, `JOBS`, `STORY`, `CONTACTS`, and `MESSAGES` tabs; the second press closes it and resumes |
| PH2 | Open `CONTRACTS` on a new run | Thirty contracts appear in order with giver, steps, pay, brief, and status; First Job is `ACTIVE`, the rest are `LOCKED`, and no `START CONTRACT` action is offered |
| PH3 | Complete First Job, reopen `CONTRACTS` | First Job reads `COMPLETE`, The Short Straw reads `AVAILABLE` with a `START CONTRACT` action, and later contracts stay `LOCKED` |
| PH4 | Press `START CONTRACT` on The Short Straw | The phone closes, the HUD switches to The Short Straw's first beat, and its marker and objective appear |
| PH5 | Open `JOBS` | Only the three side jobs appear with live status, distance, and pay; no row starts or accepts work |
| PH6 | Open `CONTACTS` | Rosa, Kade, Mara, Nell, Hollis, Wren, Sable, and Ivo appear with tier, trust bar, next threshold, lifetime completed/failed counts, and last reason |
| PH7 | Open `MESSAGES` after a job and a tier change | Notifications appear newest first with category colour and time; the newest message matches the HUD feed |
| PH8 | Press `M` or the `CITY MAP` button | The phone closes and the full map opens at the player; closing the map resumes play |
| PH9 | Try to open the phone over the pause menu, contract desk, shop, or map, and vice versa | Only one paused layer opens; the phone refuses to stack and never traps input |
| PH10 | Open the pause menu with a gamepad | A `PHONE` button appears beside the map and jobs buttons and opens the same device |
| PH11 | Save after starting The Short Straw, then load | The completed set keeps First Job, The Short Straw restores at its active step, and the phone marks it `ACTIVE` rather than offering a restart |
| PH12 | Launch `--screenshot=phone` | Contract cards with complete/available/locked states (First Job complete, The Short Straw available with START CONTRACT, Heavy Weather and The Quiet Part locked), the header reading 30 CONTRACTS · 8 CONTACTS · 3 MESSAGES, the five tabs, and the city-map and close actions read at 1920×1080 |
| PH13 | Open `STORY` on a new run, then after each chapter close | The tab shows the act title, tagline, summary, reward line, three chapter cards with ACTIVE/COMPLETE/LOCKED status and beat counts, and the latest narrator thread on the active chapter |
| PH14 | Finish Closing Book, then reopen `STORY` | All three chapters read `COMPLETE`, the reward line reads `REWARD $2,500 · CLAIMED`, and an `EPILOGUE` card shows the closing narration |

### Vehicles

| ID | Steps | Expected |
| --- | --- | --- |
| V1 | Walk to a car, press F | Player enters; visual hidden; camera follows car |
| V2 | Hold W | Car pulls through first, second, and third, the engine note follows RPM, and it settles near 79 km/h |
| V3 | Hold S | Car brakes hard, then engages reverse once stopped; reverse tops out around 25 km/h |
| V4 | Steer at speed | Steering lock tightens as speed rises; the car corners with a small readable slip angle and does not snap |
| V4d | Drive at 25 km/h and turn into a cross street, then reverse with left lock | The car turns inside the lane without clipping the curb; in reverse the nose swings right while the rear swings left, and the reverse cap holds |
| V4e | Enter and leave a car while watching the bottom hint line | It swaps to W/S throttle, A/D steer, Space handbrake, and F exit while driving, then returns to the on-foot verbs on exit |
| V4a | Hold Space while steering at speed | The rear steps out, the car rotates further than a grip corner, yaw stays inside the stability clamp, and releasing Space lets the tyres recover |
| V4b | Drive over a curb, a speed hump, and the driveway ramp in the chase camera | Each wheel follows the contact, the body heaves and pitches over the lip, and the collision shape stays stable |
| V4c | Brake from 15 m/s on a dry road, then repeat in heavy rain | Wet braking needs visibly more distance; hard cornering at speed understeers rather than gripping and spinning |
| V5 | Press F while driving | Player exits at the left side; camera returns |
| V6 | Exit near a building | Player does not spawn inside geometry |
| V7 | Enter with E pressed | No interaction conflict (E drives missions and walk-up services, not vehicle entry) |
| V8 | Drive into oncoming traffic | Both cars take a closing-speed shunt, push apart, and take panel damage; an off-centre hit spins the nose briefly; sparks and the crash cue play without clipping or double damage |
| V9 | Stand in a traffic lane ahead of a car | The car does not pre-brake; it hits, knocks the player back, and reduces health |
| V10 | Watch traffic cross and turn at intersections | Cars follow their lane, take turns, and reserve each intersection; no overlap, no permanent jam |
| V11 | Walk from road onto a sidewalk | Player steps up 12 cm; feet rest on the slab; walls still block |
| V12 | Take repeated traffic hits until health reaches zero | Mission fails; the knockout screen fades in; after 2.2 s the player wakes on the safehouse sidewalk at full health, pays a medical bill of 10% of cash (capped at $500), and gets 2 s of grace; `R` retries the checkpoint |
| V13 | Ram another car or a wall at speed, then check the garage prompt | The collision removes condition (24 for a 20 m/s hit, capped at 28), the car still drives, and the garage quotes the scaled price |
| V13a | Hit the front-left corner at speed, then inspect the body and drive into the garage | Front and left zones take separate damage, paint-tinted dent patches appear on the struck panels, the headlight dims, and garage repair clears every patch, restores the lamps, and returns condition to 100 |
| V13b | Hold Space and steer at speed, then exit the car | Two curved black tyre trails follow the rear wheels, soft smoke puffs rise and fade in about 0.6 s, the chase camera widens and shakes on impact, and the marks stay on the road after exit |
| V14 | Drive from the west road at `(-27, 45)` through the marked service entrance to the garage and used-car lot | The car climbs the curb cut, the entrance sign and arrow read, no crash condition is applied, and the garage/lot prompts appear |
| V15 | Launch `--screenshot=vehicle_drive` | The sedan is caught mid-corner in daylight with the front wheels steered, the body rolling onto the suspension, and the chase camera behind it |
| V15a | Launch `--screenshot=vehicle_damage` and `--screenshot=vehicle_skid` | The damage shot shows the front and left panel dents; the skid shot shows two curved tyre trails with light smoke |
| V16 | Walk to the used-car lot and open the shop panel | Five rows appear: Marrow 4-door sedan first at $600, then Vesper GT coupe $3,200, Rook V8 muscle $4,500, Hauler van $2,400, and Wasp bike $900; each names its class/category, and rows the wallet cannot afford stay visible with a shortfall reason |
| V17 | Buy the Vesper GT with $10,000, then enter it | Exactly $3,200 leaves the wallet, the toast names Vesper GT and the price, a coupe spawns in the stall, and the driving HUD strip starts with `VESPER GT` above the body condition |
| V18 | Save while owning a coupe, then load; also load an older save whose garage block only has `marrow_4door` | The saved coupe returns to the lot with its class, paint, and condition; the legacy save loads a Marrow 4-door sedan |
| V19 | Drive each class in turn | Coupe accelerates past the sedan; muscle sits between sedan and coupe with its own body; van is slower, longer, and tougher; bike is quick, narrow, carries a rider, and its fork turns; every class has its own collision box, lamps, and suspension wheel counts (four, or two for the bike) |
| V20 | Hand a coupe, muscle car, van, and bike to the chop shop in turn | Payouts are $490, $530, $440, and $410; a sedan hand-over still pays $350, and the job log shows the scaled reward |
| V21 | Watch ambient traffic and parked street cars | Traffic is mostly sedans with occasional coupes, a muscle car, vans, and a rider on a bike; parked street cars include all five classes with matching bodies and collisions |
| V22 | Run `vehicle_class_test.tscn` | 374 checks pass; registry, prices, names, fallbacks, handling and damage scales, body layouts and procedural parked/driven rigs, HUD class naming, door/seat geometry, deterministic traffic and drivable class mixes, garage and car-lot class transactions and legacy saves, and theft payout scaling are covered |

### Mission

| ID | Steps | Expected |
| --- | --- | --- |
| J1 | Spawn, read HUD | Objective "First Job", distance visible |
| J2 | Walk within 3 m of pickup | Prompt "E — Pick up package" on keyboard, "X — Pick up package" on controller |
| J3 | Press E (or X/Square) | Marker disappears, toast, objective updates |
| J4 | Press E again | No duplicate collection, no error |
| J5 | Go to delivery, press E (or X/Square) | +$500, objective complete |
| J6 | Check cash | Started $250, now $750 |
| J7 | Press E after completion | Nothing happens |
| J8 | Reload from a save made at pickup | Pickup marker present, cash correct |
| J9 | Reload from a save made at delivery | Pickup gone, delivery marker present |
| J10 | Reload from a save after completion | No markers, objective complete |
| J11 | Edit a mission JSON title or prompt, relaunch | HUD reflects the change with no code edits |
| J12 | Break a definition (remove `steps`), relaunch | Console lists the validation errors; HUD shows failure text; no crash |
| J13 | Enter a vehicle on a `vehicle_required` step, then exit | Mission fails; reason names the vehicle; markers hide |
| J14 | Press `R` or D-pad Up after J13 | Player returns to the checkpoint with full health; the same step resumes |
| J15 | Wait for a `time_limit` step to expire, then press `R` | Failure appears; retry resets the timer at the checkpoint |
| J16 | Save during delivery, reload, die, press `R` | Delivery step and checkpoint restore; cash does not change on retry |
| J17 | Fail and retry repeatedly | Exactly one marker for the active step; reward pays at most once per completion |
| J18 | Press `R` after completion | Nothing happens; no extra cash, no marker |
| J19 | Start and complete a mission, then load the autosave | Autosave captures mission start and completion without overwriting a manual slot |
| J20 | Fail a mission, quit, relaunch, load the autosave | The last checkpoint and active step resume cleanly |

### Authored contracts

| ID | Steps | Expected |
| --- | --- | --- |
| CT1 | Launch a new run and open `CONTRACTS` | The catalog lists First Job, The Short Straw, Heavy Weather, The Quiet Part, Rain Check, Last Light, Rent Day, Thin Walls, Second Bell, Cold Wash, Paper Trail, Clock Out, Night Shift, Hot Lot, Stack Watch, Last Load, Waybill, Paper Cut, Freight Line, and Closing Book in that order; only First Job is active |
| CT2 | Complete First Job, then open `CONTRACTS` | First Job is complete, The Short Straw is available, and the remaining eighteen stay locked |
| CT3 | Start The Short Straw, then try to start another contract | The new contract becomes active; locked, active, failed, and complete entries have no start action |
| CT4 | Play The Short Straw's envelope beat, then leave the café counter | The counter reports 12 heat, the police respond in the district, and the escape beat opens with its own timer |
| CT5 | Reach the safehouse on The Short Straw's `arrive` beat | The step advances on entry without pressing `E`, the reward pays once, and Heavy Weather unlocks |
| CT6 | Start Heavy Weather, reach its lock-up step on foot | The prompt stays hidden and the step does not advance until the player is in a vehicle; exiting after entering fails the run |
| CT7 | Fail any catalog contract, then open the phone | The contract reads `FAILED` and cannot be restarted from the phone; the HUD `R` retry resumes its checkpoint |
| CT8 | Save with The Short Straw active, relaunch, load | The completed set and active contract restore; The Short Straw resumes on its saved step and First Job is not restarted |
| CT9 | Load a save made after First Job completion | First Job stays complete, The Short Straw stays available, and no finished contract is marked active |
| CT10 | Run `world_test.tscn` | 1,109 checks pass, including catalog order, unlock, start, refusal states, Lowline, Ash Row, Kilnworks, and Meridian anchors, the clock tower, the Kilnworks stack, the Meridian Spire, residential, industrial, and Meridian props, `arrive`/`heat` fields, dialogue beats, branching approaches, and save/load progression |
| CT11 | Reach any authored beat with a line | The speaker and text match the mission JSON above the interact prompt; the cue name is listed in the definition |
| CT12 | Save mid-contract, relaunch, load | No stale subtitle appears on load; the next authored beat shows its own line |
| CT13 | Play The Short Straw's counter beat, then its escape | The counter offers an inside drop (12 heat) or a kerb drop (4 heat); the escape objective switches between on foot (60 s) and by car (50 s), and either target advances |
| CT14 | Take Last Light's café-block escape | The branch runs through the west café kerb, shows its own line, and the safehouse final leg has a fresh 75 s timer; the direct approach still closes the contract in one leg |
| CT15 | Start Heavy Weather and reach the garage and walk-away beats | The objective switches between on foot and by car at each beat, while the lock-up leg still withholds its prompt outside a vehicle |
| CT16 | Complete Last Light and start Rent Day from the phone | Rent Day opens at the Ash Clock with Mara's line, the four Ash Row terrace anchors resolve to distinct homes, and completing the contract credits Mara rather than Rosa |
| CT17 | Play to Clock Out and complete the Ash Row arc | Clock Out closes the Ash Row arc, the satchel and buyer beats resolve at the clock and west terrace, and Nell receives the completion credit |
| CT18 | Run the five Ash Row branches (Rent Day hand-over, Thin Walls tail and press, Second Bell cut-off, Cold Wash doorstep, Paper Trail/Clock Out escape) | Each beat offers the authored inside/kerb, foot/car, or bench/kerb choice, and the tracked marker moves to the matching target |
| CT19 | Complete Clock Out and start Night Shift from the phone | Night Shift opens at the Kilnworks gate with Hollis's line, the warehouse and workshop anchors resolve to distinct industrial rooms, and completing the contract credits Hollis rather than Rosa |
| CT20 | Play the Kilnworks branches (Night Shift inside/kerb, Hot Lot north/west dock, Stack Watch east dock/kerb, Last Load bench/kerb, Waybill inside/kerb, Paper Cut north dock/kerb, Freight Line dock/yard, Closing Book inside/kerb) | Each beat offers its authored inside/kerb or dock-line choice, the tracked marker moves to the matching target, and every target sits in the industrial district |
| CT21 | Complete Closing Book | The Kilnworks arc closes, the ledger and gate beats resolve, Wren receives the completion credit, and Opening Bell unlocks next |
| CT22 | Play to Closing Bell and start Spare Key | Opening Bell opens at the Spire gate with Sable's line, the exchange, trading-floor, and concourse anchors resolve to distinct Meridian rooms, Closing Bell closes Sable's arc, and Spare Key opens at the concourse with Ivo's line |
| CT23 | Play the five Sable branches (Opening Bell desk/kerb, Margin Call floor/kerb, Quiet Tape desk/kerb, Short Position floor/kerb, Closing Bell desk/kerb) | Each beat offers its authored desk/kerb choice, the tracked marker moves to the matching target, and every target sits in Meridian |
| CT24 | Play the five Ivo branches (Spare Key desk/kerb, Service Lift floor/kerb, After Hours desk/kerb, Lost Property floor/kerb, Last Guest desk/kerb) | Each beat offers its authored desk/kerb choice, the tracked marker moves to the matching target, and every target sits in Meridian |
| CT25 | Complete Last Guest | The catalog closes at thirty contracts, the ledger, exchange, and concourse beats resolve, Ivo receives the completion credit, and the phone counts thirty contracts and eight contacts |

### Mission dialogue

| ID | Steps | Expected |
| --- | --- | --- |
| MD1 | Launch a new run | Rosa's opening line appears above the interact prompt, the objective stays visible, and the band fades after about 5.5 s |
| MD2 | Collect the package | The delivery beat replaces the line without stacking two subtitles; a beat with no line clears the band |
| MD3 | Complete First Job | Rosa's closing line appears in the dialogue band while the payout uses the toast slot |
| MD4 | Fail a contract, then press `R` | Failure clears the subtitle; retry does not replay the previous line |
| MD5 | Save mid-contract, relaunch, load | No stale subtitle appears; the next beat shows its own line |
| MD6 | Add `assets/audio/vo/rosa_first_job_start.wav`, then launch | The cue plays through the mission Voice player; removing the file returns to subtitle-only with no error |
| MD7 | Break a definition's `dialogue` (unknown `at`, duplicate `at`, empty speaker, bad cue) | The console lists the validation error and the mission does not start |

### Demo build (E5-8)

| ID | Steps | Expected |
| --- | --- | --- |
| DB1 | Run `tools/build_demo.sh` with the 4.7.2 templates installed | Linux, Windows, and macOS archives appear under `build/demo/<version>/` with `SHA256SUMS`; the script prints each size |
| DB2 | Launch the host-platform package from a path with spaces | The title screen loads (`[Title] Sodium ready`), New Game enters the city (`[Main] Sodium ready`), and the pause menu shows the same version as `project.godot` |
| DB3 | Inspect an archive | It contains the build, `LICENSE`, `CREDITS.md`, and `README.md`; no `tests/` scene, `test_run.json`, or `checkpoint_run.json` is present |
| DB4 | Launch an unsigned macOS or Windows package | Gatekeeper/SmartScreen warns once; the packaged README explains how to open it and does not claim the build is signed |
| DB5 | Run the `Demo build` workflow manually or push a `v*` tag | The workflow installs the editor and templates, exports all three presets, and uploads `sodium-demo` |
| DB6 | Bump `application/config/version`, rebuild | The archive names, packaged README, and pause-menu label all show the new version |

### Save/load

See [save-system.md](../03-technical/save-system.md) tests S1–S38. All must pass. The v1 migration
fixture is `game/tests/fixtures/saves/v1_savegame.json`. S34–S37 cover the `story` block, legacy
saves without it, the act 2 handoff, and restore guard ordering against
`MissionCatalog.prepare_load`; S38 covers the `police` wanted-state block and the calm fallback
for saves without it; S39–S41 cover title newest-save selection, the Continue startup-load guard
and restore ordering, and New Game leaving saves intact (shared Settings is S42).

### Performance

| ID | Scene | Expected |
| --- | --- | --- |
| P1 | Spawn on foot | 60 FPS at 1080p |
| P2 | Drive through centre | 60 FPS, no hitch > 33 ms |
| P3 | Look at skyline | 60 FPS |
| P4 | 30-minute session | No memory growth beyond 10% |
| P5 | Full map open, pan and zoom at 1080p | 60 FPS; no hitch when redrawing |

Record actual numbers in
[performance-budgets.md](../03-technical/performance-budgets.md).

## L4 — Soak test

Run for 30 minutes while alternating:

- Walk a full block perimeter.
- Drive the full map twice.
- Enter/exit vehicles 10 times.
- Complete the mission (if not already done).
- Defeat the training dummy with a full combo, throw it once, and block until the guard breaks.
- Save/load 5 times across different slots, and enter the safehouse twice.
- Open/close the map 10 times and pan/zoom each time.

Pass criteria: no crash, no script error spam, no stuck state, no progressive frame-time
degradation, no memory leak.

## L5 — Platform test

On a clean machine or account:

1. Clone the repo.
2. Install Godot 4.7.2.
3. Open `game/project.godot`.
4. Press F5.
5. Complete the mission and save/load.

For a packaged demo, run the DB1–DB6 checks above on each host platform: launch from a path with
spaces, confirm the version in the pause menu, complete First Job, start a second contract, and
save/load. The archives are unsigned, so record the Gatekeeper/SmartScreen warning as expected.

For exported builds, also test:

- Launch from a path with spaces and non-ASCII characters.
- Window resize and fullscreen.
- Alt-tab and refocus.
- No editor installed.

## Regression suite

Maintain a list of fixed bugs with their reproduction steps. Before a release, re-run each. Add a
regression entry for every bug that reaches `main`.

| ID | Regression | Last verified |
| --- | --- | --- |
| — | — | — |

## Test data

- Fresh save: delete `user://saves/`, `savegame.json`, and `savegame.json.migrated`.
- Guided-start profile: delete `user://guided_start.json` to re-arm the coach on the next New Game;
  it is outside the save slots, so deleting saves does not reset it.
- Completed save: complete the mission, save a manual slot.
- Mid-mission save: collect the package, save a manual slot.
- Migrated save: copy `game/tests/fixtures/saves/v1_savegame.json` to `user://savegame.json`, relaunch.
- Corrupt save: truncate a slot JSON manually for S6; keep its `.bak` to test recovery.
- Interrupted write: simulate with the smoke test hook; do not hand-edit a real slot.
- Low-spec test: cap FPS or use a lower-end machine for P1–P3.

## Reporting

- Log bugs as GitHub issues with the bug template.
- Include: build/commit, OS, steps, expected, actual, screenshot/video, console log.
- Severity and priority per [bug-triage.md](bug-triage.md).
- Do not log the same bug twice; search first.
