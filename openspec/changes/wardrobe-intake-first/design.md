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

## 5. 录入流程：先做「多视图导入」，不做拍照与抠图

这一版的录入入口只有一件事：**把已经存在的图片按方位导进应用**。
不做相机引导、不做抠图、不做边缘微调——那些等图片导入这条链路跑顺了再说。

### 5.1 导入向导（唯一的录入入口）

```
衣橱 ＋ → 导入图片
第 1 步 / 4   这次导入什么？
  ○ 我的人像      同一人的整人图，1–8 个方位
  ○ 我的衣服      平铺 / 商品图，常见正面 + 背面
  ○ 一套造型      整人效果图（穿好了的一整套），1–8 个方位

第 2 步 / 4   选图
  系统相册（PhotosPicker，最多 8 张）/ 文件 App（文件夹里挑）
  允许只选 1 张：缺的方位之后还能补

第 3 步 / 4   分配方位（这一步是核心）
  ┌ 已选 8 张 ────────────────────────┐
  │ [缩略1] [缩略2] [缩略3] [缩略4] … │
  │  正面     左前45   正左     正背    │  ← 标签可直接点开改
  └───────────────────────────────────┘
  方位槽：正面 · 左前45 · 正左 · 后左45 · 正背 · 后右45 · 正右 · 右前45 · 未使用
  自动分配：文件名含 front/back/left/right/45/正/侧/背 → 先猜；
            剩下的按选中顺序补空位；猜冲突或猜不到的落到「未使用」，由人点一下指定。

第 4 步 / 4   命名与预览
  名称、类别（上衣/外套/下装/鞋/包/眼镜）、颜色、「这是我本人」（人像必有）
  预览：以某一方位为封面，逐张翻看；体积提示（8 张约 2–3MB）
  → 落库 → 衣橱 / 选择器 / 搭配立刻可见
```

### 5.2 三类导入落到哪

| 导入类型 | 落库位置 | 参与渲染的方式 |
|---|---|---|
| 我的人像 | `Library/avatars/<id>/` | 作为「穿衣服的底」，试穿页顶部可切换；缺方位时用最接近的已有方位并在角上标注 |
| 我的衣服（平铺） | `Library/items/<id>/` | 先只用于衣橱大图与选择器缩略图；要真正「穿到身上」需要 cutout，留到分层合成阶段 |
| 一套造型 | `Library/looks/<hash>/` + 一条 `look.json` | 当作「已有的整套效果图」展示：8 方位可翻、可存相册；暂不反推单品配方 |

这条取舍很重要：**平铺衣服图不能直接变成身上的衣服**，因为整套渲染依赖「人+衣合成好的整图」。
所以「我的衣服」这一版只做到「进衣橱、能被选中」，真上身要么等分层合成（要 cutout），
要么走生成（要服务）。这一点在 UI 上必须写清楚，不能让人以为导进去就能穿。

### 5.3 方位与文件约定

- 八个方位沿用现有 `TryOn2DViewAngle`（front / fl45 / left / bl45 / back / br45 / right / fr45）。
- 允许任意子集：只有正面也允许入库，角标「仅正面」。
- 文件名猜方位的关键词表：`front/正面/前`、`back/背面/后`、`left/左`、`right/右`、`fl45/左前`、`fr45/右前`、`bl45/后左`、`br45/后右`。
- 猜不中不报错、不阻塞，只把人引到「未使用」让人自己点。

### 5.4 复用到种子

脚本 `scripts/gen-seed.py` 生成 `Seed/` 时走**同一个 `item.json` 结构与同一个方位枚举**，
等于「种子也是一次批量导入的产物」。这样以后内置素材扩充，与用户导入走同一条校验路径。

### 5.5 与设置的关系

- 设置「关于」分项显示：`内置 648 张 / 76 组 · 我的人像 N · 我的衣服 M · 我的造型 K`。
- 设置「我的库」在这一版只提供「查看占用」，删除能力等导入稳定后再开。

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
| 3 | 导入向导（多方位图片） | 能把自己的人像、衣服、整套造型导进来 | 中 |
| 4 | 人像参与试穿 | 试穿页能切换「我的人 / 测试人偶」 | 小 |
| 5 | 分层合成（要 cutout） | 平铺衣服能出现在身上，标「预览」 | 中大 |
| 6 | 生成档接入 | 「我的衣服 + 我的人」出高清整图 | 取决于服务 |

## 9. 风险与已知取舍

- **分层合成的版型**：只靠 2D 锚点缩放/贴图，褶皱与遮挡不自然。所以一律标「预览」，不冒充实拍。
- **生成服务的费用**：阶段 6 每张都要钱，必须显式点按触发，不做自动预生成。
- **人像重算**：换人像后，旧 look 缓存按 `LookKey` 里含 `avatarID` 自动失效，不会串图。
- **数据体量**：一张整人图约 200–400KB，用户录 100 套组合就是 30MB 级，需要在阶段 5 加「缓存上限/清理」。
