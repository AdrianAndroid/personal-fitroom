# 规格：intake-guide-thumbnails

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`intake-guide-thumbnails`；原始增量保留在各变更目录的 `specs/` 中。

## 空态
<!-- source: intake-guide-thumbnails -->
- 每个空槽 MUST 显示该方位的示例图作底图，不得只显示空白 ＋ 号。
- 槽位 MUST 为 3:4 竖格，示例图 MUST 完整显示（`scaledToFit`）不得裁切——人像必须看得出是全身照。
- 底图 MUST 为低不透明度（人像 0.4 灰度 / 衣服 0.3 原色），并叠中央 ＋、方位胶囊与一行引导语。
- 正面槽 MUST 标注「必填」；其余方位不得标注为必填。

## 方位数量
<!-- source: intake-guide-thumbnails -->
- 人像录入 MUST 为 8 个方位槽（正面 / 左右前 45 / 正左右 / 左右后 45 / 背面），示例为同姿势整人图。
- 衣服录入 MUST 只有 2 个槽：正面图（必填）与背面图（可选），示例为平铺商品图的正、背面，不得要求 45°/侧面。
- 衣服槽文案 MUST 用「正面图 / 背面图」，不得用人的朝向用词。

## 图源
<!-- source: intake-guide-thumbnails -->
- 示例图 MUST 复用包内 `TryOn2D/Views/gt-jn-af1/` 的同姿势八方位素材，本变更不得新增素材文件。
- 某个方位示例缺失时，槽位 MUST 降级为纯色空槽 + ＋，不得 crash 或留白格。

## 交互
<!-- source: intake-guide-thumbnails -->
- 点空槽 MUST 打开相册选图；长按空槽 MUST 能查看该方位示例大图。
- 放入图片后底图 MUST 消失并转为全彩预览；删除后 MUST 恢复示例底图。
- 人像录入与衣服录入 MUST 使用同一套方位示例，只在透明度与引导语上区分。
