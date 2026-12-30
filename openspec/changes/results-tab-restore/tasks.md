# 任务：成品层回归（一次生成一条记录、一份图、一个目录）

> 状态：**全部未开始**。按 2026-12-29 拍板结论 P1–P7 执行（见 `proposal.md` / `design.md`）。

## 1. 模型与存储（P1）

- [x] 1.1 新增 `Domain/SavedResult.swift`：`id / title / createdAt / updatedAt / avatarID / garments [slot→id] / signature`，`Codable + Identifiable + Equatable`
- [x] 1.2 `LocalSnapshot` 增加 `results: [SavedResult]`，解码 `decodeIfPresent ?? []`；`supportedSchemaVersion` 保持 2
- [x] 1.3 新增 `Domain/ResultStore.swift`：`directory(for:)`、`write(images:to:)`（atomic，先写图成功再落记录）、`replace(images:for:)`（写 `<id>.tmp` 后整体替换，删旧图）、`delete(id:)`、`completeness(of:)`（8 张齐/缺）、`orphans()`、`totalBytes`
- [x] 1.4 `StudioViewModel`：`results`、`sortedResults`（按 `updatedAt` 倒序）、`upsertResult(...)`（同签名已有记录则覆盖图并更新 `updatedAt`，否则新增）、`deleteResult(id:)`（记录 + 目录）、`result(forSignature:)`
- [x] 1.5 旧版迁移：首次启动扫描 `Caches/tryon-v2/<签名>/`，每个含正面图的目录迁成 `isLegacy = true` 的历史成品（保留签名、标题「历史成品 · 时间」、时间取目录创建时间），8 张图**移动**进 `Results/<新 id>/` 后删旧目录
- [x] 1.5b 迁移细节：撞已有签名 → 删旧目录不建条目；坏目录 → 跳过 + 诊断；后台异步跑一次不阻断启动，结束后刷新列表
- [x] 1.6 单测：老快照缺 `results` 可读；迁移（正常目录/撞签名/缺正面/迁移只跑一次）各一条；同一签名两次生成 → 仍一条记录、`updatedAt` 更新、旧图不残留；`completeness` 三态；`orphans` 只列无记录目录（含 `<id>.tmp` 残留）

## 2. 出图落盘改道

- [x] 2.1 `TryOn2DService` 不再写 `Caches/tryon-v2/`，只把 8 张图与 `signature` 返回内存
- [x] 2.2 `TryOn2DView.generate()` 成功分支：查同签名 → 有则 `replace` 覆盖图并更新 `updatedAt`，无则建记录 + `write` → 落快照 → 显示；写图失败删半成品/临时目录、旧图保持原样、给失败态
- [x] 2.3 画布读图改为「按签名查该组合的唯一记录 → 读该目录」（`TryOn2DLibrary.resolve` 改为查 `results` 索引，不再查缓存目录）
- [x] 2.4 不自动切 Tab（P3）；`onGenerated?()` 语义不变
- [x] 2.5 单测：三条路径（试穿页 / 回试穿 / 重新生成）算出同一签名并命中同一条记录
- [x] 2.6 单测：命中既有记录**不写盘**——读图前后 `updatedAt` 与快照文件内容完全一致，列表顺序不变

## 3. 签名唯一性

- [ ] 3.1 客户端实现 16×16 dHash（与 `tools/mock-tryon-api/fingerprint.py` 同算法），单测用同一张图对比 Python 侧结果一致
- [x] 3.2 签名计算统一走「归一化到真实 id」的单一入口；单测覆盖 `seed:x` / `user:UUID` / 裸 id 三种形态算同一签名
- [x] 3.3 签名保留 `@revision` 占位（`revision` 缺省 0，供后续优化流水线直接启用）

## 4. 录入查重（P5，客户端部分）

- [x] 4.1 录入完成前做同类别查重（距离 ≤12、与次优差 ≥20）
- [x] 4.2 命中弹窗：「这张已经录过：<名称>」+「复用这条 / 照样新增」；复用则指向已有条目、不新建

