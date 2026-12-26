# 2026-12-27 · 3D 模块下线归档，产品回到只做 2D

## 决定

用户判断 2D 搭配（36 套 × 8 方位）已经够用，**先把 3D 拿掉**，精力集中到 2D 产品上；3D 的代码完整保存，等 2D 做好再考虑回来。

## 做法：移出 target，不是加开关隐藏

| 文件 | 处置 |
| --- | --- |
| `Features/Studio/StudioView.swift` | 移到 `archive/3d-studio/Features/Studio/` |
| `Features/Studio/AvatarProfileEditor.swift` | 同上 |
| `Rendering/StudioSceneView.swift`（ARKit 封装） | 移到 `archive/3d-studio/Rendering/` |
| `Rendering/AvatarFactory.swift`（程序化人偶 + 衣物壳） | 同上 |
| `Rendering/RealisticAvatarStore.swift`（usdz 写真模型） | 同上 |
| `Features/Studio/StudioViewModel.swift` | **留在 App**，挪到 `Features/Shared/`（衣橱 / 搭配 / 持久化都在用） |
| `Rendering/GarmentTextures.swift` | 留（2D 右栏与单品卡要图集缩略图） |
| `Domain/AvatarProfile.swift`、`Domain/Outfit.swift` | 留（持久化快照的字段，删了旧存档读不出来） |

用 `git mv` 搬的，历史不断；`archive/3d-studio/README.md` 写清文件清单与 6 步恢复流程。

## UI 收口（顺手把死链接清掉）

- `RootView`：删掉「3D 试穿」Tab，现在是 2D 试穿 / 衣橱 / 搭配 / 成片 四个；
- 衣橱：去掉 `openStudio`，点单品只选中（「可穿 · 3D」胶囊改成「已入库」，说明文案改成「2D 用的是预生成成片，不是实时渲染」）；
- 搭配：去掉 `openStudio`，卡片点击只应用搭配；空态文案改成实话「2D 试穿还不支持保存搭配」。

## 构建链路的变化

`project.yml` 的 preBuildScript 原来在 142MB 写真模型缺失时 `exit 1`，现在改成**只警告**：

```
warning: 写真模型缺失（3D 模块已归档，不影响构建）
note: 只有恢复 3D 前才需要 ./scripts/fetch-assets.sh
```

意义：新机器 clone 下来不用先下 142MB 模型就能构建，`FitRoom.app` 也瘦了。

## 测试

- 单元测试 **16/16 通过**（真机）。测试里对 `StudioViewModel` / `AvatarProfile` 的用例照旧跑，因为数据层留下了。
- UI 测试重写两条，真机 **2/2 通过**：
  - `testTabsExposeOnlyTwoDTryOn`：Tab 里只有「2D 试穿」、没有「3D 试穿」，画布图出现；
  - `testSwitchViewAngleByButtons`：点右切换 → 右前45 → 正右；点中间回正；点左切换 → 左前45。
- 踩坑：中间方位按钮的 `accessibilityIdentifier` 挂在 `VStack` 上时，里面两行 `Text` 也能被匹配到，报 `Multiple matching elements found`。加 `.accessibilityElement(children: .combine)` 合并成一个元素才稳定。

## 留在手机上的状态

最新构建已装到 iPhone 11 并启动（pid 15719），没开模拟器。

## 没做的

- 3D 的写真模型资产没动（Release / 本地缓存里都在），恢复时不用重新生成；
- 2D 页还不能「保存搭配」，所以「搭配」页在新装环境下是空态——这是下一个独立需求；
- 这次没动 `openspec/changes/archive-3d-studio` 之外的旧变更文档。
