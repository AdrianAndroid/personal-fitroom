# 2026-12-28 · 侧边栏与录入页全面走真实数据

## 问题

用户反馈两处「假数据」：

1. 2D 试穿 / 衣橱点击的右侧窄栏（以及单品选择面板）全是 SF Symbol 假图标（`tshirt.fill` / `figure.stand` / `shoe.fill` 等），不是真实录入的单品图。
2. 录入页面各个方位的「式样图」不正确：截图确认空槽叠的是 `TryOn2DGuideGlyph`，把 `figure.stand` 直接旋转 45°/90°/180°，出现人或躺倒或倒立的荒谬剪影，而且它本身是代码画的模拟图，不是真实照片。

根因：`GarmentTextures.thumbnail()` 去 `Bundle.main` 找 `<textureID>-thumb.jpg`，而 App 早已是「包内零试衣素材」，所以永远返回 nil，所有 UI 都落到 SF Symbol 兜底。

## 改动

- `Domain/ItemRepository.swift`：新增 `thumbnail(for:)` / `thumbnail(legacyID:)`，一律从沙盒 `Application Support/Library/` 读真实录入图（正面优先，缺正面退到最近方位）；删除 `SeedItemSource`、`SeedBootstrap`、`isSeeded` 等已停用的内置种子代码。
- `Features/Shared/SlotRail.swift`：`RailButton` 与 `GarmentTile` 改收真实 `UIImage?`，**没有真实图就不画图标、不占位**；缩略图标 `realThumbnail` 供 UI 测试断言；「不背 / 不戴」格只显示文字。
- `Features/TryOn2D/TryOn2DView.swift`、`Features/Wardrobe/WardrobeView.swift`：右侧窄栏只列真实录入过的槽位，缩略图取当前选中（或该槽位第一件）的真实录入图；衣橱大图改走 `ItemRepository`，移除 `GarmentCatalog.placeholder` 与 `GarmentTextures.side()`；删除 `Rendering/GarmentTextures.swift`。
- `Features/Intake/ImportWizardView.swift`：删除 `TryOn2DGuideGlyph.swift` 与「查看这个方位的示例」弹层，空槽只留「＋」与方位文字提示，已填槽显示用户选的真实照片；摘掉「示例已就位」等文案。
- `Features/TryOn2D/AngleCompass.swift`：无真实图不画 `photo` 占位图标；缩略图改 `scaledToFit`，不裁头脚。
- `Features/Settings/SettingsView.swift`：去掉 `avatar.source == .seed` 分支。
- `CLAUDE.md`：新增「真实数据规则」，明确禁止假图标、模拟方位图、内置种子/占位单品。

## 验证

- 截图核验：侧边栏与单品选择面板全部显示 test-assets 录入的真实商品图；录入人像/衣服空槽只有「＋」与文字，无旋转假剪影。
- `./scripts/run-autotest.sh` 全绿：服务端 24/24、模拟器 38 单元 + 7 UI、真机 38 单元 + 7 UI（含新增 `testRailAndPickerUseRealThumbnails`），结束后按规则恢复 1 人像 + 18 单品 + 3 搭配、成品清空。
