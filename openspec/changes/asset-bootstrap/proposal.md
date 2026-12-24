# Proposal

## Why

写真数字人 `hunyuan-v36-2m.usdz` 单个文件 148 MB，超过 GitHub 单文件 100 MB 硬限制，也无法随仓库分发。它目前只存在于本机工作区，clone 仓库的人拿不到，App 启动时 `Entity.load` 静默返回 nil，自动退化成程序化人偶 —— 现象是「明明写了写真模型，跑起来却是个粗糙小人」，排查成本高。

同时仓库里还有 fbx 163 MB、glb 64 MB、stl 95 MB、obj-zip 50 MB 等一批只在建模时用一次的大文件，不该进版本库。

需要一套「清单 + 拉取脚本」机制：仓库只存几十 KB 的清单和脚本，二进制全部托管在 GitHub Release，缺失时脚本给出明确的中文下载指引，并在构建阶段提前拦住，而不是等运行起来才发现是空场景。

## What Changes

- 新增 `assets/manifest.json`：以清单形式声明每个大体积资产的文件名、Release 直链、字节数、SHA-256、落盘相对路径、是否必需。
- 新增 `scripts/fetch-assets.sh`：按清单拉取并校验，支持 `--check`（只体检不下载）、`--list`、`--force`、`--all`、`--only`；下载通道按「直连 → GitHub 加速镜像 → 系统代理」三级回退，慢速自动放弃。
- `.gitignore` 增加 `apps/ios/FitRoom/Resources/Avatar/*.usdz` 规则，切断误提交。
- `apps/ios/project.yml` 增加 preBuildScript：构建前跑 `--check`，缺失时打印中文指引并以非零码中断构建。
- `RealisticAvatarStore` 增加 Documents 目录兜底加载与显式缺失状态，为将来「App 内首次启动下载」留好接缝。
- `README.md` 增加「首次克隆后怎么拿到大资产」一节。

## Capabilities

### New Capabilities

- `asset-distribution`: 大体积 3D 资产的清单声明、按需拉取、完整性校验、缺失提示与构建期拦截。

### Modified Capabilities

无。

## Impact

- 只影响本地开发与构建流程；App 运行时行为不变（缺资产时仍回退程序化人偶，只是提示更明确）。
- 依赖 `curl`、`shasum` 或 `sha256sum`、`python3`，macOS 与主流 Linux 均自带。
- 依赖 GitHub Release `v0.1.0` 保持公开可访问；资产替换后必须同步更新清单里的 `sha256` 与 `bytes`，否则校验会失败。
- 不引入 Git LFS，不新增第三方依赖，不改变 App Store 打包方式。
