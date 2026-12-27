# Tasks

## 1. 模型与仓库（内部打通，UI 不变）
- [ ] 1.1 新增 `WardrobeItem`（`source/kind/slot/views` 已有；`cutout/anchors` 留给阶段 5）与 JSON 编解码
- [x] 1.2 新增 `ItemSource` 协议 + `SeedSource`（Bundle/Seed）+ `LibrarySource`（Application Support/Library）
- [x] 1.3 `ItemRepository`：`allItems(slot:)` / `item(id:)` / `imageURL(for:angle:)` / `save` / `delete` / `duplicateToLibrary`
- [ ] 1.4 脚本 `scripts/gen-seed.py`：从现有 `GarmentCatalog` 24 件 + `Views/` 648 张生成 `Seed/items/*/item.json` 与 `Seed/looks/index.json`
- [x] 1.5 `GarmentCatalog` 改为「从仓库读并缓存」，保留 `asset(id:)` / `defaultSelections` 同名 API

## 2. 页面改读仓库（内置=seed，行为不变）
- [x] 2.1 衣橱：列表来源改为 `repository.allItems`，加「我的 / 内置」分区与来源角标
- [ ] 2.2 试穿：`TryOn2DLibrary.options` 改由仓库提供；解析链下沉到 `Seed/looks/index.json`（已加 864 组合基线测试兜底，下沉未做）
- [x] 2.3 搭配：封面解析走同一仓库；旧 `assetID` 加 `seed:` 前缀归一化，老快照可读
- [x] 2.4 设置「关于」：素材条数改为 `内置 N / 我的 M`，数据来自仓库

## 3. 导入向导（多方位图片，本版唯一的录入入口）
- [x] 3.1 `ItemImporter`：接收「类型 + 图片列表 + 方位映射 + 元数据」，拷贝进 `Library/` 并写 `item.json` / `look.json`
- [x] 3.2 方位自动分配：文件名关键词表 + 按选中顺序补空位 + 冲突落「未使用」
- [x] 3.3 向导 UI：选类型 → 选图（PhotosPicker / 文件）→ 分配方位 → 命名与预览 → 落库（本版只接了相册）
- [x] 3.4 衣橱「＋」菜单换成「导入图片」，去掉「拍照录入（后续开放）」占位
- [ ] 3.5 只导 1 张也允许入库，衣橱标「仅正面」（已支持）；后续可「补方位」（未做）
- [x] 3.6 导入的平铺衣服在 UI 明确提示「暂不能穿到身上」，不误导

## 4. 人像参与试穿
- [x] 4.1 试穿页顶部新增人像切换（测试人偶 / 我的人）
- [x] 4.2 人像缺方位时用最接近的已有方位，并在画布角上标注缺哪面
- [ ] 4.3 `LookKey` 带 `avatarID`，换人像后旧缓存不串图

## 4b. 造型（整套效果图）
- [x] 4b.1 导入一套造型 → `Library/looks/`，搭配页新增「我的造型」分组
- [x] 4b.2 造型详情：8 方位翻看、存相册、分享
- [x] 4b.3 造型暂不反推单品配方（等生成档/分层合成后再考虑）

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
- [ ] 7.2 录入一件自己的上衣 → 衣橱、选择器、搭配三处都能看到并选中
- [ ] 7.3 录入自己的人像 → 能在试穿页切换，旧缓存不串图
- [x] 7.4 单测覆盖：仓库双源回落、旧 id 归一化、解析基线（Look 四级解析与缓存清理待阶段 5）
