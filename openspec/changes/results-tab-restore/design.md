# 设计：成品 Tab 恢复（记录入库、图留在 Caches）

本文件的四个决策按 proposal 里的**建议值**落笔（B / Tab 顺序 1 / 不自动跳 / 从零开始），
任一条被你否掉，只改对应小节，不必推翻其余部分。

## 决策一览

| 编号 | 决策 | 取值 | 理由 | 否掉的代价 |
| --- | --- | --- | --- | --- |
| D1 | 成品图放哪 | **B**：记录进 `LocalSnapshot`，8 张图仍留 `Caches/tryon-v2/<签名>/` | 一套图只存一份；成品 Tab 与画布读同一份，不会两处不一致 | 改成 A：`SavedResult` 加 `imageDirectory`，`store` 后 `copyCacheToResult`，磁盘翻倍 |
| D2 | Tab 顺序 | `2D 试穿`(0) / `成品`(1) / `衣橱`(2) | 成品是「刚刚做的事」，紧挨试穿；衣橱是低频录入 | 改顺序只动 `RootView` 的 tag |
| D3 | 生成成功是否跳 Tab | **不跳** | 与「选完即出图、看图不跳页」一致；跳走会打断连续换装 | 改成跳：`generate()` 成功后 `selectedTab = 1` |
| D4 | 老数据迁移 | **从零开始** | 现设备上 `results` 字段已不存在，反推只能拿到签名，拼不出可信标题 | 改成反推：加一次性迁移任务（见 tasks 第 7 组） |

## 缓存优先（已实现，本次固化为契约）

```
换单品 / 清配饰 / 从衣橱同步
  → TryOn2DLibrary.resolve(...) → TryOn2DCache.hasSet(签名)   ← 只看正面一张
     ├─ 命中：直接读 Caches/tryon-v2/<签名>/ 显示，不发请求；顺手 recordResult（幂等）
     └─ 未命中：serviceBaseURL 有值才 generate()，无地址则保持空态「这套还没生成」
手动点生成按钮：不看缓存，直接请求并覆盖同名目录（= 强制更新）
```

三条写死的约定：

1. **命中判定以正面为准**（沿用 `hasSet` 现实现）。侧面缺失时 `image(签名, 角度)` 回退正面，详情页标注「该方位未缓存」，避免整块画布空掉。
2. **命中也要落记录**。否则「换单品 → 恰好有缓存 → 直接出图」这条路径在成品 Tab 里查不到。记录写入必须幂等（按签名去重）。
3. **不设 TTL**。失效只有两处：系统清 `Caches`、设置页清临时缓存。服务端策略变更时用目录名升级（`tryon-v2` → `v3`），不写时间过期。

## 唯一性怎么判（这次讨论的核心）

缓存优先的前提是「同一套选择必须算出同一个 key」。分三层，别混：

| 层 | 判定什么 | 用什么 | 确定性来源 |
| --- | --- | --- | --- |
| L1 素材 | 这条素材是谁 | `user:<UUID>`，录入时生成、终身不变 | 录入动作本身 |
| L2 图内容 | 这张图是不是已经录过 | 16×16 dHash（256 bit）+ 汉明距离 ≤12、与次优差 ≥20 | 与 `tools/mock-tryon-api/fingerprint.py` 同算法 |
| L3 组合 | 这套选择对应哪个缓存目录 | `FNV-1a64(人像|上装|下装|鞋|包|眼镜)` | 6 个 id 定序拼接，空槽填 `-` |

**为什么 L3 用 id 而不是图片哈希**：id 是 O(1) 取值、不需要解码图片，且删除素材即自然失效；图片哈希要每槽解码一次（几十 ms/张），还要承担「同款不同照片」的误判。图片哈希的正确用途是 **L2 录入查重**，把「同一张图录两次」在入口就挡住，这样 id 与内容一一对应，L3 单纯用 id 就是稳的。

**服务端已经有一份 L2**：`fingerprint.py` 的 `Recognizer(min_distance=12, min_margin=20)`、16×16 图、按类别分池比对。客户端要实现的是同一套算法，才能在录入查重与服务端认单品之间口径一致（服务端认图是为了指定回放套，与客户端缓存 key 是两件事，但算法必须同源，否则同一张图两边结论不同）。

**已知的技术债**（本次一并立规矩）：`WardrobeItem.normalizedID` 会给旧快照的裸 id 补 `seed:` 前缀，`ItemRepository.item(legacyID:)` 又反向映射，形成两套 id。风险是同一套选择从不同入口算出两个签名 → 缓存命中不了 → 明明出过图还要重新请求。规矩：**签名计算前必须先归一化到真实 id；App 不再产生新的 `seed:` 选择**。

**颜色为什么不在 key 里**：`GarmentSelection` 带 `colorID`，但出图请求只发图片与 `category`，颜色不参与生成。将来若支持改色出图，key 与服务端入参必须同步加颜色，否则会串图。

## 数据模型

沿用 12-27 的 `SavedResult` 名字（语义连续，便于读 git 历史），字段按 B 方案调整：

```
SavedResult
├─ id: UUID                 记录 id，也是列表的稳定 key
├─ title: String            「黑短袖 · 牛仔裤 · 白 AF1」，生成时由 App 拼
├─ createdAt / updatedAt    Date；同签名重出只改 updatedAt
├─ avatarID: String         本机人像素材 id
├─ garments: [String: String]   slot.rawValue → 本机单品 id（top/bottom/shoes/bag/eyewear）
└─ signature: String        生成时的 FNV-1a 签名，读图、判重、判「图还在不在」都靠它
```

三点必须写清：

