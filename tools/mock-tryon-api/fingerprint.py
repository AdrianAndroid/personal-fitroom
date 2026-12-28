"""按图片内容认单品：把每张图压成 256 bit 结构指纹（dHash），用汉明距离比对。

为什么不用 sha256：App 上传前会 `jpegData(compressionQuality: 0.9)` 重编码，
字节全变；dHash 只记「左边像素比右边亮」这种相对梯度，重编码 / 缩放 / 轻微压缩都不敏感。

两条解码路径，结果格式一致（同一套索引必须同一路径生成，索引文件里带 `decoder` 标记）：
- Pillow 可用：直接解码缩图（快）；
- 没有 Pillow（系统 /usr/bin/python3 就是这种）：走 macOS 自带 `sips` 转 17×16 BMP，再用标准库解 BMP。
"""
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile

SIZE = 16  # 16×16 比较 = 256 bit
TMP_DIR_PREFIX = "fitroom-dhash-"

# 单品目录按类别分池比对：白鞋、黑包这种近似款只在同类别里竞争
CATEGORIES = ["top", "bottom", "shoes", "bag", "eyewear"]


# ---------------------------------------------------------------- 解码

def _try_pillow():
    try:
        from PIL import Image  # noqa: F401
        return Image
    except Exception:
        return None


def decoder_name():
    if _try_pillow() is not None and shutil.which("sips"):
        return "pil"
    if _try_pillow() is not None:
        return "pil"
    if shutil.which("sips"):
        return "sips"
    raise RuntimeError("既没有 Pillow 也没有 sips，无法给图片算指纹")


def _luma_grid_pil(Image, path):
    im = Image.open(path).convert("L").resize((SIZE + 1, SIZE))
    px = im.tobytes()
    return [[px[y * (SIZE + 1) + x] for x in range(SIZE + 1)] for y in range(SIZE)]


