# Design

## 为什么先做 2D

3D 试穿的上限卡在版型：模板筒体 + 平面投影贴图，袖口边缘一定拉伸。先把 AI 换装的 2D 成片做出来，用户能立刻看到「这套衣服穿在我的人偶上长什么样」，产品的可用性不再被 3D 版型卡住。

分工：

| | 3D 试穿台 | 2D 成片 |
|---|---|---|
| 作用 | 点选即换、360° 看版型 | 看真实穿着效果、保存分享 |
| 生成时机 | 运行时实时 | 离线预生成，随包发布 |
| 成本 | 0 | 每张 ¥0 ~ ¥1.4 |
| 局限 | 版型是模板 | 单角度静态图 |

## 生成流程

1. `scripts/compose-outfit-reference.swift --optimized` 把单品正面图拼成 1024×1536 竖版参考图。
   - 输入取 `Resources/Garments/<id>-atlas.jpg` 的左半（正面）。
   - 输出必须 2:3 竖版：换装接口的输出宽高比会跟随参考图，横版会把人物两侧灌满留白（上一轮已踩过）。
2. 人物图用 `test-assets/tryon/cg-avatar-front.png`（写真数字人，白底 2:3）。
3. 调换装引擎出图。
4. 转 jpg（`sips -s format jpeg -s formatOptions 88`），落到 `Resources/Outfits/look-XX-name.jpg`，并在 `outfits.json` 追加一条。

## 为什么两款引擎都留着

- 美图：版型与构图同时保住，是质量基准，但 10 Credits/张，免费额度 50 Credits 只够 5 张。
- 豆包图片编辑：免费额度内，身份保持和单品识别都够用，适合批量试搭配。

两者产物字段一致，清单里用 `engine` / `cost` 区分，详情页直接展示，方便后续判断「值不值得为这套搭配付费」。

## App 侧

- `OutfitLookLibrary.all()` 读 `outfits.json`，解析失败或清单缺失返回空数组，界面走空态，不崩。
- 图片统一按 URL 读取（`Bundle.main.url(forResource:)` + `UIImage(contentsOfFile:)`），原因同服装纹理：`UIImage(named:)` 对散装 jpg 不可靠。
- 成片是纯展示，不改动任何本地数据；「保存到相册」用 `UIImageWriteToSavedPhotosAlbum`，权限声明 `NSPhotoLibraryAddUsageDescription` 已有。

## 取舍

- 不在 App 内实时调换装 API：运行时零成本、零等待、离线可用，代价是搭配是预置的。
- 成片不与本地「我的搭配」联动：后者是 3D 选择快照，两者数据结构不同，联动留到后续做「按我的搭配生成成片」时再设计。