## 5. 成品 Tab（列表，P2）

- [x] 5.1 新增 `Features/Results/ResultsView.swift`：两列网格，缩略图 + 标题 + 时间，生成时间倒序；顶部「共 N 套 · 占用 X MB」
- [x] 5.1b 列表长按多选（无全选，只能逐个点；逐条删、单条失败不中断、结束报「已删 N 套，M 套删失败」）：选择态勾选圈、顶部「已选 N 套」、底部「删除 N 套」确认后批量删，取消不删；UI 测试覆盖进入/选中/批量删/取消
- [x] 5.2 空态「还没有成品」+「去试穿」（切 Tab 0）
- [x] 5.3 缩略图**固定取正面**（不跟随详情里切换过的方位）；正面缺失回退最近方位并显示占位（`completeness` 实时判，不落盘状态）
- [x] 5.4 `RootView` 加第三个 Tab：`2D 试穿`(0) / `衣橱`(1) / `成品`(2)；启动仍落在 0
- [x] 5.5 占用统计：`ResultStore.totalBytes()` 按目录真实字节累加（单测覆盖空库/多目录/孤儿不计入）
- [x] 5.6 占用显示：成品 Tab 与设置页显示「共 N 套 · 占用 X MB」；不设阈值、不弹提示、不自动删（单测断言无任何自动删除路径）
- [x] 5.6b 试穿页画布右上角「重新生成」按钮（不因素材被删而隐藏/置灰，未配置地址时点击提示原因）：仅在当前组合命中既有成品时出现；点击按该组合请求，成功后覆盖同一条记录的 8 张图（写 `<id>.tmp` 后整体替换、删旧图、更新 `updatedAt`）

## 5.5 生成中的全屏进度与切换过渡

- [x] 5.7 新增 `GenerationCenter`（`@Observable`）：`isActive / progress / title / cancel()`，经环境注入 `RootView`
- [x] 5.8 `RootView` 顶层 `ZStack` 加全屏遮罩：压暗背景 + 进度 + 百分比 + 组合标题 + 「取消」，覆盖 TabBar 与顶栏
- [x] 5.9 时序：请求 250ms 内完成不出遮罩；遮罩出现后最短 400ms
- [x] 5.10 遮罩期间禁用单品/方位/生成按钮，仅「取消」可用；切 Tab 时遮罩仍覆盖
- [x] 5.11 `TryOn2DView` 增 `lastShownImage`：切换时保留上一套图并加「上一套 · 正在换成这套」角标，不再回退人像原片
- [x] 5.12 新图到达用 0.25s 交叉淡入；命中既有记录时直接换图、无角标无遮罩
- [x] 5.13 失败保留上一套图 + 失败胶囊 + 重试；取消恢复到操作前组合与显示
- [x] 5.14 遮罩时序（时序在 `GenerationCenter` 状态机层单测：250ms 内结束不闪、出现后至少停留 400ms、结束后进度归零；命中缓存不闪遮罩与切换不出现原片由真机用例/截图覆盖；完整 UI 秒级时序未单列用例）
- [x] 5.15 取消计数单测桩（`cancelRequested` 每按一次加一，试穿页 `.onChange` 接住；切组合触发的 `cancelGeneration(reason: "换单品 · 隐式取消")` 与「旧响应不落盘」由真机诊断日志 `tryon.log` 作证，没有可控桩单测）

## 6. 成品详情（sheet）
- [x] 6.1 `Features/Results/ResultDetailView.swift`：8 方位大图 + 复用 `AngleCompass` / 窄方位条，左右滑阈值 34pt；不列单品清单（只用标题体现）
- [x] 6.2 存到相册、`ShareLink` 分享（都只作用于当前方位原图，不提供存全部）
- [x] 6.3 「回试穿继续改」：回填人像 + 各槽单品，切 Tab 0，不发请求；`isLegacy` 记录该按钮禁用并提示「旧版成品没有保存搭配信息」
- [x] 6.4 详情不提供「重新生成」；「重新生成」只在试穿页（见 5.6b）
- [x] 6.5 「删除」：二次确认，删记录 + 该记录目录
- [x] 6.6 失效矩阵文案集中为常量，逐条真机核对（见 `design.md`）

