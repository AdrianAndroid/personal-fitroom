# FitRoom iOS

本地 3D 换装 MVP。SwiftUI + RealityKit + Codable JSON，无账号、无网络请求、无第三方依赖。

## 运行

```bash
# 在仓库根目录先拉取大体积资产：写真模型 142 MiB，托管在 GitHub Release
./scripts/fetch-assets.sh

# 生成 Xcode 工程（自带 XcodeGen，首次会自动下载到 tools/）
./scripts/generate-project.sh

open apps/ios/FitRoom.xcodeproj
```

构建前会自动校验资产，缺失时构建中断并提示拉取命令；默认**不联网**，所以断网也能正常构建已就绪的工程。设 `FETCH_ASSETS_ON_BUILD=1` 才会在构建中下载。断网且本地没文件时，用 `./scripts/fetch-assets.sh --offline-dir <目录>` 从 U 盘或别的机器导入。资产清单与通道说明见根目录 [README](../../README.md#大体积资产约-400-mb)。

选择 iPhone 模拟器或已配置签名的真机运行。命令行构建示例：

```bash
xcodebuild project FitRoom.xcodeproj \
  -scheme FitRoom \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## 已实现

- 手动身高、体重、腰身和肩宽参数；
- 程序化人偶与上衣、下装、鞋占位模型；
- 三槽位替换、移除、颜色切换；
- 拖动旋转、捏合缩放、重置视角；
- 当前草稿自动保存和多套本地搭配；
- 3D 截图系统分享；
- 衣橱分类和搭配重命名/删除。

所有“衣服”均为几何占位资产，不是照片生成或正式制作的服装。照片生成人偶/衣服、2D 试穿、账号、云同步和服务端不在本阶段范围。

本地数据位于 App 的 Application Support/FitRoom/fitroom-local-state.json。卸载 App 会删除这些数据。
