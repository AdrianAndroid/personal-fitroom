# Proposal

## Why

`asset-bootstrap` 已经解决了「仓库不存大文件、按清单从 Release 拉取」，但它把「能联网」当成了前提。现实约束是：

- 本机 `github.com` 直连 100% 超时，只能走加速镜像或代理，148 MB 的写真模型在镜像上约 170 KB/s，一次要十几分钟。
- 直连判定失败要等 3×10 秒超时重试，每个文件都白等 30 秒；小文件下载里大头就是这段空等。
- 一旦镜像被封、代理挂掉或彻底断网，148 MB 拿不到，构建会被 `--check` 拦死，而此时没有任何离线补救手段。
- 构建期自动下载（`FETCH_ASSETS_ON_BUILD=1`）在断网时会让 Xcode 长时间无输出地挂着，使用者以为卡死。

一句话：**只要这台机器下载过一次，就不该再依赖网络。** 现在缺的正是这个「下载过就留在本地」的层。

## What Changes

- `scripts/fetch-assets.sh` 增加**本地缓存** `~/.cache/fitroom-assets/`：下载成功即入库，安装时先查缓存，命中直接复制，零网络。
- 增加**通道记忆**：记住上次成功的通道（直连/某镜像/系统代理），下次优先尝试，消除每次 30 秒空转。
- 增加**离线来源** `--offline-dir <目录>`：从 U 盘、局域网共享或同事机器取文件，仍然强制校验 SHA-256。
- 增加**导出** `--export <目录>`：把已就绪资产复制出去，形成「一台机器下一次，其余机器离线拷」。
- 增加 `--cache-dir`、`--no-cache`、`--cache-list`，以及 `ASSET_CONNECT_TIMEOUT`、`ASSET_MAX_TIME` 两个超时开关。
- 直连超时从 10 秒降到 5 秒，`--retry` 由 2 降到 1，单通道加 `--max-time` 上限，避免任何一步无限等待。
- 全通道失败时的提示补上离线方案与缓存状态，不再只有「手动下载」一条路。

默认行为不变：构建期仍然只跑 `--check`，不会联网。

## Capabilities

### Modified Capabilities

- `asset-distribution`: 在既有「清单 + 拉取」之上增加本地缓存、通道记忆、离线导入与导出，使资产获取在网络不可用时仍有退路。

## Impact

- 受影响代码：`scripts/fetch-assets.sh`（主要）、`apps/ios/project.yml`（构建脚注文案）、`README.md`、`apps/ios/README.md`。
- 磁盘：缓存每版本约 148 MB（写真模型），可 `--no-cache` 跳过或 `--cache-dir` 挪到外置盘。
- 兼容性：macOS 自带 bash 3.2，脚本不得使用 bash 4 语法。
- 无破坏性变更：既有命令与参数语义保持不变。
