# 规格：试穿链路的自动化测试与服务端故障判定（新能力）

## ADDED Requirements

### Requirement: 真机 UI 测试的环境前置
跑真机 UI 用例前，设备 MUST 处于**解锁且保持亮屏**状态；「开发者模式」与「Enable UI Automation」为必需开关，但**勾选它们不免除解锁要求**。助手 MUST NOT 索取、记录或转述设备密码；需要输密码的时刻一律由用户在设备上就地完成。

#### Scenario: 设备已解锁且有 UI 自动化开关
- **WHEN** 设备停在主屏、自动锁定为「永不」，开发者模式与 UI 自动化均已开启
- **THEN** `xcodebuild test` 跑 UI 用例全程不出现密码框（2026-12-30 实测：`testTryOn2DIsFirstTab` 11.1s 通过）

#### Scenario: 设备锁屏
- **WHEN** 设备处于锁屏状态
- **THEN** 系统弹密码/解锁框，测试挂起等待；此情形 MUST 记为**环境前置未满足**，MUST NOT 记为 App 功能缺陷

#### Scenario: 凭据处理
- **WHEN** 出现任何要求输入设备密码的弹窗
- **THEN** 由用户在设备上输入；助手 MUST NOT 请求用户把密码发到对话里，MUST NOT 代为输入


### Requirement: 三层自动化测试且一键可跑
试穿链路的验证 MUST 由三层自动化测试覆盖，并由统一入口 `scripts/run-autotest.sh` 一次跑完，任一层失败 MUST 使整体返回非零。

- L1 单元测试：`FitRoomTests`，无网络、无真机，用注入桩
- L2 界面测试：`FitRoomUITests`（含 `DeviceAcceptanceTests`），真机 iPhone 11，对接本地 mock
- L3 服务端契约测试：`scripts/test-mock-api.sh`，起临时实例断言契约

#### Scenario: 一键运行
- **WHEN** 执行 `./scripts/run-autotest.sh`
- **THEN** 依次跑 L3 → L2（真机），输出每层通过与失败数，全部通过才返回 0

#### Scenario: 任一层失败
- **WHEN** 任意一层有用例失败
- **THEN** 脚本返回非零并打印失败用例名与关键日志，MUST NOT 以「其余通过」为由返回 0

#### Scenario: 单测不碰网络
- **WHEN** 运行 L1
- **THEN** 不依赖服务进程、网络或设备，可在无 mock 服务的情况下单独跑通

### Requirement: 服务端故障必须在客户端显性失败
服务端返回异常时，App MUST 显示明确的失败态与原因，MUST NOT 用旧图、空图、原片或上一次结果兜底，MUST NOT 静默重试超过一次。

#### Scenario: 契约不符
- **WHEN** 响应缺少 `images`、角度名不在 8 方位枚举内、`url` 无效或返回 0 张
- **THEN** 显示「服务返回格式不对」并在诊断信息中记录原始响应摘要；画布保持空态或上一次成功结果，不写入成品记录

#### Scenario: 服务端 5xx
- **WHEN** 服务返回 5xx
- **THEN** 显示「服务出错（HTTP xxx）」+ 重试；不生成记录

#### Scenario: 图片地址不可下载
- **WHEN** 图片 URL 返回 404/超时
- **THEN** 显示「图片下载失败，可重试」；MUST NOT 显示残缺成品

#### Scenario: 超时
- **WHEN** 轮询超过设定上限（默认 120 秒）
- **THEN** 停止轮询、显示超时失败态，记录耗时与最后状态

#### Scenario: 图与组合不符
- **WHEN** 服务返回了另一套组合的图（错套）
- **THEN** 客户端 MUST NOT 以服务端套编号做任何判断（编号只进诊断日志）；该问题由服务端契约测试或人工核对发现，客户端不提供「自动识别错套」的承诺

### Requirement: 服务端故障的处置纪律
发现服务端缺陷时，修服务端；MUST NOT 通过放宽断言、删除断言、增加客户端兜底或修改期望值来让测试转绿。

#### Scenario: 契约测试红
- **WHEN** L3 某条断言失败
- **THEN** 判定为服务端缺陷，记录失败用例与请求/响应，先修服务端；修复前整体测试保持红

