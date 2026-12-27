"""回放：从 pool/manifest.json 建索引，按组合查成品，缺图时按阶梯替换。

manifest 的 files 字段已经是仓库相对路径，服务只读它、不复制图片。
"""
import json
import os

ANGLES = ["front", "fr45", "right", "br45", "back", "bl45", "left", "fl45"]


class Pool:
    def __init__(self, manifest_path, root):
        self.path = manifest_path
        self.root = root
        data = json.load(open(manifest_path, encoding="utf-8"))
        self.angles = data.get("angles") or ANGLES
        self.by_code = {}
        self.by_id = {}
        for it in data["items"]:
            self.by_code[it["code"]] = it
            self.by_id[it["id"]] = it
        self.totals = data.get("totals", {})

    def ready(self, item):
        return bool(item) and item.get("images_ready") == 8 and all(item["files"].values())

    def served_count(self):
        return sum(1 for it in self.by_code.values() if self.ready(it))

    def image_path(self, item, angle):
        """仓库相对路径 → 绝对路径。"""
        rel = (item or {}).get("files", {}).get(angle)
        if not rel:
            return None
        abs_path = os.path.join(self.root, rel)
        return abs_path if os.path.exists(abs_path) else None

    # ---- 选套 ----

    def pick(self, requested_id, mapping=None, fallback_code="F0001", auto_substitute=True):
        """按阶梯选一套可用的：原样 → 人工映射 → 同基底 → 同上装 → 默认套。

        返回 (item, reason)。reason: exact / mapping / same_base / same_top / default
        """
        requested = self.by_id.get(requested_id)
        if requested and self.ready(requested):
            return requested, "exact"

        if mapping:
            target = mapping.get((requested or {}).get("code", ""))
            if target and self.ready(self.by_code.get(target)):
                return self.by_code[target], "mapping"

        if not auto_substitute:
            return None, "not_generated"

        if requested:
            same_base = self.by_id.get(_base_id(requested))
            if self.ready(same_base):
                return same_base, "same_base"
            for it in sorted(self.by_code.values(), key=lambda x: x["code"]):
                if it["top"] == requested["top"] and self.ready(it):
                    return it, "same_top"

        fallback = self.by_code.get(fallback_code)
        if self.ready(fallback):
            return fallback, "default"
        # 兜底套也没图：拿第一个可用的
        for it in sorted(self.by_code.values(), key=lambda x: x["code"]):
            if self.ready(it):
                return it, "default"
        return None, "empty"


def _base_id(item):
    """同基底 = 同一上装/下装/鞋、不背包、不戴镜。"""
    return "full-%s-%s-%s-nb-ng" % (item["top"], item["bottom"], item["shoes"])
