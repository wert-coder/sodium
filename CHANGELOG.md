# Changelog

All notable changes to Sodium are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/). While the game is pre-1.0, minor versions may break
save compatibility; migrations are documented in `docs/03-technical/save-system.md`.

## [Unreleased]

### Added

- Accessibility options (presentation step 5): a new `AccessibilitySettings` autoload persists
  subtitle size (`1.0–1.5`, 100/125/150% steps), solid subtitles, colour-blind cues, and reduced
  motion in `user://accessibility_settings.json`, separate from save slots, with a 0.4 s debounce
  and a `changed(key, value)` signal. The shared `SettingsPanel` gains a compact `ACCESSIBILITY`
  card (subtitle size slider, Solid subtitles, Colour-blind cues, Reduce motion) used by both the
  title modal and pause menu; Reset restores these defaults alongside audio and camera, and
  `PauseMenu` re-exposes the controls as aliases. `HudFeed` scales the dialogue text and speaker
  type and grows the subtitle band upward from its fixed bottom edge; solid subtitles raise its
  backing to full alpha. `HudStatus` switches the district heat ramp to
  blue/yellow/orange/magenta and `HudVitals` switches health to blue/yellow/vermillion (with a
  yellow critical readout) when colour-blind cues are on, while state names and numeric health
  remain the primary cues. `CameraRig` drops impact shake, body lean, and driving slip roll under
  reduced motion while keeping aiming recoil and FOV; `HudDamage` keeps its flash timing but
  softens brightness to 0.35. Defaults and gameplay are unchanged. A new 58-check
  `accessibility_test` suite joins CI. See ADR-0013.
- HUD composition split (presentation step 4): `game/scripts/ui/hud.gd` is now a composition
  facade over ten focused `Control` widgets — `hud_status.gd` (wallet, heat, story
  strip), `hud_clock.gd` (clock, weather, view), `hud_objective.gd` (objective card and its
  `PromptManager`), `hud_interaction.gd` (prompt, its `PromptManager`, controls hint),
  `hud_vitals.gd` (condition and health), `hud_vehicle.gd` (speed, body strip, radio),
  `hud_combat.gd` (target, weapon/ammo, reticle, hitmarker), `hud_feed.gd` (dialogue and toast),
  `hud_damage.gd` (incoming-fire/crash flash), and `hud_death.gd` (knockout/busted overlay).
  Every existing public field, method, constant, and test hook remains on `HUD` as an alias or
  forward; `hud.prompt_manager` and `hud.objective_manager` still reference the managers now
  owned by the interaction and objective widgets. Anchors, offsets, styles, strings, timers,
  signal wiring, and the first toast-width fit are unchanged, so layout and behaviour stay
  identical. A new 181-check `hud_test` suite joins CI and covers widget composition, facade
  aliases, manager ownership, every panel, device glyphs, radio/driving, combat feedback,
  toasts/dialogue, and the death fade; all existing suite counts are unchanged. See ADR-0012.
- Prompt priority manager (presentation step 3): `game/scripts/ui/prompt_manager.gd` centralizes
  the HUD's bottom-centre prompt and objective-card arbitration behind explicit tiers instead of
  dictionary insertion order. Context (street furniture and vehicle hints) sits below activity
  (shops, boards, and side jobs), which sits below critical (mission failure and retry); the
  mission's own step text remains the base fallback. Equal tiers keep the most recently registered
  source, a source updating its own text keeps its place, and freed owners are pruned before every
  read. `HUD.set_prompt_override()` and `set_objective_override()` gain an optional priority
  argument and delegate to the manager; `MissionManager` raises failure text and the retry prompt
  to critical and releases both on retry, completion, start, and load, so a nearby shop or an
  active courier, theft, or shakedown run can no longer hide how to recover. `StreetInteractor`
  uses the context tier. A new 85-check `prompt_manager_test` suite joins CI and covers the
  manager, HUD glyph re-rendering, and a real game scene where failure outranks an ammo counter
  and active courier run, survives a failed-save load, and releases both on retry; title stays at 82, guided start at 76, smoke at 551, and every other
  suite is unchanged. See ADR-0011.
- Guided start for New Game (presentation step 2): `game/scripts/ui/guided_start.gd` adds a
  one-time, non-blocking first-run coach shown only when the title's New Game starts a session.
  Its card sits top-centre below the clock on layer 9 (under the HUD), ignores the mouse, takes
  no focus, never pauses the tree, and observes rather than changes the player and First Job.
  Five steps advance from real play: Move (4 m of travel), Look (camera yaw or pitch), Sprint
  (real sprint input above jog speed), First Job pickup (the real mission leaving `pickup`), and
  Take a car (entering any car, or finishing the job on foot). Instructions use `InputGlyphs`
  so glyphs follow the active device (`{move}`, `{look}`, `{sprint}`, `{interact}`,
  `{enter_vehicle}`), and `skip_guide` (Backspace, B, or Circle) closes the coach at once and
  consumes only that input. Completion or a skip is stored in `user://guided_start.json` outside
  the save slots, so Continue, captures, demos, tests, and later New Game sessions stay quiet.
  `SaveManager.begin_new_game()` sets a `new_game_start_pending` session handoff that Continue,
  `load_game()`, and direct scene loads clear or never set; `main.gd` consumes it once after
  wiring. `skip_guide` joins `InputSetup` and `InputGlyphs`; `--screenshot=guided_start` adds
  `screenshot-guided-start.png` to the media set. A new 76-check `guided_start_test` suite joins
  CI; title stays at 82, smoke at 551, and every other suite is unchanged. See ADR-0010.
- Title screen and shared settings (presentation step 1): `game/scenes/title.tscn` is now the
  project entry scene, with New Game, Continue, Settings, and Quit over an original procedural
  night skyline drawn from geometry. Continue uses the newest readable save across the autosave
  slot and manual slots 1–3 by `saved_at_unix` (a timestamp tie prefers the manual slot, corrupt
  slots are ignored), stays disabled with "No saved game yet — start a new one." when none
  exists, and restores the chosen slot only after the game scene has wired its systems. A
  startup-load guard in `SaveManager` suppresses autosave during that construction so the
  mission-start autosave cannot overwrite the save being loaded; `begin_new_game()` resets
  session counters without deleting any slot. The pause menu's audio and camera controls are
  extracted into a shared `SettingsPanel` (plus `UIStyle.menu_button()`) reused by the title's
  modal; the existing `PauseMenu` fields still point at the same controls. Title and pause hints
  follow the active input device (`menu_accept`/`menu_back` glyphs added), and the Settings modal
  traps keyboard/controller focus until closed. `--screenshot=title` joins the media set with
  `screenshot-title.png` beside a refreshed `pause` capture; the screenshot, demo, and perf tools
  load the game scene explicitly instead of assuming the entry scene. A new 82-check
  `title_test` suite joins CI; smoke stays at 551, radio at 131, and the remaining suites are
  unchanged.
- Story act 2 and pursuit pass (E6-6): `game/data/story/act2.json` adds *The Collateral*, a
  three-chapter act over Meridian's ten contracts — The Opening Position (closes on Quiet Tape),
  The Short Side (closes on After Hours), and The Last Guest (closes on Last Guest) — with sixteen
  narrated beats, an epilogue, seventeen logical VO cue hooks with silent-subtitle fallback, and a
  $4,000 completion reward. `StoryDirector` now loads both acts in order (`ACT_PATHS`), flattens
  their chapters with per-act ownership, closes and pays the outgoing act (epilogue, reward, and
  `act_completed`) before opening the next act's first chapter, emits `story_completed` only after
  the final act, and saves and restores per-act state (`act_index`, `story_complete`, `acts`);
  saves written before act 2 reconcile silently so a completed act 1 opens act 2 at chapter one
  with no replay or second payout. The phone `STORY` tab renders one card per act with active,
  complete, or locked state and each act's own chapters. The pursuit pass adds `PoliceCruiser.try_pit()`
  and a director PIT tick: a wanted or lockdown cruiser behind the suspect car with a 2 m/s speed
  advantage and a rear-quarter offset between 2 and 9 m yaws the suspect car with crash feedback,
  on a 6 s per-cruiser cooldown. `PoliceDirector` also takes compliant suspects in: wanted on foot,
  unarmed, nearly stationary, and within 2.6 m of an active officer for a continuous 1.5 s triggers
  an arrest that clears heat, charges 15% of cash on hand capped at $750, emits `player_arrested`,
  and increments the arrest counter. The new `ArrestPenalty` node returns the player to the
  safehouse sidewalk with health and inventory intact, flashes the `BUSTED` overlay with its own
  release line, posts the fine toast, and autosaves; `MissionManager` and the courier, theft, and
  shakedown jobs fail or cancel on arrest. Saves gain a `police` block (five-district heat,
  district, crimes, arrests, PITs) that restores heat on load after clearing any live chase and
  reopens the response; older saves load calm. The police suite grows from 256 to 313 checks, story
  from 249 to 347, and the `arrest` capture joins the media set beside a refreshed `story` capture
  showing the act 1 epilogue handing off to act 2.
- Meridian fourth district and ten missions (E6-5): the north-east belt now displays `MERIDIAN`
  on the HUD, map, and police panel. Its forced plaza at block `(20, 12)` replaces the fountain
  with the 168 m **Meridian Spire** — three stepped glass tiers, horizontal floor bands, corner
  fins, a lit entrance canopy, a neon crown, and a mast with a beacon — with one coarse collision
  box. Meridian has its own cool glass/steel/teal palette, curtain-wall tower and annex/twin
  massing, denser window grid, and corporate neon. The street kit adds 46 clipped planter boxes,
  23 illuminated directory totems, and 69 steel bollards in 23 clusters, all at least 0.65 m off
  the walking line. Blocks `(19, 12)`, `(21, 12)`, and `(20, 13)` are forced to the exchange
  reception, open trading floor, and transit concourse, each with an authored interior layout;
  the concourse adds an information desk and a `concierge` work service. The forced-interior path
  replaces the industrial-only override with an archetype/layout dictionary while keeping legacy
  districts on their historical style and RNG draw order, so earlier districts are unchanged.
  Sable the broker (6 trust) and Ivo the concierge (8 trust) join the contact book at eight
  contacts. Ten contracts — Opening Bell, Margin Call, Quiet Tape, Short Position, and Closing
  Bell from Sable, then Spare Key, Service Lift, After Hours, Lost Property, and Last Guest from
  Ivo — extend the catalog to thirty, each with a desk/kerb branch, six dialogue lines with
  lowercase VO cues, and a safehouse close. The city now generates 3,289 buildings, 577 enterable
  frontages, and 12 upper floors; the world suite grew from 990 to 1,109 checks and police from
  254 to 256, story stays at 249, and smoke at 551. A `meridian` capture joins the media set and
  the `phone` capture is refreshed for thirty contracts and eight contacts.
