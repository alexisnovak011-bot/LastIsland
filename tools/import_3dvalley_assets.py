#!/usr/bin/env python3
"""Download selected free CC0 GLB assets from 3D Valley into LastIsland.

Uses the existing local curl config at ~/.config/lastisland/3dvalley.curl.
The key is never printed, copied into the repository, or passed as a literal.
Only library search/download endpoints are used; no paid generation jobs are started.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUTH = Path(os.environ.get(
    "THREEDVALLEY_CURL_CONFIG",
    str(Path.home() / ".config/lastisland/3dvalley.curl"),
))
API = "https://3dvalley.com/api/v1/assets"
DEST = ROOT / "assets" / "models" / "3dvalley"
MAX_TRIS = 50000

# Animal searches require rigged models. Animated clips are preferred; if none
# exist, a rigged rest-pose model is still useful for a later walk/run pass.
PLAN = [
    # Wildlife — only rigged, animated candidates are accepted where available.
    ("wildlife_deer", "realistic deer", True),
    ("wildlife_boar", "realistic wild boar", True),
    ("wildlife_fox", "realistic red fox", True),
    ("wildlife_wolf", "realistic grey wolf", True),
    # Player and weapons.
    ("player_survivor", "realistic modern survivor soldier character", True),
    ("zombie_standard", "realistic infected zombie human character", True),
    ("zombie_brute", "realistic bloated mutated zombie character", True),
    ("zombie_crawler", "realistic crawling zombie character", True),
    ("zombie_runner", "realistic fast infected zombie character", True),
    ("weapon_rifle", "realistic modern assault rifle game ready", False),
    ("weapon_pistol", "realistic modern handgun game ready", False),
    ("weapon_shotgun", "realistic pump action shotgun game ready", False),
    # World architecture, transport and props.
    ("world_house", "realistic abandoned rural house exterior", False),
    ("world_factory", "realistic abandoned industrial factory building", False),
    ("world_suv", "realistic off road SUV vehicle", False),
    ("world_ambulance", "realistic abandoned ambulance vehicle", False),
    ("world_barrel", "realistic rusty metal barrel", False),
    ("world_crate", "realistic military supply crate", False),
    ("world_chest", "realistic wooden storage chest", False),
    ("world_campfire", "realistic stone campfire fire pit", False),
    # Vegetation and rocks.
    ("tree_oak", "realistic mature oak tree", False),
    ("tree_pine", "realistic mature pine tree", False),
    ("grass", "realistic forest grass clump", False),
    ("fern", "realistic forest fern plant", False),
    ("shrub", "realistic forest shrub bush", False),
    ("mossy_rock", "realistic moss covered boulder rock", False),
]


def curl(args: list[str], authenticated: bool = False) -> bytes:
    command = ["curl"]
    if authenticated:
        command += ["--config", str(AUTH)]
    command += ["--fail", "--silent", "--show-error"]
    command += args
    result = subprocess.run(command, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return result.stdout


def search_assets(query: str, animal: bool) -> list[dict]:
    params = {
        "q": query,
        "type": "model",
        "style": "realistic",
        "format": "glb",
        "max_tris": str(MAX_TRIS),
        "limit": "8",
        "sort": "relevance",
    }
    if animal:
        params["rigged"] = "true"
        params["animated"] = "true"
    url = API + "?" + urllib.parse.urlencode(params)
    payload = json.loads(curl([url], authenticated=True).decode("utf-8"))
    results = payload.get("results", [])

    if animal and not results:
        params.pop("animated", None)
        url = API + "?" + urllib.parse.urlencode(params)
        payload = json.loads(curl([url], authenticated=True).decode("utf-8"))
        results = payload.get("results", [])

    eligible = []
    for item in results:
        if item.get("license") != "CC0-1.0":
            continue
        if item.get("type") != "model" or not item.get("download"):
            continue
        if item.get("match") not in ("strong", "good"):
            continue
        eligible.append(item)
    eligible.sort(key=lambda item: float(item.get("similarity") or 0.0), reverse=True)
    return eligible


def main() -> int:
    if not AUTH.is_file():
        print(f"Не найден файл авторизации: {AUTH}", file=sys.stderr)
        print("Не вставляй ключ в команду и не добавляй его в GitHub.", file=sys.stderr)
        return 2

    DEST.mkdir(parents=True, exist_ok=True)
    manifest = {
        "provider": "3D Valley",
        "license_policy": "CC0-1.0 only",
        "assets": [],
    }
    downloaded = 0
    skipped = 0

    for filename, query, animal in PLAN:
        try:
            candidates = search_assets(query, animal)
        except (subprocess.CalledProcessError, ValueError) as error:
            print(f"Поиск «{query}» не выполнен: {error}")
            skipped += 1
            continue

        if not candidates:
            print(f"Нет подходящей CC0-модели: {query}")
            skipped += 1
            continue

        asset = candidates[0]
        destination = DEST / f"{filename}.glb"
        if not destination.exists() or destination.stat().st_size <= 1024:
            try:
                curl([
                    "--location", "--retry", "2",
                    "--output", str(destination), asset["download"],
                ])
            except subprocess.CalledProcessError as error:
                print(f"Не удалось скачать {asset.get('name', query)}: {error}")
                destination.unlink(missing_ok=True)
                skipped += 1
                continue

            with destination.open("rb") as file:
                if file.read(4) != b"glTF":
                    destination.unlink(missing_ok=True)
                    print(f"Файл {asset.get('name', query)} не прошёл проверку GLB")
                    skipped += 1
                    continue
            downloaded += 1
            print(f"Скачано: {asset.get('name', query)} → {destination.name}")
        else:
            print(f"Уже есть: {destination.name}")

        manifest["assets"].append({
            "file": destination.name,
            "id": asset.get("id"),
            "name": asset.get("name"),
            "license": asset.get("license"),
            "size_m": asset.get("size_m"),
            "tris": asset.get("tris"),
            "match": asset.get("match"),
            "similarity": asset.get("similarity"),
            "source": asset.get("source"),
        })

    manifest_path = DEST / "ASSET_MANIFEST.json"
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"\nНовых файлов: {downloaded}; пропущено поисков/загрузок: {skipped}.")
    print(f"Папка: {DEST}")
    print(f"Манифест: {manifest_path}")
    print("После визуальной проверки добавь модели в Git:")
    print("git add assets/models/3dvalley && git commit -m 'Add selected CC0 3D Valley assets'")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
