# 规格：模拟试衣出图 API

## 服务

- 服务 SHALL 用单条命令启动，SHALL NOT 要求安装除 Python 标准库、Pillow、numpy 之外的依赖。
- 服务 SHALL 打印本机地址与局域网地址，供真机 App 直连。
- 服务 SHALL 只读 `assets/tryon2d-full-matrix/` 与 `assets/tryon2d-views/` 下的真图，SHALL NOT 复制或重新编码图片。

## 接口形状

- 服务 SHALL 同时提供异步任务式（`POST /v1/tryon/jobs` + `GET /v1/tryon/jobs/{id}`）与同步 OpenAI 风格（`POST /v1/images/generations`）两种入口。
- 异步任务 SHALL 先返回 `processing`，在可配置的延迟区间（默认 0.8–2.5 s）之后转为 `succeeded`。
- 成功响应 SHALL 包含组合编号、中文名、方位顺序数组与每个方位的图片 URL。
- 错误 SHALL 使用 400 / 401 / 404 / 409 / 413 / 415 / 422 中语义匹配的状态码，并返回机器可读的错误体。

## 匹配（不得瞎返回）

- 系统 SHALL 按 `explicit → hint → sha256 → 感知指纹 → 人工绑定 → 默认兜底` 的顺序尝试匹配，命中即停。
- 感知指纹 SHALL 同时使用 dHash（汉明距离阈值，默认 8/64）与 16×16 灰度 MSE（阈值默认 900）两项判据，两项都满足才判为同一单品。
- 单品指纹库 SHALL 覆盖每个单品的全部方位图，任一张命中即认定该单品。
- 每个请求的匹配链路 SHALL 持久化为可查询的明细，包含每级尝试结果与最终裁决依据。
- 未识别而被默认值填充的维度 SHALL 在响应 `meta.filled_by_default` 中逐项列出。
- 命中「近似对应」单品时 SHALL 打 `approximate` 标记；当「允许近似采用」被关闭时，该单品 SHALL NOT 被采用，并按默认值补全。

## 补全与降级

- 组合编号 SHALL 由 `上装-下装-鞋-包-眼镜` 五段拼接，段值取自识别结果或 `rules.json` 默认值。
- 请求命中但该套图片未生成时，系统 SHALL 依次尝试：同基底已完成套 → 同上装已完成套 → 默认套；并把 `requested_code`、`served_code`、`substitute_reason` 全部写进响应与日志。
- 无任何可用图时 SHALL 返回 5xx 并记录原因，SHALL NOT 伪造占位图。
- 同一份输入在规则不变时 SHALL 得到完全相同的 `served_code`，三次连打结果必须一致。

## 可编辑的中间关系

- Web SHALL 提供默认补全规则、指纹阈值、延迟区间、近似策略、是否要求 token 的编辑入口，保存后立即生效。
- Web SHALL 提供人工绑定：把某个指纹簇绑定到某个单品，或把某张图/某个 sha256 强制绑定到某个组合编号。
- 规则与绑定的每次改动 SHALL 落入 `rule_log`，可回看旧值。
- Web SHALL 支持对任一条历史请求「重放同一输入」，用于验证改绑效果。

## 观测

- 请求日志 SHALL 持久化到 SQLite，服务重启后仍可查询。
- Web 日志列表 SHALL 支持按状态、匹配方式、时间筛选与分页。
- 请求详情页 SHALL 同时展示上传图、匹配链路明细与返回的 8 张图。
- 降级与近似命中 SHALL 在界面上以颜色区分，不得与精确命中同色显示。

## 切换真实接口

- 切换真实服务时 SHALL 只需修改 baseURL 与鉴权头，请求/响应字段与解析逻辑不变。
- 接口文档 SHALL 明确写出这两项改动的位置。
