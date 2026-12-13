# Audio Direction

**Status:** Active (buses, settings, pause mixer, original prototype sounds, layered city ambience, and one radio station implemented)
**Last updated:** 2026-12-13

## Identity

The city sounds like a city that never quite sleeps: distant traffic, rain on metal, a bass
line through a wall, a radio fading as you drive under a bridge. The mix is **diegetic-first**.
Music is sparse, source-driven, and used to mark places and people, not to fill silence.

### Keywords

- Rain, tyre hiss, sodium hum, distant sirens
- Warm analogue radio, tape saturation, low-end weight
- Interior intimacy vs exterior space
- Silence as tension

## Mix philosophy

| Layer | Role | Level |
| --- | --- | --- |
| Dialogue | Always intelligible | −6 dBFS peak |
| Player vehicle | Feedback and speed | −10 dBFS |
| World ambience | Place and mood | −18 dBFS |
| SFX (interactions, footsteps) | Confirmation | −12 dBFS |
| Music (diegetic) | Identity, source-based | −16 dBFS |
| Music (score) | Rare, emotional beats | −20 dBFS |

- Loudness target: −16 LUFS integrated for gameplay, −23 LUFS for cinematics.
- Dynamic range preserved; no brick-wall limiting.
- Radio has its own ducking bus when dialogue plays.
- All loops are seamless and have 2–3 variants to avoid repetition.

## Soundscape by district (full game)

| District | Bed | Accents |
| --- | --- | --- |
| The Docks | Wind, gulls, crane motors, container clangs | Fog horns, distant trains |
| Ash Row | Pub murmur, TVs, domestic clatter | Church bells, dogs |
| Meridian | HVAC hum, polished footsteps, traffic | Lift chimes, security radios |
| Lowline | Club bleed, crowds, taxi horns | Neon buzz, buskers |
| The Cut | Rail rumble, market chatter | Trains, shutters, hawkers |
| Sable Point | Wind, sea, gravel, quiet engines | Crickets, distant parties |

## Music

- **Radio stations:** 4–6 stations, each with a distinct genre and DJ voice. Music must be
  original or licensed; no placeholder commercial tracks in shipped builds.
- **Prototype station:** SODIUM FM 88.4 carries an original five-second ident and three
  synthwave tracks (*Lowline Nights*, *Meridian Glass*, *Ash Row Rain*). All four files are
  regenerated deterministically by `tools/generate_audio.py`; there is no licensed or placeholder
  commercial music in the build. One station ships until the city has a second district to reach.
- **DJ voice:** deferred until voice production. Station imaging is instrumental, and the HUD
  names the station and track, so text carries what a DJ will later say.
- **Score:** sparse cues by location and story beat. No wall-to-wall score in free roam.
- **Source music:** club interiors, shop radios, car stereos. The car radio is filtered by the
  Radio bus (which follows the Music slider); interiors and occlusion remain future work.
- **Stingers:** mission start, failure, discovery, chase escalation.

## SFX priority list

### Slice (prototype pass implemented)

1. ✅ Footsteps: three original concrete variants with speed-scaled volume.
2. ✅ Vehicle: seamless engine loop that follows speed; door open/close.
3. ✅ UI: confirmation, cash, interaction error, pause click.
4. ✅ Impact: player hit by traffic, paired with knockback.
5. ✅ Ambience: city bed, distant traffic, wind.
6. ✅ Tyre roll, skid, horn, crash.
7. ⬜ Markers: pickup hum (delivery confirmation ships as `cash`).

### Core sandbox

- Gunshots with tail and distance layers, impacts by material.
- Melee whoosh/impact/body fall.
- Police sirens with Doppler and distance filtering.
- Rain: roof, street, puddle, umbrella layers.
- Crowd: walla beds with random one-shots.
- Vehicle damage: glass, metal, tyre blowout.

## Implementation plan

| Phase | Work |
| --- | --- |
| 0.2 | ✅ Audio buses (Master, Music, SFX, Dialogue, Radio, Ambience), persistent settings, pause sliders and mute |
| 0.2 | ✅ Footsteps, engine loop, UI, cash, door, error, and impact prototypes |
| 0.3 | Ambience beds, mission stingers, tyre and skid layers |
| 0.4 | ✅ One-station radio framework; district beds and occlusion remain future work |
| 0.5 | Full SFX pass, mix, loudness normalisation |

Bus names are stable identifiers. `Radio` sends to `Music`; `Music`, `SFX`, `Dialogue`, and
`Ambience` send to `Master`. Defaults and the settings file are documented in
[audio.md](../03-technical/audio.md).

Godot nodes:

- `AudioStreamPlayer` for music/UI.
- `AudioStreamPlayer3D` for world SFX with attenuation and Doppler.
- `AudioBusLayout` resource at `game/default_bus_layout.tres`, registered in `project.godot`.
- Occlusion via raycast to listener, low-pass filter when blocked (future).

## Placeholder policy

- The current build ships **original synthesized prototypes**: footsteps, an engine loop, and
  interaction/UI cues. They are intentionally simple and are replaced or layered as the mix grows.
- Regenerate them with `python3 tools/generate_audio.py`; every file is deterministic and
  project-owned, so there is no sample-licensing dependency.
- Prototype sounds may also use CC0 sources, recorded in the asset register.
- Any placeholder audible in a public build must be licensed and credited.

## Licensing rules

1. Every track and SFX has a documented license and source.
2. No "royalty-free" asset without a stored license file.
3. Music used in trailers needs separate sync rights if not original.
4. Voice actors sign a release covering game and marketing use.
5. The asset register is the single source of truth.

## References

- *GTA* radio as world-building and pacing
- *Mafia* licensed period music and sparse score
- *The Last of Us* dynamic mix and silence
- *Cyberpunk 2077* district-specific source music
- Sound designers: Ben Burtt (spatial clarity), Randy Thom (point of view)

Use references for principles, not for copying.
