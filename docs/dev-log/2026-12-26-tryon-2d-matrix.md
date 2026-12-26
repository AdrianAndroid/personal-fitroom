# 2026-12-26 2D 试穿矩阵（36 套）

## 目标

用户要的不是「看 6 张成片」，而是「选衣服、马上看到这套穿自己身上」的 2D 试穿。2D 没有实时渲染，所以路线定为：**预生成全部组合，端内按 key 查表切图**。

## 生成参数

- 人物参考：`test-assets/tryon/cg-avatar-front.png`（白底正面全身，1024×1536）
- 单品参考：各单品 `thumb`（288×384）
- 引擎：豆包图片编辑（免费额度），6 批 × 6 张
- 提示词模板：

  > 参考图1是人物（CG数字人，白底正面全身站姿）。参考图2是<上衣>，参考图3是<下装>，参考图4是<鞋>。让参考图1的人物穿上：<上衣>、<下装>、<鞋>。保持人物的五官、发型、体型、站姿、白底背景完全不变。竖版2:3全身照，真实照片质感，不要文字、水印、多人。

- 输出：1254×1881（画幅跟随参考图的 2:3）
- 后处理：带 UA 下载 → `sips -s format jpeg -s formatOptions 85` → 6.8 MB

## 组合与命名

4 上衣 × 3 下装 × 3 鞋 = 36。文件名 `短码-短码-短码.jpg`：

| 槽位 | 短码 → 单品 id |
|---|---|
| 上衣 | `gt`→`top_gray_tshirt`、`gh`→`top_green_hoodie`、`dh`→`top_dark_henley`、`ve`→`top_vest` |
| 下装 | `jn`→`bottom_jeans`、`tt`→`bottom_tan_trousers`、`os`→`bottom_orange_shorts` |
| 鞋 | `af1`→`shoes_af1`、`am90`→`shoes_airmax90`、`dk`→`shoes_dunk_low` |

`combos.json` 里 `slots` 决定选择器顺序，`items` 决定查表；加组合只需追加一条 + 一张图。

## App 侧

- `Domain/TryOn2D.swift`：`TryOn2DCombo`（三单品 id + 文件名 + `key`）、`TryOn2DSlot`（top/bottom/shoes）、`TryOn2DLibrary`（解析清单、按品类给选项、图片缓存、缺图打印）。
- `Features/TryOn2D/TryOn2DView.swift`：预览大图（右上角保存/分享）+ 摘要 + 类别槽位横滑 + 单品横滑（选中描边）+ 脚注。状态只有 4 个 `@State`，不引入 ViewModel。
- `RootView`：2D 试穿设为首个 Tab（默认页），3D 试穿第 2，衣橱/搭配第 3/4，成片降到第 5。

## 验证

- 新增 `testEveryTryOn2DComboIsBundled`：36 套、选项 4/3/3、每张图可解码、单品 id 都存在。
- `xcodebuild test`：14 个用例全通过（含原有 13 个）。
- 真机 iPhone 11 安装启动，落在 2D 试穿页。

## 坑

- CDN 下载必须 `-A "Mozilla/5.0"`，否则拿到 2 字节 JSON。
- 新增 `Resources/TryOn2D/` 与两个 Swift 文件后必须重跑 `./scripts/generate-project.sh`，否则资源不进 bundle、符号找不到。
- 换装输出画幅跟随服装参考图，参考图不是 2:3 竖版就会出横图。
- 背心这类叠穿会被模型自动补一件内衬短袖，属可接受简化。

## 成本

本轮 36 张全部落在豆包免费额度内，**¥0**。美图余额仍为 0（10 Credits/张 ≈ ¥1.4），本轮未使用。

## 边界

- 外套（2 件）、包（3 个）、眼镜（3 副）未纳入 2D 矩阵；全纳入会到 576 套，生成量与包体都不划算。界面脚注已明示。
- 单品换色/换版型需重出该组合 —— 预生成路线的固有代价，这也是「先不支持改颜色」让 2D 现在就能成立的原因。
