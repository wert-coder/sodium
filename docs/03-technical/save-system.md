# Save System

**Status:** Active (v1 implemented)
**Last updated:** 2026-11-18

## Goals

- Never lose progress silently.
- Survive game updates through explicit versioning and migration.
- Keep the format human-readable during development.
- Save and load in under 100 ms for the slice.

## Location

| Platform | Path |
| --- | --- |
| macOS | `~/Library/Application Support/Godot/app_userdata/Nightfall City/savegame.json` |
| Windows | `%APPDATA%\Godot\app_userdata\Nightfall City\savegame.json` |
| Linux | `~/.local/share/godot/app_userdata/Nightfall City/savegame.json` |

The exact Godot user-data directory depends on `application/config/name`. Use
`ProjectSettings.globalize_path("user://")` when debugging.

Audio settings live in a separate `user://settings.json`, and camera preferences live in
`user://camera_settings.json`, so deleting or migrating a save never resets either. See
[audio.md](audio.md) and [settings.md](settings.md).

## Format (version 1)

```json
{
  "version": 1,
  "saved_at_unix": 1763150400,
  "money": 750,
  "mission": {
    "mission_id": "first_job",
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
  "player": {
    "position": [12.5, 0.2, 18.0],
    "rotation_y": 1.5708,
    "health": 100.0
  }
}
```

### Field rules

| Field | Type | Rules |
| --- | --- | --- |
| `version` | int | Required. Reject unknown major versions. |
| `saved_at_unix` | int | Informational; never used to gate loading. |
| `money` | int | ≥ 0; clamped on load. |
| `mission.mission_id` | string | Definition id. Missing legacy field is accepted; a mismatch restarts the active mission. |
| `mission.state` | string | Active step id or `done`. Unknown → first step. |
| `mission.checkpoint.step` | string | Active step id to resume on retry. Missing legacy field → active step. |
| `mission.checkpoint.position` | [x, y, z] | Floats; resume position. Missing legacy field → previous objective. |
| `mission.reward_paid` | bool | True once the completion reward is paid; prevents duplicate payouts. |
| `mission.failed` | bool | True if the save was taken while failed. Load restores the failure HUD. |
| `mission.failure_reason` | string | Display text for a failed save. Ignored when `failed` is false. |
| `mission.time_left` | float | ≥ 0. Remaining seconds on a timed step; 0 when the step has no timer. |
| `player.position` | [x, y, z] | Floats; clamped to world bounds; y ≥ 0. |
| `player.rotation_y` | float | Radians. |
| `player.health` | float | 0–100. |

## Write procedure (v1)

1. Gather data from the player (group `player`), mission (group `mission`), and `GameState`.
2. Serialise with `JSON.stringify(data, "\t")` for readability.
3. Open `user://savegame.json` with `FileAccess.WRITE`.
4. Write the string and close the file.
5. Emit a toast: "Game saved".

**Known risk:** a crash during write can truncate the file. v2 will write to
`savegame.tmp`, flush, then rename over the previous file, keeping one backup.

## Read procedure (v1)

1. If the file does not exist, toast "No save found" and do nothing.
2. Parse JSON. On parse error, toast an error and leave the session untouched.
3. Check `version == 1`; otherwise reject with a clear message.
4. Validate each field; use defaults for missing optional fields.
5. Apply in order: money → mission state → player transform and health.
6. Clear velocity, exit any vehicle, close menus, toast "Game loaded".

## Migration policy

- **Adding a field:** keep the version, provide a default when absent.
- **Changing meaning/removing a field:** increment the version and add a migration function.
- **Breaking world coordinates:** increment the version and either remap or start a new save,
  with an explicit user-facing message.
- Migrations run in order `v1 → v2 → v3` and are unit-tested with fixture files.
- Save files are never silently deleted.

## v2 plan (core sandbox)

- Multiple slots (`slot_0.json` … `slot_3.json`) + autosave.
- Atomic write with backup (`savegame.bak`).
- Save metadata for the load menu: timestamp, mission, playtime, screenshot thumbnail.
- Compressed payload (`.json.gz`) if size becomes a concern.
- Checksum (SHA-256) to detect corruption.
- Migration fixtures in `game/tests/fixtures/saves/`.
- Headless test: load every fixture, assert expected state.

## What is saved — and what is not

| Saved | Not saved |
| --- | --- |
| Player position, health, facing | Ambient traffic/pedestrians |
| Money | Vehicle damage (not implemented) |
| Mission state (definition id, step, checkpoint, timer, reward flag) | Camera orbit |
| (Future) inventory, owned vehicles, world flags | UI state, mouse capture |
| Audio mix in `settings.json` (separate file) | Pause state |
| Camera sensitivity, invert Y, FOV in `camera_settings.json` (separate file) | Camera orbit |

Persistent world objects (doors, mission props, destroyed cars) will use stable IDs and a global
state dictionary, not scene paths. See [world-streaming.md](world-streaming.md).

## Debugging

- Save file is human-readable JSON; open it in any editor.
- Console prints `[Save] saved to …` and `[Save] loaded …` with field summaries.
- To reset: delete `savegame.json` in the user-data folder.
- Never commit save files to git.

## Test cases

| ID | Steps | Expected |
| --- | --- | --- |
| S1 | Fresh launch, `F5`, move, `F9` | Player returns to saved position |
| S2 | Save with $750, restart game, `F9` | Cash displays $750 |
| S3 | Save during `pickup`, reload | Pickup marker present, objective correct |
| S4 | Save during `deliver`, reload | Pickup gone, delivery marker present |
| S5 | Save after `done`, reload | No markers, objective says complete |
| S6 | Corrupt the JSON, `F9` | Error toast, current session unchanged |
| S7 | Delete save, `F9` | "No save found" toast, no crash |
| S8 | Save while driving, reload | Player on foot at car position, no stuck state |
| S9 | Change audio volumes, delete `savegame.json`, relaunch | Audio mix persists from `settings.json` |
| S10 | Change sensitivity, invert Y, and FOV, relaunch | Camera preferences persist from `camera_settings.json` |
| S11 | Save in First Job, start `test_run`, reload the save | Mission id mismatch restarts the active definition safely |
| S12 | Save during `deliver`, reload, fail, `R` | Active step and checkpoint restore; retry does not pay the reward |
| S13 | Save while failed, reload | Failure HUD returns; `R` retries at the saved checkpoint |
