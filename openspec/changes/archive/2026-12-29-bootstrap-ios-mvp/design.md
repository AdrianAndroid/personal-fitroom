# Design

## Context

仓库目前只有 Git 元数据和已初始化的 OpenSpec，没有既有客户端、服务端或部署约束。本机已确认有 Xcode、Swift、Python 和 `uv`；之前的工具检查未发现 Docker CLI，因此实施环境需要安装 Docker Desktop/OrbStack，或改用本机 PostgreSQL 与 Redis。

产品需求见 `proposal.md`，可观察行为见 `specs/`。本设计只解决如何实施。已确认客户端采用 **SwiftUI 原生优先**，不是 React Native/Flutter 一套代码同时覆盖 iOS 与 Android。

核心约束：

1. 2D 试穿输出是图片，3D 换装输出是实时场景，两者不得共享“已生成 3D 衣服”的状态暗示。
2. 单图不能可靠生成可模拟服装，首版只使用经过验证的预置 3D 资产。
3. 体型变化和服装贴合必须在资产阶段一起解决，不能仅靠运行时缩放整件衣服。
4. 照片、身体参数、任务和搭配均属用户私有数据；第三方密钥不能离开服务端。
5. 首版可以先单机、单站姿、少量服装，但 API、资产标识和数据迁移必须支持后续 Android 与更多资产。

## Goals / Non-Goals

**Goals:**

- 在 iOS 真机上打通 Apple 登录、参数化人偶、三槽位换装、换色、多套搭配、截图分享。
- 打通衣服/全身照上传、2D 异步试穿、结果查看与删除，并能在 App 重启后恢复任务。
- 建立可替换的 2D 供应商适配层、服务端鉴权、幂等、限流、费用记录和安全删除。
- 以 OpenAPI、稳定 ID、版本化资产清单和统一坐标规范支撑未来跨端。
- 让本地开发、自动化测试和后续云部署使用同一套接口与对象存储语义。

**Non-Goals:**

- 不实现 SMPL-X 照片拟合、逼真头部、人体扫描或照片自动量体。
- 不实现任意 GLB/OBJ 上传、服装自动重拓扑、真实布料解算、骨骼动画和尺码推荐。
- 不在首版建设公开社区、关注、评论、分享网页或多账号社交关系。
- 不追求 Android 与 iOS 共享 UI；Android 仅保留契约和资产复用目标。
- 不在首版自建 GPU 渲染集群、机器学习训练平台或多区域 active-active 架构。

## Decisions

### D1. 单仓库、原生 iOS 与模块化后端

采用以下逻辑结构；目录可随实施细化，但模块边界应保留：

```text
apps/ios/
  FitRoom.xcodeproj
  FitRoom/                 # App 组合根、资源、Info.plist
  Packages/
    FitRoomDomain/         # 不依赖 SwiftUI/RealityKit 的模型与协议
    FitRoomNetworking/     # OpenAPI 生成代码、认证刷新、API 错误映射
    FitRoomPersistence/    # 会话 Keychain、草稿与缓存
    FitRoomDesignSystem/   # 颜色、字体、按钮、空状态、无障碍组件
    FitRoomAvatarRendering/# RealityKit 场景、手势、截图、资源管理
    FitRoomFeatures/       # 登录、建档、衣橱、2D 试穿、3D 搭配、设置
services/
  api/
    src/fitroom/
      auth/ identities/ avatars/ wardrobe/ tryon/ outfits/
      catalog/ media/ exports/ deletion/ providers/
      db/ storage/ jobs/ security/
    tests/{unit,integration,contract,e2e}
    migrations/
  worker/                  # 可复用 API 镜像，启动异步任务 worker
packages/
  api-contract/openapi.yaml
  asset-manifest/schema.json
  design-tokens/tokens.json
  provenance/              # AI 标识模板与元数据样例
infra/
  local/compose.yaml
  environments/            # 不含明文密钥的部署配置
scripts/
  validate_assets.py
  export_openapi.py
  bootstrap_dev.sh
docs/
  architecture.md
  ios-runbook.md
  privacy-and-data-lifecycle.md
  asset-licensing.md
```

