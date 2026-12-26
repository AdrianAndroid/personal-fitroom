# 2D 试穿：36 套 × 8 方位图批量生成

## 目标
给每套 2D 搭配补齐 8 个观察方位，用于 App 内「切换角度」。

## 结论
- 36 套 × 8 方位 = **288 张**，全部落盘 `assets/tryon2d-views/<套名>/`，每套 8 张，1254×1881，jpg q88，共 47MB。
- 全部走**豆包内置图片编辑（Seedream 5.5）**，未消耗美图 / 硅基流动 / Ark 付费额度。全程 148 次生成未被限流。

## 做法（关键：减半 + 保证左右成对）
1. 每套复用 `Resources/TryOn2D/<set>.jpg` 作正面参考，一次生成 4 张：`fl45` 左前45、`left` 正左侧、`back` 正背、`bl45` 后左45。
2. 对侧三张用**水平镜像**补齐：`fr45 = mirror(fl45)`、`right = mirror(left)`、`br45 = mirror(bl45)`（`sips -f horizontal`）。
3. `front` 直接用原图。→ 每套 4 次生成 + 3 次镜像 = 8 方位。

## 踩到的坑
- **「把相机移到人物左侧/右侧」模型分不清**：第一版 正左/正右 全部生成成同一个朝向。改成描述**人物本体朝向**（「左肩靠近镜头、脸朝画面右侧」/「只见左侧身体、脸朝画面右侧」/「正背面，看不到脸」）后稳定正确。
- 镜像补齐彻底规避了左右同向问题，还省一半调用。
- 图片 CDN 必须先 `-L` 跟随 302，再带 `-A "Mozilla/5.0"`，否则拿到 2 字节 JSON；下载回来是 PNG，需 `sips -s format jpeg -s formatOptions 88` 转码（1254×1881 每张约 150KB）。
- `image_edit` 单次 request_list 上限 10 条，按 2 套（8 张）/ 批跑。

## 产物
- `assets/tryon2d-views/<套名>/{front,fl45,fr45,left,right,back,bl45,br45}.jpg`
- `assets/tryon2d-views/manifest.json`（36 套 × 8 视角清单 + 镜像标记）
- `assets/tryon2d-views/_总览-{1..4}.jpg`（每张 9 套 × 8 方位对照片）
- 目录整体 47MB，已 gitignore（按仓库规则大资产不进 git）。

## 未做
- 尚未接进 App（视角切换 UI 未实现）。
- 顶/底视角对人像无意义，未生成。