## 7. 设置页（P7）

- [x] 7.1 「清除临时缓存」改为「清理孤儿文件」：只删无记录引用目录，提示释放体积
- [x] 7.2 新增「成品占用」行（N 套 / X MB），点击进成品 Tab

## 8. 自动化测试与验收

- [x] 8.0b 进入抠图阶段前，单独出提案确定 mock 端点与字段（本变更不定义）
- [x] 8.1 L1 单测（`FitRoomTests`）：`SavedResult` 编解码（无 `results` 老快照）、签名三路径一致、`ResultStore` 完整性/孤儿/占用、失效矩阵判定
- [x] 8.2 L2 真机 UI（`FitRoomUITests`）：出图 → 成品出现 → 杀进程重开仍在 → 同组合重新生成 → 仍一条且图已更新、旧图不残留 → 删除只删自己目录 → Tab 顺序 试穿/衣橱/成品
- [x] 8.3 L3 契约（`test-mock-api.sh`）：8 角度齐全、URL 可下载、错误码分支、延迟可控
- [x] 8.4 坏服务注入用例：缺字段 / 未知角度名 / 0 张 / 5xx / URL 404 / 超时，逐条断言客户端「显性失败、不落记录、不显示假图」
- [x] 8.5 `run-autotest.sh` 纳入 L1，三层任一失败整体非零，并打印失败用例名
- [x] 8.6 诊断信息：每次生成写 `Documents/Diagnostics/tryon.log`（滚动 200 条），失败态提供「复制诊断信息」
- [x] 8.7 测试数据隔离：`-fitroom.ui-tests` 下用独立库与独立成品目录，跑完不污染用户数据
- [ ] 8.8 端到端对照：脚本读 `/api/overview` 的 `jobs.all` 断言「命中组合零请求」；读最新 job 的 `requested`/`resolved.slots`/`combo_id` 与 App 记录逐字段对照
- [x] 8.9 端到端对照（角度与删除）：App 落盘方位集合 == 服务端 `images[].angle` 集合；删一条后其他记录目录与服务端审计不受影响
- [x] 8.10 mock 服务补故障注入开关（`http_5xx` / `missing_field` / `empty_images` / `unknown_angle` / `image_404` / `slow`），默认关闭、不写进默认 `rules.json`
- [x] 8.11 验收说明含「已自动验证」与「未自动验证 + 替代做法」两段（五项边界见规格），落位 `openspec/changes/results-tab-restore/verification.md`；过程细节写 `docs/dev-log/`
- [x] 8.11b 面板可达性实验（功能 1–7 组做完后、测试阶段第一步）：进真实相册面板后导出元素树，记录照片格子与「添加/完成」按钮的可访问标识、选中后是否自动回填；结果写入验收说明
- [x] 8.12 取图抽象（偏离原文：**不做替身**）——8.11b 证明系统面板在 app 元素树内可直接驱动，「面板不可测」的动机消失；为不给夹具蒙混开口子，生产路径只保留真面板，用例直接驱动面板。偏离理由见 `verification.md` 四-10
- [x] 8.13 灌相册脚本：`scripts/seed-photos.sh --pair 01-jeans` —— 模拟器走 `simctl addmedia`（可选先擦除/清测试照片），真机走 `devicectl device copy to --domain-type appDataContainer` 推到容器 `Documents/SeedPhotos`；默认只推用例所需的那一对正/背
- [x] 8.14 App 内灌图入口：`-fitroom.seed-photos` 启动时用 `PHPhotoLibrary` 建「FitRoom 测试」相册并写入容器种子图（建相册需读写权限，仅测试构建声明）；按相册判重只灌一次；正式构建无此路径
- [x] 8.15 真实面板录入用例（模拟器门禁必过，逐槽单选开两次面板）：点＋ → 录入衣服 → 正面槽开面板选一张 → 预览 → 背面槽开面板选一张 → 预览 → 命名校验 → 完成入库 → 重启回显 → 衣橱可见 → 选进试穿组合
- [x] 8.16 入库验真（原文的字节级 SHA-256 在真机不成立：面板导出 + 入库转 JPEG 会重编码）——改为落盘取证：容器 `Library/items/<uuid>/item.json` + `views/{front,back}.jpg` 两张内容不同、分槽正确，证明是真图入库；见 `verification.md` 四-5
- [x] 8.17 相册语料一次灌满（实测 34 张：15 套正/背 = 30 + 2 张人像）后固定，不在用例间重置；用例不猜「第 N 张是哪张」
- [x] 8.18 槽位归属由 L1 单测承担：直接喂 `ImportImage` 断言正面图落正面槽、背面图落背面槽
- [x] 8.19 真机冒烟版同用例并纳入 `run-autotest.sh` 默认流程（打开面板 → 选到一张 → 回填 → 入库；相册混有用户照片，只断言「选中→有预览→入库成功」，不断言正/背；不得豁免模拟器门禁）
- [x] 8.19b 面板取不到时的验收说明条目：记「未自动验证」，其余链路照跑；手工可选而框架找不到元素按环境问题处理，不记功能缺陷
- [x] 8.19c 人像面板用例：正面 `front` + 右前 45 `fr45` 两槽各选一张走真面板并入库（顺带验证相邻方位不互相覆盖）；余下 6 槽的落槽与缺项校验由 L1 单测覆盖
- [x] 8.21 灌入照片可清理（按「FitRoom 测试」相册名一次性删除，不碰用户照片）
- [x] 8.22 真机断言纪律：禁时间断言；失败先读诊断日志与 `/api/jobs` 判因，仅网络类允许重试一次
- [x] 8.23 打包检查：`FitRoom.app` 内 `.jpg` 数量为 0
- [x] 8.24 保留一个运行中的 App 窗口供验收
- [x] 8.25 真机 `copy to appDataContainer` 脚本化（命令已实测通过：推到 `Documents/SeedPhotos` 成功）：判安装用容器探测、推前清旧目录、推后 `copy from` 拉回比对；未装 App 时非零退出

