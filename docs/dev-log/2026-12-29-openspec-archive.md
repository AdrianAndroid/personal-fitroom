# 2026-12-29 把全部 OpenSpec 变更归档

## 做了什么

把当时 `openspec/changes/` 下的 **22 个活跃变更整体归档**，并把它们的规格增量合并成 `openspec/specs/` 的正式规格。

1. **归档**：`openspec/changes/<id>/` → `openspec/changes/archive/2026-12-29-<id>/`（`git mv`，保留历史）。
   每个归档目录新增 `ARCHIVE.md`：批次、首提日期、最后改动、最后提交、任务完成度、**仍未勾选的任务原样列出**、规格去向。
2. **规格合并**：按变更首提日期排序，把各变更 `specs/<capability>/spec.md` 合并成 `openspec/specs/<capability>/spec.md`：
   - `## ADDED Requirements` 重名后者覆盖前者（记冲突）
   - `## MODIFIED Requirements` 覆盖；基线不存在时按新增收录并记警告
   - `## REMOVED Requirements` 删除（记移除）
   - 其它 `## xxx` 自由章节同名后者覆盖
   - 每条需求/章节都带 `<!-- source: <变更名> -->`
3. **索引**：`openspec/changes/archive/README.md`（22 行表格）；`openspec/specs/STATUS.md` 说明哪些能力现行、哪些是历史蓝图、哪些未完成事项被迁移出来。

结果：14 个能力规格、70 条需求 + 28 个自由章节的正文、22 份 `ARCHIVE.md`。

## 为什么自己写脚本

治理规则给的校验命令是 `specdesk change validate <ID>`，但本机 **`specdesk` 与 `openspec` 两个 CLI 都没有**（不在 PATH，npm 上 `specdesk` 返回 404，`npx openspec` 找不到可执行文件）。
所以写了 [`scripts/openspec-archive.py`](../../scripts/openspec-archive.py) 作为等价实现，并自带一轮结构校验：

- 22 个归档目录都齐 `proposal.md` / `tasks.md` / `ARCHIVE.md`
- 14 个能力规格都不是空壳（有章节、有来源注释）

## 几个判断（都已写进 STATUS.md）

- **`bootstrap-ios-mvp` 0/70 没有补勾**。它是一份云端 SaaS 蓝图（FastAPI + PostgreSQL + MinIO + Apple 登录 + CI），项目最终是单机本地形态，补勾就是伪造完成。它的 5 个能力（`avatar-profile` / `identity-access` / `avatar-3d-studio` / `virtual-tryon-2d` / `wardrobe-2d`）在 STATUS.md 里统一标「未落地」。
- **`local-3d-studio` 保留文本但标已停用**。机械合并没法判断"3D 撤除"这件事，只按 `REMOVED` 删掉了 `3D 人偶试穿与视角控制` 一条，其余 3D 需求文本仍在文件里；STATUS.md 明确写了「别照着实现」。
- **`archive-3d-studio/` 保持原位**。它是旧约定（后缀式）归档，属历史快照，按治理规则不改名、不搬动，只参与规格合并。
- **机械合并不做语义裁决**。冲突/移除全部记录在每份 spec 末尾的「合并时的覆盖与移除记录」里。

## 踩坑

- **第一版不幂等**：合并只从"活跃变更"建基线，归档完再跑一次 `--dry-run`，`local-3d-studio` 从 28 条需求塌成 2 条 —— 因为此时基线为空，只剩还在原地的 `archive-3d-studio` 参与合并。
  修法：合并前先把已有的 `openspec/specs/*/spec.md` 读成基线（`load_existing()`），新变更的增量叠加在它上面。修完重跑 `--dry-run`，14 个能力的条数与归档后完全一致。
- `git mv` 之后 `git log -- <新路径>` 在提交前查不到历史，所以 `ARCHIVE.md` 里的首提/最后提交时间要在**搬动之前**取。

## 未做（留档）

- `docs/dev-log/` 与 `docs/research/` 里的旧路径（`openspec/changes/<id>/`）没有回改：它们是按日期记录的历史，改了就失真。新路径以 `openspec/changes/archive/README.md` 为准。
- `design-ledger` 剩下的 2 项（接进 `run-autotest.sh`、删除过时的 `docs/architecture.md`）仍待定，见 STATUS.md 第三节。

## 验证

```bash
python3 scripts/openspec-archive.py --dry-run   # 再跑一次会显示 0 个待归档变更
ls openspec/changes/archive | wc -l             # 23 = 22 个归档 + README.md
sed -n 1,40p openspec/specs/STATUS.md
sed -n 1,20p openspec/changes/archive/README.md
```
