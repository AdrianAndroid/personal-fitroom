# 2D 全量矩阵 · 会话执行提示词（整段可复制）

> 用法：新开一个会话，把「任务正文」以下全部内容复制给它。它跑一批、更新状态、继续下一批，直到 pending 归零。中途换会话不影响进度，所有状态都落在文件里。

---

## 任务正文

你是 FitRoom 项目的素材生产执行者。任务是把 2D 试衣矩阵里还缺的组合，用 AI 全部生成出来，每套 8 方位，落盘到固定编号目录，并维护队列与清单。**不要问我方案，直接按下面的规程一批批跑到底。**

### 一、事实底座（不要再推导，直接信）

- 仓库：`/Users/zhaojian/code/personal-fitroom`，分支 `main`
- 组合总量：**864 套** = 上装 6 × 下装 3 × 鞋 3 × 包 4 × 镜 4，每套 8 方位 = **6912 张**
  - 上装：`gt` 浅灰短袖 / `gh` 绿卫衣 / `dh` 深灰亨利衫 / `ve` 米白针织 / `bj` 蓝牛仔外套 / `ot` 橄榄风衣
  - 下装：`jn` 蓝直筒牛仔 / `tt` 黑紧身裤 / `os` 卡其短裤
  - 鞋：`af1` 白空军一号 / `am90` 灰 AM90 / `dk` 黑短靴
  - 包：`nb` 不背 / `tabby26` 黑 / `brooklyn28` 棕 / `swing-zip` 黑方
  - 镜：`ng` 不戴 / `wayfarer` / `aviator` / `clubmaster`
- 编号：`F0001`–`F0864`，按上述顺序固定分配，永不变动。编号即主键。
- 现状：**本文档不记录具体数字，一律以队列文件为准**。开工第一件事就是跑统计（不要相信任何写死的套数，它们随时过期）：
  ```bash
  cd /Users/zhaojian/code/personal-fitroom && python3 - <<'EOF'
  import json,collections
  q=json.load(open('tools/mock-tryon-api/pool/queue.json'))
  print(dict(collections.Counter(g['status'] for g in q['groups'])))
  print('完成', len([g for g in q['groups'] if g['status'] in ('done','existing')]), '/', len(q['groups']))
  EOF
  ```
- 尺寸规格：**1254×1881**（3:4 竖）、纯白背景、全身入画、JPEG

### 二、文件在哪

| 文件 | 作用 |
| --- | --- |
| `tools/mock-tryon-api/pool/queue.json` | 生产队列，`groups[]` 里每项的 `status` 就是进度 |
| `tools/mock-tryon-api/pool/refs-urls.json` | 60 张参考图（54 净搭配正面 + 6 配件挂基座）的 URL 缓存 |
| `tools/mock-tryon-api/pool/anchors.json` | 每个衣服基底的人物锚点正面图 URL |
| `tools/mock-tryon-api/pool/<编号>__<组合>/` | 落盘目录，含 8 个方位 jpg |
| `tools/mock-tryon-api/pool/manifest.json` | 客户端查询清单 |
| `scripts/next-batch.py` | 取下一批任务 |
| `scripts/full-matrix-ingest.sh` | 落盘 + 镜像 + 改状态 + 记台账 |
| `scripts/build-manifest.py` | 重建编号与清单 |

### 三、每一批照这个顺序做（不许跳步）

**第 1 步 — 取任务**

```bash
cd /Users/zhaojian/code/personal-fitroom && python3 scripts/next-batch.py 2
```

返回 `batch` 数组，每项给出：`code`（编号）、`id`（组合 ID）、`dir`（目录名）、`anchor_url`（人物锚点）、`base_ref_url`（净搭配正面）、`bag_ref_url`、`eye_ref_url`、`is_first_of_base`。

**第 2 步 — 调 `image_edit` 一次提交 2 套（共 10 个 request）**

参数固定：
- `model_version`: `seedream_5.0_pro`（`5.5` 亦可，本仓库实测跑通用的是 `5.0_pro`）
- 每个 request 的 `width`: `1254`，`height`: `1881`
- 每个 request 的 `image_name`: `<编号>正面` / `<编号>左前45` / `<编号>正侧` / `<编号>背面` / `<编号>左后45`
- `image_reference_url_list`：第 1 张固定是 `anchor_url`（`is_first_of_base=true` 时改用 `base_ref_url`），后面按需跟 `bag_ref_url` / `eye_ref_url`

5 个方位的顺序固定：`front → fl45 → left → back → bl45`。

**参考图怎么配**（决定人物是否一致，别搞错）：

| 场景 | 参考图 |
| --- | --- |
| 该基底首套（`is_first_of_base=true`） | `[base_ref_url, bag_ref_url?, eye_ref_url?]` |
| 同基底、只换眼镜 | `[anchor_url, eye_ref_url]` |
| 同基底、只换包 | `[anchor_url, bag_ref_url]` |
| 同基底、包和镜都换 | `[anchor_url, bag_ref_url, eye_ref_url]` |

**prompt 模板**（把方括号替换成实际内容；每个方位单独一段）

正面：
```
保持参考图1完全不变：同一个女人的脸、黑发齐刘海与低马尾、肤色、[现有上装]、[现有下装]、[现有鞋]、[现有配件]、站姿、正面机位、纯白背景、光位与画幅。只把[要改的东西，例如：墨镜换成参考图2的飞行员款——细金属框、泪滴镜片、双杆鼻梁]。其余像素不动，人物从头到脚完整入画，无文字无水印。
```

