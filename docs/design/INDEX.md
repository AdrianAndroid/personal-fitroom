# 模块清单（AI 先读这一页）

共 33 个模块；事实源 `docs/design/model.toml`（改它，别改这里）。

读法：命中模块 → 读 `docs/design/modules/<id>.md` → 遵守 invariants → 跑 verify → 改完更新 model.toml。

| 模块 id | 名称 | 面 | 状态 | 入口 | 联动 |
|---|---|---|---|---|---|
| `app.domain.model` | 领域模型与主题 | app-ios | 已完成 | `apps/ios/FitRoom/Domain/WardrobeItem.swift` | `app.tryon2d.cache`、`app.wardrobe.repository` |
| `app.outfits` | 搭配 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Outfits/OutfitsView.swift` | `app.shared.vm` |
| `app.persistence` | 本地快照 | app-ios | 已完成 | `apps/ios/FitRoom/Persistence/JSONLocalStore.swift` | `app.shared.vm` |
| `app.results.tab` | 成品列表与详情 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Results/ResultsView.swift` | `app.tryon2d.cache`、`app.shell.root` |
| `app.settings` | 设置 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Settings/SettingsView.swift` | `app.tryon2d.flow` |
| `app.shared.vm` | 共享视图模型 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Shared/StudioViewModel.swift` | `app.persistence`、`app.tryon2d.picker` |
| `app.shell.root` | 三 Tab 外壳 | app-ios | 已完成 | `apps/ios/FitRoom/Features/RootView.swift` | `app.tryon2d.canvas` |
| `app.tryon2d.angles` | 八方位切换 | app-ios | 已完成 | `apps/ios/FitRoom/Features/TryOn2D/AngleCompass.swift` | `app.tryon2d.cache` |
| `app.tryon2d.cache` | 成品记录与目录 | app-ios | 已完成 | `apps/ios/FitRoom/Domain/ResultStore.swift` | `app.tryon2d.canvas`、`app.tryon2d.service`、`app.results.tab` |
| `app.tryon2d.canvas` | 试穿画布 | app-ios | 已完成 | `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift` | `app.tryon2d.cache`、`app.tryon2d.flow` |
| `app.tryon2d.diagnostics` | 出图诊断日志 | app-ios | 已完成 | `apps/ios/FitRoom/Domain/TryOnDiagnostics.swift` | `app.tryon2d.flow` |
| `app.tryon2d.failure-text` | 失败与失效文案 | app-ios | 已完成 | `apps/ios/FitRoom/Domain/TryOnFailureText.swift` | `app.tryon2d.flow`、`app.results.detail` |
| `app.tryon2d.flow` | 选完自动出图 | app-ios | 已完成 | `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift` | `app.tryon2d.service`、`app.settings` |
| `app.tryon2d.overlay` | 全屏生成遮罩 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Shared/GenerationCenter.swift` | `app.tryon2d.flow`、`app.shell.root` |
| `app.tryon2d.picker` | 右窄栏 + 滑入选择器 | app-ios | 已完成 | `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift` | `app.wardrobe.repository`、`app.shared.vm` |
| `app.tryon2d.service` | 出图客户端 | app-ios | 已完成 | `apps/ios/FitRoom/Domain/TryOn2DService.swift` | `app.tryon2d.cache`、`mock.api.routes` |
| `app.wardrobe.browse` | 衣橱浏览 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Wardrobe/WardrobeView.swift` | `app.wardrobe.repository`、`app.wardrobe.intake` |
| `app.wardrobe.intake` | 录入向导 | app-ios | 已完成 | `apps/ios/FitRoom/Features/Intake/ImportWizardView.swift` | `app.wardrobe.repository`、`app.tryon2d.picker` |
| `app.wardrobe.repository` | 素材库 | app-ios | 已完成 | `apps/ios/FitRoom/Domain/ItemRepository.swift` | `app.wardrobe.intake`、`app.tryon2d.picker` |
| `mock.api.fingerprint` | 按图片认单品（dHash） | mock-api | 已完成 | `tools/mock-tryon-api/fingerprint.py` | `mock.api.ids`、`mock.api.pool` |
| `mock.api.ids` | 编号推导 | mock-api | 已完成 | `tools/mock-tryon-api/ids.py` | `mock.api.replay` |
| `mock.api.pool` | 图池与素材 | mock-api | 进行中 | `tools/mock-tryon-api/pool/manifest.json` | `mock.api.replay`、`tool.matrix` |
| `mock.api.replay` | 回放阶梯 | mock-api | 已完成 | `tools/mock-tryon-api/replay.py` | `mock.api.pool`、`mock.api.fingerprint` |
| `mock.api.routes` | HTTP 路由与契约 | mock-api | 已完成 | `tools/mock-tryon-api/server.py` | `mock.api.replay`、`mock.api.fingerprint`、`mock.api.ids` |
| `mock.api.rules` | 运行规则 | mock-api | 已完成 | `tools/mock-tryon-api/rules.json` | `mock.api.routes`、`mock.api.fingerprint` |
| `mock.api.store` | 任务与映射持久化 | mock-api | 已完成 | `tools/mock-tryon-api/store.py` | `mock.api.routes` |
| `mock.api.web` | Web 观测台 | mock-api | 已完成 | `tools/mock-tryon-api/web/index.html` | `mock.api.store` |
| `console.control` | 控制通道 | mock-console | 已完成 | `scripts/mockctl` | `console.shell` |
| `console.shell` | 运维台窗口 | mock-console | 已完成 | `apps/mock-console/src` | `console.control` |
| `ops.openspec` | 需求管理 | toolchain | 已完成 | `openspec/changes` | — |
| `tool.autotest` | 自动化测试编排 | toolchain | 已完成 | `scripts/run-autotest.sh` | `tool.project`、`mock.api.pool` |
| `tool.matrix` | 素材生成流水线 | toolchain | 进行中 | `scripts/gen-combos.py` | `mock.api.pool` |
| `tool.project` | 工程生成 | toolchain | 已完成 | `scripts/generate-project.sh` | `tool.autotest` |

