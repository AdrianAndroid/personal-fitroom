#!/usr/bin/env python3
"""给测试设备注入完整的「测试数据」，并清空成品。

项目规则（见 CLAUDE.md）：自动化测试跑完后，App 不得是空库——
必须保留 1 个 8 方位人像 + 6 个槽位各 3 件单品 + 3 套搭配；成品可清空。

素材取自 test-assets/，只写进设备沙盒的 Application Support/Library/，
不进 App bundle，不破坏「包内零试衣素材」口径。

用法：
  python3 scripts/seed-test-data.py --out /tmp/fr-test-seed          # 只生成目录
  python3 scripts/seed-test-data.py --device <UDID>                 # 生成并注入真机
  python3 scripts/seed-test-data.py --simulator <UDID>              # 生成并注入模拟器
  python3 scripts/seed-test-data.py --device <UDID> --reinstall     # 卸载重装后注入（彻底清成品）
"""

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "test-assets"
BUNDLE_ID = "com.personal.fitroom.local"
DEFAULT_OUT = Path("/tmp/fr-test-seed")
MAX_EDGE = 1200

# 18 件目录，恰好每个槽位 3 件
CATALOG = [
    ("17-gray-tshirt-360", "top", "garment", "灰色圆领 T 恤", "360° 多视角"),
    ("06-vest-360", "top", "garment", "针织马甲", "360° 多视角"),
    ("18-dark-henley-360", "top", "garment", "深色亨利领上衣", "360° 多视角"),
    ("02-blue-jacket", "outerwear", "garment", "蓝色夹克", "正面 / 背面 / 细节"),
    ("09-green-hoodie", "outerwear", "garment", "绿色连帽卫衣", "正面 / 背面 / 细节"),
    ("10-olive-trench-coat", "outerwear", "garment", "橄榄绿风衣", "正面 / 背面 / 细节"),
    ("01-jeans", "bottom", "garment", "牛仔裤", "正面 / 背面"),
    ("07-tan-trousers", "bottom", "garment", "卡其长裤", "正面 / 背面 / 细节"),
    ("08-orange-shorts", "bottom", "garment", "橙色短裤", "正面 / 背面 / 细节"),
    ("03-sneakers", "shoes", "garment", "白色运动鞋", "多角度"),
    ("13-air-max-90", "shoes", "garment", "气垫跑鞋", "多角度"),
    ("14-dunk-low", "shoes", "garment", "低帮板鞋", "多角度"),
    ("04-leather-bag", "bag", "accessory", "皮质手提包", "正面 / 背面 / 细节"),
    ("15-brooklyn-bag", "bag", "accessory", "布鲁克林托特包", "正面 / 背面 / 细节"),
    ("16-swing-zip-bag", "bag", "accessory", "拉链单肩包", "正面 / 背面 / 细节"),
    ("05-sunglasses", "eyewear", "accessory", "方框太阳镜", "正面 / 侧面 / 细节"),
    ("11-aviator-sunglasses", "eyewear", "accessory", "飞行员墨镜", "正面 / 侧面 / 细节"),
    ("12-clubmaster-sunglasses", "eyewear", "accessory", "俱乐部太阳镜", "正面 / 侧面 / 细节"),
]

# 目录里的文件名（不含扩展名）→ TryOn2DViewAngle.fileName
ANGLE_MAP = {
    "front": "front",
    "back": "back",
    "three-quarter": "fr45",
    "front-oblique": "fl45",
    "side-a": "right",
    "side-b": "left",
    "outer-side": "right",
    "inner-side": "left",
    "back-oblique": "br45",
    "back-oblique-a": "br45",
    "back-oblique-b": "bl45",
}

# 人像：model-001 的 6 个精确方位；另外 2 个 45° 方位由 App 的 closestView 兜底
AVATAR_VIEWS = {
    "front": "03-front.png",
    "fl45": "02-three-quarter-left.png",
    "left": "01-left-side.png",
    "back": "04-back.png",
    "fr45": "05-three-quarter-right.png",
    "right": "06-right-side.png",
}

AVATAR_ID = "user:avatar-model-001"
CREATED_AT = "2026-12-27T15:00:00Z"

# 3 套预置搭配（覆盖「任务」入口的数据）
OUTFITS = [
    (
        "日常通勤",
        "11111111-1111-4111-8111-111111111111",
        {
            "top": "17-gray-tshirt-360",
            "outerwear": "10-olive-trench-coat",
            "bottom": "07-tan-trousers",
            "shoes": "03-sneakers",
            "bag": "04-leather-bag",
            "eyewear": "12-clubmaster-sunglasses",
        },
    ),
    (
        "周末休闲",
        "22222222-2222-4222-8222-222222222222",
        {
            "top": "18-dark-henley-360",
            "outerwear": "09-green-hoodie",
            "bottom": "01-jeans",
            "shoes": "14-dunk-low",
            "bag": "15-brooklyn-bag",
            "eyewear": "05-sunglasses",
        },
    ),
    (
        "街头运动",
        "33333333-3333-4333-8333-333333333333",
        {
            "top": "06-vest-360",
            "outerwear": "02-blue-jacket",
            "bottom": "08-orange-shorts",
            "shoes": "13-air-max-90",
            "bag": "16-swing-zip-bag",
            "eyewear": "11-aviator-sunglasses",
        },
    ),
]

