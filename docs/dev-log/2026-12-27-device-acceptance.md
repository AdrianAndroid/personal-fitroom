# 2026-12-27 真机运行测试与 6.1 验收

设备：`zhaojian的iPhone`（iPhone 11，`00008030-001358121E04802E`），Xcode 已在真机跑过一次、信任已建立。
Mac 局域网 IP `192.168.18.180`（`en1`；`en0` 是 169.254 link-local，不能写死网卡名），手机 `192.168.18.237`。
服务 `tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787` 常驻，图池 209/864。

## 1. 起点：清掉旧版种子数据

首次真机 `xcodebuild test` 单元 36 条有 5 条失败：`EmptyLibraryTests` 在真机沙盒里找到 `bag_tabby26`、
`outer_blue_jacket` 等已删内置单品，`testTabsExposeOnlyTwoDTryOn` 也因非空库断言空态失败。
用 `devicectl device copy from --domain-type appDataContainer` 备份真机容器到 `/tmp/fr-device-backup`，
确认里面只有 `.seeded` 标记、内置单品与自动生成的旧搭配，没有用户录入素材；随后卸载旧包重装，从空库开始。
清库后单元 36/36 全绿。

## 2. 真机 UI 测试的三个差异

| 现象 | 原因 | 处理 |
|---|---|---|
| 多个 tap 被 SpringBoard Alert 拦住 | iOS「允许"FitRoom"使用无线数据？」权限框，在 App **首次发网络请求**时才弹，按钮为「无线局域网与蜂窝网络 / 仅限无线局域网 / 不允许」 | `FitRoomUITests` 与 `DeviceAcceptanceTests` 都加 `dismissSystemAlerts()`，并在点击生成后再查一次；放行后不再弹 |
| 真机找不到 `tryOn2DGenerate` 画布按钮 | `tryOn2DMissing` 容器上的 accessibilityIdentifier 让真机把子按钮合并了（模拟器行为不同）；顶部 `tryOn2DGenerateTop` 的 `isEnabled` 已为真 | 真机验收用顶部 `tryOn2DGenerateTop` 触发生成 |
| `tryOn2DImage` 一直存在 | `image` 优先返回录入人像的照片，所以只录人像时画布上就有这张图，不能当作「已出成品」的判据 | 成品判定改为外部核验服务 `/api/jobs` 与真机 `Caches/tryon/` |

前两条已修进 `FitRoomUITests`，模拟器与真机通用；第三条仅影响验收用例的断言写法。

## 3. 端到端验收（6.1）

用 `devicectl device copy to --domain-type appDataContainer` 把 1 人像 + 上衣/下装/鞋（来自 `test-assets/`）
与一条指向 `http://192.168.18.180:8787` 的快照注入真机沙盒，随后由 `DeviceAcceptanceTests` 走真实 UI：

1. 点选上衣 / 下装 / 鞋三件单品；
2. 杀进程重开，确认选中项从快照持久化；
3. 点顶部生成按钮，放行无线数据权限；
4. 服务日志出现 `job_984681c1596b`，`client_ip=192.168.18.237`，`status=succeeded`，`served_code=F0001`
   （App 不带编号，走 `no_code_default` 兜底回放）；
5. 真机 `Library/Caches/tryon/s18f2d809a603adb2/` 落下 8 张 8 方位 jpg
   （front / fr45 / right / br45 / back / bl45 / left / fl45）；
6. 再杀进程重开，画布有图且 8 方位按钮切换通过。

> 相册选图向导本身由 `FitRoomUITests` 的 5 条用例覆盖；真机端到端用例通过沙盒注入复用同一套 `Library/` 格式，
> 专验「真机沙盒读取 → 局域网请求 → 8 方位落缓存 → 重启恢复」这一段。

## 4. 结果

真机：`FitRoomTests` 36/36、`FitRoomUITests` 5/5、`DeviceAcceptanceTests` 1/1 全绿。
`openspec/changes/app-no-bundled-assets/tasks.md` 6.1 勾选完成。