- Story act 1 and second radio station (E6-4): `game/data/story/act1.json` adds *The Clearing
  House*, a three-chapter act over the twenty-contract catalog — First Mile (Lowline, closes on
  Last Light), The Rent Roll (Ash Row, closes on Clock Out), and The Closing Book (Kilnworks,
  closes on Closing Book) — with fifteen narrated beats, an epilogue, logical VO cue hooks with
  silent-subtitle fallback, and a $2,500 completion reward. `StoryDirector` validates the act,
  tracks chapters and fired beats, listens to `mission_started`/`mission_completed`, queues
  narration behind the HUD dialogue band so contract lines are never overwritten, publishes story
  notifications under a new `STORY` category, and pays the reward once. The HUD gains an act and
  chapter strip, the phone gains a fifth `STORY` tab showing the act card, chapter status, beat
  progress, latest thread, reward state, and epilogue, and saves gain a `story` block; saves
  written before the story layer derive chapter state from completed contracts without replaying
  narration or paying an old reward. The car radio gains **KILN FM 101.9** ("Furnace shift") with
  an original ident and three generated tracks (*Slag & Steam*, *Gatehouse Static*, *Stack
  Light*). `Y` / D-pad Left cycles stations while driving, per-station track and resume position
  are remembered across cars, power stays locked across cars, and the pause control card lists
  the station row. Radio remains session-only. The radio suite grew from 72 to 131 checks, a new
  249-check `story_test` acceptance suite and CI step cover the act, and `story`, `radio`, and
  `radio_kiln` captures join the refreshed `phone` screenshot; smoke stays at 551 and world at
  990.
- Kilnworks third district (E6-3): the east and south rail belt now displays `KILNWORKS` on the
  HUD, map, and police panel. Its forced plaza at block `(25, 16)` replaces the fountain with a
  68 m brick stack — square plinth and stone cap, tapered shaft with three stone bands, a metal
  crown and emissive ember throat, two shorter flues, and a brick boiler house with a slate roof
  and three dark windows — with cylinder and box collision. The industrial street style adds 705
  oil drums, 470 pallet stacks, and 235 tyre stacks, all at least 0.65 m off the walking line and
  batched into shared cylinder and board draws with coarse collision. Blocks `(24, 16)` and
  `(25, 17)` are forced to a warehouse and a workshop, each with a new `industrial` interior
  (steel racking, roller door, and painted walk line; bench, pegboard, lockers, parts shelves, and
  drums). The gate, north, kerb, front-room, front-room kerb, and four compass loading-bay anchors
  resolve from the generated city. Hollis the foreman (9 trust) and Wren the rail clerk (7 trust)
  join the contact book at six contacts. Eight contracts — Night Shift, Hot Lot, Stack Watch, and
  Last Load from Hollis, then Waybill, Paper Cut, Freight Line, and Closing Book from Wren —
  extend the catalog to twenty, each with two approaches, start/beat/complete dialogue, and VO
  cues. The city now generates 3,280 buildings, 576 enterable frontages, and 11 upper floors; the
  world suite grew from 878 to 990 checks, police stays at 254, smoke at 551, and a `kilnworks`
  capture joins the media set.
- City layout overhaul (E6-3 prerequisite): the uniform 40 m block / 14 m road grid is replaced by
  authored per-axis block-centre, block-width, road-centre, and road-width tables. Blocks now run
  34–47 m and roads 9.5–21.5 m, tiling exactly from −830 m to +830 m while the 31 × 31 indexing API
  and every pinned slice anchor stay fixed. District membership moved from radius rings to a
  spatial table (153 downtown, 199 commercial, 374 residential, 235 industrial blocks). Building
  massing now follows typology: downtown towers with rear annexes, commercial perimeter walls
  around service courts, residential rowhouse terraces, and industrial sheds with yards. The city
  generates 3,281 buildings, 574 enterable frontages, and 11 upper floors (7 mixed-use apartments
  above shops, 4 office workrooms). Street props now total 199 poster columns, 772 news boxes, 573
  bike racks, 573 cabinets, 748 wheelie bins, 374 notice boards, 374 post boxes, and 53 sandwich
  boards. Traffic lane offsets scale with carriageway width
  (`clamp(width × 0.214, 2.5, 3.3)`), the sidewalk graph rebuilt to 3,844 nodes / 7,444 edges /
  3,600 crossings, and the map, signals, police mapping, ambient events, and screenshot framing
  follow the per-axis roads. The 60 s streaming sweep passes with 0 visible misses, 7.80 ms build
  p95, 6.88 ms streaming p95, and 540.4 MB peak static memory; smoke stays at 551 checks, world at
  878, and police at 254.
- Vehicle classes and bikes (E6-2): `VehicleClass` registers five drivable classes — sedan ($600,
  Marrow 4-door), coupe ($3,200, Vesper GT), muscle ($4,500, Rook V8), van ($2,400, Hauler), and
  motorbike ($900, Wasp) — with top speed, power, brake, grip, steering, damage-taken, and theft
  payout modifiers. The sedan keeps every legacy stat and save contract; unknown classes and old
  saves resolve to the sedan. `VehicleBody` builds original procedural coupe, muscle, van, and bike
  bodies with class collision boxes, wheel layouts, lamps, plates, rider, and a turning bike fork;
  `Car` and `TrafficCar` build class-aware parked and driven visuals, and `VehicleDynamics` accepts
  grip and steering scales. The eight street cars now cover all five classes and the 48-car
  ambient fleet follows a deterministic 20-slot mix. The garage stores one owned vehicle of any
  class with a `class` save key and maps legacy `vehicle_id` values back to their class; the used-car
  lot sells all five classes in a five-row shop panel with the sedan row first. Driving HUD names
  the class beside the body condition, entry/exit geometry follows each class's ride height and
  width, and chop-shop hand-overs scale from the class theft bonus ($350–$530). Adds the 374-check
  `vehicle_class_test` acceptance suite and CI step.
- Ash Row second district (E6-1): the residential ring now displays `ASH ROW` on the HUD, map, and
  police panel. Its fixed central plaza at block `(6, 16)` replaces the fountain with a 43.5 m
  freestanding Ash Clock tower — brick plinth and shaft, stone lower and upper cornices, four
  corner pinnacles, four emissive cream clock faces with metal rims and hands, a pyramidal slate
  roof, a finial, and one solid 8.4 m collision box. The plaza keeps its paving, crossed paths,
  trees, benches, and planters, and the three `ash_clock*` anchors resolve to its paving, north
  bench, and kerb. The residential kerb kit adds one news box, one bike rack, one utility cabinet,
  two wheelie bins, one notice board, and one post box per block, all at least 0.65 m off the
  sidewalk walking line, batched into the existing welded and per-instance-colour prop draws with
  coarse collision boxes. Four `home_ash_row_{west,east,north,south}` anchors (and `_kerb`
  variants) select distinct terraces by dominant axis around the clock. The world suite grew from
  792 to 878 checks, police from 253 to 254, and an `ash_clock` capture documents the district.
- Ash Row contracts and contacts (E6-1): the catalog grows from six to twelve with Rent Day, Thin
  Walls, Second Bell (Mara), Cold Wash, Paper Trail, and Clock Out (Nell). Each contract has at
  least two steps, a branching beat (inside/kerb, foot/car, bench/kerb, or doorstep), start/beat/
  complete dialogue, and a logical VO cue per line. `MissionDefinition` gains a validated `giver`
  field, and `ContactBook` maps it to the matching contact on completion instead of always
  crediting Rosa; existing contracts now name Rosa or Kade explicitly. Mara (landlady, 10 trust)
  and Nell (bookkeeper, 6 trust) join the contact book, phone, and contract desk, and a blank load
  restores all four authored trust values. The version is now `0.6.0-dev`.
- Lowline street prop kit (E5-1): the commercial ring now plans a wider set of curbside props —
  one poster column with a coloured band and steel cap, a pair of coloured newspaper boxes, a bike
  rack holding two parked bikes, a vented utility cabinet, and up to two chalk-lined sandwich
  boards by shop doors. `DISTRICT_PROP_STYLE` holds the counts and palettes so another district
  can adopt the kit without code changes. Placement runs on its own seeded RNG after the shared
  furniture; the poster column picks the block edge and the shared fixtures try it first, so most
  blocks read as one street hub, while the block RNG draw count and the city layout digests stay
  unchanged. The kit places 185 poster columns, 370 newspaper boxes, 185 bike racks, 185
  cabinets, and 114 sandwich boards city-wide, at least 0.65 m off the sidewalk walking line,
  batched into the existing welded and per-instance-colour prop draws with coarse collision boxes.
  The world suite grew from 786 to 792 checks, and a `street_props` capture documents the kit.
- Lowline interiors and landmark (E5-1): a deterministic slice of the commercial ring's market
  frontages becomes a nightclub (underlit bar, back-bar bottle row, dance floor, DJ booth and
  speaker towers, booth seating) or a hotel lobby (reception desk and bell, key cubbies, luggage
  cart, waiting bench, plant, elevator), chosen from the stored interior seed so the city layout
  is unchanged. The fixed landmark tower gains two 14 m lit boards on its first tier — gold facing
  south, teal facing west — each with a neon underline, plus a four-band neon crown. The club bar
  is a coffee service and the full map marks it with the other interior services. The world suite
  grew from 783 to 786 checks, and new `interior_club`, `interior_hotel`, and `landmark` captures
  document the work.
- Demo build pipeline (E5-8): `game/export_presets.cfg` exports Linux x86_64, Windows x86_64, and
  a universal macOS app from one project, excluding test scenes and fixtures. `tools/build_demo.sh`
  reads the project version, renders the player README, bundles `LICENSE` and the new `CREDITS.md`,
  writes three archives plus `SHA256SUMS`, and supports single-platform builds. The manual/tag
  `demo-build.yml` workflow downloads the Godot 4.7.2 templates and uploads the archives. The pause
  menu now shows the build version, and the smoke suite grew from 549 to 551 checks to cover it.
  Packages are unsigned; signing, notarisation, and platform smoke launches remain release-time
  work.
- Mission dialogue (E5-2 follow-up): every authored contract now carries contact dialogue at its
  opening, key beats, and close. `MissionDefinition` parses and validates a `dialogue` array
  (`at`, `speaker`, `text`, optional `voice`); unknown beats, duplicate lines, empty text, and
  malformed cues are rejected. `MissionManager` emits `dialogue_line` when a beat opens, shows a
  subtitle band above the interact prompt, and tries the cue at `assets/audio/vo/<cue>.wav` or
  `.ogg`; a missing recording leaves the subtitle and never errors. A beat with no line clears the
  band, failure and save load clear it too, and loading a save never replays an old beat. The world
  suite grew from 736 to 757 checks with schema, HUD, beat emission, cue-path, and clear-on-load
  coverage. Recorded VO and branching approaches remain.
- Six authored missions (E5-2): the phone's new `CONTRACTS` tab lists **First Job**, **The Short
  Straw**, **Heavy Weather**, **The Quiet Part**, **Rain Check**, and **Last Light** in a fixed
  order. Finishing a contract records it and unlocks the next; a locked, active, failed, or
  completed contract cannot be restarted, and a failed contract still retries from the HUD. A
  `MissionCatalog` owns the unlock and completion set while `MissionManager` keeps the live step,
  timer, checkpoint, markers, failure, retry, and payout. The five new contracts use named office,
  market, boutique, and café anchors, real step timers, a vehicle leg that refuses to advance on
  foot, and heat reports through `PoliceDirector.report_crime()`; escape beats use a new `arrive`
  step field, and `heat` is applied once when its step closes. The catalog saves separately as a
  `missions` block, restores the completed set and active contract before the runner applies its
  checkpoint, and reconciles a finished contract so a completed run is never reactivated. Older
  saves without the block still load. The phone now opens on `CONTRACTS`, while `JOBS` is the three
  repeatable side jobs; the phone still never accepts a side job or moves money by itself. The
  world suite grew from 621 to 736 checks with catalog order, unlock, start, refusal, anchor,
  `arrive`/`heat`, and save/load progression coverage, and the phone screenshot was refreshed.
