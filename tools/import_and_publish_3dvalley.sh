#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

EXPECTED_BRANCH="feat/realism-world-overhaul"
CURRENT_BRANCH="$(git branch --show-current)"
if [ "$CURRENT_BRANCH" != "$EXPECTED_BRANCH" ]; then
  echo "ОШИБКА: открой ветку $EXPECTED_BRANCH (сейчас: $CURRENT_BRANCH)."
  exit 2
fi

echo "===== ОБНОВЛЕНИЕ ВЕТКИ ====="
git pull --ff-only origin "$EXPECTED_BRANCH"

echo
echo "===== ПОИСК И ЗАГРУЗКА CC0-МОДЕЛЕЙ ====="
python3 tools/import_3dvalley_assets.py

echo
echo "===== ПРОВЕРКА И ПОДГОТОВКА ТОЛЬКО МОДЕЛЕЙ ИЗ МАНИФЕСТА ====="
python3 - <<'PY'
import json
import subprocess
from pathlib import Path

root = Path.cwd()
manifest = root / "assets/models/3dvalley/ASSET_MANIFEST.json"
data = json.loads(manifest.read_text(encoding="utf-8"))
assets = data.get("assets", [])
if not assets:
    raise SystemExit("Нет ни одной модели CC0 в манифесте. Публикация отменена.")

paths = [manifest]
for item in assets:
    if item.get("license") != "CC0-1.0":
        raise SystemExit("Отказ: в манифесте обнаружена модель не CC0-1.0.")
    name = item.get("file", "")
    if not name or Path(name).name != name or not name.lower().endswith(".glb"):
        raise SystemExit(f"Отказ: некорректное имя файла: {name!r}")
    path = root / "assets/models/3dvalley" / name
    if not path.is_file() or path.stat().st_size <= 1024:
        raise SystemExit(f"Отказ: отсутствует или слишком мал файл {name}")
    with path.open("rb") as stream:
        if stream.read(4) != b"glTF":
            raise SystemExit(f"Отказ: {name} не является GLB")
    paths.append(path)

subprocess.run(["git", "add", "--", *[str(p.relative_to(root)) for p in paths]], check=True)
print(f"Проверено моделей: {len(assets)}")
PY

if git diff --cached --quiet; then
  echo "Новых изменений для публикации нет."
  exit 0
fi

echo
echo "===== СОЗДАНИЕ КОММИТА ====="
git commit -m "Add selected CC0 3D Valley models"

echo
echo "===== ОТПРАВКА В GITHUB ====="
git push origin "HEAD:$EXPECTED_BRANCH"

echo
echo "Готово. Модели опубликованы в $EXPECTED_BRANCH."
