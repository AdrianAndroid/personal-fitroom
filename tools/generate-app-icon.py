#!/usr/bin/env python3
"""生成 FitRoom App 图标（1024×1024，无 alpha，不引入任何照片素材）。

配色跟随 apps/ios/FitRoom/App/Theme.swift：
- background #F2EFE8
- accentSoft #E2E8DD
- accent     #596B55

图形是「人形 + 上衣」极简剪影，纯矢量绘制，不含文字与纹理。
"""

from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "apps/ios/FitRoom/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

BG = "#F2EFE8"
SOFT = "#E2E8DD"
ACCENT = "#596B55"

S = 2  # 2x 超采样后缩到 1024，边缘抗锯齿
SIZE = 1024 * S


def p(x, y):
    return (x * S, y * S)


def main():
    img = Image.new("RGB", (SIZE, SIZE), BG)
    d = ImageDraw.Draw(img)

    # 中央浅绿圆衬底
    d.ellipse([p(132, 132), p(892, 892)], fill=SOFT)

    # 头部剪影
    d.ellipse([p(448, 216), p(576, 344)], fill=ACCENT)

    # 上衣剪影（圆领 + 短袖 + 收身下摆）
    shirt = [
        p(450, 408), p(376, 432), p(268, 512), p(326, 584),
        p(370, 558), p(370, 772), p(654, 772), p(654, 558),
        p(698, 584), p(756, 512), p(648, 432), p(574, 408),
    ]
    d.polygon(shirt, fill=ACCENT)

    # 挖出圆领（用衬底色，与头部留出间隙）
    d.ellipse([p(452, 388), p(572, 480)], fill=SOFT)

    out = img.resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGB")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    out.save(OUT, format="PNG", optimize=True)
    print(f"已生成 {OUT} ({out.size[0]}x{out.size[1]}, mode={out.mode})")


if __name__ == "__main__":
    main()