#### Scenario: 客户端被要求迁就
- **WHEN** 有人提议「先让客户端兼容这个错误返回」
- **THEN** MUST 拒绝并说明：兼容会让真实服务上线后同样问题被掩盖；只在服务端契约修订后同步改客户端

### Requirement: 诊断证据留存
每次生成请求 MUST 记录一条诊断信息：请求时间、服务地址、参与槽位数量、HTTP 状态、总耗时、返回的角度列表、服务端套编号（若有）。诊断 MUST NOT 进入用户库、MUST NOT 打包进 App、MUST NOT 出现在界面上（除「复制诊断信息」按钮）。

#### Scenario: 失败后可取证
- **WHEN** 生成失败
- **THEN** 失败态提供「复制诊断信息」，内容含上述字段，可直接贴到 issue

#### Scenario: 成功也留痕
- **WHEN** 生成成功
- **THEN** 诊断信息写入本地日志文件（滚动上限 200 条），供事后核对耗时与角度齐全性

### Requirement: 服务端为测试提供审计与故障注入
本地 mock 服务 SHALL 提供可供测试脚本读取的审计接口（已有 `/api/jobs`、`/api/jobs/<id>`、`/api/overview`，含请求的 `model_id`／`garment_ids`、解析出的槽位与 `combo_id`、`requested_code`／`served_code`、延迟与状态），并 SHALL 提供可编程的故障注入开关；故障注入 MUST 默认关闭，MUST NOT 影响正常联调与默认行为。

#### Scenario: 断言命中缓存零请求
- **WHEN** App 换到一套已有成品记录的组合
- **THEN** 测试脚本在操作前后读取 `/api/overview` 的 `jobs.all`，两次相等，证明没有发起请求

#### Scenario: 断言请求的确是这套
- **WHEN** App 生成一套新组合
- **THEN** 脚本读到最新 job 的 `mock.requested.model_id`／`garment_ids` 与 `resolved.slots`／`combo_id`，与 App 侧的记录逐字段对照

#### Scenario: 故障注入
- **WHEN** 测试脚本通过 `/api/rules`（或等价接口）开启指定故障：`http_5xx`、`missing_field`、`empty_images`、`unknown_angle`、`image_404`、`slow`
- **THEN** 该服务的下一次（或按规则命中的）请求按指定方式异常返回；关闭后立即恢复正常

#### Scenario: 故障注入不污染默认行为
- **WHEN** 未开启故障注入
- **THEN** 服务行为与现状完全一致；注入配置 MUST NOT 落进仓库的默认 `rules.json`

### Requirement: 端到端对照断言
端到端测试（真机 App ↔ 本地 mock）MUST 同时从两侧取证：App 侧断言界面与记录，服务端侧读审计接口断言请求事实；仅凭单侧界面断言 MUST NOT 判定通过。

#### Scenario: 命中组合零请求
- **WHEN** App 换到一套已有成品记录的组合
- **THEN** 服务端 `jobs.all` 前后相等，App 侧显示该组合的既有图，且无 loading

#### Scenario: 请求的确实是这套
- **WHEN** App 生成一套新组合
- **THEN** App 侧新增记录的 `signature`／`garments` 与服务端最新 job 的 `requested.garment_ids`、`resolved.slots`、`combo_id` 可逐项对应

#### Scenario: 8 方位一致
- **WHEN** 生成成功
- **THEN** App 落盘的方位文件名集合与服务端返回的 `images[].angle` 集合完全一致（不多不少 8 个）

#### Scenario: 删除隔离
- **WHEN** 删除一条成品
- **THEN** 仅该记录目录消失，同组合的其他记录目录与服务端审计数据均不受影响

### Requirement: 测试边界须明示
变更的验收说明 MUST 列出无法自动验证的项及其替代做法，MUST NOT 以「测试通过」暗示这些项已被覆盖。

不得自动验证的项（当前认定）：

1. 图片内容是否正确（模特身上是否为所请求的组合）——替代：服务端编号回放 + 人工抽样
2. iOS 系统主动清缓存——替代：手动制造「目录缺图」验证不完整态
3. 磁盘写满——替代：单测注入写失败，验证回滚
4. 真实第三方 API 与 mock 的差异——替代：切换前先跑契约测试并更新契约文档
5. 系统相册选择器交互——替代：UI 测试用预置素材走「已完成录入」状态

#### Scenario: 验收说明
- **WHEN** 提交本变更的验收说明
- **THEN** 含「已自动验证」与「未自动验证 + 替代做法」两段，后者不得为空

