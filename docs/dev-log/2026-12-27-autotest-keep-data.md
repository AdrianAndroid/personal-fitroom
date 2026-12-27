# 2026-12-27 · 自动化测试后保留完整测试数据、清空成品

## 规则（写入 CLAUDE.md）

用户要求：**自动化测试完后，保留测试的数据，不希望看到一个空的 app；人像及单品都加全，成品可清空。**

落地为项目规则：
1. 自动化测试结束后 App 不得是空库，必须保留：
   - 1 个 8 方位人像（`test-assets/avatars/model-001`，6 个精确方位 + 2 个兜底）
   - 18 件单品（6 个槽位各 3 件，来自 `test-assets/garment-multiview/` 全量）
   - 3 套预置搭配（日常通勤 / 周末休闲 / 街头运动）
   - 服务地址自动填当前 Mac 局域网 IP、默认选中一套可生成的搭配
2. 成品可清空：`LocalSnapshot.results = []`，成品 Tab 回到「去试穿」空态。
3. 统一用 `./scripts/run-autotest.sh` 跑测试，通过 `trap ... EXIT` 无论测试成败都恢复数据；
   单独跑 `xcodebuild test` 后需补一次 `seed-test-data.py`。
4. 不再卸载 App 来「恢复空库」；测试数据只写进设备沙盒 `Application Support/Library/`，
   App bundle 仍为零试衣素材。

## 实现

- `scripts/seed-test-data.py`：从 `test-assets/` 生成 1 人像 + 18 单品 + 3 套搭配（约 1.6 MB），
  支持 `--device <UDID>`（devicectl 覆盖安装 + copy to）与 `--simulator <UDID>`（boot + 直接写容器），
  `--reinstall` 彻底清成品磁盘文件。鞋类无 `front.jpg`，用 `three-quarter.jpg` 作主图。
- `scripts/run-autotest.sh`：服务端契约 + 模拟器 + 真机，自动发现设备，测试结束后恢复数据。
  真机测试需保留签名（不加 `CODE_SIGNING_ALLOWED=NO`）；宏插件沙盒仍需 `OTHER_SWIFT_FLAGS="-disable-sandbox"`。
- `CLAUDE.md`：新增项目规则文件；README 口径表与校验命令同步。

## 验证

- `./scripts/run-autotest.sh`：服务端 24/24、模拟器 38 单元 + 6 UI + 1 跳过全绿；
  `./scripts/run-autotest.sh --device-only`：真机 38 单元 + 6 UI 全绿。
- 结束后真机与模拟器沙盒均核验：人像 1、单品 18（top/outerwear/bottom/shoes/bag/eyewear 各 3）、
  搭配 3 套、`results = []`、服务地址 `http://192.168.18.180:8787`、真机 `Results/` 目录无残留图片。
- 真机 App 保持安装且已授予无线数据权限，下次打开直接可见完整衣橱与搭配。
