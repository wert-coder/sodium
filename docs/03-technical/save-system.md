# Save System

**Status:** Active (v2 implemented; firearm ammo, owned vehicle and its panel damage/wreck state, active courier/theft/shakedown runs, the authored-contract catalog, multi-act story progress, wanted district heat, the title Continue startup intent, and the one-time guided-start profile)
**Last updated:** 2026-12-21

## Goals

- Never lose progress silently.
- Make an interrupted write leave the previous save intact.
- Survive game updates through explicit versioning and migration.
- Keep the format human-readable during development.
- Save and load in under 100 ms for the slice.

## Storage layout

```
user://saves/
├── slot_0.json       # Autosave (mission transitions, safehouse)
├── slot_1.json       # Manual slot 1
├── slot_2.json       # Manual slot 2
├── slot_3.json       # Manual slot 3
├── slot_N.bak        # Previous contents of slot N
├── slot_N.png        # 320×180 thumbnail (best effort)
└── slot_N.json.tmp   # In-flight write; ignored by readers
user://savegame.json           # Legacy v1 save, migrated once
user://savegame.json.migrated  # Archived legacy file
user://guided_start.json       # One-time New Game coach profile (outside the save slots)
```

| Platform | User-data directory |
| --- | --- |
| macOS | `~/Library/Application Support/Godot/app_userdata/Sodium/` |
| Windows | `%APPDATA%\Godot\app_userdata\Sodium\` |
| Linux | `~/.local/share/godot/app_userdata/Sodium/` |

Use `ProjectSettings.globalize_path("user://")` when debugging. Audio settings live in
`user://settings.json`, camera preferences live in `user://camera_settings.json`, and
accessibility options live in `user://accessibility_settings.json`, so deleting or migrating a
save never resets any of them. The guided-start profile lives in
`user://guided_start.json` and is deliberately outside `user://saves/`: deleting saves does not
re-arm onboarding, and deleting that one file does. See [audio.md](audio.md) and
[settings.md](settings.md).

## Format (version 2)

```json
{
  "version": 2,
  "slot": 1,
  "saved_at_unix": 1763150400,
  "playtime_seconds": 1840.5,
  "money": 750,
  "mission": {
    "mission_id": "first_job",
    "mission_title": "First Job",
    "state": "deliver",
    "checkpoint": {
      "step": "deliver",
      "position": [18.0, 0.13, 18.0]
    },
    "reward_paid": false,
    "failed": false,
    "failure_reason": "",
    "time_left": 0.0
  },
  "missions": {
    "completed": [],
    "active": "first_job"
  },
  "story": {
    "act_id": "act1",
    "act_index": 0,
    "story_complete": false,
    "active_chapter": "lowline",
    "completed_chapters": [],
    "fired_beats": ["act1_ch1_open"],
    "epilogue_played": false,
    "reward_paid": false,
    "act_complete": false,
    "acts": [
      {"id": "act1", "complete": false, "reward_paid": false, "epilogue_played": false},
      {"id": "act2", "complete": false, "reward_paid": false, "epilogue_played": false}
    ]
  },
  "police": {
    "heat": [0.0, 0.0, 0.0, 0.0, 0.0],
    "district": 0,
    "crimes_reported": 0,
    "arrests": 0,
    "pits": 0
  },
  "player": {
    "position": [12.5, 0.2, 18.0],
    "rotation_y": 1.5708,
    "health": 100.0,
    "firearm": {
      "magazine": 12,
      "reserve": 48
    }
  },
  "garage": {
    "owned": true,
    "class": "sedan",
    "vehicle_id": "marrow_4door",
    "condition": 86.0,
    "damage": {"front": 4.0, "rear": 0.0, "left": 10.0, "right": 0.0},
    "wrecked": false,
    "color": [0.698, 0.357, 0.243],
    "paint_index": 1,
    "plate": "SDM-884"
  },
  "delivery": {
    "active": true,
    "destination": 2,
    "time_left": 123.5,
    "completed": 3,
    "expired": 1
  },
  "contacts": {
    "rosa": {"trust": 28, "completed": 2, "failed": 1, "last": "Courier run delivered"},
    "kade": {"trust": 25, "completed": 3, "failed": 5, "last": "Debt collected"},
    "mara": {"trust": 20, "completed": 1, "failed": 0, "last": "Rent Day complete"},
    "nell": {"trust": 6, "completed": 0, "failed": 0, "last": ""}
  },
  "meta": {
    "slot": 1,
    "saved_at_unix": 1763150400,
    "playtime_seconds": 1840.5,
    "mission_id": "first_job",
    "mission_title": "First Job",
    "mission_state": "deliver",
    "money": 750,
    "thumbnail": "user://saves/slot_1.png"
  }
}
```

