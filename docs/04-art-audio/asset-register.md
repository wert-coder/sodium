# Asset Register

**Status:** Active
**Last updated:** 2026-12-18

Every asset added to the project is recorded here. No entry, no merge.

Imported runtime art — models, textures, HDRIs, and generated derivatives — is pinned with source
URL and SHA-256 in [`docs/03-technical/asset-pipeline.md`](../03-technical/asset-pipeline.md).
That registry is canonical for binary assets; this register covers the project-original and
approved-source envelope around them.

## Rules

1. Record **source, author, license, and retrieval date** for every third-party asset.
2. Store the license text in `game/assets/third_party/<asset>/LICENSE`.
3. Original assets are marked "Original — CC BY 4.0" and dated.
4. Never add an asset with an unclear license. If in doubt, commission or create it.
5. Update this register in the same PR that adds the asset.

## Current assets

| Asset | Type | Path | Author | License | Source | Date | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Runtime primitive meshes | 3D | Generated in code | Project | Original — CC BY 4.0 | N/A | 2026-11-14 | Boxes, cylinders, spheres, capsules |
| Procedural sky | Environment | Generated in code | Project | Original — CC BY 4.0 | N/A | 2026-11-14 | `ProceduralSkyMaterial` |
| HUD text | UI | Runtime theme | Project | Original — CC BY 4.0 | N/A | 2026-11-14 | Godot default font |
| `footstep_1.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Synthesized concrete footstep, 0.16 s |
| `footstep_2.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Synthesized concrete footstep, 0.16 s |
| `footstep_3.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Synthesized concrete footstep, 0.16 s |
| `engine_loop.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Seamless 2 s engine loop, sample-exact |
| `engine_stall.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-13 | 1.1 s descending chug, rattle, and final clunk for a stalled engine |
| `engine_restart.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-13 | 1.35 s starter crank that catches into an uneven idle, then settles |
| `ui_click.wav` | UI | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Menu click, 0.07 s |
| `ui_confirm.wav` | UI | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Two-tone confirmation, 0.23 s |
| `cash.wav` | UI | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Reward arpeggio, 0.42 s |
| `door.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Car door thump and click, 0.24 s |
| `error.wav` | UI | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Low square-wave negative cue, 0.25 s |
| `impact.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-16 | Body impact thump and noise, 0.28 s |
| `melee_swing.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-20 | Whoosh, pitched per combo hit |
| `melee_hit.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-20 | Fist impact thump |
| `melee_block.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-20 | Dull guard impact |
| `melee_grab.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-11-20 | Light cloth/scuff grab cue |
| `siren_loop.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-04 | Seamless 2 s two-tone wail, sample-exact loop |
| `bullet_impact.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-04 | Positional world/vehicle impact crack, 0.16 s |
| `flesh_hit.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-04 | Positional character impact thud, 0.20 s |
| `hitmarker.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-04 | Short confirmed-hit tick, 0.06 s |
| `tyre_screech.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-04 | Positional hard-stop squeal, 0.55 s |
| `skid_loop.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | Loopable 2 s tyre squeal for sustained slip |
| `tyre_roll_loop.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | Loopable 2 s rolling rumble and wet-road hiss |
| `car_crash.wav` | SFX | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | 0.55 s metal crunch and low impact thump |
| `rain_loop.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | Loopable 8 s rain hiss and rumble |
| `thunder.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | 4 s storm crack and roll, placed positionally |
| `city_day_loop.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | Loopable 8 s daytime traffic and city rumble |
| `city_night_loop.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | Loopable 8 s night air, distant rumble, and crickets |
| `construction_loop.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | Loopable 8 s site machinery and five clanks |
| `distant_siren.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | 3.6 s off-screen siren swell |
| `car_horn.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | 0.5 s two-tone street horn |
| `construction_clank.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | 0.7 s metal clank for the distant site |
| `dog_bark.wav` | Ambience | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-08 | 0.55 s two-bark off-screen cue |
| `radio_sodium_ident.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-13 | 5.25 s SODIUM FM tuning sweep, static, and three-note signature |
| `radio_lowline_nights.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-13 | 44.1 s sixteen-bar A-minor synthwave track at 92 BPM |
| `radio_meridian_glass.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-13 | 36.1 s sixteen-bar D-minor synthwave track at 114 BPM |
| `radio_ash_row_rain.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-13 | 49.2 s sixteen-bar E-minor synthwave track at 82 BPM |
| `radio_kiln_ident.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-18 | 5.08 s KILN FM tuning sweep, yard static, anvil hits, and minor triad |
| `radio_slag_and_steam.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-18 | 32.9 s sixteen-bar E-minor works-yard industrial track at 126 BPM |
| `radio_gatehouse_static.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-18 | 40.8 s sixteen-bar D-minor works-yard industrial track at 100 BPM |
| `radio_stack_light.wav` | Radio | `game/assets/audio/` | Project | Original — CC BY 4.0 | `tools/generate_audio.py` | 2026-12-18 | 30.2 s sixteen-bar A-minor works-yard industrial track at 138 BPM |

## Approved sources (pre-cleared)

These sources are acceptable for prototypes and, with registration, for release:

| Source | License | Restrictions |
| --- | --- | --- |
| Poly Haven | CC0 | None; still register |
| Kenney | CC0 | None; still register |
| Freesound (CC0 filter) | CC0 | Verify per file |
| OpenGameArt (CC0/CC BY) | Varies | Check per asset |
| Original Blender work | Project-owned | CC BY 4.0 |
| Commissioned work | Contract | Contract must grant distribution rights |

## Prohibited sources

- Ripped assets from commercial games.
- Images or fonts from a Google search without a license.
- "Free" music with no written license.
- AI-generated assets whose training/provenance terms are unclear for commercial use.
- Any asset from a source that requires attribution we cannot legally provide.

## Pending

| Item | Needed for | Owner | Status |
| --- | --- | --- | --- |
| UI font (licensed grotesk) | Core sandbox | Art | Not started |
| Production vehicle engine layers | Core sandbox | Audio | Prototype loop done; RPM layers pending |
| Footstep material sets | Core sandbox | Audio | Concrete prototype done; other surfaces pending |
| Ambience beds (city, traffic, wind) | Core sandbox | Audio | Not started |
| Radio tracks (4 stations) | Content build | Audio/Music | Two stations and six tracks done (SODIUM FM, KILN FM); two stations pending |
| Recorded story/mission VO | Content build | Audio | Cue hooks and silent-subtitle fallback ship; recordings pending |
| Character base mesh | Content build | Art | Done: Tevy casual walker base with five pedestrian silhouettes and three officer liveries |
