# Design

## 布局

```
VStack(spacing: 10)
 ├── header（高 34）
 │    2D: [⤓ 保存][⤴ 分享] ─────── 灰T·牛仔·白AF1
 │    3D: [我的人偶 170cm·65kg] ── [⟲][⤴][🔖]
 ├── HStack(spacing: 10)
 │    ├── 画布卡（GeometryReader + scaledToFill，圆角 24）
 │    └── TryOnRail（固定 62pt，6/4 行）
 └── padding: 水平 12、上 4、下 6
```

页面里没有 ScrollView；图像被夹在顶栏（状态栏）与底栏（Tab 栏）之间，不会再压在系统元素下面。

## 为什么图像要用 GeometryReader 包一层

`Image.scaledToFill()` 有内在尺寸，直接在 HStack 里会把窄栏挤出屏幕（第一版踩到的坑）。用 `GeometryReader` 拿到卡片实际尺寸再 `frame(width:height:)` + `clipped()`，窄栏才能稳定占住 62pt。

## 右侧窄栏

- 固定 62pt，`FitRoomTheme.surface` 圆角 20，行间 0.15 透明分隔线。
- 每行 = 缩略图（26pt 高）或 SF Symbol + 10.5pt 标题，`maxHeight: .infinity` 均分，所以行高随屏幕自适应。
- 行内显示的是**当前穿的那件**的缩略图，一眼看出「这件穿没穿」。
- 点任意行都打开同一个浮层——因为浮层里就是全部栏目，不需要先选类别再选单品。

## 浮层（SlideInPicker）

- 结构：`ZStack(alignment: .trailing)` + 暗区 `Color.black.opacity(0.16)` + 面板 `.transition(.move(edge: .trailing))`，spring 0.34/0.88。
- 面板：宽 `min(330, 屏宽 * 0.84)`、高度占满可用区、左侧两角圆 22、右侧贴边无圆角、向左投影 18。
- 内容：`ScrollView` 里逐栏 `PickerSection`（标题 + `LazyVGrid` 三列）；3D 每栏首格是「不穿」（已穿时出现），末尾是「拍照录入」（包与眼镜除外）。
- 收起：点暗区、点 X、选中任一单品都会收起；选中时先应用再动画收起，避免“先关后换”的空档。
- 用 `overlay` 挂在页面根 VStack 上，不参与布局，所以左右分栏的宽度不会因弹出而抖动。

## 2D 与 3D 的差异

| | 2D | 3D |
|---|---|---|
| 画布内容 | 预生成整图（36 套查表） | `StudioSceneView` 实时渲染 |
| 换装成本 | 0（离线查表） | 0（本地 RealityKit） |
| 栏位 | 4 行，第 4 行置灰 | 6 行，全部可用 |
| 浮层栏目 | 上衣 / 下装 / 鞋 + 其它说明 | 六类各自成栏 |
| 特有动作 | 保存图到相册、分享图 | 重置视角、分享快照、保存搭配、编辑人偶 |

## 后续（按“先功能后架构”）

`SlotRail.swift` 仍是两页共用的薄组件；不做更深抽象。等 2D 加外套槽位、3D 加图层顺序这类需求出现，直接把该文件复制成两份各自演进。
