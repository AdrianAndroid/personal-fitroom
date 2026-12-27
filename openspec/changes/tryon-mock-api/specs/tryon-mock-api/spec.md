# 规格：模拟试衣出图 API

## 编号体系

- 系统 SHALL 为每张人像提供编号，当前唯一人像 SHALL 为 `P0001`。
- 系统 SHALL 为 20 个单品提供固定编号 `I0001`–`I0020`，按「上装 6 / 下装 3 / 鞋 3 / 包 4 / 眼镜 4」顺序分配，每项 SHALL 带类别与中文名。
- 「不背包」`I0013` 与「不戴眼镜」`I0017` SHALL 存在且可直接作为取值传入。
- 单品编号 SHALL 固定不可更改；中文名与别名 MAY 在 Web 上修改。
- 单品编号 SHALL 与矩阵单品 id（`gt`…`clubmaster`）一一对应，词表存于 `items.json`。
- 结果层编号 SHALL 沿用 `F0001`–`F0864`，`manifest.json` 为唯一真源。

## 接口

- 服务 SHALL 提供 `POST /v1/tryon/jobs`（multipart）与 `GET /v1/tryon/jobs/{id}`。
- 请求 SHALL 保留真实字段：`model_image`、`garment_image`、`garment_image_2..N`、`category`、`views`。
- 请求 SHALL 增加 `model_id`、`garment_ids`（逗号分隔 1–5 个）、`code` 三个编号参数。
- 入参优先级 SHALL 为：`code` > `model_id` + `garment_ids` > 报错。
- 传 `code` 时 SHALL NOT 解析编号与图片内容；图片若上传仅作日志证据。
- 异步任务 SHALL 先返回 `processing`，在可配置延迟区间（默认 0.8–2.5 s）后转 `succeeded`。
- 成功响应 SHALL 包含 `result.code`、`result.name`、`result.angle_order`、`result.images[]{angle,url,width,height}`。
- 响应 MAY 额外包含 `mock` 段；调用方 SHALL NOT 依赖它存在。
- 服务 MAY 提供 `POST /v1/images/generations` 兼容层，编号放在 `metadata` 中。

## 解析

- `garment_ids` 中每项 SHALL 按类别落入 top / bottom / shoes / bag / eyewear 五槽。
- 同一类别出现两个不同编号时 SHALL 返回 400 `duplicate_category`，SHALL NOT 静默取其一。
- 空槽 SHALL 用默认值补全：`top=I0001`、`bottom=I0007`、`shoes=I0010`、`bag=I0013`、`eyewear=I0017`；默认值 MAY 在规则中修改。
- 被默认补全的槽位 SHALL 在 `mock.filled_by_default` 中逐项列出。
- 解析结果 SHALL 写出五维明细 `mock.resolved` 与最终 `F` 编号。
- `model_id` SHALL 只校验存在性，不参与组合选择；当前仅 `P0001` 有效，其余返回 400 `model_not_found`。
- 不存在的 `I` 编号 SHALL 返回 400 `item_not_found`；不存在的 `F` 编号 SHALL 返回 400 `code_not_found` 并说明有效范围。

## 只有图片

- 未提供任何可解析编号（`code` / `garment_ids` 均无）时，服务 SHALL 返回 422 `mock_requires_code`，说明本地不做真实生成并提示改用编号或真实服务地址。
- 服务 SHALL NOT 通过图片内容推测编号。

## 缺图替换

- 命中的 `F` 套尚无图片时，服务 SHALL 依次尝试：人工映射 → 同基底已完成套 → 同上装已完成套 → 默认套 `F0001`。
- 发生替换时响应 SHALL 同时给出 `requested_code`、`served_code`、`substitute_reason`。
- 自动替换 SHALL 可在规则中关闭；关闭后缺图 SHALL 直接返回 404 `not_generated`。
- 无任何可用图时 SHALL 返回 5xx 并记录原因，SHALL NOT 伪造占位图。
- 编号、规则与映射不变时，同一输入 SHALL 返回完全相同的 `served_code`，连打三次一致。

## 观测

- 请求日志 SHALL 持久化到 SQLite，重启后仍可查。
- 日志 SHALL 记录：时间、客户端、`model_id`、`garment_ids`、请求 `code`、解析五维、`served_code`、替换原因、耗时、状态。
- Web SHALL 提供素材编号表页面，列出人像与 20 个单品及其被请求次数。
- Web 日志列表 SHALL 支持按时间、状态、是否替换筛选与分页。
- 请求详情 SHALL 展示请求参数、上传图、解析过程（哪几维来自编号、哪几维默认补）与返回的 8 张图。
- 原样回放、缺图替换、人工映射、失败 SHALL 以不同颜色区分。
- Web SHALL 支持对历史请求「重放同一输入」。

## 切换真实接口

- 切换真实服务 SHALL 只需三处：`baseURL`、鉴权头、mock 配置清空。
- 请求字段、响应解析、任务轮询逻辑 SHALL 保持不变。
- 调用方 SHALL NOT 依赖 `mock` 段。
