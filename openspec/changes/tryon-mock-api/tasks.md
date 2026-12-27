# 任务

> 目标：一条命令起服务；`POST /v1/tryon/jobs` 带上 `code` 就拿到那套 8 张真图；不带 `code` 报错说清楚；过程全在 Web 上看得见、改得动。

## 1. 骨架（可启动、可探活）

- [ ] 1.1 `tools/mock-tryon-api/server.py`：`ThreadingHTTPServer`，`--host/--port`，启动打印本机与局域网地址
- [ ] 1.2 `store.py`：SQLite 建表（jobs / uploads / mapping / rule_log）、WAL、启动时把僵尸 `processing` 标 `failed(restart_lost)`
- [ ] 1.3 `GET /healthz` → `{ok, served, total}`，实时读 manifest 与磁盘
- [ ] 1.4 `GET /img/{code}/{angle}.jpg` 直读 `assets/`，支持 Range / ETag / 长缓存
- [ ] 1.5 `GET /v1/models` → `["tryon-mock"]`

## 2. 回放核心

- [ ] 2.1 `replay.py`：编号解析与校验（`F0001–F0864`，越界/不存在 → 400）
- [ ] 2.2 磁盘扫描：某编号 8 个方位是否齐全，结果缓存 30 s 避免每次打盘
- [ ] 2.3 替换裁决：人工映射 > 磁盘结果 > 默认套；写 `requested_code / served_code / substitute_reason / mapping_hit`
- [ ] 2.4 `mapping.json` 读写 + `rules.json`（延迟区间、是否允许自动替换、token、默认套）
- [ ] 2.5 单测：合法 code / 不存在 code / 未生成 code 替换 / 关闭替换后 404 / 无 code 报 422，五种各 1+ 例，`python3 -m unittest` 可跑

## 3. 接口

- [ ] 3.1 `POST /v1/tryon/jobs`（multipart，解析 `model_image` / `garment_image` / `category` / `views` / `code`）→ 202 `{id, status}`
- [ ] 3.2 `GET /v1/tryon/jobs/{id}` → `processing` 停留 `latency_ms` 区间后 `succeeded`，返回 `result.images[]`
- [ ] 3.3 无 `code` → 422 `mock_requires_code`；非法 code → 400；任务不存在 → 404；未完成取 result → 409；超 12 MB → 413
- [ ] 3.4 `POST /v1/images/generations` 兼容层（`metadata.code`）
- [ ] 3.5 Web 用 API：`GET /api/jobs`（分页+筛选）、`GET /api/jobs/{id}`、`POST /api/mapping`、`DELETE /api/mapping/{code}`、`POST /api/rules`、`POST /api/jobs/{id}/replay`

## 4. Web 观测台

- [ ] 4.1 `/` 概览：套数进度、请求总数、今日次数、原样/替换/失败比例、地址、三条可复制 curl
- [ ] 4.2 `/jobs` 列表：时间、`requested → served`、色标、耗时、缩略图、IP；筛选与分页
- [ ] 4.3 `/jobs/{id}` 详情：请求参数与上传图 ↔ 返回 8 图对照、本次归属（原样/替换/人工）、改映射、重放
- [ ] 4.4 `/rules` 编辑延迟、替换开关、token、默认套；保存即生效并写 `rule_log`
- [ ] 4.5 `/mapping` 映射表增删改停用，含备注
- [ ] 4.6 `/gallery` 按上装分组浏览已完成套，点开 8 方位
- [ ] 4.7 `/docs` 接口文档 + 「切真实服务改哪三处」

## 5. 验收（脚本化，不靠手点）

- [ ] 5.1 `scripts/test-mock-api.sh`：起服务 → 打 5 条请求（合法 code / 未生成 code / 不存在 code / 无 code / OpenAI 兼容）→ 断言状态码、`served_code`、图数量 → 退出码 0/1
- [ ] 5.2 断言图片可取：对返回的每个 url 做 HEAD，200 且 Content-Length > 0
- [ ] 5.3 断言确定性：同一 code 连打 3 次，`served_code` 完全一致
- [ ] 5.4 断言映射生效：加一条映射 → 重放 → `served_code` 变化符合预期
- [ ] 5.5 重启后历史日志仍在

## 6. 接入与归档

- [ ] 6.1 App 侧加 `mockCode: String?` 配置（默认 nil），nil 不发 `code`，非 nil 同请求多带一个字段；解析只读 `status` + `result.images[].url`
- [ ] 6.2 `docs/dev-log/2026-12-27-tryon-mock-api.md`：为何用扩展参数而非独立端点、为何不带 code 报错而不是猜、替换与映射的取舍
- [ ] 6.3 README 增补：起服务、真机连、切真实服务的三处改动
