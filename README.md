# Personal FitRoom

个人数字分身与试衣 App，优先支持 iOS。当前形态是 **「App 包内零素材 + 本地模拟出图服务」**：
衣橱素材只从系统相册录入，试穿成品只由服务返回，用于打通真机全链路，后续复用同一接口契约切到真实 AI 出图服务。

3D 参数化人偶与 3D 试穿已下线归档至 `archive/3d-studio`，不在当前 App 内。

## 当前口径（改了就是返工）

| 层 | 规则 |
|---|---|
| App 包 | 零内置试衣素材：无示例衣服、无预置 8 方位成品图、无内置 3D 人像、无种子清单 |
| 素材 | 唯一入口是系统相册 → 8 方位录入槽 → 沙盒 `Library/`；首装为空衣橱 |
| 成品 | 唯一来源是服务返回 → 复制进 `Application Support/FitRoom/Results/<成品 id>/` 持久保存，重启直接在「成品」Tab 显示；临时缓存可清，不影响已保存成品 |
| 编号 | App 侧完全不出现编号；请求只发图片，编号只属于服务、测试脚本与 Web 面板 |
| 空槽 | 不画模拟方位图：录入空槽只给「＋」与方位文字；侧边栏与单品卡只显示真实录入缩略图，没有就不占位，禁止假图标 |
| 画布 | 2D 试穿与成品页均按原比例完整显示整个人像（`.scaledToFit`），不裁头脚 |
| 自动化测试后 | 不恢复空库：由 `scripts/seed-test-data.py` 往沙盒注入 1 人像 + 18 件单品（6 槽位各 3 件）+ 3 套搭配，成品清空；详见 [CLAUDE.md](CLAUDE.md) |

## 运行

### 1. 起本地模拟出图服务

```bash
python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
```

零第三方依赖，端口即 Web 观测台（`http://127.0.0.1:8787`），可查看请求 → 编号推导 → 回放/替换 → 返回 8 图，并在线改延迟、映射、兜底套。
服务当前图池 **209 / 864 套**（老 CG 75 + AI 生成 134）；缺图套按「人工映射 → 同基底 → 同上装 → 默认套」阶梯替换，不阻塞联调。

```bash
curl localhost:8787/healthz                     # {"ok":true,"served":209,"total":864}
./scripts/test-mock-api.sh                      # 24 条服务端契约断言
```

### 2. 生成工程并运行 App

```bash
./scripts/generate-project.sh                   # 自带 XcodeGen
open apps/ios/FitRoom.xcodeproj
```

真机联调：手机与 Mac 同一 WiFi，App 设置 → 试穿服务 → 填 `http://<Mac 局域网 IP>:8787`
（用 `route -n get default | awk '/interface:/{print $2}' | xargs ipconfig getifaddr` 查当前默认网卡的局域网 IP，勿写死 `en0`；`127.0.0.1` 在手机上指手机自己）。`Info.plist` 已放行本地网络 ATS，首次联网时 iOS 会弹「允许 FitRoom 使用无线数据？」，需点允许。

验收素材在 `test-assets/`：人像 `avatars/model-001/views/03-front.png`，衣服
`garment-multiview/{09-green-hoodie,01-jeans,03-sneakers,04-leather-bag,05-sunglasses}/front.jpg`，
先存进相册再在衣橱左上角 `＋` 录入（人像至少正面、衣服至少正面）。在「2D 试穿」选好三件后点「生成试穿图」，
约 2–5 秒出 8 方位图，自动存为成品并切回「成品」Tab；重启 App 后首屏直接显示已保存成品，
点「强制更新」可用同一套人像与单品重新向服务请求覆盖，没有成品时点「去试穿」才进试穿页。

### 3. 切到真实出图服务

1. 改 App 的 `baseURL`（设置页「服务地址」）；
2. 加真实接口需要的鉴权头；
3. 请求本来就默认不带 `model_id` / `garment_ids`（对应真实接口字段：`model_image`、`garment_image*`、
   `category`、`views`），无需改动。

## 校验

```bash
# App 构建（Xcode 26.3 环境下宏插件需禁用插件沙盒）
xcodebuild -project apps/ios/FitRoom.xcodeproj -scheme FitRoom -configuration Debug \
  -sdk iphoneos -derivedDataPath /tmp/fr-dd CODE_SIGNING_ALLOWED=NO \
  OTHER_SWIFT_FLAGS="-disable-sandbox" build

# 包内零试衣素材（仅允许 actool 从 AppIcon 生成的系统图标兼容 png）
find /tmp/fr-dd/Build/Products/Debug-iphoneos/FitRoom.app -type f \
  \( -name '*.jpg' -o -name '*.png' -o -name '*.usdz' -o -name '*.json' \) \
  ! -name 'AppIcon*.png' | wc -l                 # 0

# 自动化测试（单元 38 + UI 6 + 服务端 24），结束后自动保留完整测试数据、清空成品
./scripts/run-autotest.sh                       # 服务端 + 模拟器 + 真机
./scripts/run-autotest.sh --simulator-only      # 只跑模拟器
# 单独跑 xcodebuild test 后，需补一次：python3 scripts/seed-test-data.py --device <UDID>
```

测试数据由 `scripts/seed-test-data.py` 从 `test-assets/` 生成并注入设备沙盒
（1 个 8 方位人像 + 6 槽位各 3 件单品 + 3 套搭配，服务地址自动填当前局域网 IP），
成品 `results` 清空；不进 App bundle，零内置素材口径不变。

图标由 `tools/generate-app-icon.py` 纯代码生成（1024×1024 无 alpha，配色跟随 `FitRoomTheme`），
落在 `Assets.xcassets/AppIcon.appiconset/`，不引入任何照片素材。

## 设计文档与进度

完整需求与技术方案使用 [OpenSpec](https://github.com/Fission-AI/OpenSpec) 管理：

- [P0–P4 开发计划](openspec/changes/app-no-bundled-assets/plan.md) —— 任务勾选见 [App 侧](openspec/changes/app-no-bundled-assets/tasks.md) 与 [服务侧](openspec/changes/tryon-mock-api/tasks.md)；P0–P4 与 `6.1` 真机验收均已勾选
- [App 零内置素材提案](openspec/changes/app-no-bundled-assets/proposal.md)
- [mock 出图 API 设计](openspec/changes/tryon-mock-api/design.md) · [服务说明](tools/mock-tryon-api/README.md)
- [全量矩阵 AI 生成](docs/dev-log/2026-12-27-full-matrix-ai-generation.md) · [续跑提示词](docs/prompts/full-matrix-generation.md)
- [项目规则](CLAUDE.md) · [整人像按比例显示](docs/dev-log/2026-12-28-full-body-aspect-fit.md) · [自动化测试交接](docs/dev-log/2026-12-27-handoff-ios-autotest.md) · [真机验收记录](docs/dev-log/2026-12-27-device-acceptance.md) · [成品 Tab 持久保存](docs/dev-log/2026-12-27-persistent-results-tab.md) · [测后保留测试数据](docs/dev-log/2026-12-27-autotest-keep-data.md) · [逐日开发日志](docs/dev-log/)

> 历史脚本 `scripts/fetch-assets.sh` 与 `assets/manifest.json` 服务于已归档的 3D 写真模型，
> 当前 App 运行不需要它们；离线分发整套 2D 图池时另走 Release。