### Requirement: 模拟替身照真实环境实现，验收只认真实链路
本变更引入的一切模拟与替身（mock 出图服务、测试相册、灌图入口、自动化点击、夹具取图）MUST 只替换外部依赖，MUST NOT 简化被替代环节的契约、时序或校验：

- mock 服务 MUST 照真实接口的入参、出参、错误码与延迟形态实现；MUST NOT 因「测试方便」返回真实服务不会返回的东西。
- 测试 MUST 走真实用户路径：真实相册面板选图、真实上传、真实服务返回、真实入库。
- MUST NOT 为测试放宽真实约束：缩短真实等待、跳过校验、给 App 加测试专用捷径绕过业务规则。
- 夹具取图、预置沙盒等替代手段 MUST 只作快速回归，MUST NOT 充当「已验收」的依据。

#### Scenario: 替身不简化契约
- **WHEN** 检查 mock 服务的请求/响应与错误分支
- **THEN** 形状与真实接口一致，差异仅限于素材编号参数与可配置延迟

#### Scenario: 不为测试放宽约束
- **WHEN** 发现某用例因真实约束（延迟、校验、权限）而难以通过
- **THEN** MUST 调整用例编排或断言方式，MUST NOT 缩短约束、加旁路或改 App 业务规则

#### Scenario: 验收证据来源受限
- **WHEN** 声明「录入已自动验证」
- **THEN** 依据 MUST 是走真实面板的用例，MUST NOT 是夹具取图或预置沙盒的通过记录

### Requirement: 测试素材先进相册，再走真实导入面板
自动化测试 MUST 以「测试素材真实存在于设备相册」为前提，走**真实**相册面板完成录入，MUST NOT 只靠预置沙盒或夹具取图来充当录入验证。

- 模拟器：用 `xcrun simctl addmedia <udid> <files…>` 把 `test-assets/` 素材加进相册。
- 真机：先用 `xcrun devicectl device copy to --domain-type appDataContainer --domain-identifier com.personal.fitroom.local` 把素材推到 App 容器，再以 `-fitroom.seed-photos` 启动，App 用 `PHPhotoLibrary` 把它们写入专用相册「FitRoom 测试」。**建相册需要相册读写权限**（addOnly 只能写相机胶卷、不能建相册），因此测试构建 MUST 声明读写用途说明并在首次灌图时申请；正式构建 MUST NOT 含此路径，用户手机不应因此多出权限框。
- 灌图入口 MUST 只在调试/测试构建与测试参数下生效，正常构建 MUST NOT 出现该路径；灌入的照片 MUST 可按相册名一次性清理；素材 MUST NOT 打包进 App bundle。

#### Scenario: 模拟器灌相册
- **WHEN** 测试开始前执行 `simctl addmedia`
- **THEN** 模拟器相册中出现可选的测试照片，数量与 `test-assets/` 一致

#### Scenario: 真机灌相册
- **WHEN** App 已装在真机、以 `-fitroom.seed-photos` 启动一次
- **THEN** 相册出现「FitRoom 测试」相册并含测试照片；再次启动不重复灌入

#### Scenario: 容器不存在时不假装成功
- **WHEN** 真机未安装本 App，执行 `devicectl device copy to --domain-type appDataContainer`
- **THEN** 脚本 MUST 以非零退出并明确提示「先装 App」，MUST NOT 报告灌图成功

#### Scenario: 安装状态以容器探测为准
- **WHEN** 脚本需要判断真机上 App 是否已安装
- **THEN** MUST 用 `devicectl device info files --domain-type appDataContainer --domain-identifier <bundle-id>` 能否列出 `Documents`/`Library` 判定，MUST NOT 用 `devicectl device info apps` 的条目数判定（实测该列表对本 App 返回 0 条，但 App 已安装、容器可读）

#### Scenario: 正常构建不可灌
- **WHEN** 以正式构建、无测试参数启动
- **THEN** 没有任何灌相册路径，也读不到容器里的种子目录

#### Scenario: 可清理
- **WHEN** 测试结束或需要重置
- **THEN** 可按「FitRoom 测试」相册名一次性删除灌入的照片，不触碰用户自有照片

