# 规格：local-3d-studio

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`local-3d-mvp`, `outfit-looks-2d`, `real-garment-textures`, `tryon-2d-matrix`, `tryon-single-screen-ui`, `wardrobe-categories`, `archive-3d-studio`, `tryon-2d-view-angles`；原始增量保留在各变更目录的 `specs/` 中。

## Purpose
<!-- source: local-3d-mvp -->
在无账号、无服务端的前提下，提供可直接操作的本地 3D 换装原型，并保存人偶参数与多套搭配。

## Requirements

### Requirement: 查看默认人偶
<!-- source: local-3d-mvp -->

系统 SHALL 在首次启动时显示默认参数人偶及默认上衣、下装和鞋，不要求登录或填写资料。界面 MUST 明确当前模型为近似参数化形象。

#### Scenario: 首次打开

- **WHEN** 用户首次启动 App
- **THEN** 系统显示可旋转的默认人偶、三个已穿着槽位和服装操作区

### Requirement: 编辑人偶参数
<!-- source: local-3d-mvp -->

系统 SHALL 支持身高 140–210 cm、体重 40–200 kg，以及 `[-1,1]` 范围内的腰身和肩宽调整。取消编辑 MUST 恢复进入前参数，保存后人偶与服装按同一比例更新。

#### Scenario: 保存有效参数

- **WHEN** 用户修改有效参数并确认
- **THEN** 系统更新人偶和占位服装，并将参数保存到本地草稿

#### Scenario: 取消编辑

- **WHEN** 用户修改参数后取消
- **THEN** 系统保留编辑前的人偶参数

### Requirement: 三槽位换装与换色
<!-- source: local-3d-mvp -->

系统 SHALL 提供上衣、下装、鞋三个互斥槽位，每个槽位可选择不同内置占位服装、替换或移除。颜色修改 MUST 只影响当前槽位，不得改变其他槽位。

#### Scenario: 替换上衣

- **WHEN** 用户选择另一件上衣
- **THEN** 仅上衣槽位更新，下装和鞋保持原选择

#### Scenario: 移除服装

- **WHEN** 用户移除当前槽位
- **THEN** 该槽位不再显示服装，人偶身体保持完整

### Requirement: 相机操作与截图分享
<!-- source: local-3d-mvp -->

系统 SHALL 支持旋转、捏合缩放和重置视角，并限制相机距离与俯仰。系统 SHALL 能将当前 3D 场景生成图片并通过系统分享面板导出。

#### Scenario: 重置视角

- **WHEN** 用户点击重置视角
- **THEN** 相机恢复默认位置，服装、颜色和人偶参数不变

### Requirement: 本地草稿与多套搭配
<!-- source: local-3d-mvp -->

系统 SHALL 将当前人偶参数、槽位、颜色和相机保存到本机，并支持命名保存多套搭配、打开、重命名和删除。App 重启后 MUST 恢复最近草稿。

#### Scenario: 重启恢复

- **WHEN** 用户更换服装并重新启动 App
- **THEN** 系统恢复最近保存的人偶、服装和颜色

#### Scenario: 打开已保存搭配

- **WHEN** 用户打开一套搭配
- **THEN** 系统恢复其 parameters、槽位、颜色和相机视角

#### Scenario: 删除搭配

- **WHEN** 用户确认删除一套搭配
- **THEN** 该搭配从列表移除，当前人偶和衣橱资产不被删除

### Requirement: 明确照片能力边界
<!-- source: local-3d-mvp -->

系统 MUST NOT 将内置占位服装描述为用户照片生成的 3D 衣服。照片生成人偶和衣服入口在本阶段 MUST 标记为后续能力，不得创建虚假生成任务。

#### Scenario: 查看添加衣服入口

- **WHEN** 用户查看添加衣服选项
- **THEN** 系统说明当前仅提供内置 3D 占位服装，照片生成能力尚未开放

### Requirement: 2D 搭配成片浏览
<!-- source: outfit-looks-2d -->

系统 SHALL 以「成片」作为第一个 Tab 并在启动时默认展示，以两列网格展示预置的 2D 搭配成片，每张 MUST 附带搭配名称、补充说明与所用单品。成片 MUST 随包发布，浏览过程 MUST NOT 产生网络请求或费用。