**理由：** SwiftUI + RealityKit 对 iOS 手势、渲染、照片库、Sign in with Apple 和系统分享的集成路径最短；原生模块也有利于控制内存和排查 Metal/RealityKit 问题。

**备选：** Flutter/RN 需要维护 3D 原生桥接；Unity 会使账号、上传、列表和隐私界面变重；WebView/Three.js 不适合作为首版高质量 iOS 体验。这些方案均留到 Android 或 3D 复杂度变化时重新评估。

### D2. FastAPI 模块化单体 + PostgreSQL + Redis 队列 + S3

- Python 3.13、FastAPI、Pydantic v2、SQLAlchemy 2 async、Alembic。
- PostgreSQL 保存用户、资产目录、任务、搭配、用量和删除任务。
- Redis 同时用于 arq 队列、限流计数和短期幂等/锁；持久任务状态必须以 PostgreSQL 为准。
- S3 兼容对象存储保存隔离的原图、洁净图片、结果、导出包和 3D 资产。本地开发使用 MinIO。
- API 与 worker 可从同一代码库构建；首版分别启动进程，不拆微服务。
- 生产环境只允许 API 访问数据库和对象存储写凭证；worker 使用独立最小权限凭证。

**理由：** 异步图片任务、签名上传、供应商适配和账号删除在 Python 生态中实现直接；模块化单体降低早期运维成本。

**备选：** Node.js 同样可行，但团队尚未指定语言；选择 Python 也便于后续接入人体分析或资产批处理。Celery 比 arq 重，首版没有复杂工作流需求。

### D3. 契约优先，客户端生成网络代码

`packages/api-contract/openapi.yaml` 是 API 事实源，使用 `/v1` 前缀。CI 校验 OpenAPI、生成服务端请求模型所需 schema，并生成 iOS Swift 客户端。

主要资源：

```text
POST   /v1/auth/apple
POST   /v1/auth/refresh
POST   /v1/auth/logout
GET    /v1/me
DELETE /v1/me
POST   /v1/me/exports
GET    /v1/me/exports/{export_id}
GET/PUT /v1/me/avatar
GET    /v1/catalog/garments
POST   /v1/media/upload-intents
POST   /v1/media/{media_id}/complete
GET    /v1/wardrobe/items
POST   /v1/wardrobe/items
PATCH/DELETE /v1/wardrobe/items/{item_id}
GET/POST /v1/person-photos
DELETE /v1/person-photos/{photo_id}
GET    /v1/tryon/capabilities
POST/GET /v1/tryon/jobs
GET    /v1/tryon/jobs/{job_id}
POST   /v1/tryon/jobs/{job_id}/cancel
DELETE /v1/tryon/results/{result_id}
GET/POST /v1/outfits
GET/PATCH/DELETE /v1/outfits/{outfit_id}
GET    /v1/outfits/{outfit_id}/download-image
```

约定：

- 所有资源使用稳定 UUID；时间使用 RFC 3339 UTC。
- 错误采用 `application/problem+json`，包含 `code`、`message`、可操作的 `retryable` 和可选字段错误。
- 创建试穿、上传完成、导出等非安全重试接口要求 `Idempotency-Key`；服务端保存请求体指纹和响应。
- 搭配更新使用 `version` 乐观锁；冲突返回当前服务端版本，不静默覆盖其他设备修改。
- 列表使用游标分页；图片 GET 返回短期授权 URL 或由 API 流式授权，绝不返回永久公开地址。
- 本地开发可用明确隔离的 mock Apple 登录，但构建 Release 和生产环境必须禁用。

### D4. 认证、会话与隐私授权

1. iOS 使用 `ASAuthorizationAppleIDProvider` 获取 identity token 和授权 code；服务端验证 Apple JWT 签名、issuer、audience、expiry，并校验 nonce（若客户端使用）。
2. 服务端查询/创建 `users`，发放 15 分钟访问令牌和 30 天轮换刷新令牌。刷新令牌只保存 SHA-256 哈希，iOS 存 Keychain。
3. 刷新令牌轮换检测重放：撤销该会话的令牌族并要求重新登录。退出只撤销当前会话；账号删除撤销全部会话。
4. `privacy_consents` 保存用户、政策版本、适用处理目的、地区、时间和同意文本快照标识；不同意云端照片处理不影响本地 3D。
5. 所有私有资源查询同时带 `id` 与 `user_id`，存储对象 key 使用不可猜测 UUID，且不能仅凭 key 绕过授权。
6. 生产环境执行账号删除时，向 Apple 撤销可用的用户凭证；供应商删除能力单独适配，不假设供应商支持即时删除。

