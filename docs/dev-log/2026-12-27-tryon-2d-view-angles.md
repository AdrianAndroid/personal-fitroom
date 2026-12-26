# 2026-12-27 · 2D 试穿接入 8 方位图（底部三按钮 + 长按罗盘 + 横滑）

## 目标

288 张八方位图已经生成但 App 只用正面。这一轮把它接进 2D 试穿页，交互按用户定的「按钮放人像底部、不要压鞋」：

- 画布下独立一条：`‹ 左切换` / 中间（显示当前方位，点击回正）/ `右切换 ›`
- 长按中间按钮 → 3×3 方位罗盘（带该方位缩略图），一步跳任意方位
- 图上横滑也能切方位（吸附，不留中间态）
- 两个浮层（换衣、罗盘）互斥

## 做法

1. **方位模型** `Domain/TryOn2D.swift` 新增 `TryOn2DViewAngle`：8 个 case 按顺时针声明（正 → 右前45 → 正右 → 后右45 → 正背 → 后左45 → 正左 → 左前45），`fileName` 对齐 `manifest.json` 的 `views`；`next`/`previous` 取模循环（不做首尾禁用）；`compassCell` 给出 3×3 罗盘落点。
2. **取图** `TryOn2DLibrary.image(for:angle:)`：正面仍走 `TryOn2D/<组合>.jpg`，其余找 `Views/<套名>/<方位>.jpg`；缺图回落正面并把该组合标记为缺图，避免反复查 Bundle。
3. **罗盘** 新增 `Features/TryOn2D/AngleCompass.swift`：3×3 网格，每格填该方位整图（scaledToFill）+ 半透明胶囊标签，当前项 2pt accent 描边；中心格是正视图，第三行中间是「8 方位」说明格。
4. **页面** `TryOn2DView`：新增 `angle` / `showingCompass` / `dragOffset` 三个状态；画布下加 52pt 高的三按钮条；`DragGesture(minimumDistance: 12)` 跟手 0.28 倍，松手 |dx|>34 换一格否则回弹；罗盘用 overlay 浮在底部 78pt，点暗区收起；保存 / 分享改为当前方位那张图。
5. **资源** `scripts/sync-8views.sh` 把 `assets/tryon2d-views/<套>/*.jpg` 同步进 `apps/ios/FitRoom/Resources/TryOn2D/Views/<套>/`（可重复执行，已存在跳过，`cp -c` 秒级 clonefile）；`project.yml` 用 **folder reference**（`type: folder` + `buildPhase: resources`）整目录打包，换图不必重跑 xcodegen；`.gitignore` 忽略其内容、保留 `.gitkeep`。

## 踩到的坑

- **`combo.image` 带 `.jpg`**：清单里是 `"image": "dh-jn-af1.jpg"`，直接拿它当目录名会拼成 `dh-jn-af1.jpg/back.jpg`，真机测试一次报 252 个失败。加 `TryOn2DCombo.folderName` 去扩展名后全绿。
- **真机测试的目的地是 UDID 不是 CoreDevice id**：`xcrun devicectl list devices` 给的是 `C2D45033-…`，但 `xcodebuild -destination` 要 `00008030-001358121E04802E`（用 `xcodebuild -showdestinations` 查）。用前者的报错是 `Unable to find a device matching the provided destination specifier`。
- **长按不能挂在 Button 上**：Button + `simultaneousGesture(LongPressGesture)` 会同时触发点按。改成普通容器 + `onTapGesture` + `onLongPressGesture`，长按会吃掉点按。
- **按钮条不能压在图上**：鞋是三类单品之一，压在脚下就看不清了；所以按钮条在画布卡下方 8pt，宽度与画布对齐，右栏高度不变。

## 验证

- 真机（iPhone 11）单元测试 **16/16 通过**，其中新增：
  - `testEveryTryOn2DComboHasEightViewImages`：36 套 × 7 个非正面方位全部存在且可解码（资源未同步时 `XCTSkip`）；
  - `testViewAngleCyclesClockwise`：连点 8 次回原位、罗盘 8 个落点不重叠。
- 真机安装 + 启动两次（一次 `--console` 抓启动日志），**无 `[FitRoom] 缺少 2D 组合图` 之类输出**，进程稳定存活；客户端现在留在手机上（没有用模拟器）。
- 包内校验：`FitRoom.app/Views` 下 288 张 jpg / 47MB。

## 未做 / 后续

- 3D 页的预设机位（同一套 8 方位）没做，另起变更；`CameraState.pitch` 仍夹在 [-0.12, 0.65]。
- 包与眼镜仍不进 2D 矩阵（组合数会从 36 涨到 108+，叠加层方案待定）。
- 顶视 / 底视不生成。
- 换衣浮层里的单品缩略图仍是图集纹理，不是该套的实拍裁切（可选优化）。
