# 图池与素材（`mock.api.pool`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：进行中
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/pool/manifest.json`

## 改这里时一起看
- `mock.api.replay`
- `tool.matrix`

## 负责
- 864 套组合 × 8 方位的清单
- 已生成 209 套的判定（images_ready）

## 不负责
- 生成图片的流程（→ tool.matrix）

## 不变量
- 成品必须由单品组合推导，不得作为入参
- 池子与服务器同级，只服务这个 mock，不进 App 包

## 踩过的坑
- 54 个「上衣×下装×鞋」基底都有不背包不戴镜的成品，所以换衣一定换图；带包/眼镜的组合还有 655 套没生成

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `tryon2d-full-matrix`
- `full-matrix-ai-assets`
