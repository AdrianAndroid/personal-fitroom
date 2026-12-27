# 设计

## 1. 一个模型：`WardrobeItem`

内置与用户录入共用同一份 JSON，不存在两套结构。

```json
{
  "schemaVersion": 1,
  "id": "seed:top_gray_tshirt",
  "source": "seed",                       // seed | user
  "kind": "garment",                      // garment | accessory | avatar
  "slot": "top",                          // top/outerwear/bottom/shoes/bag/eyewear；avatar 为 null
  "name": "灰色短袖",
  "detail": "转台实拍 · 正面+背面",
  "style": "basicTee",
  "colorID": "paper",
  "createdAt": "2026-12-20T10:00:00Z",
  "views": {                              // 这件东西「自己」的图，按方位
    "front": "views/front.jpg",
    "back":  "views/back.jpg"
  },
  "cutout": {                             // 可叠加用；没有就不参与分层合成
    "front": "cutout/front.png"
  },
  "anchors": {                            // 归一化坐标 0..1，相对画布
    "front": {
      "shoulderLeft":  [0.38, 0.19],
      "shoulderRight": [0.62, 0.19],
      "waist":         [0.50, 0.43],
      "hemLeft":       [0.44, 0.55],
      "hemRight":      [0.56, 0.55]
    }
  }
}
```

字段口径：

- **`source`** 只表示来源与可写性，UI 上要标注（内置 / 我的），但两者在衣橱、选择器、搭配里的地位完全一样。
- **`kind`** 决定它出现在哪个栏目：`garment/accessory` 是穿的，`avatar` 是穿它的底。
- **`slot`** 复用现有 `GarmentSlot`，不加新类别；`avatar` 的 slot 为空。
- **`views`** 是这件东西自己的图（平铺或整人），用于衣橱大图与选择器缩略图。
- **`cutout` + `anchors`** 是分层合成的输入。缺这两个字段的 item 只能参与「已缓存整图」的展示，不能合成新组合。
- **`id`** 规则：`seed:<旧 assetID>`（保留旧 id 便于迁移）、`user:<uuid>`。**解析链只认 id，不认名字。**

## 2. 双源仓库：`ItemRepository`

```swift
protocol ItemSource {
    var isWritable: Bool { get }
    func items() -> [WardrobeItem]
    func item(id: String) -> WardrobeItem?
    func url(itemID: String, relativePath: String) -> URL?
}

final class ItemRepository {
    let seed: ItemSource        // Bundle/Seed，只读
    let library: ItemSource     // Application Support/Library，可写
    func allItems(slot: GarmentSlot?) -> [WardrobeItem]
    func item(id: String) -> WardrobeItem?
    func imageURL(for item: WardrobeItem, angle: TryOn2DViewAngle) -> URL?
    func save(_ item: WardrobeItem) throws        // 只能进 library
    func delete(_ item: WardrobeItem) throws      // 只能删 library
}
```

规矩：

- **同名冲突不合并**：id 前缀不同，`seed:` 与 `user:` 永远是两条，UI 按「内置优先、我的在前」排序（我的在上）。
- **不复制 seed**：`Library/` 里没有的 id 一律回落到 `Seed/`，648 张图继续留在包里，不做首次启动全量复制。
- 「把内置某件改一改再存成我的」= `duplicateToLibrary(item)`，复制目录并换 `user:` id。

## 3. 存储布局（两种来源同一形状）

```
Bundle/Seed/
  items/<id>/item.json
  items/<id>/views/front.jpg
  items/<id>/cutout/front.png
  avatars/<id>/item.json + views/front..br45.jpg
  looks/index.json                      # 内置 648 张的索引（由原 combos.json 生成）
  looks/<lookID>/front..br45.jpg

Application Support/Library/
  items/<uuid>/item.json + views/ + cutout/
  avatars/<uuid>/item.json + views/
  looks/<lookKeyHash>/front..br45.jpg    # 合成或生成出来的结果，落盘即离线可看
```

`Library/` 是唯一可写区域；删 `Library/` 等于回到「纯内置测试版」。

## 4. 渲染收敛成 `Look`

```swift
struct LookKey: Hashable {
    let avatarID: String
    let itemIDs: [String]        // 按 slot 排序后拼接，保证同一套只有一条
}

enum LookQuality { case cached, composited, pending }

struct LookResolution {
    let key: LookKey
    let folder: URL?             // 有图时指向 views 目录
    let quality: LookQuality
    let note: String?            // 「包的效果图基于牛仔裤 + 白 AF1」这类替身说明
}
```

解析顺序（**只有一条链**，不再有「内置专用」分支）：

