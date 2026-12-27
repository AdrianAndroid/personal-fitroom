#!/usr/bin/env python3
"""从 assets/tryon2d-views/manifest.json 生成 App 用的 combos.json。

- items：只收 `<上装>-<下装>-<鞋>` 三段式的净搭配目录（外套 bj/ot 也算上装维度）
- codes：单品 id → 目录里的短代号，供运行时拼 `bagfit-<包>-<上装>` 这类目录名
- accessoryBase：配件层整人图的基座组合（生成配件时固定穿的是这一套）

用法：python3 scripts/gen-combos.py
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "tryon2d-views", "manifest.json")
DST = os.path.join(ROOT, "apps", "ios", "FitRoom", "Resources", "TryOn2D", "combos.json")

TOPS = ["top_gray_tshirt", "top_green_hoodie", "top_dark_henley", "top_vest"]
OUTERS = ["outer_blue_jacket", "outer_olive_trench"]
BOTTOMS = ["bottom_jeans", "bottom_tan_trousers", "bottom_orange_shorts"]
SHOES = ["shoes_af1", "shoes_airmax90", "shoes_dunk_low"]
BAGS = ["bag_tabby26", "bag_brooklyn28", "bag_swing_zip"]
EYEWEAR = ["eyewear_wayfarer", "eyewear_aviator", "eyewear_clubmaster"]

CODES = {
    "top_gray_tshirt": "gt",
    "top_green_hoodie": "gh",
    "top_dark_henley": "dh",
    "top_vest": "ve",
    "outer_blue_jacket": "bj",
    "outer_olive_trench": "ot",
    "bottom_jeans": "jn",
    "bottom_tan_trousers": "tt",
    "bottom_orange_shorts": "os",
    "shoes_af1": "af1",
    "shoes_airmax90": "am90",
    "shoes_dunk_low": "dk",
    "bag_tabby26": "tabby26",
    "bag_brooklyn28": "brooklyn28",
    "bag_swing_zip": "swing-zip",
    "eyewear_wayfarer": "wayfarer",
    "eyewear_aviator": "aviator",
    "eyewear_clubmaster": "clubmaster",
}

BY_CODE = {code: asset_id for asset_id, code in CODES.items()}
SET_RE = re.compile(r"^([a-z]{2})-([a-z]{2})-([a-z0-9]+)$")
ACCESSORY_BASE = "gt-jn-af1"


def main() -> None:
    manifest = json.load(open(SRC, encoding="utf-8"))
    items = []
    seen = set()
    for entry in manifest["sets"]:
        name = entry["id"]
        match = SET_RE.match(name)
        if not match:
            continue
        top_code, bottom_code, shoes_code = match.groups()
        top = BY_CODE.get(top_code)
        bottom = BY_CODE.get(bottom_code)
        shoes = BY_CODE.get(shoes_code)
        if not (top and bottom and shoes):
            continue
        key = (top, bottom, shoes)
        if key in seen:
            continue
        seen.add(key)
        items.append(
            {
                "top": top,
                "bottom": bottom,
                "shoes": shoes,
                "image": f"{name}.jpg",
            }
        )

    payload = {
        "schemaVersion": 2,
        "accessoryBase": ACCESSORY_BASE,
        "codes": CODES,
        "slots": {
            "top": TOPS,
            "outerwear": OUTERS,
            "bottom": BOTTOMS,
            "shoes": SHOES,
            "bag": BAGS,
            "eyewear": EYEWEAR,
        },
        "items": items,
    }
    with open(DST, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
    print(f"写出 {DST}：{len(items)} 组净搭配")


if __name__ == "__main__":
    main()
