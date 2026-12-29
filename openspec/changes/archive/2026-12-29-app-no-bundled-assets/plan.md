# 开发计划：App 零内置素材 + 本地 mock 出图服务

> 目标：App 包内零素材、素材只从相册进、成品只从服务回；同时把本地模拟出图服务做出来，让真机全链路能跑。
> 两个变更：`app-no-bundled-assets`（App 侧，P0/P1/P3/P4）、`tryon-mock-api`（服务侧，P2）。
> 已定决策（2026-12-27）：① 真机联调走**同一 WiFi 直连**（Mac 起 `0.0.0.0:8787`，手机填 Mac 局域网 IP，ATS 放行本地网络）；② 本轮**P0→P4 全做完**；③ App 不带编号时服务**固定回放兜底套 F0001**（同输入同输出，便于验证缓存与重复请求）。
> 顺序原则：先把 App 变干净且不依赖服务（P0/P1），再补服务（P2），最后接网络（P3）验收（P4）。P1 与 P2 可并行。

## 阶段总览

| 阶段 | 内容 | 依赖 | 产出物 | 工作量 |
|---|---|---|---|---|
| P0 | 清尾：删 Bundle 取图逻辑、示例素材入口、成品层入口 | 无 | 可编译、包里 0 素材 | 约 2 h |
| P1 | 素材读取切沙盒 + 相册录入对齐 + 空态 | P0 | 能录入、能看、能删，重启不丢 | 约 4 h |
| P2 | mock 服务（server/ids/replay/store/web + 验收脚本） | 无（可与 P1 并行） | 一条命令起服务，curl 全绿 | 约 10 h |
| P3 | 试穿网络层 + 生成态 + 成品缓存 | P1、P2 | 真机能出 8 张图 | 约 8 h |
| P4 | 联调、真机验收、归档 | P3 | dev-log + 勾选 tasks + push | 约 3 h |

---

## P0 清尾（App）

| # | 任务 | 文件 | 完成标准 |
|---|---|---|---|
| 0.1 | 删 `Bundle.main/Views` 取图：`BundleStats`、`bundleRoot`、`viewsDir`、`missingGuides`、`hasFolder` 等 | `Domain/TryOn2D.swift` | 编译通过；文件里 `grep "Bundle.main.resourceURL"` 为 0 |
| 0.2 | 删设置页「重新导入示例素材」入口与其动作 | `Features/Settings/SettingsView.swift` | 入口消失 |
| 0.3 | `avatarIDRaw` 默认值从 `seed:avatar_default` 改为空串（无内置人像） | `Domain/AppSettings.swift` | 首启无人像选中 |
| 0.4 | 下线旧「成片/搭配」层，保留「成品」Tab 作为首屏；服务返回的成品持久保存，重启直接显示，支持强制更新 | `Features/RootView.swift`、`Features/Results/ResultsView.swift`、`Domain/SavedResult.swift`、`Domain/TryOn2DCache.swift` | 首屏为成品 / 2D 试穿 / 衣橱；重启后成品仍在 |
| 0.5 | 校验 | — | `xcodebuild` 成功；`find FitRoom.app -name '*.jpg' -o -name '*.usdz' -o -name '*.json' \| wc -l` = 0 |

## P1 素材与录入（App）

