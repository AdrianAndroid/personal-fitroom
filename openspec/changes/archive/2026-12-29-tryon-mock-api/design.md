# 设计

## 0. 一句话

**接口就是真实接口，一个字段都不改；只在它上面多一组「编号」参数。** 真实形态传 `model_image` + `garment_image` 两张图；模拟形态传 `model_id` + `garment_ids`——**人像有编号、每件单品有编号**。服务器把「人 + 衣服」这组编号解析成一套搭配（F 编号），回放那 8 张真图。

## 1. 为什么人和衣服也要编号

真实接口的语义是「这个人 + 这件衣服 → 出穿上的样子」。要模拟这件事，光有一个 `F0137` 是不够的——`F0137` 是**五件单品的完整搭配**，而调用方手里只有「一个人 + 一件衣服」。

所以需要两层编号：

| 层 | 编号 | 表达什么 | 谁用 |
| --- | --- | --- | --- |
| 素材层 | `P0001` 人像、`I0001`–`I0020` 单品 | 「哪张人像」「哪件衣服」 | 请求入参（模拟形态） |
| 结果层 | `F0001`–`F0864` | 「这套完整搭配的 8 张图」 | 响应结果、资产目录 |

请求只送素材（人像 + 单品），成品由单品组合*推出来*，调用方永远拿不到、也不需要知道 `F` 编号——这才是真实接口「输入图 → 推理 → 输出图」的模拟版。**不提供任何「直接索取某一套成品」的入口。**

## 2. 编号体系

### 2.1 人像 `P`

| 编号 | 素材 | 说明 |
| --- | --- | --- |
| `P0001` | `test-assets/avatars/model-001`（六视图） | 目前唯一模特；864 套图全是她 |

预留 `P0002+` 给将来多人像。当前传除了 `P0001` 以外的编号 → 400（没有对应资产，不假装）。

### 2.2 单品 `I`（20 个，与矩阵单品一一对应）

| 编号 | 类别 | 矩阵 id | 中文名 |
| --- | --- | --- | --- |
| `I0001` | 上装 top | `gt` | 浅灰短袖 |
| `I0002` | 上装 top | `gh` | 绿色连帽卫衣 |
| `I0003` | 上装 top | `dh` | 深灰亨利衫 |
| `I0004` | 上装 top | `ve` | 米白针织衫 |
| `I0005` | 上装 top | `bj` | 蓝牛仔外套 |
| `I0006` | 上装 top | `ot` | 橄榄风衣 |
| `I0007` | 下装 bottom | `jn` | 蓝直筒牛仔 |
| `I0008` | 下装 bottom | `tt` | 黑色紧身裤 |
| `I0009` | 下装 bottom | `os` | 卡其工装短裤 |
| `I0010` | 鞋 shoes | `af1` | 白色空军一号 |
| `I0011` | 鞋 shoes | `am90` | 灰 Air Max 90 |
| `I0012` | 鞋 shoes | `dk` | 黑色短靴 |
| `I0013` | 包 bag | `nb` | 不背包 |
| `I0014` | 包 bag | `tabby26` | 黑色 Tabby 26 手提 |
| `I0015` | 包 bag | `brooklyn28` | 棕色 Brooklyn 28 单肩 |
| `I0016` | 包 bag | `swing-zip` | 黑色方型手袋 |
| `I0017` | 眼镜 eyewear | `ng` | 不戴眼镜 |
| `I0018` | 眼镜 eyewear | `wayfarer` | 黑框 Wayfarer |
| `I0019` | 眼镜 eyewear | `aviator` | 飞行员 |
| `I0020` | 眼镜 eyewear | `clubmaster` | 半框 Clubmaster |

- 编号**按类别顺序固定**、永不变动；新增单品只能追加 `I0021+`；
- `I0013` / `I0017`（不背包 / 不戴眼镜）是**真实可取的值**，因为矩阵里确实有这两类「无」态，请求需要能表达它；
- 词表落 `items.json`，Web 上可改中文名与别名（如 `gh`、`green-hoodie` 都能认），但编号本身不可改。

### 2.3 解析算法（素材层 → 结果层）

