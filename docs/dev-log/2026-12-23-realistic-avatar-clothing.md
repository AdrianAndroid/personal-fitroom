# 写真数字人接入与换装实现记录（2026-12-23）

- 记录时间：2026-12-23 23:55
- 目标：把混元 3D Studio 生成的写实人像放进 FitRoom，并实现「换衣服」
- 当前状态：真机（iPhone 11）可运行，参数化衣物层已接入，**尚未人工确认视觉贴合度**
- 读者：后续接手这条管线的人或 AI

---

## 1. 结论先行

| 结论 | 说明 |
| --- | --- |
| 200 万面高模**不能在 iOS 模拟器上跑** | 会把 `SimMetalHost` 拖崩，App 收到 SIGABRT，不是代码 bug |
| 真机可以跑 | iPhone 11 上稳定运行，无崩溃 |
| 高模**不能直接换装** | 衣物烘焙在身体网格里，没有分件、没有骨骼 |
| 当前换装方案 | 在写真模型外生成**参数化衣物壳**，按 `GarmentSlot` 重建，可换款式 + 换色 |

---

## 2. 环境与设备

| 项 | 值 |
| --- | --- |
| 工程 | `/Users/zhaojian/code/personal-fitroom/apps/ios` |
| 工程文件 | `FitRoom.xcodeproj`（**手写维护，没有装 xcodegen**） |
| 模拟器 | iPhone 17 Pro / iOS 26.2，UDID `383DC466-18E0-464E-8B29-1B483F0FA9A6` |
| 真机 | iPhone 11（N104AP），iOS 27.2.1，UDID `00008030-001358121E04802E`，CoreDevice `C2D45033-0E97-5F3F-BD74-A0E97B808445` |
| 签名 | Apple Development「Jian Zhao」/ Team `X9AVSEH2C9`，自动签名 |
| 模型 | 混元 3D Studio 导出，1,998,942 面 / 1,159,875 顶点 / 142 MB usdz |

---

## 3. 时间线（做了什么、遇到什么）

### 3.1 资源入仓

- 从 Studio 下载 7 种格式，落到 `~/Downloads/fitroom-avatar-release/`，统一改名为 `hunyuan-v36-2m.*`（fbx / glb / zip(obj+mtl+4 贴图) / stl / usdz / mp4 / gif）
- 7 个文件已上传到 GitHub Release `v0.1.0` draft（Assets 9 = 7 资产 + 2 源码包）
- usdz 复制进工程：`apps/ios/FitRoom/Resources/Avatar/hunyuan-v36-2m.usdz`

### 3.2 工程接入（难点：没有 xcodegen）

`brew install xcodegen` 失败（`/usr/local/libexec` 权限提示 tier 3），改为**手工编辑 `project.pbxproj`**：

1. 新增 `PBXBuildFile` + `PBXFileReference`（RealisticAvatarStore.swift、usdz）
2. 新建 `Resources` / `Avatar` 两个 `PBXGroup`
3. **新建 `PBXResourcesBuildPhase`**（原工程没有资源阶段，这是必须的）
4. 把 `RealisticAvatarStore.swift` 加进 `Sources` 阶段，usdz 加进 `Resources` 阶段

> 踩坑：第一次只加了 BuildFile 没加到 Sources phase，报 `cannot find 'RealisticAvatarStore' in scope`。
> 校验方式：`plutil -lint FitRoom.xcodeproj/project.pbxproj` + `xcodebuild -list`。

### 3.3 加载代码的两个 SDK 坑

| 写法 | 结果 |
| --- | --- |
| `try await Entity.loadAsync(named:).value` | 编译失败，`LoadRequest` 没有 `value` |
| `Entity.loadAsync(named:) { ... }` | 编译失败，`extra trailing closure` |
| **`try? Entity.load(named:)` 放进 `Task.detached`** | ✅ 采用 |

### 3.4 模拟器崩溃（关键结论）

