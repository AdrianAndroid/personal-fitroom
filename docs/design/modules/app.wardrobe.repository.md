# 素材库（`app.wardrobe.repository`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/ItemRepository.swift`
- `apps/ios/FitRoom/Domain/ItemImporter.swift`

## 改这里时一起看
- `app.wardrobe.intake`
- `app.tryon2d.picker`

## 负责
- Library/{items,avatars}/ 读写
- 缩略图
- legacy id 映射
- 示例种子可删可改

## 不负责
- 成品图片

## 不变量
- 素材唯一来源是系统相册；App 包内零内置素材

## 怎么验证
- `apps/ios/FitRoomTests/FitRoomTests.swift`

## 关联变更
- `app-no-bundled-assets`
- `asset-bootstrap`
