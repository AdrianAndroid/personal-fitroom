# 运维台窗口（`console.shell`）

- 面：`mock-console` ｜ 层：`client` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `apps/mock-console/src`
- `apps/mock-console/index.html`

## 改这里时一起看
- `console.control`

## 负责
- 服务状态、端口、日志、请求数
- 打开 Web 面板

## 不负责
- 出图链路（纯管理面，不参与运行时）

## 不变量
- 客户端是唯一控制器，关窗口不留孤儿进程

## 怎么验证
- `open -a /Applications/MockConsole.app`

## 关联变更
- `mock-console-desktop`
