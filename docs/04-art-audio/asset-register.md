# Asset Register

**Status:** Active
**Last updated:** 2026-11-14

Every asset added to the project is recorded here. No entry, no merge.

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
| Vehicle engine loop | Core sandbox | Audio | Not started |
| Footstep set | Core sandbox | Audio | Not started |
| Radio tracks (4 stations) | Content build | Audio/Music | Not started |
| Character base mesh | Content build | Art | Not started |
