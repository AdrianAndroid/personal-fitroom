# 设计

## 0. 一句话

**接口就是真实接口，一个字段都不改；只在它上面多一个扩展参数 `code`。** 带上 `code=F0137` → 直接回放这套编号对应的 8 张真图；不带 `code` → 本地没有生成能力，明确报错（不猜、不瞎配）。

## 1. 接口：真实形状 + 一个扩展参数

### 1.1 建任务

```
POST /v1/tryon/jobs
Content-Type: multipart/form-data

# —— 真实接口原有字段，原样保留 ——
model_image    = <file>   人像参考图
garment_image  = <file>   衣服参考图
category       = top|bottom|shoes|bag|eyewear   可选
views          = 8                              可选

# —— 唯一新增的扩展参数 ——
code           = F0137                          可选，模拟用；带它就回放这套
```

`code` 是**本服务唯一多出来的东西**。其余字段名、类型、语义全部按真实接口，将来直连真服务时把 `code` 去掉即可，请求代码不用重写。

### 1.2 取结果（结构与真实一致）

```
GET /v1/tryon/jobs/{id}

{ "id": "job_20261227_0001", "status": "processing", "progress": 60 }     // 处理中
{ "id": "job_...", "status": "succeeded", "elapsed_ms": 1420,
  "result": {
    "code": "F0141",
    "name": "浅灰短袖 + 蓝直筒牛仔 + 黑短靴 + 黑方型手袋 + 无眼镜",
    "angle_order": ["front","fr45","right","br45","back","bl45","left","fl45"],
    "images": [ { "angle":"front", "url":"http://192.168.1.20:8787/img/F0141/front.jpg",
                  "width":1254, "height":1881 }, ... ]
  },
  "mock": { "requested_code":"F0137", "served_code":"F0141",
            "substitute_reason":"not_generated", "mode":"code" } }
```

`mock` 段是**附加**的：真实服务没有它，App 只读 `status` 与 `result.images[].url`，因此有没有 `mock` 都不影响解析。

### 1.3 兼容层（可选，为了能用 OpenAI SDK 探活）

```
POST /v1/images/generations   { "model":"tryon-mock", "prompt":"…", "n":8,
                                "metadata": { "code": "F0137" } }
→ { "created":…, "data":[{"url":"…","angle":"front"}, …], "mock":{…} }
```

同样是 `metadata.code` 一个扩展参数。

## 2. 服务端行为：两条路，没有第三条

| 请求 | 行为 |
| --- | --- |
| 带 `code`（合法） | 回放该编号那套 8 张图。`processing` 停留 0.8–2.5 s 模拟真实耗时（可调） |
| 带 `code`（不存在 / 越界） | `400`，错误体写「编号不存在，有效范围 F0001–F0864」；**不降级**（这是调用方写错了，掩盖没有好处） |
| 带 `code`，但该套还没生成 | 按第 3 节规则替换一套，并把 `requested_code ≠ served_code` 显式写进响应和日志 |
| 不带 `code` | `422 mock_requires_code`，错误体："本地模拟服务不做真实生成，请传 `code` 参数（或改用真实服务地址）" |

**为什么不带 code 时不做「图片识别猜一套」**：猜错比报错更坏——App 会以为换装成功，实际拿到别的衣服，测试结论直接废掉。图片照传不误，但只作为日志留档。

## 3. 缺图替换：现有 209/864

命中一个还没生成图的编号时，按顺序替换：**同基底已完成套 → 同上装已完成套 → 默认套 `gt-jn-af1-nb-ng`**，写 `requested_code / served_code / substitute_reason`。Web 详情页顶部橙色横幅：「请求 F0137，实返 F0141（该套未生成）」。

替换规则可在 Web 上改（`rules.json > substitute`）：可以关掉自动替换，改成「缺图直接 404」——如果你更希望测试时立刻发现缺口。

## 4. 编号即主键，映射可编辑

- 编号 `F0001`–`F0864`，来源 `manifest.json`（上装-下装-鞋-包-眼镜 五段）；
- **Web 上有一张可编辑映射表**：`编号 → 实际回放哪个编号`。用途：某套还没生成、或某套出图不满意，直接把它指到另一套，不改代码不改资产；
- 映射优先级：**人工映射 > 扫描磁盘结果 > 默认套**。三者都写进 `mock` 段，一眼看出这次为什么是这套。

