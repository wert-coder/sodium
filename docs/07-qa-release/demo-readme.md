# Sodium — Nightfall City demo

Version {{VERSION}}

A moody open-world crime sandbox vertical slice. Three districts, twenty authored contracts,
repeatable side jobs, police heat, rain, radio, and a drivable city. This is a development demo,
not a finished game.

## Run it

| Platform | File | Notes |
| --- | --- | --- |
| Windows 10/11 (64-bit) | `Sodium.exe` | If SmartScreen appears, choose **More info → Run anyway**. |
| macOS 11+ (Apple silicon or Intel) | `Sodium.app` | The build is unsigned. Right-click the app and choose **Open**, or allow it in **System Settings → Privacy & Security**. |
| Linux (64-bit, X11 or Wayland) | `Sodium.x86_64` | `chmod +x Sodium.x86_64` if the archive lost the executable bit. |

The renderer is Forward+, so a Vulkan-capable GPU is required. The demo targets 1280×720 and
scales to the window. Saves live in the standard Godot user-data folder for the app
(`Sodium`), not next to the executable.

## Controls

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
| Handbrake (driving) | `Space` | `LB` / `L1` |
| Interact (missions) | `E` | `X` / Square |
| Punch / throw | `LMB` | `RB` / `R1` |
| Block / aim | `RMB` (hold) | `LB` / `L1` (hold) |
| Grab / drop | `G` | D-pad Down |
| Draw pistol / equip fists | `2` / `1` | D-pad Right / Left |
| Fire | `LMB` | `RB` / `R1` |
| Reload | `R` | D-pad Up |
| Retry after mission failure | `R` | D-pad Up |
| Map | `M` | View / Create |
| Save / load | `F5` / `F9` | — |
| Pause | `Esc` | Menu / Options |

## Getting started

Follow the yellow marker, pick up the package with `E`, and deliver it to the green marker. Rosa's
lines appear as subtitles above the prompt. If traffic knocks you out, press `R` to retry from the
last checkpoint. After First Job, press `P` and open `CONTRACTS` to start the next contract; each
finished contract unlocks the next one.

The safehouse plaza holds the ammo counter, repair bay, used-car lot, courier board, chop shop, and
shakedown board. Step into the cyan ring near spawn or rest at the safehouse to autosave.

## Known issues

- The trio of platform builds is unsigned. macOS Gatekeeper and Windows SmartScreen will warn on
  first launch.
- Mission voice lines are text-only in this build. The subtitles are final; recorded VO is a later
  pass. A missing voice cue is silent by design.
- The mission marker can clip through buildings at some angles (issue #23).
- Performance varies with crowd density, weather, and streaming. Report the version from the pause
  menu with any bug.

## License

Code is MIT licensed. Original art, audio, and writing are CC BY 4.0. Third-party runtime assets are
CC0 1.0. The names "Sodium" and "Nightfall City" are all rights reserved. See `LICENSE` and
`CREDITS.md` next to this file.
