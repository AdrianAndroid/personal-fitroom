# FitRoom iOS

本地 3D 换装 MVP。SwiftUI + RealityKit + Codable JSON，无账号、无网络请求、无第三方依赖。

## 运行

```bash
cd apps/ios
xcodegen generate
open FitRoom.xcodeproj
```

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
