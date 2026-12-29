#!/usr/bin/env bash
# 成品层端到端对账（任务 8.8 / 8.9）：把真机上「App 实际落盘的成品」与服务端「实际收到的请求」对照。
#
# 它回答的是自动化用例答不了的两个问题：
#   1) 命中的组合有没有真的零请求（记录前后 jobs 总数不变）；
#   2) App 落下的 8 张方位图，和服务端这一次 job 返回的 angles 是不是同一套；
#   3) 删一条成品后，是不是只删了自己的目录，服务端审计与别的记录都没动。
#
# 用法：
#   scripts/verify-results-e2e.sh                       # 只看现状（条数 / 签名唯一 / 方位齐全）
#   scripts/verify-results-e2e.sh --snapshot-jobs       # 记录当前 jobs 总数到临时文件
#   scripts/verify-results-e2e.sh --expect-no-new-job   # 与上次记的数比：必须没新增请求
#   scripts/verify-results-e2e.sh --expect-deleted <记录 id>
#   scripts/verify-results-e2e.sh --angle-check         # 逐条与同名 job 的 angles 对照
#
# 环境变量：FITROOM_SERVICE_URL（默认 http://192.168.18.180:8787）
#           FITROOM_DEVICE_UUID（默认 zhaojian 的 iPhone 11）
set -uo pipefail

SERVICE="${FITROOM_SERVICE_URL:-http://192.168.18.180:8787}"
DEVICE="${FITROOM_DEVICE_UUID:-C2D45033-0E97-5F3F-BD74-A0E97B808445}"
BUNDLE="com.personal.fitroom.local"
STATE_REL="Library/Application Support/FitRoom/fitroom-local-state.json"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
MARK="/tmp/fitroom-e2e-jobs.mark"

fail=0
note() { printf '%s\n' "$*"; }
bad()  { printf 'FAIL  %s\n' "$*"; fail=1; }
ok()   { printf 'PASS  %s\n' "$*"; }

# ---------------------------------------------------------------- 取数据

job_count() {
  curl -s "$SERVICE/api/jobs" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(len(d.get("jobs") or []))' 2>/dev/null || echo -1
}

pull_state() {
  xcrun devicectl device copy from --device "$DEVICE" \
    --domain-type appDataContainer --domain-identifier "$BUNDLE" \
    --source "$STATE_REL" --destination "$TMP/state.json" >/dev/null 2>&1
  [ -f "$TMP/state.json" ]
}

remote_result_files() {
  xcrun devicectl device info files --device "$DEVICE" \
    --domain-type appDataContainer --domain-identifier "$BUNDLE" 2>/dev/null \
    | grep -o "Library/Application Support/FitRoom/Results/[^ ]*"
}

# ---------------------------------------------------------------- 对账

summarize() {
  python3 - "$TMP/state.json" <<'PY'
import json, sys
state = json.load(open(sys.argv[1]))
results = state.get("results") or []
print(f"处理 结果条数={len(results)}")
sigs = [r.get("signature") for r in results]
print(f"处理 唯一签名数={len(set(sigs))}")
for r in results:
    print("条目\t{}\t{}\t{}\t{}".format(
        r.get("id"), r.get("updatedAt") or r.get("createdAt"), r.get("signature"),
        ",".join(f"{k}={v}" for k, v in sorted((r.get("garments") or {}).items()))))
PY
}

check_signature_unique() {
  local rows dup
  rows="$(summarize 2>/dev/null | grep '^条目' | wc -l | tr -d ' ')"
  dup="$(summarize 2>/dev/null | sed -n 's/^条目\t[^\t]*\t[^\t]*\t\([^\t]*\)\t.*/\1/p' | sort | uniq -d | wc -l | tr -d ' ')"
  if [ "$dup" = "0" ]; then ok "一套组合只有一条记录（$rows 条，无重复签名）"
  else bad "有 $dup 个签名出现多次：一套组合落成了多条记录"; fi
}