def _luma_grid_sips(path):
    tmp = tempfile.mkdtemp(prefix=TMP_DIR_PREFIX)
    out = os.path.join(tmp, "x.bmp")
    try:
        subprocess.run(["sips", "-s", "format", "bmp",
                        "--resampleHeightWidth", str(SIZE), str(SIZE + 1), path, "--out", out],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        data = open(out, "rb").read()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    if data[:2] != b"BM":
        raise RuntimeError("sips 没给出 BMP：%s" % path)
    offset = struct.unpack_from("<I", data, 10)[0]
    width, height = struct.unpack_from("<ii", data, 18)
    bpp = struct.unpack_from("<H", data, 28)[0]
    top_down, height = height < 0, abs(height)
    if width != SIZE + 1 or height != SIZE or bpp not in (24, 32):
        raise RuntimeError("BMP 尺寸不对：%dx%d/%dbpp" % (width, height, bpp))
    step = bpp // 8
    row_size = ((bpp * width + 31) // 32) * 4
    grid = []
    for y in range(height):
        src = y if top_down else height - 1 - y
        base = offset + src * row_size
        row = []
        for x in range(width):
            i = base + x * step
            b, g, r = data[i], data[i + 1], data[i + 2]
            row.append(0.299 * r + 0.587 * g + 0.114 * b)
        grid.append(row)
    return grid


def dhash(path):
    """图片 → 64 位十六进制指纹（256 bit）。"""
    Image = _try_pillow()
    grid = _luma_grid_pil(Image, path) if Image is not None else _luma_grid_sips(path)
    bits = 0
    for y in range(SIZE):
        for x in range(SIZE):
            if grid[y][x] > grid[y][x + 1]:
                bits |= 1 << (y * SIZE + x)
    return "%064x" % bits


def distance(a, b):
    return bin(int(a, 16) ^ int(b, 16)).count("1")


# ---------------------------------------------------------------- 索引

def _asset_to_path(root, thumb):
    """items.json 的 thumb 形如 /asset/test-assets/xx/front.jpg"""
    rel = (thumb or "").lstrip("/")
    if rel.startswith("asset/"):
        rel = rel[len("asset/"):]
    return os.path.join(root, rel) if rel else None


IMAGE_EXT = (".jpg", ".jpeg", ".png", ".bmp")


def build_index(root, items_path, cache_path):
    items = json.load(open(items_path, encoding="utf-8"))["garments"]
    dec = decoder_name()
    entries = []
    for item in items:
        thumb = _asset_to_path(root, item.get("thumb"))
        folder = os.path.dirname(thumb) if thumb else ""
        if not folder or not os.path.isdir(folder):
            continue
        for name in sorted(os.listdir(folder)):
            if not name.lower().endswith(IMAGE_EXT):
                continue
            try:
                bits = dhash(os.path.join(folder, name))
            except Exception as exc:  # 单张坏了不该带崩整库
                print("[fingerprint] 跳过 %s：%s" % (name, exc))
                continue
            entries.append({"code": item["code"], "name": item["name"],
                            "category": item["category"], "view": name, "bits": bits})
    payload = {"schema": 1, "decoder": dec, "count": len(entries), "entries": entries}
    if cache_path:
        os.makedirs(os.path.dirname(cache_path), exist_ok=True)
        json.dump(payload, open(cache_path, "w", encoding="utf-8"), ensure_ascii=False)
    return payload


class Recognizer:
    """单品指纹库：按类别分池，取「该件所有视图里的最小距离」候选。"""

    def __init__(self, root, items_path, cache_path, min_distance=12, min_margin=20):
        self.min_distance = min_distance
        self.min_margin = min_margin
        dec = decoder_name()
        payload = None
        if cache_path and os.path.exists(cache_path):
            try:
                cached = json.load(open(cache_path, encoding="utf-8"))
                if cached.get("decoder") == dec and cached.get("entries"):
                    payload = cached
            except Exception:
                payload = None
        if payload is None:
            payload = build_index(root, items_path, cache_path)
        self.entries = payload["entries"]
        self.decoder = payload["decoder"]
        self.by_category = {}
        for entry in self.entries:
            self.by_category.setdefault(entry["category"], []).append(entry)

    def identify(self, path, category=None):
        """一张图 → (code, d, 次优 d, view)；认不出返回 (None, d, 次优, None)。"""
        try:
            bits = dhash(path)
        except Exception as exc:
            return None, 999, 999, "读不出：%s" % exc
        pool = self.by_category.get(category) if category else None
        if not pool:
            pool = self.entries
        best = {}  # code → (d, view)
        for entry in pool:
            d = distance(bits, entry["bits"])
            prev = best.get(entry["code"])
            if prev is None or d < prev[0]:
                best[entry["code"]] = (d, entry["view"])
        if not best:
            return None, 999, 999, None
        ranked = sorted(best.items(), key=lambda kv: kv[1][0])
        code, (d1, view) = ranked[0]
        d2 = ranked[1][1][0] if len(ranked) > 1 else 999
        ok = d1 <= self.min_distance and (d2 - d1) >= self.min_margin
        return (code if ok else None), d1, d2, view

    def describe(self):
        return {"decoder": self.decoder, "views": len(self.entries),
                "items": len({e["code"] for e in self.entries}),
                "min_distance": self.min_distance, "min_margin": self.min_margin}


# ---------------------------------------------------------------- 一次请求

GARMENT_FIELD = re.compile(r"^garment_image(_\d+)?$")


def identify_upload(parts, recognizer):
    """上传的 garment_image* → 逐张认单品。

    parts: [(field, path, category)]，顺序就是上传顺序（已配好 category）。
    返回 {"parts": [每张的识别明细], "slots": {category: code}}
    """
    detail = []
    for field, path, category in parts:
        code, d1, d2, view = recognizer.identify(path, category)
        detail.append({"field": field, "category": category, "file": os.path.basename(path),
                       "code": code, "distance": d1, "runner_up": d2, "view": view})
    slots = {}
    for part in detail:
        if part["code"] and part["category"] and part["category"] not in slots:
            slots[part["category"]] = part["code"]
    return {"parts": detail, "slots": slots}
