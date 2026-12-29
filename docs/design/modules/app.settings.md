# 设置（`app.settings`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Settings/SettingsView.swift`
- `apps/ios/FitRoom/Domain/AppSettings.swift`

## 改这里时一起看
- `app.tryon2d.flow`

## 负责
- 服务地址
- 默认视角
- 只看可直接出图
- 替身提示
- 成品占用（N 套 · X MB）
- 清理无主图片
- 关于

## 不负责
- 服务端规则（在 mock-api 的 rules.json）

## 不变量
- 服务地址边输边存，留空则无法出图并要在画布上明说

## 踩过的坑
- 用 devicectl 直接改 App 的 JSON 会被运行中的进程用内存值覆盖回空串；要改就走设置页

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `tryon-single-screen-ui`
