# Дополнительные модели и лицензии

## Персонаж игрока

`assets/models/player/survivor_soldier.glb` — Quaternius, модель из набора Toon Shooter Character / Shooter Asset Library.
Лицензия: CC0 1.0 Universal (public domain dedication). Источник лицензии и атрибуции: `THIRD_PARTY_LICENSES/SHOOTER_ASSET_LIBRARY_LICENSE.txt` и `THIRD_PARTY_LICENSES/SHOOTER_ASSET_ATTRIBUTION.md`.

Это стилизованный low-poly персонаж, а не реалистичная AAA-модель. Он выбран как функциональный тестовый персонаж, потому что GLB содержит готовый скелет и анимации: Death, Duck, HitReact, Idle, Idle_Shoot, Jump, Jump_Idle, Jump_Land, Punch, Run, Run_Gun, Run_Shoot, Walk, Walk_Shoot, а также вспомогательные No, Wave и Yes. В копии оставлена одна модель оружия (AK) в руке; остальные альтернативные меши оружия отключены, чтобы они не накладывались друг на друга.

## Окружение, транспорт, объекты и оружие

Следующие модели взяты из Shooter Asset Library, исходные авторы паков — Kenney и Quaternius. Согласно лицензии библиотеки, все `.glb`-модели распространяются по CC0 1.0 Universal и могут использоваться коммерчески без обязательной атрибуции:

- `assets/models/world/house_suburban.glb` — Kenney, suburban building type A
- `assets/models/world/factory_building.glb` — Kenney, industrial building A
- `assets/models/world/car_suv.glb` — Kenney, SUV
- `assets/models/world/car_ambulance.glb` — Kenney, ambulance
- `assets/models/world/tree_default.glb`, `tree_oak.glb`, `tree_pine.glb` — Kenney, nature trees
- `assets/models/world/rock_large.glb`, `bush.glb` — Kenney, nature props
- `assets/models/world/barrel.glb`, `supply_box.glb`, `campfire_pit.glb`, `chest.glb` — Kenney, survival props
- `assets/models/weapons/pistol.glb`, `assault_rifle.glb` — Quaternius, Guns 50 pack

Файлы исходной лицензии и списка авторов сохранены в `THIRD_PARTY_LICENSES/`.

## Модели зомби

12 GLB-моделей vinish.dev сохранены без изменений в `assets/models/zombies/`, лицензия CC BY 4.0. См. `assets/models/zombies/LICENSE.txt` и `assets/models/zombies/CREDITS.txt`.

## Ограничения лицензирования

CC0 распространяется только на перечисленные GLB-модели из библиотеки. Код, сайт и документация исходного Shooter Asset Library не копируются. Существующие аудио и текстуры исходного проекта остались без изменения; их отдельная лицензия в исходном архиве не была приложена.


## Дополнительные модели 3D Valley

Модели, загружаемые инструментом `tools/import_3dvalley_assets.py`, принимаются только при лицензии `CC0-1.0`. Список фактически загруженных файлов, названия исходных моделей, размеры, число треугольников и сведения об источнике записываются в `assets/models/3dvalley/ASSET_MANIFEST.json`. Модели без подходящего названия/типа или с другой лицензией не добавляются в манифест. До визуальной проверки эти модели считаются кандидатами и не должны автоматически заменять игровые объекты.
