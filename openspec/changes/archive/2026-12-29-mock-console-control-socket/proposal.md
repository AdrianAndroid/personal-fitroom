# 给 MockConsole 加一条「Agent 后门」控制通道

## 为什么要做

现在的链路是：Agent 想启停模拟服务、看请求记录，只能自己 `curl` 服务端口、或者让用户在控制台里点按钮。
结果是两套控制器：Agent 一套（直连服务或自己拉进程），用户一套（控制台）。谁启的进程、PID 对不对、日志在哪，两边对不上。

用户要求：「都在这个服务的客户端完成，相当于给 AI 设置了一个后门，可以操作程序，并且服务端窗口能实时改变状态。」

## 要做成什么样

- 控制通道**长在 MockConsole 里**：命令从本地 Unix socket 进来，由控制台进程自己执行（启停 python 子进程、读自己的日志、替 Agent 去查服务 API）。
- Agent 侧只用一个 20 行的薄包装 `scripts/mockctl`（内部 `curl --unix-socket`）发命令，不是新服务、不是第二套控制器、不是外部 MCP 进程。
- 控制台窗口内新增「命令」面板：显示 socket 路径、一行示例、最近收到的命令与返回，状态灯/日志/请求列表跟着命令实时变。

## 不做

- 不做独立 Python MCP server（另起进程、PID 不一致）。
- 不做独立 CLI 直连服务端口当主控制器（绕开控制台，状态看不到）。
- 不开放 TCP 端口给控制通道（只 Unix socket，0600，局域网不可达）。

## 影响面

- `apps/mock-console/src-tauri/src/control.rs`（新）、`main.rs`、`service.rs`（抽出可复用的 start/stop/logs）
- 前端 `index.html` / `src/main.ts` / `src/style.css`：命令按钮 + 面板
- `scripts/mockctl`（新）
- 服务端 `tools/mock-tryon-api` 不改
