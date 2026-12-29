# Web 观测台（`mock.api.web`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/web/index.html`

## 改这里时一起看
- `mock.api.store`

## 负责
- 概览
- 请求列表（含来源与原因）
- 任务详情（每张图认成哪件）
- 规则与人工映射
- 重放

## 不负责
- 业务逻辑（只读 /api/*）

## 不变量
- 请求日志与识别明细必须可见、可回溯

## 怎么验证
- `curl -s 127.0.0.1:8787/api/jobs?limit=1`

## 关联变更
- `tryon-mock-api`
- `mock-identify-garment-by-image`