```
1. 收集请求给的编号：model_id（默认 P0001）+ garment_ids（1..5 个）
2. 按每个 I 编号的类别，落到 top / bottom / shoes / bag / eyewear 五个槽
   - 同一类别给了两个 → 400 duplicate_category（不静默取一个）
3. 空槽用默认值补：top=gt(I0001) · bottom=jn(I0007) · shoes=af1(I0010)
                   · bag=nb(I0013) · eyewear=ng(I0017)
4. 五段拼成组合 id → 查 manifest 得 F 编号
5. 该 F 套有图 → 直接回放；没图 → 按第 4 节替换
```

「只传一件绿卫衣」`garment_ids=I0002` → 补全成 `gh-jn-af1-nb-ng` → `F0145`。这就是「上传人 + 一件衣服，拿到穿上的样子」的模拟版。

## 3. 接口：真实字段全部保留 + 编号参数

### 3.1 建任务

```
POST /v1/tryon/jobs
Content-Type: multipart/form-data

# —— 真实接口原有字段，原样保留 ——
model_image    = <file>   人像参考图
garment_image  = <file>   衣服参考图
garment_image_2..N = <file>  其它单品图（可选）
category       = top|bottom|shoes|bag|eyewear
views          = 8

# —— 新增的编号参数（模拟用，与上面的图片一一对应）——
model_id       = P0001              人像编号
garment_ids    = I0002              单品编号，逗号分隔，至少 1 个、最多 5 个
```

**没有 `code`（成品编号）这个参数。** 成品是服务端根据单品组合算出来的结果，不是调用方能直接要的东西。五个维度都齐 → 精确对应一套；不齐 → 补默认值成一套。

**编号是可选的、面向测试者的参数**：App 是真实客户端，只上传图片、不带编号；带编号的场合是 `curl`、自动化脚本与 Web，用来指定「这次要回放哪一套」。不带编号时服务按兜底策略回放（5.3），既不报错也不猜。

### 3.2 取结果（结构与真实一致）

```
GET /v1/tryon/jobs/{id}

{ "id":"job_...", "status":"succeeded", "elapsed_ms":1420,
  "result": {
    "code":"F0145",
    "name":"绿色连帽卫衣 + 蓝直筒牛仔 + 白色空军一号 + 不背包 + 不戴眼镜",
    "angle_order":["front","fr45","right","br45","back","bl45","left","fl45"],
    "images":[ {"angle":"front","url":"http://192.168.1.20:8787/img/F0145/front.jpg",
                "width":1254,"height":1881}, ... ]
  },
  "mock": {
    "requested": { "model_id":"P0001", "garment_ids":["I0002"] },
    "simulated_delay_ms": 3120,
    "resolved":  { "top":"gh","bottom":"jn","shoes":"af1","bag":"nb","eyewear":"ng" },
    "filled_by_default":["bottom","shoes","bag","eyewear"],
    "requested_code":"F0145", "served_code":"F0145", "substitute_reason":null }
}
```

`mock` 段是附加信息：真实服务没有它，App 只读 `status` 与 `result.images[].url`，所以有没有它都不影响解析。

### 3.3 兼容层（可选，给 OpenAI SDK 探活）

```
POST /v1/images/generations
{ "model":"tryon-mock", "prompt":"…", "n":8, "size":"1254x1881",
  "metadata": { "model_id":"P0001", "garment_ids":["I0002"] } }
→ { "created":…, "data":[{"url":"…","angle":"front"}, …], "mock":{…} }
```

## 4. 行为矩阵

| 请求 | 结果 |
| --- | --- |
| `garment_ids=I0002`（只给一件绿卫衣） | 补 `jn/af1/nb/ng` → `F0145` 回放，`filled_by_default` 列出补的四维 |
| `garment_ids=I0002,I0009` | 补 `af1/nb/ng` → 对应 F 套 |
| `garment_ids` 五件齐 | 精确对应唯一一套 |
| `garment_ids=I0002,I0002` | `400 duplicate_category`（同一槽两个值，静默取一个会让结果不可解释） |
| `garment_ids=I0099` | `400 item_not_found` |
| `model_id=P0002` | `400 model_not_found`（当前只有 P0001） |
| 算出的套还没生成图 | 按第 5 节替换：人工映射 → 同基底 → 同上装 → 默认套；写 `requested_code / served_code / substitute_reason` |
| 只有图片、没有任何编号 | 回放兜底套（默认 `F0001`），200 + `substitute_reason="no_code_default"`；Web 关掉兜底则 `422 mock_requires_code` |
| 编号给了但组合里有一件在矩阵里不存在 | 不可能发生：20 个单品的任意组合都在 864 全排列内；只有编号本身拼错才会 400 |

