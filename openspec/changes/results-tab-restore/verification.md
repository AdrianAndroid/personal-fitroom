# 验收说明：成品层回归（results-tab-restore）

本文件按 P21 要求分两段：**已经自动化验证过的**、**没有自动化验证的（附替代做法）**。
结论都以真机 iPhone 11（iOS 27.2.1）与本机 mock 服务（`tools/mock-tryon-api`，`192.168.18.180:8787`）的实测为准。

## 一、已自动验证

| 层 | 范围 | 命令 / 位置 | 最近结果 |
| --- | --- | --- | --- |
| L1 单元 | 61 项：成品记录编解码（含缺 `updatedAt` 老快照）、`ResultStore` 写/覆盖/删/完整性/孤儿/占用、签名三路径一致、旧版记录不被签名命中、批量删、录入查重距离判定、诊断日志滚动 | `xcodebuild test -only-testing:FitRoomTests`（真机） | 61/61 通过 |
| L2 界面 | 74 项：三 Tab 顺序、出图→成品出现、同组合重新生成仍一条、长按多选批量删、取消不删、详情 8 方位与导出/分享、清孤儿、设置成品占用 | `xcodebuild test -only-testing:FitRoomUITests`（真机） | 74/74 通过 |
| L2 故障 | 服务端 503 时画布显性失败：失败胶囊 + 可点「重试」+「复制诊断」，成品套数不增加 | `ServiceFaultUITests`（先在服务端 `POST /api/rules` 注入 `http_5xx`，`remaining:-1` 常开） | 通过（39.6s） |
| L3 契约 | `/v1/tryon/jobs` 形状、8 方位齐全、URL 可下载、错误码分支、延迟可控 | `scripts/test-mock-api.sh` | 全部通过 |
| 端到端对账 | 一条组合一条记录（签名唯一）、有图记录 8 方位齐全、App 落盘方位集合 == 服务端契约的 8 方位、删除只删自己目录、命中零请求 | `scripts/verify-results-e2e.sh --angle-check` / `--snapshot-jobs` / `--expect-no-new-job` / `--expect-deleted <id>` | 通过（20 条记录 / 1 条有图 / 19 条空壳） |
| 打包 | `FitRoom.app` 里 `.jpg/.jpeg` 数 = 0，`.png` 只有 AppIcon 两枚 | `find …/FitRoom.app -name '*.jpg'` 等 | 通过 |

真机取证（截图 + 诊断日志，见 `docs/dev-log/`）：
试穿页成品与「重新生成」、成品列表「共 N 套 · 占用 X MB」、成品详情 8 方位窄条、长按多选态。

故障注入覆盖的四种模式（服务端 `server.py` 的 `fault`）：
`http_5xx`（503）、`missing_field`（无 `images`）、`empty_images`（0 张）、`unknown_angle`（脏角度名）、`image_404`（图 URL 404）。
`remaining:-1` 表示常开，`mode:null` 关闭，默认不开启、不写进默认 `rules.json`。

## 二、没有自动验证的

| 项 | 为什么没自动 | 替代做法 / 现状 |
| --- | --- | --- |
| 真实相册面板取图全流程（任务 8.11b / 8.12–8.19c / 8.21 / 8.25） | 系统相册面板是 Apple 的独立进程，元素树随系统版本变动，脚本化未在本轮做成；本轮把「成品层」做完，录入面板这一批单独排期 | 录入逻辑（槽位归属、缺项校验）由 L1 单测覆盖：直接喂 `ImportImage` 断言落槽；面板内滚动/搜索属系统行为，不作断言对象 |
| 失败文案「逐条真机核对」 | 文案已集中到 `Domain/TryOnFailureText.swift`，但五种失效态的逐条真机手点核对未做 | 失效矩阵判定由 L1 单测覆盖（完整/缺图/素材被删/都没有）；文案集中后改一处即全站生效 |
| 服务端每条 job 的 `images[].angle` 落库 | 服务端目前只落 `resolved_json` 与 combo，不落每 job 的图片清单 | 用等价断言替代：L3 已验「服务端每次都返回标准 8 方位」，故 App 落盘集合 == 标准 8 方位即等价成立（`verify-results-e2e.sh --angle-check`） |
| 客户端 dHash 与服务端 `fingerprint.py` 逐位对照 | 两侧算法同规格（17×16 灰度、左比右亮），但本机缺 Pillow、`sips` 路径会带色彩管理，逐位对照会引入环境噪声 | 单测只保证「同图距离 0、异图距离 > 阈值」；跨语言一致性留在服务端索引侧自测，不影响 App 查重功能 |
| 隐式取消的「旧响应不落盘」单测 | 取消靠 token 作废，逻辑与视图状态耦合，本轮未抽出可注入桩 | 真机诊断日志已实测：换单品时记「换单品 · 隐式取消：作废在途请求（迟到响应丢弃）」，且成品套数不增 |

## 三、真机现状与修掉的一个真 bug（如实记录）

曾经出现过「成品列表 20 套、占用 Zero KB、全是灰占位」。根因不是列表读图，而是 `StudioViewModel.makeDefaultStore()` 的 reset 分支：

- `store.fileURL` 指向测试库（`FitRoomUITests/`），但同段代码删的是 `ResultStore.root`——后者按进程参数动态判定；
- 一旦那次运行判定为正式模式，删的就是主库 `FitRoom/Results`，UI 测试跑一轮就把 20 条记录的图清空了，只剩记录（空壳）。

已修：reset 只清由同一个 `base` 派生的测试目录（`base/Results`），不再碰 `ResultStore.root`。被清掉的旧图不可恢复。

留下的空壳按失效矩阵属「这套图已不可用、只能删除」，产品口径是不自动删，因此提供显式清理脚本：

```bash
scripts/prune-shell-results.sh          # dry-run：只报会删哪些
scripts/prune-shell-results.sh --apply  # 先备份状态到 /tmp，再清空壳记录
```

本轮已按 dry-run → apply 执行，清掉 19 条空壳；清理后真机为 **1 条成品、占用 1.5 MB**，截图见 `docs/dev-log/assets/2026-12-30-results/`（试穿页 / 成品列表 / 成品详情 / 长按多选）。

当前代码新建记录一定带目录：`5EB542C0…` 与之后每次生成的记录都实测有 8 张图（`verify-results-e2e.sh` 每次都能验到 8 方位齐全）。
