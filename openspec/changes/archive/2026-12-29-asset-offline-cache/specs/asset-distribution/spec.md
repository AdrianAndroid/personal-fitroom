# Spec Delta

## Purpose

在「清单 + Release 拉取」之上补齐离线能力：下载过一次的机器不再依赖网络，断网环境可通过本地缓存或离线目录获得资产；所有路径都必须经过 SHA-256 校验。

## ADDED Requirements

### Requirement: 本地缓存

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

系统 SHALL 记录最近一次成功下载所使用通道的标识，并在后续下载时将其排在候选首位。

若记忆通道本次失败，系统 MUST 继续尝试其余通道；全部失败时 MUST 清除记忆。

#### Scenario: 复用成功通道

- **WHEN** 上次通过某个加速镜像下载成功，且该镜像本次可用
- **THEN** 脚本首先尝试该镜像，不再先等待直连超时

#### Scenario: 记忆失效

- **WHEN** 记忆通道本次不可用而其他通道成功
- **THEN** 记忆更新为新成功的通道

### Requirement: 离线目录

系统 SHALL 支持 `--offline-dir <目录>`，从指定目录按资产原文件名取件。

从离线目录复制的文件 MUST 重新校验 SHA-256；校验不通过 MUST 丢弃该副本并继续尝试后续来源。

#### Scenario: 断网导入

- **WHEN** 网络不可用，且 `--offline-dir` 指向的目录内存在摘要正确的同名文件
- **THEN** 脚本完成落位并返回成功，退出码为 0

#### Scenario: 离线文件被篡改

- **WHEN** 离线目录内同名文件摘要与清单不符
- **THEN** 脚本不使用该文件，输出警告并继续其他来源

### Requirement: 资产导出

系统 SHALL 支持 `--export <目录>`，将当前已就绪的资产按原始文件名复制到目标目录，供离线分发。

#### Scenario: 导出备分发

- **WHEN** 本地资产齐全并执行 `--export /Volumes/U盘`
- **THEN** 目标目录出现同名资产文件，可被另一台机器的 `--offline-dir` 直接使用

### Requirement: 超时边界

网络请求 MUST 具备建连超时与总时长上限，任一超时 MUST 视为该通道失败并回退到下一通道。

建连超时与总时长上限 MUST 可通过 `ASSET_CONNECT_TIMEOUT`、`ASSET_MAX_TIME` 调整。

#### Scenario: 低速连接不悬挂

- **WHEN** 某通道建立连接后速率长期低于阈值
- **THEN** 脚本放弃该通道并切换下一通道，构建不会无限等待

## MODIFIED Requirements

### Requirement: 缺失提示

当所有来源（缓存、离线目录、网络通道）均失败时，系统 MUST 输出：资产名、期望摘要前缀、手动下载地址、目标落盘绝对路径，以及缓存目录位置与离线用法提示。

#### Scenario: 全部失败

- **WHEN** 某必需资产在所有来源均未取到
- **THEN** 脚本以非零退出码结束，并在 stderr 给出可执行的中文指引
