# 本地快照（`app.persistence`）

- 面：`app-ios` ｜ 层：`persistence` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Persistence/JSONLocalStore.swift`
- `apps/ios/FitRoom/Domain/Outfit.swift`

## 改这里时一起看
- `app.shared.vm`

## 负责
- Application Support/FitRoom/fitroom-local-state.json
- schema 迁移与坏文件备份

## 不负责
- 素材二进制（在 Library/）

## 不变量
- 界面配置与选择都进这里，成品不进

## 怎么验证
- `apps/ios/FitRoomTests/FitRoomTests.swift`

## 关联变更
- `bootstrap-ios-mvp`
