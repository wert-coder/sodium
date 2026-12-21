# Sodium

> A moody, open-world crime sandbox. One city. Many ways to get rich.

**Status:** Milestone 0.8 — Content build (in progress); a title screen with New Game and a one-time guided start, newest-save Continue, a shared live audio/camera/accessibility Settings panel with subtitle size and background, colour-blind cues, and reduced motion, priority-managed contextual prompts and objectives, a HUD split into focused widgets behind its stable facade, thirty authored contracts with dialogue, story acts 1–2 (*The Clearing House* and *The Collateral*, six chapters, one-time $2,500 and $4,000 payouts), a two-station car radio, district-scale city with PBR materials, Ash Row's clock tower, Kilnworks' brick stack, Meridian's glass Spire, five drivable vehicle classes including a motorbike, layered ambience, melee, world reactions, first-person firearms, cover, police response with pursuit cruisers, PIT manoeuvres, compliance arrests, and saved wanted state, shops, owned vehicles, progressive vehicle damage, car-to-car crash reactions, repeatable courier, theft, and shakedown work, and eight contacts with saved trust playable
**Latest pre-release:** [v0.3.0-dev.20261130](https://github.com/wert-coder/sodium/releases/tag/v0.3.0-dev.20261130) — source snapshot, acceptance logs, and the v0.1.0 demo
**Engine:** Godot 4.7.2 (GDScript)
**Platforms:** macOS, Windows, Linux (web export planned)
**Genre:** Third-person open-world action / crime sandbox with a first-person pistol view
**Setting:** Nightfall City

Sodium is an independent open-world game set in Nightfall City, inspired by the *structure* of
classic crime sandboxes: a dense city, drivable vehicles, pedestrian life, missions, and the
freedom to ignore all of it. The current build is a **district-scale city** — 31 × 31 blocks across
about 1.66 km, with downtown, commercial (Lowline), residential (Ash Row), industrial
(Kilnworks), and corporate (Meridian) neighbourhoods, PBR streets and facades, streamed interiors,
a living crowd, and layered city audio.

---

## Play the slice

### Requirements

- Godot **4.7.2** (standard build, not .NET) — https://godotengine.org/download
- macOS, Windows, or Linux with a dedicated or integrated GPU

### Run it

1. Open Godot 4.7.2.
2. Choose **Import**, select `game/project.godot`, and open the project.
3. Press **F5** (Run Project).

Or from a terminal:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path game
```

The first launch imports assets and may take a few seconds.

The **title screen** is the entry point. **New Game** starts a fresh session without deleting
saved games and opens the one-time guided start on a profile that has not seen it: a non-blocking
card teaches Move, Look, Sprint, the First Job pickup, and taking a car from real play, follows
the active input device for its glyphs, and skips with Backspace, B, or Circle. **Continue** is
enabled when a save exists and restores the newest readable save across the autosave slot and
manual slots 1–3; **Settings** opens the live audio, camera, and accessibility panel (the same
panel used by the pause menu); **Quit** exits. Every button is reachable by mouse, keyboard, or controller, and
hints switch to the device in use.

### Build a demo package

The demo pipeline exports Linux, Windows, and macOS packages with the project version, license,
credits, and a player-facing README:

```bash
# Requires the Godot 4.7.2 export templates (Editor → Manage Export Templates)
tools/build_demo.sh
```

Archives land in `build/demo/<version>/` with `SHA256SUMS`. The CI [demo build](.github/workflows/demo-build.yml)
runs the same script on a manual dispatch or a `v*` tag. The packages are unsigned; signing and
notarisation remain release-time work. See [demo-build.md](docs/05-production/demo-build.md).

### Validate and test

```bash
# Import/parse validation
./tools/verify_project.sh

# Headless integration test (551 checks: missions, checkpoints, save slots, autosave, minimap/map, shop map glyphs, signals, economy, vehicles, directional damage and skid audio, courier/theft/shakedown runs, traffic detours and pedestrian safety, pedestrian LOD, curbs, streaming, melee/firearm/police wiring, shop/garage/used-car/courier/chop-shop/shakedown wiring, carjacking, pedestrian targets, positional combat audio, cruiser sirens and map blips, hitmarker, audio, radio, settings, controller input and glyphs)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/smoke_test.tscn

# Title screen acceptance (82 checks: project entry scene, no-save Continue disabled with its reason, newest-save selection across the autosave and manual slots with ties and corrupt-slot fallback, New Game leaving saves intact, Continue restore with autosave guarded during game-scene construction, shared Settings live audio/camera changes and reset, focus-trapped modal close, quit signal, and device-following hints)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/title_test.tscn

# Guided start acceptance (76 checks: New Game handoff, direct-load and Continue suppression, first-run profile storage, Move/Look/Sprint/Pickup/Vehicle advancing from real player and mission state, device-following text, skip input, non-blocking presentation, and a completed profile staying quiet)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/guided_start_test.tscn

# Prompt manager acceptance (85 checks: priority tiers, ties and clearing, freed-source cleanup, HUD glyph re-rendering, street context yielding to shops, and mission failure outranking a shop and active courier run, surviving a failed-save load, then restoring both after retry)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/prompt_manager_test.tscn

# HUD acceptance (181 checks: widget composition under Root, facade field aliases, prompt and objective manager ownership, legacy hooks, money/heat/story/clock/weather/view rendering, vitals ramp, driving hint, vehicle strip and crash flash, radio readout and power, weapon/ammo/reticle/hitmarker/target, device glyph re-rendering, toast width and category colours, dialogue band, and the death/busted fade)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/hud_test.tscn

# Accessibility acceptance (58 checks: persisted defaults, clamping, and save round-trip, shared settings controls and reset, pause aliases, subtitle scale/band growth and solid backing, colour-blind heat and health ramps, softened damage flash, and reduced-motion shake suppression)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/accessibility_test.tscn

# World acceptance (1,109 checks: clock/weather, layered ambience and street events, rain grip and puddles, crowd/traffic schedules, animation state, foot grounding, hit reactions and falls, three camera modes and persistence, drivetrain/gearbox, weight transfer, raycast suspension, tyre slip, braking and handbrake balance, low-speed lock, directional panel damage and repair, shared vehicle explosions, blast damage, persistent wrecks, drive camera/audio, HUD body condition, skid marks and smoke, door glides, interiors including Lowline club and hotel lobbies, landmark signage, the Ash Row clock tower and anchors, Kilnworks' stack and dock anchors, industrial yard rooms, the Meridian Spire, exchange, trading floor, and concourse anchors, street furniture, Lowline poster columns/newspaper boxes/bike racks/utility cabinets/sandwich boards, Ash Row wheelie bins/notice boards/post boxes, Kilnworks oil drums/pallet stacks/tyre stacks, Meridian planter boxes/directory totems/bollard clusters, contract desk, eight contacts, thirty-contract catalog/progression, mission dialogue, branching approaches, phone, and the save round-trip)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/world_test.tscn

# Economy acceptance (684 checks: shop panel rows/refusals, multi-box ammo quantities and reserve cap, repair/repaint/recovery rows, garage transactions, vehicle condition, real driveway approach, curb/wall crash damage, used-car purchase, owned-condition save/load, missing-garage fallback, courier board/timer/payout/persistence, theft job/alarm/lock-up/persistence, shakedown pressure/payout/persistence, contact trust changes/save/load, safehouse rest, prompt precedence, ammo save/load)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/economy_test.tscn

# Melee acceptance (143 checks: combo, block, grab/throw, punch animation, pedestrian targets, carjacking with a visible driver exit, input spam, pause, driving lockout)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/melee_test.tscn

# Firearm acceptance (195 checks: bindings, first-person viewmodel, equip/aim, sight alignment, spread bloom, faster fire rate, body/headshot damage, reload, police loot, aimed-pistol panic, reactions, walls, vehicle lockout, police targets, recoil, casings, positional impacts, hitmarker)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/firearm_test.tscn

# Death and respawn acceptance (76 checks: lethal damage, knockout hold, 10% capped medical bill, safehouse respawn, invulnerability, mission retry)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/death_test.tscn

# Cover acceptance (48 checks: low/high classification, sight lines, scoring, agent states, drill wiring)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/cover_test.tscn

# Police acceptance (313 checks: per-district heat, thresholds, decay, delayed radio dispatch, patrol/investigate/search/chase, three liveries and duty kit, baton/pistol combat, aim wind-up, accuracy falloff, misses, cover, officer health/down/revive, loot drops, pursuit cruisers that close and hold, crew deployment and the twelve-officer roster cap, shunted-cruiser spin cap, rear-quarter PIT manoeuvres with cooldown, compliance arrests and fine, wanted-state save/load, siren lifecycle, lockdown roadblock, persistent cruiser wrecks, capped knockback, BUSTED overlay, HUD including the Ash Row, Kilnworks, and Meridian district names and the five-district heat tables, main wiring)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/police_test.tscn

# Ambient events acceptance (54 checks: deterministic scheduling, road/sidewalk staging, scripted race and breakdown motion, mugging interrupt and reward, single-event gating, actor cleanup)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/ambient_test.tscn

# Radio acceptance (131 checks: two-station registry, generated idents and six tracks, Radio bus/send, enter/exit and cross-car resume, power persistence, station cycling and per-station memory, track/ident sequencing and wrap, HUD readout, tree pause, slider, pause-menu station row, save exclusion, death cleanup)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/radio_test.tscn

# Story acceptance (347 checks: two-act schema validation and malformed-content rejection, chapter and beat sequencing across all thirty contracts, narration queueing behind contract dialogue, VO cue hooks with silent fallback, HUD story strip and story notifications, phone STORY tab with one card per act, $2,500 and $4,000 one-time rewards and epilogues, act-to-act handoff, save/load round-trip, duplicate-completion idempotency, and legacy-save reconciliation)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/story_test.tscn

# Vehicle damage acceptance (196 checks: wear curves, power/top-speed/brake loss, steering pull, smoke levels, stall/restart, HUD engine states, generated stall/restart audio, directional repair, car-to-car closing speed/push/spin, a live two-car shunt, traffic-subclass response, driverless crash recovery, owned-car wreck recovery, and damage persistence)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/damage_test.tscn

# Vehicle class acceptance (374 checks: five-class registry, prices, names, handling and damage scales, procedural bodies and rigs, bike rider and fork, class-named HUD, door geometry, traffic and drivable class mixes, garage/class persistence and legacy saves, five-row car lot, and theft payout scaling)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/vehicle_class_test.tscn

# 60-second streaming acceptance sweep across cell boundaries
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/streaming_test.tscn

# Routine 30-second city soak (traffic deadlock, signals, and pedestrian navigation)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/traffic_soak.tscn

# 10-minute unattended acceptance soak (same physics ticks, no real-time wait)
/Applications/Godot.app/Contents/MacOS/Godot --headless --fixed-fps 60 --path game res://tests/traffic_soak.tscn -- --soak-seconds=600

# Frame-time probe at 1080p (prints avg/p95/max, draw calls, and triangles, then quits)
/Applications/Godot.app/Contents/MacOS/Godot --path game --disable-vsync --resolution 1920x1080 -- --perf
/Applications/Godot.app/Contents/MacOS/Godot --path game --disable-vsync --resolution 1920x1080 -- --perf-map

# Capture a deterministic view for visual review
/Applications/Godot.app/Contents/MacOS/Godot --path game -- --screenshot=pickup
/Applications/Godot.app/Contents/MacOS/Godot --path game -- --screenshot=shoot

# macOS: keep a windowed run out of the foreground, block its input, and restore focus
./tools/run_background.sh --path "$PWD/game" --resolution 1280x720 -- --screenshot=pickup

# Record the scripted demo through Movie Maker (AVI; encode to MP4 separately)
/Applications/Godot.app/Contents/MacOS/Godot --path game --resolution 1280x720 \
  --write-movie demo.avi --fixed-fps 30 -- --demo
```

Screenshot scenarios are `title`, `guided_start`, `spawn`, `pickup`, `car`, `sidewalk`, `pause`, `failed`, `map`,
`traffic`, `pedestrians`, `pedestrian_activity`, `street_commerce`, `street_vendor`, `street_activity`, `gamepad`, `punch`, `shoot`, `police`, `officers`, `pursuit`, `loot`, `downtown`, `skyline`, `park`,
`economy`, `carlot`, `courier`, `theft`, `intimidation`, `dawn`, `day`, `dusk`, `rain`, `storm`,
`first_person`, `crouch`, `jobs`, `phone`, `story`, `radio`, `radio_kiln`, `bench`, `facade`, `edge`, `coast`, `interior`,
`interior_apartment`, `interior_boutique`, `interior_cafe`, `interior_club`, `interior_home`,
`interior_hotel`, `interior_office`, `interior_pickup`, `interior_service`, `interior_upper`,
`interior_upper_room`, `landmark`, `lowline`, `night_street`, `street_props`, `ash_clock`,
`kilnworks`, `storefront`, `vehicle_prompt`, `vehicle_exit`, `vehicle_drive`, `vehicle_damage`,
and `vehicle_skid`.
Images are written to
`~/Library/Application Support/Godot/app_userdata/Sodium/`
on macOS (`user://sodium_screenshot_<scenario>.png` in Godot paths). On macOS,
`tools/run_background.sh` launches windowed runs with `open -g`, so they do not take focus from
the current app.

### Local backup

GitHub is the canonical remote, not the only copy. Every commit is mirrored to
`~/Projects/sodium-backups/sodium.git` by the tracked post-commit hook (enable it
once with `git config core.hooksPath .githooks`). After a finished step, write a full-history
bundle and archive the test logs:

```bash
./tools/local_backup.sh /path/to/smoke.log /path/to/melee.log /path/to/firearm.log
```

See [`docs/05-production/local-backup.md`](docs/05-production/local-backup.md) for restore
commands and rules.

### Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Move | `W` `A` `S` `D` | Left stick |
| Look | Mouse | Right stick |
| Sprint | `Shift` (hold) | `RT` / `R2` (hold) |
| Jump | `Space` | `A` / Cross |
| Crouch | `C` | L3 |
| Cycle camera | `V` | R3 |
| Jobs & log | `J` | Pause menu → Jobs & Log |
| Phone | `P` | Pause menu → Phone |
| Bandage a wound | `H` | D-pad Up |
| Enter / exit vehicle | `F` | `Y` / Triangle |
| Radio on/off (driving) | `T` | D-pad Right |
| Next station (driving) | `Y` | D-pad Left |
| Handbrake (driving) | `Space` | `LB` / `L1` |
| Interact (missions) | `E` | `X` / Square |
| Punch / throw | `LMB` | `RB` / `R1` |
| Block / aim | `RMB` (hold) | `LB` / `L1` (hold) |
| Grab / drop | `G` | D-pad Down |
| Draw pistol / equip fists | `2` / `1` | D-pad Right / Left |
| Fire | `LMB` | `RB` / `R1` |
| Reload | `R` | D-pad Up |
| Retry after mission failure | `R` | D-pad Up |
| Map | `M` (drag to pan, scroll or `+`/`-` to zoom, `M`/`Esc` to close) | View / Create (stick pans, triggers zoom, `B` closes) |
| Traffic debug overlay | `F3` | — |
| Save / load | `F5` / `F9` (selected slot; `F9` falls back to autosave) | — |
| Pause / release mouse | `Esc` | Menu / Options (`B` closes) |

HUD hints, mission prompts, the pause menu, and the map footer switch glyphs as soon as the
active device changes. See [`docs/02-game-design/controls.md`](docs/02-game-design/controls.md)
for deadzones, sensitivity, and the full binding table.

### Screenshots

| Title screen | Spawn |
| --- | --- |
| ![Title screen over an original night skyline with New Game, Continue enabled for the latest autosave (First Job, $250), Settings, Quit, the 0.6.0-dev version tag, and keyboard hints](docs/media/screenshot-title.png) | ![The player standing on the avenue below the safehouse porch and ammo kiosk at dusk, with cash, heat, vitals, and the First Job objective on the HUD](docs/media/screenshot-spawn.png) |

| Guided start (New Game) | Pickup | Driving |
| --- | --- | --- |
| ![First-run guided start card at the top of the HUD reading GUIDED START · 1 / 5, Move, “Move with WASD. The gold marker leads to your first job.”, and “Backspace — Skip guide” over the avenue and the First Job objective](docs/media/screenshot-guided-start.png) | ![First Job objective and the glowing pickup marker seen through the reception doorway from the street](docs/media/screenshot-pickup.png) | ![A red sedan stopped at a downtown crossing at dusk, seen from the chase camera with the driving HUD, radio line, and body condition](docs/media/screenshot-car.png) |

| Physical sidewalk and curb |
| --- |
| ![Player standing on the raised sidewalk](docs/media/screenshot-sidewalk.png) |

| Melee punch animation | First-person pistol fire |
| --- | --- |
| ![Player throwing a right cross at the training dummy, with the attacking arm extended, the guard hand at the jaw, and a target card naming the dummy above a segmented health bar](docs/media/screenshot-punch.png) | ![First-person view down the pistol sights at the training dummy with a tracer, muzzle flash, ammo panel, and a target card naming the dummy above a segmented health bar](docs/media/screenshot-shoot.png) |

| Police response | Police pursuit and roadblock | Police loot drop |
| --- | --- | --- |
| ![Two officers in caps and vests aim pistols across a downtown street at night, a health strip over one of them and the HUD showing WANTED heat](docs/media/screenshot-police.png) | ![A dark police cruiser with a glowing red light bar stopped in the road at night, two pedestrians crossing in the foreground, and the HUD showing LOCKDOWN heat](docs/media/screenshot-pursuit.png) | ![A downed officer leaves a glowing pistol pickup on the road while the HUD shows WANTED heat](docs/media/screenshot-loot.png) |

| Police crew deployment | Arrest and BUSTED overlay |
| --- | --- |
| ![Two officers deployed from a cruiser, both on the near side with sidearms drawn and aimed toward the suspect, the cruiser's light bar glowing red and blue behind them during a WANTED response at night](docs/media/screenshot-deployment.png) | ![A BUSTED overlay reading Fine $37 — heat cleared and Released at the safehouse — heat cleared, with the HUD showing DOWNTOWN · CALM, 0 / 100 HEAT, $213 cash, and the First Job objective Mission failed — You were arrested](docs/media/screenshot-arrest.png) |

| Police uniforms |
| --- |
| ![Patrol, traffic, and sergeant officers standing side by side in navy, hi-vis lime, and white shirts with dark vests, badges, radios, duty belts, holsters, and readable POLICE tabs](docs/media/screenshot-officers.png) |

| Player walking gait | Police two-handed aim |
| --- | --- |
| ![Player mid-stride on the avenue with the imported walk cycle extending one leg and swinging the opposite arm](docs/media/screenshot-walk.png) | ![Patrol, traffic, and sergeant officers holding a two-handed pistol aim at chest height with the barrels pointed forward](docs/media/screenshot-officers-aim.png) |

| Downtown avenue | Long skyline |
| --- | --- |
| ![Downtown street canyon with lit towers, storefronts, and neon](docs/media/screenshot-downtown.png) | ![Layered avenue leading toward the downtown towers at dusk](docs/media/screenshot-skyline.png) |

| Brick residential frontage |
| --- |
| ![Sunlit weathered brick frontage with real masonry relief, narrow windows, downpipes, a meter box, and a pink awning over dark glazing](docs/media/screenshot-masonry.png) |

| Industrial yard |
| --- |
| ![A brick Kilnworks shed with a pale sawtooth roof, a ground-level loading canopy, a pallet stack on the kerb, traffic signals, and crosswalks, with the HUD labelled KILNWORKS · CALM](docs/media/screenshot-industrial.png) |

| Kilnworks and the brick stack |
| --- |
| ![A tall brick stack with two shorter flues rising above a brick boiler house on the Kilnworks plaza at dusk, with the HUD labelled KILNWORKS · CALM and the Night Shift objective](docs/media/screenshot-kilnworks.png) |

| Meridian Spire | Meridian concourse |
| --- | --- |
| ![The slender 168 m Meridian Spire rising above the surrounding towers in daylight, with the HUD labelled MERIDIAN · CALM and the Opening Bell objective](docs/media/screenshot-meridian.png) | ![Inside the Meridian transit concourse, a wide information desk sits before the elevator while a plant stands to the right, with the HUD labelled MERIDIAN · CALM and the Ask about work prompt](docs/media/screenshot-interior-concourse.png) |

| Park | Full city map |
| --- | --- |
| ![Park with grass, crossed paths, trees, benches, and planters surrounded by buildings](docs/media/screenshot-park.png) | ![Full city map with the street plan, district labels for Ash Row, Lowline, Meridian, Downtown, and Kilnworks, player, objective, cars, safehouse, and legend](docs/media/screenshot-map.png) |

| Shopfront | Inside the shop |
| --- | --- |
| ![A Lowline shopfront with a pink neon band, an open doorway showing a lit interior, pilasters, bollards, and a grey pavement bin](docs/media/screenshot-storefront.png) | ![Shop interior with a counter, stocked shelving, ceiling lights, and the open street doorway](docs/media/screenshot-interior.png) |

| Boutique | Café |
| --- | --- |
| ![Boutique interior with hanging clothes on side rails, a folded-stock table, wall shelves, and a green door](docs/media/screenshot-interior-boutique.png) | ![A café interior with a service bar, menu board, tables, and an open doorway to the street](docs/media/screenshot-interior-cafe.png) |

| Residential entry hall | Office reception |
| --- | --- |
| ![Residential lobby with a mailbox bank, console, coat rack, bench, framed art, and elevator](docs/media/screenshot-interior-home.png) | ![Office reception with a desk, whiteboard, waiting bench, plant, and elevator](docs/media/screenshot-interior-office.png) |

| Stair from the shop floor | Upper workroom |
| --- | --- |
| ![A ground-floor office with a reception counter, an open stair rising through the ceiling slot, and a handrail](docs/media/screenshot-interior-upper.png) | ![An upper workroom with a desk, lamp, storage crates, cabinet, and framed wall art](docs/media/screenshot-interior-upper-room.png) |

| Mixed-use apartment above a shop |
| --- |
| ![An apartment above a shop with a bed, nightstand lamp, wardrobe, sofa, coffee table, and framed wall art](docs/media/screenshot-interior-apartment.png) |

| Lowline club | Lowline hotel lobby |
| --- | --- |
| ![A magenta-lit club with an underlit bar counter, DJ booth and speaker towers, and dance-floor light strips](docs/media/screenshot-interior-club.png) | ![A hotel lobby with a reception desk and bell, a key-cubby board behind it, a waiting bench, and elevator doors](docs/media/screenshot-interior-hotel.png) |

| Café service counter | First Job pickup |
| --- | --- |
| ![A café bar with the coffee counter and a Buy coffee prompt](docs/media/screenshot-interior-service.png) | ![An office reception with a glowing pickup marker, front desk, stairs, and a Pick up package prompt](docs/media/screenshot-interior-pickup.png) |

| Vehicle entry prompt |
| --- |
| ![A red sedan at dusk with the player standing behind it and an Enter vehicle prompt](docs/media/screenshot-vehicle-prompt.png) |

| Driven sedan cornering | Directional panel damage |
| --- | --- |
| ![A dark-red sedan rolling down a daylight street at 35 km/h, seen from the chase camera](docs/media/screenshot-vehicle-drive.png) | ![A red sedan with a smoking front end and 28% body condition, with FRONT damage named on the driving HUD](docs/media/screenshot-vehicle-damage.png) |

| Handbrake skid trails |
| --- |
| ![A red sedan at the end of a handbrake turn with soft smoke puffs and dark tyre marks behind it](docs/media/screenshot-vehicle-skid.png) |

| Driving HUD at 1080p |
| --- |
| ![A damaged red sedan with the driving HUD naming MARROW 4-DOOR and its body condition at the lower right, vitals at the lower left, police heat, objective, minimap, and control hints](docs/media/screenshot-hud-driving.png) |

| Night street lighting |
| --- |
| ![A working sodium streetlight pools warm light on a downtown corner at night, with lit windows, pedestrians, and a marked crossing](docs/media/screenshot-night-street.png) |

| Lowline at night | Lowline landmark |
| --- | --- |
| ![A rainy Lowline street at night with a teal neon band above the shopfronts, awnings, a lit shop, and the HUD and police panel labelled LOWLINE](docs/media/screenshot-lowline.png) | ![Looking up at the Lowline landmark tower at night, with an oversized gold sign board and neon underline on its lower tier, lit windows, and a neon crown band near the top](docs/media/screenshot-landmark.png) |

| Lowline street prop kit |
| --- |
| ![A dusk Lowline curb with a glowing poster column, teal and yellow newspaper boxes, a bike rack holding two parked bikes, and a utility cabinet](docs/media/screenshot-street-props.png) |

| Ash Row and the Ash Clock |
| --- |
| ![A tall brick Ash Clock tower with a cream clock face and hands rising above Ash Row's brick terraces at dusk, with a blue wheelie bin and teal post box on the kerb, the HUD labelled ASH ROW · CALM, and the Rent Day objective](docs/media/screenshot-ash-clock.png) |

| Rain puddles and wet asphalt |
| --- |
| ![A rainy dusk avenue with wet asphalt reflecting streetlights and shop windows, lane paint, and falling rain](docs/media/screenshot-puddles.png) |

| Safehouse |
| --- |
| ![A two-storey brick safehouse with a lit porch, green shutters, sash windows, stone quoins, a gable roof, and a SAFEHOUSE sign on a downtown corner at dusk](docs/media/screenshot-safehouse.png) |

| Safehouse services | Service driveway | Used-car lot | Courier board | Chop shop | Shakedown board |
| --- | --- | --- | --- | --- | --- |
| ![A lit ammo kiosk on the night sidewalk with a Buy 24 rounds prompt, the safehouse porch and sign to the left, and office towers behind](docs/media/screenshot-economy.png) | ![A car on the marked service entrance from the west road, with the entrance sign, garage, and used-car lot beyond](docs/media/screenshot-driveway.png) | ![The orange used-car lot with its USED CARS / From $600 sign, the purchased sedan in its stall, the repair bay, and the plaza beyond](docs/media/screenshot-carlot.png) | ![Amber courier board in the safehouse plaza with its start-run prompt and the First Job objective on the HUD](docs/media/screenshot-courier.png) | ![A yellow Vulture GT outside the chop shop, with the CHOP SHOP sign, a marker over the car, and the live theft objective](docs/media/screenshot-theft.png) | ![Violet shakedown board on a downtown sidewalk with its sign, a debtor under a violet marker, and the live hold-at-gunpoint objective](docs/media/screenshot-intimidation.png) |

| Pause and audio settings | Mission failure and retry |
| --- | --- |
| ![Pause menu with audio, camera settings, save slots, quit, and the 0.6.0-dev build tag](docs/media/screenshot-pause.png) | ![Mission failed HUD with retry prompt](docs/media/screenshot-failed.png) |

| Phone contracts |
| --- |
| ![Phone open to the CONTRACTS tab with a header reading 30 CONTRACTS · 8 CONTACTS · 3 MESSAGES and five tabs (CONTRACTS 30, JOBS 3, STORY 1, CONTACTS 8, MESSAGES 3), showing First Job complete, The Short Straw available to start, and the next contracts locked, above the city-map and close actions](docs/media/screenshot-phone.png) |

| Phone story act |
| --- |
| ![Phone open to the STORY tab with five tabs (CONTRACTS 30, JOBS 3, STORY 1, CONTACTS 8, MESSAGES 3), scrolled across the act handoff to show Act 1's final chapter The Closing Book COMPLETE at 5/5 beats and its epilogue card, then ACT 2 · 0 / 3 CHAPTERS with The Collateral, its tagline and summary, REWARD $4,000 · ON COMPLETION, and CH 1 The Opening Position ACTIVE, while the HUD strip reads ACT 2 · THE COLLATERAL · CH 1/3 and the objective is Opening Bell](docs/media/screenshot-story.png) |

| Car radio — SODIUM FM | Car radio — KILN FM |
| --- | --- |
| ![A red sedan stopped at a downtown crossing at 15:30, seen from the chase camera with pedestrians on the crossing ahead, the HUD story strip ACT 1 · THE CLEARING HOUSE · CH 1/3, the objective First Job — Pick up the package — 24 m, a Narrator subtitle reading “Every district keeps a book. Lowline keeps its lies in the till. Learn the streets, courier - the rest of the city is listening.”, an F — Exit vehicle prompt above the driving hint W/S throttle/brake · A/D steer · Space handbrake · T radio · Y station · F exit · M map, and the lower-right readout 88.4 SODIUM FM · Lowline Nights above MARROW 4-DOOR · BODY 100%](docs/media/screenshot-radio.png) | ![The same parked red sedan at 15:30 with the same HUD strip, objective, Narrator subtitle, exit prompt, and driving hint, with the lower-right readout changed to 101.9 KILN FM · Slag & Steam above MARROW 4-DOOR · BODY 100%](docs/media/screenshot-radio-kiln.png) |

| Mission dialogue |
| --- |
| ![Rosa's opening line in a subtitle band above the controls hint, with the First Job objective, cash, heat, and minimap on screen](docs/media/screenshot-dialogue.png) |

| Traffic lights and the F3 debug overlay | Pedestrians on the sidewalk graph |
| --- | --- |
| ![A night intersection from above with the lane and light debug overlay, crosswalk stripes, signal poles, and the HUD](docs/media/screenshot-traffic.png) | ![Pedestrians crossing at a zebra crossing with the sidewalk graph and route overlay](docs/media/screenshot-pedestrians.png) |

| Street bench and secondary idles |
| --- |
| ![A walker seated on a sidewalk bench while nearby walkers hold a phone, smoke, talk, and lean](docs/media/screenshot-pedestrian-activity.png) |

| Controller glyphs | Full city map |
| --- | --- |
| ![Gamepad HUD showing stick, trigger, and face-button prompts](docs/media/screenshot-gamepad.png) | ![Full city map with the street plan, district labels for Ash Row, Lowline, Meridian, Downtown, and Kilnworks, player, objective, cars, safehouse, and legend](docs/media/screenshot-map.png) |

Captured from the current build with the in-project screenshot harness.

### Demo

The v0.1.0 capture is attached to the
[current GitHub pre-release](https://github.com/wert-coder/sodium/releases/tag/v0.3.0-dev.20261130)
together with the current source snapshot and the acceptance-test logs. The repository also hosts
the issue tracker, pull requests, CI, and release assets.

### What works today

- Third-person character controller with mouse-look and right-stick camera, an articulated walk
  cycle with arm swing, bob, lean, jump tuck, landing dip, coyote time, jump buffering, three
  on-foot paces (Alt walk, default jog, Shift run) with sprint FOV blending, and an analogue stick
  that scales pace with deflection; running is never gated by a resource, so chases stay at full
  speed; the chase camera sits slightly over the right shoulder so the player reads in the
  lower-left third and the street ahead stays clear; drawing the pistol blends into a first-person
  view with a procedural viewmodel, and holstering or driving returns cleanly to the chase camera
- Full controller parity for movement, camera, sprint, jump, interaction, vehicles, pause, and map,
  with deadzones and glyphs that switch between keyboard, Xbox, and PlayStation labels
- Title screen and one-time guided start: **New Game** opens a fresh session with a non-blocking
  five-step coach (Move, Look, Sprint, the First Job pickup, and taking a car) that advances from
  real play, follows the active device for its glyphs, and skips with Backspace, B, or Circle;
  completion is stored outside the save slots, so Continue, captures, and later sessions stay quiet
- Priority-managed prompts: mission failure and retry outrank a nearby shop or active side job,
  which outrank street furniture and vehicle hints; the mission's own step text remains the
  fallback, ties keep the most recently registered source, and freed owners drop out
- Melee combat: a three-hit punch combo with a procedural shoulder/arm rig that visibly winds up,
  extends, and alternates hands; a held block that absorbs 85% of front damage; grab/drop and
  throws; target-health feedback; a training dummy at `(7, 36)` and every pedestrian on
  the street are valid targets
- Firearms: a 12-round pistol with reserve ammo and hitscan shots; drawing it enters first person,
  held aim zooms and tightens spread, locks facing, and slows movement; 0.16 s between shots; 26
  body / 52 headshot damage; manual and automatic reloads; muzzle flash, tracers, impact sparks,
  and a gold/red hit marker. Shot pedestrians are knocked down, then flee; every existing melee
  target accepts firearm damage. Downed officers drop a glowing pistol or ammo pickup that adds
  reserve rounds when collected
- Cover queries and simple cover AI: a reusable query samples nearby geometry, classifies low
  (crouch) and high (stand) cover against a threat's sight line, and scores the safest point. A
  cover drill southeast of the safehouse sends a trainee behind two concrete barriers whenever the
  player fires, then returns them home after 6 s
- Health, death, and respawn: lethal melee or traffic damage fails the active mission, fades in a
  knockout screen, and wakes the player on the safehouse sidewalk after 2.2 s. The medical bill is
  10% of cash on hand, capped at $500; a two-second grace period prevents an immediate re-hit.
  Saves taken during the hold store the safehouse respawn, never a dead body
- Safehouse plaza economy: a yellow ammo counter west of the safehouse sells 24-round packs for
  $80 (240-round shop cap), a blue garage bay repairs the current car instantly for $1.50 per
  missing condition point with a $40 minimum, rounded up to $10, and an orange used-car lot sells
  five classes: the Marrow 4-door sedan ($600), Vesper GT coupe ($3,200), Rook V8 muscle car
  ($4,500), Hauler van ($2,400), and Wasp motorbike ($900). Each walk-up opens a paused panel with priced rows; the ammo row
  carries a box stepper, and the minimap and full map give the three shops distinct glyphs. An
  amber courier board on the east side of the plaza starts a
  randomized three-minute delivery run for $200; the objective panel and both maps point to the
  drop, and a run resumes after save/load. A gold chop-shop shutter beside it pays $350 for a
  marked Vulture GT driven back to its 7 m lock-up within four minutes; entering the car trips a
  25-heat alarm, and an active theft also resumes after save/load. A violet shakedown board on the
  west sidewalk pays $300 to hold a debtor at gunpoint for three seconds within 5 m and 150 s;
  completion reports 20 heat, and the active debtor, timer, and pressure resume after save/load.
  Crashes with cars, walls, and curbs remove condition without disabling the car; a marked service
  driveway on the plaza's west edge lets a car reach the garage and lot. Owned-car class, paint,
  and condition are saved; legacy saves resolve to the sedan. The safehouse itself restores
  health, clears heat, and autosaves; ammo is saved with the player, and loading returns the owned
  car to its lot
- Eight contacts with relationship state: Rosa the fixer, Kade the fence, Mara the landlady,
  Nell the bookkeeper, Hollis the Kilnworks foreman, Wren the rail clerk, Sable the Meridian
  broker, and Ivo the Spire concierge start at 12, 8, 10, 6, 9, 7, 6, and 8 trust. Delivering parcels and finishing missions build Rosa; handing over cars and
  collecting debts build Kade, while expiries and blown runs cost 2. Ash Row contracts credit Mara
  or Nell through each mission's authored `giver`, Kilnworks contracts credit Hollis or Wren, and
  Meridian contracts credit Sable or Ivo, so a payout cannot be counted twice. Trust clamps to 100 and reads as `STRANGER`, `KNOWN`,
  `TRUSTED`, or `INNER CIRCLE`, and saves with the game. The contract desk's `CONTACTS` tab shows
  every score, the next threshold, lifetime completed/failed counts, and the last reason; a tier
  reached during a job is recorded in the notification log without replacing the job's own payout
  or failure toast
- Phone (`P`): a paused device with `CONTRACTS`, `JOBS`, `STORY`, `CONTACTS`, and `MESSAGES` tabs.
  Contracts list the thirty authored missions in order with status, giver, steps, and pay; an
  available contract starts from the phone. Jobs mirror the three side jobs with status, distance,
  and pay; the story tab shows one card per act with title, tagline, summary, reward state, and
  ACTIVE/COMPLETE/LOCKED state, followed by that act's chapter cards with status, beat progress,
  closing contract, latest narrator thread, and the epilogue once complete; contacts show each
  trust bar, tier, next threshold, lifetime counts, and last reason; messages list the
  notification feed newest first. A city-map shortcut closes the phone into the full map, and the
  pause menu exposes the phone for controller users
- Story acts 1–2 — *The Clearing House* and *The Collateral*: a data-driven narrative layer over
  the thirty-contract catalog. Act 1 has three chapters — First Mile (Lowline, closes on Last
  Light), The Rent Roll (Ash Row, closes on Clock Out), and The Closing Book (Kilnworks, closes on
  Closing Book) — with fifteen narration beats, an epilogue, and a $2,500 reward. Act 2, *The
  Collateral*, opens when Act 1 closes: The Opening Position (closes on Quiet Tape), The Short Side
  (closes on After Hours), and The Last Guest (closes on Last Guest) carry sixteen more beats, an
  epilogue, and a $4,000 reward. Every beat and epilogue has a logical VO cue hook and a
  silent-subtitle fallback. Story lines queue behind contract dialogue so a contract's start or
  closing line is never overwritten; the outgoing act closes and pays before the next act's opening
  beat, chapter opens and act completion post story-category toasts and feed entries, the HUD
  carries an act/chapter strip, and the phone lists each act's chapters. Progress saves in a
  `story` block, while older saves derive chapter state from completed contracts without replaying
  narration or paying an old reward again
- Car radio: two original stations across eight generated WAVs. SODIUM FM 88.4 plays night-drive
  synthwave (*Lowline Nights*, *Meridian Glass*, *Ash Row Rain*); KILN FM 101.9 plays furnace-shift
  industrial (*Slag & Steam*, *Gatehouse Static*, *Stack Light*). Each station plays its ident
  before its playlist, entering a car resumes the current station and track position across cars,
  `T` / D-pad Right toggles power, and `Y` / D-pad Left cycles stations while driving. The HUD
  readout names the frequency, station, and track; radio state is session-only and never enters a
  save
- Per-district police heat: gunshots and pedestrian assaults raise a local meter that holds for
  8 s, then decays at 3/s. Six visible foot patrols walk the sidewalk graph with articulated rigs
  dressed as patrol, hi-vis traffic, or white-shirt sergeant officers, each with a badge, radio,
  bodycam, duty belt, holster, and readable `POLICE` tabs; crossing patrol alert, wanted, or
  lockdown sends up to six officers to search the scene before returning home. Wanted adds a
  black-and-white pursuit cruiser that ignores signals and takes turns toward the player; lockdown
  adds a second cruiser and parks one across the approach lane with its light bar running. A
  wanted or lockdown cruiser that closes from behind with a speed advantage can PIT a suspect car
  on its rear quarter, yawing it out of line with a 6 s cooldown. A suspect on foot who is wanted,
  unarmed, nearly stationary, and within 2.6 m of an active officer for 1.5 s is arrested: the
  district's heat clears, a 15% (capped at $750) cash fine is charged, the BUSTED overlay appears,
  the player is returned to the safehouse sidewalk, and the active contract or side job fails.
  The HUD shows the current district's tier and heat, the safehouse or a respawn clears the
  response, and saves carry a `police` block so a wanted district reloads with its heat, tier,
  crime and arrest counters, and a fresh response dispatch
- Procedurally generated 31 × 31-block city (~1.66 km) with an authored irregular street plan:
  block widths run 34–47 m and roads 9.5–21.5 m, with a surveyed district table for five
  districts, tiered buildings, lit window grids, ground-floor storefronts, rooftop props, neon,
  parks, plazas, roads, sidewalks, a full day-night cycle, five weather states, wet-grip handling,
  and rain puddles. The west and north residential terraces are Ash Row: working rowhouses around
  the 43.5 m Ash Clock tower, with wheelie bins, notice boards, post boxes, bike racks, and
  utility cabinets on its kerbs. The east and south rail belt is Kilnworks: working sheds around
  a 68 m brick stack, with oil drums, pallet stacks, and tyre stacks on its kerbs, plus a
  warehouse and workshop you can walk into. The north-east belt is Meridian: glass towers around
  a 168 m Spire, with clipped planters, directory totems, and bollard clusters on its paving,
  plus an exchange reception, trading floor, and transit concourse you can enter
- Time-and-weather schedules: rush-hour commuters hurry, nightlife lingers, rain sends the crowd
  indoors and shrinks the visible ring, and traffic flow follows the clock and road wetness
- Layered city ambience: day and night traffic beds crossfade through dawn and dusk, rain and
  storm thunder ride their own weather layer, a distant construction site clanks across the east
  district, and a seeded scheduler places off-screen sirens, horns, and dogs around the player;
  the pause menu mixes the Ambience bus separately
- Shared humanoid animation state machine: idle, walk, run, aim, hit, and death resolve from real
  speed and combat state with hysteresis; the player and crowd scale their walk cycles and lean
  into a run while guards, flinches, knockdowns, and respawns blend cleanly
- 577 enterable ground-floor frontages across four archetypes and twelve floor plans (including a
  Lowline club, hotel lobbies, Kilnworks' warehouse and workshop, and Meridian's exchange
  reception, open trading floor, and concourse), with real carved doorways, batched furniture,
  practical lighting, and twelve climbable upper floors dressed as apartments or workrooms; seven
  shops carry a mixed-use dwelling above them
- Static city content streamed in 196 128 m cells with asynchronous planning, hysteresis, and a
  7 ms p95 frame budget; batched building masses and streetlight fixtures keep resident cells at
  149–201 nodes and 12–15 practicals, while cars, pedestrians, signals, and mission markers persist
  across unload/reload
- Raycast vehicle chassis for the driven sedan: four suspension rays track the road under each
  wheel, the body heaves and rolls with terrain and weight transfer, and a pure five-speed
  drivetrain feeds a bicycle tyre model with front/rear slip, a friction circle, wet grip, and a
  rear-only handbrake. A 390 Nm engine pulls the sedan to a 28 m/s street ceiling, 1.65 g dry grip
  turns a city corner at speed, and a 20 cm step-up lets the body mount 12 cm curbs instead of
  stopping dead at them. Reverse steering is solved in each wheel frame, so backing up turns the
  nose the correct way, and the chase camera adds a speed-scaled FOV stretch and a longer arm,
  holds mouse/right-stick free-look for 1.6 s, then eases back behind the car. The HUD swaps its
  on-foot verbs for throttle, brake/reverse, steer, handbrake, and exit. Animated enter/exit door
  glides remain, including carjacking any ambient traffic car: the AI driver is pulled out as a
  fleeing pedestrian and the stolen car stays drivable after exit. Five drivable classes —
  sedan, coupe, muscle, van, and motorbike — have original procedural bodies and class-aware
  top speed, power, brakes, grip, steering, and damage taken; the bike carries a rider and a
  turning fork, and the eight street cars plus the 48-car ambient fleet mix all five classes
- Vehicle class ownership: the garage persists one owned class with its paint, condition, and
  panel damage, mapping legacy `vehicle_id` saves to the sedan. Chop-shop hand-overs scale by
  class ($350 sedan to $530 muscle), and the driving HUD strip names the current class above the
  body condition
- Directional crash damage: a local impact point classifies into front, rear, left, or right,
  each zone accumulates up to 100, paint-tinted dent patches appear on the struck panels, front
  damage dims the headlights, and garage repair clears the panels and lamps. While driving, the
  HUD names the vehicle class and shows the body percentage above the speedometer, names the worst
  panel, and pulses on a hit.
  The chase camera widens with speed and shakes on impact; engine, rolling-tyre, and skid loops
  follow the car; hard slides leave two curved world-space tyre trails plus short-lived billboard
  smoke
- Car-to-car crash reactions: every car compares closing speed along the contact normal, so cars
  travelling together do not wear each other down while a head-on carries both speeds. A 5 m/s
  shunt damages both struck panels, pushes the bodies apart, and kicks an off-centre nose into a
  brief spin-out; the pair shares a 0.7 s cooldown, three sparks mark the contact, and the crash
  mix is positional for ambient shunts and non-positional for a player hit. Struck traffic releases
  its intersection and coasts out of the spin before the lane AI resumes, a parked car can be
  shunted without a driver, and a recycled traffic car returns repaired
- Ambient traffic that follows the grid, turns at intersections, detours around stopped cars and
  small obstructions when a side is clear, and hits the player instead of braking for them, with
  headlights and brake lights
- Fixed-time traffic signals with visible masts: cars stop on red, commit through yellow, and
  proceed on green; a 10-minute soak verifies no gridlock or missed signals
- Walkable raised sidewalks and curbs, with a recorded 1:1 scale contract: 1.8 m player and
  pedestrian envelopes, 1.8 × 2.35 m shop entrances, 2.55–3.05 m interior clear heights, 9.5–21.5 m
  carriageways (14 m core boulevard), 0.12 m sidewalks, 0.16 m curbs, and a 4.9 m sedan; the shared
  asphalt and concrete scans repeat every 2.9 m and 4.5 m so texel density stays consistent across
  streamed cells
- A streamed crowd of 160 pedestrians (24 starting near spawn, 32 simulated near the player) that
  navigates a 3,844-node sidewalk graph, crosses only at painted crosswalks, avoids the player and
  cars, waits briefly at destinations, and cannot walk through buildings or parked cars. Distant
  walkers sleep beyond the 115 m simulation ring, stop drawing beyond 220 m, and recycle into the
  local street, so the crowd stays busy
  without paying for every actor at once. Articulated limbs, clothing variants, hats, bags,
  head-look, walk/flee poses, and aimed-pistol panic make the crowd read at street level; idle
  walkers also sit on sidewalk benches, lean, talk, check a phone, smoke, or shelter under a
  doorway in rain, with hand props and poses only built for the near LOD. All of them can be
  punched, grabbed, thrown, shot, and knocked out
- Pause menu with persistent Master/Music/SFX/Radio/Ambience audio, camera
  sensitivity/invert/FOV settings, three save slots, and quit
- Original synthesized footsteps, speed-following engine loop, UI/mission/impact sounds, cruiser
  sirens, and reproducible city ambience beds and street cues
- Data-driven mission runner: JSON definitions, schema validation, one marker per step, checkpoints,
  death/timeout/vehicle failure, arrival steps, heat reports, dialogue subtitles with VO cue hooks,
  and `R` retry
- Twenty authored contracts with sequential unlocks: **First Job**, **The Short Straw**,
  **Heavy Weather**, **The Quiet Part**, **Rain Check**, and **Last Light** from Rosa and Kade;
  **Rent Day**, **Thin Walls**, **Second Bell**, **Cold Wash**, **Paper Trail**, and
  **Clock Out** from Mara and Nell; then **Night Shift**, **Hot Lot**, **Stack Watch**, and
  **Last Load** from Hollis, plus **Waybill**, **Paper Cut**, **Freight Line**, and
  **Closing Book** from Wren. The phone's `CONTRACTS` tab starts the next available
  contract, and the completed set plus active contract save with the game. Each contract opens,
  beats, and closes with dialogue over a secure line; recorded VO can drop into `assets/audio/vo/`
  against the authored cue names. A repeatable courier run, car theft at the chop shop, and
  shakedown at the collection board remain available from their world boards
- HUD with money, health, objective, prompts, mission dialogue, act/chapter story strip, target
  health, and speed, split into focused widgets behind the stable `HUD` facade
- Accessibility options in the shared Settings panel and title/pause screens: subtitle size
  (100/125/150%) and solid subtitle background, colour-blind heat and health cues, and reduced
  motion (no impact shake, body lean, or driving slip roll; softened damage flash)
- North-up minimap with objective, courier-drop, theft-target, and shakedown-debtor markers,
  drivable cars, safehouse, and a rotating player arrow
- Full-screen map with drag-pan, wheel-zoom, shared icons, and pause coordination (`M`)
- Save v2: three manual slots plus autosave, metadata and thumbnails, atomic writes, backup recovery,
  v1 migration, and autosave on mission and side-job transitions and safehouse entry

### What is intentionally not here yet

Production art, authored furniture kits, vehicle breakdowns, recorded mission and story
VO, story act 3, an ending, and everything else a full game needs. Enterable ground-floor shops,
offices, and lobbies, real stairs, and furnished apartment/workroom upper floors are in; the
city still uses procedural geometry and props rather than authored kits. See
[`docs/05-production/roadmap.md`](docs/05-production/roadmap.md).

---

## Repository map

```
sodium/
├── docs/               # The production bible (start with docs/00-start-here.md)
├── game/               # Godot project (open this folder in Godot)
│   ├── scenes/         # Reusable scenes: player, vehicles, main
│   ├── data/missions/  # JSON mission definitions and catalog
│   ├── data/story/     # Data-driven story act definitions
│   ├── scripts/        # GDScript, grouped by domain
│   ├── tests/          # Headless acceptance suites (smoke, combat, economy, streaming)
│   ├── tools/          # Dev-only screenshot and demo capture harness
│   └── assets/         # Original audio; future art. Slice uses engine primitives.
├── tools/              # Developer scripts
├── .github/            # GitHub Actions CI, issue forms, and PR template
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE
```

## Documentation

The full index is in [`docs/README.md`](docs/README.md). If you are new to game development,
read [`docs/00-start-here.md`](docs/00-start-here.md) first — it explains every term used here.

Highlights:

- [Vision & pillars](docs/01-vision/vision.md)
- [Game design document](docs/02-game-design/gdd.md)
- [Technical design document](docs/03-technical/tdd.md)
- [Roadmap](docs/05-production/roadmap.md)
- [Milestone 0.1 scope](docs/05-production/milestone-0.1-vertical-slice.md)
- [Risk register](docs/05-production/risk-register.md)
- [Architecture decisions](docs/06-adr/)

## Development workflow

- `main` is always playable.
- Every change lands through a small, reviewed commit or PR.
- A change is done only when it is documented, tested in-editor, and the changelog is updated.
- Issues are tracked on GitHub with labels, components, and priorities.

See [`CONTRIBUTING.md`](CONTRIBUTING.md) and
[`docs/05-production/workflow.md`](docs/05-production/workflow.md).

## License

- **Source code:** MIT — see [`LICENSE`](LICENSE)
- **Original art, audio, and writing:** CC BY 4.0
- **Name and branding:** all rights reserved

Sodium is an original work. It is not affiliated with, endorsed by, or derived from
Rockstar Games or the *Grand Theft Auto* series.

## Credits

Third-party runtime assets are CC0 1.0 and pinned by source URL and SHA-256 in
[`docs/03-technical/asset-pipeline.md`](docs/03-technical/asset-pipeline.md):

- **Character and vehicle models:** [tevy.dev](https://tevy.dev/) — Family Sedan, Casual Walker,
  Hiker, Dog Walker, Road Worker, and Race Marshal LODs.
- **Surface textures:** [ambientCG](https://ambientcg.com/) — Asphalt 031, Concrete 042 A,
  Grass 004, and Ground 054.
- **Sky HDRI:** [Poly Haven](https://polyhaven.com/a/shanghai_bund) — Shanghai Bund night 1K.

Police livery atlases in `game/assets/models/police/` are project derivatives of the casual walker
texture, generated by `tools/generate_police_textures.py`. All other art, audio, writing, and code
in this repository is original and licensed as stated above. The full asset register lives in
[`docs/04-art-audio/asset-register.md`](docs/04-art-audio/asset-register.md).