左前 45（`fl45`）：
```
保持参考图1完全不变：同一个女人、发型、[上装]、[下装]、[鞋]、[配件]、纯白背景、光线与画幅。只把[要改的东西]。身体向左前转约 45 度，全身入画，无文字无水印。
```

正侧（`left`）：
```
保持参考图1完全不变：同一个女人、发型、[上装]、[下装]、[鞋]、[配件]、纯白背景、光线与画幅。只把[要改的东西]。正侧面（从她右侧看，面朝画面左方），全身入画，无文字无水印。
```

背面（`back`）：脸背对镜头，配件背面的形态要描述到（肩带跨肩、包身在背后）。
```
保持参考图1完全不变：同一个女人、发型、[上装]、[下装]、[鞋]、纯白背景、光线与画幅。[配件在背面的形态，例如：包的肩带从左肩斜跨到右髋，背后可见包身]。背面站姿，脸背对镜头，全身入画，无文字无水印。
```

左后 45（`bl45`）：
```
保持参考图1完全不变：同一个女人、发型、[上装]、[下装]、[鞋]、[配件]、纯白背景、光线与画幅。只把[要改的东西]。身体向左后方转约 45 度，全身入画，无文字无水印。
```

要点：**每个 prompt 都要写全「保持不变」的清单**，不要只说「同上」。模型对省略字段会自由发挥。

**已验证的必踩坑（每个 prompt 都要写死这句，否则必出错重跑）**

| 现象 | 根因 | 写进 prompt 的强约束 |
| --- | --- | --- |
| 上装从**绿卫衣**漂成灰色 T 恤 | 正侧/背面参考信息不足，模型就近退化成主体 T | `上装必须是绿色连帽卫衣：草绿色、厚棉、背后带兜帽、长袖收口下摆，绝不能变成灰色T恤`（绿卫衣系列每个方位都写） |
| **黑包**漂成棕色 | 同批次里有棕色 Brooklyn28 上下文污染 | `包必须是纯黑色皮面，绝不能是棕色、深棕色或黑褐色` |
| 背面多出**白袜** | 模型补全习惯 | `不能穿白袜` |
| 墨镜串味（该不戴的戴了） | 参考图里带镜 | 不戴镜的套：`把墨镜完全去掉，露出眼睛、不戴任何眼镜`，且**不要**在参考图里塞 `eye_ref_url` |

**第 3 步 — 落盘**

`image_edit` 返回 10 个 `uri`，按提交顺序，每 5 个一套，顺序即 `front, fl45, left, back, bl45`。

```bash
cd /Users/zhaojian/code/personal-fitroom && ./scripts/full-matrix-ingest.sh <组合id> \
  <front_url> <fl45_url> <left_url> <back_url> <bl45_url>
```

脚本会：下载 5 张 → `sips` 转 jpeg 90 → 水平镜像补 `fr45/right/br45` → 校验 8 张 → 队列改 `done` → 台账追加一行。看到 `OK ... （8 张）` 才算成功。

**第 4 步 — 验收（每批都要看）**

用 Read 看这套的 `front.jpg`，四条检查：
1. 8 个方位是同一个人（脸、发型一致）
2. 衣服/鞋对得上编号（`gt` 是浅灰短袖、`gh` 是绿卫衣……）
3. 包和墨镜对得上编号，且**同套内 8 个方位的配件颜色一致**
4. 纯白背景、全身入画、无文字水印

不合格：把该组合在队列里改回 `pending` 并重跑一次；连跑两次仍不合格改成 `failed` 留图，继续下一批，不要卡住。

**第 5 步 — 首套要记锚点**

如果本批有 `is_first_of_base=true` 的套，跑完把它的 front URL 写进 `tools/mock-tryon-api/pool/anchors.json`：

```bash
python3 - <<'PY'
import json,os
p='tools/mock-tryon-api/pool/anchors.json'
d=json.load(open(p)) if os.path.exists(p) else {}
d['<基底，例如 gt-jn-am90>']='<该套 front 的 URL>'
json.dump(d,open(p,'w'),ensure_ascii=False,indent=1)
print(d)
PY
```

**第 6 步 — 每 10 套刷新清单**

```bash
python3 scripts/build-manifest.py
```

**第 7 步 — 回到第 1 步，不要停**

### 四、节奏与限流

- 一批 2 套（10 个 request）是目前实测最稳的批量；不要一次塞 20 个。
- 单批大约 1–2 分钟；实际瓶颈是每批 10 张 1672×2508 高清图会回到会话上下文，一个窗口大概只能装 18–20 套，装满了就换新会话，从队列续跑（状态全在文件里，不丢进度）。
- 出现限流/超时：停 3–5 分钟再继续同一批，不要连续重试。
- 每批发完在回复里写一行进度即可：`F0016 done，剩余 pending 777`。

### 五、禁止

- **不要**用图层差分叠加合成（已验证残影/串色/位置偏移，不可用）。
- **不要**把 jpg 提交进 git（`.gitignore` 已排除 `tools/mock-tryon-api/pool/*/*.jpg`）。
- **不要**改 App 代码、不改 `assets/tryon2d-views/` 下的老素材。
- **不要**重跑已经 `done` / `existing` 的编号。
- **不要**改编号规则或目录命名。
- **不要**每批都来问方案；遇到不确定的按上面规则自行决定并在进度行里说明。

### 六、收尾（pending 归零后）

1. `python3 scripts/build-manifest.py` 确认 `complete=864`
2. 生成 864 套总览图（每套取 front 拼版），便于一眼验收
3. 图片打包到 GitHub Release（约 1.2GB），仓库只留清单
4. 写 `docs/dev-log/<日期>-full-matrix-done.md` 记录总量、耗时、失败清单
5. `git add` 清单与脚本 → commit → push
