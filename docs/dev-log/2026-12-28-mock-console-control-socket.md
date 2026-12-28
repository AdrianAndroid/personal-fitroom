# 2026-12-28 · MockConsole 控制通道（Agent 后门）

## 需求

「不能给这个服务客户端做一个 mcp 吗？」→ 讨论后用户定调：
**命令都发到这个客户端，由客户端自己执行**，相当于给 AI 留个后门；窗口要能实时反映状态变化。

结论：不做独立 CLI 直连服务（两套控制器、PID 对不上），也不做独立 Python MCP 进程。

## 做法

- `apps/mock-console/src-tauri/src/control.rs`（新）
  - `UnixListener` 绑 `~/Library/Application Support/FitRoomMockConsole/control.sock`，`0600`
  - 行式 JSON：`{"cmd":"start","args":{"port":8787}}` → `{"ok":true,"cmd":"start","data":{...}}`
  - 命令分派复用 `service.rs` 的既有实现：`start_service`（新抽出，命令与通道共用）、`stop_inner`、`status_json`、`logs_tail`、`endpoint_of`
  - `jobs/job/pool` 由控制台代查 `http://127.0.0.1:<port>/api/*`
  - 每条命令写 200 条环形缓冲 + `app.emit("control:cmd", record)`
- `service.rs`：`service_start` 改为调用 `start_service`；`detect_root`/`config_dir`/`stop_inner`/`logs_tail`/`endpoint_of` 对外可见
- `main.rs`：setup 里拉起控制通道；ExitRequested/Exit 时停服务 + 删 socket
- 前端：顶栏「命令」按钮 + 面板（socket 路径、`mockctl` 示例、命令记录）；收到 `control:cmd` 立即 `refreshStatus` + 重拉概览/请求
- `scripts/mockctl`：薄包装，Python 走 Unix socket 发一行 JSON，格式化打印，按 `ok` 给退出码

## 踩到的坑

1. `curl --unix-socket` 会按 HTTP 解析回包（`Received HTTP/0.9`），所以 `mockctl` 用 Python 裸 socket，不上 HTTP。
2. bash `set -u` 下 `$code）` 会被当成变量名 `code）`，改 `${code}`。
3. **应用白屏 / setup 不执行**：`sample` 显示卡在 `WKWebView initWithFrame` → `WebProcessPool::createWebPage`，
   系统日志里 `GPUProcess didBecomeUnresponsive` 反复出现。原因是短时间内反复 `kill -9` 应用，WebKit GPU XPC 卡死；
   缓解：`pkill -9 -f com.apple.WebKit` 后等 ~8s 再启动；本次最终由系统重启彻底恢复。
4. `CSS display:flex` 会覆盖 `[hidden]`，面板默认就露出来了 → 补 `.cmd-pane[hidden]{display:none}`。
5. `init()` 里 `loadControlInfo()` 被插到了 `stopService()` 里（替换位置撞车），面板 socket 路径一直空 → 修正到 init。

## 验证

- `mockctl status` → `running:true, pid:1758, healthz 209/864`
- `mockctl start/stop/restart` → 窗口状态灯、PID、概览、请求列表同步变化
- `mockctl jobs --limit 2` → 真实请求（F0001 无编号兜底、F0145 ← F0151 同基底替换）
- `mockctl logs --limit 5` → 控制台自己的 sys/err/out 三流日志
- `mockctl bogus` → `ok:false` + `未知命令`，退出码 3；`help` 列出全部命令
- 窗口「命令」面板实时出现 `start / status / jobs / help / bogus`，红绿着色 + toast
- 打包 `/Applications/MockConsole.app` 单副本（3.75 MB），构建目录副本已删

## 追加（同一轮）：免 UI 拉起

用户要的是「直接通过命令或接口启动客户端」，不要点 UI。

- `scripts/mockctl` 改为 Python 实现：
  - socket 不可用 → 自动 `open -a /Applications/MockConsole.app`，每 0.25s 探一次，默认最多等 25s
  - 新增 `ensure`（只保证客户端在跑）、`up`（= ensure + start）、`quit`
  - 客户端在跑但通道连不上（曾被 kill -9）→ 先让它退干净再拉起，避免陈旧 socket
  - `MOCKCTL_NO_AUTOLAUNCH=1` 只报错不拉起，`MOCKCTL_WAIT` 调等待时长
- 控制通道新增 `quit`：客户端先 `stop_inner`（杀 python 进程组）、删 socket、再 `app.exit(0)`
- `start_service` spawn 前用 `lsof -ti tcp:<port>` + `ps -o command=` 清掉占端口的孤儿 `server.py`（只匹配本脚本）

验证：
- `./scripts/mockctl quit` → 无 mock-console、无 server.py、目录只剩 config.json
- 冷启动 `./scripts/mockctl up --port 8787` → 1.6s 内客户端起来 + 服务就绪（pid 2477 / 209 套），全程没点 UI
