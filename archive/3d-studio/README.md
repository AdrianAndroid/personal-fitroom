# 3D 试穿模块（已归档）

2026-12-27 起，3D 试穿从 App 下线，产品只保留 2D 搭配。这里的代码是完整源码，**不参与编译**，等 2D 产品做好后再考虑恢复。

## 为什么归档

- 3D 换装壳效果不达标：肩线错位、袖口与躯干贴合差、原模型自带衣物会透出来；
- 3D 页需要 142MB 写真模型（usdz），构建前必须联网或带缓存，拖慢整条链路；
- 用户判断 2D 搭配（36 套 × 8 方位）已经够用，精力先集中在 2D。

## 文件清单

| 文件 | 作用 |
| --- | --- |
| `Features/Studio/StudioView.swift` | 3D 试穿页：人偶胶囊、场景卡、六类换装浮层、保存搭配 |
| `Features/Studio/AvatarProfileEditor.swift` | 人偶参数编辑（身高 / 体重 / 腰围 / 肩宽） |
| `Rendering/StudioSceneView.swift` | `ARView(cameraMode: .nonAR)` 封装 + 相机 `PerspectiveCamera` + 快照 |
| `Rendering/AvatarFactory.swift` | 程序化人偶与衣物壳几何（`MeshDescriptor` 生成） |
| `Rendering/RealisticAvatarStore.swift` | usdz 写真模型加载与骨骼/材质处理 |

## 留在 App 里的东西（别一起搬）

- `apps/ios/FitRoom/Features/Shared/StudioViewModel.swift`：衣橱 / 搭配 / 持久化都在用它，只是名字还叫 Studio；
- `apps/ios/FitRoom/Rendering/GarmentTextures.swift`：2D 右栏与单品卡用它的图集缩略图；
- `apps/ios/FitRoom/Domain/AvatarProfile.swift`、`Domain/Outfit.swift`：持久化快照的数据类型，删了会破 schema（旧存档还能读）。

## 恢复步骤

1. 搬回源码：
   ```bash
   git mv archive/3d-studio/Features/Studio/*.swift apps/ios/FitRoom/Features/Studio/
   git mv archive/3d-studio/Rendering/*.swift apps/ios/FitRoom/Rendering/
   ```
2. `RootView` 加回 Tab（放在 2D 之后）：
   ```swift
   StudioView(model: model)
       .tabItem { Label("3D 试穿", systemImage: "cube.fill") }
   ```
3. 衣橱 / 搭配页恢复 `openStudio` 参数与跳转（`WardrobeView`、`OutfitsView`）；
4. `apps/ios/project.yml` 的 preBuildScript 把写真模型检查改回 `exit 1`，并在仓库根执行 `./scripts/fetch-assets.sh` 拉模型；
5. `./scripts/generate-project.sh` 重新生成工程（`sources` 是整目录，xcodegen 会自动收进来）；
6. `docs/dev-log/2026-12-27-archive-3d-studio.md` 里记着当时为什么下线，改之前先读一遍。
