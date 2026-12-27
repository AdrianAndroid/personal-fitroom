# 任务

> 目标：一条命令起服务，App 上传人像+衣服就能拿到对应的 8 张真图；认不出的地方 Web 上能看见、能改。

## 1. 骨架（可启动、可探活）

- [ ] 1.1 `tools/mock-tryon-api/server.py`：`ThreadingHTTPServer`，`--host/--port`，启动打印本机与局域网地址
- [ ] 1.2 `store.py`：SQLite 建表（jobs / uploads / bindings / rule_log）、WAL、启动时清理僵尸 `processing`
- [ ] 1.3 `GET /healthz` 返回 `{ok, served, total}`，其中 served/total 实时读 manifest
- [ ] 1.4 `GET /img/{code}/{angle}.jpg` 直读 `assets/`，支持 Range / ETag / 长缓存
- [ ] 1.5 `GET /v1/models` 返回 `["tryon-mock"]`

## 2. 匹配（核心，先把这一段跑准再上 Web）

- [ ] 2.1 `item-map.json`：第 2 节 18 套素材 ↔ 20 个矩阵单品的对照表（含 exact/approximate）
- [ ] 2.2 指纹库构建：`test-assets/garment-multiview/*/*.jpg` 与 `test-assets/avatars/model-001/views/*`，为每张算 sha256 / dHash / 16×16 灰度向量，缓存到 `data/fingerprints.json`（首次构建约 1 分钟，之后秒开）
- [ ] 2.3 五级链路 `matcher.py`：explicit → hint → sha256 → fingerprint(dHash+MSE) → binding → fallback，产出结构化链路明细
- [ ] 2.4 补全：识别出的单品 + `rules.json > defaults` → 拼组合 id
- [ ] 2.5 缺图降级：同基底 → 同上装 → 默认套，写 `requested_code / served_code / substitute_reason`
- [ ] 2.6 单测：用真实素材做离线用例（命中 / 近似 / 未识别兜底 / 缺图降级各至少 2 例），`python3 -m unittest` 可直接跑

## 3. 接口（两种形状）

- [ ] 3.1 `POST /v1/tryon/jobs`（multipart）+ `GET /v1/tryon/jobs/{id}`，`processing` 停留 `latency_ms` 区间
- [ ] 3.2 `POST /v1/images/generations`（json 兼容）+ `?upload=1` multipart 变体
- [ ] 3.3 错误码：400 / 401 / 404 / 409 / 413 / 415 / 422，返回体与真实接口同形
- [ ] 3.4 `GET /api/jobs`（分页+筛选）、`GET /api/jobs/{id}`（含链路明细）
- [ ] 3.5 `POST /api/bindings`、`DELETE /api/bindings/{id}`、`POST /api/rules`、`POST /api/jobs/{id}/replay`

## 4. Web 观测台

- [ ] 4.1 `/` 概览：套数进度、命中率、五级分布、地址、三条可复制 curl
- [ ] 4.2 `/jobs` 列表：缩略图 + `requested → served` + 匹配色标 + 降级标记，支持筛选分页
- [ ] 4.3 `/jobs/{id}` 详情：上传图 ↔ 返回 8 图对照、链路逐步明细（每个候选单品的 dHash 距离与裁决）、改绑、重放
- [ ] 4.4 `/rules` 编辑默认补全五维 / 阈值 / 延迟 / 近似策略 / token，保存即生效并记 `rule_log`
- [ ] 4.5 `/bindings` 人工绑定：指纹簇→单品、图→固定编号，可增删禁用
- [ ] 4.6 `/gallery` 按上装分组浏览已完成套，点开 8 方位
- [ ] 4.7 `/docs` 接口文档 + 「切真实接口改哪两项」

## 5. 验收（自动化为主，不靠人手点）

- [ ] 5.1 脚本 `scripts/test-mock-api.sh`：起服务 → 用真实素材分别打「指定编号 / hint / 指纹命中 / 未识别兜底 / 缺图降级」五条请求 → 断言返回编号与图数量 → 退出码 0/1
- [ ] 5.2 断言图片可取：对返回的每个 url 做 HEAD，200 且 Content-Length > 0
- [ ] 5.3 断言确定性：同一输入连打 3 次，`served_code` 必须完全一致
- [ ] 5.4 改绑后重放：Web/API 改绑 → 重放同一输入 → `served_code` 变化符合预期
- [ ] 5.5 重启后历史日志仍在（SQLite 落盘验证）

## 6. 接入与归档

- [ ] 6.1 App 侧 `MockTryOnEndpoint` 配置（baseURL / useAsync）与下载落盘路径，走与真实接口同一条解码路径
- [ ] 6.2 `docs/dev-log/2026-12-27-tryon-mock-api.md` 记录：五级链路为什么这么排、近似对应的取舍、降级策略
- [ ] 6.3 README 增补：怎么起服务、怎么让 App 指过来、怎么切真实接口
