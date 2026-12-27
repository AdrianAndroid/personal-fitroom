# Personal FitRoom 项目规则

## 自动化测试后的数据规则（必须遵守）

1. **自动化测试跑完后，App 不得是空库**。必须保留完整测试数据：
   - 1 个 8 方位人像（`test-assets/avatars/model-001`）
   - 6 个槽位各 3 件单品，共 18 件（`test-assets/garment-multiview/` 全量）
   - 3 套预置搭配（日常通勤 / 周末休闲 / 街头运动）
   - 服务地址自动填当前 Mac 局域网 IP，默认选中一套可生成的搭配
2. **成品可清空**：`LocalSnapshot.results = []`，成品 Tab 回到「去试穿」空态，不保留上次测试生成的成品。
3. 统一用 `./scripts/run-autotest.sh` 跑自动化测试：它在测试结束后（无论成败）自动调用
   `python3 scripts/seed-test-data.py` 恢复上述测试数据并清空成品。
   单独跑 `xcodebuild test` 时，也要在结束后执行一次 `seed-test-data.py`。
4. **不要再卸载 App 来「恢复空库」**。测试数据只写进设备沙盒
   `Application Support/Library/`，不进 App bundle，保持「包内零试衣素材」口径。

## 真实数据规则（必须遵守）

1. **一切 UI 图标/缩略图只来自真实录入**：侧边栏与单品选择卡的图一律由
   `ItemRepository.shared.thumbnail(legacyID:)` 从沙盒 `Application Support/Library/` 读取；
   有真实图就显示，没有就**不画假图标、不占位**，禁止用 SF Symbol 冒充单品图或读 bundle 图集。
2. **侧边栏只列真实录入过的槽位**：某槽位一件都没录入时，该行不出现。
3. **录入页不画模拟「方位式样图」**：空槽只给「＋」和方位文字提示；已填槽显示用户选的真实照片。
4. App 代码中不得保留内置示例/种子/占位单品（`GarmentCatalog.placeholder`、`SeedBootstrap`、
   `GarmentTextures`、`TryOn2DGuideGlyph` 已删除）。

## 其他口径

- 3D 已归档到 `archive/3d-studio`，当前 App 只有 成品 / 2D 试穿 / 衣橱 三个 Tab。
- 成品唯一来源是服务返回，持久保存在 `Application Support/FitRoom/Results/<成品 id>/`；
  App 侧不出现服务编号。
- 详细口径与运行方式见 [README.md](README.md)。
