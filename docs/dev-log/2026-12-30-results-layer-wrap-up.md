# 成品层收尾：故障注入用例转绿、端到端对账、误清主库的根因（2026-12-30）

## 1. 最后一条红用例怎么变绿的

`FitRoomUITests/ServiceFaultUITests`（服务 5xx 时必须显性失败）卡了 5 次，每次都死在时序上：

| 尝试 | 结果 | 原因 |
| --- | --- | --- |
| 选三件新组合再等失败态 | 84s 超时 | 换单品会触发隐式取消，把刚出的失败态清回 idle |
| 只断言失败胶囊 | 失败（找不到「复制诊断」） | 失败态容器的 identifier 会传播给子元素，子按钮的 identifier 被盖掉，只能按文案找 |
| 改用「点顶栏生成」 | 失败（套数 17 ≠ 0） | 基线套数在试穿页读（那里没有「共 N 套」标签），读到 0 是兜底值 |

最终形态：切成品页读基线 → 回试穿 → 点顶栏「生成这套试穿图」→ 断言失败胶囊 + 重试 + 复制诊断 → 切回成品页比对套数。39.6s 通过。

故障开关的用法（`remaining:-1` 常开，`mode:null` 关闭）：

```bash
curl -X POST http://192.168.18.180:8787/api/rules \
  -H 'Content-Type: application/json' \
  -d '{"fault":{"mode":"http_5xx","remaining":-1,"slow_seconds":2}}'
```

## 2. 端到端对账脚本（tasks 8.8 / 8.9）

`scripts/verify-results-e2e.sh`：拉真机状态文件 + 问服务端 `/api/jobs`，对照四件事——签名唯一、8 方位齐全、落盘方位 == 服务端契约的 8 方位、删除只删自己目录、命中零请求（`--snapshot-jobs` → 操作 → `--expect-no-new-job`）。

服务端没把每条 job 的 `images[].angle` 落库，所以方位对比用等价断言：L3 契约已验「每次都返回标准 8 方位」，App 落盘集合等于标准集合即等价成立。

踩到的坑：
- `xcrun devicectl device info files` 不会列出全部深层文件（Results 下 20 个目录只列了 1 个），需要逐条 `copy from` 探测；
- `copy from` 整个目录也只拷部分，不能当依据；
- macOS 自带 bash 3.2 会把紧跟变量的中文首字节算进变量名，`$VAR（中文` 会报 `VAR?: unbound variable`，脚本里一律写 `${VAR}`。

## 3. 「共 20 套 · 占用 Zero KB、全是灰占位」的真因

现象：截图用例看到的成品列表 20 套全是占位，占用 Zero KB。

根因在 `StudioViewModel.makeDefaultStore()` 的 reset 分支：

```swift
if arguments.contains("-fitroom.reset") {
    try? FileManager.default.removeItem(at: store.fileURL)
    try? FileManager.default.removeItem(at: ResultStore.root)   // ← 这里
}
```

`store.fileURL` 是**测试库**路径（`FitRoomUITests/`），但 `ResultStore.root` 是**按进程参数动态判定**的——只要判定为正式模式，删的就是用户真机上的 `FitRoom/Results`。UI 测试跑一轮，主库 20 条记录的图就被清空了，只剩记录本身（空壳）。

修法：reset 只清由同一个 `base` 派生的测试目录，不再碰 `ResultStore.root`：

```swift
try? FileManager.default.removeItem(at: base.appendingPathComponent("Results", isDirectory: true))
```

被清掉的图不可恢复（旧图本来就只在服务端与那次运行里）。留下的 19 条空壳按失效矩阵属于「这套图已不可用、只能删除」，产品口径是不自动删，所以给了显式脚本：

```bash
scripts/prune-shell-results.sh          # dry-run，只报会删哪些
scripts/prune-shell-results.sh --apply  # 先备份状态到 /tmp，终止 App 后清空壳记录
```

清理后：1 条有图成品 · 占用 1.5 MB，截图见 `assets/2026-12-30-results/`。

## 4. 本轮测试成绩

- L1 `FitRoomTests`：61/61
- L2 `FitRoomUITests`：74/74（故障用例未注入时 skip，单独跑通过）
- L3 `scripts/test-mock-api.sh`：全通过
- 端到端对账 `scripts/verify-results-e2e.sh`：通过
- 打包检查：`.jpg/.jpeg` = 0，只有 AppIcon 两枚 png
