# 设计：App 零内置素材

## 1. 一句话

App 里不再有任何测试图片；素材只从相册进来，成品只从服务回来，两者都只落在沙盒，不进 bundle。素材进本地库，成品持久保存在独立成品目录。

## 2. 要删的东西（bundle 清零）

| 路径 | 处理 |
|---|---|
| `apps/ios/FitRoom/Resources/TryOn2D/Views/**` | 删除（含 `accessories/` 等 76 个目录） |
| `apps/ios/FitRoom/Resources/Garments/**` | 删除（36 张 atlas/thumb） |
| `apps/ios/FitRoom/Resources/Outfits/**` | 删除（6 张 look + `outfits.json`） |
| `apps/ios/FitRoom/Resources/Avatar/*.usdz` | 删除（142 MB） |
| `apps/ios/FitRoom/Resources/seed-items.json` | 删除 |
| `scripts/sync-8views.sh` | 删除（把仓库资产同步进 bundle 的唯一通道，留着必被再次用上） |

连带要清空的代码：`TryOn2D.swift` 里所有 `Bundle.main.resourceURL` + `Views/` 取图逻辑、`BundleStats` 统计、缺失方位兜底；`ItemRepository` 的 seed 载入；`WardrobeView`/`SettingsView`/`Garment.swift` 里对 `seed:` 前缀与 bundle 文件名的引用。

## 3. 存储（全部在沙盒）

```
Application Support/Library/
  avatars/<uuid>/            # 人像：{front,fr45,…,fl45}.jpg + item.json
  items/<uuid>/              # 单品：同上
Caches/tryon/<本地签名>/      # 临时成品缓存：可被系统清、设置页可一键清
Application Support/FitRoom/
  Results/<成品 id>/          # 持久成品：服务返回的 8 张，重启仍在
  fitroom-local-state.json   # 草稿、搭配、settings 与 results 元数据
```

- `item.json`：素材元数据，全部来自用户相册录入。
- 素材是**用户的**：改名字、删素材都不影响服务；删了就再也取不到（无内置兜底）。
- 临时缓存按「人像 + 五件单品」本地签名，App 不出现服务端编号；清缓存不影响已保存成品。

## 4. 录入（相册 → 方位槽）

| 步骤 | 行为 |
|---|---|
| 入口 | 衣橱左上角 `＋` → 锚定左上角的 popover → 「录入人像 / 录入衣服」 |
| 选图 | 每个方位槽一个 `＋`，点开 `PhotosPicker`（`PHPickerViewController` 兼容 iOS 16 以下），**一次只填一格**，放入即预览 |
| 槽位 | 人像/衣服各 8 个方位空槽，槽内保留该方位的**示意图**（示意线稿，随手绘/矢量绘制，不是真实照片——避免又变成内置素材） |
| 完成 | 校验必需槽（人像 front 必填；衣服 front 必填，其余可空）→ 写沙盒 → 入衣橱 |

示意图是「画法示意」不是照片，用它保证"知道要放什么角度"，又不违反"零内置素材"。

## 5. 试穿（上传 → 服务 → 下载）

```
选人像 + 各槽单品
  → POST /v1/tryon/jobs   multipart: model_image(人像front) + garment_image*(各单品front)
                          + model_id? / garment_ids?  （录入选了 mockCode 才带）
  → 202 {id}  → 轮询 GET /v1/tryon/jobs/{id}
  → succeeded → 下载 8 张 → Caches/tryon/<本地签名>/
  → 复制进 Application Support/FitRoom/Results/<成品 id>/ + 快照登记
  → 自动切到「成品」Tab 直接显示；重启后首屏仍是这套成品
  → 点「强制更新」用保存的人像 + 单品重新请求，覆写 8 张图
```

页面状态机与 loading 设计沿用 `openspec/changes/tryon-mock-api/design.md` 6.5 节（主图模糊 + 确定型进度环 + 取消 + 90 s 超时 + jobId 续传 + 长按对比人像原图）。

## 6. App 不出现编号：只发真实图片

App 是真实客户端，**任何界面、任何请求字段里都没有编号**。请求只有图片（`model_image` / `garment_image*` / `category` / `views`），与将来接真实服务时完全一致。

编号只属于测试方（服务端、`curl`、自动化脚本、Web 面板），用来指定「这次回放哪一套」：

| 谁 | 编号怎么用 |
|---|---|
| App | 完全不知道编号存在 |
| 服务端 | 无编号 → 回放兜底套（默认 `F0001`）并标 `no_code_default`，客户端链路照样可测 |
| 测试脚本 / Web | 显式传 `model_id` / `garment_ids`，或把某次请求绑到某套，精确验证某一套内容 |

因此 App 侧零成本：不带编号也能跑通全流程，只是成品内容由服务端兜底决定；要核对某套具体效果，用测试工具指定。

## 7. 影响面与迁移

| 区域 | 影响 |
|---|---|
| `TryOn2D.swift` | 取图根从 `Bundle` 改为 `Caches/tryon`；删除 `BundleStats`/目录扫描/缺方位兜底 |
| `ItemRepository` | 去掉 seed 载入，改为只扫 `Documents/wardrobe` |
| `ImportWizardView` | 选图改为 `PhotosPicker`；不再读 bundle 文件名 |
| `WardrobeView` | 空态（零条目）引导「＋ 录入人像 / 录入衣服」 |
| `SettingsView` | 删「示例素材占用/清理」类条目，改为「清除临时缓存（不影响已保存成品）」与已保存成品套数 |
| 3D 页（`Avatar/*.usdz`） | 本轮直接下线入口；3D 重建后续若恢复，也走"用户上传的多视角图 → 服务返回 usdz" |
| Xcode 工程 | 删资源引用，`project.yml` 同步 |

老数据：沙盒里已有 `Documents/wardrobe` 的内容保持不动（用户自己录的，不删）。

## 8. 验收（真机，不靠手点猜）

1. 全新安装 → 首启衣橱为空，只有 `＋` 与引导文案；`Assets`/bundle 内 `Views`、`Garments`、`Outfits`、`seed-items.json`、`*.usdz` 全部不存在（构建后 `find FitRoom.app -name '*.jpg' | wc -l` 应为 0）。
2. 相册录一套衣服（front+back）→ 衣橱出现该条目 → 改名 → 重启仍在。
3. 录一个人像 → 选该人像 + 该衣服 → 试穿 → 出现生成态 → 8 张返回并显示。
4. 断开服务再试穿 → 失败态 + 可重试 + 明确提示"服务不可达"。
5. 清除临时缓存后再打开 → 「成品」Tab 仍直接显示已保存成品；点「强制更新」重新请求覆盖。
6. 删除该衣服 → 衣橱空 → 试穿页无可选单品，回到引导态。
