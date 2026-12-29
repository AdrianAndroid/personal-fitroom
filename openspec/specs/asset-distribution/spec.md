# 规格：asset-distribution

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`asset-bootstrap`, `asset-offline-cache`；原始增量保留在各变更目录的 `specs/` 中。

## Purpose
<!-- source: asset-offline-cache -->
在「清单 + Release 拉取」之上补齐离线能力：下载过一次的机器不再依赖网络，断网环境可通过本地缓存或离线目录获得资产；所有路径都必须经过 SHA-256 校验。

## Requirements

### Requirement: 资产清单
<!-- source: asset-bootstrap -->

系统 SHALL 提供 `assets/manifest.json`，为每个大体积资产声明 `id`、`file`、`url`、`bytes`、`sha256`、`dest`、`required` 字段。`dest` MUST 为相对仓库根目录的路径。

#### Scenario: 清单可被脚本读取

- **WHEN** 脚本读取 `assets/manifest.json`
- **THEN** 能得到全部资产的字段，并对 `required` 缺省值按 `false` 处理

#### Scenario: 资产更新

- **WHEN** Release 上的资产被替换
- **THEN** 清单里的 `sha256` 与 `bytes` 必须同步更新，否则校验失败并报错

### Requirement: 资产拉取
<!-- source: asset-bootstrap -->

系统 SHALL 提供 `scripts/fetch-assets.sh`，按清单下载缺失或不完整的资产，下载完成后 MUST 校验 SHA-256，校验不通过 MUST 删除该文件并返回非零退出码。

下载 MUST 支持多通道回退：规范 URL 直连、GitHub 加速镜像前缀、系统代理。单通道在限定时间内速率过低时 MUST 自动切换到下一通道。

#### Scenario: 首次拉取

- **WHEN** 在干净克隆上执行 `./scripts/fetch-assets.sh`
- **THEN** 只下载 `required` 为真的资产到各自 `dest`，且每个文件校验通过

#### Scenario: 校验失败

- **WHEN** 下载得到的文件 SHA-256 与清单不符
- **THEN** 脚本删除该文件、打印期望值与实测值、以非零码退出

#### Scenario: 断点续传

- **WHEN** 下载中断后再次执行
- **THEN** 脚本从已有 `.part` 文件继续，而不是从头开始

### Requirement: 资产体检
<!-- source: asset-bootstrap -->

脚本 SHALL 支持 `--check` 模式：只检查不下载，逐项报告「已就绪 / 缺失 / 大小不符 / 校验失败」，存在问题时 MUST 以非零码退出。

#### Scenario: 缺文件时体检

- **WHEN** 执行 `./scripts/fetch-assets.sh --check` 且必需的 usdz 不存在
- **THEN** 输出缺失项与拉取命令提示，退出码非零

#### Scenario: 全部就绪时体检

- **WHEN** 所有必需资产存在且大小正确
- **THEN** 输出就绪摘要，退出码为 0

### Requirement: 构建期拦截
<!-- source: asset-bootstrap -->

Xcode 构建 SHALL 在编译前执行资产体检，必需资产缺失时 MUST 打印中文提示并中断构建，避免产出缺资产的包。

#### Scenario: 缺资产构建

- **WHEN** 未拉取 usdz 就执行构建
- **THEN** 构建失败并提示执行 `./scripts/fetch-assets.sh`

#### Scenario: 设置自动拉取

- **WHEN** 构建环境中设置 `FETCH_ASSETS_ON_BUILD=1`
- **THEN** 构建脚本先自动拉取资产，再继续编译

### Requirement: 运行时缺失提示
<!-- source: asset-bootstrap -->

App SHALL 在写真模型缺失时回退到程序化人偶，并暴露明确的缺失状态供界面提示，不得静默失败。

#### Scenario: 模型不存在

- **WHEN** Bundle 与 Application Support 下都找不到写真模型
- **THEN** 加载结果为缺失状态，界面显示「写真模型未安装」提示，场景继续可用