### Field rules

| Field | Type | Rules |
| --- | --- | --- |
| `version` | int | Required. v1 files migrate; unknown versions are rejected. |
| `slot` | int | 0 = autosave, 1–3 = manual. Re-derived from the file name on load. |
| `saved_at_unix` | int | Informational; never used to gate loading. |
| `playtime_seconds` | float | ≥ 0. Accrued while the session runs and restored on load. |
| `money` | int | ≥ 0; clamped on load. |
| `mission.mission_id` | string | Definition id. Missing legacy field is accepted; a mismatch restarts the active mission. |
| `mission.mission_title` | string | Display title. Missing legacy field falls back to the mission id. |
| `mission.state` | string | Active step id or `done`. Unknown → first step. |
| `mission.checkpoint.step` | string | Active step id to resume on retry. Missing legacy field → active step. |
| `mission.checkpoint.position` | [x, y, z] | Floats; resume position. Missing legacy field → previous objective. |
| `mission.reward_paid` | bool | True once the completion reward is paid; prevents duplicate payouts. |
| `mission.failed` | bool | True if the save was taken while failed. Load restores the failure HUD. |
| `mission.failure_reason` | string | Display text for a failed save. Ignored when `failed` is false. |
| `mission.time_left` | float | ≥ 0. Remaining seconds on a timed step; 0 when the step has no timer. |
| `missions` | object | Optional; a missing block derives the catalog from the live mission, so older saves still load. |
| `missions.completed` | string[] | Catalog ids already finished. Unknown ids are ignored; order is not significant. |
| `missions.active` | string | Catalog id the runner is on, or empty when the contract is finished. A stale id is cleared. |
| `story` | object | Optional; a missing block reconciles silently from the restored catalog, so saves written before E6-4 still load and gain story progress without replaying narration. |
| `story.act_id` | string | Act id the block was written for; a mismatch reconciles from the catalog instead of applying stale progress. |
| `story.act_index` | int | Zero-based index of the active act (0 = act 1, 1 = act 2). Informational; the chapter list and `acts` flags are authoritative. |
| `story.story_complete` | bool | Derived flag; true when every chapter in every act is complete. `story_completed` fires only at this point. |
| `story.active_chapter` | string | Chapter id at the front of the act; empty once the final act is complete. Only the leading contiguous run of `completed_chapters` counts. |
| `story.completed_chapters` | string[] | Chapter ids closed so far across all acts; unknown ids are ignored and a gap stops the run, so stale later ids cannot skip a chapter or an act. |
| `story.fired_beats` | string[] | Beat ids already delivered in the active chapter; completed chapters count all their beats as fired. Unknown ids are ignored. |
| `story.epilogue_played` | bool | True once the active act's epilogue has delivered (always true for a completed act). |
| `story.reward_paid` | bool | True once the active act's reward has paid; loading never adds money. A completed act restores as already paid. |
| `story.act_complete` | bool | Derived/restored completion flag for the active act; true when every chapter in that act is complete. |
| `story.acts` | object[] | Per-act `{id, complete, reward_paid, epilogue_played}` flags. Each act pays its own reward (act 1 $2,500, act 2 $4,000) once; completed acts always restore as paid and with their epilogue played. Missing entries fall back to the derived completion state. |
| `police` | object | Optional; a missing, malformed, or empty block loads calm instead of inheriting a live chase. |
| `police.heat` | float[] | Five per-district heat values (downtown, Lowline, Ash Row, Kilnworks, Meridian), each clamped to 0–100 on load; missing entries restore as 0. |
| `police.district` | int | Last current district index; informational, since load re-resolves the district from the restored player position. |
| `police.crimes_reported` | int | Lifetime crime reports counted by the director. |
| `police.arrests` | int | Lifetime completed compliance arrests. |
| `police.pits` | int | Lifetime landed PIT manoeuvres. |
| `player.position` | [x, y, z] | Floats; clamped to world bounds; y ≥ 0. |
| `player.rotation_y` | float | Radians. |
| `player.health` | float | 0–100. |
| `player.firearm.magazine` | int | 0–12; missing block defaults to a full magazine. |
| `player.firearm.reserve` | int | ≥ 0; missing block defaults to the starting 48 rounds. |
| `garage` | object | Optional; a missing block means no owned car, so older saves load with an empty lot. |
| `garage.owned` | bool | True once the used car is bought. |
| `garage.class` | string | Owned vehicle class (`sedan`, `coupe`, `muscle`, `van`, `bike`). Missing, unknown, or legacy saves resolve from `vehicle_id`, then default to `sedan`. |
| `garage.vehicle_id` | string | Stable id; `marrow_4door` for the sedan, plus one id per class (`vesper_gt`, `rook_v8`, `hauler`, `wasp`). |
| `garage.condition` | float | 0–100; restored when the car respawns at the lot. |
| `garage.damage` | object | Optional per-zone totals `front`/`rear`/`left`/`right`, each 0–100. Missing or malformed entries restore as 0. |
| `garage.wrecked` | bool | True while the owned car is a burnt shell awaiting recovery. No car respawns at the lot until recovery. Defaults to `condition <= 0`. |
| `garage.color` | [r, g, b] | Floats 0–1; restored as the car paint. |
| `garage.paint_index` | int | Palette index used by the paint bay. Missing or −1 falls back to `color`. |
| `garage.plate` | string | Registration shown on the front and rear plates. |
| `delivery` | object | Optional; a missing block leaves the courier board idle, so older saves still load. |
| `delivery.active` | bool | True while a parcel is held. Requires a valid destination and remaining time. |
| `delivery.destination` | int | Index into the board's drop list; out of range clears the run. |
| `delivery.time_left` | float | 0–180; seconds remaining on the run. |
| `delivery.completed` | int | ≥ 0; lifetime paid deliveries. |
| `delivery.expired` | int | ≥ 0; lifetime runs lost to the timer. |
| `theft` | object | Optional; a missing block leaves the chop shop idle, so older saves still load. |
| `theft.active` | bool | True while a marked car is stolen. Requires a valid target and remaining time. |
| `theft.target` | int | Index into the chop shop's curb list; out of range clears the run. |
| `theft.time_left` | float | 0–240; seconds remaining on the theft. |
| `theft.completed` | int | ≥ 0; lifetime paid hand-overs. |
| `theft.expired` | int | ≥ 0; lifetime runs lost to the timer or a missing car. |
| `theft.alarm` | bool | True once the target alarm has reported heat. |
| `theft.condition` | float | 0–100; target condition restored with the car. |
| `theft.car_position` | [x, y, z] | Floats; target position when saved. |
| `theft.car_yaw` | float | Radians; target facing when saved. |
| `intimidation` | object | Optional; a missing block leaves the shakedown board idle, so older saves still load. |
| `intimidation.active` | bool | True while a debtor is under pressure. Requires a valid debtor spot and remaining time. |
| `intimidation.victim` | int | Index into the board's debtor list; out of range clears the run. |
| `intimidation.time_left` | float | 0–150; seconds remaining on the shakedown. |
| `intimidation.pressure` | float | 0–3; seconds of sustained gunpoint pressure restored. |
| `intimidation.completed` | int | ≥ 0; lifetime paid shakedowns. |
| `intimidation.failed` | int | ≥ 0; lifetime runs lost to a shot, violence, expiry, or a lost debtor. |
| `contacts` | object | Optional; a missing block restores all eight contacts at their authored starting trust, so older saves still load. |
| `contacts.<id>` | object | Keyed by `rosa`, `kade`, `mara`, `nell`, `hollis`, `wren`, `sable`, and `ivo`; unknown keys are ignored. |
| `contacts.<id>.trust` | int | 0–100; clamped on load. |
| `contacts.<id>.completed` | int | ≥ 0; lifetime jobs that helped the contact. |
| `contacts.<id>.failed` | int | ≥ 0; lifetime jobs that cost the contact. |
| `contacts.<id>.last` | string | Short reason for the most recent counted change; shown on the contact card. |
| `meta.*` | object | Informational mirror of the save. Readers derive metadata from the root fields and ignore a stale mirror. |

