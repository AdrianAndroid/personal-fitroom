# 规格：full-matrix-ai-assets

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`full-matrix-ai-assets`；原始增量保留在各变更目录的 `specs/` 中。

## 编号
<!-- source: full-matrix-ai-assets -->
- 系统 SHALL 为 864 个组合各分配一个固定编号 `F0001`–`F0864`，分配顺序为上装×下装×鞋×包×镜 的全排列。
- 编号一旦分配 SHALL 保持不变；已废弃组合的编号 SHALL NOT 复用。
- 每个组合 SHALL 有一个目录，命名 `<编号>__<组合短名>`，位于 `assets/tryon2d-full-matrix/`。

## 文件
<!-- source: full-matrix-ai-assets -->
- 每个组合 SHALL 具备 8 个方位文件：`front / fr45 / right / br45 / back / bl45 / left / fl45`，格式 JPEG，尺寸 1254×1881。
- `front / fl45 / left / back / bl45` SHALL 由 AI 生成；`fr45 / right / br45` SHALL 由对应左向图水平镜像得到。
- 老 CG 素材（77 套）SHALL 直接引用 `assets/tryon2d-views/` 下的原文件，不复制、不重生成。

## 一致性
<!-- source: full-matrix-ai-assets -->
- 同一「衣服基底」（上装+下装+鞋）的所有组合 SHALL 共用同一张人物锚点正面图作为生成参考，保证是同一张脸、同一身衣服。
- 同一组合的 8 个方位 SHALL 是同一个人、同一套衣物、同一纯白背景。

## 清单
<!-- source: full-matrix-ai-assets -->
- `manifest.json` SHALL 为每个编号提供：编号、组合 ID、上装/下装/鞋/包/眼镜的中文名、状态、来源、已就绪图数、8 个方位文件路径（未生成时为 null）。
- `manifest.json` SHALL 提供 `--code` 方式单查（脚本参数），供人工与测试脚本核对。

## 状态
<!-- source: full-matrix-ai-assets -->
- 队列状态 SHALL 只有四种：`pending` / `done` / `existing` / `failed`。
- `done` 的判定 SHALL 以 8 个方位文件全部存在且非空为唯一标准。
- 生成会话中断后 SHALL 能从队列状态继续，不得从头重跑已完成组合。

## 体积
<!-- source: full-matrix-ai-assets -->
- 生成图 SHALL NOT 提交进 git；仓库只保留清单、脚本与台账。
