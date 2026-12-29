# 选完自动出图（`app.tryon2d.flow`）

- 面：`app-ios` ｜ 层：`features` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift`

## 改这里时一起看
- `app.tryon2d.service`
- `app.settings`

## 负责
- 选中即触发
- 命中成品直接读记录不再请求
- 画布右上角「重新生成」
- 进度与取消（切组合隐式取消）
- 失败胶囊：重试 / 复制诊断

## 不负责
- 网络细节（→ app.tryon2d.service）

## 不变量
- 换单品后不再要求用户点一次生成
- 服务地址为空时不发请求，但必须给可见提示

## 踩过的坑
- 地址为空时原来静默 return，用户以为点单品没反应；现在空态直接说没配地址

## 怎么验证
- `apps/ios/FitRoomUITests/TryOnAutoFlowTests.swift`
- `apps/ios/FitRoomUITests/ResultsTabUITests.swift`

## 关联变更
- `tryon-2d-matrix`
- `auto-generate-on-garment-selection`
- `results-tab-restore`
