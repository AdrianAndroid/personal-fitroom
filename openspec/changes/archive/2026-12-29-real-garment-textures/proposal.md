# Proposal

## Why

上一版衣橱里的衣服全部是程序化几何 + 纯色材质，用户看到的是「占位积木」，不是自己的衣服。用户已明确要求：**衣服不要用模拟的，要用收集的真实素材**，同时**先不支持修改颜色**，先把「点选真实单品立刻上身」这条主链路跑通。

仓库里已经准备好 `test-assets/garment-multiview/`：18 套真实单品、95 张实拍（公开商品图库 / 摄影教程，来源与校验和见该目录 README 与 `SHA256SUMS.txt`），每套多为 `front.jpg` + `back.jpg`。

## What Changes

- 衣橱数据源从程序化占位改为 18 件真实单品，类别收敛为 6 个：上衣 4、外套 2、下装 3、鞋 3、包 3、眼镜 3。
- 帽子类别整体移除：没有任何帽子素材，保留空类别只会让界面出现空白区。
- 新增 `scripts/prepare-garment-textures.swift`：把每套正/背面合成一张 `1152×768` 图集（左半正面、右半背面，白底 letterbox、4% 内边距），并输出 `288×384` 缩略图。产物 36 张、合计 1.2 MB，随仓库入库。
- 渲染层改为「版型模板网格 + 照片贴图」：模板网格仍是按身体轮廓生成的筒体/扫掠管，UV 用**平面投影**映射到图集的正/背面两半，背面水平镜像；包与提手改用轴对齐盒的六面投影。
- 材质改为图集贴图；缺图时回退该单品的默认纯色，不崩。
- 移除颜色编辑行与 `colorButton`，单品格改为显示真实缩略图。
- 新增 `GarmentTextures`：**按 URL 读取 bundle 内 jpg**，`UIImage(named:)` 对散装 jpg 不可靠（实测返回 nil），统一走 `UIImage(contentsOfFile:)` 与 `TextureResource.load(contentsOf:)` 并缓存。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `local-3d-studio`：衣橱内容改为真实素材、类别从 7 类收敛到 6 类、取消换色、单品格显示真实缩略图。

## Impact

- 修改 `Domain/Garment.swift`、`Rendering/RealisticAvatarStore.swift`、`Rendering/AvatarFactory.swift`、`Features/Studio/StudioView.swift`、`FitRoomTests/FitRoomTests.swift`、`FitRoomUITests/FitRoomUITests.swift`。
- 新增 `Rendering/GarmentTextures.swift`、`Resources/Garments/*.jpg`、`scripts/prepare-garment-textures.swift`。
- 新增资源目录后必须重新执行 `./scripts/generate-project.sh`，否则图不进 bundle。
- 旧快照里指向已删除单品（如 `top_soft_hoodie`、`headwear_cap`）的选择会被忽略，不报错。
- 不新增网络请求、第三方依赖或付费调用。

## 已知上限

- 版型由模板决定，不是精确复刻用户那件衣服的裁剪；平面投影贴到筒体上，袖口、边缘会有拉伸。
- 眼镜只有约 2 cm，仍用深色镜片几何、不贴照片。
