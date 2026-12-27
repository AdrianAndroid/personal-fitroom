"""编号词表：人像 P0001、单品 I0001–I0020，以及「单品 → 成品组合」的推导。

设计口径：
- 编号是主键，名称与别名只用于展示，改名不影响推导；
- 单品按类别落五槽（top/bottom/shoes/bag/eyewear），空槽补默认；
- 人像不参与成品推导，只校验存在性。
"""
import json
import os

ANGLES = ["front", "fr45", "right", "br45", "back", "bl45", "left", "fl45"]
CATEGORIES = ["top", "bottom", "shoes", "bag", "eyewear"]

# 五维默认值（= F0001 基底：浅灰短袖 + 蓝直筒牛仔 + 白空军一号 + 不背包 + 不戴镜）
DEFAULT_SLOTS = {"top": "gt", "bottom": "jn", "shoes": "af1", "bag": None, "eyewear": None}


class Catalog:
    def __init__(self, items_path):
        data = json.load(open(items_path, encoding="utf-8"))
        self.people = {p["code"]: p for p in data["people"]}
        self.by_code = {g["code"]: g for g in data["garments"]}
        self.by_short = {g["short"]: g for g in data["garments"] if g.get("short")}

    # ---- 校验 ----

    def person(self, code):
        if not code:
            return None
        return self.people.get(code.strip().upper())

    def garment(self, code):
        return self.by_code.get(code.strip().upper())

    # ---- 推导 ----

    def resolve(self, codes):
        """单品编号列表 → (slots, 错误)。错误为 (http_status, error_code, message)。"""
        slots, seen = {}, {}
        for raw in codes:
            item = self.garment(raw)
            if not item:
                return None, (400, "item_not_found", "没有这个单品编号：%s" % raw)
            cat = item["category"]
            if cat in seen:
                return None, (400, "duplicate_category",
                              "同一类别给了两个编号：%s / %s（%s）" % (seen[cat], item["code"], cat))
            seen[cat] = item["code"]
            slots[cat] = item["short"]
        filled = dict(DEFAULT_SLOTS)
        filled.update({k: v for k, v in slots.items()})
        return filled, None

    @staticmethod
    def combo_id(slots):
        return "full-%s-%s-%s-%s-%s" % (
            slots["top"], slots["bottom"], slots["shoes"],
            slots.get("bag") or "nb", slots.get("eyewear") or "ng")

    def describe(self, slots):
        names = []
        for cat in ("top", "bottom", "shoes", "bag", "eyewear"):
            short = slots.get(cat)
            names.append(self.by_short[short]["name"] if short and short in self.by_short
                         else ("不背包" if cat == "bag" else "不戴镜" if cat == "eyewear" else short))
        return " + ".join(names)
