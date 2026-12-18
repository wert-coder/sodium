# Scale and Texel-Density Audit (R2-15)

**Status:** Complete — 2026-12-06
**Contract:** 1 Godot unit = 1 metre, +Y up. Actors face -Z; facades face +Z or ±X.
**Acceptance:** `res://tests/world_test.tscn` → `_check_scale_metrics()` (23 checks).

This is the recorded metre table for every repeated element in Nightfall City. Values are the
shipped runtime values, not design targets. The world suite pins the playable ranges so a changed
import scale, collision proxy, lane offset, door constant, or texture tile fails a check instead
of only showing up in a screenshot.

## 1. The reference human

| Element | Shipped value | Reference | Test |
| --- | --- | --- | --- |
| Player capsule | 0.8 m wide × 1.8 m tall (radius 0.4, centre 0.9) | Adult 1.7–1.9 m | `player capsule is 1.8 m tall`, `…0.8 m wide` |
| First-person eye | 1.65 m standing | Adult eye 1.55–1.75 m | `first-person eye line is 1.65 m` |
| Crouch eye | 1.00 m | Deep game crouch | — |
| Step assist | 0.35 m | Clears the 0.16 m curb, below knee height | `step assist clears the 0.16 m curb…` |
| Pedestrian hitbox | Capsule r 0.3, h 1.8, centre 0.9 | Same envelope as the player | `pedestrian hitbox reaches the visible head line` |
| Pedestrian head band | Above 1.45 m | Head bone at 1.54 m in the walk clip | `pedestrian headshots start at the neck…` |
| Walker eye (model scale 1.0) | 1.593 m in `walk`, 1.647 m idle | Adult eye 1.55–1.75 m | `walker eye line sits at human height…` |
| Walker head bone | 1.542 m in `walk` | — | — |
| Walker foot contact | Toe 0.009–0.066 m above the root in `walk` | Planted foot near the pavement | `walker feet meet the pavement…` |
| Per-walker scale roll | 0.94–1.04 | Crowd height variation | — |

The old pedestrian proxy was **1.2 m tall with a 1.08 m head threshold**, so a shot aimed at the
visible chest or head of a 1.59 m walker passed over the collision body. It now uses the same
1.8 m envelope as the player, and the firearm test aims the headshot at 1.55 m instead of 1.15 m.
The collision node is explicitly named `Collision` so tests and future code do not depend on
Godot's generated node name.

## 2. Doors, rooms, and floors

| Element | Shipped value | Reference | Test |
| --- | --- | --- | --- |
| Shop/office/lobby doorway | 1.8 m wide × 2.35 m high | Double commercial entrance 1.8–2.0 × 2.1–2.4 m | `every enterable doorway is 1.8 m wide…` |
| Door leaf | 1.62 × 2.12 × 0.045 m glass pivot, opened 98° | One wide pivot leaf | — |
| Door threshold | 0.05 m top; 0.02 m above the interior floor | Walkable sill | — |
| Interior clear height | 2.55–3.05 m | Small retail 2.6–3.2 m | `every enterable room clears 2.5 m…` |
| Interior width | 5.0–8.0 m | Small shop/office bay | `…and 4.5 m` |
| Interior depth | 4.6–8.0 m | Small shop/office bay | `…and 4.5 m` |
| Upper workroom height | ≤ 2.55 m | Converted office/storey | — |
| Upper floor slab | 0.12 m above the storefront band | — | — |
| Storey height, downtown | 3.1 m | Office/residential 3.0–3.6 m | — |
| Storey height, default | 3.4 m | Office/residential 3.0–3.6 m | — |
| Storey height, curtain-wall style | 3.35 m | — | — |
| Storey height, ribbon-window style | 3.15 m | — | — |
| Window, punched | 1.15 × 1.45 m | Residential 1.0–1.5 × 1.3–1.6 m | — |
| Window, ribbon | 1.55 × 1.18 m | Office ribbon | — |
| Window, curtain wall | 1.30 × 2.05 m | Office curtain wall | — |
| Window, residential alternate | 1.02 × 1.32 m | Residential | — |
| Storefront band | 3.0–3.9 m; 4.2 m forced downtown | Ground-floor retail | — |

The 1.8 m entrance is deliberately generous: the player capsule is 0.8 m wide, leaves clear space
for the propped door, and the 2.35 m head height clears the 1.8 m player with 0.55 m to spare.
The interior floor sits 0.03 m above the sidewalk and the threshold another 0.02 m, so entering
takes a 5 cm step over the sill; the 0.35 m step assist handles it without a teleport prompt.

## 3. Streets, lanes, and vehicles