- Phone UI (E5-6): `P` opens a paused phone over the live session with `JOBS`, `CONTACTS`, and
  `MESSAGES` tabs and a city-map shortcut. Jobs reuse the contract desk's mission and three side-job
  entries with live status, distance, and pay; contacts show Rosa and Kade's tier, trust bar, next
  threshold, lifetime counts, and last reason; messages list the notification feed newest first
  with category colour and time. The phone is read-only — it never accepts work, pays money, or
  starts a run — and refuses to stack on the pause menu, contract desk, shop, or map. The pause
  menu exposes it for controller users, `M` closes it into the full map, and `Esc` or `P` returns
  to play. The world suite grew from 592 to 621 checks with tab, data, modal, map-shortcut, and
  pause-menu coverage; a `phone` screenshot and docs are included.
- Two contacts and relationship state (E5-3): Rosa the fixer and Kade the fence now remember how
  the player works. Rosa starts at 12 trust and gains 4 per delivered parcel and 10 per completed
  mission, losing 2 when a parcel expires. Kade starts at 8 and gains 6 per car handed to the chop
  shop and 5 per collected debt, losing 2 for an expiry, a shot, a beaten debtor, or a lost run.
  Trust clamps to 0–100 and reads as `STRANGER`, `KNOWN` (20), `TRUSTED` (50), or `INNER CIRCLE`
  (80). A new `ContactBook` node listens to the existing mission and side-job signals, so it never
  polls a run, pays money, or starts work. The contract desk gains a `CONTACTS` tab with two cards
  and a detail panel showing role, score, the next threshold, lifetime completed/failed counts,
  and the last reason the score moved. A tier reached during a job is written to the notification
  log without replacing that job's payout or failure toast; a direct change still flashes. Trust
  saves as a `contacts` block, and a save without one restores both authored starting scores. The
  economy suite grew from 650 to 683 checks with real signal accumulation, clamping, tier math,
  log-versus-toast behavior, and contact save/load; the world suite grew from 536 to 586 with the
  book, live signals, and the contacts tab.
- Shop menus and shop map icons (E5-4): walking up to a counter and pressing `E` now opens a
  paused panel instead of buying immediately. The panel lists current cash and one row per action
  with its price: `BUY 24-ROUND BOX`, the garage's repair, repaint, or $150 wreck recovery, and the
  used-car lot's Marrow 4-door. Disabled rows stay visible with the reason, so a full reserve, a
  clean car, or a short wallet explains itself before the player commits. The ammo row gains a box
  stepper capped by free reserve room and on-hand cash, and its total scales with the count before
  one atomic charge. A successful sale keeps the panel open while another action remains and
  closes it when the service is sold out. The panel pauses the tree, releases the mouse, and
  refuses to stack over the pause menu or contract desk; `Esc` leaves. The minimap now draws gold
  round ammo, blue garage-bay, and orange sedan glyphs for shops inside its window, and the full
  map always shows all three with legend entries, so the plaza services are findable from the map.
  The economy suite grew from 586 to 650 checks with panel open/close and pause coverage, per-shop
  rows and disabled reasons, multi-box totals and caps, recovery through the panel, and unknown-row
  refusal; smoke grew to 541 with map-glyph projection checks.
- Traffic crash reactions (E4-9): every car now resolves car-to-car contact from its closing
  speed along the contact normal. A pair only reacts at 5 m/s, so two cars travelling together do
  not damage each other, while a head-on carries the sum of both speeds. The first body to reach
  the post-move check damages the panel at the contact point on both cars, applies opposite
  separation impulses capped at 7 m/s, and adds a yaw kick from the contact lever, capped at
  2.2 rad/s; a square hit does not spin, a corner hit does. Both cars share the existing 0.7 s
  crash cooldown, three short-lived sparks mark the contact, and the crash mix is positional for
  an ambient shunt and non-positional when the player is involved. A hit player car loses throttle
  for a 0.30–1.05 s stun while steering and brakes stay live. A hit traffic car releases its
  intersection reservation and detour, coasts out of the spin, then resumes routing; a driverless
  parked car takes the same crash-coast path when shoved. Recycled traffic returns repaired, so
  ambient shunt damage stays session-only. The damage suite grew from 143 to 189 checks with pure
  closing-speed/push/stun/spin maths, a live two-car shunt, spark and shared-cooldown checks,
  driverless recovery, and cap coverage.
- Vehicle damage and recovery (E4-8): body condition now changes how a car drives instead of
  only how it looks. Below 62% the engine loses power toward a 55% floor, below 70% top speed
  falls toward 70%, below 55% the service brakes weaken toward 70%, and uneven side-panel damage
  pulls the steering toward the bent corner. Light steam starts at 46% and thickens into a dark
  bonnet plume below 22%; a hit of 8+ damage at 26% or lower can cut the engine, which coasts,
  steers, and brakes for a 2.4 s automatic restart with a stall and crank cue. The HUD body strip
  reports `STEAMING`, `SMOKING`, or `STALLED` beside the worst panel, and the stall posts one
  self-resolving notice. Rocker-panel and crash dents still drive the existing paint-tinted patch
  and lamp wear. Owned-car saves now include all four panel totals and a wreck flag, so a reload
  rebuilds the dents and a burnt shell does not respawn undrivable at the lot. A wrecked owned car
  can be reported on foot at the garage for the maximum $150 recovery, which removes the shell and
  returns a clean car to the lot. Two deterministic one-shots (`engine_stall`, `engine_restart`)
  join the generated audio set, and the engine loop can be silenced without stopping the tyre
  beds. A new damage suite and CI step cover the pure wear curves, live power/brake
  scaling, smoke, stall/cooldown/restart, HUD states, audio assets, panel repair, recovery,
  and damage persistence.
- Car radio (E4-7): every enterable car now starts on one original station, SODIUM FM 88.4, with a
  five-second tuning ident and three synthesized tracks (*Lowline Nights*, *Meridian Glass*, *Ash
  Row Rain*). The music is rendered deterministically by `tools/generate_audio.py` at 22.05 kHz
  mono, so no licensed or placeholder third-party song enters the build. Entering a car starts the
  station through `Vehicle.set_driver`, exiting stops it and remembers the track and position, and
  a later car resumes there. The stereo is a driven-car-only switch (`T` / D-pad Right): power and
  position hold across cars for the session, the firearm controller ignores weapon switching while
  driving so D-pad Right stays unambiguous, and a finished track plays the station ident before the
  next song. A dim HUD line names the station and current track above the body strip, `88.4` and
  the song update on track changes, and `RADIO OFF` shows the power state. The pause menu gains a
  Radio slider on the Radio bus, and the station pauses with the engine loops under the pause
  menu, map, and job log. Radio state is session-only and never enters a save. A new 72-check radio
  suite and CI step cover the registry, generated audio, bus/send, enter/exit and resume, power
  persistence, sequencing and wrap, HUD, pause, slider, save exclusion, and death cleanup. A
  `--screenshot=radio` capture documents the readout and driving hint.
- Ambient street events (E4-6): one street race, mugging, or kerbed breakdown now plays at a time
  near the player without becoming a job. A seeded scheduler picks by hour and weather (muggings by
  day, races at night, more breakdowns in rain) every 48–112 s, stages 24–84 m ahead on the
  sidewalk or road the player faces, never repeats the previous family, and never writes save state
  or a HUD marker. The race launches two scripted cars down a clear 120 m lane with a horn and tyre
  cue; `AmbientRacer` holds the lane, brakes for queued traffic, and drives off. The mugging posts a
  cornered victim and a mugger on a sidewalk; an approach or timeout sends the mugger running, and
  stopping him pays $40 once with the normal assault heat. The breakdown leaves a driver on the
  phone beside a kerbed car that pulls away after 14 s. Placement retries clear of junctions,
  crossings, the opening plaza, and occupied lanes, extra lead is added while driving, death
  dismisses the live scene, and every actor is removed on cleanup. Pedestrians gained a
  temporary-post API and a cornered pose; a new 54-check ambient suite, CI step, and three
  screenshot scenarios cover the scenes.

### Fixed

- Audit-review safety fixes. A save taken while seated now stores the stand point instead of the
  seat; a save taken while riding stores a clear exit point beside the car; and loading cancels an
  active door glide so it cannot overwrite the restored position. A grabbed officer ignores
  investigation, pursuit, and recall broadcasts instead of standing up armed and re-entering the
  chase. A pooled pedestrian clears its errand, bench, and shelter target when relocated, so a
  recycled walker follows its fresh route instead of heading back to the old shop. Vehicle
  pedestrian impacts now use the planar travel vector carried into the move, so a reverse hit
  probes the correct side and a clipped post-move speed no longer under-damages the bumper. A view
  toggle while seated updates body visibility, and the jog arm layer is applied when no combat pose
  owns the arms. The smoke, police, and world suites gained regression checks for the save/seat,
  grab-guard, and relocation cases.
- Full-lock cornering no longer washes wide. Dry grip rose to 1.65 g with a mild front
  grip bias, a softer load-transfer penalty, and a little more rear slip before ESC fully
  damps it, and holding full steering input now keeps drive capped at 20% of rear grip instead
  of loosening the cap as the speed-sensitive lock shrinks. The front tyre's cornering force is
  also projected onto the steered wheel, so a held-throttle turn scrubs speed instead of
  carrying it wide. A held-throttle 30 km/h corner turns about 4.3 rad in three seconds and
  settles near 25 km/h; a 50 km/h corner turns about 4.0 rad, settles near 24 km/h, and clears
  the far curb of a 14 m junction when turned in at the stop line. A 60 km/h full-lock junction
  now stays on the roadway where it previously hit the far corner. Rear slip peaks near
  0.31 rad, and the high-speed stability and handbrake-slide checks still pass.
- Streetlight poles, hydrants, bins, and bollards moved onto the curbside strip, clear of the
  sidewalk walking line. Officers no longer spawn, revive, or pause inside a corner pole, and a
  regression check keeps planned furniture at least a body radius away from every graph node.
- Police and street props now behave as physical objects. Officers take firearm, melee, and
  vehicle hits; cruisers absorb gunfire and melee, explode after enough damage, hurt nearby
  actors, leave a persistent burnt shell, and otherwise drive away instead of vanishing; hijacking
  a cruiser puts its driver on the pavement in pursuit; and batched poles, trees, benches,
  hydrants, bins, bollards, planters, café furniture, umbrellas, and vendor carts carry
  colliders so the player and traffic stop at them.
- Every vehicle now shares one destruction path. Civilian sedans, ambient traffic, and police
  cruisers take firearm, melee, crash, and blast damage; enough damage explodes the body, hurts
  everyone inside the 8.5 m radius with distance falloff, throws a seated driver out, and leaves a
  solid burnt shell that refuses entry and is never recycled or freed by a wreck timer.
- Batched streetlight glow no longer logs a missing-`fixture_batch` metadata error for practicals
  that own their mesh instead of a cell fixture batch.
- Notification cards now cap their width between the left cards and the objective card, so a
  toast no longer slides under the objective text in a 720p window. Every vehicle explosion now
  uses two additive fireball shells, an expanding shock ring, a short light pulse, embers,
  debris, and delayed smoke over a burning shell, so the blast reads as a fireball instead of a
  grey bubble.