1. `Library/looks/<hash>/<angle>.jpg` 存在 → `cached`（用户录入或生成过的组合）
2. `Seed/looks/index.json` 命中 → `cached`（就是今天的 648 张，索引里带 `baseKey` 与 `note`，沿用现有替身口径）
3. 所有 item 都有 `cutout` 与 `anchors` → `composited`（本地分层合成，标「预览」）
4. 否则 → `pending`（画布显示「这套还没生成」，并提供「生成这一套」入口）

**关键转变**：今天的 `resolve(top:bottom:shoes:bag:eyewear:)` 里的包/眼镜/长背带包分支，全部下沉为
`Seed/looks/index.json` 里的「一个 look 覆盖哪些 item 组合 + 替身说明」，代码里不再写死分支。
新增内置批次（比如以后补 8 方位单品图）只需扩索引，不改代码。

## 5. 录入流程

### 5.1 我的衣服（阶段 3）

```
衣橱 → ＋ → 拍照 / 从相册选
   → 引导框（平铺拍满 / 上身正面）
   → 本地抠图（VisionKit subject lifting，iOS 17，不联网）
   → 边缘微调（阈值滑块 + 保留/擦除笔刷，只做最简两件）
   → 表单：类别（上衣/外套/下装/鞋/包/眼镜）、名称、颜色
   → 落 Library/items/<uuid>/：views/front.jpg + cutout/front.png
   → 衣橱立刻出现，标「我的 · 仅正面」
```

只录正面也能用：选择器里可被选中，出图为 `composited` 预览或 `pending`。
录入更多方位（正/侧/背）时把 `views` 补全，`composited` 就能覆盖更多角度。

### 5.2 我的人像（阶段 4）

```
设置/衣橱 → 我的人像 → ＋ → 拍照或选一张全身正面照
   → 生成 8 方位基座（阶段 4a：只支持正面，先打通；阶段 4b：接生成服务出全 8 方位）
   → 落 Library/avatars/<uuid>/：item.json + views/
   → 成为「我的人」，试穿页顶部可切换人像
```

人像与衣服的地位对称：都是一条 item，只是 `kind == avatar`，且它提供 `anchors` 基准
（衣服的锚点坐标以人像画布为参照，换人像要重算或用相对锚点）。

## 6. 迁移与兼容

- **旧快照不动**：`Outfit.selections` 里存的是 `top_gray_tshirt` 这类旧 id，读取时加 `seed:` 前缀归一化；
  写回时按去前缀保存，老版本 App 仍能读。
- **`GarmentCatalog` 保留一版做桥**：阶段 1 用脚本从它生成 `Seed/items/*.json`，随后把 `GarmentCatalog.all`
  改为「从仓库读并缓存」，对外仍暴露同名字段（`asset(id:)`、`defaultSelections`），避免一次性改穿所有页面。
- **`combos.json` 保留**：内容迁进 `Seed/looks/index.json`，两者由同一脚本生成，过渡期双写。
- 不升 `LocalSnapshot.schemaVersion`：设置与搭配结构不变。

## 7. 与设置页的关系

- 「关于」里的素材条数改为分项：`内置 648 张 · 76 组 / 我的 N 件`（数据来自仓库，不是常量）。
- 设置新增一档「我的库」：占用空间、清空我的录入（保留内置），放阶段 3 之后做。

## 8. 分阶段（对应 tasks.md）

| 阶段 | 产出 | 用户能感知的变化 | 成本 |
|---|---|---|---|
| 1 | 模型 + 仓库 + 脚本生成 Seed | 无（内部打通） | 小 |
| 2 | 衣橱/试穿/搭配改读仓库 | 衣橱出现「我的」分区；内置行为不变 | 中 |
| 3 | 衣服录入（拍照 + 抠图 + 入库） | 能录入自己的衣服并在选择器里选到 | 中 |
| 4 | 人像录入 | 能换成自己的人 | 中（4b 依赖生成服务） |
| 5 | Look 缓存 + 分层合成（预览档） | 录入的衣服能出现在身上，标「预览」 | 中大 |
| 6 | 生成档接入 | 预览可点「生成高清」 | 取决于服务 |

## 9. 风险与已知取舍

- **分层合成的版型**：只靠 2D 锚点缩放/贴图，褶皱与遮挡不自然。所以一律标「预览」，不冒充实拍。
- **生成服务的费用**：阶段 6 每张都要钱，必须显式点按触发，不做自动预生成。
- **人像重算**：换人像后，旧 look 缓存按 `LookKey` 里含 `avatarID` 自动失效，不会串图。
- **数据体量**：一张整人图约 200–400KB，用户录 100 套组合就是 30MB 级，需要在阶段 5 加「缓存上限/清理」。
