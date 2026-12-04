# Model integration report

## Inventory

| Group | Count | Integration |
|---|---:|---|
| vinish.dev zombies | 12 | Runtime selection, animation mapping, damage/death, wave cycling |
| Quaternius survivor | 1 | Player visual, skeleton animations and movement state mapping |
| Buildings | 2 | Spawned in the world with approximate static box colliders |
| Vehicles | 2 | Spawned as abandoned set dressing with approximate static box colliders |
| Nature | 5 | Three tree types, rock and bush models spawned around the map |
| Survival props | 4 | Barrels, box, campfire and chest placed in the world |
| Weapons | 2 | Assault rifle used by first-person rig and hitscan test; pistol included as a ready asset |
| **Total** | **28 GLB files** | |

## Zombie animation clips

- 11 humanoid models: `Idle`, `Walk`, `Run`, `Attack`, `Bite`, `Hit`, `Death`, `Scream`.
- Crawler: `Idle`, `Crawl`, `Attack`, `Bite`, `Hit`, `Death`.
- The GLB animation names are preserved. The runtime uses `Idle`, `Walk`, `Run`, `Crawl`, `Scream`, `Attack`/`Bite`, `Hit` and `Death` as appropriate.
- Locomotion animations are set to loop. Scream, Attack/Bite, Hit and Death are one-shot clips.
- A monotonically increasing spawn serial cycles through all 12 models. Only five zombies are active at a time; successive waves cycle the remaining models.

## Survivor animation clips

The survivor GLB contains:
`Death`, `Duck`, `HitReact`, `Idle`, `Idle_Shoot`, `Jump`, `Jump_Idle`, `Jump_Land`, `No`, `Punch`, `Run`, `Run_Gun`, `Run_Shoot`, `Walk`, `Walk_Shoot`, `Wave`, `Yes`.

Runtime mapping:
- Idle -> `Idle`
- Walk -> `Walk` (fallback to `Run` if missing)
- Sprint -> `Run_Gun` (fallback to `Run`)
- Jump -> `Jump`, then `Jump_Idle`, then `Jump_Land`
- Crouch -> `Duck`
- Damage -> `HitReact`
- Death -> `Death`
- Melee -> `Punch`
- Rifle action -> `Idle_Shoot`, `Walk_Shoot` or `Run_Shoot`

The imported survivor is intentionally marked as a **stylized test character**. It is not a realistic AAA human model. It was chosen because the provided CC0 library did not contain a realistic, fully animated survivor with the full requested clip set. The model file was copied from Quaternius' Toon Shooter Character asset and unused alternate weapon meshes were removed from the project copy; the AK mesh remains attached to the right hand.

## Environment placement

- Suburban house and industrial building added away from the player start.
- SUV and ambulance added as static abandoned vehicles.
- Tree variants, rocks, bushes, barrels, a supply box, chest and campfire added as world dressing.
- Building and vehicle collision is represented by simple approximate boxes; the source GLBs are visual assets, not complete interactive prefabs.

## Android-conscious choices

- Five active zombie models maximum at a time rather than loading all 12 simultaneously.
- Zombie mesh visibility range: 55 m.
- World asset mesh visibility range: 90 m.
- Added props are low-poly CC0 models; the 16 added models total approximately 20,000 player triangles plus about 10,000 world-asset triangles (not including zombie models).
- The original Compatibility renderer and existing weather/audio setup are preserved.

## Validation performed

- 28 GLB files: valid `glTF` magic, GLB version 2, declared total length matches file length, JSON chunk parses.
- Zombie and survivor animation names read from embedded glTF JSON.
- All literal `res://` references found in scripts, scenes and project config resolve to a file in the project.
- ZIP output archive is reopened and tested with CRC after packaging.

## Not verified

No Godot executable is available in the build environment. Consequently, this report does not claim successful Godot import, GDScript compilation, scene launch, animation playback, collider behavior, Android export or on-device FPS/memory results. The model facing, scale, camera framing, imported AnimationPlayer node names and rifle alignment need visual confirmation in Godot 4.x.
