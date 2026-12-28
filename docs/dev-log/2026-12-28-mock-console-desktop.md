# 模拟出图服务的桌面控制台（Tauri 2）

日期 2026-12-28。需求原话：「api 服务写一个 tauri 客户端，点击时候运行服务。客户端还能看到详细的沟通信息。性能要好」。

产物：`apps/mock-console`，构建出 `MockConsole.app`（3.7 MB），装在 `/Applications`，双击即用。

## 一、它是什么

一个原生 macOS 小窗，替掉「开终端 + `nohup python3 server.py` + 切浏览器」：

- 顶栏一个按钮起服务；停止、重启并排；状态灯 + `healthz ok · 已回放 209/864` 实时反映；
- 左侧概览（图池 / 请求数 / 局域网地址）、服务目录（可换、可在 Finder 显示）、端口（可改，记住）；
- 中间请求列表（30/页，显示时间、状态、`F0145 ← F0151`、替换标签、耗时、IP，可搜编号、按状态筛）；
- 右侧请求详情：编号解析链（请求编号 → 实际回放 → 替换原因 → 组合 → 默认补位 → 人像）、客户端发来的 `raw_form`、上传文件缩略图（点开放大）、返回的 8 方位成品图、原始响应 JSON；
- 底部服务日志：进程 stdout/stderr 实时流、级别着色、关键字过滤、「隐藏自省」「只看错误」开关、复制、清空。

## 二、关键设计

**进程托管**

```rust
cmd.arg(script).arg("--port").arg(port)
   .current_dir(root)
   .env("PYTHONUNBUFFERED", "1")
   .stdout(piped).stderr(piped);
cmd.process_group(0);   // 独立进程组，收尸时不误伤
```

- Python 探测走绝对路径（Finder 启动的 App 没有 shell PATH）：`/usr/bin/python3` → `/opt/homebrew/bin/python3` → `/usr/local/bin/python3` → `which python3`。
- 服务目录：先读 `~/Library/Application Support/FitRoomMockConsole/config.json`，再探测 `~/code/personal-fitroom` 等候选，都没有才弹 `NSOpenPanel`；校验标准是「`tools/mock-tryon-api/server.py` 存在」。
- 启动后 250ms 一次轮询 `/healthz`（最多 8s），同时盯进程死活；失败把最后 10 行 stderr 原样回给界面，不吞错误。
- `RunEvent::ExitRequested / Exit` 无条件 `kill` + 进程组兜底。实测：退出 App 后 `pgrep -f mock-tryon-api/server.py` 为空、8787 无监听，没有孤儿。

**日志管道**

- stdout / stderr 各一个读线程，逐行进 `VecDeque`（上限 4000）与 `pending`；
- 一个 60ms ticker 线程把 `pending` 整批 `emit("logs:batch")`，避免每行一次 IPC；
- 同批写 `~/Library/Logs/FitRoomMockConsole/service.log`（超 8 MB 换新文件），事后可复现；
- 客户端自己插的事件（启动命令、pid、就绪、退出码、停止）用 `stream="sys"` 混进同一条时间线；
- 前端 DocumentFragment 批量插入，行级 `content-visibility: auto`，超过 4000 行裁头。

**数据面**

- Rust 只暴露一个通用命令 `api_get(path, query)`，白名单前缀 `/api/` 与 `/healthz`，内部拼 `http://127.0.0.1:{port}`；全局 `reqwest::Client` 连接池 + keep-alive。
- 轮询只在「服务运行中 && `document.visibilityState === 'visible'`」时进行：2s 一次状态（含 healthz），2s 一次列表（比对 `id/status/elapsed` 签名，没变不重渲染），10s 一次概览。
- 详情页在 job 还是 `processing` 时 1.5s 跟一次，一旦成功就停。

**实测性能**（服务运行、窗口可见）：App 进程 CPU `0.0%`、RSS 51 MB；Python 服务 `0.0%`、22 MB。空闲完全不烧 CPU。

## 三、踩坑

