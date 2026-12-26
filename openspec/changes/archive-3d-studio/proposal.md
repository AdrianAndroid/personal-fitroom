# Proposal

## Why

用户认定 2D 搭配效果已经够用（36 套 × 8 方位），决定**先把 3D 从产品里拿掉**，把精力集中到 2D 上；3D 的代码、模型、思路先归档保存，等 2D 产品做好再考虑回来。

现状问题：

- 3D 页占着一个主 Tab，还带着 142MB 写真模型，构建前必须联网/带缓存，否则构建直接失败；
- 3D 的换装壳效果本身不理想（肩线、贴合、原模型自带衣物遮挡），留着反而是干扰；
- 衣橱 / 搭配页里「去试衣间」的跳转会把人带到 3D，形成回不去的死路。

## What Changes

- **UI**：移除「3D 试穿」Tab；衣橱、搭配页不再有跳 3D 的入口。
- **代码**：把纯 3D 的文件（3D 页面、人偶参数编辑、ARKit 场景、程序化人偶工厂、usdz 写真模型加载）整体移到仓库根的 `archive/3d-studio/`，不再参与编译；数据层（`StudioViewModel`、`AvatarProfile`、`Outfit`、`GarmentTextures`）留在 App 内，因为衣橱 / 搭配 / 2D 都在用。
- **构建**：写真模型不再是大体积前置条件，缺失只警告不报错（恢复 3D 时才需要）。
- **测试**：删掉两条依赖 3D 页的 UI 测试，补一条 2D 方位切换的 UI 测试。

## Capabilities

### Modified Capabilities

- `local-3d-studio`：3D 试穿从产品的可用能力中移除；2D 试穿保持并成为唯一试穿入口。

## Impact

- 移动（不进 App target）：`Features/Studio/StudioView.swift`、`Features/Studio/AvatarProfileEditor.swift`、`Rendering/StudioSceneView.swift`、`Rendering/AvatarFactory.swift`、`Rendering/RealisticAvatarStore.swift`。
- 移动（仍在 App 内）：`StudioViewModel.swift` → `Features/Shared/`。
- 改动：`Features/RootView.swift`、`Features/Wardrobe/WardrobeView.swift`、`Features/Outfits/OutfitsView.swift`、`apps/ios/project.yml`（构建检查放宽）、`FitRoomUITests`。
- 归档目录附 `README.md`，写清被移走的文件清单与恢复步骤。

## 不做什么

- 不删 git 历史里任何东西，3D 代码全部保留在 `archive/3d-studio/` 与历史提交里。
- 不动写真模型资产本身（usdz 仍在 Release / 本地缓存，随时可恢复）。
- 不给 2D 补「保存搭配」，那是下一个独立需求。
