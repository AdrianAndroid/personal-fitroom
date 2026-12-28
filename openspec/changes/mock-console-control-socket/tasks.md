# 任务

## 1. 后端：控制通道
- [x] 1.1 `service.rs` 抽出 `start_service(st, port)`，`service_start` 命令改为调用它（行为不变）
- [x] 1.2 `service.rs` 导出 `stop_inner`、`logs_tail`、`port_of`、`root_of`
- [x] 1.3 新增 `control.rs`：UnixListener + 行式 JSON 协议 + 命令分派 + 事件 `control:cmd` + 200 条命令环形缓冲
- [x] 1.4 新命令 `control_info`（socket 路径 / mockctl 路径）、`control_tail`
- [x] 1.5 `main.rs` 启动时拉起控制通道，退出时 stop 服务并删 socket

## 2. 前端：命令面板
- [x] 2.1 顶栏新增「命令」按钮，打开面板
- [x] 2.2 面板显示 socket 路径（可复制）、一行 `mockctl` 示例、最近命令列表（时间 / cmd / ok / 摘要）
- [x] 2.3 收到 `control:cmd` 立即刷新状态灯、概览、请求列表

## 3. 薄包装
- [x] 3.1 `scripts/mockctl` 支持 status/start/stop/restart/logs/jobs/job/pool/open/reveal
- [x] 3.2 socket 缺失时给出「先打开 MockConsole」的明确错误，非 0 退出

## 4. 验证
- [x] 4.1 `mockctl status` 与窗口状态一致
- [x] 4.2 `mockctl stop` → 窗口变「已停止」；`mockctl start` → 变「运行中」且 PID 在窗口里可见
- [x] 4.3 `mockctl jobs --limit 3` 返回真实请求
- [x] 4.4 命令面板能实时出现刚发的命令
- [x] 4.5 打包安装 `/Applications/MockConsole.app` 单副本并保持窗口运行

## 5. 免 UI 拉起与退出
- [x] 5.1 `scripts/mockctl` 改为 Python 实现，socket 不可用时自动 `open -a` 拉起客户端并等待就绪
- [x] 5.2 新增 `ensure` / `up` / `quit` 子命令
- [x] 5.3 控制通道新增 `quit`：先停服务、删 socket，再让客户端退出
- [x] 5.4 `start_service` spawn 前清理占用端口的孤儿 `server.py`
- [x] 5.5 冷启动验证：`quit` 后 `up` 一条命令 1.6s 内客户端+服务都就绪，无孤儿、无残留 socket