### D5. 参数化人体与服装共用 rig，先做资产 spike

首版不绑定 SMPL/SMPL-X。采用一个具有以下特征的已授权基础女性/男性中性人体之一，或由 Blender 自制/委托制作：

- 干净的基础身体网格和中性站姿；
- 统一 `fitroom_humanoid_v1` 骨骼映射；
- 身高、整体比例、体重和有限围度对应的 blendshape/变形通道；
- 基础肤色和可选发型，但不包含照片级人脸；
- 上衣、下装、鞋可独立显隐。

身高以整体比例和腿部/躯干长度约束实现；体重及体型滑杆只驱动经过美术验证的有限变形。输入范围先限定为身高 140–210 cm、体重 40–200 kg，体型参数为归一化 `[-1, 1]`。这些值是产品输入范围，不是医学测量或真实体型重建。

**关键资产约束：** 每件上衣/下装必须提供与人体相同的体型通道，或提供覆盖声明范围的尺码/变形变体。鞋子只允许与脚部尺寸通道兼容。运行时根据服装 manifest 检查 `rig_version`、`body_model_id`、`body_model_version` 和 `morph_channels`，不能只把整身衣服按身高缩放。

实施前先做一个时间盒不超过 3 个工作日的 spike：在目标 iPhone 上验证“修改体重/腰围时，一件上衣和一条裤子同步变形，无明显穿透且帧率达标”。若现成资产无法满足，则选择自制基础人体与最少三件配套服装；若仍无法达到可接受效果，缩小首版体型滑杆范围，而不是隐藏穿模。

**备选：** SMPL-X 有标准参数和骨骼，但商业许可、服装适配及 iOS 导出仍需单独验证；直接使用扫描人体则无法干净换装，均不作为默认依赖。

### D6. 版本化 3D 资产目录与 USDZ/GLB 双格式

美术源文件保留 Blender/FBX/glTF；iOS 发布产物为 USDZ（必要时配合 Reality 文件），Android/服务端校验保留 GLB。每个资产有不可变版本和 manifest：

```json
{
  "asset_id": "garment_top_001",
  "version": "1.0.0",
  "category": "tops",
  "rig_version": "fitroom_humanoid_v1",
  "body_model": {"id": "basic_neutral", "min": "1.0.0", "max": "1.x"},
  "morph_channels": ["weight", "waist"],
  "anchors": {"root": "hips", "slot": "spine"},
  "colors": [{"id": "black", "value": "#171717"}],
  "ios_url": "assets/garment_top_001-1.0.0.usdz",
  "gltf_url": "assets/garment_top_001-1.0.0.glb",
  "sha256": {"ios": "...", "gltf": "..."},
  "bytes": {"ios": 0},
  "license_id": "license_001",
  "status": "active"
}
```

统一规范：

- 单位米，Root 位于脚底地面，`+Y` 向上，人脸/正面朝 `+Z`。
- 相机默认位于 `+Z` 看向人物；不允许各资产自行改变根节点朝向和缩放。
- 骨骼名称通过映射表转换；资产不得包含第三方脚本、动画事件或可执行代码。
- 纹理首版不超过 2K；单部件 iOS 资产目标不超过 8 MiB，首版基础包目标不超过 50 MiB。
- 资产上传/发布前运行结构、朝向、单位、骨骼、通道、hash、商业许可和离线渲染截图校验。
- 已发布版本不可覆盖；下架只改变目录状态，旧搭配仍引用原版本。确实无法继续提供时再走兼容迁移。

### D7. iOS 渲染状态与搭配恢复

