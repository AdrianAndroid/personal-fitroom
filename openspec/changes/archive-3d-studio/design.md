# Design

## 1. 为什么「移出 target」而不是「加开关隐藏」

加 feature flag 隐藏入口的做法，代码仍然参与编译、仍然依赖 RealityKit 与 142MB 写真模型，构建链路没有变轻，白留一个随时会烂的分支。直接移出 target：

- 构建不再需要写真模型，新机器 clone 下来就能跑；
- 3D 代码保持完整可读，恢复成本 = 把文件搬回去（不是从 git 里考古）；
- 出问题时的边界清楚：编译期就不存在 3D 符号。

## 2. 拆分边界

| 文件 | 处置 | 原因 |
| --- | --- | --- |
| `Features/Studio/StudioView.swift` | 归档 | 3D 页面本体 |
| `Features/Studio/AvatarProfileEditor.swift` | 归档 | 只服务 3D 人偶参数 |
| `Rendering/StudioSceneView.swift` | 归档 | ARKit `ARView(cameraMode: .nonAR)` 封装 |
| `Rendering/AvatarFactory.swift` | 归档 | 程序化人偶 + 衣物壳几何 |
| `Rendering/RealisticAvatarStore.swift` | 归档 | usdz 写真模型加载 |
| `Features/Studio/StudioViewModel.swift` | **留在 App**，挪到 `Features/Shared/` | 衣橱 / 搭配 / 持久化共用它的选择与搭配数据 |
| `Rendering/GarmentTextures.swift` | 留 | 2D 右栏与单品卡都用它的图集缩略图 |
| `Domain/AvatarProfile.swift`、`Domain/Outfit.swift` | 留 | 是持久化快照里的数据类型，删了会破 schema |

## 3. 文案与入口的真实性

3D 没了以后，衣橱点衣服「穿上并跳 3D」、搭配页空态「去试衣间」都会变成死链接，所以：

- 衣橱：点单品 = 选中（打上「已穿上」），**不跳页**；
- 搭配：卡片点击 = 应用该搭配的选择，不跳页；空态文案改成实话说「2D 试穿还不支持保存搭配」；
- 顶栏标题里的「试衣间」字样也一并去掉。

## 4. 构建检查

`project.yml` 的 preBuildScript 原来在写真模型缺失时 `exit 1`。3D 归档后这个前置条件失去意义，改成**只警告**，并提示「恢复 3D 前需要 `./scripts/fetch-assets.sh`」。

## 5. 恢复步骤（写给未来的自己）

1. 把 `archive/3d-studio/Features/Studio/*.swift` 搬回 `apps/ios/FitRoom/Features/Studio/`；
2. 把 `archive/3d-studio/Rendering/*.swift` 搬回 `apps/ios/FitRoom/Rendering/`；
3. `RootView` 加回 Tab：`StudioView(model: model).tabItem { Label("3D 试穿", systemImage: "cube.fill") }`；
4. 衣橱 / 搭配页恢复 `openStudio` 参数与跳转；
5. `project.yml` 的资产检查改回 `exit 1`，`./scripts/fetch-assets.sh` 拉写真模型；
6. `./scripts/generate-project.sh` 重新生成工程（sources 是整目录，xcodegen 会自己收进来）。
