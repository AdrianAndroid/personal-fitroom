#!/usr/bin/env python3
"""从 Garment.swift 的硬编码目录生成「种子单品」清单。

内置素材从此只是一批种子数据：和用户导入的 item 用同一份 schema、同一条读取路径。
用法：python3 scripts/gen-seed.py
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SWIFT = ROOT / "apps/ios/FitRoom/Domain/Garment.swift"
OUT = ROOT / "apps/ios/FitRoom/Resources/seed-items.json"

SLOTS = {"top", "outerwear", "bottom", "shoes", "bag", "eyewear"}
ANGLES = ["front", "frontLeft45", "right", "backRight45", "back", "backLeft45", "left", "frontLeft45"]
FILE_ORDER = ["front", "fl45", "right", "br45", "back", "bl45", "left", "fr45"]


def parse_assets(text: str):
    items = []
    for block in re.finditer(r"GarmentAsset\((.*?)\n        \)", text, re.S):
        body = block.group(1)

        def field(name, pattern=r'"([^"]*)"'):
            m = re.search(rf"{name}:\s*{pattern}", body)
            return m.group(1) if m else None

        slot = field("slot", r"\.(\w+)")
        asset = {
            "id": field("id"),
            "name": field("name"),
            "detail": field("detail") or "",
            "slot": slot,
            "style": field("style", r"\.(\w+)"),
            "textureID": field("textureID"),
            "colorID": field("defaultColorID"),
        }
        if asset["id"] and slot in SLOTS:
            items.append(asset)
    return items


def main():
    assets = parse_assets(SWIFT.read_text(encoding="utf-8"))
    if len(assets) < 15:
        raise SystemExit(f"解析出的单品太少（{len(assets)}），检查 Garment.swift 格式")

    items = []
    for a in assets:
        kind = "accessory" if a["slot"] in {"bag", "eyewear"} else "garment"
        items.append({
            "schemaVersion": 1,
            "id": f"seed:{a['id']}",
            "source": "seed",
            "kind": kind,
            "slot": a["slot"],
            "name": a["name"],
            "detail": a["detail"],
            "style": a["style"],
            "colorID": a["colorID"],
            "textureID": a["textureID"],
            # 单品的正/背面是同一条图集的左半与右半
            "views": {
                "front": {"path": f"{a['textureID']}-atlas.jpg", "crop": "left"},
                "back": {"path": f"{a['textureID']}-atlas.jpg", "crop": "right"},
            },
        })

    # 内置测试人偶：8 方位整人图，作为一个 avatar item 走同一条路径
    avatar_views = {f: {"path": f"Views/gt-jn-af1/{f}.jpg"} for f in FILE_ORDER}
    items.append({
        "schemaVersion": 1,
        "id": "seed:avatar_default",
        "source": "seed",
        "kind": "avatar",
        "slot": None,
        "name": "测试人偶",
        "detail": "内置基座（灰短袖 + 牛仔裤 + 白 AF1）",
        "style": None,
        "colorID": None,
        "textureID": None,
        "views": avatar_views,
    })

    payload = {"schemaVersion": 1, "items": items}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    garments = [i for i in items if i["kind"] != "avatar"]
    print(f"写出 {OUT.relative_to(ROOT)}：{len(garments)} 件单品 + 1 个人像")


if __name__ == "__main__":
    main()