- `StudioViewModel` 持有当前 `AvatarParameters`、三个槽位的 `AssetReference`、颜色、相机状态、加载状态和保存状态。
- RealityKit 场景只负责渲染和手势；领域状态不依赖 `Entity`，便于单元测试。
- 资产优先随 App 打包首版三件，后续通过目录按需下载到 Caches/Application Support，并校验 SHA-256。
- 换装采用“加载完成后原子替换”：新实体校验并准备好后再移除旧实体，失败则保留旧穿着并提示。
- 相机使用围绕人物的轨道手势，限制距离、俯仰和缩放；重置只改相机，不触发搭配保存。
- 搭配自动保存采用 700 ms debounce 和串行保存队列。每次修改增加本地 revision；保存成功记录服务端 `version`。失败时把完整草稿原子写入本地 JSON，显示“未同步”，网络恢复后手动/自动重试。
- 多设备冲突返回 409 时让用户选择保留当前或载入服务端版本；首版不做字段级合并。
- 截图使用 RealityKit 渲染结果与 SwiftUI 叠加层合成，隐藏调试控件；保存相册与系统分享走不同权限路径。
- 首版只提供一个站姿。禁止把 2D 结果图作为纹理贴到 3D 人偶上并描述为 3D 服装。

### D8. 图片上传、处理与生命周期

上传流程：

1. 客户端请求上传 intent，声明用途、字节数、MIME 和图片 hash。
2. 服务端校验用户、用途、大小和配额，在隔离区创建 `media_assets`，返回短时 PUT URL。
3. 客户端直接上传对象存储，不经过 API 转发大文件。
4. 客户端调用 complete；worker 从隔离区读取，使用图片解码库验证实际格式、帧数、尺寸和像素上限，剥离不必要 EXIF，生成洁净原图、缩略图和抠图。
5. 处理成功后才允许用于试穿；不合格对象隔离并按短期策略删除。

限制：JPEG/PNG/WebP，文件 ≤12 MiB，最长边 ≤8192，总像素上限 5000 万；客户端将 HEIC 转为 JPEG。供应商更严格的限制在 `tryon/capabilities` 中返回，并在提交前再次校验。

保留策略（写入隐私说明后才能生效）：

- 用户原图、主动保存的 2D 结果和 3D 搭配：保留到用户删除或账号删除。
- 上传隔离区和处理临时文件：任务终态后 24 小时内清理。
- 导出包：24 小时后删除。
- 安全/计费审计：只保留必要任务 ID、供应商任务 ID、用量、错误类别和时间，不保存签名 URL；具体期限按财务与合规要求配置。
- 加密备份采用 30 天滚动过期；账号删除立即撤销访问并删除在线对象，备份随滚动周期清除。隐私文案必须如实披露该延迟。

### D9. 2D 试穿状态机与供应商适配器

状态：

```text
queued → submitting → processing → succeeded
                     ↘ failed / cancelled / unknown
queued/submitting → cancelling → cancelled（仅供应商允许时）
```

`TryonProvider` 接口至少包含：

- `capabilities()`：类别、图片限制、地区、是否支持取消/结果查询；
- `submit()`：幂等请求键、人物图、衣服图、类别和参数；
- `get()`：标准化状态、错误、供应商任务 ID 和用量；
- `cancel()`（可选）；
- `fetch_result()` 或校验供应商回调；
- `delete_user_data()`（可选，但必须在能力中声明）。

首版提供：

1. `mock`：本地确定性图片，仅 dev/test，可模拟成功、审核失败、限流和未知状态。
2. 一个真实供应商适配器：在供应商评估后选择，不把阿里云、腾讯云、FASHN 等名称当作已验证可用。上线前必须用真实账号验证服装类别、区域、图片约束、回调/查询、计费和数据保留条款。

可靠性规则：

- 创建任务前完成用户授权、属主、类别、内容和额度检查。
- `tryon_jobs` 保存幂等键、请求指纹、供应商、供应商任务 ID、状态、尝试次数、费用元数据和下次轮询时间。
- worker 使用数据库行锁/任务租约，避免 API 与多个 worker 重复提交。
- 网络超时且供应商任务 ID 未知时进入 `unknown`，先按本地请求记录和供应商对账能力查询，不得直接以同一付费请求重新提交。
- 对 429/5xx 使用指数退避和抖动；只对明确可重试错误自动重试，并设置最大次数。
- 轮询间隔逐步增加，任务超过供应商/配置期限后标记失败或待核对。
- 供应商回调必须验证签名、时间戳和重放；没有回调时使用 worker 轮询。
- 结果先下载到隔离区，校验 MIME、解码、大小和安全检查，再合成可见 AI 标识并移动到私有结果区。
- 用户级并发、每分钟/每日额度和全局供应商预算在调用前检查；达到上限不提交供应商。
- 记录请求用量和实际账单对账字段；首版不向用户售卖积分，只设置开发期硬上限。

