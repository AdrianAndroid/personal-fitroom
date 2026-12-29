# 共享视图模型（`app.shared.vm`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Shared/StudioViewModel.swift`

## 改这里时一起看
- `app.persistence`
- `app.tryon2d.picker`

## 负责
- 选择状态在试穿/衣橱/搭配间同步
- 持久化节流
- 人像选择
- 服务地址设置

## 不负责
- 渲染

## 不变量
- 同一时刻只有一个上装维度（上衣或外套）

## 怎么验证
- `apps/ios/FitRoomTests/FitRoomTests.swift`

## 关联变更
- `bootstrap-ios-mvp`
