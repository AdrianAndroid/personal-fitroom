# 设计台账 · 技术设计

## 为什么不是手写 Markdown

手写文档一定会和代码漂移，且没人愿意维护两份。所以只维护一份结构化事实源，
其余全部是生成物；生成时顺带做存在性校验，漂移立刻变成构建错误。

## 为什么是 TOML

- 本机 `/usr/local/bin/python3` 是 3.12，`tomllib` 内置，读 TOML 零依赖；
- PyYAML 装不上（PEP 668），也不值得为一张图引入依赖；
- TOML 的 `[[module]]` 数组天然对应"一个模块一条记录"。

## 为什么是 graphviz

`dot` 本机已有（13.0.0），SVG 输出可点（节点带 `URL=`，点节点直接跳源码），
PNG 便于在聊天/文档里贴。`mmdc` 没装，且 mermaid 的自动布局不适合"四泳道 + 分层"这种固定骨架。

布局踩坑记录（都已固化进脚本）：

- `subgraph cluster_app-ios` 里的 `-` 会语法错误 → cluster 名要加引号；
- HTML-like label 里裸 `>` 会语法错误 → 写 `&gt;`；
- 同一 cluster 内没有任何边时，所有节点会被压到同一个 rank → 列内要加 `style=invis` 的定序边；
- 正交边（`splines=ortho`）不支持边标签 → 时序图不用 ortho。

## 三张图各自的职责

| 图 | 回答什么 | 给谁 |
|---|---|---|
| `product-map.svg` | 现在有哪些功能、各自什么状态、属于哪个面 | 人（产品视角） |
| `architecture.svg` | 分层、依赖方向、接口契约、mock/真实 API 怎么换 | 人 + AI（改哪层） |
| `flow.svg` | 点一件单品到画布换装的每一步，谁做、落到哪 | AI（改链路） |

## 防漂移

`check_entries()` 校验 `entry` 与 `verify` 路径存在。下一步可把
`python3 scripts/render-design.py` 接进 `scripts/run-autotest.sh`，让漂移在 CI 阶段就失败
（本次未接，避免影响既有测试脚本的退出码语义）。
