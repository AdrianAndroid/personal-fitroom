# 成品记录与目录（`app.tryon2d.cache`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/ResultStore.swift`
- `apps/ios/FitRoom/Domain/SavedResult.swift`
- `apps/ios/FitRoom/Domain/TryOn2D.swift`

## 改这里时一起看
- `app.tryon2d.canvas`
- `app.tryon2d.service`
- `app.results.tab`

## 负责
- Results/<记录 uuid>/ 8 方位图
- 一套组合一条记录（签名查记录）
- 覆盖式重新生成（写 <uuid>.tmp 后整体替换）
- 完整性三态 / 孤儿 / 占用统计
- 旧版 Caches/tryon-v2 迁成 isLegacy 历史成品

## 不负责
- 选哪个组合（用户选）
- 成品清单落库（→ app.persistence）

## 不变量
- 一套组合只有一条记录、一个目录；命中记录只读不写盘、不发请求
- 图片永不进库、永不打进 bundle；写入失败旧图必须原样保留
- isLegacy 记录只读、不参与命中

## 踩过的坑
- 真机上 Documents 解析成 /private/var/…，拿 directory(for:) 的绝对 URL 跟扫出来的目录比会不相等 → 用目录名（uuid）比对
- 旧版缓存迁移必须先查签名撞车再搬目录，撞了就删旧目录不建条目，否则同组合会出现两条

## 怎么验证
- `apps/ios/FitRoomTests/ResultsTabTests.swift`

## 关联变更
- `app-no-bundled-assets`
- `tryon-canvas-height-normalized-alignment`
- `results-tab-restore`
