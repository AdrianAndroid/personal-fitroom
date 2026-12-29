# 全屏生成遮罩（`app.tryon2d.overlay`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Shared/GenerationCenter.swift`

## 改这里时一起看
- `app.tryon2d.flow`
- `app.shell.root`

## 负责
- 全屏压暗 + 进度 + 百分比 + 组合标题 + 取消
- 250ms 延迟出现 / 最短 400ms
- 覆盖 TabBar 与顶栏

## 不负责
- 网络请求本身（→ app.tryon2d.service）

## 不变量
- 请求 250ms 内完成不闪遮罩；出现后至少留 400ms
- 遮罩期间只允许「取消」可点，其余交互禁用

## 踩过的坑
- 遮罩的 identifier 会传播给内部 ProgressIndicator/StaticText，查不到容器时用 descendants(matching:.any)

## 怎么验证
- `apps/ios/FitRoomUITests/ResultsTabUITests.swift`

## 关联变更
- `results-tab-restore`
