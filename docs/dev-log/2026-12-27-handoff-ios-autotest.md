# 交接：FitRoom iOS 自动化测试已跑通，剩图标与真机验收

> 写于 2026-12-27。给接手会话/工程师看的当前状态与下一步。仓库 `/Users/zhaojian/code/personal-fitroom`，分支 `main`。

## 一、现在是什么状态（一句话）

App 已是「包内零素材」形态（素材只从相册录入、成品只来自本地 mock 服务并落 Caches），本地模拟出图服务 `tools/mock-tryon-api/` 常驻 8787 端口可用；**自动化测试刚修完并全绿**（单元 36 条 + UI 5 条）。

> 2026-12-27 后续收尾已完成：App 图标、两个编译 warning、README 与 dev-log 过时口径（见
> `docs/dev-log/2026-12-27-app-icon-and-docs-cleanup.md`）。**当前仅剩真机全流程人工验收 `6.1`。**

## 二、本轮刚做完的事（测试从失败到全绿）

原来 `xcodebuild test` 是 **TEST FAILED**：`FitRoomTests.swift` 还在引用已删除的图库 API（`allCombos`、`combo`、`code(for:)`、`bundleStats`、`guideImage`、`garmentGuideImage`、`image(for:angle:)`），`FitRoomUITests.swift` 还在断言已撤掉的「搭配 Tab / 只看能出图开关」。

处理方式：**删过时用例，按新口径补新用例**，不是删测试充数。

`apps/ios/FitRoomTests/FitRoomTests.swift`（原 884 行 → 现约 560 行）

- 删除整类：`PickerAvailabilityTests`（isExact 过滤已撤）、`ResolveBaselineTests`（864 组合基线已不存在）、`SeedBootstrapTests`（种子播种已停用）、`GuideThumbnailTests`（guide 图已改为代码绘制矢量图）。
- 删除单条：`testEverySlotHasAtLeastOneBuiltInAsset`、`testEveryAssetTextureIsBundled`、`testEveryTryOn2DComboIsBundled`、`testResolvePicksAccessoryImages`、`testIsExactFiltersStandInCombos`、`testEveryTryOn2DComboHasEightViewImages`、`testBundleStatsAreReal`、`testSeedItemsComeFromJSONNotHardcoded`、`testSeedImageURLsResolve`、`testEmptyLibraryFallsBackToBuiltin`。
- 改造依赖内置单品的用例：`testReplacingAndRemovingSlotsAreIndependent`、`testAccessorySlotsDoNotTouchClothingSlots`、`testDraftAndOutfitsSurviveReload`、`testSaveSelectionAsOutfitUsesAutoName`、`testUserLibraryItemsAreReadFromDisk` —— 改成**测试内自造 `GarmentAsset` 夹具**（`id: "user:*"`），不再从 `GarmentCatalog` 里 `XCTUnwrap` 内置 id。理由：catalog 现在等于「用户在模拟器沙盒里录过什么」，测试跑起来会因机器不同而飘。
- 新增 4 个类、共 12 条：
  - `TryOn2DCacheTests`：签名稳定且对「加包 / 换人像」敏感、签名恒 17 字符、存取回读、`stats` 计数、**缺方位退正面**、`clear()` 清空。
  - `TryOn2DServiceConfigTests`：`baseURL(from:)` 去空格与尾斜杠、空串与缺 scheme 返回 nil。
  - `EmptyLibraryTests`：内置单品 id 全部查不到、`placeholder` 可用、`defaultSelections` 只指向真实存在的单品、`TryOn2DLibrary.options` 里没有 `seed:` 前缀。
  - `TryOn2DCacheResolutionTests`：没缓存 → `resolve` 不可用且 `folder == nil`；写进缓存后能命中同一签名。

`apps/ios/FitRoomUITests/FitRoomUITests.swift`

