# Last Island of Survival — Godot 4 Android project

This is an incremental update of the supplied project. The existing survival systems, scenes, camera, mobile HUD, crafting, building, weather, audio and procedural fallbacks are retained.

## Integrated models

- 12 animated vinish.dev zombie GLBs in `assets/models/zombies/` (CC BY 4.0).
- One rigged Quaternius survivor test character in `assets/models/player/` (CC0 1.0).
- Two building models, two vehicles, three tree variants, rocks, bushes and survival props in `assets/models/world/` (CC0 1.0).
- Pistol and assault-rifle GLBs in `assets/models/weapons/` (CC0 1.0).
- 28 GLB files in total.

## Gameplay changes

- Zombie model variants are selected by a persistent spawn serial, not the current living-zombie count.
- Five zombies are active at once; after a wave is cleared, another wave appears after 10 seconds. This cycles through all 12 zombie variants while keeping active model count bounded for Android.
- Zombie locomotion clips loop; Attack/Bite, Hit and Death are played as one-shot clips. Death is allowed to finish before cleanup.
- The player uses the rigged survivor model when it imports correctly and retains the original procedural fallback.
- Player animation mapping: Idle, Walk, Run, Run_Gun (sprint), Jump, Jump_Idle, Jump_Land, Duck (crouch), HitReact, Death, Punch and Idle/Walk/Run_Shoot.
- A simple hitscan rifle action is available: 60 rounds, 30 damage per hit, 0.22-second fire interval. Mobile HUD has an ОГОНЬ button; desktop uses F. Melee remains on the existing УДАР action.
- C toggles keyboard crouch; the mobile ПРИСЕСТЬ button toggles crouch.
- Selected zombie and environment meshes use visibility-range culling (not a true multi-mesh LOD system).

## Controls

- Move: WASD / on-screen joystick
- Look: mouse right-drag / right side touch-drag
- Jump: Space / ПРЫЖОК
- Sprint: Shift / БЕГ
- Crouch: C / ПРИСЕСТЬ
- Melee: left mouse / УДАР
- Rifle: F / ОГОНЬ
- Camera: V / ВИД
- Interact: E / СОБРАТЬ

## Open in Godot

Open this folder in Godot 4.x using `project.godot`. Godot should import GLB resources on first editor open. The project keeps the Compatibility renderer.

## Test status and limitations

- All 28 GLB files were checked for GLB 2.0 headers, chunk lengths and parseable glTF JSON.
- The 12 zombie animation clip names and survivor animation clip names were read from the embedded GLB JSON.
- Literal `res://` references found in scripts/scenes/config were checked against files in the package.
- The uploaded Shooter Asset Library archive was missing its central directory and was truncated during a preview image. The selected complete GLB local records were recovered and validated; the incomplete final file was not included.
- Godot 4 is not installed in the build environment. Editor import, GDScript parser execution, actual scene playback, animation retarget/pose inspection, Android export and device performance therefore remain unverified. Do not treat this ZIP as a verified APK-ready build.
- The survivor model is a stylized low-poly CC0 test character, not the final realistic survivor requested. Its embedded clips cover the main actions, but visual scale/orientation and all animation transitions must be checked in Godot.
- The rifle is a basic hitscan test action; there is no reload system, projectile ballistics, recoil, muzzle flash or dedicated licensed gunshot audio yet.
- Building/vehicle collisions are approximate box colliders. Interior navigation, doors and vehicle driving are not implemented.
- No true LOD mesh variants have been generated. Visibility-range culling is a first mobile optimization step only.

See `MODEL_INTEGRATION_REPORT.md`, `ZOMBIE_MODEL_AUDIT.md` and `ASSET_CREDITS.md`.


## Repair notes (2026-12-04)

- Fixed the `_sphere()` call in `scripts/main.gd`: the crate nail material is now supplied as a `Color` and the decorative spheres do not create physics bodies.
- Added recursive GeometryInstance3D visibility-range setup helpers used by environment assets and zombie models.
- The supplied archive referenced `assets/models/world/Textures/colormap.png` from eight world GLBs but did not contain that texture. Added a neutral 4×4 fallback texture so imports no longer fail on a missing file. This is not the original texture atlas; affected world assets may appear less detailed until the original `colormap.png` is supplied.
- Godot is not installed in this execution environment, so engine import, runtime and Android export are not yet verified.


## Control settings iteration (2026-12-04)

