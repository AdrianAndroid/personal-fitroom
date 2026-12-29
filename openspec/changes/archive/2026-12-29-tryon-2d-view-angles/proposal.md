# Proposal

## Why

36 套搭配的 8 个观察方位（正 / 左前45 / 右前45 / 正左 / 正右 / 正背 / 后左45 / 后右45，共 288 张）已经全部生成落盘，但 App 只用到了正面那一张。用户想「在选择衣服的同时，能绕人一圈看搭配效果」，并且明确要求：

- 按钮放在**人像底部**，不要压住鞋（鞋是三类单品之一，压在脚下会看不清）；
- 不要用「固定在底部的缩略图条」，也不要常驻的方位选择器，界面要干净；
- 弹出物悬浮在界面上、点外部可收起。

## What Changes

- **方位模型**：新增 `TryOn2DViewAngle`（8 个 case，顺时针顺序），`TryOn2DLibrary` 支持按 `(组合, 方位)` 取图，缺图自动回落到正面图。
- **底部三按钮**（图下独立一条，不压图）：
  - `‹ 左切换`：逆时针 45°，到端循环；
  - 中间按钮：**显示当前方位名**，点击回正视图；
  - `右切换 ›`：顺时针 45°，到端循环。
- **长按中间按钮** → 弹出 3×3 方位罗盘（中心为正、四周为 8 个环绕方位，格子内带该方位的小图），一步跳到任意方位；点暗区收起。
- **图上横滑**：拖动超过阈值换一个方位，松手不做惯性；与按钮等价。
- **互斥**：罗盘与右栏换衣浮层同时只有一个存在。
- **资源链路**：`assets/tryon2d-views/` 通过 `scripts/sync-8views.sh` 同步进 `apps/ios/FitRoom/Resources/TryOn2D/Views/`（folder reference 打包，不逐文件登记）；图片仍然不入 git。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `local-3d-studio`：2D 试穿页新增方位切换（底部三按钮 / 长按罗盘 / 图上横滑），8 方位图按组合懒加载。

## Impact

- 改动：`Domain/TryOn2D.swift`、`Features/TryOn2D/TryOn2DView.swift`，新增 `Features/TryOn2D/AngleCompass.swift`。
- 新增：`scripts/sync-8views.sh`、`apps/ios/FitRoom/Resources/TryOn2D/Views/`（folder reference）、`apps/ios/project.yml` 一条 sources 项。
- 测试：新增「每套组合 8 个方位文件齐全」的单元测试（资源缺失时跳过）。

## 不做什么

- 不生成顶视 / 底视（对人像价值低）。
- 不改 3D 页的相机预设（另起变更）。
- 包与眼镜仍不进 2D 矩阵。
- 不做转动惯性与中间态插帧：8 张是独立成片，只能整格跳。
