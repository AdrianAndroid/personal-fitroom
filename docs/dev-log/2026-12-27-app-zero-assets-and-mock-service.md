# 2026-12-27 App 零内置素材 + 本地模拟出图服务

本轮把 FitRoom 从「包里预置成品图、试穿=本地选图」改成「包里什么素材都没有、试穿=把照片发给服务换成品」，
并把服务侧（`tools/mock-tryon-api/`）真正实现、跑通、脚本化验收。

## 1. 为什么清空包里所有素材

原包里躺着三样东西，它们让「试穿」变成了与真实链路无关的本地选图：

| 内容 | 体积 | 造成的问题 |
|---|---|---|
| `Resources/TryOn2D/Views/`（76 目录 × 8 方位） | 117 MB | 成品被预置，点开就有图，跟服务没关系 |
| `Resources/Garments/`（36 张 atlas/thumb） | 1.2 MB | 用户没录过的衣服出现在衣橱 |
| `Resources/Outfits/` + `Avatar/*.usdz` + `seed-items.json` | 143 MB | 成品层 / 3D 人像 / 种子清单残留 |

现在口径（已写进 `openspec/changes/app-no-bundled-assets/`）：

- **素材唯一来源**：系统相册 → 录入向导 8 方位槽 → 沙盒 `Library/`；
- **成品唯一来源**：服务返回 → `Caches/tryon/<签名>/`，不进库、不打包、可清；
- **App 里不出现任何编号**：请求只发真实图片；编号只属于服务端与测试脚本/Web。

构建校验（可复现）：

```bash
xcodebuild -project apps/ios/FitRoom.xcodeproj -scheme FitRoom -configuration Debug \
  -sdk iphoneos -derivedDataPath /tmp/fr-dd CODE_SIGNING_ALLOWED=NO build
du -sh /tmp/fr-dd/Build/Products/Debug-iphoneos/FitRoom.app        # 5.8 MB
find /tmp/fr-dd/Build/Products/Debug-iphoneos/FitRoom.app \
  -type f \( -name '*.jpg' -o -name '*.png' -o -name '*.usdz' -o -name '*.json' \) \
  ! -name 'AppIcon*.png' | wc -l                                   # 0
```

> 2026-12-27 补图标后：actool 会从 `Assets.car` 里的 AppIcon 额外导出两张系统图标兼容 png
> （`AppIcon60x60@2x.png` 120×120、`AppIcon76x76@2x~ipad.png` 152×152），不是试衣素材；
> 零素材校验需排除 `AppIcon*.png`。另外 Xcode 26.3 下宏插件沙盒需 `OTHER_SWIFT_FLAGS="-disable-sandbox"`。

## 2. 示意图与真实照片的界线

空槽里必须让人看出「这一格该放什么」，但不能放任何一张真实的示例照片 —— 那又变成内置素材了。

所以 `TryOn2DGuideGlyph` 是**纯代码绘制**的：虚线全身框 + SF Symbol 剪影 + 方位角度。

- 人像：剪影按方位序号 × 45° 旋转（正 0° / 右前 45° / 右 90° … 左前 315°），下方标「右前 · 全身」；
- 衣服：按槽位画衣型（`tshirt.fill` / `shoe.fill` / `bag.fill` / `eyeglasses`），背面做 180° Y 轴镜像，下方标「正面图 / 背面图」。

结论：**示意图只用矢量形状表达"拍成什么样"，不含任何纹理与照片**；想看到实物长什么样，只能是自己录进去的那件。

## 3. App 不出现编号，怎么命中缓存

服务端用 `F0001`–`F0864` 做成品主键。App 侧不能出现编号，于是缓存目录名用**本地签名**：

```
signature = FNV1a64("人像 id | 上衣 id | 下装 id | 鞋 id | 包 id | 眼镜 id")  → s<16 hex>
目录 = Caches/tryon/<signature>/{front,fr45,right,br45,back,bl45,left,fl45}.jpg
```

同一套选择再点生成，先看缓存命中（`TryOn2DCache.hasSet`），不重复请求；清缓存直接删目录。
服务返回的 `code` 只写日志（`[FitRoom] 生成完成，服务套编号 F0145 → 缓存 s…`）。

## 4. 试穿页的状态机

