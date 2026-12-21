# UI / UX

**Status:** Active (HUD/UI art pass landed; story strip and phone STORY tab landed in E6-4; multi-act story cards and BUSTED arrest overlay landed in E6-6; title screen and shared Settings panel landed in presentation step 1; one-time guided start landed in presentation step 2; priority-managed prompt and objective arbitration landed in presentation step 3; HUD split into focused widgets behind the same facade landed in presentation step 4; subtitle size/background, colour-blind cues, and reduced motion landed in presentation step 5)
**Last updated:** 2026-12-21

## UX principles

1. **The world is the menu.** Prefer diegetic feedback (markers, lights, sounds) over panels.
2. **One question per screen.** The player should never wonder what the HUD is asking.
3. **Show state, not numbers.** Health is a bar; speed is a readout; money is money.
4. **Never block control.** Outside cutscenes, UI may not steal input or freeze the player.
5. **Readable at a glance** from couch distance, at 1080p, with a controller.

## HUD layout (slice)

```
┌──────────────────────────────────────────────────────────────┐
│ SODIUM                                            OBJECTIVE  │
│ $750                                     First Job — deliver  │
│ DOWNTOWN · CALM                                the package    │
│ ▮▮▮▯▯▯▯▯▯▯ 0 HEAT                                72 m         │
│                                                              │
│                                                              │
│                                                              │
│  ┌──────────┐                 [ E ] Deliver package         │
│  │ MINIMAP  │                                72 km/h         │
│  └──────────┘                                                │
│ HEALTH ██████████    W A S D move · Shift sprint · M map     │
└──────────────────────────────────────────────────────────────┘
```

While a target is engaged, a named red card with a segmented health bar appears above the dialogue
band for three seconds after each landed hit.

### Regions

| Region | Content | Anchors |
| --- | --- | --- |
| Top-left | Title (small), cash (large, gold) | Top-left |
| Top-left, below cash | Police district/tier line, 0–100 heat bar, numeric heat | Top-left |
| Left, below the heat panel | Story strip: `ACT 2 · THE COLLATERAL · CH 1/3` while an act is active, switching to its complete state at the end | Left, 24 px inset |
| Top-right | Objective panel with title, instruction, distance | Top-right |
| Bottom-left | Health bar with label | Bottom-left |
| Bottom-left, above health | Minimap, 200 × 200 px | Bottom-left, 24 px inset |
| Bottom-centre | Interaction prompt | Centre-bottom |
| Above the interaction prompt | Mission dialogue: speaker tag and one line, held for about 5.5 s | Centre-bottom |
| Above the dialogue band | Target card with name and segmented health bar after a hit | Centre-bottom |
| Bottom-right | Vehicle speed (visible only while driving) | Bottom-right |
| Bottom-right, above the body strip | Car radio readout: `frequency STATION · track` or `RADIO OFF` (visible only while driving) | Bottom-right |
| Top-centre | Toast notifications (fade in/out) | Top-centre |
| Top-centre, below the clock | One-time guided start card (first New Game only): `GUIDED START · n / 5`, step title, device-following instruction, and skip hint; display-only, ignores the mouse | Top-centre, y 150–278 |
| Full screen | Knockout or BUSTED shade, title, detail line, and outcome hint (`You wake up at the safehouse` or `Released at the safehouse — heat cleared`); display-only | Full screen |
| Bottom edge | Controls hint, small and dim, below the health bar | Bottom-centre |

The HUD is built in code so it can be iterated quickly; every panel, bar, and icon is generated at
runtime, so the UI ships no third-party textures or fonts.

`hud.gd` is a composition facade over ten focused widgets under `Root`: `Damage`, `Status`,
`Objective`, `Clock`, `Vitals`, `Vehicle`, `Combat`, `Interaction`, `Feed`, and `Death`. The
widgets own their nodes, timers, and styles; the facade keeps the public fields and methods that
gameplay and tests already use, and forwards to the owning widget. The objective card and the
interaction prompt own their `PromptManager` instances, exposed as `hud.objective_manager` and
`hud.prompt_manager`. Step 4 changed no anchors, offsets, strings, or timings, so the layout and
feedback rules below remain the single visual contract. See
[ADR-0012](../06-adr/0012-hud-composition-facade.md).

