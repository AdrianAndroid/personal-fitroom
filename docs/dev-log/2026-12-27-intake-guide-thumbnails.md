# 2026-12-27 录入空槽给方位示例图

## 一句话

录入页的 8 个空槽不再是空白 ＋ 号：每个槽里放该方位的真实人像示例当底图，用户照着站、照着拍；长按可看大图。

## 为什么这么做

之前空槽只有一个 ＋，用户不知道「拍全身还是半身」「45° 转多少」「背景要不要干净」，录进来的图方位对不上、比例不一致，入库后既不好看也不好用。

包内本来就有 `Resources/TryOn2D/Views/gt-jn-af1/` 这套同姿势八方位（灰短袖 + 牛仔裤 + 白 AF1），是最中性的示范素材，直接复用：**零新增包体、零新增生成成本**。

## 改了什么

| 文件 | 改动 |
| --- | --- |
| `Domain/TryOn2D.swift` | 新增 `guideFolderName = "gt-jn-af1"` 与 `guideImage(_:maxPixel:)`：按方位取图 + CGImageSource 缩到长边 600 + 内存缓存；缺图返回 nil |
| `Features/Intake/ImportWizardView.swift` | 槽位拆成 `emptyCell` / `filledCell`；顶部提示改三步小抄 |
| `FitRoomTests` | 新增 `GuideThumbnailTests` 3 条 |
| `FitRoomUITests` | 录入页断言空槽 label 含「示例已就位」 |

### 空槽视觉

```text
┌──────────────────┐
│  示例底图（灰度） │  人像 0.35 / 衣服 0.22
│        ⊕         │  32pt 描边圆 + 细加号
│                  │
│ [正面 · 必填]     │  白底胶囊，只有正面标必填
│ 照这个站位，拍到全身│  9.5pt 灰字
└──────────────────┘
```

- 人像槽引导语「照这个站位，拍到全身」，衣服槽「穿在身上，同姿势拍这面」——用户已定「人像和衣服都这么做」，两者共用同一套示例，只差浓度与文案。
- 已填槽转全彩预览，不叠示例底图；右上角 ×、右下角「点开可换」。
- 长按空槽 → `contextMenu`「查看这个方位的示例」→ 全屏 1400px 大图 + 一行引导语，方便对着摆姿势。没有再加独立按钮抢主流程。

### 顶部三步小抄

原来只有一句「同一个人的整人图……」，现在拆成三条胶囊：`① 纯色墙前，全身入画`、`② 8 个方位同一姿势`、`③ 只填正面也能先用，其余可后补`。

## 测试

```bash
xcodebuild test -project FitRoom.xcodeproj -scheme FitRoom \
  -destination 'id=00008030-001358121E04802E' \
  -derivedDataPath /tmp/fitroom-dd-dev -allowProvisioningUpdates
```

- 单测 49 条全绿（新增 3 条：8 方位示例都能取到且长边 ≤600、`maxPixel` 生效、目录不存在时返回 nil 不崩）。
- UI 测试 4 条全绿（`testWardrobeOpensImportWizard` 增加「空槽带示例」断言）。
- 已装机到 iPhone 11 并启动，留窗口给实机验收。

## 踩坑

- `TryOn2DLibrary` 整类是 `@MainActor` 隔离，单测类必须标 `@MainActor`，否则 `guideImage` 报「main actor-isolated in nonisolated context」。
- 示例图不能用 `UIImage(contentsOfFile:)` 直接吃原图（整人图约 1–2MB/张，8 张常驻解码内存吃不下），统一走 `CGImageSourceCreateThumbnailAtIndex` 缩到 600；大图预览时才按 1400 再取一份，两份各自缓存。

## 遗留

- 示例是「穿衣服的人」，录上装时理论上可能让人误以为「必须是这件灰短袖」；用户已确认就用这套，暂不做灰阶剪影。
- 没做拍照取景引导（网格线 / 人形轮廓叠加），仍是相册选图。

## 评审修正（同日）

用户两条反馈：**「录入人像不应该是全身照片吗？截一半不合理」**、**「录入衣服需要这么多角度吗？」**

| 问题 | 原因 | 改法 |
| --- | --- | --- |
| 人像被截一半 | 槽固定 `height: 168`、示例 `scaledToFill`，横宽竖图上下被裁 | 槽改 3:4 竖格（`aspectRatio(3/4, contentMode: .fit)`），示例与人像图一律 `scaledToFit` 完整显示 |
| 衣服要 8 个方位不合理 | 单品平铺图没有「人的朝向」，45° 无意义 | 衣服只留正面图（必填）+ 背面图（可选）两槽；文案「正面图 / 背面图」；批量选图上限 2 张；补位只落在本模式方位 |
| 衣服示例不该是人像 | 人像方位示例对平铺图没意义 | 衣服示例改用 `gray-tshirt-atlas.jpg` 左半/右半（平铺正、背面），原色 + 0.3 |

顺手修：单品图集打包后拍平在 app 根目录（不是 `Garments/`），取图先试根目录再退子目录。

测试：50 单测 + 5 UI 测试全绿（新增人像 8 槽 UI 用例、衣服只有正背面单测/UI 断言）。
