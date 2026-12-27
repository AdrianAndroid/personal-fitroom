# 阶段 1：录入优先的资源模型 + 统一仓库

## 做了什么

- 新增 `WardrobeItem`：衣服、配件、人像统一一条记录（`source: seed|user`、`kind`、`slot`、`views` 按方位）。
  方位缺失有 `closestView(to:)` 回退，正/背面为图集左/右半时用 `ItemView.crop` 表达。
- 新增 `ItemRepository` + `ItemSource`：`SeedItemSource`（包内只读）+ `LibraryItemSource`
  （`Application Support/Library/{items,avatars}/<id>/item.json`，可写）。用户项在上、种子在下，id 前缀互不覆盖。
- `scripts/gen-seed.py`：从原硬编码目录生成 `Resources/seed-items.json`（18 件单品 + 1 个内置人像，
  人像 8 方位指向 `Views/gt-jn-af1/*.jpg`）。内置素材从此是一批种子数据。
- `GarmentCatalog.all` 改为读仓库；硬编码清单降级为「种子文件缺失」时的兜底。
- `GarmentAsset` 的 id 去 `seed:` 前缀，旧快照、`combos.json` 短代号全部不受影响。

## 验收（真机 iPhone 11，全自动）

33 个单测 + UI 测试全过。新增 5 条：
- 种子来自 JSON（19 条）且仓库为空时回落硬编码；
- 种子的方位图 URL 真能打开，背面是图集右半；
- 用户库 item 能从磁盘读出来，`user:` 前缀不顶掉种子，`isFrontOnly` 为真；
- 只有正面时取侧面退回正面并告知实际方位；
- 空 `Library/` 等于纯内置测试版（19 条）。
