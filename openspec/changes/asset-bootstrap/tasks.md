# Tasks

## 1. 清单与脚本

- [x] 1.1 创建 `assets/manifest.json`，登记 usdz 为必需资产，fbx/glb/stl/zip/mp4/gif 为可选资产，填入实测 `bytes` 与 `sha256`。
- [x] 1.2 实现 `scripts/fetch-assets.sh`：解析清单、快检大小、下载到 `.part`、SHA-256 校验后落位。
- [x] 1.3 实现多通道回退：规范 URL 直连 → `gh-proxy.com` / `ghproxy.net` / `ghfast.top` 前缀 → `scutil --proxy` 或环境变量代理。
- [x] 1.4 实现 `--check` / `--list` / `--force` / `--all` / `--only` / `--quiet` 参数与中文提示。

## 2. 仓库与构建集成

- [x] 2.1 `.gitignore` 增加 `apps/ios/FitRoom/Resources/Avatar/*.usdz` 等大文件规则。
- [x] 2.2 `apps/ios/project.yml` 增加 preBuildScript，构建前跑 `--check`，支持 `FETCH_ASSETS_ON_BUILD=1` 自动拉取。
- [x] 2.3 重新生成 Xcode 工程并确认脚本阶段进入 Build Phases。

## 3. App 运行时

- [x] 3.1 `RealisticAvatarStore` 增加 Application Support/Avatar 兜底查找。
- [x] 3.2 增加显式缺失状态（`.loaded` / `.missing`），供界面提示使用。

## 4. 文档与验证

- [x] 4.1 `README.md` 增加「首次克隆后怎么拿到大资产」小节，说明命令、镜像、代理与校验。
- [x] 4.2 在干净副本上验证 `--list`、`--check`（缺失态）、`--check`（就绪态）、单文件拉取全流程。
- [x] 4.3 验证构建期拦截：删掉资产后构建应中断并给出正确提示。

## 5. 工具与清单维护

- [x] 5.1 新增 `scripts/bootstrap-tools.sh`，把 XcodeGen 下到 `tools/xcodegen/`，避免依赖 brew 写系统目录。
- [x] 5.2 新增 `scripts/generate-project.sh`，一条命令完成 bootstrap + generate。
- [x] 5.3 `fetch-assets.sh` 增加 `--update-digests`，按本地文件回填 `bytes` / `sha256` 并清空 `sha256Variants`。
- [x] 5.4 `.gitignore` 忽略 `tools/xcodegen/`；README 运行步骤改用 `generate-project.sh`。
