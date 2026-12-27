# Tasks

## 1. 模型与仓库（内部打通，UI 不变）
- [x] 1.1 新增 `WardrobeItem`（`source/kind/slot/views` 已有；`cutout/anchors` 留给阶段 5）与 JSON 编解码
- [x] 1.2 新增 `ItemSource` 协议 + `SeedSource`（Bundle/Seed）+ `LibrarySource`（Application Support/Library）
- [x] 1.3 `ItemRepository`：`allItems(slot:)` / `item(id:)` / `imageURL(for:angle:)` / `save` / `delete` / `duplicateToLibrary`
- [x] 1.4 脚本 `scripts/gen-seed.py`：从现有 `GarmentCatalog` 24 件 + `Views/` 648 张生成 `Seed/items/*/item.json` 与 `Seed/looks/index.json`
- [x] 1.5 `GarmentCatalog` 改为「从仓库读并缓存」，保留 `asset(id:)` / `defaultSelections` 同名 API

## 2. 页面改读仓库（内置=seed，行为不变）
- [x] 2.1 衣橱：列表来源改为 `repository.allItems`（此后不再分「我的 / 内置」，示例素材播种后就是我的）
- [ ] 2.2 试穿：`TryOn2DLibrary.options` 改由仓库提供；解析链下沉到 `Seed/looks/index.json`（已加 864 组合基线测试兜底，下沉未做）
- [x] 2.3 搭配：封面解析走同一仓库；旧 `assetID` 加 `seed:` 前缀归一化，老快照可读
- [x] 2.4 设置「关于」：素材条数改为 `内置 N / 我的 M`，数据来自仓库

## 3. 导入向导（多方位图片，本版唯一的录入入口）
- [x] 3.1 `ItemImporter`：接收「类型 + 图片列表 + 方位映射 + 元数据」，拷贝进 `Library/` 并写 `item.json` / `look.json`
- [x] 3.2 方位自动分配：文件名关键词表 + 按选中顺序补空位 + 冲突落「未使用」
- [x] 3.3 录入 UI（重写成故事板单页）：一页 8 个方位空槽，空格虚线＋、放入即预览、点已填图可删/换，顶部「一次选多张」按序补位，底部「完成」入库
- [x] 3.4 衣橱左上角「＋」弹系统 popover，只有「录入人像 / 录入衣服」两项，选完直达方位空槽页
- [x] 3.5 只导 1 张也允许入库，衣橱标「仅正面」（已支持）；后续可「补方位」（未做）
- [x] 3.6 导入的平铺衣服在 UI 明确提示「暂不能穿到身上」，不误导

## 4. 人像参与试穿
- [x] 4.1 试穿页顶部新增人像切换（测试人偶 / 我的人）
- [x] 4.2 人像缺方位时用最接近的已有方位，并在画布角上标注缺哪面
- [ ] 4.3 `LookKey` 带 `avatarID`，换人像后旧缓存不串图

## 4b. 造型 / 成品层（已整体撤除）
- [x] 4b.0 按「这个 app 就是散装然后搭配，有成品全是测试用的」定调，删掉 `Shot` / `OutfitLook` / 造型页 / 造型详情 / `WardrobeKind.look` / `LocalSnapshot.shots`，搭配页只留「我的搭配」
- [~] 4b.1 造型导入（随造型层一起撤除，不再做）
- [~] 4b.2 造型详情（同上）
- [~] 4b.3 造型反推配方（不做）

## 5. Look 缓存与分层合成（预览档）
- [ ] 5.1 `LookKey` / `LookResolution` / `LookResolver` 四级解析（Library 缓存 → Seed 索引 → 合成 → pending）
- [ ] 5.2 分层合成：人像基座 + item cutout + anchors 变换，输出标「预览」
- [ ] 5.3 合成结果落 `Library/looks/<hash>/`，命中后按 cached 展示
- [ ] 5.4 缓存上限与清理（默认 200MB，超出按 LRU 清）

## 6. 生成档（付费，显式触发）
- [ ] 6.1 pending 状态提供「生成这一套」按钮，展示预计费用
- [ ] 6.2 生成结果入库为 cached look，写 `source: generated`

## 7. 验收（真机 iPhone 11）
- [x] 7.1 删掉 `Library/` 后行为与今天一致（空库回落 19 件种子，已测）
- [x] 7.2 录入一件自己的上衣 → 衣橱、选择器（`GarmentCatalog` 桥用去前缀 legacy id）、搭配三处都能看到并选中
- [x] 7.3 录入自己的人像 → 能在试穿页切换（`testAvatarSelectionPersists`）
- [x] 7.4 单测覆盖：仓库双源回落、旧 id 归一化、解析基线（Look 四级解析与缓存清理待阶段 5）

## 8. 录入优先收口（2026-12-27 本轮）
- [x] 8.1 「内置服装」概念取消：首启 `SeedBootstrap.runIfNeeded()` 把 19 条示例素材**以用户录入的方式**写进 `Library/`，可删、可改名、重启不复活
- [x] 8.2 `Library/.seeded` 标记：播种后只读我的库，未播种时种子才作兜底
- [x] 8.3 设置里「重新导入示例素材」＝ `SeedBootstrap.reimport()`，只补缺失的那几件
- [x] 8.4 录入图统一降采样（长边 2048 + JPEG 0.9）
- [x] 8.5 老快照残留 `shots` 段静默忽略，升级不报警
- [x] 8.6 真机验收：46 单测 + 4 UI 测试全绿，已装机启动
- [ ] 8.7 删除条目时提示「会失去 N 套搭配」（依赖解析器反查，未做）
- [ ] 8.8 衣橱全删光后的空态引导去录入（未做）