## 9. 口径订正（与代码同批提交）

- [x] 9.1 `CLAUDE.md`：「不设成品层」→ 成品层回归（一套组合一条记录 + 独立目录；重新生成写临时目录后整体替换，旧图删除）
- [x] 9.2 `openspec/specs/STATUS.md`：新增 `tryon-results-history` / `tryon-cache-identity`（现行），`app-no-bundled-assets` 说明更新
- [x] 9.3 `openspec/specdesk/architecture/0.1.0-baseline.md`：Tab 数 2→3、成品数据流（记录 → Results 目录）、界面一节（ASCII 按 78/73/34 列校验）
- [x] 9.4 长期记忆里「不设成品层」按新口径修订

## 10. 后续变更：素材优化流水线（本次只写需求，不实施）

- [ ] 10.1 `WardrobeItem` 增 `contentHash: String?`、`revision: Int = 0`、`originalViews`（`decodeIfPresent` 兼容老条目）
- [ ] 10.2 录入改为两段：先存 `originals/`，再调优化服务写 `views/`；优化未成功不进选择器
- [ ] 10.3 mock 服务新增 `/v1/garments/optimize`（输入原图 + 类别 + 方位，输出 ≥1 方位、允许透明 PNG）
- [ ] 10.4 衣橱「待优化 / 仅正面」状态与「重新优化」入口（失败沿用旧图）
- [ ] 10.5 单测：同原图两次优化 → 同一 id 同一 contentHash；`revision` 自增后同组合签名变化
