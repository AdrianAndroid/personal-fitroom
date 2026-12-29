# 两个 Tab 外壳（`app.shell.root`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/RootView.swift`
- `apps/ios/FitRoom/App/FitRoomApp.swift`

## 改这里时一起看
- `app.tryon2d.canvas`

## 负责
- 2D 试穿为第一 Tab
- 衣橱 Tab
- 启动时装载本地快照

## 不负责
- 各页内部交互（→ app.tryon2d.* / app.wardrobe.*）

## 不变量
- 试穿是首屏，不做并列的角落入口

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `tryon-single-screen-ui`
- `switch-primary-surface-not-extra-tab`
