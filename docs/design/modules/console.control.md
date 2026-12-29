# 控制通道（`console.control`）

- 面：`mock-console` ｜ 层：`client` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `scripts/mockctl`
- `apps/mock-console/src-tauri`

## 改这里时一起看
- `console.shell`

## 负责
- socket 命令：up/status/start/stop/restart/logs/jobs/job/pool/open/reveal/quit
- 没开窗口也能一条命令拉起

## 不负责
- 业务数据写入

## 不变量
- 0600 的 unix socket，仅本机；命令都有返回体

## 怎么验证
- `./scripts/mockctl status`

## 关联变更
- `mock-console-control-socket`