- Carjacking now shows the driver leaving. The traffic driver bust is replaced by a pedestrian
  at the seat line that steps through the driver door over 0.28 s, then runs for the pavement;
  the player's enter glide keeps the exit in frame.

### Changed

- Police response realism: dispatch now answers once per district per 8 s radio window, only on
  a tier increase or a crime more than 45 m from the last call, so a burst of gunfire no longer
  summons a fresh wave per shot. The first report also opens a distance-scaled radio call
  (3.5–9 s, shorter for wanted and lockdown) instead of moving officers on the same frame, so a
  patrol must cross the block before it appears. Pursuit cars enter from 110–170 m behind the
  player or behind cover, with a 2.5 s gap between fleet entries, automatic
  officer revival waits for a patrol node at least 55 m from the player, and ambient traffic keeps
  about ten cars inside 170 m by recycling only cars already outside that ring.
- Camera and UI readability: third-person look now reaches 63° upward instead of 23° so the sky
  and upper storeys are visible, the shoulder camera recentres sooner, and the HUD plus pause
  menu were rebuilt with larger wallet, police, objective, vitals, weapon, and speed cards, a
  wrapped control pill, and a 1080 px pause panel with a live keyboard/controller controls
  reference.
- Industrial district identity (R2-10): the outer ring now reads as a working industrial
  district instead of rows of blank sheds. Hash-derived yard kits cover 338 industrial blocks and
  388 lots with 1,261 sawtooth roof teeth, 133 side-yard silos with banding and cone caps, and 585
  loading doors under steel canopies on yellow posts, each with a painted bay sign. A pale eaves
  fascia outlines the roofline, crates dress the apron, and sawtooth roofs replace generic rooftop
  clutter so tanks and vents cannot poke through the teeth. Worked industrial wall colours moved
  from near-black to weathered galvanised and concrete tones. The layout is hashed from the
  footprint, so block RNG, buildings, windows, and street props do not move; each cell welds its
  yard into one shadowed `IndustrialKit` mesh. World suite grew 488→499 with district, yard,
  silhouette, silo, bay, canopy, fascia, signage, and roof-clutter checks, and a new `industrial`
  capture frames a sawtooth yard and silo from the street.
- Frame-time and input isolation (R8-3): ambient traffic now scans its forward sensor and
  pedestrian box at 10 Hz/8.3 Hz with a per-car phase offset, the rear probe runs only while
  reversing, and the red-light queue reuses the cached blocker instead of raycasting again. The
  crowd keeps 32 foreground walkers inside a 115 m simulation radius. The 3D buffer is capped at
  1920×1080 pixels, so a 1920×1080 HiDPI window no longer renders 2880×1620, while UI stays at
  native size. A world-only 1280×720 probe averaged 10.38 ms (96 fps) after the change; full-game
  runs on this host remain limited by VMware, swap, and Low Power Mode, so the strict 7 ms
  streaming gate remains an AC-power measurement. Debug launches with `--debug-isolated` cannot
  take focus or input, pass mouse events through, and the launcher restores the previously
  frontmost app.
- Camera views (R10-7): `V` / R3 now cycles third person, a close second-person
  over-the-shoulder view, and first person. Second person pulls the arm in to 2.45 m and shifts
  0.58 m right; the normal chase view stays centred, while an aimed third-person shot keeps the
  shoulder offset. The choice survives save/load, and the HUD names the active view. The flatter
  −0.16 base pitch keeps the street ahead and the crosshair clear.
- Performance and streaming (R8-3): the streamed city now welds props through C++
  `SurfaceTool.append_from` instead of a per-vertex GDScript loop, the planning worker packs the
  full 16-float window instance buffer, and unit-box street furniture draws as one
  colour-per-instance MultiMesh per cell while only non-box kit is welded. Ambient-traffic driver
  busts hide beyond 60 m. The minimap no longer draws per-building or per-block outlines at its
  overview zoom, and traffic cars drop their body shadow past 85 m and lamp plates past 130 m,
  restoring both when the player takes the wheel. MSAA is off (FXAA remains) and the directional
  shadow atlas is 2048. Measured on AC power at true 1080p — a 1568×882 window renders
  1921×1081 on this Retina host — three uncapped runs hold 16.05–16.07 ms average and
  18.38–18.40 ms p95 with 303 draws and 1.186M visible triangles, inside all four R8-3 budgets.
  The 60 s streaming sweep runs at 6.74 ms p95 / 6.97 ms max with zero visible misses, and the
  full acceptance gate is green.
- Living street activity (R10-6): fourteen cart vendors now staff the snack carts nearest the
  centre, 58 m apart and drawn from the same 160-walker budget, so a cart has a worker behind the
  counter instead of an unattended crate. Vendors use the casual/hiker looks, hold a vendor pose
  facing the open sidewalk, keep their post through streaming recycle, and walk back after panic
  or a knockdown. Shop frontages plan a window-shopping errand 1.30 m beside the door and 1.10 m
  out, using a new BROWSE pose with a `shopping_bag`; offices, lobbies, and shops plan staff
  breaks with a `coffee_cup` in the SMOKE/LEAN poses, and errands fix the walker's facing on
  arrival. Carried props (bag, toolbox, briefcase, cup) read while the walker is still walking
  and are built lazily on the foreground LOD only. World suite grew 468→488 with vendor
  staffing/facing/post, browse/break errand, and carried-prop checks; the smoke route check
  exempts posted vendors, and the police pursuit window widened to 13 s because a panicking
  walker can cross the cruiser's lane and the car correctly yields first. Added the
  `street_activity` capture and restaged `street_vendor` with a staffed counter.
- Street commerce and shop thresholds (R10-5): shops now set their door leaf, reveal, and mat
  0.90 m behind the facade (offices and lobbies 0.55 m) inside a real alcove with side returns,
  a soffit, and its own floor tile. Commercial frontages plan up to two café sets (wood tables,
  paired chairs, umbrellas) and up to two vendor carts (canopy, crates, fruit) in commercial
  districts, or one cart downtown; placement is hashed from the building footprint and frontage
  so block RNG, buildings, windows, and street props never reshuffle. Café chairs join the
  pedestrian sit anchors and café/vendor errands, and each cart exposes a `street snack` health
  service for $3. World suite grew 448→468 with café-seat, plan-clipping, recess-depth,
  vendor-service, and produce-batch checks; added `street_commerce` and `street_vendor` captures.
- Driving feel and on-foot pace (R10-7): the sedan's street ceiling rose 22→28 m/s with a
  390 Nm torque curve, a 5,200 rpm shift point, stronger low-end pull, and lower aero/rolling
  drag. Dry grip rose 1.10→1.30 g, steering lock 0.56→0.62 rad with a 2.6→4.2 input ramp and a
  0.12→0.18 rad high-speed minimum, brakes 24→30 kN, and the yaw ceiling 2.4→2.7 rad/s. A 20 cm
  step-up lets the chassis mount 12 cm city curbs instead of stopping dead at them. The chase
  camera stretches to 8 m with a 1.6× arm and +10° FOV, accepts mouse/right-stick free-look while
  driving, holds that look for 1.6 s, then eases back behind the car. On foot the default pace is
  now 5.0 m/s, Shift runs at 8.6 m/s, Alt walks at 2.6 m/s, crouch is 2.8 m/s, and analogue stick
  deflection scales all three. World suite grew 447→450 with a 0–50 km/h launch gate, a curb-step
  contract, and a live walk-modifier pace check; the HUD reads Shift run / Alt walk.
- Brick facades and shopfront repair (R10-5): low-rise residential, industrial, and commercial
  buildings use an ambientCG Bricks097 colour/normal/roughness scan on one extra triplanar
  per-cell batch, chosen by a footprint hash at 44/34/16% and capped at 32 m so the existing city
  layout, windows, and props do not move. Residential window density rose 0.45→0.55. Masonry
  frontages carry batched downpipes and meter boxes, awnings gained hanging valances, and the
  daytime window shader keeps shop glazing dark with only a hashed minority of lit displays.
- Stamina is gone (R4-12): the ST bar, punch/block/grab/throw costs, coffee/snack stamina
  restoration, bleeding drain, winded/exhausted condition states, and the guard-break stagger were
  removed. Running, punching, blocking, grabs, and throws are always available, and a held block
  absorbs 85% of front damage indefinitely. Coffee and snacks now restore health only. The melee
  suite was rewritten around unlimited blocking, and the HUD, world, and smoke suites assert the
  stamina bar no longer exists.
- HUD prompt and objective overrides are now keyed by the owning node. Overlapping services and
  side jobs show the newest text and restore the previous owner's text instead of clearing the
  label, and the courier, chop-shop, and shakedown boards refuse to run at the same time.
- Renamed the project to **Sodium**; **Nightfall City** remains the in-game setting. The GitHub
  repository is now `wert-coder/sodium`, and the app name, docs, capture paths, backup mirror,
  and local repository folder use Sodium. The Godot user-data directory follows the app name, so
  saves and settings from older builds are not migrated automatically.
- Streaming acceptance keeps the 7 ms p95 budget and 16.7 ms single-frame ceiling on the
  development host. GitHub's shared runners, which are slower and noisier at synchronous node
  creation, allow 17 ms p95 and a 25 ms single frame; the smoke teleports use the same
  shared-runner frame allowance. The world clock now registers its window-glow shader global at
  startup, removing the per-material shader warnings.

### Fixed

- Vendor spawn transform (R10-6): a cart vendor is positioned locally before it enters the tree
  and enters its post once from `_ready`, removing the `!is_inside_tree()` errors the first
  vendor pass emitted for every cart.
- Cart produce placement (R10-5): the fruit transforms inherited the crate's non-uniform scale
  and sat inside the box; cart-space offsets now put the six fruit instances on top of the crate,
  where they read as produce at street distance.
- Shopfront wrapping and awning stand-off (R10-5): glazing, awnings, and sign boxes now appear
  only on the street-facing elevation instead of every side of a building, and awnings sit
  against the wall instead of floating 29 cm out. Shop glass no longer renders as flat beige
  panels in daylight; it stays dark with a hashed minority of lit displays and returns to warm
  display light at dusk.
- Driving reverse and city steering (R3-4): slip angles are now measured in each axle's steered
  wheel frame, so a reversing car with left lock swings its nose right instead of double-flipping
  the yaw moment, and reverse speed stays clamped at 7 m/s even while sliding. Dry/wet grip rose
  to 1.10/0.74 with 0.56→0.12 rad speed-sensitive steering, so a 25 km/h corner turns inside the
  lane and high-speed turn-in still bites without snapping. The HUD now swaps its on-foot verb
  line for throttle/brake, steer, handbrake, and exit while driving. Smoke grew 520 → 522 and
  world 402 → 407 with reverse-steering, 25 km/h corner, high-speed bite, and HUD-swap checks.

### Added

- Owned-car presentation (R3-6/R3-7): the purchased Marrow 4-door now carries a `SOD 250`
  registration plate front and rear, wears paint wear that dulls and darkens with condition, and
  cycles six named palette colours at the garage paint bay for $80. It is saved with its paint
  index and plate, and the map/minimap draw it with a gold owned-car blip instead of the cyan
  civilian marker.
