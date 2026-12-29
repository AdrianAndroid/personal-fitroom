# 自动化测试编排（`tool.autotest`）

- 面：`toolchain` ｜ 层：`infra` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `scripts/run-autotest.sh`
- `scripts/seed-test-data.py`
- `scripts/test-mock-api.sh`

## 改这里时一起看
- `tool.project`
- `mock.api.pool`

## 负责
- 契约测试 → 模拟器 → 真机三段
- 测试后恢复测试数据并清空成品

## 不负责
- 用例内容

## 不变量
- 测试完 App 不许是空库；成品可清空

## 怎么验证
- `bash scripts/run-autotest.sh --device-only`

## 关联变更
- `app-no-bundled-assets`