App 启动 26 秒后崩溃，`.ips` 关键字段：

```
"exception": {"type":"EXC_CRASH","signal":"SIGABRT"}
"termination": {"code":102,"namespace":"METAL",
  "reasons":["Connection to SimMetalHost XPC service was lost:
             XPC_ERROR_CONNECTION_INTERRUPTED"]}
faultingThread: com.apple.MTLCompilerConnectionQueue
  → MTLSimulator_encountered_XPC_error → abort
```

同类崩溃还有两份 `SimMetalHost-2026-12-23-233837.ips`。

**原因**：iOS 模拟器没有 GPU，Metal 走 XPC 转发给 Mac 上的 `SimMetalHost` 软件渲染。200 万面 + 大贴图的管线编译与上传直接把它压死。
**推论**：这不是模拟器不稳，也不是代码问题；模拟器路线对这份资产不可用，真机是唯一验证途径。

### 3.5 真机部署

```bash
# 构建
xcodebuild -project FitRoom.xcodeproj -scheme FitRoom -configuration Debug \
  -destination 'id=00008030-001358121E04802E' -allowProvisioningUpdates \
  -derivedDataPath ./build build

# 安装
xcrun devicectl device install app --device C2D45033-0E97-5F3F-BD74-A0E97B808445 \
  build/Build/Products/Debug-iphoneos/FitRoom.app

# 启动
xcrun devicectl device process launch --device C2D45033-0E97-5F3F-BD74-A0E97B808445 \
  --terminate-existing com.personal.fitroom.local
```

- 142 MB 包安装约 4 秒，进程稳定，`~/Library/Logs/CrashReporter/MobileDevice` 无新报告
- **真机截图没搞定**：`devicectl` 没有 screenshot 子命令；QuickTime「新建影片录制 → 选取 iPhone 屏幕」预览窗口全黑，未能取证

---

## 4. 当前换装实现

### 4.1 思路

写真网格是整体烘焙的，无法在 App 内拆件。做法是：**保留身体，在外面套一层参数化衣物壳**，壳的尺寸从模型顶点实测出来，因此能贴合真人轮廓。

### 4.2 代码位置

| 文件 | 职责 |
| --- | --- |
| `FitRoom/Rendering/RealisticAvatarStore.swift` | usdz 加载、归一化、轮廓采样、衣物生成、几何工具 |
| `FitRoom/Rendering/StudioSceneView.swift` | Coordinator 里挂载 `realisticAvatar` + `clothing` |
| `FitRoom/Rendering/AvatarFactory.swift` | 旧的程序化占位人偶（无真人模型时的回退） |

### 4.3 轮廓采样（关键算法）

加载后在归一化阶段遍历所有 `ModelEntity` 的 `mesh.contents.models.parts.positions`：

- 按 2 cm 身高分带
- 每带对 `|x|` 建直方图（桶宽 1 cm）
- **取第一段连续非空区间作为躯干/腿本体宽度**——这样贴在身侧的手臂（第二段区间）不会被算进躯干
- 同时记录该带的 `max|z|` 作为半深
- 结果缓存进 `contours: [Int: Contour]`，用 `contour(at:)` 按高度取，缺失时按人体比例兜底

### 4.4 部件生成

- 上衣：沿 Y 堆叠椭圆截面（`ellipticalStack`），从 y=0.94 到 1.46，半径 = 轮廓 + 1.8 cm 外扩；袖用 `taperedTube` 圆锥台，短袖止于 y≈1.12，卫衣长袖到 0.95
- 下装：两条腿各自成管，胯部（y>0.80）宽度由胯宽决定，裤脚收窄；长裤到 y=0.10，短裤到 0.58
- 鞋：两段椭圆台，运动鞋高 0.11，短靴 0.20，`cz=0.035` 前伸
- 材质：`PhysicallyBasedMaterial`，roughness 0.88，metallic 0

### 4.5 数据链路