#### Scenario: 启动即见成片

- **WHEN** 用户冷启动 App
- **THEN** 直接落在「成片」页，看到 2D 搭配图网格，而不是 3D 人偶

#### Scenario: 浏览成片

- **WHEN** 用户打开「成片」Tab
- **THEN** 看到按清单顺序排列的成片缩略图，每张下方显示搭配名称与补充说明

#### Scenario: 清单缺失

- **WHEN** 成片清单文件缺失或解析失败
- **THEN** 界面显示空态说明，不崩溃

#### Scenario: 单张成片图片损坏

- **WHEN** 某张成片的图片文件无法解码
- **THEN** 该格显示占位图标，其余成片正常显示

### Requirement: 成片详情与保存
<!-- source: outfit-looks-2d -->

系统 SHALL 在点开成片后展示大图、所用单品、生成方式与成本，并 SHALL 提供「保存到相册」与系统分享。

#### Scenario: 查看详情

- **WHEN** 用户点击某张成片
- **THEN** 弹出详情页，显示大图、单品中文名、生成引擎与成本说明

#### Scenario: 保存到相册

- **WHEN** 用户点击「保存到相册」
- **THEN** 该图写入系统相册，并提示已保存

#### Scenario: 图片读取失败

- **WHEN** 详情页图片读取失败后用户点击保存
- **THEN** 提示图片读取失败，不写入相册

### Requirement: 成片与 3D 试穿分工
<!-- source: outfit-looks-2d -->

系统 MUST 明确成片是静态单角度图，MUST NOT 以成片替代 3D 试穿的点选换装与转视角能力。

#### Scenario: 需要换一件衣服

- **WHEN** 用户想换一件上衣看效果
- **THEN** 使用「试衣间」的 3D 试穿，成片页不提供换装操作

### Requirement: 衣橱内容来自真实素材
<!-- source: real-garment-textures -->

系统 SHALL 内置的真实服装单品作为衣橱内容，每个单品 MUST 对应一张由用户收集的实拍照生成的图集与缩略图。系统 MUST NOT 用纯程序化几何 + 纯色来表示已内置的单品。

#### Scenario: 点选真实单品

- **WHEN** 用户在「上衣」类别下点选「绿连帽衫」
- **THEN** 人偶身上出现的是该单品实拍照片作为贴图的衣物，而不是单色几何块

#### Scenario: 纹理缺失

- **WHEN** 某个单品的图集文件不在 bundle 内
- **THEN** 该单品仍可点选，渲染回退为该单品的默认纯色，控制台输出缺失日志，界面不崩溃

#### Scenario: 品类

- **WHEN** 用户查看第一排类别
- **THEN** 依次看到上衣、外套、下装、鞋、包、眼镜六个类别，且每个类别下至少有一件真实单品

### Requirement: 多类别槽位换装
<!-- source: real-garment-textures -->

系统 SHALL 提供上衣、外套、下装、鞋、包、眼镜六个互斥类别，每个类别可选择不同内置单品、替换或移除。类别之间 MUST 相互独立，修改一个类别不得改变其他类别的选择。

#### Scenario: 替换上衣

- **WHEN** 用户选择另一件上衣
- **THEN** 仅上衣类别更新，外套、下装、鞋、包、眼镜保持原选择

#### Scenario: 移除单品

- **WHEN** 用户移除当前类别已选单品
- **THEN** 该类别不再显示对应几何，人偶身体与其他类别保持完整

#### Scenario: 旧快照指向已删除单品

- **WHEN** 用户的本地快照里保存了本版已删除的单品（如帽子或旧款卫衣）
- **THEN** 系统忽略该条选择并正常加载其余类别，不报错、不崩溃

### Requirement: 单品格展示真实缩略图
<!-- source: real-garment-textures -->

系统 SHALL 在第二排单品格中显示该单品的实拍缩略图。缩略图 MUST 与上身贴图来自同一套素材。

#### Scenario: 缩略图缺失

- **WHEN** 某个单品的缩略图无法解码
- **THEN** 该格回退为类别图标，其余单品格正常显示缩略图