Mission dialogue is transient and is not written to the save. Loading clears the subtitle band, so
a restored contract never shows a line left over from the replaced session.

## Write procedure (v2)

1. Gather data from the player (group `player`), mission (group `mission`), mission catalog
   (group `mission_catalog`), vehicle garage (group `vehicle_garage`), courier board
   (group `delivery_job`), chop shop (group `theft_job`), shakedown board
   (group `intimidation_job`), contact book (group `contact_book`), and `GameState`.
2. Capture a thumbnail when possible. Quick saves grab the viewport directly; the pause menu
   caches one before freezing the tree. Headless runs skip thumbnails.
3. Build the `meta` mirror, then serialise with `JSON.stringify(data, "\t")`.
4. Open `slot_N.json.tmp`, write, flush, close, and parse the temp file back. An invalid temp file
   is deleted and the save fails without touching the slot.
5. If the slot exists, copy it to `slot_N.bak`.
6. Rename the temp file over the slot. `rename()` replaces atomically on POSIX. If a platform
   refuses to replace, remove the old file and retry; the backup covers the gap.
7. On success, update the current manual slot and show a toast.

### Interrupted writes

| Killed during | Slot N | Backup | Reader result |
| --- | --- | --- | --- |
| Temp write | Old contents | Previous contents | Old save |
| After validation, before replace | Old contents | Old contents | Old save; stray `.tmp` ignored |
| Rename (POSIX) | Old **or** new | Previous contents | Old or new save |
| Fallback remove/rename window | Missing | Old contents | Backup recovery |

