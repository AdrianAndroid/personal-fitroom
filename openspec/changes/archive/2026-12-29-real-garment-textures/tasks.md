# Tasks

## 1. 素材与纹理产物

- [x] 1.1 清点 `test-assets/garment-multiview/` 的 18 套单品与 95 张实拍，登记每套用哪两张图。
- [x] 1.2 新增 `scripts/prepare-garment-textures.swift`，一次跑通 18/18，产出 36 张 atlas/thumb。
- [x] 1.3 产物落到 `apps/ios/FitRoom/Resources/Garments/`（1.2 MB，可入 git）。

## 2. 领域模型

- [x] 2.1 `GarmentSlot` 收敛为 6 类（上衣/外套/下装/鞋/包/眼镜），移除帽子。
- [x] 2.2 `GarmentStyle` 调整为 12 款，删除 `skirt`/`boots`/`cap`，补充 `longSleeve`/`vest`。
- [x] 2.3 `GarmentAsset` 增加 `textureID`；18 件单品按 4/2/3/3/3/3 分布。

## 3. 渲染

- [x] 3.1 `RealisticAvatarStore` 改为按款式分组，传入各自投影框。
- [x] 3.2 网格工具支持 UV（`ellipticalStack` / `sweepTube` / 新增 `planarBox` / `makeDoubleSidedMesh`）。
- [x] 3.3 材质改用图集贴图，缺图回退默认纯色。
- [x] 3.4 删除 `makeSkirt`/`makeCap`，`AvatarFactory` 同步新枚举。

## 4. 界面

- [x] 4.1 移除颜色行与 `colorButton`。
- [x] 4.2 单品格显示真实缩略图，缺图回退 SF Symbol。
- [x] 4.3 新增 `GarmentTextures`，按 URL 读取 jpg 并缓存。

## 5. 验证与交付

- [x] 5.1 单元测试同步到 18 件单品、6 类；新增「每件单品图集与缩略图都在 bundle 且能解码」用例。
- [x] 5.2 `xcodebuild test` 全部 12 个用例通过。
- [x] 5.3 真机构建、安装并启动，保留运行中的客户端供验收。
