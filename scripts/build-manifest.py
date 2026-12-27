#!/usr/bin/env python3
"""给 864 个组合编固定号，并生成客户端可查的清单。

编号规则：F0001–F0864，按 上装×下装×鞋×包×镜 的全排列顺序固定分配，
永不变动。目录名 F0123__gt-jn-af1-tabby26-wayfarer，编好即固定。

产物：
  tools/mock-tryon-api/pool/queue.json     队列（含 code / status）
  tools/mock-tryon-api/pool/manifest.json  服务查询用（编号 -> 8 张图）
  tools/mock-tryon-api/pool/manifest.csv   给表格/肉眼查

用法：
  python3 scripts/build-manifest.py            # 重建队列编号 + 清单
  python3 scripts/build-manifest.py --code F0007   # 查单个编号
"""
import csv
import itertools
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIEWS = os.path.join(ROOT, "assets", "tryon2d-views")
POOL = os.path.join(ROOT, "tools", "mock-tryon-api", "pool")
OUTDIR = POOL
QUEUE = os.path.join(POOL, "queue.json")

TOPS = ["gt", "gh", "dh", "ve", "bj", "ot"]
BOTTOMS = ["jn", "tt", "os"]
SHOES = ["af1", "am90", "dk"]
BAGS = [None, "tabby26", "brooklyn28", "swing-zip"]
EYES = [None, "wayfarer", "aviator", "clubmaster"]

ANGLES = ["front", "fr45", "right", "br45", "back", "bl45", "left", "fl45"]

TOP_NAME = {"gt": "浅灰短袖", "gh": "绿卫衣", "dh": "深灰亨利衫", "ve": "米白针织",
            "bj": "蓝牛仔外套", "ot": "橄榄风衣"}
BOTTOM_NAME = {"jn": "蓝直筒牛仔", "tt": "黑紧身裤", "os": "卡其短裤"}
SHOE_NAME = {"af1": "白空军一号", "am90": "灰AM90", "dk": "黑短靴"}
BAG_NAME = {None: "不背包", "tabby26": "黑Tabby26", "brooklyn28": "棕Brooklyn28", "swing-zip": "黑SwingZip"}
EYE_NAME = {None: "不戴镜", "wayfarer": "Wayfarer", "aviator": "飞行员", "clubmaster": "Clubmaster"}


def existing_combo(t, b, s, bag, eye):
    if bag is None and eye is None:
        return True
    if bag is not None and eye is None:
        if b == "jn" and s == "af1":
            return True
        if bag == "brooklyn28" and t == "gt" and s == "af1":
            return True
        return False
    if bag is None and eye is not None:
        return t == "gt" and b == "jn" and s == "af1"
    return False


def find_existing_dir(t, b, s, bag, eye):
    """已有素材的目录（相对 assets/tryon2d-views）。"""
    if bag is None and eye is None:
        return "{}-{}-{}".format(t, b, s)
    if bag is not None and eye is None:
        if b == "jn" and s == "af1":
            return "bagfit-{}-{}".format(bag, t)
        if bag == "brooklyn28" and t == "gt" and s == "af1":
            return "b28-{}-af1".format(b)
    if bag is None and eye is not None and t == "gt" and b == "jn" and s == "af1":
        return os.path.join("accessories", "eyewear-" + eye)
    return None


