# 选完单品自动出图：Tab 顺序确认 + 换单品不换图的真正原因

日期 2026-12-28。对应改动 `apps/ios/FitRoom/Features/TryOn2D/TryOn2DView.swift`。

## 一、Tab 顺序（无需改代码，已确认）

`Features/Root/RootView.swift` 里 `TabView` 的声明顺序就是：

1. `TryOn2DView` → Tab 标题「2D 试穿」，`tag(0)`
2. `WardrobeView` → Tab 标题「衣橱」，`tag(1)`

且 `@State private var selectedTab = 0`，启动即落在 2D 试穿。真机看到的顺序不符时，先确认装的是不是最新构建（`xcrun devicectl device install app` 打的是 `-destination 'generic/platform=iOS'` 带签名的包，不是 `CODE_SIGNING_ALLOWED=NO` 那个）。

## 二、为什么「选单品不换图」

不是 bug 的 bug，是口径与交互的错配：

- 画布上的图**只能来自 `Caches/tryon/<本地签名>`**，而缓存只有出图成功后才存在。
- 换一件单品 → 组合签名变了 → 新签名在缓存里没有 → `image == nil` → 画布显示空态「这套还没生成」。它绝不会拿上一套的成品图冒充新组合（这正是「包里零素材 + 成品只来自服务」的代价）。
- 而旧交互要求用户**再点一次**「生成试穿图」，所以在用户看来就是「选了没反应」。

## 三、改法：选完自动出图

`TryOn2DView` 新增 `autoGenerateIfNeeded()`，在 `select(_:for:)` 与 `clear(_:)` 末尾调用：

```swift
private func autoGenerateIfNeeded() {
    guard canGenerate, resolution.folder == nil else { return }   // 已有这套成品就直接换图
    guard TryOn2DService.baseURL(from: model.settings.serviceBaseURLRaw) != nil else { return }
    generate()
}
```

三条保护：

1. **已有缓存直接换图** —— 命中缓存时零请求，切换是即时的。
2. **没填服务地址不发请求** —— 否则每换一件都弹一次失败，纯骚扰；空态仍提示去设置。
3. **`generationToken` 防止旧结果覆盖新画布** —— 连续快速换单品时，前一个请求的进度/成品回来会被丢弃；`cancelGeneration()` 也把 token 推进，在途结果直接作废。原来的实现里 `phase` 会被旧请求改回去，是潜在竞态。

同时改了 picker 顶部说明：「选好后会自动出图，想重新出图点顶部 ✨」。

## 四、验证

- `xcodebuild test`（模拟器 iPhone15Pro-26）：单测 38 条 + UI 5 条，全绿。
- 真机：带签名构建（`-destination 'generic/platform=iOS' -allowProvisioningUpdates`，自动签名 `Apple Development: Jian Zhao`）→ `devicectl install` 成功 → `devicectl process launch` 成功。
- 服务：`python3 tools/mock-tryon-api/server.py --port 8787` 已启动，`/healthz` = `{"ok":true,"served":209,"total":864}`；局域网地址 `192.168.18.180:8787`（en1）。
