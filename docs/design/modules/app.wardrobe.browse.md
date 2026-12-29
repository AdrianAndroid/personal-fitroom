# 衣橱浏览（`app.wardrobe.browse`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Wardrobe/WardrobeView.swift`

## 改这里时一起看
- `app.wardrobe.repository`
- `app.wardrobe.intake`

## 负责
- 按类别浏览单品
- 吸顶类别栏
- 单品卡与删除/改名
- 左上角 ＋ 入口

## 不负责
- 录入流程（→ app.wardrobe.intake）

## 不变量
- 无素材时给空态与录入入口，不塞示例单品

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `wardrobe-categories`
- `wardrobe-intake-first`