def build():
    old = {}
    if os.path.exists(QUEUE):
        for g in json.load(open(QUEUE, encoding="utf-8"))["groups"]:
            old[g["id"]] = g
    groups = []
    n = 0
    for t, b, s, bag, eye in itertools.product(TOPS, BOTTOMS, SHOES, BAGS, EYES):
        n += 1
        code = "F{:04d}".format(n)
        gid = "full-{}-{}-{}-{}-{}".format(t, b, s, bag or "nb", eye or "ng")
        prev = old.get(gid, {})
        exists = existing_combo(t, b, s, bag, eye)
        status = prev.get("status") if prev.get("status") in ("done", "failed") else ("existing" if exists else "pending")
        groups.append({
            "code": code,
            "id": gid,
            "dir": "{}__{}".format(code, gid.replace("full-", "", 1)),
            "top": t, "bottom": b, "shoes": s, "bag": bag, "eyewear": eye,
            "status": status,
            "source": "existing" if exists else "ai",
            "existing_dir": find_existing_dir(t, b, s, bag, eye),
            "base_ref": os.path.relpath(os.path.join(VIEWS, "{}-{}-{}".format(t, b, s), "front.jpg"), ROOT),
            "bag_ref": os.path.relpath(os.path.join(VIEWS, "accessories", "bag-" + bag, "front.jpg"), ROOT) if bag else None,
            "eye_ref": os.path.relpath(os.path.join(VIEWS, "accessories", "eyewear-" + eye, "front.jpg"), ROOT) if eye else None,
            "target": os.path.join("tools", "mock-tryon-api", "pool", "{}__{}".format(code, gid.replace("full-", "", 1))),
        })
    payload = {
        "schemaVersion": 2,
        "code_rule": "F0001-F0864，按 上装(gt,gh,dh,ve,bj,ot) x 下装(jn,tt,os) x 鞋(af1,am90,dk) x 包(nb,tabby26,brooklyn28,swing-zip) x 镜(ng,wayfarer,aviator,clubmaster) 全排列固定分配，永不变动",
        "generated_size": [1254, 1881],
        "angles": ANGLES,
        "totals": {
            "groups": len(groups),
            "existing": sum(1 for g in groups if g["status"] == "existing"),
            "done": sum(1 for g in groups if g["status"] == "done"),
            "pending": sum(1 for g in groups if g["status"] == "pending"),
            "failed": sum(1 for g in groups if g["status"] == "failed"),
            "images_total": len(groups) * 8,
        },
        "groups": groups,
    }
    json.dump(payload, open(QUEUE, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return payload


def scan_manifest(payload):
    os.makedirs(OUTDIR, exist_ok=True)
    rows = []
    for g in payload["groups"]:
        imgs = {}
        if g["status"] == "existing" and g["existing_dir"]:
            for a in ANGLES:
                p = os.path.join("assets", "tryon2d-views", g["existing_dir"], a + ".jpg")
                imgs[a] = p if os.path.exists(os.path.join(ROOT, p)) else None
        else:
            for a in ANGLES:
                p = os.path.join(g["target"], a + ".jpg")
                if os.path.exists(os.path.join(ROOT, p)):
                    imgs[a] = p
                    continue
                # 兼容：旧会话若还写 assets/tryon2d-full-matrix/<dir>/
                old = os.path.join("assets", "tryon2d-full-matrix", g["dir"], a + ".jpg")
                imgs[a] = old if os.path.exists(os.path.join(ROOT, old)) else None
        have = sum(1 for v in imgs.values() if v)
        rows.append({
            "code": g["code"],
            "id": g["id"],
            "top": g["top"], "top_name": TOP_NAME[g["top"]],
            "bottom": g["bottom"], "bottom_name": BOTTOM_NAME[g["bottom"]],
            "shoes": g["shoes"], "shoes_name": SHOE_NAME[g["shoes"]],
            "bag": g["bag"], "bag_name": BAG_NAME[g["bag"]],
            "eyewear": g["eyewear"], "eyewear_name": EYE_NAME[g["eyewear"]],
            "status": g["status"],
            "source": g["source"],
            "images_ready": have,
            "files": imgs,
        })
    manifest = {
        "schemaVersion": 1,
        "code_rule": payload["code_rule"],
        "image_size": payload["generated_size"],
        "angles": ANGLES,
        "totals": {
            "groups": len(rows),
            "complete": sum(1 for r in rows if r["images_ready"] == 8),
            "partial": sum(1 for r in rows if 0 < r["images_ready"] < 8),
            "empty": sum(1 for r in rows if r["images_ready"] == 0),
        },
        "items": rows,
    }
    json.dump(manifest, open(os.path.join(OUTDIR, "manifest.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    with open(os.path.join(OUTDIR, "manifest.csv"), "w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["编号", "组合ID", "上装", "下装", "鞋", "包", "眼镜", "状态", "来源", "已有图数", "目录"])
        for r in rows:
            w.writerow([r["code"], r["id"], r["top_name"], r["bottom_name"], r["shoes_name"],
                        r["bag_name"], r["eyewear_name"], r["status"], r["source"], r["images_ready"],
                        os.path.dirname(r["files"]["front"]) if r["files"]["front"] else ""])
    return manifest


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--code":
        m = json.load(open(os.path.join(OUTDIR, "manifest.json"), encoding="utf-8"))
        for it in m["items"]:
            if it["code"].upper() == sys.argv[2].upper():
                print(json.dumps(it, ensure_ascii=False, indent=1))
                break
        else:
            print("没有这个编号")
        sys.exit(0)
    p = build()
    m = scan_manifest(p)
    print(json.dumps({"queue": p["totals"], "manifest": m["totals"]}, ensure_ascii=False, indent=1))
