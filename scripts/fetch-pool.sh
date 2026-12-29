#!/usr/bin/env bash
#
# 拉取 2D 试穿图池（mock 出图服务用的成品图）
#
# 图池的 jpg 不进 git（tools/mock-tryon-api/pool/**/*.jpg 被 ignore），
# 二进制按 40 套一卷打包托管在 GitHub Release，本脚本负责下载 → sha256 校验 → 解压落位。
#
# 用法：
#   ./scripts/fetch-pool.sh              # 下载并解压到 tools/mock-tryon-api/pool/
#   ./scripts/fetch-pool.sh --check      # 只看现在本地有多少套，不下载
#   ./scripts/fetch-pool.sh --base URL   # 换镜像/本地源（默认从 release.json 里读 GitHub）
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIST="$ROOT/tools/mock-tryon-api/pool/release.json"
POOL="${FITROOM_POOL_DIR:-$ROOT/tools/mock-tryon-api/pool}"   # 可用环境变量指到临时目录做验证
CACHE="${FITROOM_POOL_CACHE:-$HOME/Library/Caches/fitroom-pool}"
ASSET_ROOT="${FITROOM_ASSET_ROOT:-$ROOT}"   # 测试时可用环境变量把解压根指到临时目录

base_override=""
mode="fetch"
while [ $# -gt 0 ]; do
  case "$1" in
    --check) mode="check"; shift ;;
    --base) base_override="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "未知参数：$1" >&2; exit 2 ;;
  esac
done

ready_count() {
  local n=0 d c
  for d in "$POOL"/F*/; do
    [ -d "$d" ] || continue
    c=$(find "$d" -maxdepth 1 -name '*.jpg' | wc -l | tr -d ' ')
    [ "$c" = "8" ] && n=$((n + 1))
  done
  echo "$n"
}

if [ ! -f "$LIST" ]; then
  echo "缺少清单：$LIST" >&2
  exit 1
fi

if [ "$mode" = "check" ]; then
  echo "本地已完整：$(ready_count) 套（$(ls "$POOL" | grep -c '^F' || true) 个目录）"
  exit 0
fi

mkdir -p "$CACHE" "$POOL"

py() { /usr/local/bin/python3 - "$@" 2>/dev/null || python3 - "$@"; }

# 清单 → 每行：文件名<TAB>sha256<TAB>套数
parts=$(py "$LIST" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for f in d["files"]:
    print("%s\t%s\t%s\t%s" % (f["name"], f["sha256"], f.get("sets") or f.get("dirs") or "", f.get("dest", "tools/mock-tryon-api/pool")))
PY
)
if [ -z "$parts" ]; then
  echo "清单解析失败：$LIST" >&2
  exit 1
fi

tag=$(py "$LIST" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print("%s/%s/%s" % (d["repo"], d["tag"], ""))
PY
)

base="${base_override:-}"
if [ -z "$base" ]; then
  base="https://github.com/${tag%/}/releases/download/pool-v1"
fi

fail_hint() {
  echo "" >&2
  echo "下载失败：$1" >&2
  echo "如果卡住或超时，先试代理再重跑：" >&2
  echo "  export https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890" >&2
  echo "  ./scripts/fetch-pool.sh" >&2
  echo "也可以 --base 指向你自己的镜像/本地目录。" >&2
}

tmp_ok=0
while IFS=$'\t' read -r name sha sets dest; do
  [ -z "$name" ] && continue
  cachefile="$CACHE/$name"
  if [ -f "$cachefile" ]; then
    if echo "$(shasum -a 256 "$cachefile" | awk '{print $1}')  $name" | grep -q "^${sha}"; then
      echo "缓存命中：$name"
    else
      echo "缓存校验失败，重新下载：$name"
      rm -f "$cachefile"
    fi
  fi
  if [ ! -f "$cachefile" ]; then
    echo "下载：${name}（${sets:-?} 套）"
    curl -fL --retry 3 --retry-delay 2 --connect-timeout 15 -C - \
      -o "$cachefile" "$base/$name" || { fail_hint "$name"; exit 1; }
  fi
  got=$(shasum -a 256 "$cachefile" | awk '{print $1}')
  if [ "$got" != "$sha" ]; then
    echo "sha256 不匹配：$name" >&2
    echo "  期望 $sha" >&2
    echo "  实际 $got" >&2
    rm -f "$cachefile"
    exit 1
  fi
  echo "校验通过：$name"
  target="$ASSET_ROOT/${dest:-tools/mock-tryon-api/pool}"
  mkdir -p "$target"
  unzip -q -o "$cachefile" -d "$target" || { echo "解压失败：$name" >&2; exit 1; }
  echo "解压到：${target#$ASSET_ROOT/}"
  tmp_ok=$((tmp_ok + 1))
done <<< "$parts"

echo ""
echo "完成：解压 $tmp_ok 卷，本地已完整 $(ready_count) 套"
echo "图池目录：$POOL"
