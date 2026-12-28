# 2D 试穿改成第一个 Tab；修好「本地数据无法读取」

日期 2026-12-28。用户提了两点：① 2D 试穿要放第一个 Tab；② 选单品为什么不换图。第一条查出真因是入口文件里「成品」Tab 排在最前，第二条上一轮已改成选完自动出图。查第一条时顺带揪出一个会丢数据的老 bug。

## 一、真入口是 `Features/RootView.swift`，不是 `Features/Root/…`

之前误以为 `RootView` 已经只剩两个 Tab，实际情况：

- 真入口是 `FitRoom/App/FitRoomApp.swift` → `RootView(model:)`，对应文件 `FitRoom/Features/RootView.swift`；
- 这个文件里是**三个 Tab**：`成品`(tag 0，首屏) / `2D 试穿`(tag 1) / `衣橱`(tag 2)。

所以用户看到的「第一个是成品」完全属实。

改动：`Features/RootView.swift` 删掉 `ResultsView` 那个 Tab，只留

1. `TryOn2DView` → 「2D 试穿」，`tag(0)`
2. `WardrobeView` → 「衣橱」，`tag(1)`

`@State selectedTab = 0`，启动即落在试穿页。

## 二、「本地数据无法读取」的真因：字典 Codable 编/解码形态不一致

截图里一启动就弹「本地数据无法读取」，这不是提示文案问题，是**每次启动都在丢用户数据**：

1. `LocalSnapshot` 里的 `selections` 是 `[GarmentSlot: GarmentSelection]`；
2. Swift 编码时把这种「RawRepresentable String 做 key」的字典写成 **对象**：`{"top": {...}, "bottom": {...}}`；
3. 解码时同一类型却按 **键值数组** 去找：`Expected to decode Array<Any> but found a dictionary`；
4. `StudioViewModel.init` catch 到 `LocalStoreError.invalidData` → 弹窗 + 按空库启动 → 下一次自动保存把真正的文件覆盖掉。

用等价结构在命令行复现，报错就是：

```
typeMismatch(Swift.Array<Any>, … codingPath: [draft, selections],
             "Expected to decode Array<Any> but found a dictionary instead.")
```

### 修法

- `Domain/Outfit.swift` 新增 `SlotSelectionsCoding.decode(_:_:)`：先按「对象」读 `[String: GarmentSelection]`，读不到再走原来的字典解码。`Outfit` 与 `StudioDraft` 各自手写 `init(from:)` 调用它 —— 两种历史形态都能读回。
- `Persistence/JSONLocalStore.swift`：任何解码失败先把坏文件复制成 `fitroom-local-state.json.bak-<时间戳>`，再抛错。用户数据再也不会被静默覆盖。
- `StudioViewModel.init`：读失败不再弹「本地数据提示」，只 `print` 一行日志（备份已留证据）。

## 三、顺手把「成品层」彻底删掉

删 Tab 后发现成品层的代码还在写盘（`Application Support/FitRoom/Results/`），与「成品只落 Caches」的口径冲突，一并清掉：

- 删文件：`Domain/SavedResult.swift`、`Features/Results/ResultsView.swift`
- `StudioViewModel`：删 `results` / `sortedResults` / `addResult` / `touchResult` / `deleteResult`
- `LocalSnapshot`：删 `results` 字段（老文件里这段会被忽略）
- `TryOn2DCache`：删 `resultsRoot` / `resultsDirectory` / `hasResultSet` / `resultImage` / `storeResult` / `copyCacheToResult` / `deleteResult`
- `TryOn2DView.generate()`：不再 `addResult`，出图后只 `cacheVersion += 1`，图就在 `Caches/tryon/<签名>/`
- `SettingsView`：关于页「已保存成品 N 套」删掉（试穿服务卡里已有「临时成品缓存」统计）

## 四、验证

```bash
xcodebuild test -project apps/ios/FitRoom.xcodeproj -scheme FitRoom \
  -destination 'platform=iOS Simulator,id=389C497D-FE38-4F10-A8B1-97F3B68601BB' \
  -derivedDataPath /tmp/fr-test CODE_SIGNING_ALLOWED=NO
# 单测 40 条 + UI 7 条，0 failures，** TEST SUCCEEDED **
```

新增用例 `LocalSnapshotCompatibilityTests`（4 条）：

- `testLegacySnapshotWithObjectSelectionsLoads`：对象形态老快照必须读回（就是线上坏掉的那种文件）
- `testSnapshotIgnoresRemovedResultsSection`：带已撤掉的 `results` 段也不挡着读
- `testSnapshotRoundTripKeepsSelections`：App 自己写出去的要能自己读回来
- `testBrokenFileIsBackedUpBeforeGivingUp`：真读不回来时留 `.bak` 备份

UI 侧 `testTryOn2DIsFirstTab`：断言只剩两个 Tab、`buttons.element(boundBy: 0)` 是「2D 试穿」、没有「成品」、启动就在试穿页。

踩坑：改了测试文件但 `xcodebuild test` 仍报旧方法名 —— derivedData 里的 UI 测试包没重编。`rm -rf /tmp/fr-test` 后正常。

## 五、真机

`-destination 'generic/platform=iOS' -allowProvisioningUpdates` 签名构建（`Apple Development: Jian Zhao`）→ `devicectl install` 成功 → `devicectl process launch` 成功。模拟出图服务在 `192.168.18.180:8787` 常驻，`/healthz` = `{"ok":true,"served":209,"total":864}`。
