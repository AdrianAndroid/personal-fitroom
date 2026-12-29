# Personal FitRoom

个人数字分身与试衣 App，优先支持 iOS。当前形态是 **「App 包内零素材 + 本地模拟出图服务」**：
衣橱素材只从系统相册录入，试穿成品只由服务返回，用于打通真机全链路，后续复用同一接口契约切到真实 AI 出图服务。

3D 参数化人偶与 3D 试穿已下线归档至 `archive/3d-studio`，不在当前 App 内。

## 现在长这样

<img src="docs/assets/screenshots/ios-tryon-2d.jpg" width="300" alt="iPhone 上的 2D 试穿页：换装后的 8 方位成品 + 右侧窄栏 + 底部两个 Tab" />

**iPhone 端（2D 试穿 = 第一个 Tab）**：画布是服务返回的换装成品（`Caches/tryon/<本地签名>/front.jpg`），
右侧是固定窄栏（上衣 / 下装 / 鞋 / 包 / 眼镜，点开从右向左滑出全栏目面板），
下方三个方位按钮，底部只有「2D 试穿」与「衣橱」两个 Tab。选好单品就自动出图，不用再点一次。

<img src="docs/assets/screenshots/mock-console-overview.jpg" width="820" alt="FitRoom 模拟服务台：概览、请求列表、编号解析链、上传文件与返回的方位图" />

**桌面控制台（`apps/mock-console`，Tauri）**：点一下就起 `tools/mock-tryon-api` 的 Python 服务，
左边是图池与服务目录、端口、PID，中间是请求列表（时间 / 请求编号 → 实际回放的套 / 是否替换 / 耗时），
右边是这条请求的全貌：编号解析链、客户端发来的 RAW_FORM、上传的 3 张参考图、返回的 8 方位成品与原始响应。
底部是服务进程日志（级别着色、关键字过滤、可复制、可清空）。

<img src="docs/assets/screenshots/mock-console-8-views.jpg" width="820" alt="同一条请求的下半部分：8 方位成品图与原始响应" />

同一条请求往下就是 **8 个方位**（front / fr45 / right / br45 / back / b45 / left / fl45）和原始响应 JSON，
用来核对「App 上传的图 → 服务解析出的组合 → 回放的套图」是不是对得上。

<img src="docs/assets/screenshots/mock-console-commands.jpg" width="820" alt="控制台里的控制通道面板：socket 路径、mockctl 示例、最近收到的命令与返回" />

**给 Agent 留的后门（控制通道）**：控制台自带一个本地 Unix socket，命令进来由它自己执行——
启停 Python 进程、读它自己的日志、代查服务 API。所以 PID / 日志 / 状态只有一个真相源，
Agent 发完命令，窗口里的状态灯、概览、请求列表、命令面板会立刻跟着变。

```bash
./scripts/mockctl up --port 8787            # 一条命令：客户端没开就拉起，再启动出图服务
./scripts/mockctl status                    # 运行中? PID 多少? 回放了几套
./scripts/mockctl jobs --limit 5            # 代查最近 5 条请求
./scripts/mockctl logs --limit 40           # 控制台自己的日志尾部
./scripts/mockctl stop                      # 停服务；控制台仍是唯一控制器
./scripts/mockctl quit                      # 关闭客户端（先停服务，不留孤儿进程）
```

- **完全不碰 UI**：客户端没开时 `mockctl` 会自己 `open -a /Applications/MockConsole.app`，
  等控制通道就绪（约 1 秒）再发命令；也可 `./scripts/mockctl ensure` 只保证客户端在跑。
- socket：`~/Library/Application Support/FitRoomMockConsole/control.sock`（`0600`，不占 TCP 端口、局域网不可达）
- 协议：一行 JSON 请求 → 一行 JSON 响应，`{"cmd":"start","args":{"port":8787}}`
- 命令集：`status / start / stop / restart / logs / jobs / job / pool / open / reveal / quit / help`
- 退出码：`0` 成功、`2` 控制台没开、`3` 命令失败、`4` 参数错
- 不做独立 CLI / MCP 进程直连服务：那样会出现两套控制器、PID 对不上

## 当前口径（改了就是返工）

| 层 | 规则 |
|---|---|
| App 包 | 零内置试衣素材：无示例衣服、无预置 8 方位成品图、无内置 3D 人像、无种子清单 |
| 素材 | 唯一入口是系统相册 → 8 方位录入槽 → 沙盒 `Library/`；首装为空衣橱 |
| 成品 | 唯一来源是服务返回 → 只落在 `Caches/tryon/<本地签名>/`（8 张方位图），不进库、不打包、可清；重启直接读缓存，读不到才回退到人像原片 |
| 编号 | App 侧完全不出现编号；请求只发图片，编号只属于服务、测试脚本与 Web 面板 |
| 空槽 | 不画模拟方位图：录入空槽只给「＋」与方位文字；侧边栏与单品卡只显示真实录入缩略图，没有就不占位，禁止假图标 |
| 画布 | 画布按原比例完整显示整个人像（`.scaledToFit`），不裁头脚；有成品就显示成品，没有才显示人像原片 |
| 自动化测试后 | 不恢复空库：由 `scripts/seed-test-data.py` 往沙盒注入 1 人像 + 18 件单品（6 槽位各 3 件）+ 3 套搭配，成品清空；详见 [CLAUDE.md](CLAUDE.md) |

