# Tasks

## 1. 缓存层

- [x] 1.1 新增 `cache_path_for` / `cache_lookup` / `cache_store`，缓存目录默认 `~/.cache/fitroom-assets`，按 sha256 前 12 位命名。
- [x] 1.2 安装流程加入 L1 缓存命中分支：命中直接复制并重新校验，不联网。
- [x] 1.3 联网下载并校验通过后写入缓存。
- [x] 1.4 增加 `--cache-dir`、`--no-cache`、`--cache-list`。

## 2. 通道记忆

- [x] 2.1 增加 `remember_channel`，成功后写入 `.channel`。
- [x] 2.2 `fetch_with_fallback` 按「记忆通道 → 其余候选 → 系统代理」重排，并去重。
- [x] 2.3 全部失败时清除 `.channel`，回到保守探测。

## 3. 离线来源与导出

- [x] 3.1 增加 `--offline-dir <目录>`，命中后复制并强制校验，校验不过则跳过继续联网。
- [x] 3.2 增加 `--export <目录>`，把已就绪资产按原名复制出去。

## 4. 超时

- [x] 4.1 `--connect-timeout` 降到 5 秒，`--retry` 降到 1。
- [x] 4.2 增加 `--max-time`（`ASSET_MAX_TIME`，默认 1800 秒）兜住低速连接。

## 5. 提示与文档

- [x] 5.1 全通道失败时的输出补上缓存状态与离线方案。
- [x] 5.2 `README.md` 增加「网络不可用怎么办」小节：缓存、离线目录、导出、超时开关。
- [x] 5.3 `apps/ios/README.md` 补一句「断网时构建只体检不下载」。

## 6. 验证

- [x] 6.1 首次下载后确认缓存文件生成，摘要与清单一致。
- [x] 6.2 删除工作区文件后，在禁止联网的条件下（`ASSET_NO_MIRROR=1` + 不可用代理）确认能从缓存秒级恢复。
- [x] 6.3 确认 `.channel` 记录并生效：第二次下载不再走直连超时。
- [x] 6.4 `--export` 后清空缓存，用 `--offline-dir` 从导出目录恢复成功。
- [x] 6.5 `--check` 在资产齐全时仍返回 0，构建不回归。

## 7. 通用化与失败提示

- [x] 7.1 脚本不再假设自己在 `<repo>/scripts/`：清单按 `--manifest` → `ASSET_MANIFEST` → 脚本上级 `assets/manifest.json` → 当前目录逐级查找。
- [x] 7.2 资产根目录按 `--root` → `ASSET_ROOT` → 清单所在目录的上一级推断。
- [x] 7.3 镜像前缀改由清单 `mirrors` 字段提供，缺省沿用三个 GitHub 加速镜像，写 `[]` 即只用直连。
- [x] 7.4 资产缺 `url` 时按 `release.repo` + `release.tag` + `file` 自动拼 Release 地址，支持非 GitHub 源。
- [x] 7.5 缓存目录按项目名分仓：`~/.cache/<项目名>-assets`。
- [x] 7.6 下载失败时先给代理命令，再给手动下载与离线导入两条路。
- [x] 7.7 在临时目录拷脚本 + 写最小清单，验证零参数即可工作（含 `mirrors: []` 生效）。
- [x] 7.8 README 补「移植到别的项目」与清单字段说明。

