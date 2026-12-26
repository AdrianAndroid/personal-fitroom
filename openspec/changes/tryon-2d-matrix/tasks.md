# Tasks

## 1. 生成 36 套组合图

- [x] 1.1 上传人物 + 10 件单品缩略图到 CDN，拿到参考图短链。
- [x] 1.2 分批调用豆包图片编辑（每批 6 套），提示词固定为「保持人偶身份与白底，只换服装」。
- [x] 1.3 覆盖全部 4 上衣 × 3 下装 × 3 鞋 = 36 套，画幅 1254×1881。
- [x] 1.4 带 UA 下载 → `sips` 转 jpg（质量 85）→ 落 `Resources/TryOn2D/`，合计 6.8 MB。
- [x] 1.5 生成 `combos.json`：三槽位选项顺序 + 36 条单品 id → 文件名映射。

## 2. App 功能

- [x] 2.1 新增 `Domain/TryOn2D.swift`：`TryOn2DCombo`、`TryOn2DSlot`、`TryOn2DLibrary`（查表 + 图片缓存 + 缺图打印）。
- [x] 2.2 新增 `Features/TryOn2D/TryOn2DView.swift`：大图预览、保存/分享、类别槽位横滑、单品横滑、缺图占位。
- [x] 2.3 `RootView` 把 2D 试穿设为第 1 个 Tab（启动默认页），3D 试穿第 2，成片降到第 5。

## 3. 验证与交付

- [x] 3.1 单元测试 `testEveryTryOn2DComboIsBundled`：36 套齐全、选项数 4/3/3、每张图可解码、单品 id 都存在。
- [x] 3.2 `xcodebuild test` 14 个用例全通过。
- [x] 3.3 真机构建、安装、启动，客户端留在手机上供验收，启动即落在 2D 试穿页。
- [x] 3.4 dev-log 记录生成参数、文件命名、成本与坑。
