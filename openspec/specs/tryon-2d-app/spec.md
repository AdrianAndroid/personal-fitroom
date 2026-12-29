# 规格：tryon-2d-app

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`tryon2d-app-integration`；原始增量保留在各变更目录的 `specs/` 中。

## 取图
<!-- source: tryon2d-app-integration -->
- 方位图必须从 `Views/<目录>/<方位>.jpg` 读；正面允许回落 `TryOn2D/<目录>.jpg`。
- 目录不存在时，画布显示「这套组合还没有生成」，不得展示上一套的图。

## 解析
<!-- source: tryon2d-app-integration -->
- 选包时若 `下装=牛仔裤 且 鞋=白AF1`，优先用 `bagfit-<包>-<上装>`。
- 选包 Brooklyn28 且上装为灰短袖、鞋为白AF1 时，可用 `b28-<下装>-af1`。
- 选眼镜且净搭配为 `gt-jn-af1` 时，用 `accessories/eyewear-<镜>`。
- 上述都不命中则回落净搭配，并在画布上提示「这套没有包/眼镜的效果图」。
- 使用与当前选择不一致的基座图时，必须提示哪个部位是替身。

## 选择器
<!-- source: tryon2d-app-integration -->
- 「上衣」只列贴身长袖/短袖/背心；「外套」单独一节，内搭固定浅灰短袖。
- 「包」「眼镜」各有「不背」「不戴」格，默认不选。
