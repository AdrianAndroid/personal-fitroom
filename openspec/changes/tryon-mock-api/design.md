# 设计

## 0. 一句话

一个本地 HTTP 服务：**收到（人像图 + 衣服图），认得出这是哪件衣服，于是返回这套搭配在 864 矩阵里对应的那 8 张真图**；全程可观测，认不出的地方可以人工改绑。

## 1. 问题本质：为什么不能"随便返回"

现有资产是 **864 套完整搭配**（上装 × 下装 × 鞋 × 包 × 眼镜），每套 8 个方位。而 App 的一次请求只带 **人像 + 一件衣服**。

两边不是同一个粒度，中间缺两步：

1. **认货**：上传的那张图，是 6 件上装里的哪一件？（也可能是下装 / 鞋 / 包 / 眼镜）
2. **补全**：只认出一件，剩下四个维度拿什么填，才能落到唯一一个编号上？

这两步做不好，就会「上装对、下装瞎填」，也就是用户说的**瞎返回**。所以设计的主角不是 HTTP，而是这两步的**确定性规则 + 可人工纠正的落点**。

## 2. 单品词表：App 的 18 套素材 ↔ 矩阵的 20 个单品

App 衣橱的种子素材来自 `test-assets/garment-multiview/`（18 套，每类 3 套可互换）；矩阵用的是 20 个单品 id。两者**不是一一对应**，必须显式建表，否则识别出来也落不到位。

| test-assets 目录 | 矩阵单品 | 精确度 | 说明 |
| --- | --- | --- | --- |
| `17-gray-tshirt-360` | `gt` | 精确 | 灰色短袖 |
| `09-green-hoodie` | `gh` | 精确 | 绿色连帽卫衣 |
| `18-dark-henley-360` | `dh` | 精确 | 深灰亨利衫 |
| `02-blue-jacket` | `bj` | 精确 | 蓝牛仔外套 |
| `10-olive-trench-coat` | `ot` | 精确 | 橄榄风衣 |
| `06-vest-360` | `ve` | **近似** | 荧光背心 vs 米白针织衫，版型差得远 |
| `01-jeans` | `jn` | 精确 | 蓝直筒牛仔 |
| `07-tan-trousers` | `tt` | **近似** | 卡其阔腿裤 vs 黑色紧身裤，颜色版型都不同 |
| `08-orange-shorts` | `os` | **近似** | 橙色工装短裤 vs 卡其工装短裤，同版型不同色 |
| `03-sneakers` | `af1` | 精确 | 白色 Air Force 1 |
| `13-air-max-90` | `am90` | 精确 | 灰 Air Max 90 |
| `14-dunk-low` | `dk` | **近似** | 黑白 Dunk Low vs 黑短靴 |
| `04-leather-bag` | `tabby26` | 精确 | Coach Tabby 26 |
| `15-brooklyn-bag` | `brooklyn28` | 精确 | Coach Brooklyn 28 |
| `16-swing-zip-bag` | `swing-zip` | 精确 | Coach Swing Zip |
| `05-sunglasses` | `wayfarer` | 精确 | Ray-Ban Wayfarer |
| `11-aviator-sunglasses` | `aviator` | 精确 | Ray-Ban Aviator |
| `12-clubmaster-sunglasses` | `clubmaster` | 精确 | Ray-Ban Clubmaster |

规则：

- 命中「精确」项 → 直接采信该单品；
- 命中「近似」项 → 默认仍采信，但日志与 Web 上打**黄色 `approximate` 标记**；`rules.json` 里可一键关掉「允许近似自动采用」，关掉后按该类别默认值补全并标 `approximate_rejected`；
- 矩阵里有、App 里没有对应素材的单品（`ve`、`tt` 若按上面的近似关闭处理），只能靠 `hint` 或默认补全进入，属于预期行为。

## 3. 五级匹配链路（每一级都记日志）

按优先级依次尝试，命中即停，并把「为什么是这个结果」完整记录成链路明细：

