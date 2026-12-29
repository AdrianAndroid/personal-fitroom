# 失败与失效文案（`app.tryon2d.failure-text`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/TryOnFailureText.swift`

## 改这里时一起看
- `app.tryon2d.flow`
- `app.results.detail`

## 负责
- 出图失败态按钮与说明（重试 / 复制诊断 / 已复制 / 没有日志）
- 失效矩阵五种情况的说明文案

## 不负责
- 服务端返回的错误原文（透传，不在 App 改写）

## 不变量
- 改文案只改这一个文件，UI 测试按这里的字符串断言
- 文案不许在视图里重新写死

## 怎么验证
- `apps/ios/FitRoomUITests/ServiceFaultUITests.swift`

## 关联变更
- `results-tab-restore`
