# Zombie model integration audit

## Files and import metadata

All 12 expected GLB files were found in the two uploaded vinish.dev archives.
Each file has a valid GLB 2.0 header and a parseable JSON chunk. Animation names
below were read directly from each GLB's embedded glTF JSON; they are not inferred.

| Model | Approx. triangles | Embedded animation clips | File size |
|---|---:|---|---:|
| `zombie-bloated.glb` | 78,382 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.28 MB |
| `zombie-brute.glb` | 64,708 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.02 MB |
| `zombie-crawler.glb` | 79,146 | Idle, Crawl, Attack, Bite, Hit, Death | 3.29 MB |
| `zombie-nurse.glb` | 88,697 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.70 MB |
| `zombie-office-worker.glb` | 86,271 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.53 MB |
| `zombie-prisoner.glb` | 74,313 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.09 MB |
| `zombie-rotten.glb` | 59,721 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 2.61 MB |
| `zombie-runner.glb` | 85,780 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.58 MB |
| `zombie-soldier.glb` | 81,662 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.40 MB |
| `zombie-walker.glb` | 83,292 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.62 MB |
| `zombie-woman.glb` | 80,407 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.51 MB |
| `zombie-worker.glb` | 91,042 | Idle, Walk, Run, Attack, Bite, Hit, Death, Scream | 3.88 MB |

**Pack totals:** 12 models, approximately 953,421 triangles,
40.5 MB of GLB data (before Godot import/cache).

## Runtime integration

- `scripts/zombie.gd` loads GLB scenes from `res://assets/models/zombies/`.
- A persistent `zombie_spawn_serial` selects the next model; the cursor is not derived from the living-zombie array size, so removing dead zombies cannot cause repeated model selection.
- Five zombies are active at once. When a wave is cleared, another five spawn after 10 seconds. This cycles through all 12 variants across the first three waves while bounding active model count for Android.
- The pack models face +Z; runtime visuals are rotated 180 degrees around Y to match the existing `CharacterBody3D.look_at()` facing convention. This orientation still requires visual confirmation in Godot.
- `Idle`, `Walk`, `Run`, `Attack`, `Bite`, `Hit`, and `Death` are used where present. The crawler uses its supplied `Crawl` clip for locomotion and `Bite` for close attacks.
- Locomotion clips are configured to loop; Attack/Bite, Hit and Death are configured as one-shot animations. Death cleanup waits for the clip to finish, with a timer fallback.
- Crawler and brute collision capsules are adjusted to better match their documented silhouettes.
- Existing AI archetypes (runner, brute, toxic, ravager), toxic projectile logic, damage, cooldowns, groan audio, and procedural visual fallback are retained.
- Zombie mesh visibility range is limited to 55 m as a first mobile culling measure.

## Verification limits

The archive-level validation above is complete. Godot 4 is not installed in the
execution environment, so an actual editor import, scene launch, GDScript parser
run, animation playback observation, Android export, and on-device performance
test could not be performed here. The GLB animation lists were inspected from
the source files, but the imported Godot `AnimationPlayer` tracks and visual
orientation still require runtime confirmation.

The pack contains approximately 953k triangles across all 12 models. Only spawned
instances are loaded by the current runtime path, but the active zombie count and
mobile GPU cost still need profiling on target Android devices.
