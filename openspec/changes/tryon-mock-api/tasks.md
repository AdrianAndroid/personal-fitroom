# 任务

> 目标：一条命令起服务；App 传「人像编号 + 衣服编号」就拿到对应的 8 张真图；过程全在 Web 上看得见、改得动。

## 1. 编号词表（先有编号，才谈解析）

- [x] 1.1 `items.json`：人像 `P0001`（指向 `test-assets/avatars/model-001`）+ 20 个单品 `I0001`–`I0020`（编号/类别/矩阵 id/中文名/别名/代表图路径）
- [x] 1.2 代表图选取：有 `test-assets/garment-multiview` 对应目录的用其 `front.jpg`；`ve` / `tt` 等无对应素材的，用矩阵里该单品首次出现的套的 front，并标「示例」
- [x] 1.3 `ids.py`：编号校验、类别归位、五维补全、拼组合 id、查 manifest 得成品编号；重复类别/未知编号给明确错误码；成品编号只能由这里算出，不接受外部传入
- [x] 1.4 单测（并入 `scripts/test-mock-api.sh`）：`I0002` → F0145、`I0002+I0009` → F0241、重复类别 400、未知编号 400、`P0002` → 400

## 2. 骨架（可启动、可探活）

- [x] 2.1 `server.py`：`ThreadingHTTPServer`，`--host/--port/--assets`，仓库根由 `__file__` 推导（可搬迁），启动打印本机与局域网地址
- [x] 2.1b `.gitignore` 只排除 `tools/mock-tryon-api/data/`，代码/词表/规则/Web 进仓库
- [x] 2.2 `store.py`：SQLite 建表（jobs / uploads / mapping / rule_log）、WAL、启动清理僵尸 `processing`
- [x] 2.3 `GET /healthz` → `{ok, served, total}`
- [x] 2.4 `GET /img/{code}/{angle}.jpg` 直读 `assets/`，Range / ETag / 长缓存
- [x] 2.4b 图池策略落地：启动读 `tools/mock-tryon-api/pool/manifest.json` 的 `files` 建 `code → {angle: path}` 内存索引（`images_ready==8` 才可用），**不复制图片、不建副本目录**；manifest 陈旧时按未生成走替换阶梯
- [x] 2.5 `GET /v1/models` → `["tryon-mock"]`

## 3. 回放与替换

- [x] 3.1 `replay.py`：启动读 `manifest.json` 建 `code → {angle: path}` 索引（`images_ready==8` 才可用），不探测磁盘
- [x] 3.2 替换裁决：人工映射 → 同基底 → 同上装 → 默认套；写 `requested_code / served_code / substitute_reason / mapping_hit`
- [x] 3.2b 延迟抽取：建任务时 `uniform(min,max)` 抽一次写入 job，轮询按 `created_at + delay` 切换状态，`progress` 线性 0–99，响应回报 `simulated_delay_ms`
- [x] 3.3 `rules.json`（延迟、兜底开关、兜底套、自动替换、默认五维）+ 映射表存 SQLite（`mapping` 表，Web 可增删）
- [x] 3.4 关闭自动替换后缺图 → 404 `not_generated`

## 4. 接口

- [x] 4.1 `POST /v1/tryon/jobs`：解析 multipart（图片 + `model_id` + `garment_ids` + `category` + `views`）→ 202；**不提供成品编号入参**
- [x] 4.2 `GET /v1/tryon/jobs/{id}`：`processing` 停留延迟区间后 `succeeded`，返回 `result.images[]` + `mock` 明细
- [x] 4.3 错误码：400（`item_not_found` / `model_not_found` / `duplicate_category`）、404、409、413；422 `mock_requires_code` 仅在关闭兜底时出现
- [x] 4.3b 无编号兜底：回放可配置兜底套（默认 `F0001`），响应标 `substitute_reason="no_code_default"`
- [x] 4.4 `POST /v1/images/generations` 兼容层（`metadata` 带编号）
- [x] 4.4b `DELETE /v1/tryon/jobs/{id}` 取消端点：未完成标 `cancelled`，已完成仅清内存态
- [x] 4.5 Web API：`GET /api/jobs`、`GET /api/jobs/{id}`、`GET /api/items`、`POST /api/mapping`、`DELETE /api/mapping/{code}`、`POST /api/rules`、`POST /api/jobs/{id}/replay`

## 5. Web 观测台

- [x] 5.1 `/` 概览：套数进度、请求数、原样/替换/失败比例、地址、三条 curl（人+一件单品 / 人+整套 / OpenAI）
- [x] 5.2 `/items` 编号表：1 人像 + 20 单品，缩略图、编号、类别、中文名、被请求次数；可改中文名与别名
- [x] 5.3 `/jobs` 列表：`requested → served`、色标、耗时、IP；取最近 60 条（未做分页控件）
- [x] 5.4 `/jobs/{id}` 详情：请求参数与上传图、解析过程（编号来源 vs 默认补全）、返回 8 图；改映射、重放
- [x] 5.5 `/rules` 编辑**随机延迟下限/上限（0–60000 ms，等值即固定、0–0 关闭）**、兜底开关与兜底套、替换开关、默认五维；保存即生效并写 `rule_log`
- [x] 5.6 `/mapping` 映射表增删改停用 + 备注
- [x] 5.7 `/gallery` 按上装浏览已完成套（缩略图为正面，点图即开原图；仅核对用，非请求入口）
- [x] 5.8 `/docs` 字段表、状态码、四类 curl、切真实服务三处

## 6. 验收（脚本化）

- [x] 6.1 `scripts/test-mock-api.sh`：起服务 → 打 6 条请求（人+一件单品 / 人+整套 / 未生成套替换 / 未知单品 / 重复类别 / 只有图片→期望 200 + `served_code=F0001` + `no_code_default`）→ 断言状态码与 `served_code` → 退出码 0/1
- [x] 6.2 断言图片可取：返回的每个 url HEAD 200 且 Content-Length > 0
- [x] 6.2b 断言延迟：把区间设成 3000–3000 → 建任务后 1 s 内仍 `processing`、4 s 内变 `succeeded`，且 `simulated_delay_ms` 为 3000；再设 0–0 → 立刻 `succeeded`
- [x] 6.3 断言确定性：同输入连打 3 次 `served_code` 完全一致
- [x] 6.4 断言映射生效：加映射 → 重放 → 结果变化符合预期
- [x] 6.5 重启后历史日志仍在

## 7. 接入与归档

- [x] 7.1 App 不传任何编号（无 `mockModelId`/`mockGarmentIds` 配置），请求只发图片；解析只读 `status` + `result.images[].url`
- [x] 7.1b `TryOn2DView` 生成态状态机（idle/generating/failed）：服务端进度 0–75% + 下载 75–95% + 落盘 100%、取消调 DELETE、120 s 超时、按本地签名命中缓存二次免等；未做逐张填图、jobId 续传、长按对比原图
- [x] 7.2 `docs/dev-log/2026-12-27-tryon-mock-api.md`：为何分两层编号、为何「无包/无镜」也编号、为何不带编号报错、替换与映射的取舍
- [x] 7.3 README 增补：起服务、真机连、切真实服务三处
