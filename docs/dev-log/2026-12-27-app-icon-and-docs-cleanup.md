# 2026-12-27 App 图标与文档收尾

接 `2026-12-27-handoff-ios-autotest.md`，把不依赖真机的收尾项一次做完：图标、两个 warning、README 与 dev-log 口径刷新。

## 1. App 图标

`tools/generate-app-icon.py` 用 Pillow 纯代码绘制「人形 + 上衣」极简剪影（1024×1024、RGB 无 alpha），配色直接取
`FitRoomTheme`：`background #F2EFE8`、`accentSoft #E2E8DD`、`accent #596B55`。无文字、无纹理、无照片
——符合「App 包内零试衣素材」，图标本身只是系统应用标识。

落在 `apps/ios/FitRoom/Resources/Assets.xcassets/AppIcon.appiconset/`（Xcode 15+ 单尺寸 universal 写法），
`./scripts/generate-project.sh` 自动生成工程引用。

**零素材口径的一个细节**：actool 除 `Assets.car` 外，还会从 AppIcon 导出两张系统图标兼容文件
`AppIcon60x60@2x.png`（120×120）、`AppIcon76x76@2x~ipad.png`（152×152）到包根。它们不是试衣素材，
因此校验命令改为排除 `AppIcon*.png`：

```bash
find /tmp/fr-dd/Build/Products/Debug-iphoneos/FitRoom.app -type f \
  \( -name '*.jpg' -o -name '*.png' -o -name '*.usdz' -o -name '*.json' \) \
  ! -name 'AppIcon*.png' | wc -l   # 0
```

## 2. 编译 warning

`ItemRepository.swift` 删未使用的 `let folder`；`ImportWizardView.swift` 的 `guard let angle` 改为
`guard image.angle != nil`。Swift 编译 warning 归零（仅剩 Xcode 自带的两条系统级提示：iPad 方向、
AppIntents metadata）。

## 3. 构建环境坑（Xcode 26.3）

本机直接 `xcodebuild` 会报 `ObservationMacros.ObservableMacro could not be found` /
`swift-plugin-server produced malformed response`，根因是日志里的
`sandbox-exec: sandbox_apply: Operation not permitted` —— 宏插件无法在当前宿主环境启用自己的沙盒，
与代码无关。加 `OTHER_SWIFT_FLAGS="-disable-sandbox"` 后 `** BUILD SUCCEEDED **`，
`Assets.car` 62 KB，包体约 5.8 MB，零试衣素材。此参数只用于本地构建验证，不写进 `project.yml`。

## 4. 文档口径

- `README.md` 从「纯本地 3D MVP、无服务端」重写为当前「App 零内置素材 + 本地 mock 出图服务」形态，
  含起服务、真机连、切真实服务三处、校验命令与 OpenSpec 索引；`fetch-assets.sh` 标注为 3D 归档遗留、当前不必需。
- `2026-12-27-app-zero-assets-and-mock-service.md` 补齐当前图池 209/864、图标校验命令与局域网 IP 获取提示。
- `2026-12-27-handoff-ios-autotest.md` 更新图标/warning/README 状态。

## 5. 遗留

只剩 `openspec/changes/app-no-bundled-assets/tasks.md` 6.1 真机全流程验收（需用户在 Xcode 手动跑一次建立设备信任，
手机同 WiFi、设置页填 Mac 局域网 IP）；全量矩阵 209/864 与真实出图服务接入按后续决策推进。
