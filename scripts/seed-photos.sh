#!/usr/bin/env bash
# 把测试语料推进真机容器的 `Documents/SeedPhotos/`（模拟器则直接灌进相册），
# 供 App 的 `-fitroom.seed-photos` 启动参数把它们写进系统相册「FitRoom 测试」。
#
# 为什么经过容器中转：真机没有 `simctl addmedia` 那种「往相册塞图」的命令，
# 只能把文件推进 App 沙盒，再由 App 用 PHPhotoLibrary 写入相册。
# App 包里始终零素材（口径见 openspec/changes/app-no-bundled-assets）。
#
# 用法：
#   scripts/seed-photos.sh --all                 # 15 套正/背 + 人像，全推一遍（默认）
#   scripts/seed-photos.sh --pair 01-jeans       # 只推这一套（正面 + 背面）
#   scripts/seed-photos.sh --all --verify        # 推完逐张拉回比对 SHA-256
#   scripts/seed-photos.sh --simulator --all     # 模拟器：直接 simctl addmedia 进相册
#   scripts/seed-photos.sh --list                # 列出可用的套
#
# 环境变量：FITROOM_DEVICE_UUID / FITROOM_SIMULATOR_UDID
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
ASSETS="$REPO/test-assets/garment-multiview"
AVATAR_DIR="$REPO/test-assets/tryon"
DEVICE="${FITROOM_DEVICE_UUID:-C2D45033-0E97-5F3F-BD74-A0E97B808445}"
SIM="${FITROOM_SIMULATOR_UDID:-389C497D-FE38-4F10-A8B1-97F3B68601BB}"
BUNDLE="com.personal.fitroom.local"
MODE="all"
PAIR=""
VERIFY=0
USE_SIM=0

while [ $# -gt 0 ]; do
  case "$1" in
    --all) MODE="all"; shift ;;
    --pair) MODE="pair"; PAIR="${2:-}"; shift 2 ;;
    --list) MODE="list"; shift ;;
    --verify) VERIFY=1; shift ;;
    --simulator) USE_SIM=1; shift ;;
    -h|--help) sed -n '1,18p' "$0"; exit 0 ;;
    *) echo "未知参数 $1"; exit 2 ;;
  esac
done

pairs() {
  for dir in "$ASSETS"/*/; do
    name="$(basename "$dir")"
    [ -f "$dir/front.jpg" ] && echo "$name"
  done | sort
}

if [ "$MODE" = "list" ]; then
  pairs
  exit 0
fi

if [ "$MODE" = "pair" ] && [ -z "$PAIR" ]; then
  echo "--pair 要给套名，例如 01-jeans（先 --list 看有哪些）"; exit 2
fi

files_for() {
  local name="$1"
  [ -f "$ASSETS/$name/front.jpg" ] && echo "$ASSETS/$name/front.jpg"
  [ -f "$ASSETS/$name/back.jpg" ] && echo "$ASSETS/$name/back.jpg"
}

targets() {
  if [ "$MODE" = "pair" ]; then
    files_for "$PAIR"
  else
    pairs | while read -r name; do files_for "$name"; done
    for avatar in "$AVATAR_DIR/model-front.png" "$AVATAR_DIR/model-front-white.png"; do
      [ -f "$avatar" ] && echo "$avatar"
    done
  fi
}

# ---------------------------------------------------------------- 模拟器：直接进相册
if [ "$USE_SIM" = "1" ]; then
  count=0
  while IFS= read -r f; do
    [ -z "${f:-}" ] && continue
    xcrun simctl addmedia "$SIM" "$f" || { echo "灌图失败：$f"; exit 1; }
    count=$((count+1))
  done < <(targets)
  echo "模拟器相册已灌入 $count 张（${SIM}）"
  exit 0
fi

# ---------------------------------------------------------------- 真机：判断 App 装着没
if ! xcrun devicectl device info files --device "$DEVICE" --domain-type appDataContainer \
  --domain-identifier "$BUNDLE" >/dev/null 2>&1; then
  echo "真机上没有装 FitRoom（或设备没解锁/没连线），先跑一次安装"
  exit 1
fi

pushed=0
failed=0
while IFS= read -r f; do
  [ -z "${f:-}" ] && continue
  base="$(basename "$f")"
  dir="$(basename "$(dirname "$f")")"
  case "$dir" in
    tryon) remote="Documents/SeedPhotos/90-$base" ;;
    *)     remote="Documents/SeedPhotos/${dir}_${base}" ;;
  esac
  if xcrun devicectl device copy to --device "$DEVICE" --domain-type appDataContainer \
    --domain-identifier "$BUNDLE" --source "$f" --destination "$remote" >/dev/null 2>&1; then
    pushed=$((pushed+1))
    if [ "$VERIFY" = "1" ]; then
      local_copy="$(mktemp)"
      if xcrun devicectl device copy from --device "$DEVICE" --domain-type appDataContainer \
        --domain-identifier "$BUNDLE" --source "$remote" --destination "$local_copy" >/dev/null 2>&1; then
        a="$(shasum -a 256 "$f" | cut -d' ' -f1)"
        b="$(shasum -a 256 "$local_copy" | cut -d' ' -f1)"
        if [ "$a" = "$b" ]; then
          echo "OK   $remote"
        else
          echo "MISMATCH ${remote}（推上去的和源文件不一致）"; failed=$((failed+1))
        fi
      else
        echo "READBACK-FAIL $remote"; failed=$((failed+1))
      fi
      rm -f "$local_copy"
    fi
  else
    echo "PUSH-FAIL $f"; failed=$((failed+1))
  fi
done < <(targets)

echo "已推 $pushed 张到 Documents/SeedPhotos（失败 ${failed}）"
[ "$failed" = "0" ] || exit 1
echo "下一步：启动 App 时带 -fitroom.seed-photos，它会把图写进相册「FitRoom 测试」"
