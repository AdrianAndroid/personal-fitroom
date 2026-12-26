# Tasks

## 1. 归档

- [x] 1.1 建 `archive/3d-studio/README.md`，写清文件清单与恢复步骤。
- [x] 1.2 `git mv` 把 3D 页面、人偶编辑、ARKit 场景、程序化人偶、写真模型加载移到 `archive/3d-studio/`。
- [x] 1.3 `StudioViewModel.swift` 挪到 `Features/Shared/`（衣橱 / 搭配 / 持久化仍在用）。

## 2. UI 收口

- [x] 2.1 `RootView` 去掉「3D 试穿」Tab，Tab 顺序改为 2D 试穿 / 衣橱 / 搭配 / 成片。
- [x] 2.2 衣橱：去掉 `openStudio` 与「穿上并跳 3D」，点单品只选中。
- [x] 2.3 搭配：去掉 `openStudio`，卡片点击只应用搭配；空态文案改成实话。

## 3. 构建与测试

- [x] 3.1 `project.yml` 的写真模型检查改为只警告（3D 归档后不再是构建前置）。
- [x] 3.2 删掉两条依赖 3D 的 UI 测试，补一条 2D 方位切换的 UI 测试。
- [x] 3.3 重新生成工程 + 真机构建。

## 4. 验证与交付

- [x] 4.1 真机单测全绿。
- [x] 4.2 真机安装、启动，客户端留在手机上。
- [x] 4.3 dev-log 记录处置边界、构建影响、恢复步骤；提交并 push。