- Semantic pedestrian trips (R4-14 extension): walkers now pick `Trip.WANDER`, `Trip.COMMUTE`, or
  `Trip.ERRAND` destinations instead of walking a short loop. Errand anchors come from
  `CityGenerator.activity_errands` — benches, shop doorways, park paths, and plazas — and every
  route ends on another block; unreachable picks retry through `_plan_path`, and a heading bias
  keeps the crowd crossing the city. `IDLE_CHANCE` fell 0.16 → 0.055 so destination pauses replace
  endless corner loitering. World suite grew 433 → 447 with errand-anchor, own-block routing,
  cross-block trip, label, and anchor checks.
- Shared walker characters and police overhaul (R4-3/R4-4/R4-5/R4-6): the player, crowd, and all
  six foot officers now use the CC0 Tevy casual walker body, skeleton, and clips. Police liveries
  are texture atlases derived from the LOD1 GLB skin weights by `tools/generate_police_textures.py`,
  preserving skin, hair, eyes, exposed forearms, and black boots for patrol, traffic, and sergeant
  variants. The two-handed aim pose keeps both hands on the pistol at chest height and re-pins the
  attachment after animation; fists curl the walker finger bones, the player's right cross extends
  the attacking arm instead of flailing, and the gait capture lands a real contact stride. Police
  suite grew 195 → 200 with walker-body, firing-hand-height, and barrel-alignment checks.
- City batching and shadow pass (R8-3/R8-4/R8-5): buildings share one cell body and two coloured
  MultiMeshes, ground slabs/grass/plazas/paths batch per material while collision stays per slab,
  the forest splits into 500 m MultiMesh chunks with shadows off, the sun key covers 90 m with two
  splits, and small furniture, trim, roof props, wheels, driver silhouettes, and the police duty
  kit no longer cast. Spawn-probe geometry fell from 1,069 draws / 8.14M primitives to 367–704
  draws / 1.07–1.72M primitives, and the static probe reports 601 surfaces / 1.096M triangles.
  Streaming passed the strict local gate at 5.54/6.11 ms p95/max with zero visible misses.
- Refreshed README captures (R8-5): all 46 referenced screenshots were re-rendered at 1920×1080
  from the current build, with corrected framing, daylight/dusk clocks, and a deterministic frozen
  capture camera; the spawn shot is now a dusk hero view, and the pickup, storefront, puddles,
  traffic, driving, and vehicle scenarios were re-staged to match their captions.
- Driving HUD condition and crash feedback (R8-2): while seated the HUD shows `BODY nn%` above
  the speedometer, names the worst damaged panel, colours the strip teal/amber/red as condition
  falls, and pulses red with an amber edge flash on a hit. The strip hides on exit. Adds a 1080p
  `hud-driving` capture; world grows 429 → 433 with body-strip entry, left-hit, second-hit, and
  exit checks.
- Directional vehicle damage and repair (R3-6): local impact points classify into front, rear,
  left, and right using the car's body extents, each zone accumulates up to 100 condition damage,
  and the shared 1.2-per-m/s curve still clamps at 4–28 per hit. Struck panels get one
  paint-tinted dent patch, front damage dims the headlights, and garage repair clears every patch
  and restores the lamps. The impact signal also feeds the chase-camera shake. World suite grew
  407 → 429 with zone, patch, light, signal, and repair checks; smoke grew 522 → 532.
- Driving feedback and skid FX (R3-7): the chase camera adds a speed-scaled +9° FOV and a longer
  arm, and the crash signal drives a decaying shake. The car now starts engine, rolling-tyre, and
  skid loops together; `update_tyres()` follows speed, slip, and wetness, and `play_crash()` adds a
  synthesized metal impact. Above the slip threshold the car lays two curved world-space tyre
  trails from a 192-instance ring buffer and emits a capped pool of soft billboard smoke that
  fades in 0.55 s. Marks persist after exit. Adds `vehicle_damage` and `vehicle_skid` captures.
- Layered city ambience (R9-4/R8-1): a new `AmbientDirector` crossfades day and night traffic beds
  through dawn and dusk, drives a weather-scaled rain layer, ducks the street in heavy rain, and
  anchors a distance-faded construction bed at the east-side site. A seeded scheduler places
  positional off-screen sirens, car horns, dog barks, and site clanks around the player, weighted
  by hour and weather; storm thunder now arrives from a random bearing. The pause menu exposes an
  Ambience slider. Ten original cues are generated by `tools/generate_audio.py`, including 8 s
  city day/night/site loops, an 8 s rain bed, and a 4 s thunder roll. World suite grew 388 → 402
  with bed-crossfade, event-selection, pacing, bed-lifecycle, site-distance, and forced-event
  checks. A fresh `--screenshot=pause` capture shows the new mixer row.
- Raycast vehicle chassis (R3-2/R3-3/R3-4): the driven sedan now runs a pure five-speed
  `Drivetrain` and a bicycle-model `VehicleDynamics` instead of the scalar arcade loop. Torque
  rises to 330 Nm, shifts at 4700/1650 rpm, engine-brakes, and engages reverse after the brake is
  held at rest; the tyre model adds front/rear slip, a friction circle, longitudinal weight
  transfer, speed-sensitive steering, dry/wet grip of 1.10/0.74, and a rear-only handbrake on
  `Space`/`LB`. `car.gd` builds a `DrivenRig` on entry with four suspension rays, steer/spin wheel
  pivots, and a cosmetic `BodyPivot` that heaves, dives, and rolls without moving the collision
  shape. Wall crashes gate on the pre-move velocity, so a collision that clips the body speed to
  zero still damages the car. World suite grew 350 → 388 with drivetrain, braking, cornering,
  suspension, and live-rig checks; the economy crash fixture gets a longer run-up for the
  realistic launch, and the smoke input audit covers `handbrake`. Adds a `vehicle_drive` capture.
  Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 388,
  police 197, economy 567; traffic soak 0 stalled windows, 72 turns, 152 signal stops, 160
  pedestrians, 14 crossings. Streaming p95/max 4.78/4.95 ms, build p95/max 4.72/4.75 ms, plan max
  24.32 ms, 9,733 → 10,249 nodes (peak 11,028), 467.7 → 473.0 MB (peak 477.9 MB), zero visible
  misses.
- Vehicle and doorway transitions (R4-13): a pure `VehicleTransition` helper now defines a
  quadratic door path, easing, seat/door geometry, exposed exit offsets, and candidate walk-out
  directions. Entering rides the curve for 0.42 s with the body hidden and collision paused;
  exiting rides it for 0.34 s, restores the body and on-foot collision immediately, and keeps the
  chase camera until the body is clear. The walk-out point checks the entry side, far side, nose,
  and tail with a downward ground ray and a capsule clearance query, falling back to a fixed
  offset only if every side is blocked. A 5 Hz doorway scan detects the 0.9 m threshold strip
  within 2 m and eases a 0.75 m/0.10 m camera tuck at 4/s, with a quieter door cue. Teleport,
  death, respawn, and a second enter cancel an active glide. World suite grew 284 → 326 with pure
  curve endpoints, no-snap enter, seat finish, immediate state handoff, exit clearance, pavement
  landing, threshold, blend, and camera-tuck checks; the firearm suite waits out the exit glide.
  Adds a `--screenshot=vehicle_exit` capture. Full functional gate green: smoke 520, melee 144,
  firearm 195, death 76, cover 48, world 326, police 197, economy 567; traffic soak 0 stalled
  windows, 72 turns, 152 signal stops, 160 pedestrians, 14 crossings. Streaming ran twice on the
  battery/Low Power host at 7.63/9.54 ms and 7.46/7.67 ms p95/max with zero visible misses; only
  the strict 7 ms local p95 overran under the same environmental throttle documented for R4-6,
  while CI keeps its 17 ms shared-runner allowance.
- NPC secondary behaviours (R4-14): a pure `PedestrianActivity` helper now picks deterministic
  look, talk, phone, smoke, lean, sit, and rain-shelter idles from the walker seed, weather, and
  time of day. Idle walkers take a short off-graph step to a street-bench seat and fold onto the
  slats, or route to the sheltered strip outside an enterable doorway when the street is wet;
  phone and cigarette props are built lazily on the foreground hand bone. An additive
  `PedestrianPoseModifier` layers local bone rotations over the imported idle clip and runs only
  on the near LOD. Building blocks gain two sidewalk benches from a hashed corner choice without
  consuming block RNG, kept separate from park benches so the decorative path lights stay
  park-only. World suite grew 326 → 350 with pure selection, rain priority, bench/shelter query,
  seated offset/blend, hand-prop, and shelter-route checks. Adds a
  `--screenshot=pedestrian_activity` capture. All functional suites green: smoke 520, melee 144,
  firearm 195, death 76, cover 48, world 350, police 197, economy 567; traffic soak 0 stalled
  windows with 160 pedestrians; streaming p95/max 5.10/12.51 ms with zero visible misses.
- Hit reactions and authored knockdowns (R4-6): a shared pure `FallReaction` helper now owns the
  local impact axis, eased 0.30 s fall, pavement lift, 0.32 s rise, and short directional tilt.
  Shot, punched, thrown, and vehicle-struck pedestrians fall along the impulse, hold the ground
  beat, then stand up before fleeing; downed officers play the same fall and rise into their
  revive; and the player rig leans away from the stored knockback direction on top of the spine
  flinch. The world suite grows to 284 checks and the police suite to 197, with a
  `--screenshot=knockdown` capture for the grounded pose.
- Foot grounding and slope adaptation (R4-5): a shared pure `FootGrounding` helper now owns the
  walker stance windows, curb lift, slope tilt, reach clamp, knee solve, and foot-aim maths. The
  player's imported walker pins only the authored stance foot, moves the toe onto a raycast ground
  sample while preserving the clip's heel-off, and rolls the sole onto ramps through a
  `GroundTilt` pivot. Crowd and police use an upward-only `ground_lift()` against the sidewalk
  graph, so they step onto curbs without per-foot rays or sinking into the road. The player's leg
  chain propagates rotations manually and runs one bone update per frame. World suite grew
  248 → 271, including curb, ramp, slope-tilt, reach, stance-window, upper-slab, and manual
  propagation checks; the police animation probe now drives poses with physics disabled.
  Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48, world 271,
  police 195, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns, 152 signal
  stops, 160 pedestrians, 14 crossings; streaming p95 5.25 ms / max 5.48 ms (build p95 4.99 ms),
  plan max 24.13 ms, peak 10,841 nodes.
- Dressed police uniforms (R4-3): all six foot officers now wear one articulated procedural rig
  with a tapered plate-carrier shell, badge, nameplate, chest radio and antenna, bodycam, duty belt
  with magazine and cuff pouches, holster and grip, baton holster, cargo pockets, trouser stripe,
  boot shafts, facial features, and a peaked cap with band, crown, brim, and cap badge. Three
  liveries read at patrol distance: navy patrol with silver-blue trim, hi-vis traffic with
  reflective chest, shoulder, arm, and calf bands, and a white-shirt sergeant with a gold cap band
  and epaulettes. Every officer carries readable `POLICE` chest and back tabs and one of four skin
  tones; the director fixes the opening mix at four patrol, one traffic, and one sergeant. Police
  suite 190 → 195. Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover
  48, world 248, police 195, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns,
  152 signal stops, 160 pedestrians, 14 crossings; streaming p95 4.79 ms / max 5.36 ms (build p95
  4.68 ms), plan max 22.61 ms, peak 10,822 nodes.