### Requirement: 相册一次灌满全量语料，以文件哈希验真
测试相册 MUST 一次性灌入全部单品语料（18 套 × 正/背 2 张 = 36 张），灌完即固定，MUST NOT 在用例间反复重置或重灌：

- 重复执行 `simctl addmedia` 不会新增照片（实测：二次灌入后总数不变），重灌不产生任何效果。
- 模拟器清相册没有官方命令，`erase` 会连带卸载 App 与测试数据，代价大于收益，因此不重置。

实测已确认：`simctl addmedia` 灌入后，相册内的先后顺序由系统按文件时间戳与编号决定，**不按命令行参数顺序**（同批两张 mtime 相同时，编号顺序与参数顺序相反）。因此：

- 测试 MUST NOT 断言「面板第 N 张就是正面图或背面图」。
- 验证「两张都真的从相册进来了」MUST 用文件哈希：把入库后素材目录里的正面、背面两张图的 SHA-256 取出，断言它们都属于相册语料集合、且两者互不相同。模拟器可直接读 App 容器（`xcrun simctl get_app_container <udid> <bundle-id> data`）；真机用 `xcrun devicectl device copy from` 拉出后比对。
- 「选中图是否进了对应方位槽」这一层 MUST 用 L1 单测覆盖（直接喂 `ImportImage` 断言落槽），MUST NOT 依赖相册顺序。

#### Scenario: 哈希证明两张都来自相册
- **WHEN** 用例为正面槽、背面槽各选一张图并完成入库
- **THEN** 入库素材的正面、背面图 SHA-256 均属相册语料集合，且两值不同；衣橱可见、可被选进试穿

#### Scenario: 禁止顺序断言
- **WHEN** 编写该用例断言
- **THEN** MUST NOT 出现「点第一张得到 front」这类依赖相册排序的断言

#### Scenario: 落槽由单测保证
- **WHEN** 需要验证「选中图写进对应方位槽」
- **THEN** 由 L1 单测以 `ImportImage` 直接构造验证，不由 UI 用例承担

#### Scenario: 语料固定不重置
- **WHEN** 连续跑多个录入相关用例
- **THEN** 相册语料在第一次灌满后保持不变，用例 MUST NOT 依赖「跑前清空相册」

### Requirement: 真实相册面板可自动化，录入分两条路径测
录入的 UI 用例 MUST 由「模拟点击」完成：App 内点 `＋` → 选录入项 → 点方位槽 → **在真实相册面板里点一张图** → 回 App 看该槽预览 → 继续 → 完成入库 → 重启回显 → 衣橱可见。

覆盖范围按素材类型分：

- **衣服（正面、背面 2 槽）**：2 槽全部走真实面板，逐槽单选、开两次面板。MUST NOT 用一次多选再分配方位。
- **人像（8 槽）**：真实面板 MUST 覆盖 2 槽——正面 `front` 与右前 45 `fr45`（与正面相邻，顺带验证相邻方位不互相覆盖），其余 6 槽由 L1 单测直接喂 `ImportImage` 验证落槽与完整性校验。

面板是系统出的 UI，元素标识不归 App 代码管，所以实施 MUST 先做一次**可达性实验**：进面板导出元素树，记下照片格子与确认按钮的可访问标识、以及选中后是回填还是需再点确认，并把结果写进验收说明固定使用。定位 MUST 选最稳的路径（如「第一个照片格子」），MUST NOT 依赖某个具体照片的内容或排序。

#### Scenario: 衣服两槽走真实面板
- **WHEN** 自动化在正面槽开面板选一张、在背面槽再开面板选一张
- **THEN** 两个槽位各自显示预览，完成后入库一条衣服素材，重启后仍在

#### Scenario: 人像两槽走真实面板
- **WHEN** 自动化为人像的正面槽、侧面槽各在面板里选一张并完成入库
- **THEN** 该人像入库、8 方位完整度校验按缺项规则生效、重启后仍在

#### Scenario: 人像其余六槽不靠 UI
- **WHEN** 需要验证人像余下 6 个方位的落槽与完整性
- **THEN** 由 L1 单测直接构造 `ImportImage` 覆盖，MUST NOT 为此再开 6 次面板

#### Scenario: 面板不可达不等于功能坏
- **WHEN** 失败仅表现为「测试框架找不到面板元素」，而同设备手工点击可正常选图
- **THEN** 判定为环境/定位问题，先更新定位并重跑，MUST NOT 记为 App 功能缺陷

