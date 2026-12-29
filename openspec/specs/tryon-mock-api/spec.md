# 规格：tryon-mock-api

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`tryon-mock-api`；原始增量保留在各变更目录的 `specs/` 中。

## 编号体系
<!-- source: tryon-mock-api -->
- 系统 SHALL 为每张人像提供编号，当前唯一人像 SHALL 为 `P0001`。
- 系统 SHALL 为 20 个单品提供固定编号 `I0001`–`I0020`，按「上装 6 / 下装 3 / 鞋 3 / 包 4 / 眼镜 4」顺序分配，每项 SHALL 带类别与中文名。
- 「不背包」`I0013` 与「不戴眼镜」`I0017` SHALL 存在且可直接作为取值传入。
- 单品编号 SHALL 固定不可更改；中文名与别名 MAY 在 Web 上修改。
- 单品编号 SHALL 与矩阵单品 id（`gt`…`clubmaster`）一一对应，词表存于 `items.json`。
- 成品编号 SHALL 沿用 `F0001`–`F0864`，`manifest.json` 为唯一真源；成品编号 SHALL 只作为**服务端计算结果与响应字段**出现，SHALL NOT 作为请求入参。

## 接口
<!-- source: tryon-mock-api -->
- 服务 SHALL 提供 `POST /v1/tryon/jobs`（multipart）与 `GET /v1/tryon/jobs/{id}`。
- 请求 SHALL 保留真实字段：`model_image`、`garment_image`、`garment_image_2..N`、`category`、`views`。
- 请求 SHALL 增加 `model_id`（人像编号）与 `garment_ids`（单品编号，逗号分隔，至少 1 个、最多 5 个）两个编号参数。
- 请求 SHALL NOT 存在任何直接指定成品编号的参数。
- 异步任务 SHALL 先返回 `processing`，在可配置延迟区间（默认 0.8–2.5 s）后转 `succeeded`。
- 成功响应 SHALL 包含 `result.code`、`result.name`、`result.angle_order`、`result.images[]{angle,url,width,height}`。
- 响应 MAY 额外包含 `mock` 段（请求入参、解析五维、默认补全项、替换原因）；调用方 SHALL NOT 依赖它存在。
- 服务 MAY 提供 `POST /v1/images/generations` 兼容层，编号放在 `metadata` 中。

## 单品 → 成品（服务端推导）
<!-- source: tryon-mock-api -->
- 服务端 SHALL 由 `garment_ids` 逐项按类别归入 top / bottom / shoes / bag / eyewear 五槽。
- 同一类别出现两个不同编号时 SHALL 返回 400 `duplicate_category`，SHALL NOT 静默取其一。
- 空槽 SHALL 用默认值补全：`top=I0001`、`bottom=I0007`、`shoes=I0010`、`bag=I0013`、`eyewear=I0017`；默认值 MAY 在规则中修改。
- 被默认补全的槽位 SHALL 在 `mock.filled_by_default` 中逐项列出。
- 五槽 SHALL 拼成组合 id 并解析为唯一成品编号，解析过程 SHALL 写入 `mock.resolved`。
- 因为矩阵是 20 个单品的全排列，任意合法单品组合 SHALL 都能解析出唯一成品，SHALL NOT 出现「组合不存在」的情况。
- `model_id` SHALL 只校验存在性，不参与成品推导；当前仅 `P0001` 有效，其余返回 400 `model_not_found`。
- 不存在的 `I` 编号 SHALL 返回 400 `item_not_found`。

## 无编号时的行为
<!-- source: tryon-mock-api -->
- `model_id` / `garment_ids` SHALL 为可选参数，仅用于测试方（curl、自动化脚本、Web）指定回放目标；App 侧 SHALL NOT 依赖或暴露编号。
- 未提供编号时，服务 SHALL 回放可配置的兜底套（默认 `F0001`），并在 `mock.substitute_reason` 标明 `no_code_default`；规则中关闭兜底后 SHALL 返回 422 `mock_requires_code`。
- 服务 SHALL NOT 通过图片内容推测单品编号。
- 上传的图片 SHALL 仅作为日志证据保存，不影响成品推导。

## 延迟模拟
<!-- source: tryon-mock-api -->
- 服务 SHALL 在创建任务时从可配置区间中随机抽取一个延迟值，并固定给该任务。
- 延迟值 SHALL 只抽取一次，同一任务多次轮询 SHALL NOT 重新抽取或改变。
- 任务 SHALL 在 `created_at + delay` 之前返回 `processing`，之后返回 `succeeded`。
- 延迟区间 SHALL 可在 Web 上设置下限与上限，范围为 0–60000 ms；上下限相等 SHALL 视为固定延迟；`0–0` SHALL 视为关闭延迟。
- 区间修改 SHALL 只影响此后创建的任务，SHALL NOT 改变已存在任务的延迟。
- 响应 SHALL 在 `mock.simulated_delay_ms` 中回报该任务的实际延迟值。
- `processing` 期间 SHALL 提供 0–99 的线性 `progress`，便于调用方展示进度。

## 缺图替换
<!-- source: tryon-mock-api -->
- 推导出的成品套尚无图片时，服务 SHALL 依次尝试：人工映射 → 同基底已完成套 → 同上装已完成套 → 默认套 `F0001`。
- 发生替换时响应 SHALL 同时给出 `requested_code`、`served_code`、`substitute_reason`。
- 自动替换 SHALL 可在规则中关闭；关闭后缺图 SHALL 直接返回 404 `not_generated`。
- 无任何可用图时 SHALL 返回 5xx 并记录原因，SHALL NOT 伪造占位图。
- 编号、规则与映射不变时，同一输入 SHALL 返回完全相同的 `served_code`，连打三次一致。

## 观测
<!-- source: tryon-mock-api -->
- 请求日志 SHALL 持久化到 SQLite，重启后仍可查。
- 日志 SHALL 记录：时间、客户端、`model_id`、`garment_ids`、解析五维、默认补全项、`served_code`、替换原因、耗时、状态。
- Web SHALL 提供素材编号表页面，列出人像与 20 个单品及其被请求次数。
- Web 日志列表 SHALL 支持按时间、状态、是否替换筛选与分页。
- 请求详情 SHALL 展示请求参数、上传图、推导过程（哪几维来自编号、哪几维默认补、最终成品编号）与返回的 8 张图。
- 原样、缺图替换、人工映射、失败 SHALL 以不同颜色区分。
- Web SHALL 支持对历史请求「重放同一输入」。

## 切换真实接口
<!-- source: tryon-mock-api -->
- 切换真实服务 SHALL 只需三处：`baseURL`、鉴权头、两个 mock 配置清空。
- 请求字段、响应解析、任务轮询逻辑 SHALL 保持不变。
- 调用方 SHALL NOT 依赖 `mock` 段。
