# 成品缓存（`app.tryon2d.cache`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/TryOn2DCache.swift`
- `apps/ios/FitRoom/Domain/TryOn2D.swift`

## 改这里时一起看
- `app.tryon2d.canvas`
- `app.tryon2d.service`

## 负责
- Caches/tryon-v2/<签名>/ 8 方位图
- 签名计算（FNV-1a）
- 缓存统计与清理

## 不负责
- 进数据库
- 打包进 App

## 不变量
- 成品只落 Caches，可被系统清理、设置页可一键清空

## 踩过的坑
- 旧目录 tryon/ 里存的全是同一套默认图，不清掉会一直读旧图不再发请求 → 已换 tryon-v2 并自动删旧目录

## 怎么验证
- `apps/ios/FitRoomUITests/TryOnAutoFlowTests.swift`

## 关联变更
- `app-no-bundled-assets`
- `tryon-canvas-height-normalized-alignment`
