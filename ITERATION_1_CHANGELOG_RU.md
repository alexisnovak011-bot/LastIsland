# Last Island — итерация 1

Добавлены архитектурные основы без переписывания текущего игрового прототипа.

## Новые файлы
- `autoload/event_bus.gd`
- `autoload/game_state.gd`
- `autoload/save_manager.gd`
- `autoload/command_router.gd`
- `scripts/commands/game_command.gd`
- `resources/items/item_definition.gd`
- `resources/recipes/recipe_definition.gd`

## Изменённые файлы
- `project.godot` — четыре autoload.
- `scripts/main.gd` — регистрация сессии/игрового времени и два события.
- `README.md`
- `DEVELOPMENT_STATUS_RU.md`

## Важно
Старое сохранение `user://survival_save.json` оставлено без изменений. Новая система слотов пока отдельная и не мигрирует старые данные.

## Проверка
Откройте проект именно в Godot 4.7, дождитесь импорта ресурсов и запустите `scenes/Main.tscn`. Проверить Output на ошибки автозагрузок и GDScript. После этого проверить сбор ресурсов, строительство, старое сохранение и загрузку.
