# 素材生成流水线（`tool.matrix`）

- 面：`toolchain` ｜ 层：`infra` ｜ 状态：进行中
- 更新：2026-12-29

## 入口
- `scripts/gen-combos.py`
- `scripts/build-manifest.py`
- `scripts/next-batch.py`

## 改这里时一起看
- `mock.api.pool`

## 负责
- 组合枚举与 manifest
- 分批生成队列
- 编号落盘

## 不负责
- 在线服务（离线批处理）

## 不变量
- 所有成品按编号命名，可跨会话续跑

## 踩过的坑
- 864 套里还有 655 套未生成；补生成按 manifest 的 images_ready 判定进度

## 怎么验证
- `python3 scripts/build-manifest.py --check`

## 关联变更
- `tryon2d-full-matrix`
