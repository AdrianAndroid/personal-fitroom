# Spec Delta

## Purpose

以清单驱动的方式分发大体积 3D 资产：仓库只保存清单与脚本，二进制托管在 GitHub Release，本地缺文件时给出明确、可执行的指引。

## ADDED Requirements

### Requirement: 资产清单

系统 SHALL 提供 `assets/manifest.json`，为每个大体积资产声明 `id`、`file`、`url`、`bytes`、`sha256`、`dest`、`required` 字段。`dest` MUST 为相对仓库根目录的路径。

#### Scenario: 清单可被脚本读取

- **WHEN** 脚本读取 `assets/manifest.json`
- **THEN** 能得到全部资产的字段，并对 `required` 缺省值按 `false` 处理

#### Scenario: 资产更新

- **WHEN** Release 上的资产被替换
- **THEN** 清单里的 `sha256` 与 `bytes` 必须同步更新，否则校验失败并报错

### Requirement: 资产拉取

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

脚本 SHALL 支持 `--check` 模式：只检查不下载，逐项报告「已就绪 / 缺失 / 大小不符 / 校验失败」，存在问题时 MUST 以非零码退出。

#### Scenario: 缺文件时体检

- **WHEN** 执行 `./scripts/fetch-assets.sh --check` 且必需的 usdz 不存在
- **THEN** 输出缺失项与拉取命令提示，退出码非零

#### Scenario: 全部就绪时体检

- **WHEN** 所有必需资产存在且大小正确
- **THEN** 输出就绪摘要，退出码为 0

### Requirement: 构建期拦截

Xcode 构建 SHALL 在编译前执行资产体检，必需资产缺失时 MUST 打印中文提示并中断构建，避免产出缺资产的包。

#### Scenario: 缺资产构建

- **WHEN** 未拉取 usdz 就执行构建
- **THEN** 构建失败并提示执行 `./scripts/fetch-assets.sh`

#### Scenario: 设置自动拉取

- **WHEN** 构建环境中设置 `FETCH_ASSETS_ON_BUILD=1`
- **THEN** 构建脚本先自动拉取资产，再继续编译

### Requirement: 运行时缺失提示

App SHALL 在写真模型缺失时回退到程序化人偶，并暴露明确的缺失状态供界面提示，不得静默失败。

#### Scenario: 模型不存在

- **WHEN** Bundle 与 Application Support 下都找不到写真模型
- **THEN** 加载结果为缺失状态，界面显示「写真模型未安装」提示，场景继续可用