| 级 | 名称 | 判据 | 日志 `matched_by` |
| --- | --- | --- | --- |
| 1 | 显式指定 | 请求带 `code=F0137` 或 `top=gh&bottom=jn` 之类字段，直接组编号 | `explicit` |
| 2 | 单件提示 | 请求带 `hint=gh` 或 `category=top` + 已知款名 | `hint` |
| 3 | 文件哈希 | 上传图 `sha256` 命中单品指纹库 | `sha256` |
| 4 | 感知指纹 | `dHash` 汉明距离 ≤ 阈值（默认 8/64）**且** 灰度 `MSE` ≤ 阈值（默认 900） | `fingerprint` |
| 5 | 人工绑定 | 该图的指纹簇曾被人工指定过单品 | `binding` |
| 6 | 兜底 | 以上全不中，按 `rules.json` 的类别默认值补全 | `fallback` |

**指纹怎么算（零依赖、可解释）：**

- `sha256`：字节级，App 若原样上传素材副本则一击命中，最快最准；
- `dHash`：Pillow 转灰度 → 缩到 9×8 → 相邻像素比较得 64 bit，抗重编码/轻微缩放；
- `MSE`：缩到 16×16 灰度后逐像素均方差，防止「两张都是白底黑包」被 dHash 误判成同款；
- 单品指纹库：对每个单品的**所有方位图**都建指纹（例如 `09-green-hoodie` 有 front/back/hood/pocket/fabric 五张），任一张命中即认定该单品。这样 App 上传「背面那件卫衣」也能认出来，而不是只认正面。

**人像匹配**：864 套全是同一位模特。上传人像图与 `test-assets/avatars/model-001/views/*` 六视图做同样比对，只用于日志标注 `profile_match=true/false`，**不参与组合选择**（不做阻断），因为矩阵只有一个人像，挡了没有意义。

## 4. 补全规则：一件衣服 → 一个编号

```
id = top + "-" + bottom + "-" + shoes + "-" + bag + "-" + eyewear
```

- 已识别的单品直接占位；
- 未识别的维度按 `rules.json > defaults` 取默认值，出厂默认：
  - `top: gt` · `bottom: jn` · `shoes: af1` · `bag: nb` · `eyewear: ng`
  - 这套默认值恰好等于 `F0001` 的基底（`gt-jn-af1-nb-ng`），是最「干净」的一套，便于肉眼核对；
- `bag` 与 `eyewear` 的默认是 `nb` / `ng`（不背、不戴），保证「只换一件上衣」的请求不会莫名其妙多出包和墨镜；
- 任何被默认填充的维度，日志 `filled_by_default` 字段里逐项列出，Web 上灰底显示。

## 5. 缺图降级：这套还没生成怎么办

现在只有 209/864 套有图。请求命中一个 `pending` 套时的处理顺序：

1. 同基底（上装+下装+鞋相同）里找 `done` 的最近一套，替换包的维度；
2. 同上装里找最近 `done` 的套；
3. 退回默认套 `gt-jn-af1-nb-ng`；
4. 以上都没有 → 500，并在日志里标明「无可用图」。

替换发生时日志写 `requested_code`（本来该返回的）+ `served_code`（实际返回的）+ `substitute_reason`，Web 详情页顶部用橙色横幅明示：「请求 F0137，实返 F0141（该套未生成）」。**这是「不瞎返回」的另一半：宁可显式降级，也不假装命中。**

## 6. API 规格（模仿真实接口）

### 6.1 异步任务式（主用）

```
POST /v1/tryon/jobs
Content-Type: multipart/form-data
  model_image   = <人像图文件>        必填
  garment_image = <衣服图文件>        必填
  garment_image_2..N = <其它单品图>   可选（下装/鞋/包/镜各一张）
  category      = top|bottom|shoes|bag|eyewear   可选，第一张衣服图的类别
  hint          = gh | F0137 | gh-jn-af1         可选，跳过识别直接指定
  views         = 8                              可选，默认 8
  code          = F0137                          可选，直取该编号（最高优先级）
→ 202
{ "id": "job_20261227_0001", "status": "processing", "created_at": "2026-12-27T10:00:00+08:00" }
```

