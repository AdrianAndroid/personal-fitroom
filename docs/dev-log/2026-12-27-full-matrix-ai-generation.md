# 全量矩阵 AI 生成：编号体系 + 流水线落地

2026-12-27

## 结论先说

- 全量 = **864 套 / 6912 张**，已有 77 套老 CG 素材，需 AI 真生成 **787 套**（每套生成 5 张 + 镜像 3 张 = 3935 次生成）。
- 已落地：固定编号 F0001–F0864、生产队列、落盘脚本、任务选择器、客户端清单、可复制会话提示词。
- 已跑通并验收 **8 套**（gt-jn-af1 基底的配件组合），剩余 779 套交给后续会话按同一提示词接力。
- 图层叠加方案**否决**：两次实测都不达标（见下）。

## 三条路线的实测结果

| 路线 | 做法 | 结果 |
| --- | --- | --- |
| AIGC 重绘 | `image_edit` + 3 张参考图（净搭配 + 白底包 + 白底镜） | 输出从 3D CG 变**真人摄影**，同套内包颜色漂移（棕/黑） |
| 人物锚点 + 只换配件 | `image_edit` + 锚点正面 + 配件挂基座图 | **可用**：同一个人、同衣服、配件正确，5 方位一致 |
| 差分图层叠加 | 配件挂基座 减 净搭配 → alpha → 叠到目标衣服 | 否决。软边掩模有灰白残影；严格掩模残影消失但包位置偏外 2–3cm（挂基座与目标衣服姿态不严格一致） |

用户明确「不用叠加，要真 AI 生成」，所以最终走「人物锚点 + 只换配件」。

## 为什么「锚点法」能保住一致性

同一「衣服基底」（上装+下装+鞋，共 54 个）只确定一张锚点正面图，该基底所有配件组合都以它为参考图 1，只描述要换的那件配件。这样：

- 同一基底的 12–16 套是**同一张脸、同一身衣服**；
- 不同基底之间脸会变（模型不认身份），这是当前能力的边界，测试数据可接受。

## 编号为什么必须是主键

客户端测试时要「请求某个组合 → 拿到 8 张图」。用中文名或参数拼路径都不稳（顺序、别名、缺值）。固定编号后：

- 请求只传 `F0007`；
- `manifest.json` 直接查出 8 个文件路径；
- 队列、目录、台账、日志全部用同一个编号互相对齐。

## 已知偏差

- AI 出图是真人摄影风，与老 77 套 CG 素材不同画风。混用会看出差别，但这是「模拟 AI 生成结果」的预期形态。
- 5 生成 + 3 镜像：镜像会左右翻转人脸不对称细节。本产品素材无文字，测试可接受。
- 单套 8 张约 1.4MB，全量约 1.2GB，不能进 git，走 GitHub Release。

## 产物

- 脚本：`scripts/gen-full-matrix-queue.py`、`build-manifest.py`、`full-matrix-ingest.sh`、`next-batch.py`
- 清单：`assets/tryon2d-full-matrix-queue.json`、`assets/tryon2d-full-matrix/manifest.json`、`manifest.csv`
- 参考图 URL：`assets/tryon2d-refs-urls.json`（60 张）、`assets/tryon2d-anchors.json`
- 提示词：`docs/prompts/full-matrix-generation.md`
- 变更：`openspec/changes/full-matrix-ai-assets/`

---

# 续跑记录（第 2 个工作段，2026-12-27）

## 进度

| 指标 | 值 |
| --- | --- |
| 已完成可交付 | 209 / 864 套（existing 75 + AI 生成 134） |
| 待生成 | 655 套 / 5240 张 |
| `gt` 浅灰短袖 | **144 / 144，9 个基底全部 16/16 收官** |
| `gh` 绿卫衣 | 17 / 144（gh-jn-af1 8、gh-jn-am90 2） |
| `dh`/`ve`/`bj`/`ot` | 各 12 / 144（仅各基底老素材首套） |
| 锚点表 | 11 条（gt 9 + gh 2） |

## 这一段的两个有效做法

**1. 老素材首套直接当锚点，省一次生成。** 每个基底的第一套（`nb-ng`）本来就有老 CG 素材，直接把 `assets/tryon2d-views/<基底>/front.jpg` 用 `FileBatchUpload` 传上去拿 URL 写进 `anchors.json`，同基底后续 15 套全部用它当参考图 1。比按脚本建议「先用净搭配 CG 图生成一套首套、再登记锚点」少 5 次调用，而且锚点本身是成品级实拍图，一致性更好。gh 的 9 个基底锚点已一次性全部上传备好，后续开新基底不用再等。

