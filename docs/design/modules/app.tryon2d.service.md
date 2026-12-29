# 出图客户端（`app.tryon2d.service`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/TryOn2DService.swift`

## 改这里时一起看
- `app.tryon2d.cache`
- `mock.api.routes`

## 负责
- multipart 建任务
- 轮询任务
- 下载 8 方位图
- 按签名落缓存
- 取消在途请求

## 不负责
- 选择哪个组合（由服务决定）
- 编号（App 完全不感知）

## 不变量
- 请求只发真实图片，不带任何素材编号
- 缓存签名的上装维度必须把外套算进去，和画布解析保持一致

## 踩过的坑
- 外套只算 .top 时，选外套出的图下次进页面读不到缓存

## 怎么验证
- `apps/ios/FitRoomUITests/TryOnAutoFlowTests.swift`

## 关联变更
- `tryon-mock-api`
- `tryon2d-app-integration`
