# 出图诊断日志（`app.tryon2d.diagnostics`）

- 面：`app-ios` ｜ 层：`domain` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Domain/TryOnDiagnostics.swift`

## 改这里时一起看
- `app.tryon2d.flow`

## 负责
- Documents/Diagnostics/tryon.log 滚动保留 200 条
- 失败态「复制诊断」（最近 30 条进剪贴板）

## 不负责
- 上报与埋点（单机无云端）

## 不变量
- 只记出图链路关键节点：开始/成功/失败/取消/迟到响应
- 日志不许无限增长，超出窗口只留最新

## 怎么验证
- `apps/ios/FitRoomTests/TryOnDiagnosticsTests.swift`

## 关联变更
- `results-tab-restore`