### Requirement: 本版不支持换色
<!-- source: real-garment-textures -->

系统 MUST NOT 在本版提供换色入口；单品的颜色以实拍照片为准。

#### Scenario: 查看单品详情

- **WHEN** 用户选中任意单品
- **THEN** 控制区只出现类别行、单品行与保存按钮，不出现颜色选择行

### Requirement: 2D 试穿组合切换
<!-- source: tryon-single-screen-ui -->

系统 SHALL 以**单屏**形式提供 2D 试穿：页面 MUST NOT 存在纵向滚动容器，图像 MUST 位于顶栏与底栏之间、MUST NOT 被系统栏或浮层长期遮挡。切换单品 MUST 立即换图且 MUST NOT 产生网络请求。2D 试穿 MUST 是 App 启动后的默认页。

#### Scenario: 启动即见 2D 试穿

- **WHEN** 用户冷启动 App
- **THEN** 落在「2D 试穿」页：左边是人像整图卡片，右边是一条固定窄栏，无需滚动

#### Scenario: 换上衣

- **WHEN** 用户在浮层里点另一件上衣
- **THEN** 画面立即换成该上衣 + 当前下装 + 当前鞋，浮层自动收起，图像完整可见

#### Scenario: 组合缺图

- **WHEN** 当前三件单品组合没有对应图片
- **THEN** 卡片内显示「这套组合还没有生成」占位，其余交互可用

### Requirement: 2D 组合清单的可核对性
<!-- source: tryon-2d-matrix -->

系统 SHALL 以清单文件描述 2D 组合：三个槽位各自的可选单品顺序，以及每条组合到图片文件的映射。组合数量 MUST 等于三个槽位选项数的乘积。

#### Scenario: 组合完整性校验

- **WHEN** 运行单元测试
- **THEN** 校验组合数为 36、槽位选项数为 4/3/3、每条组合引用的单品 id 都存在、每张图片都能解码，任一不满足即失败

### Requirement: 2D 试穿结果可保存与分享
<!-- source: tryon-2d-matrix -->

系统 SHALL 允许把当前 2D 搭配图保存到系统相册，并 SHALL 提供系统分享。

#### Scenario: 保存当前搭配

- **WHEN** 用户点击预览图右上角的保存按钮
- **THEN** 当前搭配图写入相册，并提示已保存

#### Scenario: 缺图时保存

- **WHEN** 当前组合无图时点击保存
- **THEN** 保存按钮不可用，不写入相册

### Requirement: 2D 与 3D 的能力边界
<!-- source: tryon-2d-matrix -->

系统 MUST 保持 3D 试穿独立可用，MUST NOT 以 2D 试穿替代 3D 的转视角与实时换装；2D 覆盖范围仅限上衣、下装、鞋，外套与配饰的缺口 MUST 在界面中明示。

#### Scenario: 想转视角看侧面

- **WHEN** 用户需要旋转视角查看侧面效果
- **THEN** 使用「3D 试穿」Tab，2D 页不提供该能力

#### Scenario: 想搭配外套

- **WHEN** 用户希望在 2D 页加入外套或包、眼镜
- **THEN** 界面脚注说明这些类别尚未纳入 2D 矩阵

### Requirement: 图像与换装栏左右分栏
<!-- source: tryon-single-screen-ui -->

试穿页 MUST 采用左右分栏：图像占左侧并尽量大，换装入口为右侧一条**固定宽度、不展开**的窄栏；两者 MUST NOT 互相覆盖。

#### Scenario: 右侧栏不展开

- **WHEN** 用户点右侧任意栏位
- **THEN** 窄栏宽度不变，弹出的是覆盖在页面上的浮层

#### Scenario: 看清整身

- **WHEN** 用户未打开浮层时
- **THEN** 画布上没有任何缩略图、按钮条或说明块压在人物身上

### Requirement: 全栏目浮层
<!-- source: tryon-single-screen-ui -->

系统 SHALL 在点任意右侧栏位后，从右侧滑入一个包含**全部栏目**的选择浮层；浮层 MUST 悬浮显示、不占据左右布局空间；系统 MUST 支持点浮层外暗区、关闭按钮、或选中单品三种方式收起浮层，MUST NOT 让浮层常驻。

