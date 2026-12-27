#!/usr/bin/env python3
"""从现有真值图里提取配件透明层（包 / 眼镜），并用真值比对验证合成质量。

原理：accessories/bag-<X>/<angle>.jpg 是同一基座（gt-jn-af1）挂配件的渲染图，
与 gt-jn-af1/<angle>.jpg 同机位、同人物、同光。二者差分即为配件 alpha 层。
把该层叠到任意净搭配图上，就得到该搭配 + 该配件的组合图。

用法：
  python3 scripts/extract-accessory-layer.py extract     # 生成 alpha 层
  python3 scripts/extract-accessory-layer.py verify      # 与真值比对
  python3 scripts/extract-accessory-layer.py compose      # 全量合成
"""
import os
import sys
import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIEWS = os.path.join(ROOT, "assets", "tryon2d-views")
LAYER = os.path.join(ROOT, "assets", "tryon2d-accessory-layers")
OUT = os.path.join(ROOT, "assets", "tryon2d-full-matrix")
BASE_FOLDER = "gt-jn-af1"

ANGLES = ["front", "fr45", "right", "br45", "back", "bl45", "left", "fl45"]

BAGS = ["tabby26", "brooklyn28", "swing-zip"]
EYES = ["wayfarer", "aviator", "clubmaster"]

# 配件可能出现的纵向区间（占画面高度比例），用于压住人物本体差异
ZONE = {
    "bag": (0.18, 0.88),    # 肩带起于肩部，包身到髖下
    "eyewear": (0.02, 0.20),  # 头部
}


def load(path):
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32)


def diff_mask(a, b, kind):
    """a=配件图, b=基座图 -> 0/1 硬边 alpha。

    关键：不要软边。软边会把基座上的灰色袖口、皮肤以半透明混进来，
    叠到别的衣服上就是一圈灰白残影。
    """
    d = np.abs(a - b).max(axis=2)
    h, w = d.shape
    lo, hi = ZONE[kind]
    zone = np.zeros_like(d)
    zone[int(lo * h):int(hi * h), :] = 1.0
    d = d * zone
    m = (d > 14.0).astype(np.float32)
    mi = Image.fromarray((m * 255).astype(np.uint8))
    mi = mi.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))  # 开运算去噪点
    mi = mi.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))  # 闭运算补小孔
    arr = np.asarray(mi, dtype=np.float32) / 255.0
    arr = keep_largest(arr)
    return (arr > 0.5).astype(np.float32)


def keep_largest(mask):
    """只保留最大连通域。先在 bbox 内裁剪，再在小区域内 BFS（像素量可控）。"""
    from collections import deque
    ys, xs = np.nonzero(mask > 0.5)
    if len(ys) == 0:
        return mask
    y0, y1 = ys.min(), ys.max() + 1
    x0, x1 = xs.min(), xs.max() + 1
    sub = (mask[y0:y1, x0:x1] > 0.5).astype(np.uint8)
    h, w = sub.shape
    labels = np.zeros((h, w), dtype=np.int32)
    cur = 0
    for y in range(h):
        row = sub[y]
        for x in range(w):
            if row[x] and labels[y, x] == 0:
                cur += 1
                q = deque([(y, x)])
                labels[y, x] = cur
                while q:
                    cy, cx = q.popleft()
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < h and 0 <= nx < w and sub[ny, nx] and labels[ny, nx] == 0:
                            labels[ny, nx] = cur
                            q.append((ny, nx))
    out = np.zeros_like(mask)
    if cur:
        sizes = np.bincount(labels.ravel())
        sizes[0] = 0
        out[y0:y1, x0:x1] = (labels == sizes.argmax()).astype(np.float32)
    return out


def layers_dir(name):
    return os.path.join(LAYER, name)


def extract():
    os.makedirs(LAYER, exist_ok=True)
    jobs = [("bag-" + b, "bag") for b in BAGS] + [("eyewear-" + e, "eyewear") for e in EYES]
    for folder, kind in jobs:
        outdir = layers_dir(folder)
        os.makedirs(outdir, exist_ok=True)
        for ang in ANGLES:
            src = os.path.join(VIEWS, "accessories", folder, ang + ".jpg")
            base = os.path.join(VIEWS, BASE_FOLDER, ang + ".jpg")
            if not (os.path.exists(src) and os.path.exists(base)):
                print("SKIP", folder, ang)
                continue
            a, b = load(src), load(base)
            alpha = diff_mask(a, b, kind)
            cov = float(alpha.mean()) * 100
            rgba = np.dstack([a, alpha * 255]).astype(np.uint8)
            Image.fromarray(rgba, "RGBA").save(os.path.join(outdir, ang + ".png"))
            print("OK {} {} 覆盖 {:.2f}%".format(folder, ang, cov))


def composite(base_img, layer_rgba):
    """base_img: HxWx3 float, layer: HxWx4 -> HxWx3 uint8"""
    rgb = layer_rgba[..., :3].astype(np.float32)
    a = (layer_rgba[..., 3:4].astype(np.float32)) / 255.0
    out = base_img * (1 - a) + rgb * a
    return np.clip(out, 0, 255).astype(np.uint8)


def verify():
    """把 bag-tabby26 的层叠到 gh-jn-af1，与真值 bagfit-tabby26-gh 对比。"""
    base = load(os.path.join(VIEWS, "gh-jn-af1", "front.jpg"))
    layer = np.asarray(Image.open(os.path.join(LAYER, "bag-tabby26", "front.png")).convert("RGBA"))
    got = composite(base, layer)
    truth = load(os.path.join(VIEWS, "bagfit-tabby26-gh", "front.jpg"))
    # 与「不做任何事」的基线比
    plain = load(os.path.join(VIEWS, "gh-jn-af1", "front.jpg"))
    mse_got = float(((got.astype(np.float32) - truth) ** 2).mean())
    mse_plain = float(((plain - truth) ** 2).mean())
    psnr = 10 * np.log10(255 ** 2 / max(mse_got, 1e-6))
    print("合成 vs 真值 MSE {:.1f} / PSNR {:.2f} dB".format(mse_got, psnr))
    print("未叠加 vs 真值 MSE {:.1f}（基线，越大说明配件越关键）".format(mse_plain))
    pair = np.concatenate([got, truth], axis=1)
    Image.fromarray(pair).save("/tmp/verify-tabby26.jpg")
    print("对比图 /tmp/verify-tabby26.jpg （左=合成 右=真值）")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "extract"
    if cmd == "extract":
        extract()
    elif cmd == "verify":
        verify()
    else:
        print("未知命令", cmd)
