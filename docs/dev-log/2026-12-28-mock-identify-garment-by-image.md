# 2026-12-28 模拟服务按图片内容认单品

## 起因
手机端换上衣，模特衣服不变。抓请求：两次上衣字节不同（37490B / 7769B），但都没有 `garment_ids`，
服务端按 `fallback_on_missing_code` 一律回 `F0001`，两次成品 `front.jpg` 的 sha 完全一样。

## 做法
- `tools/mock-tryon-api/fingerprint.py`
  - dHash：灰度 → 17×16 → 相邻像素比较 → 256 bit；
  - 两条解码路径：Pillow（快）/ `sips` 转 BMP + 标准库解（服务实际跑的是系统 `/usr/bin/python3`，没 Pillow）；
  - 索引按「单品目录下所有视图」建（鞋没有 front.jpg，只有 three-quarter.jpg）；
  - 判定：同品类池内取该件最小距离，`best ≤ 12` 且 `次优-best ≥ 20` 才认。
- `server.py`：`create_job` 先把上传图落盘，再逐张认单品；上衣/下装/鞋认全才采用，
  包/眼镜认不出按「不背/不戴」补全；任务写 `code_source` + `recognized_json`。
- `store.py`：老库自动 `ALTER TABLE jobs ADD COLUMN`。
- `web/index.html`：请求列表加「来源」列，任务详情加识别明细表。
- `scripts/test-mock-api.sh`：新增 1b/1c 两组断言（换衣真换图、认不出仍兜底），并把 1) 改成按内容识别。
- App：修 `TryOn2DService` 缓存签名，上装维度把 `.outerwear` 算进去。

## 实测
- 手机那两次真实上传：上衣分别认出 I0001 / I0002，其余四件一致；现在分别回 F0006 / F0150，front 字节不同。
- 索引 95 个视图 / 18 件（I0013 不背包、I0017 不戴镜无图）；精确命中 0–3，次优 39–109。
- `bash scripts/test-mock-api.sh` 全绿（含 24 条旧断言）。