1. **`garments` 用字典而不是数组**。签名是 `avatar|top|bottom|shoes|bag|eyewear` 定序拼接，数组顺序一变签名就变，重出会跑到另一个目录。字典 + 固定顺序重建是唯一稳的写法。
2. **不存 `imagesState`**。是否还能看到图是**运行期事实**，落盘会过期。读时用 `TryOn2DCache.hasSet(signature)` 现判。
3. **不存服务编号、不存图（B 方案）**。`F0006` 这类编号只属于服务端与测试脚本。

`LocalSnapshot` 增加 `results: [SavedResult]`，解码用 `decodeIfPresent(...) ?? []`，
`supportedSchemaVersion` 保持 **2**（纯新增可选字段，老文件照常能读，不必升版）。

## 记录怎么产生

`TryOn2DView.generate()` 成功分支，在 `resultImages = generated.images` 之后调用
`model.recordResult(avatar:garments:signature:)`：

```
拿到签名 → 查 results 里有无同 signature
  ├─ 有：updatedAt = now，title 用最新拼名，移到列表顶（不新增）
  └─ 无：append 一条 SavedResult
再 persistNow()
```

去重放在 `StudioViewModel` 内（单一写入点），`TryOn2DView` 只负责传现成的签名与素材 id。

**签名从哪来**：`TryOn2DGeneration.signature` **已经带回来了**（`TryOn2DService.generate` 内部用 `TryOn2DCache.signature(...)` 算好，同时用它写缓存）。
成品记录直接读这个字段即可，不需要再补字段、不需要重算（重算就有两处算法漂移的风险）。

## 读图与「图还在不在」

```
详情页要第 i 张图
  → TryOn2DCache.image(signature: s, angle: a) 存在？显示
  → 不存在：整块换成「图已被系统清理」+「重新出这套」
```

`TryOn2DCache` 的 `hasSet / image / directory / store / clear / stats` **都已存在**，成品详情直接复用，**不新增写方法、不改目录名与文件名**。
记录层用的「图还在不在」就是 `hasSet(签名)`（正面为准），不需要另造判定。

## 界面

### 根 Tab

`RootView` 三个 Tab，`selectedTab` 仍是 `@State`（不持久化，与现状一致）：

```
TabView(selection: $selectedTab)
├─ 0  TryOn2DView          2D 试穿
├─ 1  ResultsView          成品
└─ 2  WardrobeView         衣橱
```

### 成品 Tab（列表 + 详情）

```
┌ 成品 ─────────────────────────────┐
│ [缩略图] 黑短袖·牛仔裤·白AF1        │  ← 时间倒序，两列网格
│          12-29 14:20               │
│ [缩略图] 灰卫衣·工装裤·黑靴         │
└────────────────────────────────────┘
空态：还没有成品 → 「去试穿」按钮，切 Tab 0
```

点一条 → `.sheet` 详情（**不满屏推页**，与「避免两个入口」一致）：

```
┌ 黑短袖 · 牛仔裤 · 白 AF1     ✕ ┐
│  ◀  [第 1/8 方位大图]  ▶        │  复用 AngleCompass
│  8 方位小条                     │  复用 SlotRail 的窄条样式
│  [存到相册] [分享]              │
│  [回试穿继续改] [重新出这套] [删除] │
└──────────────────────────────┘
```

- **回试穿继续改**：把该记录的 `avatarID` + `garments` 写回 `StudioViewModel.selections` 与当前人像，`selectedTab = 0`。
- **重新出这套**：按记录重建请求（素材在库才发），走同一 `generate()` 链路；成功即按签名去重更新，不新增。
- **删除**：只删记录，不动素材库；B 方案下"图"本来就不属于这条记录，故不清 `Caches`（下次同组合再出会命中同一签名目录，这是期望行为）。

### 与画布的分工（写死，不再长第二个入口）

| 界面 | 只做这些 |
| --- | --- |
| 2D 试穿画布 | 选单品、出图、切 8 方位、存为搭配 |
| 成品 Tab | 列表、看历史、导出/分享、回试穿续改、重出、删除 |

成品 Tab **不做**单品编辑、不做服务设置、不做人像录入。

## 失效矩阵

| 情况 | 列表 | 详情 | 允许的操作 |
| --- | --- | --- | --- |
| 图在、素材在 | 显示缩略图 | 正常 8 方位 | 全部 |
| 图在、素材被删 | 显示缩略图 | 正常看 | 导出/分享/删除；「回试穿」「重出」禁用并说明「这件单品已不在衣橱」 |
| 图被清、素材在 | 显示占位 | 「图已被系统清理」 | 重出、删除、回试穿 |
| 图被清、素材也被删 | 显示占位 | 「素材与图都已不在」 | 只能删除 |
| 服务地址为空 | 正常 | 正常看 | 重出禁用，提示「还没填试穿服务地址」 |

以上文案进 `String` 常量集中管理，便于验收时逐条核对。

## 不动的部分（防扩散）

- 服务端：`POST /v1/tryon/jobs` 契约、`tools/mock-tryon-api/`、图池、`mockctl` 全不动。
- 缓存：`Caches/tryon-v2/` 目录名、8 方位文件名、FNV-1a 签名算法全不动。
- 衣橱 / 录入 / 设置页：除设置页可能加一条「成品 N 套」计数外不动。
- `Features/Outfits/OutfitsView.swift`（190 行零引用）：本次**不接回**，留作独立变更处理。

## 验证方式

1. 单测：`SavedResult` 编解码（含缺字段老文件）、按签名去重、失效矩阵四态的判定函数。
2. 真机：`xcodebuild` 装 iPhone 11，跑一遍「出图 → 成品出现 → 退出重开还在 → 清临时缓存 → 显示已清理 → 重出 → 覆盖同一条」。
3. 回归：切单品仍自动出图、画布 8 方位切换、存为搭配、设置页清缓存。
