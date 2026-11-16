# Audio Direction

**Status:** Active (buses, volume settings, and pause mixer implemented; no audible assets yet)
**Last updated:** 2026-11-16

## Identity

Nightfall City sounds like a city that never quite sleeps: distant traffic, rain on metal, a bass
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
- **Score:** sparse cues by location and story beat. No wall-to-wall score in free roam.
- **Source music:** club interiors, shop radios, car stereos. Filtered by distance and occlusion.
- **Stingers:** mission start, failure, discovery, chase escalation.

## SFX priority list

### Slice (none implemented)

1. Footsteps: concrete, asphalt, wet, grass (future).
2. Vehicle: engine loop with RPM layers, tyre roll, skid, door open/close, horn.
3. UI: objective update, cash, interaction, error.
4. Ambience: city bed, distant traffic, wind.
5. Markers: pickup hum, delivery confirmation.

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
| 0.2 | Footsteps and vehicle engine prototype |
| 0.3 | Ambience beds, UI sounds, mission stingers |
| 0.4 | Radio framework, district beds, occlusion |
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

- The current build is **silent**: buses and settings exist, but no audible assets ship yet.
- Prototype sounds may be generated tones or CC0 freesound assets, recorded in the asset register.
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