### Requirement: 面板用例不重试，失败即红
真实相册面板相关用例 MUST 不重试：首次失败即判定为失败并使整体转红。该规则与「真机网络类异常允许重试一次」并存、互不覆盖——网络类重试 MUST 在报告中标明「重试后通过」，面板类 MUST NOT 有任何重试。

#### Scenario: 面板用例首次失败即红
- **WHEN** 真实面板用例在首次执行中失败
- **THEN** 不重试，直接报失败；报告 MUST NOT 出现同一面板用例的第二次尝试

#### Scenario: 与网络重试不混淆
- **WHEN** 同一次运行里既有面板用例失败也有网络类失败
- **THEN** 网络类可按规则重试一次并标记，面板类仍保持不重试

### Requirement: 门禁在测试模拟器，真机冒烟进默认流程
CI 门禁 MUST 跑在上述真实面板用例上，执行设备是测试专用模拟器；真机 MUST 跑同一套的冒烟版，且**进入 `run-autotest.sh` 默认流程**，不是只在验收时手动补跑。

真机相册混有用户照片，冒烟 MUST NOT 断言选中的是正面还是背面，只断言「选中 → 有预览 → 入库成功」。

失败判定顺序：先看是实现问题还是元素定位问题——同类操作手工可完成、只有框架取不到元素，按环境问题处理；App 逻辑或契约不对，才判功能缺陷。

#### Scenario: 门禁跑真面板用例
- **WHEN** `run-autotest.sh` 在测试模拟器上执行
- **THEN** 衣服两槽的真实面板用例必须通过；失败即整体转红

#### Scenario: 默认流程含真机冒烟
- **WHEN** 直接执行 `run-autotest.sh`（不带额外开关）
- **THEN** 真机相册冒烟随默认流程一起跑并给出结果

#### Scenario: 真机冒烟边界
- **WHEN** 真机冒烟选中一张图
- **THEN** 只断言预览非空与入库成功，不断言具体是哪一张

### Requirement: 夹具取图仅作快速回归
「取图注入到夹具」的实现 MAY 保留，但 MUST 只用于 L1 逻辑测试与快速回归，MUST NOT 替代上述真实面板用例作为录入的验收依据。

#### Scenario: 注入不参与验收
- **WHEN** 只跑了夹具取图用例
- **THEN** 不得声称录入流程已验收；必须另有真实面板用例的通过记录

### Requirement: 真机网络依赖与断言边界
真机 UI 测试 MUST NOT 对请求耗时或进度时间点做精确断言（Wi-Fi 抖动不可控，会产出与代码无关的假红）；此类确定性断言 MUST 放在 L1（注入桩）或 L3（服务端规则设定延迟）。真机测试只断言「出现遮罩 → 最终成功或失败」这一类状态结果。

#### Scenario: 禁止时间断言
- **WHEN** 编写真机 UI 断言
- **THEN** MUST NOT 出现「N 秒内进度到 X%」这类断言；只允许断言遮罩出现/消失、最终成功/失败

#### Scenario: 测试期压低延迟
- **WHEN** 真机测试运行
- **THEN** 服务端规则把 `delay_ms` 设成最小（现状 50–80ms），仅在专门验证进度的用例里临时调大

#### Scenario: 偶发失败先判因
- **WHEN** 真机用例失败
- **THEN** 先读诊断日志与 `/api/jobs` 状态，区分「网络不可达/超时」与「客户端或服务端缺陷」；只允许对网络类失败重试一次，重试仍失败须人工判因，MUST NOT 用重试掩盖功能缺陷

#### Scenario: 可选 USB 转发
- **WHEN** Wi-Fi 环境不稳定需要加固
- **THEN** 可用 `iproxy`（`brew install libimobiledevice`）把设备端口转发到 Mac 本机，让 App 访问 `127.0.0.1`，消除 Wi-Fi 依赖；未安装时按现状走局域网

### Requirement: 测试数据隔离
自动化测试 MUST 使用独立的数据目录，MUST NOT 读写用户真实素材与成品目录。

#### Scenario: 跑测试不污染用户数据
- **WHEN** 运行 L1/L2
- **THEN** 使用 `Application Support/FitRoomUITests/`（由 `-fitroom.ui-tests` 参数切换）与独立成品目录，测试结束后按既有约定保留测试数据供验收，但不触碰用户库