## 不变量总表（任何改动都不能破）

- **app.domain.model**：槽位枚举固定：上装/外套/下装/鞋/包/眼镜
- **app.outfits**：搭配只是单品组合的选择记录，不含图片
- **app.persistence**：界面配置、选择与成品清单进这里，图片二进制不进
- **app.persistence**：results 解码失败整段丢弃，不许挡启动
- **app.results.tab**：列表只显示元数据，缩略图永远取正面（不跟详情里切过的方位）
- **app.results.tab**：空态不许留白屏，必须给「去试穿」出口
- **app.results.tab**：批量删尽力而为：删掉的报数，失败的单独列，不因一条失败中断
- **app.settings**：服务地址边输边存，留空则无法出图并要在画布上明说
- **app.shared.vm**：同一时刻只有一个上装维度（上衣或外套）
- **app.shell.root**：试穿是首屏，不做并列的角落入口
- **app.shell.root**：Tab 顺序固定：试穿 / 衣橱 / 成品；遮罩挂 Root，覆盖 TabBar 与顶栏
- **app.tryon2d.angles**：8 个方位文件名固定，前后左右顺序与缓存一致
- **app.tryon2d.cache**：一套组合只有一条记录、一个目录；命中记录只读不写盘、不发请求
- **app.tryon2d.cache**：图片永不进库、永不打进 bundle；写入失败旧图必须原样保留
- **app.tryon2d.cache**：isLegacy 记录只读、不参与命中
- **app.tryon2d.canvas**：人像原片与成品按人物高度归一，出图前后模特大小一致
- **app.tryon2d.canvas**：没有成品时显示人像原片 + 未换装徽标，不允许空画布
- **app.tryon2d.canvas**：服务地址为空时明说「还没填试穿服务地址」并给去设置按钮
- **app.tryon2d.diagnostics**：只记出图链路关键节点：开始/成功/失败/取消/迟到响应
- **app.tryon2d.diagnostics**：日志不许无限增长，超出窗口只留最新
- **app.tryon2d.failure-text**：改文案只改这一个文件，UI 测试按这里的字符串断言
- **app.tryon2d.failure-text**：文案不许在视图里重新写死
- **app.tryon2d.flow**：换单品后不再要求用户点一次生成
- **app.tryon2d.flow**：服务地址为空时不发请求，但必须给可见提示
- **app.tryon2d.overlay**：请求 250ms 内完成不闪遮罩；出现后至少留 400ms
- **app.tryon2d.overlay**：遮罩期间只允许「取消」可点，其余交互禁用
- **app.tryon2d.picker**：选择器按槽位分区，点哪块就进哪个槽
- **app.tryon2d.picker**：空槽位不出现假图，只用真实录入缩略图
- **app.tryon2d.service**：请求只发真实图片，不带任何素材编号
- **app.tryon2d.service**：缓存签名的上装维度必须把外套算进去，和画布解析保持一致
- **app.wardrobe.browse**：无素材时给空态与录入入口，不塞示例单品
- **app.wardrobe.intake**：空槽只给 ＋ 与方位示例图，不放真实照片占位
- **app.wardrobe.intake**：唯一录入入口是衣橱左上角 ＋ 的 popover
- **app.wardrobe.repository**：素材唯一来源是系统相册；App 包内零内置素材
- **mock.api.fingerprint**：只发图片的请求也要能认出单品；判不出就兜底并标 code_source=default
- **mock.api.fingerprint**：App 请求里没有任何编号
- **mock.api.ids**：编号只存在于服务端与测试脚本/Web，客户端永不感知
- **mock.api.pool**：成品必须由单品组合推导，不得作为入参
- **mock.api.pool**：池子与服务器同级，只服务这个 mock，不进 App 包
- **mock.api.replay**：绝不随机返回，同一请求必须稳定命中同一套
- **mock.api.replay**：替换必须写明原因，Web 面板可见
- **mock.api.routes**：契约与真实 AI 出图 API 同形：一段式建任务 → 轮询 → 下载
- **mock.api.routes**：mock 附加字段只做观测，App 不解析
- **mock.api.rules**：可在 Web 面板在线改，改完即时生效
- **mock.api.store**：重启后历史请求仍在
- **mock.api.web**：请求日志与识别明细必须可见、可回溯
- **console.control**：0600 的 unix socket，仅本机；命令都有返回体
- **console.shell**：客户端是唯一控制器，关窗口不留孤儿进程
- **ops.openspec**：先建 change 再改代码
- **tool.autotest**：测试完 App 不许是空库；成品可清空
- **tool.matrix**：所有成品按编号命名，可跨会话续跑
- **tool.project**：工程文件由脚本生成，不手改 pbxproj