- Shared humanoid animation state machine (R4-4): `CharacterAnimState` resolves idle, walk, run,
  aim, hit, and death from real planar speed and combat state, with walk (0.18 m/s) and run
  (3.40 m/s) entry thresholds, lower exit thresholds, priority death → hit → aim → locomotion, and
  eased blend weights. The player, crowd, and police use the same machine: imported walk cycles
  scale with movement, the player and crowd lean into a run, the player raises guard or pistol arms
  in third person, a hit rocks the torso back, the player's death hold pitches the body down, and
  police pursuit, stagger, down, and revive map to run, hit, death, and idle. Adds 27 world checks
  (221 → 248). Full sequential gate green: smoke 520, melee 144, firearm 195, death 76, cover 48,
  world 248, police 190, economy 567, streaming 16; traffic soak 0 stalled windows, 72 turns, 152
  signal stops, 160 pedestrians, 14 crossings; streaming p95 4.80 ms / max 4.93 ms (build p95
  4.68 ms), peak 10,566 nodes.
- Weather-aware streets and schedules (R9-2/R9-3): every vehicle now samples the world clock and
  applies wet-road grip, braking, steering, and top-speed factors, so rain lengthens stopping
  distances and softens turn-in instead of only darkening the asphalt. Road cells plan
  deterministic gutter and wheel-rut puddles as one MultiMesh, and the batch is hidden whenever
  road wetness is below 0.45; ambient traffic dims its spot beams in daylight. `CitySchedule`
  drives the crowd and traffic: commuters hurry during rush hour, late-night walkers linger,
  rain strips most loitering out of the street and shrinks the visible crowd ring while keeping
  at least 24 foreground walkers active, and traffic slows after dark and on wet roads. Adds 27
  world checks (194 → 221) and the `puddles` screenshot scenario. Full sequential gate green:
  smoke 520, melee 144, firearm 195, death 76, cover 48, world 221, police 190, economy 567;
  traffic soak 0 stalled windows with 160 pedestrians and 14 crossings; streaming p95 5.16 ms /
  max 5.52 ms (build p95 5.13 ms), 10,554 peak nodes.
- Mixed-use and apartment upper floors (R2-12/R2-13): the nine upper rooms above shops and
  residential lobbies are now furnished dwellings with a bed, nightstand, wardrobe, sofa, coffee
  table, sideboard, rug, and wall art; the forced spawn office keeps its workroom. Enterable
  records expose `upper_kind` and `mixed_use`, the generated city reports 528 enterable frontages
  across seven ground-floor plans with ten upper floors and one shop-over-dwelling mixed-use
  frontage, and the world suite grew 190 → 194 checks. The world-generation and world-design
  documents were rewritten from "no interiors" to the shipped carving, layout, stair, entry, and
  mixed-use rules. Adds the `interior_apartment` screenshot scenario. Facade window and sill/lintel
  transforms are now packed into MultiMesh buffers on the planning worker, so the attach frame no
  longer walks thousands of instances; the full sequential gate is green with streaming p95
  5.85 ms, a 30 s traffic soak with zero stalled windows, and 160 pedestrians.
- Scale and texel-density audit (R2-15): recorded the metre contract for people, doors, rooms,
  storeys, lanes, curbs, sidewalks, vehicles, and every shared surface, including the sedan GLB
  (4.906 × 2.100 × 1.445 m), the 1.593 m walker eye line, and the triplanar tile sizes that keep
  asphalt at 2.9 m and concrete at 4.5 m per repeat. The pedestrian hitbox was still 1.2 m tall
  under the 1.59 m walker, so upper-body and head shots could pass over the model; it now matches
  the player's 1.8 m envelope and the head band starts at 1.45 m. Enterable records expose their
  door dimensions, curb and sidewalk heights are named constants, and the world suite gained 23
  checks (167 → 190). Full sequential gate green, including streaming p95 6.89 ms and a 30 s
  traffic soak with zero stalled windows.
- Contextual vehicle prompts (R7-8): cars and traffic now show the shared `Enter vehicle` /
  `Exit vehicle` prompt using the active device glyph, with props, services, boards, and missions
  keeping precedence. This closes the last silent walk-up interaction alongside the café, market,
  front-desk, mailbox, bench, lamp, bin, hydrant, mission, courier, theft, and shakedown prompts.
  Adds 4 world checks (163 → 167) and the `vehicle_prompt` screenshot scenario.
- Interior service and mission integration (R7-9): café and market counters sell coffee
  ($6) and snacks ($4) that restore stamina and a little health, the office front desk opens the
  contract desk, and residential mailbox banks return deterministic flavour lines. The full map
  gains amber interior-service dots and a legend entry. The First Job pickup resolves through a
  `focus_reception` anchor to the forced spawn office, so the mission now starts inside a real
  reception instead of an outdoor coordinate. Adds 20 world checks (143 → 163) and the
  `interior_service` and `interior_pickup` screenshot scenarios.
- Stairs and upper floors (R2-12/R2-13): a small subset of wide enterable frontages,
  including the forced spawn office, now rebuilds its first tier around a carved upper
  workroom. A straight stair with ramp collision, handrail, guard, landing, and a
  practical light climbs through an open ceiling slot; the ground floor clears the stair
  strip and keeps a finished header. Adds 10 world checks (133 → 143) and the
  `interior_upper` and `interior_upper_room` screenshot scenarios.
- Street-lighting conditions (R2-16): planned poles now roll working, flickering, or broken
  without shifting the block RNG. Broken heads sag dark, never relight, and expose an inspection
  prompt; flickering sodium lamps pulse and drop out on a deterministic per-pole phase; the world
  clock refreshes practicals at 10 Hz so those states read while dusk switching and manual toggles
  still apply. Adds 3 world checks (130 → 133) and the `night_street` screenshot scenario.
- Interior floor-plan variety (R2-12/R2-13): enterable shops now choose between the
  stocked market, a boutique with side rails and a folded-stock table, and a café with a
  pastry bar, tables, and a menu board; downtown offices use a reception desk or open-plan
  desk rows; residential lobbies use a bank of mailboxes or a homestyle entry hall with a
  console, coat rack, art, and bench. The forced spawn frontage remains the reception
  office. Layouts derive from the existing interior seed, so building massing and
  placements are unchanged. Adds 3 world checks (127 → 130) and the
  `interior_boutique`, `interior_cafe`, `interior_home`, and `interior_office` screenshot
  scenarios.
- Repeatable shakedown (E4-5): a violet collection board at `(-18.5, 60)` on the west sidewalk
  offers a $300 intimidation job with a 150-second timer and one of six sidewalk debtors. The
  player must draw the pistol, aim, and hold the debtor at gunpoint inside 5 m for three seconds;
  pressure decays when the aim or range breaks. Completion pays once and reports 20 heat after the
  debtor calls the police. The board refuses a duplicate run and refuses while a courier or theft
  is active (both other boards likewise refuse during a shakedown). Shots, hurting the debtor,
  expiry, or a lost mark cancel the run without pay; a knockout drops it without a failure count.
  The active debtor, timer, pressure, and completed/failed counters persist in an optional root
  `intimidation` block; older saves load with an idle board. Adds 145 checks to the economy suite
  (413 → 558) and 9 smoke-wiring checks (510 → 519); the full gate is verify + smoke 519 + melee
  144 + firearm 194 + death 76 + cover 48 + economy 558 + police 190 + streaming 16.
- Repeatable car theft (E4-4): a gold chop-shop shutter at `(18.5, 60)` on the east sidewalk offers
  a $350 theft with a four-minute timer and one of six curb spawns around the centre for the marked
  Vulture GT. Entering the target trips its alarm once and reports 25 heat to the local district;
  driving it into the 7 m lock-up and interacting pays once and clears the car. The shutter refuses
  a duplicate theft and refuses while a courier run is active (the courier board likewise refuses
  during a theft). Expiry, a lost car, or a knockout removes the target without pay or a
  completed-run count, and back-to-back thefts avoid repeating the previous curb. The active target,
  timer, alarm state, condition, position, and counters persist in an optional root `theft` block;
  older saves without it load with an idle shutter. Adds 146 checks to the economy suite
  (267 → 413) and 9 smoke-wiring checks (501 → 510); the full gate is verify + smoke 510 + melee
  144 + firearm 194 + death 76 + cover 48 + economy 413 + police 190 + streaming 16.
- Repeatable courier runs (E4-3): an amber walk-up board at `(8, 48)` on the safehouse plaza offers
  a $200 delivery run with a three-minute timer and one of six sidewalk drop points around the
  centre. Starting a run replaces the mission objective with a live drop name, distance, and
  countdown, draws a blue world marker plus minimap/full-map blips, and refuses a second run until
  the parcel is delivered. Delivery pays once, expiry or death drops the parcel without pay, and
  back-to-back runs avoid repeating the previous drop. Active runs and run counters persist in an
  optional root `delivery` block, so a reload resumes the same drop without paying early; older
  saves without it load with an idle board. Adds 101 checks to the economy suite (166 → 267 checks)
  and 7 smoke-wiring checks (494 → 501); the full gate is verify + smoke 501 + melee 144 + firearm
  194 + death 76 + cover 48 + economy 267 + police 190 + streaming 16.
- Vehicle purchase and owned-vehicle persistence (E4-2): an orange used-car lot at `(-15.5, 47.5)`
  sells the Marrow 4-door for $600 to a player on foot, spawning it at `(-15.5, 43)` with its own
  paint. Ownership, paint, and condition are saved in a new optional root `garage` block, while
  older saves without it load with an empty lot. Loading always returns the owned car to the lot,
  including after a save taken while driving; the player still restores on foot at the saved
  position. The car remains enterable, map-visible, and repairable at the existing garage bay. Adds
  70 checks to the economy suite (96 → 166 checks) and 4 smoke-wiring checks (490 → 494); the full
  gate is verify + smoke 494 + melee 144 + firearm 194 + death 76 + cover 48 + economy 166 + police
  190 + streaming 16.
- Safehouse plaza economy (E4-1): a yellow walk-up ammo counter sells 24-round packs for $80 with
  a 240-round shop cap, and a blue garage bay repairs the current vehicle instantly for $1.50 per
  missing condition point with a $40 minimum, rounded up to $10. Car-to-car crashes now remove
  condition (clamped 4–28 per hit, floor 0) without disabling the car. Entering the safehouse
  restores health as well as clearing heat, and the rest summary appears after the autosave toast.
  Service prompts override the mission prompt only while in range; leaving restores it. Ammo
  (magazine and reserve) is now saved and loaded, with 12/48 defaults for older saves. Adds a
  96-check economy acceptance scene and raises smoke to 490; the full gate is verify + smoke 490 +
  melee 144 + firearm 194 + death 76 + cover 48 + economy 96 + police 190 + streaming 16.
- Police pursuit and roadblocks (E3-6): wanted heat now dispatches a black-and-white `PoliceCruiser`
  built on the ambient-traffic lane follower. Pursuit cars run at 17.5 m/s, ignore signals and
  intersection reservations, score each forward turn by the exit nearest the player, and flash a
  red/blue roof bar. Lockdown fields two pursuit cars and parks a third across the approach lane
  with physics disabled. Cruisers spawn 48–66 m away on a clear lane, avoid stacking within 18 m,
  and are replaced from a nearby lane if left more than 260 m behind; dropping below wanted or
  clearing heat retires the fleet. The police acceptance scene grows from 157 to 179 checks with
  fleet composition, lane spawning, signal bypass, light-bar state, roadblock parking and yaw, and
  retirement coverage.