完全复用现有结构：`GarmentSlot`(top/bottom/shoes) → `GarmentSelection(assetID, colorID)` → `GarmentCatalog`（3 款式 × 2 色卡），UI 不用改。

---

## 5. 已知问题

1. **双层衣物叠穿**：写真网格自带白背心 + 黑短裤 + 脚部细节，衣物壳覆盖后会露出下摆、裤脚交界处的原衣物，近距离可能穿帮
2. **壳体贴合度未校准**：外扩 1.8 cm 是拍的值，肩部/胯部转角可能穿插，需要按真机截图迭代
3. **袖子姿态**：手臂是自然下垂，袖子按固定角度斜向外，A-pose 以外的姿态会偏
4. **没有骨骼**：只能做静态换装，不能换姿势、不能做动作
5. **包体 144 MB**：usdz 单文件 142 MB，未决定走 Git LFS 还是忽略
6. **真机截图链路缺失**：`devicectl` 无截图，QuickTime 镜像黑屏，验证靠肉眼

---

## 6. 下一步优化（按优先级）

1. **拿结果校准参数**：真机截图 → 调 `makeTop` 的 y 区间与外扩量、`makeBottom` 的 `legCenter` 系数
2. **遮住原衣物**：把上衣下摆延长到胯下 5 cm、裤脚包住原短裤边缘；或在 shader 里把原衣物区域压暗
3. **降模**：Studio 低模（PolyGen）出 2–4 万面版本替换资源，同时解决包体和真机帧率
4. **分件**：Studio「组件拆分」出 body/top/bottom/shoes，改为真正的部件替换，就能去掉"壳"
5. **绑骨**：Mixamo 或 Studio 绑骨，导出带 skeleton 的 usdz，为换姿势和动画做准备
6. **仓库策略**：usdz 走 Git LFS 或 `.gitignore`，避免 142 MB 进 git 历史

---

## 7. 复现命令

```bash
# 模拟器（仅用于 UI 改动，加载写真模型会崩）
cd apps/ios
xcodebuild -project FitRoom.xcodeproj -scheme FitRoom -configuration Debug \
  -destination 'platform=iOS Simulator,id=383DC466-18E0-464E-8B29-1B483F0FA9A6' \
  -derivedDataPath ./build CODE_SIGNING_ALLOWED=NO build

# 真机（验证写真模型必须用这条）
xcodebuild -project FitRoom.xcodeproj -scheme FitRoom -configuration Debug \
  -destination 'id=00008030-001358121E04802E' -allowProvisioningUpdates \
  -derivedDataPath ./build build
```

---

## 8. v2 → v4 迭代实录（按真实时间顺序，含每个坑）

首版（v1）只能算"衣服的形状出来了"，但肩线断裂、袖子成块、白背心从下摆露出。下面是把它调到"真的穿在身上"的全过程。

### 8.1 坑一：三角形绕序反了 → 衣服正面被剔除，看起来像透明背板

`ellipticalStack` 里用 `[a, c, b, b, c, d]`（`a`=下层当前点、`b`=下层下一点、`c`=上层当前点、`d`=上层下一点）。这个参数化（`x = cx + rx·cosθ`、`z = cz + rz·sinθ`，θ 递增）下外法线朝外，绕序是对的；但当时误改成 `[a, b, c, b, d, c]` 后正面全部朝内，被背面剔除，画面上只剩侧边——看起来就像"透明背板"。

**结论**：`ellipticalStack` 用 `a,c,b`；`taperedTube/sweepTube` 的截面基向量是 `(z⁺, x⁻)`，方向相反，绕序需求与 `ellipticalStack` 相反。为彻底摆脱这个坑，改成**双面网格**。

### 8.2 修复：克隆顶点 + 反向索引生成双面网格

布料壳很薄，与其纠结每个生成器的绕序，不如统一走 `makeDoubleSidedMesh`：

