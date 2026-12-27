# 2026-12-27 成品 Tab 保留与持久保存

## 一句话

用户口径更新：**「成品」Tab 要保留，服务返回的成品要持久保存；下次打开直接显示成品，没有成品时才点去试穿，已有成品可强制更新。**

这与上一轮 `app-no-bundled-assets` 里「不把成品做成成品库/成片层、只落 `Caches/tryon` 可清」的口径相反，本轮按新口径改代码与规格。

## 数据模型与存储

| 层 | 改动 |
|---|---|
| `Domain/SavedResult.swift`（新增） | `SavedResult`：id、title、createdAt/updatedAt、avatarID、garmentIDs（本机素材 id，不展示、不属服务端编号） |
| `Domain/Outfit.swift` | `LocalSnapshot` 增 `results: [SavedResult]`；`decodeIfPresent` 回落 `[]`，老快照兼容、不升 schemaVersion |
| `Domain/TryOn2DCache.swift` | 增 `resultsRoot = Application Support/FitRoom/Results` 与 `copyCacheToResult` / `resultImage` / `storeResult` / `deleteResult`；`clear()` 只清 `Caches/tryon` 临时缓存 |
| `StudioViewModel` | 增 `results` / `sortedResults` / `addResult` / `touchResult` / `deleteResult` |
| `Features/Results/ResultsView.swift`（新增） | 首屏「成品」Tab：直接显示最近一套成品（8 方位胶囊切换）+ 历史成品横条 + 强制更新 + 存相册/分享/删除/回到试穿；空态给「去试穿」 |
| `Features/RootView.swift` | 3 个 Tab：`成品 / 2D 试穿 / 衣橱`，启动落在「成品」 |
| `Features/TryOn2D/TryOn2DView.swift` | 出图成功后调 `addResult` 持久保存，并 `onGenerated` 自动切回「成品」Tab |
| `Features/Settings/SettingsView.swift` | 「清除临时缓存」文案注明不影响已保存成品，「关于」增「已保存成品 n 套」 |

强制更新用 `SavedResult` 里保存的人像 + 单品重新调 `TryOn2DService.generate`，成功后覆写该成品目录的 8 张图并刷新 `updatedAt`，id 与历史位置不变；失败给明确提示，不删原成品。

## 真机验收证据

- 注入验收素材（1 人像 + 绿卫衣/牛仔裤/球鞋），真机 `192.168.18.237` 请求本地服务 `job_66836b7c4a61` succeeded（回放 F0001）；
- `Application Support/FitRoom/Results/25959752-8E0D-449C-A2C9-29BA71485DDB/` 落 8 张方位图；
- `fitroom-local-state.json` 的 `results` 段记录 `avatarID` / `garmentIDs` / 标题 / 时间；
- 杀进程重开后「成品」Tab 首屏直接显示成品，8 方位切换正常；
- `DeviceAcceptanceTests` 真机 38 秒通过（含重启后直接显示成品）。

## 回归

- 真机：38 单元 + 6 UI（含真机端到端验收）全绿；
- 模拟器：38 单元 + 6 UI（验收用例自动跳过）全绿；
- 服务端契约 24/24 未动。

## 规格同步

`openspec/changes/app-no-bundled-assets/` 的 `proposal.md`、`design.md`、`spec.md`、`plan.md`、`tasks.md` 与 `README.md` 已按新口径更新；`spec.md` 新增「下次打开直接显示成品」「强制更新」「清除临时缓存」三个场景。
