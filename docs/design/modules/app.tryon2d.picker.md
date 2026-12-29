# 右窄栏 + 滑入选择器（`app.tryon2d.picker`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift`
- `apps/ios/FitRoom/Features/Shared/SlotRail.swift`

## 改这里时一起看
- `app.wardrobe.repository`
- `app.shared.vm`

## 负责
- 按槽位分组的单品选择
- 选中态与缩略图
- 包/眼镜可清除

## 不负责
- 单品数据来源（→ app.wardrobe.repository）

## 不变量
- 选择器按槽位分区，点哪块就进哪个槽
- 空槽位不出现假图，只用真实录入缩略图

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `tryon-single-screen-ui`
- `fullscreen-tryon-rail-slidein-picker`