```
GET /v1/tryon/jobs/{id}
→ 200（处理中）
{ "id": "job_...", "status": "processing", "progress": 60 }
→ 200（完成）
{
  "id": "job_...",
  "status": "succeeded",
  "elapsed_ms": 1840,
  "result": {
    "code": "F0141",
    "requested_code": "F0137",
    "name": "浅灰短袖 + 蓝直筒牛仔 + 黑短靴 + 黑方型手袋 + 无眼镜",
    "angle_order": ["front","fr45","right","br45","back","bl45","left","fl45"],
    "images": [
      { "angle": "front", "url": "http://192.168.1.20:8787/img/F0141/front.jpg", "width": 1254, "height": 1881 },
      ...
    ]
  },
  "meta": {
    "matched_by": "fingerprint",
    "garment": { "item": "gh", "source": "09-green-hoodie", "distance": 3, "approximate": false },
    "filled_by_default": ["bottom","bag","eyewear"],
    "substitute_reason": null
  }
}
→ 404（id 不存在） / 409（未完成却取 result）
```

### 6.2 同步 OpenAI 风格（兼容层）

```
POST /v1/images/generations
Content-Type: application/json
{ "model": "tryon-mock", "prompt": "穿上这件绿色卫衣", "n": 8, "size": "1254x1881",
  "metadata": { "hint": "gh", "code": null } }
→ 200
{ "created": 1766800000,
  "data": [ { "url": ".../img/F0141/front.jpg", "angle": "front", "revised_prompt": "..." }, ... ],
  "meta": { "code": "F0141", "matched_by": "hint" } }
```

带 multipart 上传时（`?upload=1`）走同一匹配链路，只是把结果包成 OpenAI 形状。

### 6.3 静态图与其它端点

| 端点 | 用途 |
| --- | --- |
| `GET /img/{code}/{angle}.jpg` | 真图直出，支持 `Range`、`ETag`、`Cache-Control: max-age=86400` |
| `GET /v1/models` | 返回 `["tryon-mock"]`，给跑 OpenAI SDK 的客户端探活 |
| `GET /healthz` | `{"ok":true,"served":209,"total":864}` |
| `GET /api/jobs`、`GET /api/jobs/{id}` | Web 用，比 `/v1/` 多带链路明细 |
| `POST /api/bindings`、`POST /api/rules` | Web 编辑用 |

### 6.4 真实感细节

- **延迟**：`processing` 至少停留 0.8–2.5 s（`rules.json > latency_ms` 可调），避免 App 把「同步必成功」写死；
- **错误码**：401 缺 token（`rules.json > require_token=true` 时）、400 缺必填字段、413 图超 12 MB、415 非 jpg/png/webp、422 图无法识别且不允许兜底；
- **任务过期**：`data/jobs` 内存表 + SQLite 双写，重启后可查历史日志，但 `processing` 的僵尸任务启动时标 `failed`（`restart_lost`）；
- **字段命名**：与真实垂类接口（FASHN / Kling / 即梦 一类）的 `id / status / output.url` 形状一致，切换时只改 `baseURL` 与鉴权头。

## 7. Web 观测台

单页多视图，纯 HTML/CSS/JS，无框架无构建，直接读 `/api/*`。

| 页面 | 内容 |
| --- | --- |
| `/` 概览 | 已完成/总套数、请求总数、今日命中率、五级匹配分布条、监听地址与局域网 IP、三条可直接复制的 `curl` |
| `/jobs` 日志列表 | 分页 + 按状态/匹配方式/时间筛选；每行：缩略图、时间、`requested_code → served_code`、`matched_by` 色标、耗时、降级标记 |
| `/jobs/{id}` 详情 | 左：上传的人像图与衣服图（原图可点开）；**匹配链路逐步明细**（每个候选单品与本次上传图的 dHash 距离、MSE、最终裁决）；右：返回的 8 张图网格 + 每张的编号与方位名。底部两个操作：**改绑**（把本次上传图指定为某单品或某固定编号）、**重放**（用同一份输入 + 新规则再跑一次，用来验证改绑效果） |
| `/rules` 规则 | 默认补全五维下拉、指纹阈值、延迟区间、是否允许近似采用、是否要求 token；保存即写 `rules.json`，并记一条改动日志 |
| `/bindings` 人工绑定 | 表一：指纹簇 → 单品（附代表缩略图、命中次数）；表二：强制绑定「这张图 / 这个 sha → 永远返回 Fxxxx」。可新增、删除、禁用 |
| `/gallery` 图库 | 按上装分组列出已完成的套，点开看 8 方位大图；用来人工挑一套当绑定目标 |
| `/docs` 接口文档 | 手写：端点、字段、状态码、`curl` 示例、**切真实接口时要改哪两项配置** |

