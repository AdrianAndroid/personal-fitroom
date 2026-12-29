# 运行规则（`mock.api.rules`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/rules.json`

## 改这里时一起看
- `mock.api.routes`
- `mock.api.fingerprint`

## 负责
- 兜底开关
- 识别阈值
- 模拟延迟区间
- 默认槽位

## 不负责
- 代码里的常量

## 不变量
- 可在 Web 面板在线改，改完即时生效

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `tryon-mock-api`
