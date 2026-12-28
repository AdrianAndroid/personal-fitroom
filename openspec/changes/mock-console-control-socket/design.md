# 设计：MockConsole 内置控制通道

## 通道

- 路径：`~/Library/Application Support/FitRoomMockConsole/control.sock`
- 类型：Unix domain socket，文件权限 `0600`，不占 TCP 端口、不走局域网
- 协议：**一行一个 JSON 请求，一行一个 JSON 响应**，短连接
  - 请求：`{"cmd":"start","args":{"port":8787}}`
  - 响应：`{"ok":true,"cmd":"start","data":{...}}` / `{"ok":false,"cmd":"start","error":"..."}`
- socket 随控制台启动创建、退出删除；启动时先删残留文件

## 命令集

| cmd | args | 做什么 |
|---|---|---|
| `status` | — | 复用 `status_json`：running/pid/port/root/python/health |
| `start` | `port?` | 复用 `service_start` 的实现（同一个 `start_service`） |
| `stop` | — | 复用 `stop_inner` |
| `restart` | `port?` | stop → start |
| `logs` | `limit?` | 控制台自己持有的日志环形缓冲尾部 |
| `jobs` | `limit?` | 代查 `GET /api/jobs?limit=N` |
| `job` | `id` | 代查 `GET /api/jobs/{id}`（解析链 + 8 方位图） |
| `pool` | — | 代查 `GET /api/overview` |
| `open` | — | 打开 Web 观测台 |
| `reveal` | — | Finder 里显示 server.py |
| `quit` | — | 停服务、删 socket，然后控制台自己退出（不留孤儿进程） |
| `help` | — | 命令清单 |

约定：进程操作一律由控制台执行，所以 PID、日志、状态只有一个真相源。

## 实时反映到窗口

1. 每条命令执行完写入内存环形缓冲（最多 200 条），并通过 `control:cmd` 事件推给前端。
2. 前端收到 `control:cmd` → 立刻 `refreshStatus()` + 重载请求列表 + 命令面板追加一行。
3. 原有 2s 轮询保留，作为兜底。

## 薄包装 `scripts/mockctl`

```bash
./scripts/mockctl up --port 8787   # 客户端没开就拉起 + 启动服务
./scripts/mockctl status
./scripts/mockctl jobs --limit 5
./scripts/mockctl job --id job_xxxx
./scripts/mockctl quit
```

- **不依赖 UI 操作**：socket 不可用时自动 `open -a` 拉起客户端，轮询等待通道就绪（默认 25s，`MOCKCTL_WAIT` 可调），
  设置 `MOCKCTL_NO_AUTOLAUNCH=1` 则只报错不拉起。
- 客户端在跑但通道连不上（曾被 `kill -9`）→ 先让它退干净再拉起，避免陈旧 socket。
- 传输用 Python 裸 socket（`curl --unix-socket` 会按 HTTP 解析回包而报 `HTTP/0.9`）。
- `quit` 优先走通道内的 `quit` 命令（客户端先停服务再退出），失败才退回 `pkill`。

## 启动时清理孤儿服务

控制台被强杀时 python 子进程会变成孤儿并继续占用端口。`start_service` 在 spawn 前用 `lsof -ti tcp:<port>`
找监听者，只对命令行里含 `tools/mock-tryon-api/server.py` 的进程 `kill -9`，其它程序不碰。

## 安全默认值

- 只有本机用户可连（0600）
- 命令不能改 `rules.json`、不能执行任意 shell，只能触发上表这些既有实现
- 不做远程访问