**只有图片时为什么不猜、也不报错**：猜错会让 App 以为换装成功、实际拿到别的衣服，测试结论作废；但直接报错等于真实客户端链路无法测（App 只能发图片，编号是测试方的工具）。所以折中：不猜内容，按兜底套回放并显式标 `no_code_default`，客户端链路可测、结果可解释。图片照传不误，存为日志证据。

### 4.1 延迟：随机、一次抽定、可配

真实出图接口的耗时是不确定的，所以延迟也要随机，但要「一次抽定」，不能每次轮询都变——否则 App 会看到进度忽快忽慢这种假象。

```
建任务时：d = uniform(min_ms, max_ms)          # 抽一次，写进 job 记录
轮询时：  now < created_at + d  → processing（progress 按时间线性给 0–99）
          now ≥ created_at + d  → succeeded
```

- 默认区间 **1500–4500 ms**（比真实快，便于自动化测试连打；可调）；
- `/rules` 上可改下限与上限，**0–60000 ms** 任意组合；上下限相等即固定延迟；设成 `0–0` 就完全关掉延迟（压测用）；
- 保存后立即对新任务生效，已有任务保持创建时抽到的值；
- 响应 `mock.simulated_delay_ms` 回报这次实际等了多久，便于对照 App 侧超时设置是否合理；
- 轮询间隔不做限制，但同一个任务多次轮询 `status` 变化只能发生一次。

## 5. 缺图替换（现状 209/864）

替换阶梯：**人工映射 → 同基底已完成套 → 同上装已完成套 → 默认套 F0001**。每一跳都写进 `mock`。Web 详情页顶部橙色横幅：「请求 F0145，实返 F0147（该套未生成）」。自动替换可在 `/rules` 关掉，关掉后缺图直接 `404 not_generated`。

## 6. Web 观测台

单页多视图，纯 HTML/CSS/JS。颜色：绿=原样回放、橙=缺图替换、紫=人工映射、红=失败。

| 页面 | 内容 |
| --- | --- |
| `/` 概览 | 已生成套数/总数、请求总数、今日次数、原样/替换/失败比例、局域网地址、三条可复制 `curl`（人+一件单品 / 人+整套 / OpenAI 兼容） |
| `/items` 素材编号表 | 1 个人像 + 20 个单品：编号、类别、中文名、代表缩略图、该单品被请求次数；点开看该单品出现在哪些 F 套里。**这是「人和衣服的编号」的可见入口** |
| `/jobs` 日志 | 时间、`requested`（传了哪些 I 编号）→ 服务端算出并返回的套、色标、耗时、缩略图、IP；按状态/替换/时间筛选分页 |
| `/jobs/{id}` 详情 | 左：请求参数 + 上传图（可点开原图）+ **解析过程**（哪几维来自编号、哪几维默认补、最终组合 id）；右：返回的 8 张图网格。底部：**改映射**、**重放同一输入** |
| `/rules` | **随机延迟下限/上限（0–60000 ms，可等值固定、可 0–0 关闭）**、自动替换开关、token、默认五维；保存即生效，并显示当前生效值 |
| `/mapping` | 编号 → 实际回放编号的人工映射表（未生成 / 出图不满意时用），含备注 |
| `/gallery` | 按上装分组浏览已完成套，点开 8 方位，**仅供人工核对用，不作为请求入口** |
| `/docs` | 字段表、状态码、三类 `curl`、**切真实服务要改哪三处** |

## 6.5 App 侧：生成中状态（必须有，而且不能只转圈）

试穿页 `TryOn2DView` 现在是「选单品 → 显示本地方位图」，没有生成态。接上出图接口后要加一个页面内状态机，**不弹窗**——结果要占主图区，弹窗会来回跳。