## 运行

### 1. 起本地模拟出图服务

两种起法，二选一：

```bash
# 终端里起
python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
```

**只发图片也能回对这套**：App 不带任何编号时，服务端按图片内容认单品——每件单品的所有视图先算 256 bit
结构指纹（dHash），上传图按 `category` 分池比对，距离 ≤ 12 且与次优拉开 ≥ 20 才认定，三件（上衣/下装/鞋）
认全就回放那套；认不出照旧回 `F0001` 并标 `no_code_default`。任务里记 `code_source`
（`images` / `garment_ids` / `default`）与每张图的识别明细，Web 面板与 `/api/jobs` 都能看到。

或者装桌面控制台，点「启动服务」即可（推荐，日志与请求都在一个窗口里）：

```bash
cd apps/mock-console && npm install && npm run tauri build
cp -R src-tauri/target/release/bundle/macos/MockConsole.app /Applications/
open /Applications/MockConsole.app
```

零第三方依赖，端口即 Web 观测台（`http://127.0.0.1:8787`），可查看请求 → 编号推导 → 回放/替换 → 返回 8 图，并在线改延迟、映射、兜底套。
服务当前图池 **209 / 864 套**（老 CG 75 + AI 生成 134）；缺图套按「人工映射 → 同基底 → 同上装 → 默认套」阶梯替换，不阻塞联调。

**图池 jpg 不在 git 里**（`.gitignore` 排除 `pool/**/*.jpg`、`assets/tryon2d-views/*/`），新机器先拉一次备份：

```bash
./scripts/fetch-pool.sh          # 7 个分卷 → 逐卷 sha256 校验 → 解压到 pool/ 与 assets/tryon2d-views/
./scripts/fetch-pool.sh --check  # 只看本地已完整多少套
```

