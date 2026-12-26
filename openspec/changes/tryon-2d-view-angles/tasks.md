# Tasks

## 1. 数据层

- [x] 1.1 `Domain/TryOn2D.swift`：新增 `TryOn2DViewAngle`（8 个 case，顺时针顺序、`fileName`、`title`、`next`/`previous`、罗盘落点）。
- [x] 1.2 `TryOn2DLibrary.image(for:angle:)`：按 `<组合>/<方位>` 取图，缺图回落正面，缓存含空标记。

## 2. 资源

- [x] 2.1 `scripts/sync-8views.sh`：把 `assets/tryon2d-views/<套>/*.jpg` 同步进 `apps/ios/FitRoom/Resources/TryOn2D/Views/<套>/`，可重复执行、不覆盖已存在文件。
- [x] 2.2 `apps/ios/project.yml` 用 folder reference 打包 `Views`，`.gitignore` 忽略其内容但保留目录。
- [x] 2.3 执行同步，确认 36 个目录 / 288 张图进 bundle。

## 3. 2D 试穿页

- [x] 3.1 底部三按钮（图下独立一条，不压图）：左切换 / 中间显示当前方位 / 右切换，端点循环。
- [x] 3.2 中间按钮点击回正；长按 0.35s 弹 3×3 罗盘（带该方位小图、当前项描边）。
- [x] 3.3 罗盘点格选中、点暗区收起；与右栏换衣浮层互斥。
- [x] 3.4 画布横滑切方位（阈值 34pt，拖动跟手 0.28 倍，松手回弹）。
- [x] 3.5 保存 / 分享改为当前方位那张图。

## 4. 验证与交付

- [x] 4.1 单元测试：8 方位文件齐全（资源缺失时跳过）+ 方位循环顺序正确。
- [x] 4.2 模拟器构建 + 截图核对：默认态、切到正背、罗盘展开、换衣浮层互斥。
- [x] 4.3 真机构建、安装、启动，客户端留在手机上供验收。
- [x] 4.4 dev-log 记录方案、坑、产物；提交并 push。
