# 领域模型与主题（`app.domain.model`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/WardrobeItem.swift`
- `apps/ios/FitRoom/Domain/Garment.swift`
- `apps/ios/FitRoom/Domain/AvatarProfile.swift`
- `apps/ios/FitRoom/App/Theme.swift`

## 改这里时一起看
- `app.tryon2d.cache`
- `app.wardrobe.repository`

## 负责
- 单品/人像/槽位模型
- 配色与排版常量

## 不负责
- 业务流转

## 不变量
- 槽位枚举固定：上装/外套/下装/鞋/包/眼镜

## 怎么验证
- `apps/ios/FitRoomTests/FitRoomTests.swift`

## 关联变更
- `bootstrap-ios-mvp`
