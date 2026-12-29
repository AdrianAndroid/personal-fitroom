# 八方位切换（`app.tryon2d.angles`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/TryOn2D/AngleCompass.swift`
- `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift`

## 改这里时一起看
- `app.tryon2d.cache`

## 负责
- 左/右切换 + 回正视图
- 横滑跟手吸附
- 方位罗盘

## 不负责
- 方位图生成（服务负责）

## 不变量
- 8 个方位文件名固定，前后左右顺序与缓存一致

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `tryon-2d-view-angles`
