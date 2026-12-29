# 规格状态：哪些还在生效、哪些只是历史

`openspec/specs/*/spec.md` 是 **2026-12-29 归档批次**从 22 个变更里机械合并出来的（ADDED 去重、MODIFIED 覆盖、REMOVED 删除），每条都带 `<!-- source: 变更名 -->`。
机械合并**不做语义裁决**，所以哪些能力仍然是现行口径，由本文件说明。

> 产品口径的权威入口不是这里，而是 [`CLAUDE.md`](../../CLAUDE.md)（硬规则）+ [`docs/design/INDEX.md`](../../docs/design/INDEX.md)（模块清单、不变量、踩坑）。
> 本文件只回答一个问题：**这份规格现在还算数吗？**

## 一、现行（照着做）

| 能力 | 规格 | 为什么算数 |
|---|---|---|
| `app-no-bundled-assets` | [spec](app-no-bundled-assets/spec.md) | App 包内零素材、素材只走相册、成品只来自服务并落 `Application Support/FitRoom/Results/`，全是当前硬规则 |
| `tryon-results-history` | [源](../changes/results-tab-restore/specs/tryon-results-history/spec.md)（未归档） | 成品层回归后的现行口径：一套组合一条记录 + 独立目录、成品 Tab 列表与详情、长按多选批量删、旧版缓存迁成历史成品 |
| `tryon-cache-identity` | [源](../changes/results-tab-restore/specs/tryon-cache-identity/spec.md)（未归档） | 组合签名与命中规则：命中只读不请求、重新生成覆盖同一条、录入查重（dHash + 距离阈值） |
| `asset-distribution` | [spec](asset-distribution/spec.md) | 大文件不进 git、走 Release 分卷 + 清单 + sha 校验（`pool-v1` / `scripts/fetch-pool.sh` 在跑） |
| `intake-guide-thumbnails` | [spec](intake-guide-thumbnails/spec.md) | 录入空槽放该方位示例图，已落地 |
| `full-matrix-ai-assets` | [spec](full-matrix-ai-assets/spec.md) | 图池生成口径仍有效（864 目标，已生成 134 套） |
| `tryon-2d-app` | [spec](tryon-2d-app/spec.md) | 2D 试穿是 App 主入口 |
| `tryon-2d-matrix` | [spec](tryon-2d-matrix/spec.md) | 矩阵与配件取材规则仍有效 |
| `tryon-mock-api` | [spec](tryon-mock-api/spec.md) | 本地模拟出图服务契约（`/v1/tryon/jobs`） |
| `wardrobe-intake-first` | [spec](wardrobe-intake-first/spec.md) | 衣橱录入链路仍有效（有未做项，见第三节） |

## 二、不算数（历史文本，别照着实现）

| 能力 | 状态 | 依据 |
|---|---|---|
| `local-3d-studio` | **已停用**：3D 人偶/参数化换装整条线已归档撤除，App 不再有 3D 页与模型 | `archive-3d-studio` 已在规格里 REMOVED 掉 3D 试穿需求；实现代码已删 |
| `avatar-3d-studio` | 未落地 | 来自 `bootstrap-ios-mvp`（0/70），服务端 3D 生成从未实现 |
| `avatar-profile` | 未落地 | 同上：参数化人偶档案是云端蓝图 |
| `identity-access` | 未落地 | 同上：Apple 登录 / 会话 / 云端账号，单机本地版没有账号体系 |
| `virtual-tryon-2d` | 未落地（被取代） | 云端任务队列 + 计费口径；实际落地的是「App + 本地 mock 服务」形态，见 `tryon-2d-app` |
| `wardrobe-2d` | 未落地（被取代） | 云端衣柜 + 服务端抠图口径；实际落地见 `wardrobe-intake-first` |

`bootstrap-ios-mvp` 这 70 项是一份**云端 SaaS 蓝图**（FastAPI + PostgreSQL + MinIO + Apple 登录 + CI），它从未被勾选，因为项目最终走的是单机本地形态。
要上云时请重开一个新变更，不要把这份蓝图当现行需求补勾。

## 三、迁移过来的未完成事项（原始记录在各 `ARCHIVE.md`）

**图池补齐**（`archive/2026-12-29-full-matrix-ai-assets/ARCHIVE.md`）
- 其余 43 个基底各建锚点套；剩余 655 套按基底补齐（864 目标当前 134 套）
- `manifest.json` 达到 `complete=864`；生成 864 套总览图便于验收；打包发 Release（约 1.2 GB）

**2D 成品合成**（`archive/2026-12-29-tryon2d-full-matrix/ARCHIVE.md`）
- 白底 keying 出 alpha PNG；记录每件肩点/镜腿锚点；864 组合预览页 `preview-all.html`
- 注意：这条「分层合成」路线用户已明确否决，重启这项前先确认口径

**衣橱录入**（`archive/2026-12-29-wardrobe-intake-first/ARCHIVE.md`，10 项）
- `LookKey` 带 `avatarID` 防串图；解析链下沉；缓存上限与 LRU；pending 的「生成这一套」；全删空态引导

**设计台账**（`archive/2026-12-29-design-ledger/ARCHIVE.md`，2 项）
- 把 `render-design.py` 的入口校验接进 `run-autotest.sh`（会改测试退出码语义，待定）
- 把过时的 `docs/architecture.md` 合并进新台账后删除

## 四、归档机制本身

- 归档脚本：[`scripts/openspec-archive.py`](../../scripts/openspec-archive.py)（本机没有 `specdesk` / `openspec` CLI，这是等价实现：搬目录 + 合并规格 + 写 `ARCHIVE.md` + 生成索引）
- 归档索引：[`../changes/archive/README.md`](../changes/archive/README.md)
- `openspec/specs/*/spec.md` 是生成物，**不要手改**；要改需求就开新变更，再跑脚本重新合并