DEFAULT_SELECTIONS = {
    "top": "17-gray-tshirt-360",
    "outerwear": "09-green-hoodie",
    "bottom": "01-jeans",
    "shoes": "03-sneakers",
    "bag": "04-leather-bag",
    "eyewear": "05-sunglasses",
}


def run(cmd, *, check=True):
    print("+", " ".join(str(c) for c in cmd), flush=True)
    return subprocess.run([str(c) for c in cmd], check=check, text=True, capture_output=True)


def mac_lan_ip():
    try:
        iface = run(["route", "-n", "get", "default"]).stdout
        name = [line.split(":", 1)[1].strip() for line in iface.splitlines() if "interface:" in line][0]
        return run(["ipconfig", "getifaddr", name]).stdout.strip()
    except Exception:
        return "127.0.0.1"


def save_jpeg(src: Path, dst: Path):
    dst.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(src) as im:
        im = im.convert("RGB")
        im.thumbnail((MAX_EDGE, MAX_EDGE), Image.Resampling.LANCZOS)
        im.save(dst, "JPEG", quality=86, optimize=True)


def write_item(root: Path, base: str, folder: str, item: dict, views: dict):
    """views: {angle_file_name: source_path}"""
    d = root / base / folder
    (d / "views").mkdir(parents=True, exist_ok=True)
    item["views"] = {angle: {"path": f"views/{angle}.jpg"} for angle in views}
    for angle, src in views.items():
        save_jpeg(src, d / "views" / f"{angle}.jpg")
    (d / "item.json").write_text(json.dumps(item, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def build_seed(out: Path):
    if out.exists():
        shutil.rmtree(out)
    lib = out / "Library/Application Support/Library"
    app = out / "Library/Application Support/FitRoom"
    lib.mkdir(parents=True)
    app.mkdir(parents=True)

    # 1) 人像：8 方位尽量齐（当前素材 6 个精确方位）
    avatar_views = {
        angle: ASSETS / "avatars/model-001/views" / name
        for angle, name in AVATAR_VIEWS.items()
    }
    write_item(lib, "avatars", "avatar-model-001", {
        "schemaVersion": 1,
        "id": AVATAR_ID,
        "source": "user",
        "kind": "avatar",
        "name": "测试人像",
        "detail": "来自 test-assets/avatars/model-001 的 6 方位真人图",
        "style": None,
        "colorID": None,
        "textureID": None,
        "createdAt": CREATED_AT,
    }, avatar_views)

    # 2) 18 件单品：6 个槽位各 3 件
    count = 0
    for folder, slot, kind, name, detail in CATALOG:
        src_dir = ASSETS / "garment-multiview" / folder
        views = {}
        for path in sorted(src_dir.glob("*.jpg")):
            angle = ANGLE_MAP.get(path.stem)
            if angle and angle not in views:
                views[angle] = path
        # 鞋类没有正视图，用 3/4 视角当主图
        if "front" not in views and "fr45" in views:
            views["front"] = views.pop("fr45")
        if "front" not in views:
            print(f"跳过 {folder}：缺 front.jpg", file=sys.stderr)
            continue
        write_item(lib, "items", folder, {
            "schemaVersion": 1,
            "id": f"user:{folder}",
            "source": "user",
            "kind": kind,
            "slot": slot,
            "name": name,
            "detail": detail,
            "style": None,
            "colorID": "paper",
            "textureID": None,
            "createdAt": CREATED_AT,
        }, views)
        count += 1

    profile = {
        "schemaVersion": 1,
        "heightCm": 170,
        "weightKg": 65,
        "waist": 0.75,
        "shoulder": 0,
    }
    camera = {"distance": 1.78, "pitch": 0.12, "yaw": 0}
    selections = {slot: {"assetID": asset, "colorID": "paper"} for slot, asset in DEFAULT_SELECTIONS.items()}

    snapshot = {
        "schemaVersion": 2,
        "draft": {
            "profile": profile,
            "selections": selections,
            "camera": camera,
            "currentOutfitID": None,
        },
        "outfits": [
            {
                "id": oid,
                "name": name,
                "profile": profile,
                "selections": {slot: {"assetID": asset, "colorID": "paper"} for slot, asset in picks.items()},
                "camera": camera,
                "updatedAt": CREATED_AT,
            }
            for name, oid, picks in OUTFITS
        ],
        # 成品可清空：每次测试数据恢复后首屏都是空成品态
        "results": [],
        "settings": {
            "defaultAngleRaw": "front",
            "avatarIDRaw": AVATAR_ID,
            "serviceBaseURLRaw": f"http://{mac_lan_ip()}:8787",
        },
    }
    (app / "fitroom-local-state.json").write_text(
        json.dumps(snapshot, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"已生成测试数据：1 人像 + {count} 单品 + {len(OUTFITS)} 套搭配，成品清空 → {out}")
    return out


def find_app(sdk: str):
    """sdk: iphoneos / iphonesimulator"""
    candidates = sorted(Path("/tmp").glob(f"fr-device-test/Build/Products/Debug-{sdk}/FitRoom.app"))
    candidates += sorted(Path("/tmp").glob(f"fr-test/Build/Products/Debug-{sdk}/FitRoom.app"))
    candidates += sorted(Path("/tmp").glob(f"fr-dd*/Build/Products/Debug-{sdk}/FitRoom.app"), reverse=True)
    for app in candidates:
        if app.is_dir():
            return app
    return None


def inject_device(udid: str, out: Path, reinstall: bool):
    app_path = find_app("iphoneos")
    # devicectl device install app 对已安装 App 是覆盖安装，保留沙盒数据
    if app_path:
        if reinstall:
            run(["xcrun", "devicectl", "device", "uninstall", "app", "--device", udid, BUNDLE_ID], check=False)
        install = run(["xcrun", "devicectl", "device", "install", "app", "--device", udid, app_path], check=False)
        if install.returncode != 0:
            print("警告：覆盖安装失败，尝试直接注入已有容器：", install.stderr.strip()[:300])
    elif not reinstall:
        print("提示：找不到已构建的 FitRoom.app，跳过安装，直接注入已有容器")

    def copy_to(src: Path, dst: str):
        run([
            "xcrun", "devicectl", "device", "copy", "to",
            "--device", udid,
            "--domain-type", "appDataContainer",
            "--domain-identifier", BUNDLE_ID,
            "--source", src,
            "--destination", dst,
        ])

    copy_to(out / "Library", "Library")
    copy_to(
        out / "Library/Application Support/FitRoom/fitroom-local-state.json",
        "Library/Application Support/FitRoom/fitroom-local-state.json",
    )
    print(f"已注入真机 {udid}：1 人像 + {len(CATALOG)} 单品 + {len(OUTFITS)} 套搭配，results=[]")


def inject_simulator(udid: str, out: Path, reinstall: bool):
    # 模拟器关机时 get_app_container 会报 405，先启动
    state = run(["xcrun", "simctl", "list", "devices", "available"], check=False).stdout
    if "Shutdown" in "\n".join(line for line in state.splitlines() if udid in line):
        run(["xcrun", "simctl", "boot", udid], check=False)
    container = run(["xcrun", "simctl", "get_app_container", udid, BUNDLE_ID, "data"], check=False)
    if container.returncode != 0 or not container.stdout.strip():
        app_path = find_app("iphonesimulator")
        if not app_path:
            raise SystemExit("模拟器未安装 FitRoom，且找不到已构建的 .app")
        run(["xcrun", "simctl", "install", udid, app_path])
        container = run(["xcrun", "simctl", "get_app_container", udid, BUNDLE_ID, "data"])

    data = Path(container.stdout.strip())
    app_support = data / "Library/Application Support"
    target_lib = app_support / "Library"
    target_app = app_support / "FitRoom"
    if reinstall and target_lib.exists():
        shutil.rmtree(target_lib)
    shutil.copytree(out / "Library/Application Support/Library", target_lib, dirs_exist_ok=True)
    target_app.mkdir(parents=True, exist_ok=True)
    shutil.copy2(out / "Library/Application Support/FitRoom/fitroom-local-state.json", target_app / "fitroom-local-state.json")
    # 模拟器上连成品目录与临时缓存一并清干净
    for stale in (target_app / "Results", data / "Library/Caches/tryon"):
        if stale.exists():
            shutil.rmtree(stale)
    print(f"已注入模拟器 {udid}：1 人像 + {len(CATALOG)} 单品 + {len(OUTFITS)} 套搭配，成品已清空")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--out", type=Path, default=DEFAULT_OUT, help="种子目录")
    p.add_argument("--device", help="真机 UDID（devicectl）")
    p.add_argument("--simulator", help="模拟器 UDID（simctl）")
    p.add_argument("--reinstall", action="store_true", help="卸载重装（真机彻底清成品磁盘文件）")
    args = p.parse_args()

    out = build_seed(args.out)
    if args.device:
        inject_device(args.device, out, args.reinstall)
    if args.simulator:
        inject_simulator(args.simulator, out, args.reinstall)
    return 0


if __name__ == "__main__":
    sys.exit(main())
