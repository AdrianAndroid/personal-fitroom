#!/usr/bin/env python3
"""输出下一批该生成的组合（含参考图 URL），供任意会话按批次接着跑。

用法：
  python3 scripts/next-batch.py            # 默认 2 套
  python3 scripts/next-batch.py 4          # 一批 4 套

策略：
  1. 先扫完「已有锚点」的基底（同一个人、同一套衣服，只换配件，最稳最快）。
  2. 再开新基底：用该基底的净搭配 CG 正面图当参考，生成这一组的第一套。
  3. 首套跑完把 front 图 URL 记为 anchors.json[<基底>]，后续同基底套复用它，
     从而保证同一个基底里所有组合是同一张脸、同一身衣服。
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QUEUE = os.path.join(ROOT, "assets", "tryon2d-full-matrix-queue.json")
URLS = os.path.join(ROOT, "assets", "tryon2d-refs-urls.json")
ANCHORS = os.path.join(ROOT, "assets", "tryon2d-anchors.json")

FALLBACK_ANCHOR = "https://aka.doubaocdn.com/s/BtwnNEGkXF"  # F0006 正面：已验收的真人锚点


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 2
    q = json.load(open(QUEUE, encoding="utf-8"))
    urls = json.load(open(URLS, encoding="utf-8"))
    anchors = json.load(open(ANCHORS, encoding="utf-8")) if os.path.exists(ANCHORS) else {}
    if "gt-jn-af1" not in anchors:
        anchors["gt-jn-af1"] = FALLBACK_ANCHOR

    pending = [g for g in q["groups"] if g["status"] == "pending"]
    by_base = {}
    for g in pending:
        base = "{}-{}-{}".format(g["top"], g["bottom"], g["shoes"])
        by_base.setdefault(base, []).append(g)

    def anchor_of(base):
        return anchors.get(base)

    # 有锚点的基底优先；无锚点的基底每批只放 1 套（先建锚点，再串行补其余）
    ready = [b for b in by_base if anchor_of(b)]
    fresh = [b for b in by_base if not anchor_of(b)]
    order = []
    for b in ready:
        order.extend(by_base[b])
    for b in fresh:
        order.append(by_base[b][0])
    batch = order[:n]

    out = []
    for g in batch:
        base = "{}-{}-{}".format(g["top"], g["bottom"], g["shoes"])
        item = {
            "code": g["code"],
            "id": g["id"],
            "dir": g["dir"],
            "base": base,
            "anchor_url": anchor_of(base),
            "is_first_of_base": not anchor_of(base),
            "base_ref_url": urls[g["base_ref"]],
            "bag_ref_url": urls[g["bag_ref"]] if g["bag_ref"] else None,
            "eye_ref_url": urls[g["eye_ref"]] if g["eye_ref"] else None,
            "target": g["target"],
        }
        out.append(item)

    print(json.dumps({
        "pending": len(pending),
        "batch_size": len(batch),
        "note": "anchor_url 作参考图1（人物锚点）；is_first_of_base=true 时改用 base_ref_url 当参考图1，跑完把本套 front 的 URL 写进 assets/tryon2d-anchors.json",
        "batch": out,
    }, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