- Traffic detours: ambient cars now confirm a stationary car-sized obstruction ahead, probe the
  centre-line and curb sides of the lane, and swing 2.6 m around it at a reduced 6 m/s before
  rejoining. A car stopped too close to turn out checks behind and reverses once for room. Cars
  holding a signal or intersection reservation are recognised as a queue and never overtaken, and
  a detour only starts when it can finish before the stop line. `detours_taken` and
  `stuck_recoveries` counters feed the soak, and the `F3` overlay paints an active detour
  magenta. The smoke suite grows to 451 checks, the traffic soak forces an obstruction before its
  run windows, and the 60 s gate records 137 turns, 275 signal stops, 27 pedestrian crossings, and
  zero stalled windows.
- Crowd streaming and LOD: the city now keeps a 160-walker pool instead of a fixed 96-walker
  population. Walkers within 135 m simulate, the 135–165 m band stays drawn but sleeps, and
  walkers beyond 220 m hide; 48 active walkers are kept around the player by recycling hidden
  walkers onto sidewalks 105–135 m away, six per 0.5 s. Twenty-four walkers still start around the spawn, 45%
  of the remainder spawn within nine blocks of the centre, and the rest fill the citywide grid, so
  the opening street stays busy without paying for every actor at once. A back-to-back A/B
  measured 12.9/7.6 ms average versus 13.4/7.3 ms for the previous fixed crowd, and p95 16.9/16.2
  ms versus 17.7/15.7 ms. The 60 s soak holds 160 walkers with 27 crossings and zero stalls.
- Street-life and police-loot pass: the player, pedestrians, and officers now use articulated
  greybox rigs with knee, shoulder, and head pivots. The player gets a distance-driven walk/run
  cycle, body bob, lean, arm swing, jump tuck, landing dip, idle sway, coyote time, jump buffering,
  an early-release jump cut, ground deceleration, and sprint FOV blending. Pedestrians gain
  clothing variants, hats and bags, head-look, walk and flee poses, and panic when a pistol is
  aimed nearby, a shot lands, or an officer goes down; the crowd rises from 64 to 160 walkers with
  24 starting around spawn. Officers gain vests, belts, radios, badges, caps, walk/strafe
  animation, and a low-ready pistol pose. Downed officers drop one `LootPickup` (65% ammo, 35%
  pistol); walking over it adds 12 reserve rounds or a pistol with 24 rounds and draws the weapon.
  Pickups bob, spin, glow, and expire after 45 s. Buildings now occupy collision bit `64` so
  pedestrians collide with walls without catching on curbs, and a walker found inside a building
  when a streamed cell reloads is placed back on the nearest sidewalk node. The firearm scene
  grows to 175 checks, police to 157, and smoke to 451.
- First-person pistol combat (E3-5 follow-up): drawing the pistol blends the chase camera to the
  eye, swaps the world pistol for a camera-mounted viewmodel with slide, hand, sleeve, and muzzle
  light, and hides the third-person body. Holstering, death, and driving return cleanly to third
  person; driving always forces the chase camera. `RMB`/`LB` aim zooms the first-person
  FOV to 55°, tightens the reticle, slows movement, and blends the viewmodel toward the centre
  with reduced bob. The fire interval drops from 0.22 to 0.16 s with buffered trigger presses so
  rapid clicks are not dropped. The firearm acceptance scene grows to 167 checks and the smoke suite to
  420.
- Police accuracy (E3-5 follow-up): officers now wind up for 0.35 s before firing, face the target
  while shooting, and roll a hit chance from distance, target speed, and a per-officer skill bias
  clamped to 30–85%. Misses trace visibly past the target, count in `shots_missed`, and the muzzle
  ray lets walls and cover stop a round. A `debug_accuracy_override` seam keeps acceptance tests
  deterministic. The police acceptance scene grows to 151 checks with the accuracy curve, forced
  hit/miss branches, and cover blocking.
- Police response (E3-5): crimes now add heat to the district where they happen. Gunshots add 20,
  non-lethal pedestrian assaults add 12, lethal assaults add 35, non-lethal officer hits add 30,
  and downing an officer adds 60, capped at 100. Heat holds for 8 s, then decays at 3/s. Crossing
  20/50/80 enters investigating, wanted, or lockdown and dispatches two, three, or six officers.
  Six visible foot patrols spawn on downtown sidewalk corners, walk the shared sidewalk graph,
  investigate the nearest node, and search for 7 s with a `SEARCHING` label. They now notice an
  armed or recently offending player, chase at 4.4 m/s, swing a baton at alert, and draw a pistol
  at wanted and lockdown. Officers have 52 health, a billboard health strip, stagger and down
  reactions, and revive at their home corner after 25 s. The pistol hitscan now reaches the police
  collision layer, police bullets damage the player and flash a red HUD overlay, and death or
  safehouse entry clears heat. Adds a police acceptance scene
  (`game/tests/police_test.tscn`, now 151 checks), raises the smoke suite to 420 checks, and
  documents the model in `docs/03-technical/police-heat.md`. Police bullets and batons now apply a short capped flinch
  instead of a launch, so a firefight cannot shove the player down the street. Pursuit driving,
  arrests, roadblocks, and squad tactics remain out of scope. The controls hint also moves below
  the health/stamina bars to clear its old overlap.
- Firearm feedback follow-up (E3-5): tracers now start at the visible muzzle and run for 0.08 s,
  the muzzle flash and light are larger, the slide cycles on every shot, a brass casing spins
  out for 0.7 s, impacts throw four tweened sparks, and the camera gets an independent recoil
  kick. The firearm acceptance scene grows to 167 checks with police-target damage, casing,
  camera-recoil, and first-person coverage.
- Cover queries and simple cover AI (E3-4): `CoverQuery` samples two rings around an actor, rejects
  points without a floor or with a body in the way, and traces the threat's sight line at crouch
  and standing height. A blocked low ray with a clear high ray is low cover; both blocked is high
  cover. Points are scored by distance to the actor and threat, sorted, and deduplicated.
  `CoverAgent` runs a small `IDLE`/`SEEK`/`COVER`/`PINNED`/`RETURN` state machine, re-checks its
  point as the threat moves, and crouches when pinned without cover. A non-hostile trainee drills
  behind two concrete barriers southeast of the safehouse and takes cover whenever the player fires,
  relaxing after 6 s. Adds a 48-check cover acceptance scene (`game/tests/cover_test.tscn`) and
  documentation in `docs/03-technical/cover.md`.
- Health, death, and respawn (E3-3): health already drove melee and traffic damage; a lethal hit
  now starts a 2.2 s knockout hold instead of teleporting instantly. The HUD fades in a
  `KNOCKED OUT` screen, the active mission fails, and the player wakes on the safehouse sidewalk
  with full health and a two-second grace period. Each death charges a medical bill of 10% of cash
  on hand, capped at $500; the bill is previewed on the knockout screen and deducted on respawn.
  A manual save taken during the hold stores the safehouse respawn with full health, never a dead
  body. Adds a 76-check death acceptance scene (`game/tests/death_test.tscn`) and smoke coverage
  for the delayed respawn.
- District-scale city (E2-12): the map grew from a 5 × 5 slice to a 31 × 31-block city
  (~1.66 km across) while keeping block `(15, 15)` at world origin, so spawn, safehouse, dummy,
  and mission coordinates are unchanged. Blocks are grouped into downtown, commercial,
  residential, and industrial districts with their own palettes, height ranges, window density,
  and neon chance. Adds parks and plazas, tiered buildings with setbacks, warm/cool/dark window
  grids, ground-floor storefronts, rooftop boxes, antennas, water tanks, and batched signal masts.
  The static city now streams across 196 128 m cells with a 120/160 m hysteresis ring, and ambient
  population rose to 48 traffic cars and 64 pedestrians. The minimap and full map paint parks and
  plazas. Adds `downtown`, `skyline`, and `park` screenshot scenarios, updates the smoke suite to
  403 checks, and updates the traffic soak to the configurable car bounds and expanded city
  extent; the 60-second gate passes with 132 turns, 263 signal stops, 102 pedestrian crossings,
  and zero stalled windows.
- Firearms (E3-2): a 12-round pistol with 48 reserve rounds, 0.22 s between shots, and a 1.35 s
  reload. `1`/`2` or D-pad Left/Right switch between fists and pistol; `LMB`/`RB` fires,
  `RMB`/`LB` aims, and `R`/D-pad Up reloads. Aim tightens spread from 0.045 to 0.008 rad, slows
  movement, and locks the body to the camera. Hitscan shots deal 26 body / 52 headshot damage,
  stop on the first world or vehicle collider, and reuse the melee target contract through
  `take_firearm_hit` and `firearm_head_height`. Shot pedestrians are knocked down before fleeing.
  Adds a procedural pistol mesh, aim/reload/recoil arm poses, an ammo panel, an aim reticle,
  headshot feedback, muzzle flash, tracers, impact sparks, and three original synthesized sounds.
- A 138-check firearm acceptance scene (`game/tests/firearm_test.tscn`) plus smoke coverage for
  controller/HUD/input wiring, draw, aim, one damaging shot, and reload state.
- Local backup: every commit is mirrored to a bare repository outside the working tree, and
  `tools/local_backup.sh` writes a full-history bundle and archives test logs for each step. See
  `docs/05-production/local-backup.md`.
- Melee combat (E3-1): a three-hit punch combo (12/12/18 damage), held block with stamina drain
  and 85% front absorption, guard breaks, grab/drop, and a throw with landing impact damage. The
  player has 100 stamina, a gold stamina bar, target-name/health feedback, and a training dummy
  on the east sidewalk at `(7, 36)` that staggers, can be thrown, and resets 6 s after defeat.
  Four original synthesized melee sounds were added to the audio generator.
- World reactions (E3-1a): every punch now visibly winds up, extends, and alternates arms through
  a procedural shoulder rig synced to the melee phase machine. Every pedestrian on the street is a
  melee target with 30 health, flee/grab/throw reactions, knockout, and a 12 s recovery. Any
  ambient traffic car can be carjacked: the AI releases its path, reservation, and sensor, the
  driver is ejected as a fleeing pedestrian, and the stolen car joins the drivable `cars` group
  with the same handling as a parked car.
- A 144-check melee acceptance scene (`game/tests/melee_test.tscn`) covering the E3-1 and E3-1a
  contracts, plus new smoke coverage for pedestrian target groups and traffic carjacking.
- World streaming prototype: the slice's static block content is split into four 128 m cells,
  planned on worker threads, loaded asynchronously at 120 m, and unloaded at 160 m. Ground, lane
  paint, traffic signals, traffic, pedestrians, drivable cars, and mission markers stay global,
  so they survive cell unload/reload. A 60-second boundary sweep and new smoke checks verify
  visible-cell coverage, the 4 ms streaming budget, bounded memory, and stable entity identity.
- Deterministic demo capture driver (`--demo`) and the 34-second v0.1.0 demo video, published as
  a release asset.
- Forward obstacle sensor and brake lights on ambient traffic.
- Headlight beams on ambient traffic.
- Raised curbs, double-yellow centre lines, white edge lines, and zebra crosswalks. Lane paint
  stops at intersections.
- Layered car silhouettes (hood, trunk, roof, bumpers, skirts) and a player model with legs, arms,
  and shoes.
- Physical sidewalk slabs and curb steps, with player step-up assistance.
- A small lane graph for ambient traffic: waypoints between intersections, 55/25/20
  straight/right/left turns, and quadratic Bezier corner paths.
