# HTTP 路由与契约（`mock.api.routes`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/server.py`

## 改这里时一起看
- `mock.api.replay`
- `mock.api.fingerprint`
- `mock.api.ids`

## 负责
- POST /v1/tryon/jobs（multipart 建任务）
- GET /v1/tryon/jobs/{id}（状态与图片）
- GET /img/{code}/{angle}.jpg
- /api/* 观测台接口与 /healthz
- 响应里的 mock 块（附加字段，App 不依赖）

## 不负责
- 编号推导（→ mock.api.ids）
- 选哪套（→ mock.api.replay）
- 认单品（→ mock.api.fingerprint）

## 不变量
- 契约与真实 AI 出图 API 同形：一段式建任务 → 轮询 → 下载
- mock 附加字段只做观测，App 不解析

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `tryon-mock-api`
- `mock-identify-garment-by-image`
