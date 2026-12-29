# 编号推导（`mock.api.ids`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/ids.py`
- `tools/mock-tryon-api/items.json`

## 改这里时一起看
- `mock.api.replay`

## 负责
- 人像 P0001、单品 I0001–I0020、组合 F0001–F0864 的映射
- 槽位默认值

## 不负责
- 图片文件

## 不变量
- 编号只存在于服务端与测试脚本/Web，客户端永不感知

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `tryon2d-full-matrix`
- `client-never-see-mock-codes`
