# Personal Fitroom

个人数字分身与 3D 试衣 App，优先支持 iOS，后续复用服务端、API 契约和 3D 资产规范扩展跨端。

## 当前状态

已实现一个**纯本地 iOS 3D 换装 MVP**，代码位于 `apps/ios`。使用 SwiftUI + RealityKit，无账号、无服务端、无网络请求。

当前可体验：

- 手动调整身高、体重、腰身和肩宽；
- 程序化参数人偶与上衣、下装、鞋占位模型；
- 三槽位替换、移除和颜色切换；
- 旋转、缩放和重置视角；
- 本地自动保存草稿、多套搭配及重启恢复；
- 衣橱分类、搭配重命名/删除、3D 截图系统分享。

当前衣服均为内置几何占位资产；**尚未实现照片生成人偶/衣服、照片衣橱、2D AI 试穿、账号或云同步**。完整产品方案仍保留在 `bootstrap-ios-mvp` 变更中，本地切片见 `local-3d-mvp`。

运行方式：

```bash
cd apps/ios
xcodegen generate
open FitRoom.xcodeproj
```

详见 [iOS 运行说明](apps/ios/README.md)。

## 完整产品范围

- SwiftUI + RealityKit 参数化 3D 人偶；
- 上衣、下装、鞋三个槽位与预置 3D 服装；
- 换装、换色、旋转缩放、多套搭配、截图与分享；
- 个人衣服照片衣橱；
- 由服务端编排的异步 2D AI 照片试穿；
- Apple 登录、隐私授权、数据导出和账号删除。

明确不在首版实现：任意衣服照片自动生成可物理模拟的 3D 服装、全身扫描、实时布料和多姿势动画。

## 设计文档

完整需求和技术方案使用 [OpenSpec](https://github.com/Fission-AI/OpenSpec) 管理：

- [本地 3D MVP 提案](openspec/changes/local-3d-mvp/proposal.md)
- [本地 3D MVP 任务](openspec/changes/local-3d-mvp/tasks.md)
- [完整产品提案](openspec/changes/bootstrap-ios-mvp/proposal.md)
- [真人照片生成 3D 数字形象调研](docs/research/photo-to-3d-avatar-2026-12-23.md)
- [技术设计](openspec/changes/bootstrap-ios-mvp/design.md)
- [实施任务](openspec/changes/bootstrap-ios-mvp/tasks.md)
- [能力规格](openspec/changes/bootstrap-ios-mvp/specs/)

校验当前变更：

```bash
openspec validate bootstrap-ios-mvp --strict
```

实施时可在 Claude Code 中运行 `/opsx:apply`。