| Element | Shipped value | Reference | Test |
| --- | --- | --- | --- |
| Block | 34–47 m per axis (core 40 m) | Dense city block | `block mapping follows the surveyed block centres…` |
| Carriageway | 9.5–21.5 m curb to curb (core 14.0 m) | 4-lane boulevard to narrow side street | `boulevard carriageway is 14 m…` |
| Grid pitch | Variable (block + road) | — | — |
| Marked lane edge | `width / 2 − 0.85` m from the centre line | 0.85 m gutter to the curb | — |
| Traffic lane centre | `clamp(width × 0.214, 2.5, 3.3)` m | Centre of the marked half | `traffic runs 3 m from the centre line` |
| Opposing mirror gap | ≥ 2.9 m at the narrowest road; 3.9 m on a 14 m core road | > 1.0 m | `opposing cars keep more than a metre…` |
| Centre line | Double solid, 0.12 m wide, 0.28 m apart | — | — |
| Crosswalk stripe | 2.2 × 0.45 m, 1.0 m pitch | — | — |
| Sidewalk slab top | 0.12 m | Curb/kerb 0.10–0.20 m | `the sidewalk slab and walker plane…` |
| Curb face | 0.16 m above the asphalt, 0.3 m thick | Curb 0.10–0.20 m | `curb face is 16 cm…` |
| Sidewalk furniture strip | 1.3 m from the block edge | Lamps/bins/hydrants at the curb | — |
| Sidewalk graph inset | 1.5 m from the block edge | Walkers clear the curb | — |
| Sedan, visual LOD0 | 4.906 L × 2.100 W × 1.445 H m | Family sedan 4.7–5.0 × 1.8–2.0 (2.1 with mirrors) × 1.4–1.5 m | `sedan is 4.9 m long`, `…2.1 m wide…`, `…1.44 m tall` |
| Sedan, visual LOD2 | 4.912 × 2.100 × 1.444 m | Same silhouette | — |
| Sedan, hero collision | 4.7 × 2.0 × 1.35 m box | Slightly inset from the visual | — |
| Traffic sedan root | 0.05 m above the road; wheels at 0.051 m | Tyre contact | — |

Lane paint scales with the carriageway: the marked edge sits 0.85 m inside the curb, and traffic
uses `clamp(width × 0.214, 2.5, 3.3)` from the centre line. On the 14 m core roads that resolves to
the legacy 3.0 m lane and 6.15 m marked edge, so the synthetic probe constants stay valid. Narrow
9.5 m side streets pull traffic in to 2.5 m, and 21.5 m arterials cap at 3.3 m. The core boulevard
is still a forgiving wide lane, not a 3.5 m urban lane; if traffic density grows, R3 can split it
into two marked lanes without moving the 14 m carriageway.

## 4. Texel density

Godot's triplanar UVs are generated from world position, so `uv1_scale = tile_scale` means the
1K scan repeats every `1 / tile_scale` metres:

`metres_per_repeat = 1 / tile_scale`  
`pixels_per_metre = texture_width × tile_scale`

| Surface | Source | Tile scale | Metres / repeat | px/m (1K) | Target | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| Asphalt | ambientCG Asphalt031 1K | 0.34 | 2.94 m | 348 | 256–512 hero ground | Pass |
| Sidewalk | ambientCG Concrete042A 1K | 0.22 | 4.55 m | 225 | 128–256 environment | Pass |
| Curb | Concrete042A | 0.352 | 2.84 m | 360 | 256–512 hero ground | Pass |
| Plaza | Concrete042A | 0.1584 | 6.31 m | 162 | 128–256 environment | Pass |
| Park path | Concrete042A | 0.198 | 5.05 m | 203 | 128–256 environment | Pass |
| Stone trim | Concrete042A | 0.308 | 3.25 m | 315 | 256–512 hero detail | Pass |
| Facade normal | Concrete042A | 0.22 | 4.55 m | 225 | 128–256 environment | Pass |
| Roof normal | Concrete042A | 0.308 | 3.25 m | 315 | 128–256 environment | Pass |
| Grass | ambientCG Grass004 1K | 0.15 | 6.67 m | 154 | 128–256 environment | Pass |
| Sand | ambientCG Ground054 1K | 0.16 | 6.25 m | 164 | 128–256 environment | Pass |

World tests pin the three shared scales: asphalt repeats every 2.9 m, concrete every 4.5 m, and
facade normal detail uses the same density as concrete. The car and walker use authored 2K/1K UV
textures rather than triplanar mapping, so their texel density is set by the source UVs and is not
part of the metre table.

## 5. What changed in R2-15

- Pedestrian collision enlarged from 1.2 m to 1.8 m; head band moved from 1.08 m to 1.45 m, and the
  collision node is named `Collision`.
- Firearm pedestrian headshot probe moved from 1.15 m to 1.55 m to match the visible head.
- `CityGenerator.CURB_HEIGHT = 0.16` and `CityCell.SIDEWALK_HEIGHT = 0.12` replace repeated
  literals and are asserted against `SidewalkGraph.SIDEWALK_Y`.
- Enterable building records now expose `door_width` and `door_height`, so the world suite checks
  every generated doorway rather than one sample.
- Added 23 scale/texel checks; the world suite grew from 167 to 190 checks.

## 6. Known deliberate deviations

- The curb top is 4 cm proud of the 0.12 m sidewalk slab. A flush top would z-fight the slab; the
  0.35 m step assist makes the lip walkable.
- The core 14 m boulevard uses one marked 6.15 m lane per direction instead of two 3.5 m lanes.
  It reads as a wide city avenue; narrower and wider roads scale the same single-lane rule, and
  splitting lanes is an R3 traffic-density decision, not an import error.
- The shop entrance is one 1.62 m pivoting glass leaf in a 1.8 m opening, not a pair of 0.9 m
  leaves. It is wider than a domestic door but common for a glazed retail frontage.
- The upper workroom is capped at 2.55 m because it is carved from the space above the 3.0–3.9 m
  storefront band.
