# 搭配（`app.outfits`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Outfits/OutfitsView.swift`
- `apps/ios/FitRoom/Domain/Outfit.swift`

## 改这里时一起看
- `app.shared.vm`

## 负责
- 保存/打开搭配
- 当前搭配切换

## 不负责
- 成品图（不设成品层）

## 不变量
- 搭配只是单品组合的选择记录，不含图片

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `outfit-looks-2d`
- `overlapping-tabs-merge-into-segments`
