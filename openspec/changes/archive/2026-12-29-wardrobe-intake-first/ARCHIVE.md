# 归档说明：wardrobe-intake-first

- 归档批次：`2026-12-29`
- 首提日期：2026-12-27
- 最后改动：2026-12-27
- 最后提交：0dde088 docs(spec): 按「成品层撤除 + 示例素材首启代填」修正 wardrobe-intake-first 规格
- 任务完成度：27/37（部分完成）
- 规格去向：`openspec/specs/wardrobe-intake-first/spec.md`

## 归档时仍未勾选的任务（原样保留，未虚构完成）

- 2.2 试穿：`TryOn2DLibrary.options` 改由仓库提供；解析链下沉到 `Seed/looks/index.json`（已加 864 组合基线测试兜底，下沉未做）
- 4.3 `LookKey` 带 `avatarID`，换人像后旧缓存不串图
- 5.1 `LookKey` / `LookResolution` / `LookResolver` 四级解析（Library 缓存 → Seed 索引 → 合成 → pending）
- 5.2 分层合成：人像基座 + item cutout + anchors 变换，输出标「预览」
- 5.3 合成结果落 `Library/looks/<hash>/`，命中后按 cached 展示
- 5.4 缓存上限与清理（默认 200MB，超出按 LRU 清）
- 6.1 pending 状态提供「生成这一套」按钮，展示预计费用
- 6.2 生成结果入库为 cached look，写 `source: generated`
- 8.7 删除条目时提示「会失去 N 套搭配」（依赖解析器反查，未做）
- 8.8 衣橱全删光后的空态引导去录入（未做）

## 说明

- 本目录是历史记录，**不要再改**；需要变更就开新变更目录。
- 提案 / 设计 / 任务正文保持归档时的样子；规格增量已合并进 `openspec/specs/`。