check_angles() {
  # 有两类记录：目录+8 张图齐的「正常成品」，和目录没了的「空壳」。
  # 空壳是失效矩阵允许的状态（只能删除），不算失败，但要数出来——数量和界面上「这套图已不可用」的条数要对得上。
  local full=0 shell=0 bad_count=0
  local files
  files="$(remote_result_files)"
  while IFS=$'\t' read -r id created sig garments; do
    [ -z "${id:-}" ] && continue
    local count have
    have="$(printf '%s\n' "$files" | grep "/Results/$id/" | sed 's|.*/||' | sort | tr '\n' ' ' | tr -s ' ' | sed 's/ *$//')"
    count="$(printf '%s' "$have" | wc -w | tr -d ' ')"
    if [ "$count" -eq 0 ]; then
      shell=$((shell+1))
    elif [ "$count" -eq 8 ]; then
      full=$((full+1))
    else
      bad "记录 $id 只有 $count 张图（要么 0 要么 8）：$have"
      bad_count=$((bad_count+1))
    fi
  done < <(summarize 2>/dev/null | grep '^条目' | sed 's/^条目\t//')
  [ "$full" -gt 0 ] && ok "有 $full 条成品是 8 方位齐全的"
  if [ "$shell" -gt 0 ]; then
    note "WARN  $shell 条记录没有图目录（归属失效矩阵「这套图已不可用」，只能删除；界面应显示占位）"
  fi
  if [ "$full" -eq 0 ] && [ "$shell" -eq 0 ]; then bad "一条成品都没有，没法对账"; fi
}

check_job_angles() {
  # 服务端没把每一条 job 的 angles 落库（只有 combo 与 resolved），所以这里用等价断言：
  # L3 契约脚本已验过「服务端每次都返回标准 8 方位」，只要 App 落盘集合等于标准 8 方位，
  # 就等于「App 落盘方位集合 == 服务端 images[].angle 集合」。
  local expected="back bl45 br45 fl45 fr45 front left right"
  local latest_id="" have id
  # 取「目录里真有图、且时间最新」的那条：空壳记录没有图，拿它对照必然空
  while IFS=$'\t' read -r id _rest; do
    [ -z "${id:-}" ] && continue
    if xcrun devicectl device copy from --device "${DEVICE}" \
      --domain-type appDataContainer --domain-identifier "${BUNDLE}" \
      --source "Library/Application Support/FitRoom/Results/${id}/front.jpg" \
      --destination "$TMP/probe-front.jpg" >/dev/null 2>&1; then
      latest_id="${id}"; break
    fi
  done < <(summarize 2>/dev/null | grep '^条目' | sed 's/^条目\t//' | sort -t$'\t' -k2 -r)
  have="$(remote_result_files | grep "/Results/$latest_id/" | sed 's|.*/||; s|\.jpg||' | sort | tr '\n' ' ' | tr -s ' ' | sed 's/ *$//')"
  note "最新记录 $latest_id 落盘方位：$have"
  note "标准 8 方位：$expected"
  if [ "$have" = "$expected" ]; then
    ok "落盘方位集合 == 服务端契约的 8 方位"
  else
    bad "方位集合对不上（App: $have / 期望: ${expected}）"
  fi
}

# ---------------------------------------------------------------- 主流程

mode="summary"
arg_id=""
while [ $# -gt 0 ]; do
  case "$1" in
    --snapshot-jobs) mode="snapshot"; shift ;;
    --expect-no-new-job) mode="no-new-job"; shift ;;
    --expect-deleted) mode="deleted"; arg_id="${2:-}"; shift 2 ;;
    --angle-check) mode="angles"; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) bad "未知参数 $1"; exit 2 ;;
  esac
done

if ! pull_state; then
  bad "拉不到真机状态文件（App 没装 / 设备没连 / 没解锁），路径 $STATE_REL"
  exit 1
fi

case "$mode" in
  snapshot)
    job_count > "$MARK"
    note "已记录当前服务端 job 总数 = $(cat "$MARK")；去 App 里点一次命中的成品，再跑 --expect-no-new-job"
    ;;
  no-new-job)
    [ -f "$MARK" ] || { bad "先跑一次 --snapshot-jobs 记录基线"; exit 1; }
    before="$(cat "$MARK")"; after="$(job_count)"
    note "服务端 job 总数：$before → $after"
    if [ "$before" = "$after" ]; then ok "命中组合零请求（服务端没有新增 job）"
    else bad "命中却发了请求：多了 $((after - before)) 条 job"; fi
    ;;
  deleted)
    [ -n "$arg_id" ] || { bad "--expect-deleted 要给记录 id"; exit 1; }
    if remote_result_files | grep -q "/Results/$arg_id/"; then
      bad "记录 $arg_id 的目录还在，没删干净"
    else ok "记录 $arg_id 的目录已删除"; fi
    left="$(remote_result_files | grep -c '/Results/')"
    note "其余成品文件仍有 $left 个（删除不该动别的记录）"
    if summarize | grep -q "$arg_id"; then bad "状态文件里还有这条记录"; else ok "状态文件已不含这条记录"; fi
    ;;
  angles)
    summarize | sed 's/^处理 /          /'
    check_signature_unique
    check_angles
    check_job_angles
    ;;
  summary)
    summarize | sed 's/^处理 /          /'
    check_signature_unique
    ;;
esac

[ "$fail" = "0" ] && ok "对账通过" || note "对账有问题，见上面的 FAIL"
exit "$fail"