- `testTabsExposeOnlyTwoDTryOn`：改为断言只剩「2D 试穿 / 衣橱」、没有「3D 试穿」和「搭配」Tab；空库时画布给 `tryOn2DMissing` 空态、**不应存在 `tryOn2DImage`**（防止又把别人的成品图塞回包里）。
- `testSettingsSheetOpensAndJumpsToOutfits` → 重写为 `testSettingsSheetOpensAndSavesServiceURL`：齿轮打开设置、`settingsOnlyCompatible`/`settingsShotsCount`/`settingsOutfitsCount` 都不该存在；填服务地址 → 完成 → 重开设置地址还在（验证 `AppSettings.serviceBaseURLRaw` 持久化）。
- 另外 3 条（切方位、衣橱 ＋ 进录入、人像 8 方位）逻辑没动，因为 UI 本身没变。

## 三、验证结果（可复现）

```bash
cd /Users/zhaojian/code/personal-fitroom

# 单元测试
xcodebuild test -project apps/ios/FitRoom.xcodeproj -scheme FitRoom \
  -destination 'platform=iOS Simulator,id=389C497D-FE38-4F10-A8B1-97F3B68601BB' \
  -derivedDataPath /tmp/fr-test CODE_SIGNING_ALLOWED=NO -only-testing:FitRoomTests
# → Executed 36 tests, with 0 failures … ** TEST SUCCEEDED **

# UI 测试（约 90 秒）
xcodebuild test -project apps/ios/FitRoom.xcodeproj -scheme FitRoom \
  -destination 'platform=iOS Simulator,id=389C497D-FE38-4F10-A8B1-97F3B68601BB' \
  -derivedDataPath /tmp/fr-test CODE_SIGNING_ALLOWED=NO -only-testing:FitRoomUITests
# → Executed 5 tests, with 0 failures … ** TEST SUCCEEDED **

# 服务端契约测试（24 条断言，自带临时实例）
./scripts/test-mock-api.sh
```

实测：单元 36/36、UI 5/5、服务端 24/24 全绿。

## 四、下一步该干的（按优先级）

### 1. App 图标（已完成，见 `2026-12-27-app-icon-and-docs-cleanup.md`）

~~现状：`apps/ios` 下**没有任何 `.xcassets`**，`FitRoom/Resources/` 只有 `Info.plist`；`project.yml` 没引用 asset catalog。~~

做法：

1. 新建 `apps/ios/FitRoom/Resources/Assets.xcassets/Contents.json`、`AppIcon.appiconset/Contents.json`（Xcode 15+ 单尺寸写法：`{"images":[{"filename":"icon-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"}]}`）、放一张 **1024×1024、无 alpha** 的 PNG。
2. `./scripts/generate-project.sh` 重新生成工程（XcodeGen 会自动收录 `.xcassets`）。
3. 验证构建产物里出现 `Assets.car`：`find /tmp/fr-dd/Build/Products/Debug-iphoneos/FitRoom.app -name "Assets.car"`，并顺手复核包内仍然 **0 张 jpg/png/usdz/json**（零素材口径不能因为加图标破掉——图标在 `Assets.car` 里，不是裸 png）。
4. 图标语义建议：浅色背景 + 「衣服/人形」极简剪影，不要文字；配色跟 `FitRoomTheme.accent` 一致。

### 2. 真机全流程验收（OpenSpec 里 `6.1` 还没勾）

`openspec/changes/app-no-bundled-assets/tasks.md` 6.1：空库 → 录一件衣服 → 录人像 → 试穿出 8 图 → 重启仍在。

- `xcrun devicectl list devices` 能看到 `zhaojian的iPhone / iPhone 11`，但 `xcodebuild -showdestinations` 只列模拟器 → 需要用户先在 Xcode 里手动点一次运行，建立信任/描述文件；之后才能脚本化 `devicectl install`。
- 真机联调要点：手机和 Mac 同一 WiFi；App 设置页填 `http://<Mac 局域网 IP>:8787`（当前 Mac 是 `192.168.18.180`，可能变，用 `route -n get default | awk '/interface:/{print $2}' | xargs ipconfig getifaddr` 确认）；`Info.plist` 已加 `NSLocalNetworkUsageDescription` 与 `NSAllowsLocalNetworking`，首次联网需点系统「允许 FitRoom 使用无线数据？」。
- 验收素材在 `test-assets/`：人像 `avatars/model-001/views/03-front.png`，衣服 `garment-multiview/{09-green-hoodie,01-jeans,03-sneakers,04-leather-bag,05-sunglasses}/front.jpg`。先手动存进相册，再从衣橱 ＋ 录入。

