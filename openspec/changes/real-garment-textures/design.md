# Design

## 为什么是「模板网格 + 照片贴图」

单张商品照直接生成可绑骨、能穿的衣服属于研究级问题（本轮已经验证：混元 GLB 换装产物 `skins=0`、`animations=0`，无法驱动）。而 AI 每次重生成整人又无法满足「点选瞬换」。

因此贴身衣物走这条路：

1. 版型 = 已有的人体轮廓模板（筒体 / 扫掠管），保证能贴合这具写真数字人并随姿势稳定；
2. 视觉 = 用户自己那张照片，保证「是我的衣服」；
3. 换来的是版型精度上限：袖子形状、开襟、下摆细节以模板为准。

刚性配饰（包）不需要贴合身体，用轴对齐盒贴图即可；眼镜尺寸太小，贴图反而更脏，保留深色镜片。

## 纹理图集

`scripts/prepare-garment-textures.swift`

- 输入：`test-assets/garment-multiview/<dir>/front.jpg` + `back.jpg`（鞋类用 `three-quarter.jpg` + `inner-side.jpg`）。
- 输出：
  - `<textureID>-atlas.jpg` 1152×768：左半 0…575 放正面，右半 576…1151 放背面；等比缩放后白底居中，四周留 4% 内边距。
  - `<textureID>-thumb.jpg` 288×384：只取正面，等比缩放。
- 本机没有 PIL，也没有 `sips` 的合成能力，脚本用 Swift + CoreGraphics + ImageIO 直接实现。

## UV 投影

`RealisticAvatarStore.TextureProjection` 给每个款式一个固定投影框（世界坐标 x/y），把顶点位置线性映射到 0…1：

- 正面（法线 z ≥ 0）：`u = 0.01 + tx * 0.48`
- 背面（法线 z < 0）：`u = 0.51 + (1 - tx) * 0.48`（水平镜像，避免从背后看是反的）
- 纵向统一 `v = (yMax - y) / (yMax - yMin)`（Metal 纹理原点在左上）

投影框：

| 款式 | x 范围 | y 范围 |
|---|---|---|
| 上衣 | ±0.235 | 0.80 … 1.50 |
| 外套 | ±0.260 | 0.66 … 1.54 |
| 下装 | ±0.195 | 0.02 … 1.02 |
| 鞋 | ±0.195 | 0.00 … 0.24 |
| 包 | 0.040 … 0.400 | 0.60 … 1.08 |

网格生成函数（`ellipticalStack` / `sweepTube` / `planarBox`）在生成顶点时顺带算 UV；`makeDoubleSidedMesh` 复制背面三角形时同时复制 UV。

## 运行时加载

素材是散装在 bundle 根目录的 jpg，实测 `UIImage(named:)` 对散装 jpg 不可靠（单元测试里直接返回 nil）。所以统一走 URL：

- 缩略图：`UIImage(contentsOfFile:)`
- 贴图：`TextureResource.load(contentsOf:)`

两者都在 `GarmentTextures` 里各缓存一份，缺图打日志并回退纯色 / 占位图标，不崩。

## 取舍

- 去掉帽子类别：无素材，保留会出空白。
- 去掉换色 UI：真实素材本身就是「颜色」，再叠一层纯色会覆盖照片。`GarmentColor` 与 `colorID` 仅作为旧快照兼容字段保留。
- 旧快照里指向已删除单品的选择按缺省处理（`GarmentCatalog.asset(id:)` 返回 nil 即跳过），不做迁移。
