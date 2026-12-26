# 2026-12-26 衣橱接入真实服装素材

## 目标

上一版衣橱是程序化几何 + 纯色。这次把衣服换成用户自己收集的实拍素材，验证「点选真实单品 → 立刻上身」的主链路；按用户要求**本版不做换色**。

## 做了什么

1. **素材清点**：`test-assets/garment-multiview/` 18 套单品、95 张实拍。每套多为 `front.jpg` + `back.jpg`；鞋类（03/13/14）没有正背面，用 `three-quarter.jpg` + `inner-side.jpg`。
2. **纹理生成脚本**：`scripts/prepare-garment-textures.swift`，Swift + CoreGraphics + ImageIO（本机没有 PIL，`sips` 也不能合成）。
   - `<id>-atlas.jpg` 1152×768：左半正面、右半背面，等比缩放 + 白底 letterbox + 4% 内边距。
   - `<id>-thumb.jpg` 288×384：只取正面。
   - 一次跑通 18/18，36 张合计 1.2 MB。
3. **领域模型**：`GarmentSlot` 改为 6 类（去掉帽子——没有素材），`GarmentStyle` 12 款，`GarmentAsset` 增加 `textureID`，18 件单品按 上衣 4 / 外套 2 / 下装 3 / 鞋 3 / 包 3 / 眼镜 3 分布。
4. **渲染**：版型模板网格 + 平面投影 UV 贴图；包和提手改成轴对齐盒六面投影；材质改用图集，缺图回退纯色。
5. **界面**：删掉颜色行，单品格换成真实缩略图。

## 踩到的坑

**`UIImage(named:)` 对 bundle 根目录的散装 jpg 返回 nil。**

- 现象：资源确实在 `FitRoom.app/` 根目录（`file` 确认是有效 JPEG），但单元测试里 `UIImage(named: "green-hoodie-thumb")` 和 `UIImage(named:in:)` 全部 nil；改用 `bundle.url(forResource:withExtension:)` + `UIImage(contentsOfFile:)` 立刻通过。
- 影响：SwiftUI 的 `Image("name")` 和 `TextureResource.load(named:)` 同一条路径，如果直接用名字加载，运行时缩略图会空白、贴图会退化纯色，且**不报错**。
- 处置：新增 `GarmentTextures`，统一按 URL 读取并缓存，缺图打日志。

**新增资源目录必须重新生成工程。** `Resources/Garments/` 加完要跑 `./scripts/generate-project.sh`，否则图不进 target。

**新增 Swift 文件同样要重新生成工程**，第一次编译报 `cannot find 'GarmentTextures' in scope` 就是这个原因。

## 验证

- `xcodebuild test -only-testing:FitRoomTests`：12 个用例全通过，含新增的「18 件单品的图集与缩略图都在 bundle 且能解码」。
- 真机构建 `-sdk iphoneos -destination 'generic/platform=iOS'` 通过，`devicectl` 安装并启动，客户端留在手机上供验收。

## 已知上限（已向用户说明）

- 版型是模板，不是精确复刻；平面投影贴到筒体上，袖口和边缘会拉伸。
- 眼镜只有约 2 cm，仍旧用深色镜片几何，不贴照片。
- 帽子类别暂时没有素材，等有素材再加回。
