# 规格：tryon-2d-matrix

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`tryon2d-full-matrix`；原始增量保留在各变更目录的 `specs/` 中。

## Requirements

### Requirement: 素材矩阵应覆盖外套与配件
<!-- source: tryon2d-full-matrix -->
素材目录必须能为「上装 / 外套 / 下装 / 鞋 / 包 / 眼镜」六类单品提供 8 方位视觉证据，且新增单品不得要求重跑其他单品的已生成图。

#### Scenario: 外套参与矩阵
- **WHEN** 用户在上装槽位选择蓝夹克或橄榄风衣
- **THEN** 系统能取到该外套 × 每个下装 × 每双鞋的 8 方位整图，缺图时回落到正面图

#### Scenario: 配件独立成层
- **WHEN** 用户为任意组合勾选一款包或一副墨镜
- **THEN** 系统从 `accessories/<配件id>/` 按当前方位取该配件的整人图，而不是为每个组合重跑生成

### Requirement: 清单必须可机器校验
<!-- source: tryon2d-full-matrix -->
`manifest.json` 必须记录套数、总图数、每套已有方位与镜像方位，以及配件清单。

#### Scenario: 缺图可被发现
- **WHEN** 某套少一个方位文件
- **THEN** 该套 `views` 数组缺对应项，校验脚本可据此列出缺口
