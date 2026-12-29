# docs/design —— 功能与架构设计台账

**唯一事实源**：`model.toml`。图、页面、卡片全是它生成的，别手改生成物。

## 人看

浏览器打开 `index.html`（或 `open docs/design/index.html`）：
四个页签 = 产品地图 / 架构分层 / 一次试穿的链路 / 模块台账（可搜索筛选，点一行展开边界、不变量、坑、联动、验收方式）。
节点在 SVG 里可点，直接跳到源码文件。

需要纯文本版（终端 / git diff / 贴进 AI 上下文）时看 [`../../openspec/specdesk/architecture/0.1.0-baseline.md`](../../openspec/specdesk/architecture/0.1.0-baseline.md)：架构图与试穿流程图各一张 ASCII 图，和这里的 SVG 由同一份 `model.toml` 口径支撑。

## AI 读

1. `INDEX.md`：29 个模块一览 + 不变量总表 + 踩坑总表。
2. `modules/<id>.md`：单模块卡片（入口 / 改这里时一起看 / 负责 / 不负责 / 不变量 / 踩过的坑 / 怎么验证 / 关联变更）。

## 维护

```bash
python3 scripts/render-design.py --png   # 重新生成全部产物；会校验 entry 路径是否存在
```

要 Python 3.11+（用 `tomllib`）和 graphviz 的 `dot`。新增功能 = 在 `model.toml` 加一个 `[[module]]`，
删功能 = 删掉那条并重跑（入口文件不存在会直接报错，防止台账漂移）。

## 文件

| 文件 | 说明 |
|---|---|
| `model.toml` | 事实源：surface / module / contract / decision |
| `product-map.{dot,svg,png}` | 产品地图：四个面各一列，颜色=状态 |
| `architecture.{dot,svg,png}` | 架构分层 + 接口契约 + mock/真实 API 可换 |
| `flow.{dot,svg,png}` | 点一件单品到画布换装的完整链路 |
| `index.html` | 单页，内嵌 model 数据，四页签 |
| `INDEX.md`、`modules/` | 给 AI 的索引与模块卡片 |
