# mock-tryon-api

本地模拟试衣出图服务。接口形状与真实出图接口一致（multipart 建任务 → 轮询 → 取图片 URL），
只在上面多一层**素材编号**参数，供脚本与 Web 指定「这次回放哪一套」。成品由单品组合推导，不作为入参。

## 启动

```bash
python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
# 可选：--assets /path/to/repo   指定资产根（默认按本文件位置推导仓库根）
```

启动后打开 `http://127.0.0.1:8787` 是 Web 面板；真机连 `http://<Mac 局域网 IP>:8787`。

## 目录

```
server.py   路由与业务
ids.py      编号词表 + 单品组合推导
replay.py   读 pool/manifest.json 取图、缺图替换阶梯
store.py    SQLite：jobs / uploads / mapping / rule_log
items.json  1 人像 + 20 单品编号表（中文名可改，不影响推导）
rules.json  延迟区间、无编号兜底、自动替换、默认五维
pool/       服务专用图池（队列、清单、864 套目录）—— 图片不入 git
web/        单页 Web 面板
data/       运行时：mock.sqlite3、uploads/（gitignore）
```

## 接口

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/v1/tryon/jobs` | multipart：`model_image`、`garment_image`、`garment_image_2..N`、`category`、`views`；可选 `model_id`、`garment_ids` → 202 `{id}` |
| GET | `/v1/tryon/jobs/{id}` | `processing{progress}` / `succeeded{result.images[]}` / `cancelled` |
| DELETE | `/v1/tryon/jobs/{id}` | 取消 |
| GET | `/img/{code}/{angle}.jpg` | 成品图（ETag/长缓存） |
| GET | `/v1/models` | `["tryon-mock"]` |
| GET | `/healthz` | `{ok,served,total}` |
| POST | `/v1/images/generations` | OpenAI 兼容层（编号放 `metadata`） |

编号是可选的：不带时按 `rules.fallback_on_missing_code` 回放兜底套（默认 `F0001`），响应标
`substitute_reason="no_code_default"`；关掉兜底则返回 422 `mock_requires_code`。服务**不通过图片内容猜编号**。

## 验收

```bash
./scripts/test-mock-api.sh          # 6 条断言，退出码 0 为通过
```

## 切到真实服务要改三处

1. App 的 `baseURL`；
2. 鉴权头（真实接口要）；
3. 不带 `model_id` / `garment_ids`（本来就默认不带）。