A successful load from a backup rewrites the corrupt primary, so recovery is self-healing. The
smoke test exposes `interrupt_before_replace` to simulate the critical pre-replace kill and asserts
that the old slot still loads.

## Read procedure (v2)

1. If the selected slot is missing and the caller used the default `F9` path, fall back to the
   autosave slot.
2. Parse JSON with `JSON.new()`. On failure, try `slot_N.bak`.
3. Reject unknown versions. Use defaults for missing optional fields.
4. Apply in order: money → mission catalog completion set → mission definition and state → player
   transform, health, and firearm → owned vehicle state → courier run state → theft run state →
   shakedown run state → contact trust → world time and weather. The catalog switches the runner
   to the saved definition before the step and checkpoint are applied, then reconciles a finished
   state. The player load exits any vehicle first, then the garage returns the owned car to its
   lot, the courier board resumes a valid in-progress run, the chop shop respawns a valid stolen
   car, the shakedown board respawns a valid debtor, and the contact book restores saved trust
   without re-paying or re-counting any job.
5. Clear velocity, exit any vehicle, close menus, and show "Game loaded from slot N".
6. If the slot was corrupt, repair it from the backup after a successful read.

### Owned vehicles

The vehicle garage stores one owned vehicle of any sold class — the `Marrow 4-door` sedan, `Vesper
GT` coupe, `Rook V8` muscle car, `Hauler` van, or `Wasp` bike — bought from the used-car lot beside
the repair bay. Saves record both the `class` and the class `vehicle_id`; loading a legacy save
with only `marrow_4door` (or an unknown class/id) restores the sedan. Loading does not trust a
saved street position; the car always returns to its lot. That keeps
persistence stable across world streaming and matches the GDD rule that owned vehicles live in
garages. A save taken while driving restores the player on foot at the saved position, then parks
the owned car back at the lot. Condition and paint are restored with it, so damage and repairs
survive the session. The four directional panel totals restore too, and the car rebuilds one dent
per damaged panel. A wrecked car saves as `wrecked: true` with zero condition: on load it does not
spawn a shell at the lot, and the garage can recover it for the $150 maximum quote. A repaired car
clears the wreck flag and all panel damage. Older saves without a `garage` block load with an
empty lot; missing `damage`/`wrecked` keys follow the same defaults.

### Active courier runs

