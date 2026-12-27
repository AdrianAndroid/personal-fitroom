# 设计：方位示例占位

## 图源与加载

- 人像：bundle 内 `Views/gt-jn-af1/<angle.fileName>.jpg`（`front/fr45/right/br45/back/bl45/left/fl45`）。
- 衣服：bundle 内 `gray-tshirt-atlas.jpg`（打包后拍平在根目录）左半＝正面图、右半＝背面图，用 `CGImage.cropping` 裁半。
- 通过 `TryOn2DLibrary` 已有的 bundle 解析取 URL（与试穿页同一条路径），不硬编码资源名以外的位置。
- `GuideThumbnail.image(for: .front)`：`NSCache<NSString, UIImage>`，键为 `angle.fileName`，未命中时读文件 + 降采样到长边 600 后入缓存。

## 槽位渲染

```text
空槽                                   已填槽
┌───────────────────┐                 ┌───────────────────┐
│  示例底图（灰度）  │                 │   用户图（全彩）  │ ×
│   opacity .35/.22  │                 │                   │
│        ⊕           │                 │                   │
│ [正面 · 必填]      │                 │ 正面          换 › │
│ 照这个站位，拍到全身│                 └───────────────────┘
└───────────────────┘
```

- 底图：`Image(uiImage:)` + `.resizable().scaledToFill()`，`.saturation(0)`、`.opacity(mode == .avatar ? 0.35 : 0.22)`，圆角同卡片。
- 中央 ⊕：32pt 描边圆（1pt, secondary 40%）+ `plus` 12pt ultraLight。
- 方位胶囊：左下角，正面文案 `正面 · 必填`。
- 引导语：人像「照这个站位，拍到全身」 / 衣服「穿在身上，同姿势拍这面」，11pt、secondary。
- 已填槽不画底图（避免与用户图混叠），底部一行 `方位名 ... 换 ›`。

## 交互

| 动作 | 行为 |
| --- | --- |
| 点空槽 | 打开相册单选（不变） |
| 长按空槽 | `contextMenu` → 「查看这个方位的示例」，推全屏 `GuidePreviewSheet`（大图 + 说明一行） |
| 点已填槽 | 现有预览 sheet：换一张 / 删掉（不变） |
| 一次选多张 | `AngleAssigner` 按序补位，不覆盖已填（不变） |

## 顶部三步小抄

```text
① 纯色墙前，全身入画   ② 8 个方位同一姿势   ③ 只填正面也能先用，其余可后补
```

以两行 11.5pt 标签呈现，替换现在那句单行提示。

## 兼容与风险

- 不动 `ImportDraft` / `slots` / 入库 key，测试与现有数据零影响。
- 底图与用户图同为 `scaledToFill`，尺寸相同，放入瞬间不跳版。
- 若 `gt-jn-af1` 某方位图缺失：降级为纯色空槽 + ＋（不 crash、不出现空白格）。