### Requirement: 本地缓存
<!-- source: asset-offline-cache -->

系统 SHALL 在联网下载并校验成功后把资产写入本地缓存目录，默认 `~/.cache/fitroom-assets`，文件名 MUST 包含该资产 sha256 的前 12 位。

缓存目录 MUST 可通过 `ASSET_CACHE_DIR` 环境变量或 `--cache-dir` 参数覆盖。

#### Scenario: 下载后入缓存

- **WHEN** 某资产经网络下载并通过 SHA-256 校验
- **THEN** 缓存目录下出现以该资产摘要前缀命名的副本

#### Scenario: 缓存命中不联网

- **WHEN** 工作区缺少该资产且缓存中存在摘要匹配的副本
- **THEN** 脚本直接从缓存复制落位并再次校验，不发起任何网络请求

#### Scenario: 关闭缓存

- **WHEN** 使用 `--no-cache`
- **THEN** 脚本既不读缓存也不写缓存

### Requirement: 通道记忆
<!-- source: asset-offline-cache -->

系统 SHALL 记录最近一次成功下载所使用通道的标识，并在后续下载时将其排在候选首位。

若记忆通道本次失败，系统 MUST 继续尝试其余通道；全部失败时 MUST 清除记忆。

#### Scenario: 复用成功通道

- **WHEN** 上次通过某个加速镜像下载成功，且该镜像本次可用
- **THEN** 脚本首先尝试该镜像，不再先等待直连超时

#### Scenario: 记忆失效

- **WHEN** 记忆通道本次不可用而其他通道成功
- **THEN** 记忆更新为新成功的通道

### Requirement: 离线目录
<!-- source: asset-offline-cache -->

系统 SHALL 支持 `--offline-dir <目录>`，从指定目录按资产原文件名取件。

从离线目录复制的文件 MUST 重新校验 SHA-256；校验不通过 MUST 丢弃该副本并继续尝试后续来源。

#### Scenario: 断网导入

- **WHEN** 网络不可用，且 `--offline-dir` 指向的目录内存在摘要正确的同名文件
- **THEN** 脚本完成落位并返回成功，退出码为 0

#### Scenario: 离线文件被篡改

- **WHEN** 离线目录内同名文件摘要与清单不符
- **THEN** 脚本不使用该文件，输出警告并继续其他来源

### Requirement: 资产导出
<!-- source: asset-offline-cache -->

系统 SHALL 支持 `--export <目录>`，将当前已就绪的资产按原始文件名复制到目标目录，供离线分发。

#### Scenario: 导出备分发

- **WHEN** 本地资产齐全并执行 `--export /Volumes/U盘`
- **THEN** 目标目录出现同名资产文件，可被另一台机器的 `--offline-dir` 直接使用

### Requirement: 超时边界
<!-- source: asset-offline-cache -->

网络请求 MUST 具备建连超时与总时长上限，任一超时 MUST 视为该通道失败并回退到下一通道。

建连超时与总时长上限 MUST 可通过 `ASSET_CONNECT_TIMEOUT`、`ASSET_MAX_TIME` 调整。

#### Scenario: 低速连接不悬挂

- **WHEN** 某通道建立连接后速率长期低于阈值
- **THEN** 脚本放弃该通道并切换下一通道，构建不会无限等待

### Requirement: 缺失提示
<!-- source: asset-offline-cache -->

当所有来源（缓存、离线目录、网络通道）均失败时，系统 MUST 输出：资产名、期望摘要前缀、手动下载地址、目标落盘绝对路径，以及缓存目录位置与离线用法提示。

#### Scenario: 全部失败

- **WHEN** 某必需资产在所有来源均未取到
- **THEN** 脚本以非零退出码结束，并在 stderr 给出可执行的中文指引

## 合并时的覆盖与移除记录

- 覆盖章节：`Purpose`（asset-offline-cache 覆盖 asset-bootstrap）
