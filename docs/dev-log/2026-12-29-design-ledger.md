# 功能与架构设计台账（2026-12-29）

## 目标

同一套东西同时服务两种读者：

- 人能一眼看懂「现在有哪些功能、走到哪一步、链路怎么走」；
- AI 开发时能定位「改哪个文件、不许破什么、怎么验证、别踩哪些坑」。

## 结论：一份事实源 + 两种投影

| 层 | 文件 | 读者 |
|---|---|---|
| 事实源 | `docs/design/model.toml` | 人和 AI 都只改这里 |
| 投影：图 | `docs/design/{product-map,architecture,flow}.svg` / `.png` | 人 |
| 投影：页面 | `docs/design/index.html`（四页签 + 可搜索台账） | 人 |
| 投影：给 AI | `docs/design/INDEX.md`、`docs/design/modules/<id>.md` | AI |
| 约束 | `scripts/render-design.py` 校验 `entry` 是否存在 | 构建期 |

## 模块卡片字段

`id / name / surface / layer / status / entry / owns / not_owns / invariants / pitfalls / verify / changes`

其中三段是「人看」与「AI 看」差别最大的地方，必须写：

- `not_owns`：边界。AI 最容易越界（在 App 里加编号、把成品写库）。
- `invariants`：不能破的约定。
- `pitfalls`：已经踩过的坑，别再踩一遍。

## 本次沉淀的 4 个坑（全部进 model.toml）

1. 画布比 2:3 窄时，成品用 `fit` 只占 79% 高度 → 出图瞬间模特变小。改用 `fill`（只裁两侧）。
2. 缓存目录 `tryon/` 里全是同一套默认图，不清掉会一直读旧图 → 换 `tryon-v2` 并自动删旧目录。
3. 服务地址为空时 `autoGenerateIfNeeded` 静默 return，用户以为点单品没反应 → 空态直接说没配地址。
4. 鞋目录没有 `front.jpg`，指纹索引必须收录每件的所有视图，否则按图认单品会错配品类。

## 渲染工具链的坑（写进 design.md）

- `subgraph cluster_app-ios` 里的 `-` → dot 语法错误，cluster 名必须加引号。
- HTML-like label 里裸 `>` → 语法错误，必须写 `&gt;`。
- cluster 内没有边时所有节点被压成一行 → 加 `style=invis` 定序边。
- `splines=ortho` 不支持边标签 → 时序图不用 ortho。
- 本机无 PyYAML（PEP 668 拦 pip），所以事实源用 TOML（`/usr/local/bin/python3` 3.12 自带 `tomllib`）。

## 怎么用

```bash
python3 scripts/render-design.py --png   # 重新生成图 + 页面 + AI 卡片，并校验入口路径
open docs/design/index.html              # 人看
```

## 未做

- 未把渲染接进 `scripts/run-autotest.sh`（会改测试脚本退出码语义，先不动）。
- `docs/architecture.md` 与 `docs/assets/architecture.svg` 仍是旧版（未跟踪、未提交），
  内容已被新台账取代，等确认后删除。