#### Scenario: 弹出

- **WHEN** 用户点右侧「鞋」
- **THEN** 浮层从右向左滑入，里面同时列出上衣、下装、鞋（3D 为六类）全部栏目

#### Scenario: 选中后收起

- **WHEN** 用户在浮层里点一件单品
- **THEN** 该单品立即生效，浮层自动收起，画面恢复干净

#### Scenario: 点外部收起

- **WHEN** 浮层打开时用户点左侧暗区或右上角关闭按钮
- **THEN** 浮层收起，选择不变

### Requirement: 3D 试穿单屏布局
<!-- source: tryon-single-screen-ui -->

系统 SHALL 以与 2D 一致的骨架提供 3D 试穿：左侧场景卡 + 右侧六类固定窄栏（上衣 / 外套 / 下装 / 鞋 / 包 / 眼镜）+ 同款全栏目浮层；场景卡 MUST 保留拖动旋转与双指缩放。

#### Scenario: 在 3D 页换装

- **WHEN** 用户在浮层里选一件上衣
- **THEN** 人偶实时换上该件并收起浮层，可继续拖动旋转查看

#### Scenario: 移除已穿单品

- **WHEN** 某类别已穿单品，用户在对应栏目点「不穿」
- **THEN** 该类别恢复未穿状态

### Requirement: 多类别槽位换装与换色
<!-- source: wardrobe-categories -->

系统 SHALL 提供上衣、外套、下装、鞋、包、眼镜、帽子七个互斥类别，每个类别可选择不同内置占位单品、替换或移除。类别之间 MUST 相互独立，修改一个类别不得改变其他类别的选择。颜色修改 MUST 只影响当前类别。

#### Scenario: 替换上衣

- **WHEN** 用户选择另一件上衣
- **THEN** 仅上衣类别更新，外套、下装、鞋、包、眼镜和帽子保持原选择

#### Scenario: 移除单品

- **WHEN** 用户移除当前类别已选单品
- **THEN** 该类别不再显示对应几何，人偶身体与其他类别保持完整

#### Scenario: 旧快照缺省类别

- **WHEN** 用户升级前保存过快照，其中只有上衣、下装与鞋
- **THEN** 系统正常恢复这三类选择，其余类别显示为未选择

### Requirement: 类别与单品双排浏览
<!-- source: wardrobe-categories -->

系统 SHALL 在试衣间底部提供两排横向滚动区域：第一排为全部类别，第二排为当前类别下的全部单品。两排 MUST 支持左右滑动，且切换类别时第二排 MUST 立即呈现该类别单品。

#### Scenario: 横向浏览类别

- **WHEN** 用户在第一排左右滑动
- **THEN** 系统展示全部七个类别，当前类别以高亮胶囊标识

#### Scenario: 切换类别

- **WHEN** 用户点击「包」
- **THEN** 第二排切换为包类单品，顶部标题显示当前包的选择或「未选择包」

#### Scenario: 识别已穿着类别

- **WHEN** 某类别已选中单品
- **THEN** 该类别胶囊上显示已穿着状态标记

### Requirement: 拍照录入入口说明
<!-- source: wardrobe-categories -->

系统 SHALL 在单品行末尾提供「拍照录入」入口，点击后 MUST 说明照片生成 3D 衣服能力尚未开放，当前仅提供内置占位单品，且 MUST NOT 创建任何生成任务或扣费。

#### Scenario: 点击拍照录入

- **WHEN** 用户点击「拍照录入」占位卡
- **THEN** 系统弹出说明，明确该能力开发中、当前为内置占位单品

### Requirement: 试穿入口
<!-- source: archive-3d-studio -->

系统 SHALL 只提供一个试穿入口：2D 试穿。3D 试穿 MUST NOT 出现在 Tab、衣橱、搭配等任何界面中；用户 MUST NOT 能通过任何点击进入 3D 场景。

#### Scenario: 启动落地 2D

- **WHEN** 用户冷启动 App
- **THEN** 首页是 2D 试穿页，Tab 栏里没有「3D 试穿」

#### Scenario: 衣橱选中不跳页

- **WHEN** 用户在衣橱里点一件单品
- **THEN** 该单品被标记为已穿上，页面停留在衣橱

