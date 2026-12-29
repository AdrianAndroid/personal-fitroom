# FitRoom 当前架构

> 一句话：**iOS App 通过一套与真实出图 API 同形的 HTTP 契约，对接可互换的服务端——当前联调用本机 mock 服务，将来不改客户端、只换地址和鉴权头切到真实 AI 出图 API。**
> 形态是**单机**：没有云端、没有账号、没有上传链路。

- 事实源：`docs/design/model.toml`（29 个模块、不变量、踩坑），本文件是给人快速通读的单页
- 可视化图：`docs/design/architecture.svg` · `flow.svg`（由台账渲染；本文件放纯文本版，便于 diff、终端阅读和 AI 读取）
- 硬规则：`CLAUDE.md`；模块卡：`docs/design/INDEX.md` → `modules/<id>.md`

## 1. 架构图（四个面）

```text
  FitRoom 当前架构 · 单机形态（无云、无账号、无上传链路）

┌──────── iPhone 11 · App（SwiftUI） ────────────────────────────────────────┐
│                                                                            │
│ Features      TryOn2DView（首屏） WardrobeView IntakeView                  │
│               AngleCompass（8 方位） 右窄栏 → 滑入选择器                   │
│ Domain        StudioViewModel ItemRepository Outfits                       │
│               TryOn2DService（只发真图） TryOn2DCache                      │
│ Persistence   JSONLocalStore                                               │
│               ├ Library/{items,avatars}   素材 + 配置                      │
│               └ Caches/tryon-v2/<签名>/   8 图，不进库                     │
│                                                                            │
└──────────────────────────────┬─────────────────────────────────────────────┘
                              │  HTTP · 同一局域网
                              │  POST /v1/tryon/jobs   multipart，真实图片，无编号
                              │  GET  /v1/tryon/jobs/{id}  →  8 个方位 URL
┌──────────────────────────────┴ Mac mini ───────────────────────────────────┐
│                                                                            │
│ mock-tryon-api :8787                                                       │
│                                                                            │
│   server.py ─► fingerprint.py（dHash 认单品）─► ids.py（品类+单品编号）    │
│       │                                            │                       │
│       │                                            ▼                       │
│       │                                      replay.py ─► pool/            │
│       ▼                                      同请求稳定同套；替换写明原因  │
│   store.py（任务/映射，重启仍在）  web/index.html（观测台）                │
│                                                                            │
│ mock-console（Tauri 窗口，唯一持有服务子进程，关窗不留孤儿）               │
│       ▲ control.sock 0600（本机）  ~/Library/…/FitRoomMockConsole/         │
│       │                                                                    │
│ scripts/mockctl up|status|logs|jobs|stop|quit  命令行/接口，不碰 UI        │
│                                                                            │
│ toolchain  XcodeGen 工程 · gen-combos 素材流水线 · run-autotest 编排       │
│            fetch-pool 从 Release 分卷还原图池 · openspec + design 台账     │
│                                                                            │
└────────────────────────────────────────────────────────────────────────────┘
```

三个要点：**编号只出现在右下半区**（服务端与工具），中间的 HTTP 通道只传真实图片；**控制命令从下往上进入客户端**，由它执行并持有服务进程，所以 PID、日志、状态只有一个真相源；**工具链不参与运行时**，只负责生成工程、生成素材、跑测试和需求归档。

## 2. 流程图（一次 2D 试穿）

```text
  一次 2D 试穿：从录入到画布

① 衣橱左上角 ＋ ── popover ──► 系统相册 ──► Library/{avatars,items}
                                  │  一次录入，长期复用；App 包内零素材
                                  ▼
② 选人像 + 选单品（右侧窄栏 → 从右滑入选择器，按槽位分区）
                                  │
                                  ▼
③ 算签名 = 人像 + 槽位组合（外套算进上装维度，和画布解析一致）
                                  │
                                  ▼
④ 签名命中 Caches/tryon-v2/ ?     ├─ 是 ──► 直接显示 8 图，不发请求
                                  │  否
                                  ▼
⑤ POST /v1/tryon/jobs   multipart：model_image + garment_image…
                                  │  真实图片，请求里没有任何编号
                                  ▼
⑥ 服务端 202 processing
                                  │
                                  ▼
⑦ dHash 认单品 ──► 品类 + 单品编号 ──► 五槽组合 ──► 成品编号
                                  │  认不出 → 默认补全，标记 code_source=default
                                  ▼
⑧ 回放阶梯：同基底 → 同品类 → 兜底（替换原因写进响应 + Web 面板）
                                  │  绝不随机，同一请求永远同一套
                                  ▼
⑨ 随机延迟 0.8–2.5 s（Web 可调）──► succeeded，返回 8 个方位 URL
                                  │
                                  ▼
⑩ App 轮询 GET /v1/tryon/jobs/{id} ──► 下载 8 图 ──► Caches/tryon-v2/<签名>/
                                  │
                                  ▼
⑪ 画布：按人物高度归一（fill）──► 左右滑 / 点按钮切 8 方位
                                  │  出图前后模特大小一致
                                  └── 换单品 ──► 回到 ③（签名变则重新出图）
```

## 3. 客户端（iOS App）

