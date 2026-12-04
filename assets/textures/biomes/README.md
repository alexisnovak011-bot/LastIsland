# Terrain biome PBR textures

These files are optimized 1K/512-class WebP copies of Poly Haven CC0 materials, redistributed in the public GitHub repository `marginsystems/the-lost-storm` (see its `ASSETS.md` and `LICENSE`). Original material creators are credited in that repository. The source project identifies these surface materials as Poly Haven assets under CC0 1.0.

| Game biome | Material | Maps |
|---|---|---|
| Coast | Silt | Color, OpenGL normal, ORM |
| Forest | Forest Ground 04 | Color, OpenGL normal |
| Meadow | Meadow | Color, OpenGL normal, ORM |
| Highlands | Lichen Rock | Color, OpenGL normal, ORM |
| Swamp | Brown Mud 03 | Color, OpenGL normal, ORM |
| Industrial | Cobblestone Floor 08 | Color, OpenGL normal, ORM |

ORM channel convention: red = ambient occlusion, green = roughness, blue = metallic. Forest has no ORM map in the source pack, so the shader uses a matte non-metallic fallback for it.

Source: https://github.com/marginsystems/the-lost-storm
Source asset inventory and licence notes: https://github.com/marginsystems/the-lost-storm/blob/main/ASSETS.md
Original collection: https://polyhaven.com
Licence: CC0 1.0 (public domain dedication).


# Mobile terrain rendering notes

- One shared ShaderMaterial is created by the chunk streamer and reused by every active chunk.
- Six biome albedo maps and six normal maps are used (12 texture samplers total). ORM maps are intentionally not bound to avoid exceeding mobile sampler budgets; roughness is set per biome and AO/metallic use inexpensive constants.
- The terrain mesh does not cast shadows. This avoids an additional expensive shadow pass across streamed terrain.
- Default streaming radius is 2 chunks (up to 25 chunks); Low quality uses radius 1 (up to 9 chunks); High quality remains an explicit radius 3 option.
- Foliage instance counts are reduced, grass is restricted to forest/meadow/swamp, and foliage does not cast shadows.
- Biome selection and blended boundaries are preserved. Textures repeat in world-aligned UV space.

These are source-level performance measures. Actual frame time, shader compilation, and memory use must still be checked on the target Android device.
