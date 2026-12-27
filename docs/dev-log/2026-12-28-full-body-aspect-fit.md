# 2026-12-28 · 2D 试穿按原比例完整显示整个人像

## 问题

2D 试穿画布原先用 `.scaledToFill()` + `.clipped()` 填满画布。测试人像 `test-assets/avatars/model-001`
是 457×1530（宽高比 0.299）的竖长全身图，填入近方形的画布后头脚被裁掉，看不到整个人像。

## 口径与改动

- **口径**：画布必须按原比例完整显示整个人像，不裁头脚，左右留白由画布底色承接。
- `Features/TryOn2D/TryOn2DView.swift`：主画布 `.scaledToFill()` → `.scaledToFit()`，去掉 `.clipped()`（外层圆角裁切保留）。
- `Features/Results/ResultsView.swift`：成品主画布同步改为 `.scaledToFit()`；历史成品缩略图也改为
  `.scaledToFit()` + 白色底，避免缩略图只露腰身。

## 验证

- 截图核验（模拟器 2D 试穿页）：测试人像从头部到脚部完整可见，保持 0.299 原始比例，无裁切。
- `./scripts/run-autotest.sh` 全量通过：服务端 24/24、模拟器 38 单元 + 6 UI、真机 38 单元 + 6 UI，
  并在结束后按规则恢复完整测试数据、清空成品。
