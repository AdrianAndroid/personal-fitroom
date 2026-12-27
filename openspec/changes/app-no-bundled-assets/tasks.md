# 任务：App 零内置素材

## 1. bundle 清零

- [x] 1.1 删 `Resources/TryOn2D/Views/**`、`Resources/Garments/**`、`Resources/Outfits/**`、`Resources/Avatar/*.usdz`、`Resources/seed-items.json`
- [x] 1.2 删 `scripts/sync-8views.sh`，清理 `.gitignore` 中只服务于它的条目
- [x] 1.3 `apps/ios/project.yml` 移除对应资源引用；构建后校验 `find FitRoom.app -name '*.jpg' | wc -l == 0`
- [ ] 1.4 清 `TryOn2D.swift` 的 `Bundle.main.resourceURL`/`Views`/`BundleStats` 取图逻辑；3D 人像入口下线

## 2. 素材：相册录入

- [ ] 2.1 `ItemRepository` 去掉 seed 载入，只扫 `Documents/wardrobe/{avatars,garments}`
- [ ] 2.2 `ImportWizardView` 每槽 `＋` → `PhotosPicker`（iOS 16+）/`PHPickerViewController`（低版本），一次填一格、放入即预览
- [ ] 2.3 槽内改用**矢量示意图**（不是照片），人像 front、衣服 front 为必填
- [ ] 2.4 完成即写沙盒（图 + `meta.json`），失败有明确报错

## 3. 成品：服务返回

- [ ] 3.1 新增网络层：建 job（multipart 人像+单品+可选 `model_id`/`garment_ids`）→ 轮询 → 下载 8 张
- [ ] 3.2 下载落 `Caches/tryon/<served_code>/`，同套命中缓存不再请求
- [ ] 3.3 `TryOn2DView` 生成态（模糊主图 + 进度环 + 取消 + 8 格逐张填 + 90 s 超时 + jobId 续传 + 长按对比原图）
- [ ] 3.4 无缓存且服务不可达 → 失败态可重试，文案明确

## 4. 空态与设置

- [ ] 4.1 衣橱空态：`＋` + 引导「录入人像 / 录入衣服」
- [ ] 4.2 试穿页无可选素材 → 回引导态，不放占位假图
- [ ] 4.3 设置页：删示例素材相关内容，加「清除成品缓存」

## 5. App 零编号

- [ ] 5.1 App 不新增任何编号字段/界面；请求只带图片（`model_image` / `garment_image*` / `category` / `views`）
- [ ] 5.2 服务回放兜底套（`no_code_default`）时 App 正常显示，不据此判定换装失败

## 6. 验收与归档

- [ ] 6.1 真机全流程：空库 → 录衣服 → 录人像 → 试穿出 8 图 → 重启仍在
- [ ] 6.2 构建产物零 jpg 校验命令写进 dev-log
- [ ] 6.3 dev-log 记录为什么清空内置素材、示意图与真实照片的界线
