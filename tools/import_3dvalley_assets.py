#!/usr/bin/env python3
"""Download selected free CC0 GLB assets from 3D Valley into LastIsland.

Uses the existing local curl config at ~/.config/lastisland/3dvalley.curl.
The key is never printed, copied into the repository, or passed as a literal.
Only library search/download endpoints are used; no paid generation jobs are started.
"""
from __future__ import annotations

import json
import os
import re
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
    ("tree_oak", "oak tree", False),
    ("tree_pine", "pine tree", False),
    ("tree_birch", "birch tree", False),
    ("tree_dead", "dead tree", False),
    ("tree_stump", "tree stump", False),
    ("grass", "forest grass clump", False),
    ("grass_tall", "tall grass", False),
    ("fern", "forest fern plant", False),
    ("shrub", "forest shrub bush", False),
    ("flower_patch", "wildflower plant cluster", False),
    ("mossy_rock", "moss covered boulder rock", False),
    ("rock_large", "large natural boulder rock", False),
    ("world_log", "fallen tree log", False),
]


def curl(args: list[str], authenticated: bool = False) -> bytes:
    command = ["curl"]
    if authenticated:
        command += ["--config", str(AUTH)]
    command += ["--fail", "--silent", "--show-error"]
    command += args
    result = subprocess.run(command, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return result.stdout


def search_assets(query: str, animal: bool, filename: str) -> list[dict]:
    # Prefer realistic, rigged and animated assets, but do not return empty
    # results merely because a suitable CC0 animal has no animation rig.
    query_aliases = {
        "wildlife_deer": ["deer", "stag", "doe"],
        "wildlife_boar": ["wild boar", "boar"],
        "wildlife_fox": ["red fox", "fox"],
        "wildlife_wolf": ["grey wolf", "gray wolf", "wolf"],
    }.get(filename, [query])

    variants: list[dict] = []
    if animal:
        variants.extend([
            {"style": "realistic", "rigged": "true", "animated": "true"},
            {"style": "realistic", "rigged": "true"},
            {"style": "realistic"},
            {"rigged": "true", "animated": "true"},
            {"rigged": "true"},
            {},
        ])
    else:
        variants.extend([{"style": "realistic"}, {}])

    seen_ids: set[str] = set()
    for search_term in query_aliases:
        for filters in variants:
            params = {
                "q": search_term,
                "type": "model",
                "format": "glb",
                "max_tris": str(MAX_TRIS),
                "limit": "16",
                "sort": "relevance",
                **filters,
            }
            url = API + "?" + urllib.parse.urlencode(params)
            try:
                payload = json.loads(curl([url], authenticated=True).decode("utf-8"))
            except (subprocess.CalledProcessError, ValueError):
                continue
            eligible = []
            for item in payload.get("results", []):
                asset_id = str(item.get("id") or item.get("download") or "")
                if asset_id in seen_ids:
                    continue
                seen_ids.add(asset_id)
                if item.get("license") != "CC0-1.0":
                    continue
                if item.get("type") != "model" or not item.get("download"):
                    continue
                if item.get("match") not in ("strong", "good"):
                    continue
                if not matches_role(filename, item):
                    continue
                eligible.append(item)
            if eligible:
                eligible.sort(key=lambda item: float(item.get("similarity") or 0.0), reverse=True)
                return eligible
    return []


# A broad text-search hit is not proof that a model matches its intended role.
# At least one role-specific term must occur in the model's searchable metadata.
ROLE_TERMS = {
    "wildlife_deer": (("deer", "stag", "doe"),),
    "wildlife_boar": (("boar",),),
    "wildlife_fox": (("fox",),),
    "wildlife_wolf": (("wolf",),),
    "player_survivor": (("survivor", "soldier"), ("character", "human")),
    "zombie_standard": (("zombie", "infected"),),
    "zombie_brute": (("zombie", "infected"), ("brute", "mutant", "bloated", "heavy")),
    "zombie_crawler": (("zombie", "infected"), ("crawler", "crawling")),
    "zombie_runner": (("zombie", "infected"), ("runner", "fast")),
    "weapon_rifle": (("rifle",),),
    "weapon_pistol": (("pistol", "handgun"),),
    "weapon_shotgun": (("shotgun",),),
    "world_house": (("house", "building", "cottage"),),
    "world_factory": (("factory", "warehouse"),),
    "world_suv": (("suv", "off-road vehicle", "4x4 vehicle"),),
    "world_ambulance": (("ambulance",),),
    "world_barrel": (("barrel",),),
    "world_crate": (("crate",),),
    "world_chest": (("chest",),),
    "world_campfire": (("campfire", "fire pit"),),
    "tree_oak": (("oak",),),
    "tree_pine": (("pine",),),
    "grass": (("grass",),),
    "fern": (("fern",),),
    "shrub": (("shrub", "bush"),),
    "mossy_rock": (("rock", "boulder"),),
    "tree_birch": (("birch",),),
    "tree_dead": (("dead tree", "deadwood"),),
    "tree_stump": (("stump",),),
    "grass_tall": (("grass",),),
    "flower_patch": (("flower", "wildflower"),),
    "rock_large": (("rock", "boulder"),),
    "world_log": (("log", "fallen tree"),),
}


def matches_role(filename: str, asset: dict) -> bool:
    """Match the asset's TITLE only; descriptions/tags can contain misleading context."""
    required_groups = ROLE_TERMS.get(filename, ())
    title = str(asset.get("name", "")).lower().replace("_", " ").replace("-", " ")
    # Whole-word/phrase matching prevents e.g. "cabinet" matching "household"
    # and avoids broad descriptions making a lamp look like a factory.
    return all(
        any(re.search(r"(?<![a-z0-9])" + re.escape(term) + r"(?![a-z0-9])", title)
            for term in group)
        for group in required_groups
    )



def main() -> int:
    if not AUTH.is_file():
        print(f"Не найден файл авторизации: {AUTH}", file=sys.stderr)
        print("Не вставляй ключ в команду и не добавляй его в GitHub.", file=sys.stderr)
        return 2

    DEST.mkdir(parents=True, exist_ok=True)
    manifest_path = DEST / "ASSET_MANIFEST.json"
    try:
        previous_manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        previous_manifest = {}
    previous_assets = {
        item.get("file"): item
        for item in previous_manifest.get("assets", [])
        if isinstance(item, dict)
    }
    manifest = {
        "provider": "3D Valley",
        "license_policy": "CC0-1.0 only",
        "assets": [],
    }
    downloaded = 0
    skipped = 0

    for filename, query, animal in PLAN:
        try:
            candidates = search_assets(query, animal, filename)
        if not candidates:
            print(f"Нет подходящей CC0-модели нужного типа: {query}")
            skipped += 1
            continue

        asset = candidates[0]
        destination = DEST / f"{filename}.glb"
        existing_entry = previous_assets.get(destination.name, {})
        existing_is_valid = destination.exists() and matches_role(filename, existing_entry)
        if not existing_is_valid or destination.stat().st_size <= 1024:
            temporary = destination.with_suffix(".download.glb")
            try:
                curl([
                    "--location", "--retry", "2",
                    "--output", str(temporary), asset["download"],
                ])
            except subprocess.CalledProcessError as error:
                print(f"Не удалось скачать {asset.get('name', query)}: {error}")
                destination.unlink(missing_ok=True)
                skipped += 1
                continue

            with temporary.open("rb") as file:
                if file.read(4) != b"glTF":
                    temporary.unlink(missing_ok=True)
                    print(f"Файл {asset.get('name', query)} не прошёл проверку GLB")
                    skipped += 1
                    continue
            temporary.replace(destination)
            downloaded += 1
            print(f"Скачано: {asset.get('name', query)} → {destination.name}")
        else:
            print(f"Уже есть подходящая модель: {destination.name}")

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

    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"\nНовых файлов: {downloaded}; пропущено поисков/загрузок: {skipped}.")
    print(f"Папка: {DEST}")
    print(f"Манифест: {manifest_path}")
    print("Для публикации только моделей из манифеста запусти:")
    print("bash tools/import_and_publish_3dvalley.sh")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
