#!/usr/bin/env python3
"""生成 2D 全量矩阵的待办队列（864 组合，跳过已有精确图）。

输出 tools/mock-tryon-api/pool/queue.json，字段：
  groups[]: id / top / bottom / shoes / bag / eyewear / includes / base_ref / bag_ref / eye_ref / target / status

status: pending 待生成 / done 已验收 / failed 重跑仍不合格 / existing 已有素材直接可用

命名：full-<上装>-<下装>-<鞋>-<包|nb>-<镜|ng>
"""
import json
import os
import itertools

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIEWS = os.path.join(ROOT, "assets", "tryon2d-views")
OUT = os.path.join(ROOT, "tools", "mock-tryon-api", "pool", "queue.json")

TOPS = ["gt", "gh", "dh", "ve", "bj", "ot"]          # bj/ot 为外套，替代内搭参与上装维度
BOTTOMS = ["jn", "tt", "os"]
SHOES = ["af1", "am90", "dk"]
BAGS = [None, "tabby26", "brooklyn28", "swing-zip"]
EYES = [None, "wayfarer", "aviator", "clubmaster"]

ANGLES_GEN = ["front", "fl45", "left", "back", "bl45"]
MIRROR = {"fr45": "fl45", "right": "left", "br45": "bl45"}


def existing_combo(t, b, s, bag, eye):
    """已经存在真实整图的组合（见 assets/tryon2d-views 目录）。"""
    if bag is None and eye is None:
        return True  # 54 套净搭配（含外套）
    if bag is not None and eye is None:
        # L2：3 包 × 6 上装，下装固定 jn、鞋固定 af1
        if b == "jn" and s == "af1":
            return True
        # 长背带包：brooklyn28 × 3 下装 × 上装 gt × 鞋 af1
        if bag == "brooklyn28" and t == "gt" and s == "af1":
            return True
        return False
    if bag is None and eye is not None:
        # 眼镜只在基座 gt-jn-af1 上有图
        return t == "gt" and b == "jn" and s == "af1"
    return False  # 包 + 镜 完全没有


def main():
    groups = []
    stat = {"existing": 0, "pending": 0}
    for t, b, s, bag, eye in itertools.product(TOPS, BOTTOMS, SHOES, BAGS, EYES):
        gid = "full-{}-{}-{}-{}-{}".format(t, b, s, bag or "nb", eye or "ng")
        exists = existing_combo(t, b, s, bag, eye)
        status = "existing" if exists else "pending"
        stat[status] += 1
        base_ref = os.path.join(VIEWS, "{}-{}-{}".format(t, b, s), "front.jpg")
        if not os.path.exists(base_ref):
            raise SystemExit("缺少净搭配正面参考图: " + base_ref)
        group = {
            "id": gid,
            "top": t,
            "bottom": b,
            "shoes": s,
            "bag": bag,
            "eyewear": eye,
            "status": status,
            "base_ref": os.path.relpath(base_ref, ROOT),
            # 配件参考用「挂基座图」而不是白底商品图：同一 CG 人物、同风格，颜色也一致
            "bag_ref": os.path.relpath(os.path.join(VIEWS, "accessories", "bag-" + bag, "front.jpg"), ROOT) if bag else None,
            "eye_ref": os.path.relpath(os.path.join(VIEWS, "accessories", "eyewear-" + eye, "front.jpg"), ROOT) if eye else None,
            "target": os.path.join("tools", "mock-tryon-api", "pool", gid),
        }
        groups.append(group)

    payload = {
        "schemaVersion": 1,
        "generated_size": [1254, 1881],
        "angles_generate": ANGLES_GEN,
        "angles_mirror": MIRROR,
        "totals": {
            "groups": len(groups),
            "existing": stat["existing"],
            "pending": stat["pending"],
            "images_total": len(groups) * 8,
            "images_pending": stat["pending"] * 8,
            "generations_pending": stat["pending"] * len(ANGLES_GEN),
        },
        "groups": groups,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=1)
    print("队列写入", OUT)
    print(json.dumps(payload["totals"], ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