配色约定（贯穿全站）：绿 = 精确命中；黄 = `approximate` 近似；橙 = 降级替换；灰 = 默认填充；红 = 失败。

## 8. 数据落盘

```
tools/mock-tryon-api/
  server.py         # 路由 + 静态文件 + 启停参数
  matcher.py        # 指纹计算、单品库、五级链路、补全与降级
  store.py          # SQLite：jobs / uploads / bindings / rule_log
  rules.json        # 可编辑规则（默认补全、阈值、延迟、token、近似策略）
  item-map.json     # 第 2 节的对照表（可编辑）
  web/index.html · app.js · style.css
  data/             # 运行时生成：mock.sqlite3、uploads/<job>、thumbs/
```

SQLite 表：

```sql
jobs(id TEXT PK, created_at, finished_at, status, mode, client_ip, user_agent,
     requested_code, served_code, matched_by, substitute_reason, filled_by_default,
     elapsed_ms, error, raw_query)
uploads(id INTEGER PK, job_id, role, filename, sha256, dhash, mse_vec, thumb,
        matched_item, matched_source, distance, approximate)
bindings(id INTEGER PK, kind TEXT, sha256, dhash, item, code_override, note, enabled, created_at)
rule_log(id INTEGER PK, at, key, old_value, new_value, source)
```

日志保留策略：不自动清理；`/api/prune?before=YYYY-MM-DD` 手动裁；缩略图 128px 落盘，原图保留 30 天可配。

## 9. 运行

```bash
cd /Users/zhaojian/code/personal-fitroom
python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
# 启动即打印：本机 http://127.0.0.1:8787  ·  局域网 http://192.168.x.x:8787  ·  待服务套数 209/864
```

依赖：Python 3.11+（仓库现有）、Pillow 13、numpy 2.5（已装）。`ThreadingHTTPServer` + `sqlite3`（WAL）即可，无第三方包。

## 10. App 侧接入（收尾任务，不改 App 逻辑）

- 新增一个 `MockTryOnEndpoint` 配置：`baseURL`（默认填 Mac 的局域网 IP:8787）、`useAsync`（true 走 jobs 轮询）；
- 上传：把「人像 8 方位里的 front」+「衣服 8 方位里的 front」作为 `model_image` / `garment_image`；其它已录单品可选一并传；
- 解析：读 `result.images[].url` 直接下载，落到现有素材缓存目录，走与真实接口完全相同的解码路径；
- 切换真实接口时：只改 `baseURL` 与鉴权头（`Authorization`），代码路径不变。

## 11. 取舍与风险

| 取舍 | 理由 |
| --- | --- |
| 不做真出图，只回放 | 用户要的是确定性测试数据；真实接口慢且花钱 |
| 五级链路而不是「先猜后返回」 | 用户明确「不要瞎返回」；链路明细可审计、可人工纠正 |
| 认不出就显式兜底并标 `fallback` | 静默猜错比显式降级更有害，测试时会误判 App 逻辑 |
| 允许「近似对应」（ve/tt/os/dk）但可关闭 | 现有素材与矩阵单品并非完全同一款，先跑通再收紧；关闭开关留好 |
| 单进程 + SQLite，不做多实例 | 局域网自用，单人调试；多实例只会让日志分裂 |
| 图库直接读 `assets/`，不复制 | 1.2 GB 不能有第二份；缺图判定也直接复用磁盘状态 |