- `positions = 原顶点 + 原顶点`，`normals = 法线 + 取反的法线`
- 第二份索引按三角形反序展开（`i+2, i+1, i`），并加顶点偏移

代价是三角形数翻倍（衣物总量只有几千面，可忽略），换来任何绕序都不会出现镂空。

### 8.3 坑二（最关键）：模型是 Z-up，采样方向全错

用 SceneKit 在 Mac 上直接量 usdz 顶点，得到：

```
y: -0.0861 ... 0.0970  height 0.1831
max|x| 0.1497  max|z| 1.1890
```

即：**z 轴才是身高（1.189 m），y 轴是厚度（±0.09），x 轴是宽度（±0.15）**。混合云导出的 usdz 是 Z-up，RealityKit 加载时把 up-axis 旋转放在节点变换里，顶点数据本身仍是 Z-up。

而 `sampleContours` 当时直接用 `part.positions` 按 `y` 分带 —— 等于沿"厚度"方向切片，量出来的"轮廓"毫无意义（半宽 0.15 是全身上下最宽处、半深 1.18 是身高）。这就是衣物无论怎么调都像箱子的根因。

**修复**：采样时沿节点矩阵链把顶点变换到 root 的父空间，与衣物所在坐标系一致。

```swift
var stack: [(Entity, simd_float4x4)] = [(entity, entity.transform.matrix)]
while let (node, matrix) = stack.popLast() {
    // ... 对每个顶点：let p = matrix * SIMD4(position, 1)
    for child in node.children { stack.append((child, matrix * child.transform.matrix)) }
}
```

### 8.4 坑三：第一段连续区间会被贴身手臂撑爆

修好坐标系后量到：`y=0.80~1.30` 半宽一律 `0.21~0.22`。因为手臂自然下垂贴在身侧，直方图里手臂和躯干之间没有空档，"第一段连续区间"一直延伸到手臂外缘。

**修复**：改用**分位数**取轮廓 —— 半宽取 `|x|` 的 70 分位、半深取 `|z|` 的 90 分位。人形网格顶点沿表面均匀分布，躯干周长占比远大于手臂，分位数天然落在躯干边缘。

真机实测（归一化到 1.72 m 后）：

| y | halfWidth | halfDepth |
|---|---|---|
| 0.20 | 0.071 | 0.032 |
| 0.50 | 0.092 | 0.052 |
| 0.70 | 0.120 | 0.100 |
| 1.00 | 0.162 | 0.100 |
| 1.20 | 0.129 | 0.115 |
| 1.40 | 0.117 | 0.103 |
| 1.60 | 0.065 | 0.113 |

### 8.5 坑四：身体中线在 z 方向随高度漂移

加带符号 z 诊断后看到：

```
diag y=0.91  z=-0.098..0.104  → 中线 +0.003
diag y=1.27  z=-0.085..0.132  → 中线 +0.024   （胸腔前凸）
diag y=1.39  z=-0.128..0.052  → 中线 -0.038   （肩背/头发后凸）
```

衣物一直以 `z=0` 为中心，所以胸部（+0.132）和背部（-0.128）都被身体顶穿，表现为胸口两个白点、肩后破洞。

**修复**：`Contour` 增加 `centerZ`，每个身高带的椭圆截面按 `cz = (zMin + zMax)/2` 跟随身体中线。

### 8.6 坑五：`EllipseSection` 有 `cz` 字段但上衣没用

`makeBottom`/`makeShoes` 早就在传 `cz`，`makeTop` 一直是默认 0。现在上衣的每一层都传 `cz: c.centerZ`。

### 8.7 袖子：从直筒改成沿肩线扫掠

`taperedTube` 只能画直线筒，肩部必然出现"垫肩尖角"。新增 `sweepTube(path:radii:segments:)`：沿折线路径逐点算切向 `dir`，用参考 up 求截面基向量 `u/v`，逐环生成并连接，两端封口。

