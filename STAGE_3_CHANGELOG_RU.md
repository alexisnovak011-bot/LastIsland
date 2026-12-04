# Last Island of Survival — Stage 3

## Исправлено
В `scripts/main.gd` добавлена явная типизация переменных, на которых Godot 4.7 выдавал `Cannot infer the type`:
- `x`, `z`, `animal_x`, `animal_z`, `spawn_x`, `spawn_z`: `float`
- `landmark_name`: `String`
- `forward`, `position`: `Vector3`

Изменены только аннотации типов. Расчёты координат, формулы генерации POI, животных и волн зомби, а также установка костра оставлены без изменений.

## Сохранено
- Исправления EventBus из Stage 2.
- Остальные скрипты, сцены, ресурсы и настройки проекта.
- Godot project target: 4.7 / Mobile.

## Проверки
- Исходный Stage 2 ZIP прочитан без ошибок CRC.
- Все 9 замен найдены ровно по одному разу и применены.
- Итоговый ZIP проверен `zipfile.testzip()`.
- Godot Editor / headless import фактически не запускался в этой среде. Поэтому сборка не объявляется проверенной в Godot; требуется открыть проект в Godot 4.7 и выполнить повторную проверку.

## Дальнейшая работа с Unity AssetBundle
Для UnityFS/Unity AssetBundle предлагается двухступенчатый процесс:
1. AssetRipper — основной пакетный экспорт Unity-ресурсов в проект Unity; поддерживает Unity 3.5–6000.4.X, качество поддержки зависит от версии. Для исходных архивов ранее определялась Unity 2021.3.23f1c1.
2. UnityPy — скриптовое извлечение и анализ Texture2D, Mesh и других объектов; установка в отдельное Python-окружение через `python -m pip install UnityPy`. Версию пакета следует закрепить после успешного теста.

Пробный этап: взять 1–3 `.ab` из копии архива, экспортировать Texture2D и Mesh, сверить имена/ID и ссылки Material→Texture, затем проверить FBX/OBJ/текстуры в Blender или другом просмотрщике и импортировать небольшой тест в Godot. Только после успешного пилота запускать пакетную обработку всех архивов. Не переименовывать `.ab` в `.glb`.

Официальные источники:
- AssetRipper: https://github.com/AssetRipper/AssetRipper
- AssetRipper releases: https://github.com/AssetRipper/AssetRipper/releases
- UnityPy: https://pypi.org/project/UnityPy/
