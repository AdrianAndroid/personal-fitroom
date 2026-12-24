#!/usr/bin/env python3
"""
硅基流动 Qwen-Image-Edit-2509 虚拟试衣验证脚本

用法:
    export SILICONFLOW_API_KEY=sk-xxxx
    python3 tools/tryon_siliconflow.py \
        --person test-assets/tryon/model-front.png \
        --garment test-assets/tryon/hoodie-pink-1024.png \
        --out test-assets/tryon/result-01.png

说明:
    - Qwen/Qwen-Image-Edit-2509 支持 image / image2 / image3 三张输入图
    - 2509 与 Edit 均不支持 image_size 字段，输出尺寸跟随输入图
    - 返回的图片 URL 有效期仅 1 小时，脚本会立刻下载到本地
"""
import argparse
import base64
import json
import os
import pathlib
import sys
import urllib.error
import urllib.request

API_URL = "https://api.siliconflow.cn/v1/images/generations"

DEFAULT_PROMPT = (
    "将图1中人物的上装替换为图2中的浅粉色连帽拉链卫衣。"
    "卫衣自然地穿在人物身上，合身且贴合身体轮廓，保留卫衣的帽子、金属拉链、口袋和罗纹袖口等细节。"
    "人物面部、发型、身材比例、站姿、手臂位置和纯白背景完全保持不变，不要改变人物长相和肤色。"
    "真实照片质感，柔和影棚光，布料褶皱和针织纹理清晰，不要出现悬空或穿模。"
)


def to_data_url(path: str) -> str:
    """把本地图片转成 base64 data URL，免去图床步骤。"""
    p = pathlib.Path(path)
    if not p.exists():
        sys.exit(f"文件不存在: {path}")
    suffix = p.suffix.lower().lstrip(".")
    mime = {"jpg": "jpeg", "jpeg": "jpeg", "png": "png", "webp": "webp"}.get(suffix, "png")
    return f"data:image/{mime};base64," + base64.b64encode(p.read_bytes()).decode()


def main() -> None:
    ap = argparse.ArgumentParser(description="Qwen-Image-Edit 虚拟试衣")
    ap.add_argument("--person", required=True, help="人物图路径")
    ap.add_argument("--garment", required=True, help="服装图路径")
    ap.add_argument("--prompt", default=DEFAULT_PROMPT)
    ap.add_argument("--model", default="Qwen/Qwen-Image-Edit-2509")
    ap.add_argument("--api-key", default=None, help="不传则读环境变量 SILICONFLOW_API_KEY")
    ap.add_argument("--out", default="test-assets/tryon/result.png")
    args = ap.parse_args()

    key = args.api_key or os.environ.get("SILICONFLOW_API_KEY")
    if not key:
        sys.exit("缺少 API Key：请设置环境变量 SILICONFLOW_API_KEY 或传 --api-key")

    payload = {
        "model": args.model,
        "prompt": args.prompt,
        "image": to_data_url(args.person),
        "image2": to_data_url(args.garment),
    }

    print(f"模型: {args.model}")
    print(f"人物: {args.person} ({pathlib.Path(args.person).stat().st_size // 1024} KB)")
    print(f"服装: {args.garment} ({pathlib.Path(args.garment).stat().st_size // 1024} KB)")
    print("请求中，通常 20-60 秒...")

    req = urllib.request.Request(
        API_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        },
        method="POST",
    )

    try:
        with urllib.request.urlopen(req, timeout=300) as resp:
            body = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        print(f"HTTP {e.code}", file=sys.stderr)
        print(e.read().decode("utf-8", errors="replace"), file=sys.stderr)
        sys.exit(1)
    except Exception as e:  # noqa: BLE001
        print(f"请求失败: {e}", file=sys.stderr)
        sys.exit(1)

    try:
        url = body["images"][0]["url"]
    except (KeyError, IndexError):
        print("响应格式异常:", json.dumps(body, ensure_ascii=False, indent=2), file=sys.stderr)
        sys.exit(1)

    print(f"seed: {body.get('seed')}  耗时: {body.get('timings')}")
    print(f"临时 URL: {url}")

    out = pathlib.Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    urllib.request.urlretrieve(url, out)  # URL 仅 1 小时有效，立即下载
    print(f"已保存: {out}  ({out.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