#### Scenario: 搭配页不指向 3D

- **WHEN** 用户打开「搭配」页且没有任何搭配
- **THEN** 空态只说明当前不支持保存搭配，不出现「去试衣间」按钮

### Requirement: 3D 人偶试穿与视角控制
<!-- source: archive-3d-studio -->

**Reason**：产品现阶段只做 2D 搭配；3D 换装壳效果不达标（肩线、贴合、原模型自带衣物遮挡），继续维护只会拖慢主线。

**Migration**：3D 页面、ARKit 场景、程序化人偶与写真模型加载代码整体归档到仓库 `archive/3d-studio/`，恢复步骤见该目录 README 与本次变更的 design.md；持久化里的 `AvatarProfile` / `Outfit` / `CameraState` 字段保留不动，旧数据仍可读。

### Requirement: 2D 试穿方位切换
<!-- source: tryon-2d-view-angles -->

系统 SHALL 为每套 2D 搭配提供 8 个观察方位（正视图、右前45、正右、后右45、正背、后左45、正左、左前45），并 SHALL 允许用户在不换衣服的前提下切换方位。方位切换 MUST NOT 改变当前上衣、下装、鞋的选择。

#### Scenario: 逐格切换方位

- **WHEN** 用户连续点击「右切换」
- **THEN** 画面按顺时针依次呈现 右前45 → 正右 → 后右45 → 正背 → 后左45 → 正左 → 左前45 → 正视图
- **AND** 到端部时循环，按钮不置灰

#### Scenario: 回到正面

- **WHEN** 用户点击中间按钮（显示当前方位名）
- **THEN** 画面立即回到正视图，中间按钮文字变回「正视图」

#### Scenario: 换衣服保持方位

- **WHEN** 用户当前在「正背」并换了一件下装
- **THEN** 画面仍是「正背」，只是这一套的背面图

#### Scenario: 缺方位图

- **WHEN** 某个方位图未随 App 打包
- **THEN** 该方位回落到正面图显示，其余方位不受影响

### Requirement: 方位罗盘
<!-- source: tryon-2d-view-angles -->

系统 SHALL 在长按中间方位按钮 0.35 秒后弹出 3×3 方位罗盘，中心为正视图、周围为 8 个环绕方位，每格 MUST 展示该方位的缩略图，当前方位 MUST 以描边高亮。

#### Scenario: 一步跳方位

- **WHEN** 罗盘展开后用户点击「后右45」格
- **THEN** 画面切到后右45，罗盘收起

#### Scenario: 点外部收起

- **WHEN** 罗盘展开后用户点击罗盘以外的区域
- **THEN** 罗盘收起，方位不变

#### Scenario: 与换衣浮层互斥

- **WHEN** 换衣浮层已打开，用户长按中间按钮
- **THEN** 换衣浮层先收起，再弹出罗盘

### Requirement: 图上横滑切方位
<!-- source: tryon-2d-view-angles -->

系统 SHALL 支持在画布上左右横滑切换方位。拖动过程 MUST 有跟手反馈，松手时 MUST 吸附到最近的一个方位，不得停留在两个方位之间。

#### Scenario: 左滑顺一格

- **WHEN** 用户在画布上向左拖动超过 34pt 后松手
- **THEN** 方位顺时针前进一格

#### Scenario: 小位移回弹

- **WHEN** 用户拖动不足 34pt 后松手
- **THEN** 图像回弹，方位不变

## 合并时的覆盖与移除记录

- 警告：`图像与换装栏左右分栏` 标为 MODIFIED 但基线不存在，按新增收录（tryon-single-screen-ui）
- 警告：`全栏目浮层` 标为 MODIFIED 但基线不存在，按新增收录（tryon-single-screen-ui）
- 警告：`3D 试穿单屏布局` 标为 MODIFIED 但基线不存在，按新增收录（tryon-single-screen-ui）
- 警告：`试穿入口` 标为 MODIFIED 但基线不存在，按新增收录（archive-3d-studio）
- 警告：`3D 人偶试穿与视角控制` 标为 MODIFIED 但基线不存在，按新增收录（archive-3d-studio）