## HUD art system (E5-6)

The HUD and every full-screen menu now share one procedural visual language, built from original
geometry in `game/scripts/ui/ui_style.gd` and `game/scripts/ui/segmented_bar.gd`.

- **Panels.** `UIStyle.panel_box()` renders a cached 9-slice texture with the top-right and
  bottom-left corners clipped, a dark top-to-bottom wash, a hairline edge, a 3 px accent rail on the
  left, and two short corner ticks. The cut corners and rail are the signature shape; the accent
  colour carries state (gold for cash, teal for objective and calm heat, blue for the clock, red for
  a struck target). Because the skin is a texture, it stretches to any card size without blurring.
- **Bars.** `SegmentedBar` draws a beveled track with ten notched cells, a partial final cell, and
  an optional hot pulse. Health, district heat, and the target strip all use it; the fill length is
  the state, so the value never depends on colour alone.
- **Glyphs.** `UIStyle.Glyph` draws small vector icons for cash, heat, objective, clock (sun/moon by
  phase), and ammo. They have distinct silhouettes and stay crisp at every resolution.
- **Health ramp.** The health fill runs teal `#6FE3C1` above 60%, blends through amber `#F5C451`,
  and reaches red `#E5484D` under 30%. The numeric readout stays paper white until the low-health
  warning.
- **Target strip.** A landed hit raises a red-accent card with the target name and a segmented
  health bar, so the strip stays readable over bright storefronts and streetlights.
- **Minimap.** The map body sits in a thin bezel with brighter corner brackets, matching the panel
  silhouette and keeping the map from reading as a hole in the HUD.
- **Menus.** The title screen, pause, city map, contract desk, shop, and phone panels use the
  same 9-slice skin with their own accent, so the front door, in-game HUD, and paused layers
  read as one system. Buttons share `UIStyle.menu_button()` and sliders share
  `UIStyle.style_slider()`.
- **No asset dependency.** The art pass adds no image files; it is a style module and a bar widget,
  which keeps the repository free of third-party UI assets and makes recolouring a one-constant
  change.

## Feedback rules

- **Interaction:** prompt appears only when the action is valid; it names the key and the verb.
- **Prompt priority:** the prompt and objective channels arbitrate owners by tier: street
  furniture and vehicle hints (context) < shops, boards, and side jobs (activity; the default)
  < mission failure and retry (critical). The mission step text is the base fallback. Ties keep
  the most recently registered source, a source updating its own text keeps its place, and freed
  owners drop their claim. Mission failure therefore shows its failure objective and retry
  prompt over a nearby service or active side job until retried, completed, started again, or
  loaded; the lower-tier prompt or objective returns as soon as the critical claim clears.
- **Dialogue:** a contact line uses a separate band above the prompt with the speaker in accent
  teal and the line in paper white. It never replaces the objective or the toast, fades on its own,
  clears on a line-less beat, and leaves no stale text after a load. Recorded VO is optional; the
  subtitle is the source of truth. Story narration shares the same band but queues behind contract
  dialogue: a narrator line waits until the band is hidden, holds for 8 s, and gives way with a
  short gap before the next queued line. Chapter opens and act completion also post story-category
  toasts and feed entries, coloured `#E8C56B` in the HUD, contract desk, and phone.
- **Success:** toast + cash pulse + sound (audio planned).
- **Failure:** error sound + cause text + immediate retry prompt at the critical tier, so a shop
  or side job cannot hide recovery; markers hide. A knockout
  replaces the prompt with a full-screen shade for 2.2 s, then returns to the retry prompt. An
  arrest shows the same shade titled `BUSTED` with `Fine $N — heat cleared` and `Released at the
  safehouse — heat cleared` while the active contract reads `Mission failed — You were arrested`.
- **Save/load:** slot metadata is visible before loading; success names the slot in a toast, and
  a corrupt slot recovers from its backup with an explicit "recovered backup" note.
- **Vehicle:** speed appears on entry, hides on exit; engine audio carries most feedback. The body
  strip names the vehicle class (`MARROW 4-DOOR`, `VESPER GT`, `ROOK V8`, `HAULER`, `WASP`) above
  the condition, names the worst damaged panel, and appends `STEAMING`, `SMOKING`, or `STALLED` as
  the engine wears; a stall posts one self-resolving "Engine stalled — restarting" notice.