| # | 任务 | 文件 | 完成标准 |
|---|---|---|---|
| 1.1 | 取图统一走 `ItemRepository.imageURL`（沙盒 `Documents/wardrobe/...`），删 bundle 分支 | `Domain/TryOn2D.swift`、`Domain/ItemRepository.swift` | 未录入时返回 nil，不崩、不落假图 |
| 1.2 | 空槽示意改用代码线稿（`Path`/`Canvas` + 方位文字），不引入任何图片资源 | `Features/Intake/ImportWizardView.swift` | bundle 里仍 0 图 |
| 1.3 | 录入交互对齐：每槽一个 `＋` → `PhotosPicker`（单张）→ 放入即预览 → 可替换/清除 | `Features/Intake/ImportWizardView.swift` | 一槽一次，不再"先选一堆再贴标签" |
| 1.4 | 必填校验：人像 = front；衣服 = front；缺则「完成」置灰并提示 | 同上 | 无法提交空素材 |
| 1.5 | 写入沙盒：`Documents/wardrobe/{avatars,garments}/<uuid>/` + `item.json` + `<angle>.jpg` | `Domain/ItemRepository.swift` | 重启后仍在；改名/删除生效 |
| 1.6 | 衣橱空态：`＋` + 「录入人像 / 录入衣服」引导；有素材时正常网格 | `Features/Wardrobe/WardrobeView.swift` | 首装就是引导态 |
| 1.7 | 试穿页无可用素材 → 回引导态（不放占位假图） | `Features/TryOn2D/TryOn2DView.swift` | 空态文案正确 |
| 1.8 | 不依赖服务的验证：真机录一套 → 杀 App 重开 → 仍在；删除 → 回空态 | — | 三条都过 |

## P2 mock 服务（tools/mock-tryon-api/）

| # | 任务 | 文件 | 完成标准 |
|---|---|---|---|
| 2.1 | 骨架：`ThreadingHTTPServer`、`--host/--port/--assets`、仓库根由 `__file__` 推导、启动打印地址与 `待服务 n/864` | `server.py` | 一条命令起来，`/healthz` 返回 `{ok,served,total}` |
| 2.2 | 编号词表：1 人像 + 20 单品（code/category/short/中文名/代表图） | `items.json`、`ids.py` | `I0002` → 上装 `gh`；非法编号 400 |
| 2.3 | 成品索引：读 `pool/manifest.json`，`images_ready==8` 才可用 | `replay.py` | 209 套可解析，缺图套视为未生成 |
| 2.4 | 推导：编号按类别落五槽 + 空槽补默认 → 组合 id → 查 manifest 得 F 编号 | `ids.py` | `I0002` → `F0145`；`I0002,I0009` → `F0241` |
| 2.5 | 存储：SQLite（jobs/uploads/mapping/rule_log）+ WAL + 启动清僵尸 job | `store.py` | 重启后日志还在 |
| 2.6 | 接口：`POST /v1/tryon/jobs`（multipart）→ 202；`GET /jobs/{id}` 轮询；`DELETE` 取消 | `server.py` | 字段与真实接口一致，附 `mock` 段 |
| 2.7 | 无编号兜底：回放 `F0001`，标 `substitute_reason=no_code_default`；可关为 422 | `server.py`、`rules.json` | App 只发图片也能 200 |
| 2.8 | 缺图替换阶梯：人工映射 > 同基底 > 同上装 > 默认套，写 `requested/served/reason` | `replay.py` | 橙色标记可查 |
| 2.9 | 延迟模拟：建任务抽一次 `uniform(min,max)` 固定，`progress` 0–99 | `server.py`、`rules.json` | 同一次轮询进度不会倒退 |
| 2.10 | 静态图：`GET /img/{code}/{angle}.jpg`（Range/ETag/长缓存）、`/v1/models`、OpenAI 兼容 `/v1/images/generations` | `server.py` | 浏览器直开图 |
| 2.11 | Web 七页：概览 / items / jobs / job 详情 / rules / mapping / gallery + docs | `web/*` | 能看到「请求 → 推导 → 返回」并编辑映射、重放 |
| 2.12 | 验收脚本：6 条请求（一件单品 / 整套 / 未生成替换 / 未知单品 / 同类重复 / 只有图片→兜底） | `scripts/test-mock-api.sh` | 退出码 0，断言 `served_code` |

## P3 试穿网络层（App）