`TryOn2DView` 本地没有图库了，所以画布必须能被「生成」驱动：

| 状态 | 画布 | 可用动作 |
|---|---|---|
| `idle` + 无成品 | 「这套还没生成」+ 大按钮「生成试穿图」 | 顶部 ✨、画布按钮 |
| `idle` + 有成品 | 8 方位图（左右滑/罗盘切） | 保存到相册、分享、存为搭配、重新生成 |
| `generating(progress)` | 进度条 + 百分比 + 「取消」 | 取消调 `DELETE /v1/tryon/jobs/{id}` |
| `failed(message)` | 错误文案 + 「重试」 | 重试 |

同时删掉了「只看能直接出图的搭配」这个开关 —— 本地没有成品清单，预筛已经无意义；
选择器现在永远给全部录入单品（这正是「任意搭配」本来的意思）。

## 5. 服务侧实现（`tools/mock-tryon-api/`）

零第三方依赖：`ThreadingHTTPServer` + `sqlite3`(WAL) + 标准库 multipart 解析。

```
server.py   路由 / multipart / 延迟抽样 / Web API / 静态页
ids.py      P0001 + I0001–I0020 → 五维 slots → full-<top>-<bottom>-<shoes>-<bag|nb>-<eyewear|ng>
replay.py   读 pool/manifest.json 建成品索引 + 替换阶梯（exact→mapping→same_base→same_top→default）
store.py    jobs / uploads / mapping / rule_log
items.json  编号词表（中文名可改，不影响推导）
rules.json  延迟区间、无编号兜底、兜底套、自动替换、默认五维
pool/       134 套服务专用套图（244 MB，gitignore）+ manifest/queue 元数据；
            连同 assets/tryon2d-views/ 的 75 套老素材，服务当前共可回放 209 / 864 套
web/        单页观测台（概览/编号/任务/详情/规则/映射/图库/文档）
```

关键行为：

- **无编号兜底**：App 只发图片 → 走默认五维 → 回放 `F0001`，响应标 `substitute_reason="no_code_default"`；
  关掉兜底则返回 422 `mock_requires_code`（默认开启）；
- **延迟**：建任务时 `uniform(min,max)` 抽一次写库，轮询按 `created_at + delay` 翻状态，`progress` 线性到 99；
  等值=固定延迟，`0–0`=立刻成功；
- **图片**：`GET /img/{code}/{angle}.jpg` 直读图池，支持 `Range`（206）、`ETag`（304）、长缓存。

## 6. 验收

```bash
./scripts/test-mock-api.sh
```

覆盖 24 条断言：只发图片→F0001+`no_code_default`、`I0002`→F0145、`I0002,I0009`→F0241、
未生成套→同基底替换、未知编号/重复类别/`P0002`→400、延迟 1500 固定与 0–0 关闭、
人工映射优先、同输入三次一致、取消 204、图片可取且 `image/jpeg`、Web API、重启后历史仍在。

本轮实测：`全部通过`（含 `重启后历史仍在（37 → 37）`）。

## 7. 真机验收（待用户）

1. 服务已起：`http://127.0.0.1:8787`（局域网 `http://<Mac 局域网 IP>:8787`，用 `route -n get default | awk '/interface:/{print $2}' | xargs ipconfig getifaddr` 查，本机可能在 `en1` 而非 `en0`）；
2. 手机与 Mac 同一 WiFi，Xcode 装 `FitRoom.app`，首次需信任开发者证书；
3. App 设置 → 试穿服务 → 填 `http://<Mac 局域网 IP>:8787`（勿填 `127.0.0.1`）；
4. 衣橱左上角 ＋ → 录入人像（至少正面全身）、录入衣服（至少正面平铺）；
5. 试穿页选好三件 → 点「生成试穿图」→ 2–5 秒出 8 方位图 → 重启 App 仍能看到（缓存在 Caches）。

## 8. 取舍与未做

- 未做「逐张填图 / jobId 续传 / 长按对比原图」：进度条 + 120 s 超时已能覆盖自用场景；
- 未做鉴权：开发期默认关闭，切真实服务时再加请求头；
- 3D 模块：`Avatar/*.usdz` 已删、入口已下线，`archive/3d-studio` 代码保留未删（用户未表态）。
