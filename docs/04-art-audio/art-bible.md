# Art Bible — Sodium

**Status:** Active
**Last updated:** 2026-11-14

## Visual identity

**One line:** rain-soaked neon noir at dusk — warm sodium light against cold blue shadows.

The city should look like a memory of a city rather than a photograph: confident shapes,
limited palette, strong light sources, deep shadows, and a constant sense of wet air. We aim for a
stylised-realistic look that a small team can sustain, not photorealism.

### Mood keywords

- Dusk, rain, sodium, neon, diesel, wet asphalt
- Quiet tension, not chaos
- Lived-in, repaired, layered, slightly tired
- Warm interiors, cold exteriors

## Palette

### Environment

| Token | Hex | Use |
| --- | --- | --- |
| Sky top | `#101A2B` | Upper sky at dusk |
| Sky horizon | `#C4623B` | Warm horizon band |
| Fog | `#3A2C45` | Purple-grey distance haze |
| Asphalt | `#1E2126` | Roads, wet |
| Sidewalk | `#4A4A48` | Concrete |
| Concrete | `#5A5B5E` | Buildings, mid tone |
| Concrete dark | `#33363B` | Building shadow sides |
| Brick | `#6B4A3E` | Older blocks |
| Steel | `#43505A` | Industrial details |

### Accents

| Token | Hex | Use |
| --- | --- | --- |
| Sodium | `#FFB25E` | Streetlights, windows, warm practicals |
| Neon cyan | `#45E0D0` | Signs, UI objective |
| Neon magenta | `#FF4FA3` | Signs, nightlife |
| Neon amber | `#FFC857` | Mission pickup, cash |
| Tail red | `#E5484D` | Vehicles, danger |
| Headlight | `#DCEBFF` | Car lights |

**Rule:** no more than **two accent hues** in a single view. Neon is punctuation, not wallpaper.

## Shape language

| District | Shapes | Materials |
| --- | --- | --- |
| Docks | Long horizontals, cranes, containers | Corrugated metal, rust, concrete |
| Ash Row | Narrow verticals, pitched roofs, chimneys | Brick, timber, soot |
| Meridian | Clean verticals, glass, plazas | Glass, steel, polished stone |
| Lowline | Layered signage, awnings, curves | Painted plaster, neon, fabric |
| The Cut | Arches, rails, trusses | Iron, gravel, tarpaulin |
| Sable Point | Wide horizontals, walls, gates | Stone, ivy, brass |

The slice uses simple boxes: read it as a **massing study**, not final architecture. Building
heights vary; rooflines are not flat across a block; one landmark is visibly taller.

## Lighting

- **Key:** low warm sun (≈ 15–25° elevation), long shadows, warm colour `#FFB27A`.
- **Fill:** cool sky ambient, blue-purple, low intensity.
- **Practicals:** streetlights, windows, signs, headlights. Emissive materials preferred over
  real lights for cost.
- **Fog:** light purple-grey, density tuned so the far skyline fades but remains readable.
- **Contrast:** silhouettes must read at 100 m. If a building disappears against the sky, add a
  rim or adjust value.
- **Night (future):** sodium pools, neon reflections, deep blue shadows. Never pure black.

## Materials and surfaces

- Wet asphalt: low roughness, subtle normal variation, specular highlights from signs.
- Concrete: high roughness, value variation per building, no tiling obviousness.
- Glass: dark, reflective, with warm interior glows; avoid mirror-perfect at distance.
- Metal: slightly metallic, edge wear, rust streaks near the docks.
- Fabric: awnings, banners, umbrellas — matte, saturated but worn.

## Scale and proportions

| Element | Meters | Notes |
| --- | --- | --- |
| Storey | 3.2 | Floor-to-floor |
| Ground floor | 4.5 | Retail, taller |
| Road lane | 3.5 | 7 m for two lanes |
| Sidewalk | 3.0–5.0 | Wider in busy districts |
| Curb | 0.15 | Visual in slice |
| Door | 2.1 | Standard |
| Car | 1.8 × 4.2 | Slice proportions |
| Human | 1.8 | Eye height 1.65 |
| Streetlight | 6–8 | Pole height |

A player must never feel like a giant or a child. Verify against doors, cars, and storefronts.

## Slice visual rules

- Buildings: massed by district — rowhouse terraces, perimeter shop walls, downtown towers, and
  industrial sheds — 8–150 m tall, palette from the concrete/brick range.
- Neon: one emissive strip per ~3 blocks, colours from the accent palette.
- Road dashes: white, 2 m long, 6 m gap.
- Markers: pickup amber, delivery cyan, theft gold, shakedown violet; all emissive and animated
  (float + spin).
- Sky: procedural dusk gradient, no textures.
- Fog: subtle, not a wall.

## Asset pipeline (production)

1. **Blockout** in Godot with primitives; test scale and sightlines.
2. **Model** in Blender, metric scale, origin at ground centre, +Z forward, Y up (Blender
   convention), applied transforms.
3. **UV and texture** with trim sheets and tiling materials; avoid unique textures per prop.
4. **LODs** at 100%, 50%, 20%, plus an impostor for buildings.
5. **Export** glTF 2.0 binary (`.glb`) to `game/assets/models/<category>/`.
6. **Import** in Godot; set scale, collision, LODs, and material overrides.
7. **Validate** in the test scene at 1.8 m eye height and from a car.
8. **Register** in [asset-register.md](asset-register.md).

### Naming

```
sm_<category>_<name>_<variant>.glb     # static mesh
sk_<character>_<part>.glb              # skinned
t_<surface>_<variant>_<resolution>.png # texture
m_<surface>_<variant>.tres             # material
vfx_<effect>_<variant>.tscn            # particles
```

Examples: `sm_building_ashrow_01.glb`, `t_asphalt_wet_2k.png`, `m_concrete_dark.tres`.

## Technical budgets per asset

| Asset | Triangles (LOD0) | Texture | Notes |
| --- | --- | --- | --- |
| Hero building | 15k | 2k atlas | Landmark only |
| Standard building | 3k | 1k or trim | Reused kits |
| Prop | 500 | 512 | Crates, bins, signs |
| Vehicle | 25k | 2k | Interior simplified |
| Character | 30k | 2k | 4–6 material slots max |
| Weapon | 8k | 1k | First-person/third-person |

## UI visual style

- Dark translucent panels, 1 px light border, no heavy gradients.
- Type: grotesk, tight tracking, tabular numerals for money and speed.
- Accent colours match the world: amber for money, cyan for objectives, red for danger.
- Icons: simple geometric silhouettes with distinct shapes (not colour-only).
- Motion: 120–180 ms ease-out; no bounce except toasts.

## Do / don't

| Do | Don't |
| --- | --- |
| Light with 2–3 sources and deep shadow | Flat ambient light everywhere |
| Use fog to create depth | Fog as a visibility barrier |
| Repeat kits with variation | Copy-paste identical blocks |
| Keep accents rare | Neon on every surface |
| Readable silhouettes | Detail that disappears at 50 m |
| Wet reflections in key views | Mirror-perfect water everywhere |

## References

- *Mafia III* — period detail, bayou light, signage density
- *Sleeping Dogs* — neon streets, market clutter, rain
- *Cyberpunk 2077* — verticality, district contrast
- *The Getaway* — London overcast realism, restrained palette
- *Blade Runner 2049* — fog, scale, sodium vs cyan
- Photographers: Gregory Crewdson, Todd Hido, Masataka Nakano

Use references for **principles**, never copy a specific composition or asset.
