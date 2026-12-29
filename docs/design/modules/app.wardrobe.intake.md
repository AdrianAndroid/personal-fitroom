# 录入向导（`app.wardrobe.intake`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/Intake/ImportWizardView.swift`

## 改这里时一起看
- `app.wardrobe.repository`
- `app.tryon2d.picker`

## 负责
- 人像 8 方位、衣服正/背两方位分槽导入
- 放入即预览
- 完成入库

## 不负责
- 抠图、拍照采集（当前阶段不做）

## 不变量
- 空槽只给 ＋ 与方位示例图，不放真实照片占位
- 唯一录入入口是衣橱左上角 ＋ 的 popover

## 怎么验证
- `apps/ios/FitRoomUITests/FitRoomUITests.swift`

## 关联变更
- `wardrobe-intake-first`
- `intake-guide-thumbnails`
- `multi-angle-import-slot-grid`