袖子路径（6 点，从躯干内部起步，避免肩缝）：

```swift
(0.082, 1.386) (0.132, 1.374) (0.176, 1.336)
(0.202, 1.246) (0.206, 1.108) (0.198, 0.974)
半径: 0.086 0.088 0.082 0.070 0.060 0.050
```

### 8.8 当前效果（v4，真机 iPhone 11）

![真机效果 v4](assets/fitroom-realistic-avatar-v4.png)

能看出成了一件穿在身上的长袖宽松卫衣：肩部有圆弧过渡、领口露出脖子、袖子顺着手臂垂到手腕、下摆盖过胯部。下摆左右的两个小黑点是原模型黑短裤从衣摆开口内透出。

### 8.9 当前参数（v4，真机验收通过）

```swift
// makeTop：轮廓驱动 + 外扩
y 从 0.832 到 1.47，步长 0.028
rx = max(contour.halfWidth, floorWidth) + 0.022
rz = contour.halfDepth + 0.028
cz = contour.centerZ
floorWidth: y>1.30 → 0.180；y>1.10 → 0.150；其余 0.154
遇到 halfWidth < 0.10（脖子）自动收口成圆领
```

`floorWidth` 存在的原因：分位数在肩部会低估（肩部带内混入脖子和头），不设下限会把肩陷进去。

### 8.10 真机调试方法论（重要）

真机没有 Xcode 控制台时，用 `devicectl --console` 抓 stdout 是最快的手段：

```bash
xcrun devicectl device process launch --console --terminate-existing \
  --device C2D45033-0E97-5F3F-BD74-A0E97B808445 com.personal.fitroom.local \
  > /tmp/fitroom_console.log 2>&1 &
sleep 60 && grep "\[FitRoom\]" /tmp/fitroom_console.log
```

代码里用 `print("[FitRoom] ...")` 输出实测轮廓，比反复改参数盲试快得多。

在 Mac 上离线量模型的脚本（不依赖真机）：

```swift
// SceneKit 读 usdz，遍历 geometry.sources(for: .vertex)，手动按 dataStride 读 Float
// 注意：SCNGeometrySource 没有 .vector3Array，要自己按 data/bytesPerComponent 解析
```

### 8.11 现状与仍未解决

**已解决**：坐标系错位、绕序/剔除、手臂污染宽度、中线漂移、肩袖过渡。

**仍存在**：

1. 下摆左右各有一个小黑点 —— 原模型黑短裤从开口下摆内透出，属"双层衣物叠穿"，需要把下摆压暗或彻底遮住原衣物
2. 袖口偏外、袖型偏直，仍有"宽松卫衣"的整体感而非修身
3. 衣物是纯色 PBR（roughness 0.88），没有布料纹理、褶皱、法线贴图
4. 没有骨骼，只能 A-pose 静态换装
5. 写真网格自带的白背心/黑短裤仍然存在，是"叠穿"而非"替换"

**迭代效率记录**：从"箱子"到"穿在身上"共 6 轮真机迭代（绕序→坐标系→分位数→中线→肩宽保底→扫掠袖），每轮 build+install+launch+等模型加载约 2 分半，其中模型加载本身固定占 40~50 秒（142 MB / 200 万面）。

---

## 9. 代码位置索引（追加）

| 文件 | 关键内容 |
|---|---|
| `FitRoom/Rendering/RealisticAvatarStore.swift` | `sampleContours`（矩阵链 + 分位数 + centerZ）、`percentile`、`Contour`、`makeTop/makeBottom/makeShoes`、`ellipticalStack`、`taperedTube`、`sweepTube`、`makeDoubleSidedMesh` |
| `FitRoom/Rendering/StudioSceneView.swift` | Coordinator 挂载写真模型与衣物层 |
| `FitRoom/Domain/Garment.swift` | `GarmentSlot` / `GarmentSelection` / `GarmentCatalog`，UI 与衣物壳共用 |