| # | 任务 | 文件 | 完成标准 |
|---|---|---|---|
| 3.1 | 配置：`baseURL`（默认 `http://127.0.0.1:8787`，真机填 Mac 局域网 IP）+ 设置页可改 | `Domain/AppSettings.swift`、`SettingsView.swift` | 改完立即生效 |
| 3.2 | ATS/局域网：`NSAllowsLocalNetworking` + `NSLocalNetworkUsageDescription` | `Resources/Info.plist` | 真机能直连 Mac，不被 ATS 拦 |
| 3.3 | 建任务：multipart 上传人像 front + 各槽单品 front + `category` + `views`；**不带任何编号** | 新增 `Domain/TryOn2DClient.swift` | 抓日志可见 6 张图上传成功 |
| 3.4 | 轮询：0.8 s 起，退避到 1.5 s；总超时 90 s；>30 s 提示"比预期慢" | 同上 | 不刷爆服务 |
| 3.5 | 下载与缓存：8 张落 `Caches/tryon/<served_code>/`；同套命中直接显示（免 loading） | 新增 `Domain/TryOn2DCache.swift` | 二次请求秒出 |
| 3.6 | 生成态 UI：主图模糊 + 遮罩 + 进度环（服务端 0–70% + 下载 70–100%）+ 右栏 8 格逐张填 | `Features/TryOn2D/TryOn2DView.swift` | 不跳页、不弹窗 |
| 3.7 | 取消与续传：取消调 `DELETE`；jobId 持久化，重开 App 可续 | 同上 | 取消后服务端状态 cancelled |
| 3.8 | 失败态：服务不可达 / 超时 / 409 → 明确文案 + 重试按钮 | 同上 | 不显示任何本地假成品 |
| 3.9 | 设置页「清除成品缓存」 | `SettingsView.swift` | 清完再试穿会重新请求 |

## P4 联调与归档

| # | 任务 | 完成标准 |
|---|---|---|
| 4.1 | 真机链路 1：空库 → 录衣服（front）→ 衣橱出现 → 重启仍在 | 手点通过 |
| 4.2 | 真机链路 2：录人像 → 选人像 + 衣服 → 试穿 → 生成态 → 8 张显示 | 手点通过 |
| 4.3 | 真机链路 3：服务停 → 失败态可重试；服务起 → 重试成功 | 手点通过 |
| 4.4 | 真机链路 4：清缓存后再试穿 → 重新请求；同套二次 → 秒出 | 手点通过 |
| 4.5 | 包体核对：`find FitRoom.app -name '*.jpg' -o -name '*.usdz' \| wc -l` = 0 | 命令输出 0 |
| 4.6 | 文档：dev-log 记录清包与链路；README 加"如何起服务 + 如何把测试图放进相册" | 已落盘 |
| 4.7 | 勾选两份 change 的 tasks，`git push` | 远端同步 |

---

## 关键风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| iOS ATS 拦 `http://192.168.x.x:8787` | 真机请求直接失败 | P3.2 提前加 `NSAllowsLocalNetworking`，先用 `curl` 在同一网络验证服务可达 |
| 真机相册里没有图 | 录不进去 | 提供 `~/Desktop/fitroom-intake` 六张图清单（AirDrop） |
| `127.0.0.1` 在手机上指手机自己 | 连不上 Mac | 设置页默认值给提示文案，测试填 Mac 局域网 IP |
| 成品缓存膨胀（每套 8 张 ≈ 1.5 MB） | 磁盘增长 | 缓存只按 `served_code` 存，设置页一键清；后续可加 LRU 上限 |
| 服务与真实接口形状漂移 | 切真实服务要改代码 | 请求字段只用真实字段；编号是可选附加，不带就是真实请求 |
| 相册多选误用 | 又回到"先选一堆再贴标签" | 录入页只允许单槽单选，批量入口移除 |

## 判定完成

- P0/P1/P4 的验收项全过；P2 的 `scripts/test-mock-api.sh` 退出码 0；P3 四条真机链路全过。
- 两份 change 的 tasks 全勾、`git push` 完成、dev-log 落盘。