## 踩过的坑

- **app.results.tab**：给容器加 accessibilityIdentifier 会覆盖内部按钮标识，UI 测试找不到按钮 → 容器不加，改断言静态文本
- **app.results.tab**：Button + simultaneousGesture(LongPress) 会连带触发一次 tap，长按后计数不对 → 用 onTapGesture + onLongPressGesture 组合
- **app.settings**：用 devicectl 直接改 App 的 JSON 会被运行中的进程用内存值覆盖回空串；要改就走设置页
- **app.tryon2d.cache**：真机上 Documents 解析成 /private/var/…，拿 directory(for:) 的绝对 URL 跟扫出来的目录比会不相等 → 用目录名（uuid）比对
- **app.tryon2d.cache**：旧版缓存迁移必须先查签名撞车再搬目录，撞了就删旧目录不建条目，否则同组合会出现两条
- **app.tryon2d.canvas**：画布比 2:3 窄时，成品若用 fit 会被宽度限制，只占 79% 高度，出图瞬间模特变小；成品用 fill（只裁两侧空白）
- **app.tryon2d.flow**：地址为空时原来静默 return，用户以为点单品没反应；现在空态直接说没配地址
- **app.tryon2d.overlay**：遮罩的 identifier 会传播给内部 ProgressIndicator/StaticText，查不到容器时用 descendants(matching:.any)
- **app.tryon2d.service**：外套只算 .top 时，选外套出的图下次进页面读不到缓存
- **mock.api.fingerprint**：鞋目录没有 front.jpg，索引必须收录每件的所有视图，否则会错配成别的品类
- **mock.api.fingerprint**：系统 /usr/bin/python3 没有 Pillow，服务走 sips 转 BMP 解码；换解码器要重建索引（decoder 字段会自动触发）
- **mock.api.pool**：54 个「上衣×下装×鞋」基底都有不背包不戴镜的成品，所以换衣一定换图；带包/眼镜的组合还有 655 套没生成
- **mock.api.replay**：same_base 会保留上衣/下装/鞋但丢掉包/眼镜，看着像同一个人换了个配饰，要留意用户拿它当「没换衣」
- **tool.matrix**：864 套里还有 655 套未生成；补生成按 manifest 的 images_ready 判定进度