### 3. 收尾（已完成）

- 两个 warning 已清：`ItemRepository.swift:62`（`folder`）、`ImportWizardView.swift:515`（`angle`）。
- `openspec/changes/tryon-mock-api/tasks.md` 已全勾；`app-no-bundled-assets/tasks.md` 只差 6.1（真机验收）。
- README 已刷新为当前「零内置素材 + mock 服务」形态；提交推送：`git push origin main`。

## 五、不能踩的线（口径，改了就是返工）

1. **App 包里零素材**：不许预置示例衣服、成品 8 方位图、内置 3D 人像、种子清单、硬编码内置单品兜底。首次安装就是空衣橱。
2. **素材唯一入口是系统相册** → 8 方位槽 → 沙盒 `Application Support/Library/`；**成品唯一来源是服务返回** → `Caches/tryon/<本地签名>/`，不进库、不清就留着、可一键清。
3. **App 侧完全不出现编号**：请求只发真实图片（`model_image` + `garment_image*` + `views=8` + `category`），编号 `P0001`/`I0002`/`F0145` 只属于服务端、测试脚本和 Web 面板。
4. 空槽里放的是**代码画的矢量示意图**（`Features/Intake/TryOn2DGuideGlyph.swift`），不是真实照片；人像 8 方位、衣服只有正面+背面。
5. 别再用「图片内容识别单品」（sha256/dHash/MSE），也别用「名称前缀解析编号」，都被否过。

## 六、环境与命令速查

| 项 | 值 |
| --- | --- |
| 仓库 | `/Users/zhaojian/code/personal-fitroom`（main，`git@github.com:AdrianAndroid/personal-fitroom.git`） |
| 模拟器 | `iPhone15Pro-26` / `389C497D-FE38-4F10-A8B1-97F3B68601BB`（另有 iPhone 17 系列可用） |
| 构建 | `xcodebuild ... -sdk iphoneos -derivedDataPath /tmp/fr-dd CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS="-disable-sandbox" build`（Xcode 26.3 宏插件需禁插件沙盒） |
| 图标 | `python3 tools/generate-app-icon.py`（1024×1024 RGB，无 alpha） |
| 生成工程 | `./scripts/generate-project.sh`（依赖 `./scripts/bootstrap-tools.sh`，XcodeGen 在 `tools/xcodegen/bin/xcodegen`） |
| 服务启动 | `python3 tools/mock-tryon-api/server.py --port 8787`（零第三方依赖）；Web 面板同端口 |
| 服务健康 | `curl -s localhost:8787/healthz` → `{"ok":true,"served":209,"total":864}` |
| App 设置项 | 设置 → 试穿服务 → 服务地址（`AppSettings.serviceBaseURLRaw`） |
| 成品缓存 | 设置里可看「成品缓存 N 套 / M 张 / X MB」并可清除 |

## 七、关键文件

- 缓存：`apps/ios/FitRoom/Domain/TryOn2DCache.swift`
- 出图请求：`apps/ios/FitRoom/Domain/TryOn2DService.swift`
- 解析（只查缓存）：`apps/ios/FitRoom/Domain/TryOn2D.swift` 里 `TryOn2DLibrary`
- 试穿页（空态/生成中/失败三态）：`apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift`
- 录入空槽示意：`apps/ios/FitRoom/Features/Intake/TryOn2DGuideGlyph.swift`
- 服务：`tools/mock-tryon-api/{server.py,ids.py,replay.py,store.py,web/index.html}`
- 图池与清单：`tools/mock-tryon-api/pool/`（134 套 244 MB，图片 gitignore，仅清单入库）
- 服务契约测试：`scripts/test-mock-api.sh`
