# ADR-0005 — JSON save format, versioned

- **Status:** Accepted
- **Date:** 2026-11-14
- **Deciders:** Project lead
- **Related:** [Save system](../03-technical/save-system.md)

## Context

The slice needs save/load with minimal setup. The format must be debuggable by a beginner,
survive schema changes during development, and not paint us into a corner for multiple slots,
autosave, or platform-specific paths later.

## Decision

Use **human-readable JSON** at `user://savegame.json`, with an explicit integer `version` and a
documented schema. Keep serialisation in `SaveManager`; gameplay systems expose
`get_save_data`/`load_save_data`. Plan atomic writes and migrations for v2.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| JSON | Readable, built-in, easy to diff and debug | Larger, no binary safety, easy to corrupt by hand | **Chosen** |
| Godot `ConfigFile` | Simple key/value, built-in | Flat structure, weak typing, awkward for nested state | Rejected |
| Binary (`var_to_bytes`) | Compact, fast | Opaque, versioning and migration harder to debug | Deferred |
| SQLite | Queries, robustness | Overkill, native dependency | Rejected |

## Consequences

### Positive

- Anyone can inspect a save in a text editor.
- Versioning and migration are straightforward.
- No binary assets or native dependencies.

### Negative / accepted costs

- Human editing can corrupt saves; validation must be defensive.
- No built-in atomicity; a crash mid-write can truncate the file.
- Large worlds will need compression or a binary payload later.

### Follow-ups

- v2: temp-file write + rename, backup, checksum, slots, autosave.
- Add fixture-based migration tests.
- Encrypt or obfuscate only if cheating becomes a real concern (not a goal for single-player).

### Update — 2026-11-19

v2 implements the follow-ups relevant to saves: files now live in `user://saves/slot_N.json`, writes
go to a temp file and rename atomically, a `.bak` holds the previous contents, three manual slots and
an autosave slot exist, v1 `savegame.json` migrates into slot 1, and fixture-based migration tests
are in the smoke suite. Checksums remain deferred; parse failures recover from the backup. The JSON
choice is unchanged.

## Review date

Before the core sandbox save system ships.
