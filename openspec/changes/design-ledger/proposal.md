# 功能与架构设计台账

## 问题

App、模拟服务、运维台、工具链四块已经能跑通全链路，但「哪些功能在哪、谁负责什么、
不能破什么、踩过哪些坑」只散落在 `docs/dev-log/` 十几篇日志和过时的
`docs/architecture.md` 里。人和 AI 都得靠翻代码重建上下文：

- 人：想确认一个功能现在是什么状态，得打开 App 点一遍或读代码。
- AI：改一个模块容易越界（比如顺手在 App 里塞编号、把成品写进数据库），
  也很容易重踩已经解决过的坑（空服务地址静默失败、缓存目录不换导致一直读旧图）。

## 方案

一份事实源 + 两种投影 + 一层约束，全部生成为产物，不手写不手改。

- 事实源：`docs/design/model.toml`（TOML，Python 3.11+ 的 `tomllib` 直接读，零依赖）
- 人看：`scripts/render-design.py` 渲染 3 张 graphviz 图 + 一个单页 `docs/design/index.html`
- AI 读：同脚本导出 `docs/design/INDEX.md` 与 `docs/design/modules/<id>.md` 模块卡片
- 防漂移：渲染时校验每个模块的 `entry` / `verify` 路径真实存在，不存在就非 0 退出

模块卡片字段：`id / name / surface / layer / status / entry / owns / not_owns /
invariants / pitfalls / verify / changes`。其中 `not_owns`、`invariants`、`pitfalls`
是给人看和给 AI 看差别最大的三段，必须写。

## 影响

- 新增 `docs/design/`（事实源 + 图 + 页面 + 卡片）与 `scripts/render-design.py`
- `CLAUDE.md` 增加「设计台账读取协议」，并订正过时的 Tab / 成品目录口径
- `README.md` 增加「功能与架构设计」入口
- 不动任何运行时代码