备份在 [Release pool-v1](https://github.com/AdrianAndroid/personal-fitroom/releases/tag/pool-v1)：mock 图池 134 套 × 8 方位（1072 张 / 239 MB）+ 早期视图 667 张 / 112 MB；清单见 `tools/mock-tryon-api/pool/release.json`。下载卡住时先挂代理再重跑（脚本会提示）。

```bash
curl localhost:8787/healthz                     # {"ok":true,"served":209,"total":864}
./scripts/test-mock-api.sh                      # 24 条服务端契约断言
```

### 2. 生成工程并运行 App

```bash
./scripts/generate-project.sh                   # 自带 XcodeGen
open apps/ios/FitRoom.xcodeproj
```

真机联调：手机与 Mac 同一 WiFi，App 设置 → 试穿服务 → 填 `http://<Mac 局域网 IP>:8787`
（用 `route -n get default | awk '/interface:/{print $2}' | xargs ipconfig getifaddr` 查当前默认网卡的局域网 IP，勿写死 `en0`；`127.0.0.1` 在手机上指手机自己）。`Info.plist` 已放行本地网络 ATS，首次联网时 iOS 会弹「允许 FitRoom 使用无线数据？」，需点允许。

验收素材在 `test-assets/`：人像 `avatars/model-001/views/03-front.png`，衣服
`garment-multiview/{09-green-hoodie,01-jeans,03-sneakers,04-leather-bag,05-sunglasses}/front.jpg`，
先存进相册再在衣橱左上角 `＋` 录入（人像至少正面、衣服至少正面）。在「2D 试穿」选好三件后点顶栏 ✨（或换单品时自动触发），
约 2–5 秒出 8 方位图，画布立刻换成这套成品、标题变成选中的单品；重启 App 首屏直接读缓存显示，不用重新出图。

### 3. 切到真实出图服务

1. 改 App 的 `baseURL`（设置页「服务地址」）；
2. 加真实接口需要的鉴权头；
3. 请求本来就默认不带 `model_id` / `garment_ids`（对应真实接口字段：`model_image`、`garment_image*`、
   `category`、`views`），无需改动。

## 校验

```bash
# App 构建（Xcode 26.3 环境下宏插件需禁用插件沙盒）
xcodebuild -project apps/ios/FitRoom.xcodeproj -scheme FitRoom -configuration Debug \
  -sdk iphoneos -derivedDataPath /tmp/fr-dd CODE_SIGNING_ALLOWED=NO \
  OTHER_SWIFT_FLAGS="-disable-sandbox" build

# 包内零试衣素材（仅允许 actool 从 AppIcon 生成的系统图标兼容 png）
find /tmp/fr-dd/Build/Products/Debug-iphoneos/FitRoom.app -type f \
  \( -name '*.jpg' -o -name '*.png' -o -name '*.usdz' -o -name '*.json' \) \
  ! -name 'AppIcon*.png' | wc -l                 # 0

# 自动化测试（单元 40 + UI 7 + 服务端 24），结束后自动保留完整测试数据、清空成品
./scripts/run-autotest.sh                       # 服务端 + 模拟器 + 真机
./scripts/run-autotest.sh --simulator-only      # 只跑模拟器
# 单独跑 xcodebuild test 后，需补一次：python3 scripts/seed-test-data.py --device <UDID>
```

测试数据由 `scripts/seed-test-data.py` 从 `test-assets/` 生成并注入设备沙盒
（1 个 8 方位人像 + 6 槽位各 3 件单品 + 3 套搭配，服务地址自动填当前局域网 IP），
成品 `results` 清空；不进 App bundle，零内置素材口径不变。

图标由 `tools/generate-app-icon.py` 纯代码生成（1024×1024 无 alpha，配色跟随 `FitRoomTheme`），
落在 `Assets.xcassets/AppIcon.appiconset/`，不引入任何照片素材。

## 设计文档与进度

### 功能与架构设计（人看 + AI 读）

事实源只有一个文件 [`docs/design/model.toml`](docs/design/model.toml)，图和文档由它生成：

- **人看**：浏览器打开 [`docs/design/index.html`](docs/design/index.html)，四页签=产品地图 / 架构分层 / 一次试穿链路 / 模块台账（可搜索、可点开看边界与坑）
- **架构快照**：[`openspec/specdesk/architecture/0.1.0-baseline.md`](openspec/specdesk/architecture/0.1.0-baseline.md) —— 架构图 + 流程图两张 ASCII 图，终端 / diff / AI 上下文可直接读
- **AI 读**：[`docs/design/INDEX.md`](docs/design/INDEX.md)（模块清单 + 不变量总表 + 踩坑总表）→ [`docs/design/modules/<id>.md`](docs/design/modules/)（单模块卡片）
- **改完重生成**：`python3 scripts/render-design.py --png`（会校验每个入口路径是否还存在，漂移就报错退出）

三张图：产品地图 `docs/design/product-map.svg` · 架构分层 `docs/design/architecture.svg` · 试穿链路 `docs/design/flow.svg`

完整需求与技术方案使用 [OpenSpec](https://github.com/Fission-AI/OpenSpec) 管理。**2026-12-29 已把当时全部 22 个活跃变更归档**：

- **归档索引**：[`openspec/changes/archive/README.md`](openspec/changes/archive/README.md)（每个变更的完成度、剩余项、规格去向）
- **现行正式规格**：[`openspec/specs/`](openspec/specs/) 由归档增量机械合并而来，每条带来源注释；哪个能力还在用、哪个已随 3D 撤除，看 [`openspec/specs/STATUS.md`](openspec/specs/STATUS.md)
- **新需求**：在 `openspec/changes/` 下新建变更（proposal / design / tasks / specs），做完再跑 `python3 scripts/openspec-archive.py` 归档（本机没有 `specdesk` / `openspec` CLI，该脚本是等价实现）

归档后的历史记录入口：

- [P0–P4 开发计划](openspec/changes/archive/2026-12-29-app-no-bundled-assets/plan.md) —— 任务勾选见 [App 侧](openspec/changes/archive/2026-12-29-app-no-bundled-assets/tasks.md) 与 [服务侧](openspec/changes/archive/2026-12-29-tryon-mock-api/tasks.md)
- [App 零内置素材提案](openspec/changes/archive/2026-12-29-app-no-bundled-assets/proposal.md)
- [mock 出图 API 设计](openspec/changes/archive/2026-12-29-tryon-mock-api/design.md) · [服务说明](tools/mock-tryon-api/README.md)
- [模拟服务桌面控制台（Tauri）](openspec/changes/archive/2026-12-29-mock-console-desktop/proposal.md) · [画布优先显示成品](openspec/changes/archive/2026-12-29-tryon-canvas-prefer-result/proposal.md)
- [全量矩阵 AI 生成](docs/dev-log/2026-12-27-full-matrix-ai-generation.md) · [续跑提示词](docs/prompts/full-matrix-generation.md)
- [项目规则](CLAUDE.md) · [整人像按比例显示](docs/dev-log/2026-12-28-full-body-aspect-fit.md) · [自动化测试交接](docs/dev-log/2026-12-27-handoff-ios-autotest.md) · [真机验收记录](docs/dev-log/2026-12-27-device-acceptance.md) · [成品 Tab 持久保存](docs/dev-log/2026-12-27-persistent-results-tab.md) · [测后保留测试数据](docs/dev-log/2026-12-27-autotest-keep-data.md) · [逐日开发日志](docs/dev-log/)

> 历史脚本 `scripts/fetch-assets.sh` 与 `assets/manifest.json` 服务于已归档的 3D 写真模型，
> 当前 App 运行不需要它们；离线分发整套 2D 图池时另走 Release。
