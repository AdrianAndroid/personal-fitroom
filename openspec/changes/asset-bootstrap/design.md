# Design

## 为什么不用 Git LFS

| 方案 | 单文件上限 | 免费额度 | 代价 |
|---|---|---|---|
| 直接提交 | 100 MB（超了直接被拒） | — | 148 MB 根本提交不上去 |
| Git LFS | 2 GB / 文件 | 1 GB 存储 + 1 GB/月流量 | 148 MB 一次 clone + 一次 pull 就吃掉 1/3 存储、超额按 $5/50GB 计费；没装 lfs 的人拿到的是指针文件；历史里删不掉，永久占额 |
| GitHub Release | 2 GB / 资产 | 不计入仓库体积，不限流量 | 没有版本控制，靠清单里的 sha256 保证可追溯 |
| 外部对象存储 | 取决于服务商 | 通常收费 | 多一个依赖、多一套密钥 |

Release 的「不计入仓库体积、不限下载流量」是决定性的：148 MB × N 次 clone 不会把仓库撑大，也不会消耗 LFS 配额。代价是不受 git 版本管理，用清单里的 `sha256` + `bytes` 补上可追溯性。

## 为什么构建期只 check、不自动下载

让 preBuildScript 自动拉 148 MB 有三个问题：首次构建莫名其妙卡几分钟；Xcode 15+ 的 User Script Sandboxing 默认禁止脚本联网，需要显式关掉；CI 上会变成隐式网络依赖，失败原因难查。

所以构建脚本只做体检：文件在就放行，不在就打印下载命令并中断。下载是开发者的显式动作，耗时和结果都可预期。

需要全自动时给一个开关：`FETCH_ASSETS_ON_BUILD=1` 环境变量，构建脚本自动下载。

## 下载通道为什么是三级回退

实测这台机器上的网络状况：

| 通道 | 结果 |
|---|---|
| `github.com` 直连 | 超时（15 s 无响应） |
| 系统代理 `127.0.0.1:7897` | 302 正常（4.1 s） |
| `gh-proxy.com` 前缀 | 200（2.1 s） |
| `ghproxy.net` 前缀 | 200（2.8 s） |

国内访问 `github.com` 的 release 下载普遍不通，但 `api.github.com` 是通的。所以脚本不能只写一个 URL 就完事，必须按「直连 → 镜像 → 系统代理」依次试，并用 `--speed-limit 1024 --speed-time 30` 让卡住的通道自动放弃，而不是干等。

镜像前缀是往完整 URL 前面拼，形如 `https://gh-proxy.com/https://github.com/...`，所以清单里只存规范 URL，镜像在脚本里拼，换镜像不用改清单。

系统代理从 `scutil --proxy` 读取（macOS 系统代理 curl 不会自动继承），也认 `HTTPS_PROXY` / `https_proxy` 环境变量。

## 校验策略：便宜的先做

148 MB 算一次 sha256 约 1 秒。每次构建都算太浪费，所以分两级：

1. **快检**：文件存在 + 字节数匹配 → 认为可用（构建脚本走这条）
2. **严格校验**：下载完成后算 sha256，不匹配则删除并报错（`--check` 也走这条）

`--force` 强制重下；`.part` 临时文件 + 校验通过才 `mv`，避免半截文件被当成完整资产。

## App 内的加载顺序

```
Bundle.main（打包进 App 的资产，正式发布用）
   ↓ 找不到
Application Support/Avatar/（运行时下载落点，留给后续能力）
   ↓ 找不到
返回 .missing，UI 显示明确提示，同时回退程序化人偶
```

现在只实现前两级的查找与状态上报，不实现运行时下载。这样将来加「首启下载」不用改加载逻辑，只需在 `.missing` 分支接一个下载器。

## 清单字段

```json
{
  "id": "hunyuan-v36-2m-usdz",
  "file": "hunyuan-v36-2m.usdz",
  "url": "https://github.com/<owner>/<repo>/releases/download/<tag>/<file>",
  "bytes": 148558625,
  "sha256": "44f00b79...",
  "dest": "apps/ios/FitRoom/Resources/Avatar/hunyuan-v36-2m.usdz",
  "required": true,
  "note": "混元 3D 3.6 写真数字人，App 主资产"
}
```

`required: false` 的资产（fbx / glb / stl / zip / mp4 / gif）默认不下载，只在 `--all` 时拉取 —— 它们只服务建模与验证，不参与 App 构建。