## 5. 图片怎么处理

上传的 `model_image` / `garment_image` 存到 `data/uploads/<job>/`，只在 Web 详情页当日志证据展示，**不做内容识别**。返回的 8 张图由 `GET /img/{code}/{angle}.jpg` 直接从 `assets/` 读原文件，不复制、不重编码。

## 6. Web 观测台

单页多视图，纯 HTML/CSS/JS，无框架。颜色：绿=原样回放、橙=缺图替换、紫=人工映射、红=失败。

| 页面 | 内容 |
| --- | --- |
| `/` 概览 | 已生成套数/总数、请求总数、今日调用次数、「原样 vs 替换 vs 报错」比例、局域网地址、三条可复制 `curl`（带 code / 不带 code / OpenAI 兼容） |
| `/jobs` 日志 | 每行：时间、`requested → served`、结果色标、耗时、上传图缩略图、客户端 IP |
| `/jobs/{id}` | 左：请求参数原文 + 上传图（可点开大图）；右：返回的 8 张图网格 + 每张编号方位；底部：**改映射**、**重放同一输入** |
| `/rules` | 延迟区间、是否允许自动替换、token 开关、默认套；保存即生效并记改动日志 |
| `/mapping` | 编号 → 实际回放 编号的映射表（异常/未生成/人工），可增删改，附「为什么」字段 |
| `/gallery` | 按上装分组浏览已完成套，点开 8 方位，用来挑一个编号填进请求 |
| `/docs` | 接口文档：字段表、状态码、三种 `curl`、**切真实服务要改哪三处** |

## 7. 数据落盘

```
tools/mock-tryon-api/
  server.py        # 路由、静态文件、启停参数
  replay.py        # 编号解析、磁盘扫描、映射与替换裁决
  store.py         # SQLite：jobs / uploads / mapping / rule_log
  rules.json       # 延迟、替换策略、token、默认套
  mapping.json     # 编号 → 实际回放编号（Web 可编辑）
  web/index.html · app.js · style.css
  data/            # mock.sqlite3、uploads/<job>/
```

```sql
jobs(id PK, created_at, finished_at, status, client_ip, user_agent,
     requested_code, served_code, substitute_reason, mapping_hit, elapsed_ms, error, raw_form)
uploads(id PK, job_id, role, filename, thumb)
mapping(code PK, target_code, note, enabled, updated_at)
rule_log(id PK, at, key, old_value, new_value)
```

## 8. 运行

```bash
cd /Users/zhaojian/code/personal-fitroom
python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
# 打印：本机 http://127.0.0.1:8787 · 局域网 http://192.168.x.x:8787 · 待服务 209/864
```

依赖：Python 3.11+ 标准库 `ThreadingHTTPServer` + `sqlite3`（WAL）+ Pillow（只用于生成缩略图，可省）。无第三方包。

## 9. App 侧接入：只多一个参数

- 现有出图调用加一个 debug 配置 `mockCode: String?`（默认 `nil`）；
- `nil` → 不发 `code`（真实形态，直连真服务时行为一致）；
- 非 `nil` → 同一个请求，多带 `code` 字段；
- 解析只读 `status` + `result.images[].url`，**不依赖 `mock` 段**；
- 切真实服务：换 `baseURL`、加鉴权头、`mockCode` 置 `nil`。三处。

## 10. 取舍

| 取舍 | 理由 |
| --- | --- |
| `code` 做成真实接口的扩展参数，不另开 `/mock/` 端点 | 一套契约两用；App 不用写两套分支 |
| 不带 `code` 直接报错，不做图片猜编号 | 猜错会让测试结论失真；报错至少是显式的 |
| 编号映射可在 Web 上改 | 素材没补齐时用它兜住；也不用改资产就能换一套图 |
| 缺图替换显式标注 | `requested ≠ served` 必须在响应里可见，否则测出来的结果没法解释 |
| 上传图只留档不解析 | 省掉一整条识别链的计算与误判风险；识别是真实服务的事 |