# Proposal

## Why

上一轮交付的「成片」只是 6 张固定图，用户点不开自己的搭配：他真正要的是「2D 试穿」——在 2D 界面上像 3D 一样点选上衣、下装、鞋，立刻看到这套穿在自己身上的效果。

2D 无法像 3D 那样实时渲染换装，唯一可行路径是**提前把每个组合整套生成好**，App 里只做「组合 key → 预生成图」的查表切换。这样切换是瞬时的、完全离线，也不需要用户等到模型出图。

## What Changes

- 建立 2D 搭配矩阵：4 件上衣 × 3 件下装 × 3 双鞋 = **36 套**，全部用同一写真数字人 + 真实单品图，经豆包图片编辑（免费额度）生成。
- 新增资源目录 `Resources/TryOn2D/`：36 张 1254×1881 竖版 jpg（6.8 MB）+ 清单 `combos.json`（三个槽位的可选项顺序 + 36 条组合映射）。
- 新增 `Domain/TryOn2D.swift`：`TryOn2DCombo` / `TryOn2DSlot` / `TryOn2DLibrary`（清单解析、选项按品类取、图片按文件名读并缓存）。
- 新增 `Features/TryOn2D/TryOn2DView.swift`：
  - 顶部大图（2:3），右上角「保存到相册」「分享」。
  - 第二排是**类别槽位**（上衣 / 下装 / 鞋），可横滑。
  - 第三排是**该类别下的单品**，可横滑，选中描边。
  - 切换任一单品 → 立即换成对应整套图；该组合缺图时显示「这套组合还没有生成」占位，不崩溃。
- `Features/RootView.swift` 调整：2D 试穿成为**第 1 个 Tab、启动默认页**；3D 试穿第 2；衣橱、搭配第 3/4；成片保留为第 5 个 Tab（放外套等未纳入矩阵的机型）。
- 单元测试新增 `testEveryTryOn2DComboIsBundled`：组合数必须 36、三个槽位选项数 4/3/3、每张图都能解码、引用的单品 id 都存在。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `local-3d-studio`：新增「2D 试穿（组合矩阵点选换装）」能力，并把 2D 试穿确立为启动默认入口。

## Impact

- 新增：`Domain/TryOn2D.swift`、`Features/TryOn2D/TryOn2DView.swift`、`Resources/TryOn2D/`（37 个文件）。
- 修改：`Features/RootView.swift`、`FitRoomTests/FitRoomTests.swift`；`project.yml` 已按目录自动纳入资源，无需手改（需重跑 `generate-project.sh`）。
- 生成期调用 6 批 × 6 张豆包图片编辑，全部落在免费额度内，成本 0；App 运行期零网络、零费用。
- 47MB 的 3D 模型仍走 GitHub Release，不进 git；本轮新增的 6.8MB 图片直接随包，仓库体积可接受。

## 边界

- 本轮矩阵只含上衣 / 下装 / 鞋。**外套（2 件）、包（3 个）、眼镜（3 副）未纳入**——全纳入会到 576 套，生成量与包体都不划算，等需要时按「加一个槽位就乘一次」的方式增量扩。
- 2D 图是静态单角度，不能转视角、不能改姿势；这两点仍由 3D 试穿承担。
- 组合图是「整套拍好」的，所以单品的颜色/版型改动必须重新生成该组合——这是预生成路线的固有代价，已在 design.md 记录。
