# Tasks

## 1. 参考图与成片生成

- [x] 1.1 新增 `scripts/compose-outfit-reference.swift`，把任意几件单品拼成 1024×1536 竖版参考图。
- [x] 1.2 美图 `image-outfit-swap` 生成成片 1 张（10 Credits，免费额度至此耗尽）。
- [x] 1.3 豆包图片编辑生成成片 5 张（免费额度）。
- [x] 1.4 全部转 jpg 落到 `Resources/Outfits/`，合计 2.1 MB。

## 2. App 功能

- [x] 2.1 新增 `Domain/OutfitLook.swift`：清单模型 + 从 bundle 读取 + 图片按 URL 缓存。
- [x] 2.2 新增 `Features/Looks/LooksView.swift`：两列网格、点开详情、保存到相册、系统分享。
- [x] 2.3 新增「成片」Tab 并放在第一位，作为启动默认页；3D 试穿改名并退到第二位。

## 3. 验证与交付

- [x] 3.1 单元测试覆盖「成片清单非空、每张图都能解码、引用的单品 id 都存在」。
- [x] 3.2 `xcodebuild test` 13 个用例全通过。
- [x] 3.3 真机构建、安装、启动，客户端留在手机上供验收；启动即落在成片页。
