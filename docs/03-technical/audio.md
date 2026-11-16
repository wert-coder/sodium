# Audio System

**Status:** Active (buses, settings, and pause mixer implemented; no audible assets yet)
**Last updated:** 2026-11-15

## Bus layout

`game/default_bus_layout.tres` defines six buses. It is registered through
`audio/buses/default_bus_layout` in `project.godot` and loads before autoloads.

| Bus | Index | Sends to | Purpose |
| --- | --- | --- | --- |
| Master | 0 | — | Final output; owns the global mute |
| Music | 1 | Master | Non-diegetic score and radio music bed |
| SFX | 2 | Master | World and player one-shots |
| Dialogue | 3 | Master | Speech and barks |
| Radio | 4 | Music | In-world radio; follows the music slider |
| Ambience | 5 | Master | Looping city beds |

Bus names are stable identifiers used by code, settings JSON, and future stream players. Renaming
a bus is a migration, not a cosmetic change.

## Settings model

`AudioManager` is the only code allowed to touch `AudioServer`. Gameplay and UI call its API:

| Method | Behavior |
| --- | --- |
| `set_volume(bus, linear)` | Clamp 0–1, apply dB, emit `volumes_changed`, schedule a save |
| `get_volume(bus)` | Current linear value |
| `set_muted(bool)` | Mute or unmute Master, emit `mute_changed`, schedule a save |
| `reset_to_defaults()` | Restore the mix below and save |
| `load_settings()` / `save_settings()` | Read or write `user://settings.json` |
| `apply_all()` | Reapply stored values after a device or layout change |

Defaults:

| Bus | Linear | Approx. dB |
| --- | --- | --- |
| Master | 0.80 | −1.9 |
| Music | 0.65 | −3.7 |
| SFX | 0.85 | −1.4 |
| Dialogue | 1.00 | 0.0 |
| Radio | 0.70 | −3.1 |
| Ambience | 0.70 | −3.1 |

A linear value of zero sets −80 dB and mutes the bus. Muting Master never changes the stored
volume, so unmuting restores the previous mix. Changes are debounced by 0.4 s and also flushed on
exit.

### Persistence format

`user://settings.json` is separate from the save game so deleting a save never resets audio:

```json
{
  "version": 1,
  "audio": {
    "Master": 0.8,
    "Music": 0.65,
    "SFX": 0.85,
    "Dialogue": 1.0,
    "Radio": 0.7,
    "Ambience": 0.7
  },
  "muted": false
}
```

Missing files or fields fall back to defaults. Unknown bus keys are ignored. This is a settings
file, not save-game state; it is not covered by save slots or missions.

## Pause menu

`game/scripts/ui/pause_menu.gd` is a `CanvasLayer` at layer 20 with `PROCESS_MODE_ALWAYS`.
`Esc` toggles it, pauses the scene tree, and releases the mouse. It exposes Master, Music, and SFX
sliders plus a mute toggle; the remaining buses are mixed in code until they have sources. Sliders
write through `AudioManager`, so changes are immediate and persist on the next launch.

## Rules

1. No script outside `audio_manager.gd` calls `AudioServer` directly.
2. Volume values in code and JSON are linear 0–1; dB conversion happens once in the manager.
3. UI never owns audio state; it reads and writes the autoload.
4. New buses must be added to the layout, `BUS_NAMES`, defaults, and this document.
5. Audible assets still require a licensed source in the
   [asset register](../04-art-audio/asset-register.md).

## Tests

The headless smoke test checks:

- the autoload and all six buses exist;
- a volume change reaches the bus in dB;
- settings write to disk and reload;
- master mute reaches silence;
- the pause menu opens/closes the tree and its Music slider changes volume live.

Manual checks are in the [test plan](../07-qa-release/test-plan.md) under Audio.