```
idle ──点试穿/换单品──▶ generating ──成功──▶ result
                            │                 │
                            ├─取消/超时──▶ failed(retryable) ──重试──▶ generating
                            └─切走再回──▶ 读持久化 jobId 续轮询
```

**布局（generating 态，覆盖主图区，不遮导航）**

```
┌───────────────────────────────┐
│  当前穿搭图 .blur(18) + 白遮罩 25%   │
│                               │
│           ◯  62%              │   ← 确定型进度环（不是无限 spinner）
│      正在生成 8 个方位            │
│      已就绪 3/8                │   ← 下载阶段按张计数
│                               │
│                    [ 取消 ]    │
└───────────────────────────────┘
右侧窄栏 8 格：front ▨ / fl45 ▨ …  每格 skeleton，收到即填
```

**一条进度条，两段来源**（关键，否则会出现「99% 卡死」）：

| 段 | 来源 | 权重 |
| --- | --- | --- |
| 服务端生成 | 轮询返回的 `progress`（0–99，模拟层线性给） | 0–70% |
| 客户端下载 | 8 张 URL 里已下完的张数 | 70–100% |

**细节要求**

| 场景 | 行为 |
| --- | --- |
| 建任务后 | 立刻进 generating，不等第一次轮询返回 |
| 轮询节奏 | 0.8 s 起，之后退避到 1.5 s（真实接口常这样），总超时 90 s |
| 慢于预期 | 超过 30 s 显示一行灰字「比预期慢，可继续等待或取消」，不是报错 |
| 取消 | 真停轮询 + 调 `DELETE /v1/tryon/jobs/{id}`；服务器标 `cancelled`，日志留痕 |
| 失败 | 网络/4xx/5xx 分开文案，给「重试」；重试沿用同一组单品，不重新选 |
| 成功不闪屏 | 先预取 `front` 一张，淡入 0.25 s 后再补其余 7 张；不要整页白屏跳变 |
| 切走再回 | `jobId` 持久化；回来若仍 processing 就续轮询，已 succeeded 直接进 result |
| 同一套已下过 | 按 `served_code` 本地缓存 8 张，二次进入直接 result，**不显示 loading** |
| 长按对比 | result 态长按主图临时显示人像原图，松手回成品（低成本、很有用） |

为此服务端补一个取消端点：

```
DELETE /v1/tryon/jobs/{id}
→ 204（未完成 → 标 cancelled；已完成 → 只清内存态，不删日志）
```

## 7. 数据落盘

```
tools/mock-tryon-api/
  server.py        # 路由、静态文件、启停
  ids.py           # 编号词表与解析（P/I/F → 组合 → 可用图）
  replay.py        # 磁盘扫描、替换裁决、映射
  store.py         # SQLite：jobs / uploads / mapping / rule_log
  items.json       # 人像 + 20 单品编号表（中文名/别名可改）
  rules.json       # 延迟、替换开关、token、默认五维
  mapping.json     # 编号 → 实际回放编号
  web/index.html · app.js · style.css
  pool/            # 服务专用图池（服务专属素材，随服务整体搬迁）
    queue.json · manifest.json · manifest.csv · ledger.md · anchors.json · refs-urls.json
    F0146__gh-jn-af1-nb-ng/{front,fr45,…,fl45}.jpg
  data/            # mock.sqlite3、uploads/<job>/  （gitignore）
```

```sql
jobs(id PK, created_at, finished_at, status, client_ip, user_agent,
     model_id, garment_ids, requested_code, served_code, resolved_json,
     filled_by_default_json, substitute_reason, mapping_hit, elapsed_ms, error, raw_form)
uploads(id PK, job_id, role, filename, thumb)
mapping(code PK, target_code, note, enabled, updated_at)
rule_log(id PK, at, key, old_value, new_value)
```

### 7.1 图池策略：素材跟服务放一起，只读清单不复制

**服务专用素材独立成池，放在服务目录下**：`tools/mock-tryon-api/pool/`。它与 `server.py` 同级，删/搬服务目录时素材跟着走，与 App 工程、与 `assets/` 里给 App 用的素材彻底分开（已从 `assets/tryon2d-full-matrix/` 迁入，2026-12-27）。