- Added an in-game control settings panel with independent camera and aim sensitivity, optional inverted vertical look, and local persistence in `user://control_settings.cfg`.
- Aiming zoom now works in both camera modes; the camera toggle button reports the active first-/third-person mode.
- Virtual joystick input now uses a dead zone and normalized response curve; touch gestures that start inside open panels are excluded from camera-look capture.
- See `CHANGELOG_CONTROL_SETTINGS.md` for the scope and limitations of this iteration.
- The selected online direction is documented in `MULTIPLAYER_ROADMAP.md`. No online multiplayer is implemented yet; dedicated-server authority and replication remain future milestones.

## Full development update

The project now includes a first-pass implementation across eight requested areas. Read `DEVELOPMENT_STATUS_RU.md` for the precise feature list and known limitations, and `MULTIPLAYER_SETUP_RU.md` for the experimental ENet LAN test instructions.

### New controls
- **R**: reload
- **Q**: switch weapon
- **V**: switch first-/third-person camera
- Mobile HUD: ОГОНЬ, ПРИЦЕЛ, ПЕРЕЗАРЯДКА, ОРУЖИЕ, ВЗЯТЬ, ПРЫЖОК, ПРИСЕСТЬ, БЕГ, РЮКЗАК, ОНЛАЙН

### Important prototype limits
The online implementation currently replicates remote player position and yaw only. It does not yet synchronize zombies, combat, inventory, loot, construction or world state. The map, inventory and construction systems remain compact prototype implementations. Godot runtime and Android device testing are still required before treating this build as verified.

## Graphics pass (2026-12-04)

See `GRAPHICS_UPGRADE_RU.md` for the graphics changes and known limitations. The pass adds a lightly rolling PBR terrain, animated water, MultiMesh grass, denser vegetation, and updated sky/lighting/color grading while retaining the Compatibility renderer. Note that the original world `colormap.png` atlas is still missing and remains a tiny fallback; affected imported GLBs will not reach their intended appearance until the original atlas or correctly textured replacements are supplied. Godot runtime and Android performance are not verified in this environment.


## Iteration 1 — Core architecture foundation (2026-12-04)

- Added `EventBus`, `GameState`, `SaveManager`, and `CommandRouter` autoloads.
- Added a command Resource base class and data-only `ItemDefinition` / `RecipeDefinition` Resources.
- Added a backward-compatible bridge from `main.gd` to `GameState`; resource harvesting and building placement now publish decoupled events.
- The legacy `user://survival_save.json` format and existing save/load functions are intentionally unchanged. `SaveManager` introduces a separate versioned slot format under `user://saves/`; gameplay migration will happen in a later iteration.
- Existing Compatibility renderer, Mobile renderer setting, input actions, scene paths, models, audio, and gameplay scripts are preserved.
- No MultiplayerAPI logic was added. `CommandRouter` is the future command/RPC boundary only.
- Validation performed for this package: archive extraction, required-path checks, GDScript source sanity checks, project autoload path checks, and preservation checks. Godot 4.7 editor/runtime and Android export are not available in this environment, so engine parsing and device execution remain to be verified.

## Расширенный соло-срез: полный цикл из 10 этапов

Проект дополнен процедурным островом с чанками, биомами и POI, четырьмя сезонами, температурой и намоканием, инвентарём с массой, очередью крафта, животными, прогрессией, расширенными сохранениями и адаптивной мобильной дальностью чанков. Подробная матрица возможностей и честные ограничения приведены в `FULL_CHECKLIST_COMPLETION_RU.md`.

Проект ориентирован прежде всего на Android и Godot 4.7. Terrain3D не обязателен: ландшафт генерируется собственным потоковым решением. Существующий прототип и старый формат сохранения сохранены.

Проверка движком и Android-устройством не выполнена в среде подготовки: здесь отсутствует Godot executable и Android export toolchain. Перед использованием откройте проект в Godot 4.7 и проверьте Output; это обязательный следующий этап, а не уже пройденный тест.


## Terrain biome textures (2026-12-04)

- Added six seamless CC0 Poly Haven ground materials for coast, forest, meadow, highlands, swamp and industrial biomes.
- Added color and OpenGL normal maps; ORM maps supply ambient occlusion, roughness and metallic data where available.
- The mobile terrain shader blends neighboring biome materials and reads the normal/ORM channels. See `assets/textures/biomes/README.md` for the map list and credits.
- Texture integration is source-reviewed only; Godot shader compilation, import and Android performance still need on-device verification.