The courier board saves the current drop, remaining time, and lifetime completed/expired counters.
Loading resumes the same run instead of cancelling or paying it early; the drop marker and HUD
objective are rebuilt from the saved index. A corrupt index, a non-positive timer, or
`active: false` clears the run. Older saves without a `delivery` block load with an idle board, and
death or expiry drops the parcel before the next autosave, so a knockout never resumes a run.

### Active theft runs

The chop shop saves the target curb, remaining time, alarm state, target condition, position, and
yaw, plus lifetime completed/expired counters. Loading resumes the same car instead of cancelling or
paying it early; the target marker, map blip, and HUD objective are rebuilt from the saved data. A
corrupt curb index, a non-positive timer, or `active: false` clears the run. The player always
restores on foot, so a save taken while driving returns the player at the saved position and nudges
the car aside when it would overlap them. Older saves without a `theft` block load with an idle
shutter, and expiry, a lost car, or a knockout drops the target before the next autosave.

### Story progress and restore ordering

The `story` block stores act progress only; the contract catalog and live mission still own
mission state. `SaveManager.load_game` brackets the restore so story state can never observe a
half-restored catalog: it calls `StoryDirector.begin_restore()` before restoring `missions` and
the mission runner, lets `MissionCatalog.reconcile()` settle, then calls `story.load_save_data()`
when a non-empty `story` block is present or `story.reconcile_from_catalog()` when it is missing
or names another act, and finally calls `story.end_restore()`. Restoring clears queued narration
and the HUD dialogue band, so no stale subtitle survives a load.

A legacy save without a `story` block derives everything from the catalog: chapters whose
`completes_on` contract is already complete stay complete, the first unfinished chapter opens with
its chapter-open beat marked fired, `start` beats count as fired when their contract is complete
or is the active contract, `complete` beats count as fired when their contract is complete, and
each act restores as complete with its epilogue and reward already paid once every chapter in it
is complete. Because both acts' chapters are flattened in play order, a legacy save whose catalog
has all act 1 contracts complete lands in act 2 chapter 1 with its chapter-open beat fired and
act 1 already paid — no narration, epilogue, or reward replays. The reconciliation writes no money
and plays no narration.

### Wanted state and restore ordering

The `police` block is written from `PoliceDirector.get_save_data()` (five-district heat, current
district, crime count, arrests, and PITs). `SaveManager.load_game()` restores it after the player
position, mission, catalog, story, and side jobs settle, so the response is dispatched against the
place the player actually reappears. `load_save_data()` always clears the live chase first —
recalling officers, retiring cruisers, clearing pending radio calls, and zeroing the arrest hold —
then clamps the restored heat, restarts the 8 s decay timer for any hot district, restores the
counters, re-resolves the current district, emits `district_changed`/`heat_changed` for the HUD,
and reopens the radio call at the hottest district when its tier is at least 1. A chase in progress
is never resumed car-for-car; the restored heat starts a fresh response. A save without a `police`
block (or with a non-dictionary/empty block) loads calm. Police state is not part of slot metadata,
and autosaves on mission start, completion, and arrest capture the current heat.

### Active shakedown runs

The shakedown board saves the debtor spot, remaining time, accumulated gunpoint pressure, and
lifetime completed/failed counters. Loading resumes the same debtor instead of cancelling or paying
it early; the target marker, map blip, and HUD objective are rebuilt from the saved data. A corrupt
debtor index, a non-positive timer, or `active: false` clears the run. The player always restores on
foot, so a save taken in a vehicle does not resume the hold from the driver's seat. Older saves
without an `intimidation` block load with an idle board, and expiry, violence, or a knockout drops
the debtor before the next autosave. A knockout does not increment the failed counter; shots,
violence, and expiry do.

## Slots and metadata

The pause menu lists manual slots 1–3 with:

- Mission title and state (or "Free roam").
- Cash.
- Playtime.
- Save timestamp.
- A 320×180 thumbnail when one exists.

Metadata is derived from the save file itself, not from a separate index, so it cannot disagree
with what loading applies. The embedded `meta` object is only a convenience for external tools.

`F5` saves to the selected manual slot. `F9` loads it and falls back to the autosave when that slot
is empty. The menu also has an explicit "Load autosave" button. The autosave slot is never
overwritten by a manual save and never overwrites a manual slot.

## Title entry and Continue

