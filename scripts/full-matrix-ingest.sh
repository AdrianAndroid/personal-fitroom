#!/usr/bin/env bash
# 把一套 5 张生成图落盘，补齐 3 张镜像，更新队列状态并记台账。
#
# 用法：
#   ./scripts/full-matrix-ingest.sh <group-id> <front-url> <fl45-url> <left-url> <back-url> <bl45-url>
# 例：
#   ./scripts/full-matrix-ingest.sh full-gt-jn-af1-tabby26-wayfarer \
#     https://aka.doubaocdn.com/s/aaa https://aka.doubaocdn.com/s/bbb \
#     https://aka.doubaocdn.com/s/ccc https://aka.doubaocdn.com/s/ddd \
#     https://aka.doubaocdn.com/s/eee
set -euo pipefail

if [ "$#" -ne 6 ]; then
  echo "用法: $0 <group-id> <front-url> <fl45-url> <left-url> <back-url> <bl45-url>" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GID="$1"; FRONT="$2"; FL45="$3"; LEFT="$4"; BACK="$5"; BL45="$6"

# 目录按编号命名：<code>__<组合短名>
DIR="$(python3 - "$ROOT" "$GID" <<'PY'
import json, os, sys
root, gid = sys.argv[1], sys.argv[2]
q = json.load(open(os.path.join(root, "tools", "mock-tryon-api", "pool", "queue.json"), encoding="utf-8"))
for g in q["groups"]:
    if g["id"] == gid or g["code"] == gid:
        print(os.path.join(root, "tools", "mock-tryon-api", "pool", g["dir"]))
        break
else:
    raise SystemExit("队列里没有这个组合: " + gid)
PY
)"
mkdir -p "$DIR"

download() { # url out
  local url="$1" out="$2" tmp
  tmp="$(mktemp /tmp/fm.XXXXXX)"
  curl -sSL -A "Mozilla/5.0" "$url" -o "$tmp"
  local size
  size=$(stat -f%z "$tmp" 2>/dev/null || stat -c%s "$tmp")
  if [ "$size" -lt 5000 ]; then
    echo "FAIL 下载不完整: $url ($size bytes)" >&2
    rm -f "$tmp"; exit 1
  fi
  sips -s format jpeg -s formatOptions 90 "$tmp" --out "$out" >/dev/null
  rm -f "$tmp"
}

download "$FRONT" "$DIR/front.jpg"
download "$FL45"  "$DIR/fl45.jpg"
download "$LEFT"  "$DIR/left.jpg"
download "$BACK"  "$DIR/back.jpg"
download "$BL45"  "$DIR/bl45.jpg"

# 右侧三面用水平镜像补，零额度
sips -f horizontal "$DIR/fl45.jpg" --out "$DIR/fr45.jpg"  >/dev/null
sips -f horizontal "$DIR/left.jpg" --out "$DIR/right.jpg" >/dev/null
sips -f horizontal "$DIR/bl45.jpg" --out "$DIR/br45.jpg"  >/dev/null

missing=0
for a in front fr45 right br45 back bl45 left fl45; do
  [ -s "$DIR/$a.jpg" ] || { echo "FAIL 缺 $a.jpg" >&2; missing=1; }
done
[ "$missing" -eq 0 ] || exit 1

# 更新队列状态
python3 - "$ROOT" "$GID" <<'PY'
import json, sys, os, datetime
root, gid = sys.argv[1], sys.argv[2]
qp = os.path.join(root, "tools", "mock-tryon-api", "pool", "queue.json")
q = json.load(open(qp, encoding="utf-8"))
hit = 0
for g in q["groups"]:
    if g["id"] == gid or g["code"] == gid:
        g["status"] = "done"
        g["finished_at"] = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
        hit += 1
if not hit:
    raise SystemExit("队列里没有这个组合: " + gid)
json.dump(q, open(qp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
done = sum(1 for g in q["groups"] if g["status"] == "done")
pending = sum(1 for g in q["groups"] if g["status"] == "pending")
print("队列: done={} pending={}".format(done, pending))
PY

# 台账一行
LEDGER="$ROOT/tools/mock-tryon-api/pool/ledger.md"
if [ -f "$LEDGER" ]; then
  printf '| %s | %s | 8 张 |\n' "$(date '+%m-%d %H:%M')" "$GID" >> "$LEDGER"
fi

echo "OK $GID -> ${DIR#$ROOT/} （8 张）"