### D10. 内容安全、AI 标识与隐私

- 用户提交时确认拥有照片和衣服图片的合法权利；首版不要求上传身份证明。
- 输入和输出审核可由供应商能力或独立审核适配器完成；若供应商不提供输出审核，则上线前必须接入独立审核，不能仅依赖客户端。
- 审核不通过时不展示、不分享违规结果；隔离对象按策略删除，审计日志不记录图片内容或完整 URL。
- 2D 结果在服务端生成像素级可见“AI 生成 / AI 试穿”标识，位置在角落且不易裁掉；同时写入应用元数据和 `ai_generated=true` 数据库字段。C2PA/隐式标识作为增强，上线地区如有强制规定则必须补齐。
- 3D 实时截图只表示参数化模型场景，不添加“真实试穿”文案；可添加 App 水印。
- 日志、Sentry/崩溃上报和分析事件不得包含原图、base64、访问令牌、签名 URL 或精确身体参数；只记录错误类别和资源 ID。
- App `Info.plist` 提供相册使用说明；仅添加图片时使用 `NSPhotoLibraryAddUsageDescription`，读取时使用 `NSPhotoLibraryUsageDescription`。优先使用 PHPicker，减少完整相册权限需求。

### D11. 数据模型与关键约束

| 表 | 关键字段/约束 |
|---|---|
| `users` | `id`、Apple subject 唯一索引、状态、创建/删除时间 |
| `auth_sessions` | 用户、刷新令牌 hash、设备、过期/撤销时间、令牌族 |
| `privacy_consents` | 用户、政策版本、目的、地区、时间、撤回时间 |
| `avatar_profiles` | 用户唯一、参数 JSONB、schema/model 版本、乐观锁 |
| `garment_assets` | asset ID + version 唯一、类别、manifest JSONB、状态、许可 |
| `media_assets` | 属主、用途、对象 key、hash、状态、尺寸、EXIF 清理状态 |
| `wardrobe_items` | 用户、衣服 media ID、类别、名称、抠图 media ID、删除时间 |
| `person_photos` | 用户、media ID、状态、是否最近使用、删除时间 |
| `tryon_jobs` | 用户、人物照、衣服、幂等键、状态、供应商、错误、用量、时间 |
| `tryon_results` | job 唯一、结果 media ID、AI 标识版本、审核状态、删除时间 |
| `outfits` | 用户、名称、avatar 版本、颜色/资产引用 JSONB、相机 JSONB、version |
| `data_exports` | 用户、状态、对象 key、过期时间、错误 |
| `deletion_requests` | 用户/对象范围、状态、重试次数、供应商删除状态 |
| `provider_usage` | job、供应商、请求/计费数量、金额币种可选、发生时间 |

所有用户私有表建立 `(user_id, id)` 查询约束或通过 repository 强制注入属主。外键删除策略以“禁止误删历史审计 + 显式匿名化”为主，不依赖数据库级联把计费证据静默删掉。迁移采用 expand-contract：先加表/可空字段，再双写/回填，最后在后续版本删除旧字段。

### D12. 测试、可观测性与交付门槛

测试分层：

- **Swift 单元测试：** 参数校验、槽位互斥、颜色编码、幂等草稿、任务状态映射、搭配版本冲突、相机边界。
- **RealityKit 资产测试：** manifest 解码、hash、兼容判断、换装原子失败；使用 fixture USDZ/渲染快照验证默认搭配。
- **API 单元/集成测试：** 鉴权、跨用户 404/403、同意门槛、上传限制、幂等冲突、配额、状态机、删除和导出。
- **供应商契约测试：** 用录制/标准化 fixture 覆盖成功、审核、限流、5xx、超时和未知任务；录制内容不得含真实用户照片。
- **OpenAPI 契约 CI：** 破坏性变更检查、生成客户端编译、请求/响应示例校验。
- **端到端：** 一个 API 流程完成登录→建档→上传→mock 试穿→结果→删除；一个 iOS UI 流程完成建档→换装→保存→重启恢复→截图权限取消。
- **安全测试：** 越权读取他人对象、过期签名 URL、伪造 Apple JWT/供应商回调、恶意图片、重放和超大文件。
- **真机验收：** 至少一台 Face ID iPhone 和一台较低性能目标设备；验证内存警告、中断、后台任务恢复、相册拒绝和弱网。

