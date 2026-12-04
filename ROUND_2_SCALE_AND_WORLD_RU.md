# Round 2 — real-world scale and world corrections

Branch: `fix/biome-terrain-render`

## Scale convention

The project uses **1 Godot unit = 1 metre**. Imported models are measured after instantiation and fitted to target dimensions instead of relying on unrelated per-call multipliers.

| Asset | Target dimensions |
|---|---:|
| Survivor | 1.80 m tall |
| Standard zombie | 1.80 m tall |
| Brute zombie | 2.05 m tall |
| Crawler | 0.68 m tall |
| Deer | 1.45 m tall |
| Boar | 0.95 m tall |
| Dog | 0.48 m tall |
| Duck | 0.38 m tall |
| Bat | 0.30 m tall |
| Suburban house | 8.0 × 4.8 × 7.0 m |
| Factory building | 12.0 × 7.0 × 10.0 m |
| SUV | 1.95 × 1.8 × 4.5 m |
| Ambulance | 2.05 × 2.6 × 5.5 m |
| Oak tree | 4.5 × 8.0 × 4.5 m |
| Pine tree | 3.8 × 10.0 × 3.8 m |
| Rifle | 0.90 m maximum length |
| Pistol | 0.24 m maximum length |

These are gameplay reference dimensions, not a claim that every source mesh has been manually sculpted to exact engineering measurements.

## Changes in this pass

- Added shared runtime model-bound measurement and scale fitting.
- Removed arbitrary root multipliers from world asset spawning; houses, factory, cars, trees, props and containers now receive explicit target dimensions.
- Normalized survivor, zombie and wildlife model heights and aligned their collision capsules to those heights.
- Restored the Corgi, Duck and Bat GLB files from the repository's existing CC0 base64 assets so the paths used by the wildlife loader resolve.
- Moved animal spawn points down to the terrain surface.
- Rebuilt deer and boar fallback silhouettes as horizontal quadrupeds with legs and heads.
- Added an animated field vest, utility pouches and glove meshes to the survivor's torso and forearm bones.
- Normalized first-person rifle and pistol lengths; the procedural shotgun no longer receives an extra arbitrary 0.75 multiplier.
- Changed chunk streaming so replacement terrain and colliders are created before old chunks are retired, preventing temporary gaps during fast biome transitions.
- Replaced the single ball-like forest canopy with three overlapping foliage tiers.

## Validation status

- GitHub branch contents and asset paths were checked after the commits.
- No Godot editor/runtime or Android device build was available in this environment. GDScript parsing, imported-scene bounds, attachment alignment, collision fit and FPS still require an in-game test.
- The player vest/gloves and weapon grip offsets are first-pass placements and may need visual adjustment after testing.
- Performance settings were intentionally left unchanged because the first-round Android test reported stable high FPS.

## Round 2 test checklist

1. Sprint repeatedly across several biome boundaries; confirm there are no invisible snags or holes.
2. Compare the survivor against doors, houses and cars; check the vest and gloves from third-person view.
3. Check all zombie types, especially brute and crawler, against the survivor.
4. Compare deer, boar, dog, duck and bat sizes; confirm feet touch the ground.
5. Check house, factory, SUV, ambulance, oak and pine proportions.
6. Inspect rifle, pistol and shotgun in first-person view.
7. Recheck FPS while moving through dense forest; report any new frame drops.
