# 2026-12-27 录入优先：一页式录入 + 撤掉成品层 + 示例素材物化

## 一句话

衣橱左上角 ＋ 弹 popover（录入人像 / 录入衣服）→ 一页 8 方位空槽 → 完成入库；成品（Shot / 造型）整条链路删干净；「内置服装」改成首次启动代填进我的库的示例素材，可删可改名可重导。

## 产品口径（用户定调）

- 「理论上没有内置服装这个说法。内置服装就等于新用户拿到手后被模拟填进去的服装，可以删除，跟真实录入一个效果。」
- 「没有成品，这个 app 就是散装然后搭配。有成品全是测试用的。」
- 录入交互：＋在衣橱左上角、点开是左上角弹出的小窗；只有「录入人像 / 录入衣服」两项；两者都直接进方位空槽；录完点「完成」保存。

## 改了什么

### 1. 成品层连根删

| 删除 | 说明 |
| --- | --- |
| `Domain/Shot.swift` | 成片模型 |
| `Domain/OutfitLook.swift` + `OutfitLookLibrary` | 造型模型与清单 |
| `Features/Looks/LooksView.swift` | 造型页 |
| `Features/Outfits/MyLookDetailView.swift` | 造型详情 |
| `WardrobeKind.look` | 造型不再是衣橱类型 |
| `StudioViewModel.shots/sortedShots/addShot/deleteShot` | 成片读写 |
| `LocalSnapshot.shots` | 落盘字段（老文件里残留的 `shots` 段解码时静默忽略） |

搭配页只剩「我的搭配」一栏，没有分段控件；右键/左滑里的「存成片」换成「回到试穿」。

### 2. 录入改成用户主线

`ImportWizardView` 重写成故事板单页：

- 顶部一句提示（哪个方位是必填、可以一次选多张），中部 2 列 8 格网格。
- 每格空态是虚线框＋＋号，已填是图＋方位胶囊＋右上角×；点击空格打开单张选图，点击已填图打开预览（删掉 / 换一张）。
- 顶部「一次选多张」：按 `AngleAssigner` 顺序补位，不覆盖已填槽。
- 衣服才显示「类别」分段；底部「完成」在正面有图前保持置灰。
- 入库前统一降采样：CGImageSource 缩略到长边 2048 + JPEG 0.9（12MP 原图约 4MB → 300KB 级）。

衣橱入口：

```text
衣橱 ─ 左上角 ＋ ─▶ popover（系统小窗，锚在按钮下方）
                     ├ 录入人像
                     └ 录入衣服
```

选完先关 popover，再 0.18s 后推 `sheet`（同一个 popover 里直接推 sheet 会被立刻收掉）。

### 3. 示例素材＝一次代填的录入

- `SeedBootstrap.runIfNeeded()`：首启把 `seed-items.json` 的 19 条（18 件单品 + 1 个人像）按「与用户录入完全相同的目录结构与 `item.json`」写进 `Library/{items,avatars}/<legacy>/`，图片按方位复制到 `views/<angle>.jpg`，id 用 `user:` 前缀。
- 播种后写标记文件 `Library/.seeded`，此后 `allItems()` 只读我的库，不再叠加种子；未播种（或用户把库删空后没有标记）时种子才作为兜底参与查询。
- 删掉的示例素材不会自己回来；设置里有「重新导入示例素材」，只补缺失的那几件（`SeedBootstrap.reimport`）。
- 衣橱不再分「我的 / 内置」两区，统一一节「<类别> n」，每件都能改名字、能删。

### 4. 设置页跟着收口

- 去掉「我的成片」，改成「我的搭配 n 套 ›」直达搭配页。
- 新增「重新导入示例素材」，用弹窗回报补了几件。
- 关于里的「内置素材」改「素材包 648 张 · 76 组（随 App，可删）」。

## 测试

真机 iPhone 11（`00008030-001358121E04802E`）：

```bash
xcodebuild test -project FitRoom.xcodeproj -scheme FitRoom \
  -destination 'id=00008030-001358121E04802E' \
  -derivedDataPath /tmp/fitroom-dd-dev -allowProvisioningUpdates
```

- 单测 46 条全绿，新增 `SeedBootstrapTests` 5 条：首启物化 19 条、删掉不复活、重导只补缺、改名保 id、降采样长边封顶 2048。
- 老快照带 `shots` 段仍能读（`testLegacySnapshotWithShotsStillLoads`），不再报警。
- UI 测试 4 条全绿，`testWardrobeOpensImportWizard` 改为断言 popover 两项 → 录入页 8 槽 / 类别分段 / 完成置灰；设置测试改为断言「我的搭配」跳转且成片行不存在。

## 踩坑

1. `OutfitsView` 里 `private func open(_ outfit:)` 与 Darwin `open(2)` 冲突（`cannot convert to UnsafePointer<CChar>`），改名 `resume`。
2. `(try? await item.loadTransferable(type: Data.self)).map(...)` 命中 `Optional.map` 的类型推断爆炸，写成 `if let raw = try? ...`；注意 `try?` 已把 `Data?` 压平，不能再写第二个 `let`。
3. 单测不该依赖真机沙盒：`testSeedItemsComeFromJSONNotHardcoded` / `testSeedImageURLsResolve` 改用干净临时 root，否则 UI 测试跑过一遍播种后就红。
4. 衣橱桥（`GarmentCatalog` 背后的 `repo.garments`）用去前缀的 legacy id，断言要按 `top_gray_tshirt` 而不是 `user:top_gray_tshirt`。

## 遗留

- 删除时按解析器提示「会失去 N 套搭配」未做。
- 衣服录进来暂时穿不到身上（用户已接受，等外部试衣 API）。
- 阶段 5 分层合成不做，走 API 出图后落本地。