实测（209 套）：每套 8 张全部落在同一目录（`images_ready=8`，缺图 0），1672 条引用对应 1672 个唯一文件，零共享、零重复，339.1 MB（**不再复制第二份**）。

| 素材 | 位置 | 套数 | 为什么在这 |
|---|---|---|---|
| AI 生成套图 | `tools/mock-tryon-api/pool/F0146__gh-jn-af1-nb-ng/` | 134（增长中） | 唯一用途就是模拟 AIGC 出图，属服务专属 |
| 老素材套图 | `assets/tryon2d-views/<基底或历史名>/` | 75 | 同时被 App 衣橱种子与 `sync-8views.sh` 使用，**不能搬走** |

服务靠 `pool/manifest.json` 的 `files` 字段（每套 8 张的仓库相对路径，864 条全覆盖，跨两处目录均可表达）建内存索引：

```python
index = {it["code"]: it["files"] for it in manifest["items"] if it["images_ready"] == 8}
# GET /img/F0146/front.jpg → asset_root / index["F0146"]["front"]
```

- 新生成的套落入原目录后，**重跑 manifest 即被服务看到**，不搬不拷、不同步。
- manifest 陈旧时服务按「`images_ready<8` 视为未生成」处理，走缺图替换阶梯，不会返回半套。
- 仅两种场景才物化目录，且都用零字节手段：864 套齐全打 GitHub Release → 按清单 `tar`；换机器搬整套 → `cp -c`（APFS 克隆）建临时池，用完即删。
- **防坑**：若将来真建池目录（如 `assets/tryon2d-served/`），必须同步加 `.gitignore` 条目，否则 `git add -A` 会把 339 MB 引用当新文件塞进仓库。现有两条忽略规则已覆盖 `tryon2d-views/*/` 与 `tryon2d-full-matrix/*/*.jpg`（git 内 jpg 数实测 0）。

## 8. 运行

```bash
cd /Users/zhaojian/code/personal-fitroom
python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
# 打印：本机 http://127.0.0.1:8787 · 局域网 http://192.168.x.x:8787 · 待服务 209/864
```

- 服务目录 `tools/mock-tryon-api/` 与 `apps/`、`assets/` 并列，**不是 App 工程的一部分**；删掉整个目录即可移除该设施，不影响 App 与素材。
- 仓库根由 `Path(__file__).parents[2]` 推导，支持 `--assets` 覆盖，便于目录搬迁或指向别处的资产副本。
- 只读 `assets/`，运行时数据只写自己的 `data/`；`.gitignore` 只排除 `tools/mock-tryon-api/data/`。

依赖：Python 3.11+ 标准库（`ThreadingHTTPServer` + `sqlite3` WAL）+ Pillow（仅缩略图）。无第三方包。

## 9. App 侧接入：只多两个可空配置

- `mockModelId: String?`（默认 `nil`）、`mockGarmentIds: [String]`（默认空）；
- 两者都空 → 只发图片（真实形态，直连真服务时行为一致）；
- 有值 → 同一个请求多带对应字段；
- 解析只读 `status` + `result.images[].url`，**不依赖 `mock` 段**；
- 切真实服务：换 `baseURL`、加鉴权头、两个 mock 配置清空。三处。

## 10. 取舍

| 取舍 | 理由 |
| --- | --- |
| 编号分两层（P/I 素材层、F 结果层） | 请求方手里只有「一个人 + 一件衣服」，不知道完整搭配编号；两层才对应真实接口的输入输出语义 |
| `I0013`/`I0017` 把「无包」「无镜」也编成号 | 矩阵里确实存在这两种状态，请求必须能表达；否则「不背包」无法指定 |
| 不提供任何「直取成品」的参数 | 真实接口没有这种东西；能直取就等于绕过了「单品 → 成品」这条链路，测出来的东西不可信 |
| 同类别重复编号报 400 | 静默取一个会让测试结果不可解释 |
| 无编号时回放兜底套、标注 `no_code_default` | 猜错比兜底更坏；报错则真实客户端无法测；兜底 + 标注两头都保住 |
| 编号词表可改中文名、不可改编号 | 编号是主键，改名只是展示层 |
| 缺图替换显式标注、且可关闭 | `requested ≠ served` 必须可见；不想被替换就让它 404 |