`game/scenes/title.tscn` is the project entry scene. Its Continue button calls
`SaveManager.latest_slot()`, which reads metadata (and therefore the save files) for the autosave
slot and manual slots 1–3 and returns the readable slot with the newest `saved_at_unix`. A
timestamp tie prefers the manual slot (higher slot number wins), and corrupt or unreadable slots
are skipped. With no readable save, Continue is disabled and shows "No saved game yet — start a
new one."

Choosing Continue calls `request_startup_load(slot)` before changing to `main.tscn`. While
`startup_load_slot >= 0`, `autosave()` returns false without touching disk: the game scene starts
the default mission during construction, and its mission-start autosave would otherwise replace
slot 0 before the chosen save could be restored. After wiring its systems, `main.gd` consumes the
pending slot, clears fresh-start notifications, and calls `load_game(slot)`; `load_game()` also
clears the intent so normal autosaves resume. New Game calls `begin_new_game()`, which resets
session counters (`current_slot`, playtime, autosave count) and cancels any pending intent
without deleting save files; manual slots stay untouched and the first mission-start autosave
replaces slot 0 as usual. No save-schema field was added.

New Game also sets a transient `new_game_start_pending` flag. `request_startup_load()` and
`load_game()` clear it, and `main.gd` consumes it once after wiring so the one-time guided start
runs only for an explicit title New Game. Direct `main.tscn` loads, Continue, captures, demos, and
tests never set it. Onboarding completion is not stored in a save: `GuidedStart` writes
`user://guided_start.json` (`version: 1`, `completed: true`) after the last step or a skip.

## Autosave

| Trigger | Reason string | Notes |
| --- | --- | --- |
| Mission starts | `mission start` | After the first checkpoint and markers exist. |
| Mission completes | `mission complete` | After the reward and completion HUD state. |
| Player enters the safehouse | `safehouse` | On entry only; leaving re-arms the trigger. |
| Courier run starts | `courier start` | After the drop and timer are fixed. |
| Courier run completes | `courier complete` | After the $200 payout and counter update. |
| Courier run expires | `courier dropped` | After the parcel is lost; the board is idle. |
| Theft run starts | `theft start` | After the target and timer are fixed. |
| Theft hand-over | `theft complete` | After the $350 payout and counter update. |
| Theft run dropped | `theft dropped` | After expiry or a lost car; the shutter is idle. |
| Shakedown starts | `intimidation start` | After the debtor and timer are fixed. |
| Shakedown completes | `intimidation complete` | After the $300 payout and counter update. |
| Shakedown dropped | `intimidation dropped` | After expiry, violence, or a lost debtor; the board is idle. |

Failure and retry do not autosave. The last autosave already contains the checkpoint at the active
step, so retrying and then quitting still resumes there. Autosave is best-effort and never blocks
input; a failed autosave logs a warning and leaves all existing slots alone.

The safehouse is the brick house on the south side of the plaza, a short walk east of the spawn
point. Its lit porch is the entry trigger. Entering it shows "Safehouse — game autosaved".

Tests call `SaveManager.use_test_storage()`, which redirects every path under `user://test_saves/`
and disables autosave until a test explicitly enables it. Tests never read or delete a player's
real slots.

## Migration policy

- **Adding a field:** keep the version and provide a default when absent.
- **Changing meaning/removing a field:** increment the version and add a migration function.
- **Breaking world coordinates:** increment the version and either remap or start a new save,
  with an explicit user-facing message.
- Migrations run in order `v1 → v2 → v3` and are tested with fixture files.
- Save files are never silently deleted.

### v1 → v2

At startup `SaveManager` looks for `user://savegame.json`. If it is a readable v1 file:

1. Add `version: 2`, `slot: 1`, `playtime_seconds`, and a `meta` mirror.
2. Write the upgraded data through the normal atomic path to `slot_1.json`.
3. Rename the legacy file to `savegame.json.migrated`.

An existing slot 1 is never overwritten; the legacy file is archived beside it. Unreadable or
unknown-version legacy files are left untouched. A v1 mission has no title field, so slot metadata
shows the mission id until the game saves that slot again.

## What is saved — and what is not