| 层 | 代码位置 | 职责 |
|---|---|---|
| 表现层 Features | `Features/RootView.swift`、`TryOn2D/`、`Wardrobe/`、`Intake/`、`Outfits/`、`Settings/` | 首屏 2D 试穿大图与方位切换、衣橱浏览、按方位槽录入、搭配、设置 |
| 领域层 Domain | `Domain/ItemRepository.swift`、`TryOn2DService.swift`、`TryOn2DCache.swift`、`AppSettings.swift`、`WardrobeItem/Garment/Outfit.swift` | 素材读写、出图请求、成品缓存、签名推导、设置 |
| 持久层 Persistence | `Persistence/JSONLocalStore.swift` | 本地快照 JSON（搭配选择、服务地址），读失败先备份 `.bak-<时间戳>` |
| 沙盒存储 | `Application Support/Library/{items,avatars}/`；`Caches/tryon-v2/<签名>/` | 素材入库；成品每套 8 张方位图，可清、不进库、不打包 |

关键约束（破了就是 bug）：

- **App bundle 零素材**：无示例衣服、无预置成品图、无内置人像、无种子清单；素材唯一来源是系统相册录入。
- **App 侧不出现服务编号**：请求只发真实图片；缓存目录名用本地 FNV-1a 签名（`TryOn2DCache.signature`）。
- **选完单品自动出图**：缓存命中直接换图；未命中自动请求；服务地址为空不发请求但要在画布上明说；`generationToken` 防止旧任务结果覆盖新选择。
- **成品只落 Caches**：不进数据库、不进包、设置页可一键清；旧 `Caches/tryon/` 会自动删除，避免一直读旧图。
- **画布按人物高度归一**：人像原片与成品用同一画幅显示（成品 fill、只裁两侧空白），出图前后模特大小一致。

## 4. 共用接口契约（mock 与真实 API 同形）

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/v1/tryon/jobs` | multipart 建任务：`model_image`、`garment_image`、`garment_image_2..N`、`category`、`views=8`；返回 `{id}` |
| GET | `/v1/tryon/jobs/{id}` | 轮询：`processing{progress}` / `succeeded{result.images[]}` / `failed` / `cancelled` |
| DELETE | `/v1/tryon/jobs/{id}` | 取消任务 |
| GET | `/img/{code}/{angle}.jpg` | 成品图（ETag / 长缓存） |
| GET | `/v1/models` | 可用模型列表 |
| GET | `/healthz` | mock 健康检查：`{ok, served, total}` |

App 请求本来就不带 `model_id` / `garment_ids`，切真实服务无需改请求体。

## 5. 服务端

### ① 测试 mock 服务 `tools/mock-tryon-api`

Python 标准库 `http.server`，零第三方依赖，默认端口 8787，同端口挂 Web 观测台。

| 模块 | 文件 | 职责 |
|---|---|---|
| 路由业务 | `server.py` | 建任务 / 轮询 / 取消 / 取图 / Web 面板接口 |
| 按图认单品 | `fingerprint.py` | 上传图算 dHash 指纹，命中索引得到品类与单品编号；判不出就兜底并标 `code_source=default` |
| 编号词表与推导 | `ids.py` | `P0001` 人像、`I0001–I0020` 单品；按五槽（top/bottom/shoes/bag/eyewear）归位、空槽补默认，推导结果层 `F0001–F0864` |
| 回放与兜底 | `replay.py` | 读 `pool/manifest.json` 取 8 方位图；缺图按「人工映射 → 同基底 → 同品类 → 默认套」阶梯替换，绝不随机 |
| 运行时存储 | `store.py` + `data/mock.sqlite3` | jobs / uploads / mapping / rule_log；`data/uploads/` 存上传图 |
| 配置 | `items.json`、`rules.json` | 单品编号表；延迟区间、无编号兜底、自动替换、默认五维 |
| 图池 | `pool/` | 864 套计划，当前 134 套 × 8 方位已生成；图片不入 git，走 Release 分卷 |
| 观测台 | `web/index.html` | 请求日志、识别与推导明细、回放/替换关系、延迟区间与映射在线调整 |

### ② 真实 AI 出图 API（未接入）

同形契约，额外需要鉴权头。备选：美图开放平台、硅基流动、FASHN 等（见 `docs/research/`）。

### ③ 配套：`apps/mock-console`（运维台）

Tauri 应用，**唯一持有 mock 服务子进程**的地方：启停、端口、日志 tail、健康状态、打开 Web 面板、局域网地址展示。
命令经 `~/Library/Application Support/FitRoomMockConsole/control.sock`（0600，仅本机）进入；`scripts/mockctl` 是不碰 UI 的命令行/接口入口。
它不在 App ↔ 服务端的运行时链路上。

## 6. 切到真实服务要改的三处

1. App 设置页填真实服务 `baseURL`（`TryOn2DService.baseURL(from:)`）；
2. 请求加真实接口需要的鉴权头；
3. 请求体保持不变——本来就只发图片、不带编号。

## 7. 仓库内其他支撑件

| 路径 | 作用 |
|---|---|
| `scripts/run-autotest.sh` | 服务端契约 + 真机自动化测试编排，结束后自动恢复测试数据 |
| `scripts/seed-test-data.py` | 测试后往真机沙盒注入 1 人像 + 18 单品 + 3 套搭配并清空成品；不进 bundle |
| `scripts/test-mock-api.sh` | mock 服务端契约断言 |
| `scripts/fetch-pool.sh` | 从 Release `pool-v1` 分卷还原图池（清单驱动、sha 校验、断点续传） |
| `scripts/render-design.py` | 由 `docs/design/model.toml` 渲染图与模块卡，校验入口路径防漂移 |
| `scripts/openspec-archive.py` | 归档 OpenSpec 变更并合并正式规格（本机无 `specdesk` CLI 的等价实现） |
| `test-assets/` | 验收与测试素材，仅经脚本注入沙盒，不打包进 App |
| `archive/3d-studio` | 已下线归档的 3D 参数化人偶与 3D 试穿，不在当前 App 内 |
