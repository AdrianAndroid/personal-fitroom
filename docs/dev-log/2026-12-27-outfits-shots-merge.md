# 「搭配」和「成片」合成一个 Tab

## 之前的问题

- 「搭配」：`saveCurrentOutfit` 在生产代码里没有任何调用方，真机永远是空列表。
- 「成片」：只读随包的 6 条示例，和用户的选择无关，也不能新增。
- 两个 Tab 都只有列表，用户分不清也看不出差别。

## 现在的结构

4 个 Tab → 3 个：`2D 试穿 / 衣橱 / 搭配`，「搭配」里用分段控件分两种状态：

- **我的搭配**（可继续编辑的配方）：封面用真实 2D 整图（走 `TryOn2DLibrary.resolve` + `.front`），
  显示名称、单品清单、更新时间；点击 → `model.open` 并跳回试穿页继续改；
  左滑/长按 → 存成片 / 重命名 / 删除。
- **成片**（已经定稿的图）：我的成片（本地记录）在上、内置示例在下；
  点开可存相册、分享、删除。

## 数据与联动

- `Shot`：只记 `folder + angle + name + createdAt`，图仍在 bundle 里，不用复制一份到沙盒。
- `LocalSnapshot` 升 v2，新增 `shots`；`schemaVersion == 1` 的老文件按「0 条成片」迁移，不报错、不丢搭配。
- 试穿页首次与 `StudioViewModel` 打通：`TryOn2DView(model:)` 在 `onAppear` 和 `currentOutfitID` 变化时回读
  `selections`，选中单品时写回 `model.select`，上装/外套互斥（选一个清另一个）。
- 试穿页顶部新增「存为搭配」，名字取当前单品拼串（如「灰色短袖 · 牛仔裤 · 白色 AF1」）。

## 验证

真机 iPhone 11：21 单测 + 2 UI 测试全过。新增 3 个：
- `testSaveSelectionAsOutfitUsesAutoName`：自动命名、连存两次是两条、重载后仍在。
- `testShotsPersistAndDelete`：成片排序、落盘、删除后仍持久。
- `testSchemaV1SnapshotMigratesWithEmptyShots`：v1 老文件迁移成 0 条成片且不报警。
