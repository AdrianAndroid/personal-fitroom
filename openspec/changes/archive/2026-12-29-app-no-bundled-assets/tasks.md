# 任务：App 零内置素材

## 1. bundle 清零

- [x] 1.1 删 `Resources/TryOn2D/Views/**`、`Resources/Garments/**`、`Resources/Outfits/**`、`Resources/Avatar/*.usdz`、`Resources/seed-items.json`
- [x] 1.2 删 `scripts/sync-8views.sh`，清理 `.gitignore` 中只服务于它的条目
- [x] 1.3 `apps/ios/project.yml` 移除对应资源引用；构建后校验 `find FitRoom.app -name '*.jpg' | wc -l == 0`
- [x] 1.4 清 `TryOn2D.swift` 的 `Bundle.main.resourceURL`/`Views`/`BundleStats` 取图逻辑；3D 人像入口下线

## 2. 素材：相册录入

- [x] 2.1 `ItemRepository` 去掉 seed 载入（`loadSeedItems` 返回空），只扫沙盒 `Library/`
- [x] 2.2 `ImportWizardView` 每槽 `＋` → `PhotosPicker`，一次填一格、放入即预览
- [x] 2.3 槽内改用**矢量示意图**（`TryOn2DGuideGlyph` 代码绘制，不是照片），人像 front、衣服 front 为必填
- [x] 2.4 完成即写沙盒（图 + `item.json`），失败有明确报错

## 3. 成品：服务返回

- [x] 3.1 新增网络层：建 job（multipart 只发图片）→ 轮询 → 下载 8 张（`TryOn2DService`）
- [x] 3.2 下载落 `Caches/tryon/<本地签名>/`，同套命中缓存不再请求（签名 = 人像 + 五件单品，App 不出现服务端编号）
- [x] 3.3 `TryOn2DView` 生成态（进度条 + 百分比 + 取消 + 120 s 超时 + 失败可重试）；逐张填图/续传/长按对比原图不做
- [x] 3.4 无缓存且服务不可达 → 失败态可重试，文案明确
- [x] 3.5 成品持久保存：`SavedResult` + `LocalSnapshot.results`，8 张图复制进 `Application Support/FitRoom/Results/<成品 id>/`；「成品」Tab 首屏直接显示，空态点「去试穿」，已有成品可「强制更新」重新请求覆盖

## 4. 空态与设置

- [x] 4.1 衣橱空态：`＋` + 引导「录入人像 / 录入衣服」
- [x] 4.2 试穿页无可选素材 → 回引导态（「先在衣橱选好上衣、下装和鞋」），不放占位假图
- [x] 4.3 设置页：删示例素材相关内容，加「服务地址」「成品缓存统计 + 清除」

## 5. App 零编号

- [x] 5.1 App 不新增任何编号字段/界面；请求只带图片（`model_image` / `garment_image*` / `category` / `views`）
- [x] 5.2 服务回放兜底套（`no_code_default`）时 App 正常显示，不据此判定换装失败

## 6. 验收与归档

- [x] 6.1 真机全流程：空库 → 录衣服 → 录人像 → 试穿出 8 图 → 重启仍在（见 `docs/dev-log/2026-12-27-device-acceptance.md`）
- [x] 6.2 构建产物零 jpg 校验命令写进 dev-log
- [x] 6.3 dev-log 记录为什么清空内置素材、示意图与真实照片的界线
