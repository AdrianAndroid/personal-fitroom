# 任务

> 目标：双击一个 App 就能起/停模拟服务；请求/响应细节与进程日志在同一窗口实时可见；开关跟手、空闲不烧 CPU。

## 1. 工程骨架

- [x] 1.1 `apps/mock-console`：Vite + 原生 TS 前端，Tauri 2 Rust 后端，`tauri.conf.json`（1280×860，最小 980×680，identifier `com.personal.fitroom.mockconsole`）
- [x] 1.2 `src-tauri/Cargo.toml`：tauri 2 / serde / serde_json / reqwest(native-tls,json) / rfd；`build.rs` 走 `tauri-build`
- [x] 1.3 `npm i` 与首次 `cargo build` 通过（后台编译，失败即修）

## 2. 服务托管（点击即运行）

- [x] 2.1 服务目录解析：记忆路径 → 候选探测（`~/code/personal-fitroom` 等）→ `rfd` 选择器；校验 `tools/mock-tryon-api/server.py` 存在
- [x] 2.2 Python 探测：`/usr/bin/python3` → `/opt/homebrew/bin/python3` → `which python3`
- [x] 2.3 `service_start(port)`：独立进程组 spawn，piped stdout/stderr；`/healthz` 轮询（250ms × 32）确认就绪
- [x] 2.4 `service_stop()`：kill 进程 + 进程组兜底；`RunEvent::Exit` 时强制收尸
- [x] 2.5 `service_status()`：`{running,pid,port,root,python}`；端口被占时把 stderr 原样回传并允许改端口

## 3. 日志管道

- [x] 3.1 stdout/stderr 读线程 → `VecDeque<LogLine>`（上限 4000）+ 50ms 批量 `app.emit("logs:batch")`
- [x] 3.2 客户端事件（启动命令、退出码、健康检查失败）以 `stream="sys"` 插入同一条时间线
- [x] 3.3 `logs_tail(limit)` / `logs_clear()` 命令，前端重挂载可补历史
- [x] 3.4 前端日志视图：等宽、级别着色、关键字过滤、暂停跟随、清空、复制全部

## 4. 沟通信息（请求/响应）

- [x] 4.1 `api_get(path, query)` 通用命令：白名单前缀，`reqwest::Client` 复用连接，超时 5s
- [x] 4.2 请求列表：`/api/jobs` 分页 30，显示时间/状态/耗时/组合/替换原因/HTTP 码；total 变化才刷新
- [x] 4.3 请求详情：`/api/jobs/{id}` → 表单字段（model_image、garment_image*、views、category）、上传文件（可点开大图）、编号解析链（requested→resolved→served + substitute_reason + simulated_delay_ms）、返回 8 方位图（懒加载）
- [x] 4.4 概览卡：`/api/overview`（served/total、jobs 计数、局域网地址、规则开关摘要），10s 刷新 + 手动刷新
- [x] 4.5 只在「服务运行中 && `document.visibilityState==='visible'`」时轮询；隐藏/停止即停表

## 5. 内置快捷入口

- [x] 5.1 `打开 Web 面板`（系统浏览器打开 `http://127.0.0.1:port`）
- [x] 5.2 `复制局域网地址`（`http://<lan>:port`，给真机填 baseURL）
- [x] 5.3 服务目录与端口在界面上可见可改，改完记住

## 6. 打包与验收

- [x] 6.1 `npm run tauri build` 出 `.app`，安装到 `/Applications`，清掉构建目录副本（单副本）
- [x] 6.2 启动 App → 起服务 → 用 `curl` 打一发真实 job → 列表与详情、日志都看得到
- [x] 6.3 停止服务 → 状态灯转灰、进程消失（`pgrep -f mock-tryon-api` 为空）
- [x] 6.4 关 App 再开 → 记住服务目录与端口，能一键恢复
- [x] 6.5 空闲 5 分钟 `ps` 看 CPU ≈ 0%，日志缓冲不超上限
- [x] 6.6 保留一个运行中的窗口供实机验收；写 `docs/dev-log/` 并 commit + push
