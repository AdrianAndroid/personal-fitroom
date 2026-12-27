# 规格：模拟试衣出图 API

## 服务

- 服务 SHALL 用单条命令启动，SHALL NOT 要求安装除 Python 标准库与 Pillow 之外的依赖。
- 服务 SHALL 打印本机地址与局域网地址，供真机直连。
- 服务 SHALL 只读 `assets/tryon2d-full-matrix/` 与 `assets/tryon2d-views/` 下的真图，SHALL NOT 复制或重新编码图片。

## 接口

- 服务 SHALL 提供 `POST /v1/tryon/jobs`（multipart）与 `GET /v1/tryon/jobs/{id}`，字段与真实垂类试衣接口一致：`model_image`、`garment_image`、`category`、`views`。
- 服务在此之上 SHALL 增加唯一扩展参数 `code`（编号，如 `F0137`），用于模拟。
- 异步任务 SHALL 先返回 `processing`，在可配置延迟区间（默认 0.8–2.5 s）后转 `succeeded`。
- 成功响应 SHALL 包含 `result.code`、`result.name`、`result.angle_order`、`result.images[]{angle,url,width,height}`。
- 响应 MAY 额外包含 `mock` 段（`requested_code` / `served_code` / `substitute_reason` / `mode`）；调用方 SHALL NOT 依赖它存在。
- 服务 MAY 提供 `POST /v1/images/generations` 兼容层，以 `metadata.code` 作为同一扩展参数。

## 带编号

- 收到合法 `code` 时 SHALL 返回该编号对应的 8 张图，SHALL NOT 解析上传图片内容。
- 收到不存在或越界的 `code` SHALL 返回 400 并说明有效范围 `F0001–F0864`，SHALL NOT 静默换成别的编号。
- 上传的图片 SHALL 仅作为日志证据保存。

## 不带编号

- 未提供 `code` 时服务 SHALL 返回 422，错误码 `mock_requires_code`，并说明本地不做真实生成、需传编号或改连真实服务。
- 服务 SHALL NOT 通过图片内容推测编号。

## 缺图替换

- 命中的编号尚无图片时，服务 SHALL 依次尝试：同基底（上装+下装+鞋 相同）已完成套 → 同上装已完成套 → 默认套 `gt-jn-af1-nb-ng`。
- 发生替换时响应 SHALL 同时给出 `requested_code` 与 `served_code` 及 `substitute_reason`。
- 无任何可用图时 SHALL 返回 5xx 并记录原因，SHALL NOT 伪造占位图。
- 同一输入在映射与规则不变时 SHALL 返回完全相同的 `served_code`，连打三次结果必须一致。
- 自动替换 SHALL 可通过规则关闭；关闭后缺图 SHALL 直接返回 404。

## 编号映射

- 编号 SHALL 沿用 `F0001–F0864`，`manifest.json` 为唯一真源。
- 服务 SHALL 支持人工映射 `编号 → 实际回放编号`，优先级为：人工映射 > 磁盘扫描结果 > 默认套。
- 映射 SHALL 可在 Web 上增、改、删、启用/停用，并记录「为什么」备注。

## 观测

- 请求日志 SHALL 持久化到 SQLite，服务重启后仍可查。
- 日志 SHALL 记录：时间、客户端、请求参数、上传图、`requested_code`、`served_code`、替换原因、耗时、结果状态。
- Web 日志列表 SHALL 支持按时间、结果状态、是否替换筛选与分页。
- 请求详情页 SHALL 同时展示请求参数与上传图、返回的 8 张图、以及本次为何是这一套（原样 / 替换 / 人工映射）。
- 原样回放、缺图替换、人工映射、失败 SHALL 以不同颜色区分，不得混同。
- Web SHALL 支持对任一条历史请求「重放同一输入」。

## 切换真实接口

- 切换真实服务 SHALL 只需三处改动：`baseURL`、鉴权头、不再发送 `code`。
- 请求字段、响应解析、任务轮询逻辑 SHALL 保持不变。
- 调用方 SHALL NOT 依赖响应里的 `mock` 段。