基线观测：结构化 JSON 日志、请求 ID、任务 ID、指标（请求延迟、任务成功率/时长、供应商错误与用量、队列积压、删除失败）、关键告警（队列停滞、未知任务、预算接近上限、删除重试失败）。不记录敏感内容。

## Risks / Trade-offs

- **体型变形与服装穿透** → 资产 spike 先行；要求共同 morph 通道和自动多角度截图检查，必要时缩小参数范围或提供尺码变体。
- **真实供应商效果/API 不稳定** → 适配器、mock、能力接口和未知状态对账；在真实账号评估前不承诺固定供应商或效果。
- **照片隐私与合规成本** → 明示同意、最小权限、私有对象、保留期限、删除任务和供应商 DPA；未完成隐私审查不得上传真实用户照片到生产。
- **Apple 账号/签名配置阻塞真机** → 尽早准备开发者账号和 Bundle ID；模拟器负责 UI，登录与内购无关的 entitlements 尽早真机验证。
- **RealityKit 内存和包体增长** → 首版少量资产、2K 纹理、按需下载、资源回收和真机性能预算；设置内存警告测试。
- **自动保存冲突与丢改动** → 本地持久草稿、revision、服务端 version 和 409 处理；弱网测试通过前不显示“已保存”。
- **异步任务重复扣费** → 幂等键、数据库唯一约束、任务租约、供应商任务 ID 和 unknown 对账；禁止超时后盲目重新提交。
- **删除不彻底（对象、备份、供应商）** → 删除清单、重试任务、供应商能力声明和备份过期策略；无法立即删除时如实展示状态。
- **原生优先导致 Android 重复开发** → 复用 API、OpenAPI、设计 token、资产规范和测试向量；不提前引入 KMP/RN 增加首版复杂度。
- **AI 标识被裁掉或元数据丢失** → 服务端把可见标识烧入结果，保留来源元数据；分享前再次合成，不依赖用户可关闭的客户端角标。

## Migration Plan

这是首次发布，无生产数据迁移；按以下顺序建立可回滚环境：

1. 建立本地 PostgreSQL/Redis/MinIO，执行 Alembic 初始迁移和桶初始化。
2. 发布只读资产目录与首版 USDZ/GLB，记录 hash 和许可。
3. 部署 API/worker 到 staging，配置 Apple、对象存储、供应商和预算密钥；运行契约与安全测试。
4. 通过 TestFlight 验证真机登录、照片、3D、后台恢复和删除流程。
5. 生产采用向后兼容的 `/v1` 和 expand-contract 迁移；先启用 mock/内部测试，再通过 `TRYON_2D_ENABLED` 和用户白名单开放真实生成。
6. 回滚时保留新增表和对象，不执行破坏性 downgrade；关闭试穿 feature flag、停止 worker 对新任务的领取，并回退 API/iOS 兼容版本。已发布资产版本不可覆盖。

上线门槛：真实供应商契约与内容审核验证通过、隐私政策/授权文本和 DPA 完成审查、模型与服装许可归档、账号删除可操作、AI 标识验证通过、备份恢复演练通过。

## Open Questions

- 真实 2D 试穿供应商及其服装类别、区域、计费、回调和数据保留条款；可在实施供应商适配任务前确定，不改变适配器和数据模型。
- 基础人体最终采用自制、商用现成模型还是经许可的 SMPL-X；由资产 spike、授权费用和变形效果决定，但必须满足本设计的 rig/morph 契约。
- 首发地区与隐私政策适用法域；会影响同意文案、AI 隐式标识和供应商选择，不改变当前隐私与删除架构。
