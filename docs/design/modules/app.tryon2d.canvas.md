# 试穿画布（`app.tryon2d.canvas`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift`

## 改这里时一起看
- `app.tryon2d.cache`
- `app.tryon2d.flow`

## 负责
- 成品/人像显示
- 画布比例归一
- 生成中与失败覆盖层
- 「我的人像·还没换装」徽标
- 未配地址引导

## 不负责
- 发请求（→ app.tryon2d.service）
- 成品落盘（→ app.tryon2d.cache）

## 不变量
- 人像原片与成品按人物高度归一，出图前后模特大小一致
- 没有成品时显示人像原片 + 未换装徽标，不允许空画布
- 服务地址为空时明说「还没填试穿服务地址」并给去设置按钮

## 踩过的坑
- 画布比 2:3 窄时，成品若用 fit 会被宽度限制，只占 79% 高度，出图瞬间模特变小；成品用 fill（只裁两侧空白）

## 怎么验证
- `apps/ios/FitRoomUITests/TryOnAutoFlowTests.swift`

## 关联变更
- `tryon-canvas-prefer-result`
- `tryon-canvas-height-normalized-alignment`
