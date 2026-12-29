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
- results 成品清单（只存元数据）

## 不负责
- 素材与成品图片二进制（在 Library/ 与 Results/）

## 不变量
- 界面配置、选择与成品清单进这里，图片二进制不进
- results 解码失败整段丢弃，不许挡启动

## 怎么验证
- `apps/ios/FitRoomTests/FitRoomTests.swift`

## 关联变更
- `bootstrap-ios-mvp`
