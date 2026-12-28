# 设计

## 1. 技术选型

| 维度 | 选择 | 理由 |
|---|---|---|
| 壳 | Tauri 2（Rust） | 包小、内存低、原生窗口；Web 面板已有 HTML，但这里要的是独立进程管理 + 日志管道，Electron 太重 |
| 前端 | Vite + 原生 TS（无框架） | 页面只有「列表 + 详情 + 日志」，框架只会增加 diff 开销；原生 DOM + DocumentFragment 批量插入最省 |
| HTTP | `reqwest`（native-tls，连接池） | 与 Python 服务同机直连，keep-alive 复用，2s 轮询几乎零开销 |
| 进程 | `std::process::Command` + 管道读线程 | 不引入 shell 插件；stdout/stderr 各自线程逐行读，`kill` 时连同进程组 |
| 目录选择 | `rfd`（NSOpenPanel） | 轻量，仅在选择服务目录时用一次 |

## 2. 进程托管

```
Command::new(python)
  .arg(root/tools/mock-tryon-api/server.py)
  .arg("--port").arg(port)
  .current_dir(root)
  .stdout(piped) .stderr(piped)
```

- Python 解释器探测顺序：`/usr/bin/python3` → `/opt/homebrew/bin/python3` → `which python3`。
- 启动后前端立即显示「启动中」，Rust 侧异步探 `/healthz`（最多 8s，每 250ms 一次），成功才置「运行中」；失败把最后 20 行 stderr 带出来。
- 停止：先 `child.kill()`，再 `kill -TERM -<pgid>` 兜底（`Command` 用 `process_group(0)` 建独立进程组，避免误杀）。
- App 退出（`RunEvent::ExitRequested` / `Exit`）时无条件收进程，避免 `nohup` 式的孤儿服务。

## 3. 日志管道

- 两个读线程（stdout/stderr），逐行 `BufRead::lines()`。
- **批量 emit**：读线程把行塞进 `Mutex<Vec<LogLine>>`，一个 50ms ticker 线程取出整批 `app.emit("logs:batch", batch)`，避免每行一次 IPC。
- 同时在 Rust 侧维护 `VecDeque<LogLine>`（上限 4000），供窗口重开 / 前端重挂载时 `logs_tail(limit)` 补历史。
- 行结构 `{ts, stream: "out"|"err"|"sys", line}`。`sys` 是客户端自己插的事件（启动命令、退出码、健康检查失败原因），让时间线完整。
- 前端：`<div>` 行池 + 滚动到底判定（用户向上滚则暂停跟随），级别着色（err=红、含 `Traceback`/`Error` 红、含 `POST`/`GET` 蓝）。

## 4. 数据面（沟通信息）

统一走服务已有 API，不新增服务端端点：

| 用途 | 端点 | 频率 |
|---|---|---|
| 状态 | `GET /healthz` | 运行中每 2s（Rust 命令，非前端直连） |
| 概览 | `GET /api/overview` | 每 10s 或手动 |
| 请求列表 | `GET /api/jobs?limit=30&offset=&status=&q=` | total 变化时 |
| 请求详情 | `GET /api/jobs/{id}` | 选中时一次，之后仅当该 job 状态变化 |
| 素材/规则 | `GET /api/items`、`/api/rules` | 首次 + 手动 |

Rust 侧只暴露一个通用命令 `api_get(path, query)`（白名单前缀 `/api/`、`/healthz`），拼 `http://127.0.0.1:{port}`，返回 `serde_json::Value`。这样服务端加页面不用改客户端。

命令行：URL 在「网络」页用 `127.0.0.1` 拼好再交给系统 `open`。

## 5. 界面

```
┌──────────────────────────────────────────────────────────────┐
│ ● 运行中 · 8787        [启动][停止][重启]   [打开 Web 面板] [复制地址] │
├───────────────┬──────────────────────────────────────────────┤
│ 概览           │ 请求（30/页）               │ 详情            │
│ 已回放 209/864 │ 时间 状态 耗时 组合 替换原因 │ 表单字段        │
│ 请求 12 成功 9 │ …                            │ 上传文件(可点看) │
│ 局域网地址      │                              │ 解析链          │
│ 服务目录        │                              │ 8 方位图        │
├───────────────┴──────────────────────────────┴──────────────┤
│ 服务日志  [过滤____] [暂停跟随] [清空] [复制]                   │
│ 09:31:02 POST /v1/tryon/jobs 202 …                            │
└──────────────────────────────────────────────────────────────┘
```

- 三栏 + 底部日志，日志区可拖高（CSS grid + `resize` 手柄，纯 CSS `resize: vertical`）。
- 状态色：绿=运行/成功，橙=替换，紫=人工映射，红=失败/错误，灰=已停止。

## 6. 性能预算

- 空闲（窗口可见、服务运行）：每 2s 一个 `/healthz` + 每 10s 一个 `/api/overview`，均在 Rust 内完成、连接复用，CPU 占用应为 0%。
- 日志 4000 行上限，DOM 节点上限 ~4000，滚动用 `content-visibility: auto` 控制重绘。
- 列表分页 30 条，翻页才请求；不缓存全部历史（服务端 SQLite 才是真相）。
- 启动到「可操作」不做任何网络预取；首屏只画静态骨架。

## 7. 目录

```
apps/mock-console/
  package.json vite.config.ts tsconfig.json index.html
  src/main.ts src/style.css src/types.ts
  src-tauri/Cargo.toml build.rs tauri.conf.json
  src-tauri/src/main.rs src-tauri/src/service.rs src-tauri/src/api.rs
  src-tauri/icons/…
```

服务目录（服务本体 + 244 MB 图池）不进 App bundle，运行时由客户端托管。

## 8. 风险

- **首次编译慢**：Tauri 全量依赖首次 `cargo build` 约 5–10 分钟，之后增量秒级。可接受，构建放后台。
- **GUI 进程 PATH 短**：Finder 启动的 App 看不到 shell PATH，Python 必须用绝对路径探测。
- **杀进程误伤**：用 `process_group(0)` 独立进程组，只杀自己那一组。
- **端口占用**：`8787` 被别的进程占着时，`bind` 失败 → 把 stderr 原样展示，并提供「换端口」输入框。
