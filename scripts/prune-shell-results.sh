#!/usr/bin/env bash
# 清掉「没有图目录」的成品空壳记录（dry-run 默认，--apply 才真删）。
#
# 为什么要有这个：失效矩阵里「目录与素材都没了」的记录只能删除、界面显示占位；
# 开发期反复改落盘路径 + 早期 `-fitroom.reset` 误清主库，留下过一批只剩记录的壳子，
# 列表里全是灰占位，看着像功能坏了。它们是无效数据（图已不存在、无法恢复），
# 但产品口径是「不自动删」，所以清理必须由人显式跑这个脚本。
#
# 用法：
#   scripts/prune-shell-results.sh                 # 只看会删哪些
#   scripts/prune-shell-results.sh --apply         # 真删（先备份状态文件到 /tmp）
#   scripts/prune-shell-results.sh --library uitests   # 作用于 UI 测试库
set -uo pipefail

DEVICE="${FITROOM_DEVICE_UUID:-C2D45033-0E97-5F3F-BD74-A0E97B808445}"
BUNDLE="com.personal.fitroom.local"
LIBRARY="main"
APPLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1; shift ;;
    --library) LIBRARY="${2:-main}"; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "未知参数 $1"; exit 2 ;;
  esac
done

if [ "$LIBRARY" = "uitests" ]; then
  STATE_REL="Library/Application Support/FitRoomUITests/fitroom-local-state.json"
else
  STATE_REL="Library/Application Support/FitRoom/fitroom-local-state.json"
fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "作用库：${LIBRARY}（${STATE_REL}）"
xcrun devicectl device copy from --device "$DEVICE" --domain-type appDataContainer \
  --domain-identifier "$BUNDLE" --source "$STATE_REL" --destination "$TMP/state.json" >/dev/null 2>&1 \
  || { echo "拉不到状态文件：App 没装或设备未解锁"; exit 1; }
cp "$TMP/state.json" "/tmp/fitroom-state-backup-$(date +%H%M%S).json"

python3 - "$TMP/state.json" <<'PY' > "$TMP/ids.txt"
import json, sys
d = json.load(open(sys.argv[1]))
for r in d.get("results") or []:
    print(r["id"])
PY

shells="$TMP/shells.txt"; : > "$shells"
total=0; kept=0
while read -r id; do
  total=$((total+1))
  if xcrun devicectl device copy from --device "$DEVICE" --domain-type appDataContainer \
    --domain-identifier "$BUNDLE" \
    --source "Library/Application Support/FitRoom/Results/$id/front.jpg" \
    --destination "$TMP/probe.jpg" >/dev/null 2>&1; then
    kept=$((kept+1))
  else
    echo "$id" >> "$shells"
  fi
done < "$TMP/ids.txt"

n=$(wc -l < "$shells" | tr -d ' ')
echo "记录 $total 条：有图 $kept 条，空壳 $n 条"
if [ "$n" = "0" ]; then echo "没有要清的"; exit 0; fi

python3 - "$TMP/state.json" "$shells" "$TMP/state-new.json" <<'PY'
import json, sys
state = json.load(open(sys.argv[1]))
drop = {l.strip() for l in open(sys.argv[2]) if l.strip()}
state["results"] = [r for r in state.get("results") or [] if r["id"] not in drop]
json.dump(state, open(sys.argv[3], "w"), ensure_ascii=False)
print("清理后记录数", len(state["results"]))
PY

if [ "$APPLY" = "0" ]; then
  echo "dry-run：以上 $n 条会被删。确认后加 --apply 执行（状态已备份到 /tmp）"
  exit 0
fi

xcrun devicectl device process terminate --device "$DEVICE" --bundle-id "$BUNDLE" >/dev/null 2>&1
xcrun devicectl device copy to --device "$DEVICE" --domain-type appDataContainer \
  --domain-identifier "$BUNDLE" --source "$TMP/state-new.json" --destination "$STATE_REL" >/dev/null 2>&1 \
  || { echo "推回状态失败"; exit 1; }
echo "已清理 $n 条空壳记录（图目录本来就不存在，没有可删的文件）"
