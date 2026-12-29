# 按图片认单品（dHash）（`mock.api.fingerprint`）

- 面：`mock-api` ｜ 层：`service` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `tools/mock-tryon-api/fingerprint.py`

## 改这里时一起看
- `mock.api.ids`
- `mock.api.pool`

## 负责
- 256 bit 结构指纹
- 按品类分池取最小距离
- 距离与间距双阈值判定
- 指纹索引缓存

## 不负责
- 组合推导（→ mock.api.replay）

## 不变量
- 只发图片的请求也要能认出单品；判不出就兜底并标 code_source=default
- App 请求里没有任何编号

## 踩过的坑
- 鞋目录没有 front.jpg，索引必须收录每件的所有视图，否则会错配成别的品类
- 系统 /usr/bin/python3 没有 Pillow，服务走 sips 转 BMP 解码；换解码器要重建索引（decoder 字段会自动触发）

## 怎么验证
- `scripts/test-mock-api.sh`

## 关联变更
- `mock-identify-garment-by-image`
