# Proposal

## Why

3D 试穿解决了「点选瞬换、转圈看」，但版型来自模板，照片贴到筒体上会有拉伸，看不出真实穿着效果。用户要的是「先有 2D 搭配图，先保存起来，把功能做起来」：先产出好看的成片，让它成为 App 里看得见的一等公民，而不是等 3D 版型调好。

## What Changes

- 新增离线生成流程：写真数字人 + 真实单品 → AI 换装 → 一张竖版 2:3 全身成片，生成后连同清单入包，App 只读本地。
- 首批 6 张成片（6 套搭配），引擎两款并存：
  - 美图 MeituHub `image-outfit-swap`：1 张，10 Credits ≈ ¥1.4（免费额度已用完，余额 0）。
  - 豆包图片编辑（免费额度）：5 张。
- 新增 `scripts/compose-outfit-reference.swift`：把若干件单品的正面图拼成 1024×1536 竖版参考图（换装接口的输出画幅会跟随参考图，必须 2:3）。
- App 新增「成片」Tab 并设为**首个 Tab、启动默认页**：两列网格、点开大图、保存到相册、系统分享；3D 试穿退到第二个 Tab 并改名为「3D 试穿」。
- 成片清单 `Resources/Outfits/outfits.json` 记录每张的引擎、成本与所用单品，详情页直接展示。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `local-3d-studio`：新增「2D 搭配成片」浏览与保存能力，作为 3D 试穿的补充视图。

## Impact

- 新增 `Domain/OutfitLook.swift`、`Features/Looks/LooksView.swift`、`Resources/Outfits/`（6 张 jpg + 清单，2.1 MB）、`scripts/compose-outfit-reference.swift`。
- 修改 `Features/RootView.swift`（成片设为第 1 个 Tab，3D 试穿改为第 2 个）与 `FitRoomUITests`（先切到「3D 试穿」再操作）。
- 生成期会调用付费接口，App 运行期完全离线、不产生费用。
- 成片是静态图，不能换姿势、不能转视角——这一点由 3D 试穿承担。

## 成本与引擎现状

| 引擎 | 可用性 | 单价 | 版型/构图 |
|---|---|---|---|
| 美图 MeituHub 换装 | 免费额度已耗尽，余额 0 | 10 Credits ≈ ¥1.4/张；¥69.99 / 500 Credits | 最佳：构图与版型同时保住 |
| 豆包图片编辑（本工具） | 免费额度可用 | 免费额度内 | 好：身份与单品都准，复杂叠穿偶有简化 |
| 豆包 Seedream 5.5 / 5.0（Ark） | 账号未开通（`ModelNotOpen`） | — | 未验证 |
