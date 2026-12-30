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

# 相册面板用例（PhotoPickerRealPanelTests / SeedPhotoInstallTests / SeedAlbumCleanupTests）要真实相册里有照片：
# 模拟器走 `simctl addmedia`，真机走容器推图再带 `-fitroom.seed-photos` 启动一次 App 灌进「FitRoom 测试」相册
seed_photo_library() {
  bash scripts/seed-photos.sh --all >/dev/null 2>&1 || echo "警告：真机容器推图失败" >&2
  if [[ -n "$DEV_UDID" && "$SIM_ONLY" -eq 0 ]]; then
    xcrun devicectl device process launch --device "$DEV_UDID" com.personal.fitroom.local \
      -- -fitroom.seed-photos >/dev/null 2>&1 || true
    sleep 20
  fi
  if [[ -n "$SIM_UDID" && "$DEV_ONLY" -eq 0 ]]; then
    bash scripts/seed-photos.sh --simulator "$SIM_UDID" >/dev/null 2>&1 || echo "警告：模拟器相册灌图失败" >&2
  fi
}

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

echo "=== 0/3 相册语料（真实面板用例的前提） ==="
seed_photo_library

echo "=== 1/3 服务端契约测试（L3） ==="
overall=0
if ./scripts/test-mock-api.sh > /tmp/fr-autotest-contract.log 2>&1; then
  tail -2 /tmp/fr-autotest-contract.log
else
  overall=1
  echo "!! 契约测试失败："
  grep -E "FAIL|失败|error" /tmp/fr-autotest-contract.log | head -20 | sed 's/^/   /' || true
  echo "   完整日志：/tmp/fr-autotest-contract.log"
fi

# 跑一层 xcodebuild 测试：失败时打印失败用例名并记 overall=1（不中断后面的层）
run_xcode_layer() {
  local title="$1"; local log="$2"; shift 2
  echo "=== $title ==="
  if xcodebuild test -project apps/ios/FitRoom.xcodeproj -scheme FitRoom "$@" > "$log" 2>&1; then
    grep -E "Executed [0-9]+ tests|TEST SUCCEEDED" "$log" | tail -3 || true
  else
    overall=1
    echo "!! $title 失败，失败用例："
    { grep -E "error: -\[" "$log" || true; grep -E "^Test Case .* failed" "$log" || true; } | head -20 | sed 's/^/   /'
    grep -E "Executed [0-9]+ tests" "$log" | tail -1 | sed 's/^/   /' || true
    echo "   完整日志：$log"
  fi
}

if [[ "$DEV_ONLY" -eq 0 && -n "$SIM_UDID" ]]; then
  # L1 与 L2 分开跑：失败时能直接说出是哪一层、哪条用例
  run_xcode_layer "2/3 模拟器 · L1 单测 ($SIM_UDID)" /tmp/fr-autotest-sim-unit.log \
    -destination "platform=iOS Simulator,id=$SIM_UDID" \
    -derivedDataPath /tmp/fr-test CODE_SIGNING_ALLOWED=NO \
    OTHER_SWIFT_FLAGS="-disable-sandbox" -only-testing:FitRoomTests
  run_xcode_layer "2/3 模拟器 · L2 UI ($SIM_UDID)" /tmp/fr-autotest-sim-ui.log \
    -destination "platform=iOS Simulator,id=$SIM_UDID" \
    -derivedDataPath /tmp/fr-test CODE_SIGNING_ALLOWED=NO \
    OTHER_SWIFT_FLAGS="-disable-sandbox" -only-testing:FitRoomUITests
fi

if [[ "$SIM_ONLY" -eq 0 && -n "$DEV_UDID" && -n "$DEV_NAME_ID" ]]; then
  # 真机：单测零密码；UI 需设备已解锁且自动锁定「永不」
  run_xcode_layer "3/3 真机 · L1 单测 ($DEV_UDID)" /tmp/fr-autotest-device-unit.log \
    -destination "platform=iOS,id=$DEV_NAME_ID" \
    -derivedDataPath /tmp/fr-device-test OTHER_SWIFT_FLAGS="-disable-sandbox" \
    -only-testing:FitRoomTests
  run_xcode_layer "3/3 真机 · L2 UI ($DEV_UDID)" /tmp/fr-autotest-device-ui.log \
    -destination "platform=iOS,id=$DEV_NAME_ID" \
    -derivedDataPath /tmp/fr-device-test OTHER_SWIFT_FLAGS="-disable-sandbox" \
    -only-testing:FitRoomUITests
fi

if [[ "$overall" -ne 0 ]]; then
  echo "=== 自动化测试有失败层（日志路径见上） ==="
else
  echo "=== 自动化测试全部通过 ==="
fi
exit "$overall"
