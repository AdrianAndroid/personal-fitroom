# App 零内置素材：素材与成品都不进 App

## 为什么

当前 `FitRoom.app` 的 bundle 里塞着 261 MB 测试素材，与「App 只做散装单品 + 搭配、没有内置服装、素材由用户自己录入」的口径直接冲突：

| bundle 内资源 | 体积 | 内容 | 问题 |
|---|---|---|---|
| `Resources/TryOn2D/Views/` | 117 MB | 76 个目录、8 方位成品图 | **成品**被预置，试穿变成"本地选图"，与真实链路无关 |
| `Resources/Garments/` | 1.2 MB | 36 张 atlas/thumb 商品图 | 用户从没录过这些衣服，却出现在衣橱里 |
| `Resources/Outfits/` | 1.3 MB | 6 张 look + `outfits.json` | 同上，成品/成片层的残留 |
| `Resources/Avatar/hunyuan-v36-2m.usdz` | 142 MB | 3D 人像 | 内置素材 |
| `Resources/seed-items.json` | 12 KB | 18 条种子条目 | 首次启动把别人家的衣服写进我的库 |

## 做什么

1. **App bundle 清零测试素材**：删 `TryOn2D/Views`、`Garments`、`Outfits`、`Avatar/*.usdz`、`seed-items.json`，以及为它们服务的 `scripts/sync-8views.sh`。
2. **素材唯一来源 = 系统相册**：`PhotosPicker` 选图 → 落到该素材类型的方位槽 → 存进 App 沙盒。不预置、不下载、不从仓库同步。
3. **成品唯一来源 = 服务返回**：试穿上传人像图 + 单品图到服务，拿到 8 张后写进 `Caches/tryon/<served_code>/` 显示；**不进库、不打包、不承诺持久**（缓存可清）。
4. **空库启动 + 空态引导**：首次打开衣橱是空的，只有一个「＋」和一句引导，不再有示例衣服。
5. **素材可选带测试编号**：录入时可选填 `mockCode`（人像 `P0001`、单品 `I0001`–`I0020`），填了才走 mock 服务；不填走真实形态（只发图片）。

## 不做

- 不保留任何"演示模式""内置样例"。
- 不在 App 内做图片识别去猜编号（服务端已定为 422 拒绝猜）。
- 不把服务返回的成品做成"成品库/成片层"。
- 不动 `test-assets/` 与 `tools/mock-tryon-api/pool/`：那是服务与脚本的数据源，不进 App bundle。
