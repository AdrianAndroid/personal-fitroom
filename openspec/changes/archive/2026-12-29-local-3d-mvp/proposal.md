# Proposal

## Why

完整 MVP 同时包含账号、服务端、照片衣橱和 2D 试穿，无法最快验证核心的 3D 换装交互。本变更先交付一个纯本地、可运行的 iOS 原型，让用户直接看到人偶、选择衣服、换色、调整视角并保存搭配。

## What Changes

- 新建最低 iOS 18 的 SwiftUI + RealityKit App，使用程序化占位人体与服装，不依赖外部模型或第三方服务。
- 支持手动身高、体重和有限体型参数，并明确这是近似参数化人偶。
- 提供上衣、下装、鞋三个槽位的内置服装，支持替换、移除和颜色切换。
- 提供旋转、缩放、重置视角、截图和系统分享。
- 使用本地 JSON 原子保存当前草稿和多套搭配，支持打开、重命名、删除及 App 重启恢复。
- 暂不实现账号、隐私授权、服务端、照片上传、照片生成 3D、2D AI 试穿和多设备同步。

## Capabilities

### New Capabilities

- `local-3d-studio`: 本地参数人偶、三槽位 3D 换装、相机、搭配持久化与分享。

### Modified Capabilities

无。

## Impact

- 新增 `apps/ios` XcodeGen 工程、Swift 源码、单元测试和运行说明。
- 不新增服务端、网络客户端、账号 entitlement 或第三方依赖。
- 原有 `bootstrap-ios-mvp` 保留为完整产品方案；本变更是其本地 3D 纵向切片，不代表完整 MVP 已完成。