- `TrafficDirector` first-come-first-served intersection reservations.
- Fixed-time traffic signals: a 24-second north-south/east-west cycle with a deterministic
  per-intersection offset. Cars stop at red, commit through yellow within 13 m, and release the
  intersection while waiting. Visible two-lamp masts at every intersection, batched through
  `MultiMesh` and updated at 10 Hz.
- A dormant `F3` traffic overlay (`--traffic-debug` at launch) that draws lane centre lines, each
  car's remaining path, and colour-coded signal markers. It does no work while hidden.
- A shared `SidewalkGraph`: 100 corner nodes (four per block), 100 ring edges, and 64 crossing
  edges that exist only at painted crosswalks, for 164 edges in total. The graph is
  deterministic and fully connected.
- Pedestrians rebuilt as `CharacterBody3D` agents that A* route over the sidewalk graph, cross
  only at crosswalks, pick seeded destinations and idle pauses, steer around the player and
  cars, follow the sidewalk/road height, and collide with parked and moving cars.
- The `F3` overlay now also draws blue sidewalk edges, violet crossings, and cyan pedestrian
  routes; the on-screen title is `AI DEBUG`.
- A `pedestrians` screenshot scenario with walkers staged across a zebra crossing and the AI
  overlay enabled.
- Full controller parity: movement and steering on the left stick, camera on the right stick,
  analogue triggers for sprint/accelerate/brake, face buttons and d-pad for jump, interact,
  vehicle, retry, map, pause, and cancel, with per-action deadzones.
- An `InputGlyphs` autoload that tracks the last device and renders keyboard, Xbox, or PlayStation
  glyphs in the HUD hint, mission prompts, pause menu, and map footer; a `gamepad` screenshot
  scenario captures the controller set.
- A simulated-controller smoke pass that walks with the left stick and completes First Job using
  only gamepad events.
- Player traffic-impact response: knockback, hit damage, and respawn at zero health.
- A 30-second city soak test that checks traffic movement, turns, signal stops, and bounds, plus
  pedestrian movement, crossings, bounds, and building penetration, and a
  `--soak-seconds=600` 10-minute unattended acceptance run.
- Six-bus audio layout (Master, Music, SFX, Dialogue, Radio, Ambience), persistent volume and mute
  settings in `user://settings.json`, and a pause menu with live Master/Music/SFX sliders.
- Original synthesized sound prototypes with a reproducible generator: three footsteps, a seamless
  engine loop, UI click/confirm, cash, door, error, and impact. Save/load success and failure play
  confirmation and error cues.
- `Sfx` autoload with an eight-voice one-shot pool, a single engine loop that follows speed, and
  runtime audibility checks.
- Camera settings for mouse sensitivity, invert Y, and FOV, applied live and persisted in
  `user://camera_settings.json`.
- Pause menu save/load/quit actions with in-menu status feedback, plus a combined settings reset.
- Data-driven mission definitions: JSON schema, validation with file/line errors, a reusable
  objective runner, and one marker per step. First Job was rebuilt as data; `test_run.json` is a
  second one-step mission used by the smoke test.
- Mission checkpoints at mission start and after each objective, with `R` retry. Death, leaving a
  `vehicle_required` step, and `time_limit` expiry fail the run; failure hides markers and shows
  the reason. `checkpoint_run.json` is a third fixture that exercises all three conditions.
- Save v2: three manual slots plus a dedicated autosave slot, metadata (mission, state, cash,
  playtime, timestamp, 320×180 thumbnail), atomic temp-file writes, `.bak` recovery, and a pause
  menu slot selector with an explicit "Load autosave" action.
- Autosave on mission start/completion and on entering the cyan safehouse ring near spawn.
- v1 `user://savegame.json` migration into slot 1, with the legacy file archived as `.migrated`.
- North-up minimap above the health bar with the city grid, active objective, drivable cars,
  safehouse, rotating player arrow, and `N` indicator. Redraws at 10 Hz.
- Full-screen city map (`M`) with drag-pan, wheel-zoom, edge clamping, a shared icon legend, and
  pause/map input coordination.
- Shared `CityMap` projection and icon renderer, plus `MissionManager.get_active_marker()` for both
  maps.
- 279-check headless smoke coverage including audio buses, settings persistence, pause controls,
  the sound library, walking footsteps, camera look behavior, checkpoints/failure/retry, save v2
  slots/metadata/backups/interrupted writes/migration, autosave, the safehouse, minimap/full-map
  projection and open-close behavior, signal phases/stop rules/masts, and three missions run
  sequentially.
- A `map` screenshot scenario and the `map` capture in `docs/media/`.
- A `traffic` screenshot scenario showing signal masts and the F3 overlay, plus the capture in
  `docs/media/screenshot-traffic.png`.
- `tools/run_background.sh` for macOS: launches windowed runs with `open -g` so tests do not take
  focus from the current app. The perf probe also writes `user://sodium_perf.txt`.
- A `failed` screenshot scenario documenting the failure and retry HUD.
- A dormant `--perf` / `--perf-map` frame-time probe for 1080p measurements.

### Changed

- The canonical remote is now GitHub (`wert-coder/sodium`), public during pre-1.0 development.
  GitHub Actions runs the acceptance suite, and releases carry the source snapshot, test evidence,
  and demo. The local bare mirror, bundles, and archived logs continue to provide an independent
  copy. See `docs/06-adr/0007-github-remote.md`.
- Removed the retired alternate-host CI configuration and documentation, and consolidated the
  repository, issue tracking, and release process on GitHub.
- The procedural city now precomputes immutable block specs and clips them into streamed cells.
  The generation stream is unchanged, so buildings, traffic, and pedestrian spawns match the
  pre-streaming build exactly.
- Headless smoke coverage is now 401 checks, including melee and firearm wiring, cell
  partitioning, hysteresis, entity persistence, and streaming budgets.
- Mission prompts are authored with `{interact}` / `{retry_mission}` tokens and rendered through
  `InputGlyphs`, so the same data shows keyboard or controller buttons on the active device.
- Car throttle and brake read dedicated `accelerate`/`brake_reverse` actions, leaving movement
  actions for the player; the shared sensitivity setting now scales right-stick look as well as
  mouse look.
- The HUD hint, pause footer, and map footer refresh when the active device changes; the map can
  be panned with the left stick/d-pad and zoomed with the triggers.
- The HUD controls hint now includes `M` for the map.
- The pause menu and map screen are mutually exclusive; the open screen owns `Esc`.
- Render settings are tuned for the 16.6 ms budget at 1080p: 3D MSAA off, FXAA on, debanding on, a
  2048 px directional shadow map, and a 120 m shadow distance. After the signal masts landed the
  development M1 measured 15.3–15.9 ms at spawn and 16.2–16.7 ms with the map open. E2-9 added 14
  graph-navigating pedestrians; a back-to-back A/B measured them below noise (14.3 ms with versus
  15.8 ms without at spawn). Debug-build p95 spikes above the average under background CPU load;
  see `docs/03-technical/performance-budgets.md`.


- Mission content now lives in `game/data/missions/*.json`; `MissionManager` runs definitions
  instead of hardcoded coordinates. Saves record the definition id, title, active step, checkpoint,
  timer, and reward flag, while legacy saves without those fields still load.
- Saves now live in `user://saves/slot_0.json` (autosave) and `slot_1.json`–`slot_3.json` (manual)
  instead of a single `savegame.json`. `F5`/`F9` use the selected slot; `F9` falls back to the
  autosave when that manual slot is empty.
- Player death now fails the active mission before the normal city respawn. Retrying restores the
  checkpoint position, full health, the active step, and a fresh timer, and cannot pay a reward
  twice.
- Ambient traffic is now solid against the player, drivable cars, and other traffic, follows the
  road grid, and turns at intersections. Intersection reservations replace the old asymmetric
  cross-traffic yield, so turning traffic cannot gridlock.
- Ambient traffic no longer pre-brakes for the on-foot player. It hits and knocks them back
  instead, while still braking for the world, drivable cars, and other traffic.
- Pedestrians now walk the shared sidewalk graph instead of fixed square loops: they pick seeded
  destinations, pause at corners and destinations, cross only at zebra crossings, steer around
  the player and cars, and collide with cars. The `F3` overlay is now `AI DEBUG` and includes the
  sidewalk graph and pedestrian routes.
- `Esc` now opens the pause menu instead of only releasing the mouse; resuming recaptures it.
  The menu now also holds camera settings, save/load, reset, and quit.
- Brighter asphalt, sidewalk, curb, and lane-paint materials for dusk readability.

### Fixed

- The garage and used-car lot were unreachable by car: the safehouse plaza is a raised slab with a
  0.12 m sidewalk lip and no vehicle entrance. A marked service driveway now ramps from the west
  road to the plaza at `(-20, 45)`, with a lit sign and painted arrow. The economy suite drives a
  car through it from the road instead of teleporting into the bay.
- Vehicle condition only dropped in car-to-car collisions. Walls, buildings, and unreached curbs
  now apply the same crash damage, cooldown, sparks, and impact cue, while floor and driveway-ramp
  contacts are ignored. The economy suite adds a wall-impact check and a driveway-clearance check.
- The opening safehouse view had no pedestrians because all 64 walkers were distributed across the
  full 31 × 31-block city; the nearest could be about 90 m away. Twelve now start on the centre
  block and its four neighbours, and the smoke suite checks that at least six remain within 55 m
  of spawn (404 checks).
- The dedicated streaming suite now gates on p95 with a one-frame ceiling, while the smoke suite
  checks the one-frame ceiling; a single scheduling spike on a shared CI runner no longer fails
  the 4 ms assertion.
- The ground mesh sat 0.4 m above its collision surface, burying sidewalks, curbs, lane paint,
  and vehicle wheels.
- Curbs and sidewalks were visual only; the player and cars now collide with them and the player
  steps onto the slab instead of clipping through it.
- A save that cannot capture a thumbnail no longer leaves a stale image beside the slot; loading a
  corrupt slot now repairs it from the backup.
- Player and drivable-car collision masks now include the traffic layer.
- Traffic used to stop short of the player; it now makes contact, knocks the player back, and
  applies damage with a short invulnerability window.

## [0.1.0] — 2026-11-14

### Added

- Professional production documentation set: vision, GDD, TDD, art/audio direction, roadmap,
  risk register, QA plan, and architecture decision records.
- Playable greybox vertical slice of Sodium.
- Procedural 5×5-block city with roads, sidewalks, buildings, neon signs, and dusk lighting.
- Third-person character controller with mouse-look, sprint, and jump.
- Arcade vehicle with enter/exit (`F`).
- Ambient traffic and pedestrian loops.
- Mission "First Job": pick up a package, deliver it, earn $500.
- HUD: money, health, objective tracker, interaction prompts, speed readout, notifications.
- Save/load via `F5` / `F9` using a versioned JSON save.
- GitHub Actions validation workflow and issue/PR templates.
- Headless integration smoke test (24 checks) covering mission flow, economy, save/load, and
  vehicle transitions; wired into CI.
- Development screenshot harness (`--screenshot=spawn|pickup|car`) and verified captures in
  `docs/media/`.

### Changed

- Lighting polish for the dusk slice: higher ambient exposure, readable player fill, and working
  headlight beams on drivable cars.
- Corrected spawn-to-pickup distance in design docs from 26 m to 20 m.