1. **rustc 太旧**：仓库机器上是 1.93.1，`cargo-platform@0.3.5` 要求 1.97，`cargo build` 直接拒。`rustup update stable` → 1.101.0 解决。
2. **tauri CLI 找不到 cargo**：Tauri 的 Node CLI 会跑 `cargo metadata`，而 GUI/非登录 shell 的 PATH 没有 `~/.cargo/bin`。构建命令前 `export PATH="$HOME/.cargo/bin:$PATH"`。
3. **Tauri 2 的 capabilities**：没有 `src-tauri/capabilities/default.json` 时，`event.listen` 被 ACL 拒，控制台报 `Command plugin:event|listen not allowed by ACL`，并且 `init()` 在第一个 `await listen` 就中断 —— 页面看起来「能打开」，但状态、日志全是静态默认值。加 `core:default` 等权限后正常。
4. **`garment_ids` 是字符串不是数组**：服务端 `jobs` 表把它存成 `"I0002,I0007,..."`，`view.mock.requested.garment_ids` 却是数组。前端第一版直接 `.join()`，点详情就 `TypeError: ... .join is not a function`。现在两种形态都归一化：`Array.isArray ? : String().split(/[,，]\s*/)`。顺便把详情区的错误做成可见文案，不再只弹 2 秒 toast。
5. **Python 的访问日志走 stderr**：`http.server` 的 `log_message` 写 stderr，被当成错误标红。前端加「access」分类：匹配 `HTTP/1.1" 200` 的行按中性色，只有 4xx/5xx 才红。
6. **`.gitignore` 的 `Icon?` 误伤 `icons/`**：macOS 那行规则本意是隐藏文件 `Icon\r`，但 Git 在大小写不敏感的文件系统上把 `icons/` 也匹配了，导致整套应用图标进不了库。改成 `/Icon?`（只作用于根目录）。
7. **日志噪音**：客户端自己每 2s 打 `GET /healthz`、`GET /api/jobs`，会把真实请求冲走。加「隐藏自省」开关（默认开），只留 `POST /v1/tryon/jobs` 这类业务请求，并高亮显示。

## 四、验收记录

| 项 | 结果 |
|---|---|
| 点击「启动服务」 | Python 拉起，4s 内 `healthz ok`，状态灯绿，PID 显示，概览 209/864 |
| 打一发真实请求 | `curl -F model_image -F garment_image -F garment_ids=I0002,I0007,I0010,I0014,I0019` → 202，`F0151 → F0145 same_base`，延迟 4284ms |
| 列表 | 新请求置顶，显示「同基底替换」橙标、耗时 6.3s、来源 IP |
| 详情 | 解析链、raw_form、3 个上传缩略图、8 方位成品图（back/b45/left/fl45/front/fr45/right/br45）全部加载，`GET /img/F0145/*.jpg` 全 200 |
| 日志 | `POST /v1/tryon/jobs 202` 蓝色高亮；隐藏自省后只剩启动信息与业务请求 |
| 点「停止」 | 状态灯转灰、PID 变「–」、进程与端口立即消失，日志记「服务已停止（pid N）」 |
| 退出 App | 服务进程、8787 端口一起收掉，无孤儿 |
| 重开 App | 记住服务目录与 8787，一键恢复 |
| 空闲 CPU | App 0.0% / 51 MB，Python 0.0% / 22 MB |

截图：`/tmp/mc-14.png`（详情+干净日志）、`/tmp/mc-13.png`（8 方位图）、`/tmp/mc-16.png`（停止后状态）。

## 五、命令速查

```bash
cd apps/mock-console
export PATH="$HOME/.cargo/bin:$PATH"
npm install
npm run tauri dev          # 开发（窗口 + 热更新）
npm run tauri build        # 出 .app
```

产物 `src-tauri/target/release/bundle/macos/MockConsole.app` → 拷到 `/Applications`，构建目录里的副本删掉（单副本）。

日志：`~/Library/Logs/FitRoomMockConsole/service.log`；配置：`~/Library/Application Support/FitRoomMockConsole/config.json`。

## 六、后续可做（未做，不在本次范围）

- 开机自启 / 登录后自动起服务（现在必须点按钮）。
- 日志里点 `F0145` 直接跳到映射表编辑（Web 面板已有 `/mapping`）。
- 打包 dmg + 签名公证；Windows 版。
