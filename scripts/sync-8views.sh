#!/usr/bin/env bash
#
# 把八方位试穿图同步进 App 资源目录。
#
#   assets/tryon2d-views/<套名>/*.jpg  →  apps/ios/FitRoom/Resources/TryOn2D/Views/<套名>/*.jpg
#
# 图片体积约 47MB，不进 git（见 .gitignore），靠本脚本落地；目录在工程里是 folder reference，
# 所以补图后不需要重跑 xcodegen。可重复执行，已存在的文件直接跳过。
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/assets/tryon2d-views"
DST="$ROOT/apps/ios/FitRoom/Resources/TryOn2D/Views"

if [ ! -d "$SRC" ]; then
  echo "error: 找不到 $SRC，先跑生成八方位图的那一轮任务" >&2
  exit 1
fi

mkdir -p "$DST"
copied=0
skipped=0

for dir in "$SRC"/*/; do
  [ -d "$dir" ] || continue
  name="$(basename "$dir")"
  mkdir -p "$DST/$name"
  for file in "$dir"*.jpg; do
    [ -e "$file" ] || continue
    target="$DST/$name/$(basename "$file")"
    if [ -f "$target" ]; then
      skipped=$((skipped + 1))
      continue
    fi
    cp -c "$file" "$target" 2>/dev/null || cp "$file" "$target"
    copied=$((copied + 1))
  done
done

sets=$(find "$DST" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')
images=$(find "$DST" -name '*.jpg' | wc -l | tr -d ' ')
echo "同步完成：新复制 $copied 张、已存在跳过 $skipped 张；当前 $sets 套 / $images 张"
