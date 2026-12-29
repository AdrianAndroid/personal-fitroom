# 任务

## 1. 画布取值

- [x] 1.1 抽出 `tryOnImage`（只读 `Caches/tryon/<签名>/<angle>.jpg`）
- [x] 1.2 `image` 改为 `tryOnImage ?? avatarImage`：成品优先，没成品才回退人像原片
- [x] 1.3 「我的人像 · 还没换装」角标只在 `tryOnImage == nil` 时渲染
- [x] 1.4 `comboTitle` 有成品时显示单品名，没成品才显示「<人像名> · 未换装」

## 2. 验证

- [x] 2.1 模拟器：注入种子数据 → 点「生成这套试穿图」→ 画布切到换装成品，标题变成单品名
- [x] 2.2 左右切换方位：翻的是成品图的 8 个方位（fr45/right/br45/back/b45/left/fl45）
- [x] 2.3 `xcodebuild test`（单测 40 条 + UI 7 条）保持全绿
