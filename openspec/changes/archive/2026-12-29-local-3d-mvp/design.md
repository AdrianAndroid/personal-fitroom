# Design

## Context

本阶段目标是尽快在 iPhone 或模拟器上看到并操作 3D 换装。仓库没有现成模型、客户端或服务端，因此不能让账号、AI 供应商和正式美术资产阻塞原型。

## Goals / Non-Goals

**Goals:**

- 打开 App 即显示默认人偶和一套占位服装。
- 跑通“调整人偶 → 换衣/换色 → 保存 → 重开恢复”的闭环。
- 所有用户数据仅保存在本机，无网络请求。
- 领域模型与 RealityKit 实体分离，便于后续替换正式资产。

**Non-Goals:**

- 不做照片生成人偶或衣服、照片衣橱、2D 试穿。
- 不做登录、云端同步、隐私同意、导出和账号删除。
- 不做骨骼动画、实时布料、尺码推荐或正式服装还原。

## Decisions

### D1. 单 App Target + 文件夹分层

首版使用一个 App Target，避免过早维护多个 Swift Package。`Domain` 保存可测试的模型与目录，`Persistence` 负责 JSON，`Rendering` 负责 RealityKit，`Features` 保存 SwiftUI 页面。

### D2. 程序化占位资产

人体、上衣、下装和鞋均由 RealityKit 基础网格组合，统一米制、脚底原点、`+Y` 向上、正面 `+Z`。每次人偶参数或服装选择变化时重建可见 figure；相机不随重建改变。该实现只验证交互和近似比例，不声称达到正式资产的穿模与材质标准。

### D3. 本地 JSON 单一快照

一个 JSON 文件保存 schema 版本、当前草稿、相机、当前搭配 ID 和搭配数组。写入采用临时文件 + 原子替换。服装变化后 500ms debounce 保存，App 进入后台时立即 flush。未知 schema 或损坏数据不会被静默解释为较新版本。

### D4. 相机与截图

使用非 AR `ARView` 和自定义 PerspectiveCamera。拖拽修改 yaw，捏合修改距离，限制俯仰和距离。截图使用 `ARView.snapshot`，再通过系统分享面板导出；不申请完整相册读取权限。

### D5. 后续替换边界

`GarmentAsset` 使用稳定 ID、类别、样式和颜色 ID。后续 USDZ/GLB 资产只需替换 Rendering 中的资产构建/加载实现，并补充兼容性 manifest，不需要重写衣橱、搭配和持久化模型。

## Risks

- 占位服装的视觉效果较简单，不能用于判断正式美术质量。
- 程序化体型与服装仅做同步比例调整，不构成真实穿模验收。
- 本地 JSON 不提供多设备冲突处理；卸载 App 会删除数据。
