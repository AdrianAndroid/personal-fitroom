# 成品列表与详情（`app.results.tab`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Results/ResultsView.swift`
- `apps/ios/FitRoom/Features/Results/ResultDetailView.swift`

## 改这里时一起看
- `app.tryon2d.cache`
- `app.shell.root`

## 负责
- 两列网格（时间倒序 · 缩略图固定正面 · 标题=单品名拼接）
- 统计行「共 N 套 · 占用 X MB」
- 空态「还没有成品 → 去试穿」
- 长按多选批量删（无全选 · 二次确认 · 失败项单报）
- 详情 8 方位 + 存这张/分享这张/回试穿/删除
- 旧版记录「旧版」角标与失效矩阵文案

## 不负责
- 出图与落盘（→ app.tryon2d.flow / app.tryon2d.cache）
- 设置页入口（→ app.settings）

## 不变量
- 列表只显示元数据，缩略图永远取正面（不跟详情里切过的方位）
- 空态不许留白屏，必须给「去试穿」出口
- 批量删尽力而为：删掉的报数，失败的单独列，不因一条失败中断

## 踩过的坑
- 给容器加 accessibilityIdentifier 会覆盖内部按钮标识，UI 测试找不到按钮 → 容器不加，改断言静态文本
- Button + simultaneousGesture(LongPress) 会连带触发一次 tap，长按后计数不对 → 用 onTapGesture + onLongPressGesture 组合

## 怎么验证
- `apps/ios/FitRoomUITests/ResultsTabUITests.swift`
- `apps/ios/FitRoomUITests/ResultsDemoScreenshots.swift`

## 关联变更
- `results-tab-restore`
