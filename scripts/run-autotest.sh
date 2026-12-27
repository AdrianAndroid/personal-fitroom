#!/usr/bin/env bash
# 自动化测试统一入口：跑完测试后自动保留完整测试数据、清空成品（见 CLAUDE.md）。
#
# 用法：
#   ./scripts/run-autotest.sh                    # 服务端契约 + 模拟器 + 真机，结束后恢复测试数据
#   ./scripts/run-autotest.sh --simulator-only   # 只跑模拟器
#   ./scripts/run-autotest.sh --device-only      # 只跑真机
#   ./scripts/run-autotest.sh --reinstall        # 恢复数据时卸载重装（彻底清成品磁盘文件）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SIM_ONLY=0
DEV_ONLY=0
REINSTALL=0
for arg in "$@"; do
  case "$arg" in
    --simulator-only) SIM_ONLY=1 ;;
    --device-only) DEV_ONLY=1 ;;
    --reinstall) REINSTALL=1 ;;
    *) echo "未知参数: $arg" >&2; exit 2 ;;
  esac
done

# 自动发现设备，允许用 SIM_UDID / DEVICE_UDID 环境变量覆盖
SIM_UDID="${SIM_UDID:-$(xcrun simctl list devices available | grep -o '389C497D-FE38-4F10-A8B1-97F3B68601BB' | head -1 || true)}"
DEV_UDID="${DEVICE_UDID:-$(xcrun devicectl list devices | awk '/available \(paired\)/ {print $3}' | head -1 || true)}"
DEV_NAME_ID="$(xcodebuild -showdestinations -project apps/ios/FitRoom.xcodeproj -scheme FitRoom 2>/dev/null \
  | grep -o 'platform:iOS, arch:arm64, id:[0-9A-F-]*' | head -1 | awk -F'id:' '{print $2}' || true)"

echo "设备：SIM=$SIM_UDID DEV=$DEV_UDID DEST=$DEV_NAME_ID"

SEED_ARGS=()
[[ -n "$SIM_UDID" && "$DEV_ONLY" -eq 0 ]] && SEED_ARGS+=(--simulator "$SIM_UDID")
[[ -n "$DEV_UDID" && "$SIM_ONLY" -eq 0 ]] && SEED_ARGS+=(--device "$DEV_UDID")
[[ "$REINSTALL" -eq 1 ]] && SEED_ARGS+=(--reinstall)

restore_data() {
  local status=$?
  echo "=== 测试结束（exit=${status}），恢复测试数据并清空成品 ==="
  if [[ -n "${SEED_ARGS[0]-}" ]]; then
    python3 scripts/seed-test-data.py "${SEED_ARGS[@]}" || echo "警告：测试数据恢复失败" >&2
  else
    echo "未检测到可用设备，仅生成种子目录"
    python3 scripts/seed-test-data.py
  fi
  return "${status}"
}
trap restore_data EXIT

echo "=== 1. 服务端契约测试 ==="
./scripts/test-mock-api.sh

if [[ "$DEV_ONLY" -eq 0 && -n "$SIM_UDID" ]]; then
  echo "=== 2. 模拟器测试 ($SIM_UDID) ==="
  xcodebuild test -project apps/ios/FitRoom.xcodeproj -scheme FitRoom \
    -destination "platform=iOS Simulator,id=$SIM_UDID" \
    -derivedDataPath /tmp/fr-test CODE_SIGNING_ALLOWED=NO \
    OTHER_SWIFT_FLAGS="-disable-sandbox" 2>&1 | tee /tmp/fr-autotest-sim.log \
    | { grep -E "Executed [0-9]+ tests|TEST SUCCEEDED|TEST FAILED|error:" || true; } | tail -15
fi

if [[ "$SIM_ONLY" -eq 0 && -n "$DEV_UDID" && -n "$DEV_NAME_ID" ]]; then
  echo "=== 3. 真机测试 ($DEV_UDID) ==="
  xcodebuild test -project apps/ios/FitRoom.xcodeproj -scheme FitRoom \
    -destination "platform=iOS,id=$DEV_NAME_ID" \
    -derivedDataPath /tmp/fr-device-test \
    OTHER_SWIFT_FLAGS="-disable-sandbox" 2>&1 | tee /tmp/fr-autotest-device.log \
    | { grep -E "Executed [0-9]+ tests|TEST SUCCEEDED|TEST FAILED|error:" || true; } | tail -15
fi