**2. 一次上传 9 张备好整组锚点。** `FileBatchUpload` 支持批量，返回的 uri 按提交顺序对应文件顺序（返回里的 `path` 字段会重复显示第一个路径，不要用它判断对应关系，只看顺序）。

## 这一段踩到的坑

**绿卫衣在正侧 / 背面漂成灰色 T 恤。** F0146（gh-jn-af1）的正侧与背面、F0162（gh-jn-am90）的背面，三张都变成了灰 T。原因是锚点图是正面、兜帽在前后视线上都不明显，模型就近退化成了最常见的灰短袖。修法：**绿卫衣系列每个方位的 prompt 都写死「上装必须是绿色连帽卫衣：草绿色、厚棉、背后带兜帽、长袖收口下摆，绝不能变成灰色T恤」**，背面额外强调「兜帽帽体可见」。改后 F0147–F0150 四套一次通过。这条已写进提示词文档的「必踩坑」表。

其余沿用早期结论：黑包必须写死纯黑（否则漂棕）、背面不能出现白袜、不戴镜的套要在 prompt 里明确「完全去掉墨镜」且参考图里不塞眼镜图。

## 提示词文档升级

`docs/prompts/full-matrix-generation.md` 从「写死现状数字」改成「活指针」：

- 第一节改为开工先跑统计命令读队列文件，任何写死的套数都视为过期；
- 新增「已验证的必踩坑」表（绿卫衣 / 黑包 / 白袜 / 墨镜串味），每条给出要写进 prompt 的原话；
- 节奏一节补明真实瓶颈：每批 10 张高清图会回到会话上下文，一个窗口约装 18–20 套，装满就换会话从队列续跑，状态全在文件里。

## 素材迁入服务目录（2026-12-27，服务专属化）

用户提出：这批套图只为模拟 AI 出图服务存在，应与服务同级，便于整体搬迁。据此迁移：

| 原位置 | 新位置 | 说明 |
|---|---|---|
| `assets/tryon2d-full-matrix/F0xxx__<短名>/` | `tools/mock-tryon-api/pool/F0xxx__<短名>/` | 134 套 AI 生成图，244 MB，与 `server.py` 同级 |
| `assets/tryon2d-full-matrix-queue.json` | `tools/mock-tryon-api/pool/queue.json` | 生产队列（864 条，`target` 字段已改指 pool） |
| `assets/tryon2d-full-matrix/manifest.{json,csv}` | `tools/mock-tryon-api/pool/manifest.{json,csv}` | 编号 → 8 张路径，服务索引来源 |
| `assets/tryon2d-full-matrix-台账.md` | `tools/mock-tryon-api/pool/ledger.md` | 落盘台账 |
| `assets/tryon2d-anchors.json` | `tools/mock-tryon-api/pool/anchors.json` | 11 条锚点 |
| `assets/tryon2d-refs-urls.json` | `tools/mock-tryon-api/pool/refs-urls.json` | 60 张参考图 URL |
| `assets/tryon2d-full-matrix/_总览-已完成.jpg` | `tools/mock-tryon-api/pool/overview-209.jpg` | 209 套 front 拼版 |

**不动的一处**：`assets/tryon2d-views/`（75 套老素材）留在原地——它同时被 App 衣橱种子（`test-assets` 同源）与 `scripts/sync-8views.sh` 使用，不是服务专属。服务通过 manifest 里跨目录的相对路径读它。

同步改的路径引用：`scripts/build-manifest.py`、`scripts/gen-full-matrix-queue.py`、`scripts/next-batch.py`、`scripts/full-matrix-ingest.sh`、`docs/prompts/full-matrix-generation.md`、`.gitignore`（新增 `tools/mock-tryon-api/pool/*/*.jpg` 与 `tools/mock-tryon-api/data/`）。

**兼容兜底**：`build-manifest.py` 扫图时先找 pool 路径，找不到再回退 `assets/tryon2d-full-matrix/<dir>`，防止另一个正在生成的会话用旧脚本写回旧目录导致图“失踪”。

迁移后重建清单核对：`complete=209 / partial=0 / empty=655`，缺图 0；路径来源 `tools/mock-tryon-api/pool` 1072 张（134 套）+ `assets/tryon2d-views` 600 张（75 套），与预期一致。
