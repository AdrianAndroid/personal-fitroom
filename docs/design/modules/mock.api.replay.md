# 回放阶梯（`mock.api.replay`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/replay.py`

## 改这里时一起看
- `mock.api.pool`
- `mock.api.fingerprint`

## 负责
- 人工映射 > exact > same_base > same_top > default 的选择
- not_generated 错误

## 不负责
- 生成图片

## 不变量
- 绝不随机返回，同一请求必须稳定命中同一套
- 替换必须写明原因，Web 面板可见

## 踩过的坑
- same_base 会保留上衣/下装/鞋但丢掉包/眼镜，看着像同一个人换了个配饰，要留意用户拿它当「没换衣」

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `tryon2d-full-matrix`
- `tryon-mock-api`
