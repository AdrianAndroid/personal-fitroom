# 任务与映射持久化（`mock.api.store`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/store.py`

## 改这里时一起看
- `mock.api.routes`

## 负责
- SQLite：jobs / uploads / mapping
- 老库自动补列
- 延迟区间与统计

## 不负责
- 图片文件（pool 与 uploads 目录）

## 不变量
- 重启后历史请求仍在

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `tryon-mock-api`
