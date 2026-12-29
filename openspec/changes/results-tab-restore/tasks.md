# 任务：成品 Tab 恢复

> 状态：**全部未开始**。按 `design.md` 的 D1–D4 建议值执行；被否掉的那条只改对应任务组。

## 1. 模型与存储

- [ ] 1.1 新增 `Domain/SavedResult.swift`：`id / title / createdAt / updatedAt / avatarID / garments [slot→id] / signature`，`Codable + Identifiable + Equatable`
- [ ] 1.2 `LocalSnapshot` 增加 `results: [SavedResult]`，解码 `decodeIfPresent ?? []`；`supportedSchemaVersion` 保持 2
- [ ] 1.3 `StudioViewModel`：`results`、`sortedResults`、`addResult(avatarID:garments:title:signature:)`（按签名去重→更新或新增）、`touchResult`、`deleteResult`，并在写入后 `persistNow()`
- [ ] 1.4 单测：缺 `results` 字段的老快照能读（等价空列表）；同签名两次 → 一条记录、`updatedAt` 变新、`id` 不变

## 2. 缓存优先（行为已在，补记录与契约）

- [ ] 2.1 沿用 `TryOn2DGeneration.signature`（`TryOn2DService` 已算好并随结果返回），记录层直接读它，不重算签名
- [ ] 2.2 核对既有 `TryOn2DCache.hasSet / image / directory` 语义（命中只看正面、缺方位回退正面），成品详情直接复用；不新增写方法、不改目录名与文件名
- [ ] 2.3 `autoGenerateIfNeeded()` 命中缓存的分支补一次幂等 `recordResult`，保证「换单品 → 命中缓存 → 出图」也能在成品 Tab 查到
- [ ] 2.4 详情页对回退方位的图标注「该方位未缓存」，不假装是完整 8 张
- [ ] 2.5 单测：`hasSet` 空目录 / 只有正面 / 齐全三种；`image` 缺侧面时回退正面返回非 nil

## 2.5 唯一性（缓存 key 的确定性）

- [ ] 2.6 客户端实现 16×16 dHash（与 `tools/mock-tryon-api/fingerprint.py` 同算法），单测用同一张图对比 Python 侧结果一致
- [ ] 2.7 录入完成前做同类别查重（距离 ≤12、与次优差 ≥20），命中弹「复用已有 / 照样新增」，不静默新增
- [ ] 2.8 签名计算统一走「归一化到真实 id」的单一入口，去掉 `seed:` 裸 id 参与计算的可能；单测覆盖 `seed:x` / `user:UUID` / 裸 id 三种形态算同一 key
- [ ] 2.9 单测：同一组合从三条路径（试穿页、回试穿、重新出这套）算出同一签名

## 3. 出图即记录

- [ ] 3.1 `TryOn2DView.generate()` 成功分支调用 `model.addResult(...)`，标题用现有拼名规则（`currentSelectionSummary` 同源逻辑取当时的选择，不读 `selections` 现值）
- [ ] 3.2 不自动切 Tab（D3）；`onGenerated?()` 保持原语义
- [ ] 3.3 真机验证：出图后切到成品 Tab 能看到刚那条；同一组合再出一次后列表仍只有一条

## 4. 成品 Tab（列表）

- [ ] 4.1 新增 `Features/Results/ResultsView.swift`：两列网格，首方位缩略图 + 标题 + 时间，时间倒序
- [ ] 4.2 空态「还没有成品」+「去试穿」（切 Tab 0）
- [ ] 4.3 缩略图缺图时显示占位（用 `hasSet` 判定，不落盘状态）
- [ ] 4.4 `RootView` 加第三个 Tab：`2D 试穿`(0) / `成品`(1) / `衣橱`(2)，图标用 `sparkles.rectangle.stack` 或 `square.stack`；启动仍落在 0

## 5. 成品详情（sheet）

- [ ] 5.1 `Features/Results/ResultDetailView.swift`：8 方位大图 + 复用 `AngleCompass` / 窄方位条，左右滑阈值与画布一致（34pt）
- [ ] 5.2 存到相册、`ShareLink` 分享（用该方位原图）
- [ ] 5.3 「回试穿继续改」：回填人像 + 各槽单品到 `StudioViewModel`，切 Tab 0，不发请求
- [ ] 5.4 「重新出这套」：素材与服务可用才启用；成功后按签名更新该条，不新增
- [ ] 5.5 「删除」：二次确认，只删记录
- [ ] 5.6 失效矩阵四态文案集中为常量，逐条真机核对（见 `design.md` 失效矩阵）

## 6. 回归与验收

- [ ] 6.1 单测全绿：`xcodebuild test`（真机 iPhone 11，不用模拟器）
- [ ] 6.2 真机全流程：出图 → 成品出现 → 杀进程重开仍在 → 设置页清临时缓存 → 详情显示「图已被系统清理」→ 重出 → 仍是同一条记录、图回来
- [ ] 6.3 回归：切单品自动出图、8 方位切换、存为搭配、设置页清缓存、衣橱录入
- [ ] 6.4 打包检查：`FitRoom.app` 内 `.jpg` 数量为 0
- [ ] 6.5 保留一个运行中的 App 窗口供验收

## 7. 口径订正（与代码同批提交）

- [ ] 7.1 `CLAUDE.md`：「不设成品层」→ 成品层回归（记录进库、图留 Caches）
- [ ] 7.2 `openspec/specs/STATUS.md`：新增 `tryon-results-history`（现行）、`app-no-bundled-assets` 说明更新
- [ ] 7.3 `openspec/specdesk/architecture/0.1.0-baseline.md`：Tab 数 2→3、新增成品数据流与界面一节（ASCII 按 78/73/34 列规则校验）
- [ ] 7.4 长期记忆里「App 只做散装单品 + 搭配，不设成品层」按新口径修订

## 9. 后续：素材优化流水线（本次只写需求，不实施）

- [ ] 9.1 `WardrobeItem` 增 `contentHash: String?`、`revision: Int = 0`、`originalViews`（原图路径），解码用 `decodeIfPresent` 兼容老条目
- [ ] 9.2 录入改为两段：先存 `originals/`，再调优化服务写 `views/`；优化未成功不进选择器
- [ ] 9.3 签名加入 `@revision`（与第 2.5 组同批改，避免两次改签名算法）
- [ ] 9.4 衣橱「待优化 / 仅正面」状态与「重新优化」入口（失败沿用旧图）
- [ ] 9.5 优化服务契约文档化（输入原图+类别+方位，输出 ≥1 方位、允许 PNG 透明底）
- [ ] 9.6 单测：同原图两次优化 → 同一 id 同一 contentHash；revision 自增后组合签名变化

## 8. 可选（仅当 D4 改成「反推历史」）

- [ ] 8.1 一次性迁移：扫 `Caches/tryon-v2/*` 目录，能对上素材的生成记录，标题统一「历史成品 <日期>」，标记为未验证来源
