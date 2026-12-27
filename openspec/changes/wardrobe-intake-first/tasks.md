# Tasks

## 1. 模型与仓库（内部打通，UI 不变）
- [ ] 1.1 新增 `WardrobeItem`（含 `source/kind/slot/views/cutout/anchors`）与 JSON 编解码
- [ ] 1.2 新增 `ItemSource` 协议 + `SeedSource`（Bundle/Seed）+ `LibrarySource`（Application Support/Library）
- [ ] 1.3 `ItemRepository`：`allItems(slot:)` / `item(id:)` / `imageURL(for:angle:)` / `save` / `delete` / `duplicateToLibrary`
- [ ] 1.4 脚本 `scripts/gen-seed.py`：从现有 `GarmentCatalog` 24 件 + `Views/` 648 张生成 `Seed/items/*/item.json` 与 `Seed/looks/index.json`
- [ ] 1.5 `GarmentCatalog` 改为「从仓库读并缓存」，保留 `asset(id:)` / `defaultSelections` 同名 API

## 2. 页面改读仓库（内置=seed，行为不变）
- [ ] 2.1 衣橱：列表来源改为 `repository.allItems`，加「我的 / 内置」分区与来源角标
- [ ] 2.2 试穿：`TryOn2DLibrary.options` 改由仓库提供；解析链下沉到 `Seed/looks/index.json`
- [ ] 2.3 搭配：封面解析走同一仓库；旧 `assetID` 加 `seed:` 前缀归一化，老快照可读
- [ ] 2.4 设置「关于」：素材条数改为 `内置 N / 我的 M`，数据来自仓库

## 3. 衣服录入（阶段 3）
- [ ] 3.1 衣橱＋菜单：拍照 / 相册（`PhotosPicker` + 相机权限文案）
- [ ] 3.2 拍摄引导页：平铺/上身的对齐框，提示「拍满、纯色背景」
- [ ] 3.3 本地抠图：`VNGenerateForegroundInstanceMaskRequest` 出 alpha PNG，失败时给「手动擦除」
- [ ] 3.4 录入表单：类别、名称、颜色；落 `Library/items/<uuid>/`
- [ ] 3.5 入库后出现在衣橱与选择器，角标「我的 · 仅正面」

## 4. 人像录入（阶段 4）
- [ ] 4.1 设置/衣橱新增「我的人像」，支持拍照或选图
- [ ] 4.2 4a：仅正面基座打通（试穿页顶部可切「我的人 / 测试人偶」）
- [ ] 4.3 4b：接生成服务出 8 方位（单独评估费用与配额后开）

## 5. Look 缓存与分层合成（预览档）
- [ ] 5.1 `LookKey` / `LookResolution` / `LookResolver` 四级解析（Library 缓存 → Seed 索引 → 合成 → pending）
- [ ] 5.2 分层合成：人像基座 + item cutout + anchors 变换，输出标「预览」
- [ ] 5.3 合成结果落 `Library/looks/<hash>/`，命中后按 cached 展示
- [ ] 5.4 缓存上限与清理（默认 200MB，超出按 LRU 清）

## 6. 生成档（付费，显式触发）
- [ ] 6.1 pending 状态提供「生成这一套」按钮，展示预计费用
- [ ] 6.2 生成结果入库为 cached look，写 `source: generated`

## 7. 验收（真机 iPhone 11）
- [ ] 7.1 删掉 `Library/` 后行为与今天一致（内置测试版可用）
- [ ] 7.2 录入一件自己的上衣 → 衣橱、选择器、搭配三处都能看到并选中
- [ ] 7.3 录入自己的人像 → 能在试穿页切换，旧缓存不串图
- [ ] 7.4 单测覆盖：仓库双源回落、旧 id 归一化、Look 四级解析、缓存清理
