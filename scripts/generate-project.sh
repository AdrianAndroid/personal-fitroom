#!/usr/bin/env bash
#
# 生成 Xcode 工程：先用项目内自带的 XcodeGen（见 bootstrap-tools.sh），再在 apps/ios 下执行 generate。
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

"$ROOT/scripts/bootstrap-tools.sh"

cd "$ROOT/apps/ios"
"$ROOT/tools/xcodegen/bin/xcodegen" generate "$@"

echo "工程已生成：apps/ios/FitRoom.xcodeproj"