| Saved | Not saved |
| --- | --- |
| Player position, health, facing | Ambient traffic/pedestrians |
| Money | Ambient and traffic vehicle condition |
| Mission state (definition id, title, step, checkpoint, timer, reward flag) | Owned car street position (returns to its lot) |
| Playtime and save timestamp | Camera orbit |
| Owned vehicle id, paint, condition, panel damage, and wreck flag | Current pause state |
| Story act progress (per-act completion, chapters, fired beats, epilogue and reward flags) | Radio power, station, track, and position (session-only) |
| Police wanted state (per-district heat, crime/arrest/PIT counters) | Live officers, cruisers, roadblocks, and pending radio calls (a load reopens the response from heat) |
| (Future) inventory, world flags | UI state, mouse capture |
| Audio mix in `settings.json` (separate file) | Selected slot between sessions |
| Camera sensitivity, invert Y, FOV in `camera_settings.json` (separate file) | Save thumbnails in headless runs |
| Subtitle scale/background, colour-blind cues, reduced motion in `accessibility_settings.json` (separate file) | |

Persistent world objects (doors, mission props, destroyed cars) will use stable IDs and a global
state dictionary, not scene paths. See [world-streaming.md](world-streaming.md).

## Known limits

- No checksum or compression yet. Corrupt JSON is detected by parse failure and recovered from
  `.bak`; silent semantic corruption is not detected.
- Thumbnail capture is best-effort. A headless save has no thumbnail, and a failed capture never
  fails the save.
- JSON is intentionally readable, so a player can edit it. There is no anti-cheat requirement in
  the slice.
- Only the player, money, active mission, and owned car are persisted. Ambient traffic, other
  vehicles, and world props reset on load.

## Debugging

- Open `user://saves/slot_N.json` in any editor. The format is indented JSON.
- Console prints `[Save] Saved slot N to …`, `[Save] Loaded slot N …`, and backup recovery lines.
- To reset persistence, delete the `saves/` directory and the legacy `savegame.json` files.
- Never commit save files, thumbnails, or logs to git.

## Test cases

