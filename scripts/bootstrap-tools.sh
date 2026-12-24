#!/usr/bin/env bash
#
# 准备构建工具：把 XcodeGen 装到 tools/xcodegen/，不依赖 brew，不需要 sudo。
#
# 用法：
#   ./scripts/bootstrap-tools.sh
#   XCODEGEN_VERSION=2.49.1 ./scripts/bootstrap-tools.sh   # 指定版本
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${XCODEGEN_VERSION:-2.49.1}"
DIST="$ROOT/tools/xcodegen"
BIN="$DIST/bin/xcodegen"

if [ -x "$BIN" ]; then
  echo "XcodeGen 已就绪：$("$BIN" --version 2>/dev/null || echo "$VERSION")"
  exit 0
fi

URL="https://github.com/yonaskolb/XcodeGen/releases/download/${VERSION}/xcodegen.zip"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/xcodegen.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

attempt() {
  curl --fail --location --connect-timeout 10 --speed-limit 1024 --speed-time 30 \
       --retry 2 --retry-delay 2 --silent --show-error \
       --output "$TMP/xcodegen.zip" "$@" 2>/dev/null
}

echo "下载 XcodeGen ${VERSION} ..."
ok=1
if attempt "$URL"; then
  ok=0
else
  rm -f "$TMP/xcodegen.zip"
  for mirror in "https://gh-proxy.com/" "https://ghproxy.net/"; do
    if attempt "${mirror}${URL}"; then ok=0; break; fi
    rm -f "$TMP/xcodegen.zip"
  done
fi

if [ "$ok" -ne 0 ] && command -v scutil >/dev/null 2>&1; then
  proxy="$(scutil --proxy 2>/dev/null | awk '/HTTPSProxy[[:space:]]*:/ {print $3; exit}')"
  port="$(scutil --proxy 2>/dev/null | awk '/HTTPSPort[[:space:]]*:/ {print $3; exit}')"
  if [ -n "$proxy" ] && [ -n "$port" ]; then
    echo "直连与镜像均失败，改用系统代理 ${proxy}:${port} ..."
    if attempt --proxy "http://${proxy}:${port}" "$URL"; then ok=0; fi
  fi
fi

if [ "$ok" -ne 0 ] || [ ! -s "$TMP/xcodegen.zip" ]; then
  {
    echo "⛔ 下载失败，所有通道都不可用。"
    echo "   手动下载：$URL"
    echo "   解压后把 xcodegen 目录放到：$DIST"
  } >&2
  exit 1
fi

mkdir -p "$ROOT/tools"
rm -rf "$DIST"
unzip -q -o "$TMP/xcodegen.zip" -d "$TMP/unpacked"
if [ ! -d "$TMP/unpacked/xcodegen" ]; then
  echo "⛔ 压缩包结构异常，未找到 xcodegen 目录" >&2
  exit 1
fi
mv "$TMP/unpacked/xcodegen" "$DIST"
chmod +x "$BIN"
xattr -d com.apple.quarantine "$BIN" 2>/dev/null || true

echo "已安装到 ${DIST#"$ROOT"/}：$("$BIN" --version)"
