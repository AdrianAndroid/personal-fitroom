# 设计：App 零内置素材

## 1. 一句话

App 里不再有任何测试图片；素材只从相册进来，成品只从服务回来，两者都只落在沙盒，不进 bundle、不进库。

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
Documents/wardrobe/
  avatars/<uuid>/            # 人像：{front,fr45,…,fl45}.jpg + meta.json
  garments/<uuid>/           # 单品：同上
Caches/tryon/<served_code>/  # 成品：服务返回的 8 张（可被系统清）
```

- `meta.json`：`{id, kind, slot, name, mockCode?, createdAt, angles:[…]}`
- 素材是**用户的**：改名字、删素材都不影响服务；删了就再也取不到（无内置兜底）。
- 成品目录只按 `served_code` 建，同一套重复请求直接命中缓存。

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
  → succeeded → 下载 8 张 → Caches/tryon/<served_code>/
  → 显示：主图先 front 淡入 0.25s，右窄栏 8 格逐张填
```

页面状态机与 loading 设计沿用 `openspec/changes/tryon-mock-api/design.md` 6.5 节（主图模糊 + 确定型进度环 + 取消 + 90 s 超时 + jobId 续传 + 长按对比人像原图）。

## 6. 待拍板：自己录入的素材怎么对上服务编号

mock 服务只认编号（`P0001` / `I0001`–`I0020`），不认识用户相册里的照片。三个选择：

| 方案 | 做法 | 优点 | 缺点 |
|---|---|---|---|
| **A（推荐）** | 录入时可选填 `mockCode`，录「绿卫衣」就选 `I0002` | 明确、零猜测、服务契约不动；同一素材可反复测 | 录入多一步选择 |
| B | App 自造编号 `U0001`，服务端把未知编号按"最近上传"回放 | 录入不打扰 | 服务端开始猜，测试结论会失真，与已定 422 原则冲突 |
| C | App 不填，服务 Web 上人工把本次请求绑到某套 | 服务端零改动 | 每次测试要人参与，断流 |

A 的落地细节：`mockCode` 只在调试/测试场景可见（录入页底部「测试编号（可选）」），默认折叠；填了就在请求里带 `model_id` / `garment_ids`，没填就只发图片。

## 7. 影响面与迁移

| 区域 | 影响 |
|---|---|
| `TryOn2D.swift` | 取图根从 `Bundle` 改为 `Caches/tryon`；删除 `BundleStats`/目录扫描/缺方位兜底 |
| `ItemRepository` | 去掉 seed 载入，改为只扫 `Documents/wardrobe` |
| `ImportWizardView` | 选图改为 `PhotosPicker`；不再读 bundle 文件名 |
| `WardrobeView` | 空态（零条目）引导「＋ 录入人像 / 录入衣服」 |
| `SettingsView` | 删「示例素材占用/清理」类条目，改为「清除成品缓存」 |
| 3D 页（`Avatar/*.usdz`） | 本轮直接下线入口；3D 重建后续若恢复，也走"用户上传的多视角图 → 服务返回 usdz" |
| Xcode 工程 | 删资源引用，`project.yml` 同步 |

老数据：沙盒里已有 `Documents/wardrobe` 的内容保持不动（用户自己录的，不删）。

## 8. 验收（真机，不靠手点猜）

1. 全新安装 → 首启衣橱为空，只有 `＋` 与引导文案；`Assets`/bundle 内 `Views`、`Garments`、`Outfits`、`seed-items.json`、`*.usdz` 全部不存在（构建后 `find FitRoom.app -name '*.jpg' | wc -l` 应为 0）。
2. 相册录一套衣服（front+back）→ 衣橱出现该条目 → 改名 → 重启仍在。
3. 录一个人像 → 选该人像 + 该衣服 → 试穿 → 出现生成态 → 8 张返回并显示。
4. 断开服务再试穿 → 失败态 + 可重试 + 明确提示"服务不可达"。
5. 清除成品缓存后再打开 → 不再有旧成品，重新请求可再取。
6. 删除该衣服 → 衣橱空 → 试穿页无可选单品，回到引导态。