- **Economy services:** walking into range replaces the mission prompt with the ammo or repair
  prompt; leaving clears it. A purchase plays cash or confirmation audio and shows the amount. A
  refusal plays the error cue and names the cause ("Need $80 for 24 rounds", "Drive a vehicle into
  the garage"). The garage prompt shows the current condition and quote, and a wrecked owned car
  offers an on-foot `Recover Marrow 4-door ($150)` prompt instead.
- **Melee:** the crosshair flashes gold on a landed hit; the target strip names the target and
  shows its health for 3 s; a refused grab shows a short "Nothing to grab" toast.
- **Police:** the top-left panel names the current district and tier and fills a heat bar; tier
  colour moves teal → amber → orange → red. A searching officer shows a world-space label. The
  safehouse clear and arrest fine appear as toasts, and an arrest clears the heat panel back to
  `CALM` as the BUSTED shade appears.
- **Objectives:** distance updates continuously; the marker is visible through geometry in the
  slice (production will use occlusion-aware icons).

## Colour and type

| Token | Value | Use |
| --- | --- | --- |
| Ink | `#05070B` | Full-screen shade |
| Panel | `#0B1018` | Panel body |
| Panel top | `#141C29` | Panel wash at the top edge |
| Edge | `#2A3442` | Quiet card border |
| Paper | `#F2F0EA` | Primary text |
| Muted | `#8B9AA7` | Secondary text and tags |
| Cash | `#F5C451` | Money, ammo glyph |
| Danger | `#E5484D` | Damage, failure, target strip |
| Objective | `#6FE3C1` | Mission highlight, calm heat |
| Vehicle | `#7CC7FF` | Speed, vehicle state, clock |
| Safehouse | `#45E0D0` | Safehouse ring and map icon |

- Font: Godot's default sans in the slice. Production: a licensed grotesk with tabular numbers.
- Type scale at 1080p: tags 10–11 px, body 13 px, prompt 16–20 px, clock 24 px, cash 34 px, title 56 px.
- Contrast target: WCAG AA (4.5:1) for text on panels.

## Menus

| Screen | Contents | Status |
| --- | --- | --- |
| Title | New Game, newest-save Continue with a one-line recap or disabled reason, Settings, Quit | Built (0.6-dev, presentation step 1) |
| Guided start | One-time five-step coach on New Game (Move, Look, Sprint, First Job pickup, take a car) with skip | Built (0.6-dev, presentation step 2) |
| Pause | Resume, three save slots with metadata, load autosave, shared settings, quit | Built (0.2; shared settings 0.6-dev) |
| Settings | Audio, video, controls, accessibility | Partial: shared audio, camera, and accessibility panel (0.2; title and pause 0.6-dev); remapping remains E7-2 |
| Map | City grid, player, objective, drivable cars, safehouse, shops, pan/zoom | Built (0.2, E2-7; shops E5-4) |
| Shop | Ammo boxes with quantity, repair/repaint/recover, used-car purchase, cash | Built (E5-4) |
| Phone | Authored contracts, side jobs, story acts, contacts, messages, map shortcut | Built and art-passed (E5-6; contracts E5-2; story tab E6-4, multi-act E6-6) |
| Garage | Vehicle list, repair, customise | Repair bay and shop panel built (E4-1, E5-4); list/customise pending |

**Title screen.** `title.tscn` opens over an original procedural night skyline (drawn from
geometry, no new image assets). The left column holds the wordmark, tagline, a main-menu panel
(New Game, Continue, Settings, Quit), and the device-following hint line; the version tag sits
bottom-right. New Game starts a fresh session and leaves save files on disk untouched. Continue
loads the newest readable save across the autosave slot and manual slots 1–3 by `saved_at_unix`
(a tie prefers the manual slot; corrupt slots are skipped); the note under the button recaps the
winning slot, mission, and cash, or reads "No saved game yet — start a new one." with Continue
disabled. Settings opens a dimmed modal containing the same `SettingsPanel` as the pause menu
(audio sliders, mute, sensitivity, invert Y, FOV, reset); changes apply live and focus stays in
the modal until Back, Esc, or B closes it and returns focus to Settings. All buttons are
reachable by mouse, keyboard, or controller with the shared hover/focus skin.

**Guided start.** On a profile that has not completed or skipped it, New Game raises a compact
card top-centre below the clock. It teaches five verbs in order — Move (4 m of travel), Look
(camera yaw or pitch), Sprint (real sprint input above jog speed), the First Job pickup (the real
mission leaving `pickup`), and Take a car (entering any car, or finishing the job on foot). Each
step advances from real play rather than a timer or a click. Instructions use `{move}`, `{look}`,
`{sprint}`, `{interact}`, and `{enter_vehicle}` through `InputGlyphs`, so they switch with the
active device; `Backspace`, B, or Circle skips the coach. The card is display-only: it never
pauses, takes focus, captures the mouse, or changes the mission, payout, HUD objective, or player
input. Completion or a skip is stored in `user://guided_start.json` outside the save slots, so
Continue, captures, demos, tests, and later New Game sessions stay quiet. The permanent controls
hint under the HUD remains for now; the coach teaches the verbs rather than replacing the legend.

## Map and minimap (E2-7)

**Minimap.** A 200 × 200 north-up map sits above the health bar in a thin bezel with corner
brackets. It is centred on the player and redraws at 10 Hz, not every frame. The player is a light
triangle that rotates to the current heading (car heading while driving); `N` marks the top edge. Roads are dark blocks on asphalt, and
off-screen objectives and police cruisers are clamped to the map edge so the direction stays
readable. Active cruisers use a red/blue diamond; a roadblock adds a pale crossbar.

**Full map.** `M` opens a full-screen city map, pauses the world, and releases the mouse. Drag to
pan, scroll to zoom around the cursor, and press `M` or `Esc` to close. Zoom is clamped to the city
footprint and the view cannot pan past its edge. The pause menu and map screen are mutually
exclusive: opening one while the other is open does nothing.

**Icon key.** One silhouette per entity type, reused by both maps:

| Icon | Meaning | Colour |
| --- | --- | --- |
| Triangle | Player, pointing along the facing direction | Paper `#F2F0EA` |
| Diamond | Active mission objective | Step marker colour (default objective `#6FE3C1`) |
| Square | Drivable car (parked or owned; traffic is not shown) | Vehicle `#7CC7FF` |
| Split diamond | Active police cruiser; a crossbar marks a roadblock | Siren red `#FF4D5E` / blue `#4D8DFF` |
| Ring + dot | Safehouse | Safehouse `#45E0D0` |
| Filled round | Ammo counter | Ammo gold `#F5C451` |
| Open bay with bar | Repair bay | Service blue `#7CC7FF` |
| Sedan silhouette | Used-car lot | Used-car orange `#FF9F6E` |
| Small dot | Interior service (café, market, front desk) | Interior amber `#E0A458` |

The minimap draws the three plaza shops only while they sit inside its 180 m window, so driving
away does not ring the edge with permanent shop icons. The full map always shows all three. Shape
carries the same distinction as colour: a round for ammo, a bay for the garage, a sedan for the lot.

## Shop panel (E5-4)

Walking into an ammo counter, repair bay, or used-car lot and pressing `E` opens a paused panel;
`Esc` or `B` leaves, and the mouse is released while it is up. The panel shows the service name,
current cash, one row per action with its price, and a footer hint. Rows that cannot run (full
reserve, missing cash, wrong state) stay visible but disabled with the reason, so the player can
see why the counter will not sell. The ammo row is also the buy button: a box stepper under the
list raises the count up to the free reserve and cash on hand, and the row total updates with it.
A successful purchase keeps the panel open while another action is possible (more ammo boxes,
another repaint) and closes it when the service has nothing left to sell. Repairs, repaints,
recoveries, and car purchases are still instant transactions; the panel only adds the confirmation
and quantity step.

## Phone (E5-6, contracts E5-2, story E6-4, multi-act E6-6)

`P` opens a paused device with five tabs. `CONTRACTS` lists the thirty authored contracts in
order with giver, step count, pay, brief, and derived status; only an `AVAILABLE` contract shows
the `START CONTRACT` action, and starting it closes the phone and hands the definition to the
mission runner. `JOBS` is the three repeatable side jobs only, with live status, distance, and
pay. `STORY` lists one card per act (heading `ACTS 2`): the active or completed act card carries
its title, tagline, summary, and reward state (`REWARD $2,500 · ON COMPLETION`, `REWARD $4,000 ·
ON COMPLETION`, or `CLAIMED`), followed by that act's chapter cards with `ACTIVE`, `COMPLETE`, or
`LOCKED` status, beat count, closing contract, and the latest narrator thread line, plus an
epilogue card once the act closes; a locked act shows its `LOCKED` state and grey trim. `CONTACTS`
shows Rosa, Kade, Mara, Nell, Hollis, Wren, Sable,
and Ivo's tier, trust bar, next threshold, lifetime counts, and last reason.
`MESSAGES` lists the notification feed newest first with category colour and time. A city-map
shortcut closes the phone into the full map. The phone never starts a side job, moves money, or
changes the active contract except through the explicit start action, and it refuses to stack on
the pause menu, contract desk, shop panel, or map.

## Interaction flow (slice)

1. Launch → title screen over the night skyline → New Game or Continue → city fades in → HUD
   objective appears and Rosa's opening line holds above the prompt.
2. Player walks or drives to the yellow marker.
3. Within 3 m: prompt "`E` / `X` Pick up package".
4. Press `E` or `X` → marker disappears, toast "Package secured", objective changes.
5. Travel to green marker → Rosa's drop line appears and the prompt reads "`E` / `X` Deliver package".
6. Press `E` or `X` → toast "+$500", objective becomes "Mission complete — explore the city."
7. Walk into the safehouse plaza services → the prompt becomes "`E` Buy 24 rounds ($80)" at the
   ammo counter or "`E` Repair (62%) $60" in the garage bay. Interact opens the paused shop panel,
   where the priced action is confirmed; leaving the radius restores the mission prompt.
8. Death, timeout, or leaving a required vehicle → objective panel shows the failure and
   "Press `R` / D-pad Up to retry"; that input returns to the checkpoint.
9. Step onto the safehouse porch near spawn → health refills, heat clears, and the game
   autosaves. The rest summary follows the autosave toast.<br>
   The pause menu shows three manual slots with title, state, cash, playtime, timestamp, and a
   thumbnail; `F5`/`F9` use the selected slot. Title Settings offers the same live audio and
   camera controls as the pause menu.

## Accessibility

See [controls.md](controls.md) for the full list. UI-specific commitments:

- Subtitle size (100/125/150%) and a Solid subtitles toggle for the mission/story dialogue band;
  both persist in the shared settings profile and apply live from title or pause.
- No essential information conveyed by colour alone. Colour-blind cues switch the district heat
  ramp to blue/yellow/orange/magenta and the health ramp to blue/yellow/vermillion, while the
  state name, district name, and numeric health stay visible.
- Reduced motion removes impact shake, body lean, and driving slip roll, and softens the
  full-screen damage flash while keeping its timing; aiming recoil and aiming FOV remain.
- Icons have distinct silhouettes: triangle (player), diamond (objective), square (car), circle
  (safehouse).
- UI safe-area padding for TVs and ultrawide.
- Pause always available; the map has an explicit close hint and never traps input.
- The title and pause menus follow the active input device for hints; the title Settings modal
  keeps keyboard/controller focus inside itself until closed and returns it to the Settings
  button. Hidden or background controls are never focus targets while a modal is open.

Full text scaling beyond subtitles, prompt background opacity, remapping, marker-shape presets,
and the menu screen-reader pass remain E7-2 work. See
[ADR-0013](../06-adr/0013-accessibility-settings.md).

## Open questions

1. Should the slice show a permanent controls hint, or hide it after first input? **Resolved for
   the slice (presentation step 2):** keep the permanent hint, and teach the core verbs with the
   one-time guided start on the first New Game. Hiding the hint after first input moves to the
   accessibility/playtest pass, where it can be judged against real sessions.
2. ~~Is a minimap necessary in the sandbox phase?~~ **Resolved (E2-7):** yes, a north-up minimap
   with a rotating player arrow and an `N` indicator.
3. ~~How much diegetic UI (phone, in-world markers) vs screen UI?~~ **Resolved (E5-6):** the phone
   carries contracts, jobs, story, contacts, messages, and the map shortcut; the screen HUD keeps
   only immediate state.