| ID | Steps | Expected |
| --- | --- | --- |
| S1 | Fresh launch, save slot 1, move, load | Player returns to the saved position |
| S2 | Save with $750, restart game, load | Cash displays $750 |
| S3 | Save during `pickup`, reload | Pickup marker present, objective correct |
| S4 | Save during `deliver`, reload | Pickup gone, delivery marker present |
| S5 | Save after `done`, reload | No markers, objective says complete |
| S6 | Corrupt the primary JSON, load | Backup restores the save; primary is repaired |
| S7 | Delete every slot, press load | "No save found" toast, no crash |
| S8 | Save while driving, reload | Player on foot at the car position, no stuck state |
| S9 | Change audio volumes, delete saves, relaunch | Audio mix persists from `settings.json` |
| S10 | Change sensitivity, invert Y, and FOV, relaunch | Camera preferences persist from `camera_settings.json` |
| S11 | Save in First Job, start `test_run`, load the save | Mission id mismatch restarts the active definition safely |
| S12 | Save during `deliver`, reload, fail, `R` | Active step and checkpoint restore; retry does not pay the reward |
| S13 | Save while failed, reload | Failure HUD returns; `R` retries at the saved checkpoint |
| S14 | Place a v1 `savegame.json`, launch | Slot 1 is created, legacy file archived, cash/position/mission preserved |
| S15 | Save slots 1, 2, and 3 with different state, load each | Each slot restores its own contents |
| S16 | Inspect slot metadata after a save | Title, state, cash, playtime, timestamp, and thumbnail match the file |
| S17 | Save a slot twice | `.bak` holds the previous contents; the primary holds the new contents |
| S18 | Simulate a kill before replace | Old slot still loads; the temp file is ignored |
| S19 | Save again with a stray `.tmp` present | The new save succeeds and removes the temp file |
| S20 | Start a mission with autosave enabled | Autosave slot records the mission id, title, and active step |
| S21 | Complete a mission | Autosave slot records the completed state and paid reward |
| S22 | Enter the safehouse, leave, re-enter | Each entry autosaves; the second entry is not blocked by debounce state |
| S23 | Autosave over an existing manual slot | Manual slot contents do not change |
| S24 | Empty the selected manual slot, press `F9` | Autosave loads instead of failing |
| S25 | Select slot 2 in the pause menu, save, load | Status and metadata name slot 2; slot 1 is untouched |
| S26 | Save headless after a thumbnail exists | The stale thumbnail is removed; metadata reports none |
| S27 | Buy the used car, dent two panels, paint it, save, reload | Ownership, paint, condition, and both panel totals restore; the car is back at its lot with the dents rebuilt |
| S28 | Load a save without a `garage` block | The lot is empty and the player owns no car |
| S29 | Save while driving the owned car, reload | The player is on foot at the saved position; the car is back at the lot |
| S30 | Wreck the owned car, save, reload | No shell spawns at the lot; the garage reports recovery, and paying $150 returns a clean car |
| S31 | Load a garage block without `damage` or `wrecked` | The car restores at the saved condition with straight panels and is not treated as a wreck |
| S32 | Complete First Job, start The Short Straw, save, reload | The completed set keeps First Job, The Short Straw restores at its active step, and the phone refuses to restart either one |
| S33 | Load a save without a `missions` block, with a finished mission | The catalog derives the completion from the runner, leaves the finished contract complete, and unlocks the next |
| S34 | Save mid-act, relaunch, and load; then finish the act, save, and reload | The `story` block restores the active chapter, completed chapters, and fired beats with no queued narration or stale subtitle; a completed act restores all chapters, epilogue, and reward-paid flags without paying again |
| S35 | Load a save without a `story` block (or with another `act_id`) at several catalog points, including all contracts complete | Chapters derive from the restored catalog, the first unfinished chapter opens silently with its matching beats fired, no narration or epilogue plays, and no reward is paid on load |
| S36 | Save mid-act-2, relaunch, and load; then finish The Last Guest, save, and load | The `story` block restores the active act-2 chapter, act 1's paid/epilogue flags, and act-2 fired beats with no queued narration; after completion all six chapters restore complete with both rewards paid once and `story_complete` true, and the phone shows both acts `COMPLETE` |
| S37 | Load a legacy save with all act 1 contracts complete and no `story` block | Act 1 restores complete and paid, act 2 opens at The Opening Position with its chapter-open beat fired and no narration, epilogue, or reward replay |
| S38 | Raise district heat, save, reload, then load an older save without a `police` block | The `police` block restores the district heat, tier, and crime/arrest/PIT counters, the HUD shows the restored tier, and a fresh response dispatches from the hottest district; the missing-block save loads `CALM` with no officers or cruisers dispatched |
| S39 | Launch the title with no saves, then with saves whose timestamps make the autosave, slot 3, and a tie between the autosave and slot 1 newest; corrupt the newest slot | Continue is disabled with its reason when no save exists; otherwise it names the newest readable slot, a timestamp tie picks the manual slot, and a corrupt slot is skipped |
| S40 | From the title, Continue the newest save while autosave is enabled; compare slot 0 and the source slot bytes before and after the game scene builds | Money, position, mission, catalog, and story restore; the fresh mission-start autosave is suppressed while the intent is pending, both files stay byte-for-byte unchanged, and autosave works again after the restore |
| S41 | With saves on disk, choose New Game (or call `begin_new_game()` while a Continue intent is pending) | Session slot returns to 1, playtime resets, the pending intent is cleared, and every save file stays unchanged until a later manual or autosave writes |
| S42 | Open Settings from the title, change audio, mute, sensitivity, invert Y, and FOV, press Reset, then close with Back/Esc/B | Controls apply live through `AudioManager` and `CameraSettings`, Reset restores defaults, focus stays inside the modal and returns to the Settings button, and hints follow keyboard/gamepad/PlayStation glyphs |
| S43 | Delete `user://guided_start.json`, start New Game, then relaunch and Continue or start New Game again | The coach opens on Move only for the first New Game; after completion or a skip, Continue and later New Game sessions show no coach; deleting the profile file re-arms it |
| S44 | Start New Game, press Backspace/B/Circle, then inspect `user://guided_start.json` | The card closes without pausing, the mission and cash are untouched, and the file records `version: 1, completed: true` |
| S45 | Delete `user://saves/` but keep `user://guided_start.json`, then start New Game | Saves are gone but the completed coach stays quiet; onboarding and save data reset independently |
