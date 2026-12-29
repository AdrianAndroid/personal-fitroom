# Personal FitRoom 项目规则

## 模拟也必须照真实环境走（必须遵守）

1. **mock 只替换外部依赖，不简化流程**。模拟出图服务要照真实接口的入参、出参、错误码、
   延迟形态实现；模拟相册要真的往设备相册放图再从真实选择器选；自动化点击要走真实界面链路。
2. **不得为方便测试放宽真实约束**：不缩短真实等待、不跳过校验步骤、不用测试专用捷径替代
   用户路径、不给 App 加「测试模式」绕过业务规则。
3. **验收依据必须来自真实链路**：夹具、预置沙盒、注入替身只作快速回归，不能当作
   「录入/上传/出图已验证」的证据。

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

## 设计台账读取协议（改代码前必须走一遍）

事实源只有一个文件：`docs/design/model.toml`。图与文档都是它的投影，不要手改。

1. 先在 `docs/design/INDEX.md` 里找命中的模块 id（29 个模块，按面分组）。
2. 读 `docs/design/modules/<id>.md`，重点看四段：**不负责**（边界）、**不变量**（不能破）、
   **踩过的坑**（别重复踩）、**怎么验证**（改完跑哪个测试）。
3. 动手改。改完更新 `docs/design/model.toml` 里对应模块（状态、负责、入口、坑），
   然后跑 `python3 scripts/render-design.py` 重新生成图与卡片。
4. 渲染脚本会校验每个 `entry` 路径是否真实存在；报错说明台账和代码漂移了，先修台账。
5. 给人看的效果在 `docs/design/index.html`（浏览器直接打开），三张图是
   `product-map.svg` / `architecture.svg` / `flow.svg`。

## 其他口径

- 3D 已归档到 `archive/3d-studio`，当前 App 三个 Tab：2D 试穿（第一）/ 衣橱 / 成品（第三）。
- 成品层回归（2026-12-30，见 `openspec/changes/results-tab-restore/`）：一套组合一条 `SavedResult` 记录 + 一个独立目录
  `Application Support/FitRoom/Results/<uuid>/`，8 张方位图存目录里；命中既有记录只读不写盘、不请求服务；
  「重新生成」按同一组合覆盖同一条记录的 8 张图（写 `<id>.tmp` 后整体替换，旧图删掉）；记录清单随 `LocalSnapshot` 落库，图片绝不进库。
- 成品唯一来源是服务返回：App bundle 不打包任何成品图与素材；`Caches/tryon-v2` 只作为旧版迁移来源，迁完即删。
- 素材唯一来源是系统相册，存 `Application Support/Library/{items,avatars}/`；App 侧不出现服务编号。
- 详细口径与运行方式见 [README.md](README.md)。
