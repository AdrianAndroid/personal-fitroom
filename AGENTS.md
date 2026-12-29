# 给 AI 的入口（AGENTS.md）

本文件与 [CLAUDE.md](CLAUDE.md) 是同一套规则的两个入口，任选其一读，不要各写一套。

## 先读哪三样

1. [CLAUDE.md](CLAUDE.md) —— 硬规则：包内零素材、素材只来自相册、成品只落 `Caches/tryon-v2`、
   App 侧不出现服务编号、测后必须留测试数据。
2. [docs/design/INDEX.md](docs/design/INDEX.md) —— 29 个模块清单 + 不变量总表 + 踩坑总表（约 3k token）。
3. [docs/design/modules/<id>.md](docs/design/modules/) —— 命中哪个模块就读哪张卡（约 340 token/张）。

## 改之前

- 卡片里 **不负责** = 边界，**不变量** = 不能破的约定，**踩过的坑** = 别再踩，
  **改这里时一起看** = 联动模块，改一处要连着改另一处。
- 改完跑卡片里 **怎么验证** 指定的测试。

## 改之后

- 更新 `docs/design/model.toml` 对应模块，然后 `python3 scripts/render-design.py --png`。
  脚本会校验 `entry` 路径是否还存在；报错说明台账和代码漂移了，先修台账再提交。
- 人的视图是 `docs/design/index.html`（浏览器打开），图在 `docs/design/*.svg`。

## 不要做

- 不要手改 `INDEX.md` / `modules/*.md` / `index.html` / `*.svg`（都是生成物）。
- 不要在 App 里出现素材编号、不要在 App bundle 里放任何素材、不要把成品写进数据库。

<!-- specdesk:governance:start -->
## SpecDesk 项目治理

- 重要变更先写 OpenSpec 提案、设计、规范与任务，再实现。
- 需求变更写到 `openspec/changes/`，正式需求写到 `openspec/specs/`。
- 代码规范：`openspec/specdesk/standards/`；架构：`openspec/specdesk/architecture/`；架构决策记录：`openspec/specdesk/adr/`。
- 重要架构变化新增快照。除非用户明确授权，不修改、不删除、不重命名已有基线和历史快照。当前架构说明不是历史快照。
- 正式版本按版本号留档，未发版的重要变化记录为里程碑，不虚构版本号。
- 严格校验：`specdesk change validate <变更 ID>`。
<!-- specdesk:governance:end -->
