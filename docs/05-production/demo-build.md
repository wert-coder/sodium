# Demo build

**Status:** Active
**Last updated:** 2026-12-15

`tools/build_demo.sh` exports the three desktop packages used for playtests and the public demo.
The pipeline is deliberately unsigned: it produces distributable archives with a clear first-launch
warning, while signing and notarisation stay a release-time decision.

## Presets

`game/export_presets.cfg` commits three presets:

| Preset | Platform | Architecture | Output |
| --- | --- | --- | --- |
| `Linux` | Linux | x86_64 | `Sodium.x86_64` |
| `Windows` | Windows Desktop | x86_64 | `Sodium.exe` |
| `macOS` | macOS | universal (Intel + Apple silicon) | `Sodium.app` |

All three use Forward+ and exclude `tests/*` plus the two mission fixtures that only exist for the
test suites. Linux and Windows embed the PCK; macOS ships `Sodium.pck` inside the app bundle because
Godot does not support embedded PCKs there. The macOS preset uses the testing distribution type with
signing and notarisation disabled, so Gatekeeper warns on first launch. Universal and arm64 macOS
exports require ETC2/ASTC texture import, so `rendering/textures/vram_compression/import_etc2_astc`
is enabled in `game/project.godot`; disabling it fails the macOS preset with a configuration error.

## Version

`game/project.godot` owns `application/config/version`. The build script reads it, names the
archives, writes it into the packaged README, and the pause menu shows the same value. Bump it when
the milestone changes; never edit the packaged version by hand.

## Templates

The script needs the Godot 4.7.2 export templates. Install them from the editor
(**Editor → Manage Export Templates**) or download the official `.tpz` and unpack `templates/` to:

- macOS: `~/Library/Application Support/Godot/export_templates/4.7.2.stable`
- Linux: `~/.local/share/godot/export_templates/4.7.2.stable`

Set `GODOT_TEMPLATES` to override the location, or `GODOT_BIN` when Godot is not at the default
macOS path.

## Build

```bash
tools/build_demo.sh
tools/build_demo.sh --version 0.6.0-dev --only macos
```

The script writes to `build/demo/<version>/`:

```
linux/Sodium.x86_64
windows/Sodium.exe
macos/Sodium.app
sodium-<version>-linux.zip
sodium-<version>-windows.zip
sodium-<version>-macos.zip
SHA256SUMS
```

Each archive contains the build, `LICENSE`, `CREDITS.md`, and the player-facing `README.md`
rendered from [demo-readme.md](../07-qa-release/demo-readme.md) with the version substituted. The
directory is ignored by git; attach archives to a GitHub Release or a playtest thread, never commit
them.

## CI

[`demo-build.yml`](../../.github/workflows/demo-build.yml) runs the same script on Ubuntu for a
manual `workflow_dispatch`, a `v*` tag, or a pull request that changes the demo pipeline. It
downloads the Linux editor and the export templates, exports all three presets, checks the archive
contents, boots the Linux package headlessly, and uploads `sodium-demo` as a workflow artifact.
macOS signing still requires a macOS runner and project certificates, so the workflow intentionally
ships unsigned packages.

## Verification

Before attaching a build:

1. Run the full acceptance gate in [test-plan.md](../07-qa-release/test-plan.md) on the tagged
   commit.
2. Launch the macOS build locally (or the matching host package) from a path with spaces.
3. Confirm the title screen loads (`[Title] Sodium ready`), New Game enters the city
   (`[Main] Sodium ready`), and the pause menu shows the expected version.
4. Check that `tests/` and the test-only mission JSON are absent from the PCK or app bundle.
5. Record archive sizes and SHA-256 checksums in the release notes.
6. Note in the release notes that builds are unsigned and VO is subtitle-only.
