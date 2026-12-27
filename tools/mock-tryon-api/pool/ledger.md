# 全量矩阵台账（本地，未提交、未上传）

口径：上装 6 × 下装 3 × 鞋 3 × 包 4（含不背）× 眼镜 4（含不戴）= **864 组合**；每组合 8 方位（front/fl45/left/back/bl45 生成 + 3 镜像）= **6912 张**。

## 已完成（648，已入 git）
| 批次 | 覆盖 | 张数 |
|---|---|---|
| 整图 | 54 组（6 上装 × 3 下装 × 3 鞋） | 432 |
| 配件层 | 3 包 + 3 墨镜，穿在 gt-jn-af1 基座 | 48 |
| L2 | 3 包 × 6 上装 | 144 |
| 长背带包 | Brooklyn28 × 3 下装 | 24 |
| 合计 | | **648** |

## 待生成（6264）
深度组合：`full-<上装>-<下装>-<鞋>-<包|nb>-<镜|ng>`，8 方位/组。
- 已覆盖的 75 组视为等同，不再重跑；其余组合按「包 × 镜」优先排序（先 3 包 × 3 镜 = 9 倍率，再补 不背/不戴）。

## 成本（实测：约 25–35 s/张，10 张/次调用）
- 6264 张 ≈ 4320 次生成 ≈ 45–60 小时连续调用 ⇒ **不可能单轮跑完**，必须断点续跑。

## 续跑规程（每轮）
1. 从 `assets/tryon2d-full-matrix/<组合>/` 扫描缺哪个方位，只补缺。
2. 参考图1 = 同组合的 `front` 或同下装/鞋的 `gt-*` 正面；包/镜参考图取 `refs/`。
3. 一次 10 张的 `image_edit`（seedream_5.5，1254×1881），`/tmp/getimg.sh` 落盘。
4. 每组合补 `fr45/right/br45` 镜像（`sips -f horizontal`）。
5. 每轮结束把进度追加到本文件；**不入 git、不上传**。

## 折中方案（建议先走）
覆盖「所有组合都能看到效果」，但不逐张重跑：648 张已含 54 组合全矩阵 + 包/镜独立层，运行时叠加即可覆盖 864 组合。
若只为测试核对贴合度，建议批量改为 **864 组合 × 2 方位（front + fl45）= 1728 张**，约 12 小时，性价比最高。
| 12-27 17:48 | full-gt-jn-af1-tabby26-wayfarer | 8 张 |
| 12-27 17:49 | full-gt-jn-af1-tabby26-aviator | 8 张 |
| 12-27 17:50 | full-gt-jn-af1-tabby26-clubmaster | 8 张 |
| 12-27 17:50 | full-gt-jn-af1-brooklyn28-wayfarer | 8 张 |
| 12-27 17:51 | full-gt-jn-af1-brooklyn28-aviator | 8 张 |
| 12-27 17:51 | full-gt-jn-af1-brooklyn28-clubmaster | 8 张 |
| 12-27 17:52 | full-gt-jn-af1-swing-zip-wayfarer | 8 张 |
| 12-27 17:52 | full-gt-jn-af1-swing-zip-aviator | 8 张 |
| 12-27 17:54 | full-gt-jn-af1-swing-zip-clubmaster | 8 张 |
| 12-27 17:54 | full-gt-jn-am90-nb-wayfarer | 8 张 |
| 12-27 18:01 | full-gt-jn-am90-nb-aviator | 8 张 |
| 12-27 18:01 | full-gt-jn-am90-nb-clubmaster | 8 张 |
| 12-27 18:02 | full-gt-jn-am90-tabby26-ng | 8 张 |
| 12-27 18:02 | full-gt-jn-am90-tabby26-wayfarer | 8 张 |
| 12-27 18:03 | full-gt-jn-am90-tabby26-aviator | 8 张 |
| 12-27 18:03 | full-gt-jn-am90-tabby26-clubmaster | 8 张 |
| 12-27 18:04 | full-gt-jn-am90-brooklyn28-ng | 8 张 |
| 12-27 18:04 | full-gt-jn-am90-brooklyn28-wayfarer | 8 张 |
| 12-27 18:05 | full-gt-jn-am90-brooklyn28-aviator | 8 张 |
| 12-27 18:05 | full-gt-jn-am90-brooklyn28-clubmaster | 8 张 |
| 12-27 18:05 | full-gt-jn-am90-swing-zip-ng | 8 张 |
| 12-27 18:05 | full-gt-jn-am90-swing-zip-wayfarer | 8 张 |
| 12-27 18:08 | full-gt-jn-am90-swing-zip-aviator | 8 张 |
| 12-27 18:08 | full-gt-jn-am90-swing-zip-clubmaster | 8 张 |
| 12-27 18:08 | full-gt-jn-dk-nb-wayfarer | 8 张 |
| 12-27 18:08 | full-gt-tt-af1-nb-wayfarer | 8 张 |
| 12-27 18:09 | full-gt-jn-dk-nb-aviator | 8 张 |
| 12-27 18:09 | full-gt-jn-dk-nb-clubmaster | 8 张 |
| 12-27 18:10 | full-gt-jn-dk-tabby26-ng | 8 张 |
| 12-27 18:10 | full-gt-jn-dk-tabby26-wayfarer | 8 张 |
| 12-27 18:11 | full-gt-jn-dk-tabby26-aviator | 8 张 |
| 12-27 18:11 | full-gt-jn-dk-tabby26-clubmaster | 8 张 |
| 12-27 18:12 | full-gt-jn-dk-brooklyn28-ng | 8 张 |
| 12-27 18:12 | full-gt-jn-dk-brooklyn28-wayfarer | 8 张 |
| 12-27 18:13 | full-gt-jn-dk-brooklyn28-aviator | 8 张 |
| 12-27 18:13 | full-gt-jn-dk-brooklyn28-clubmaster | 8 张 |
| 12-27 18:13 | full-gt-jn-dk-swing-zip-ng | 8 张 |
| 12-27 18:13 | full-gt-jn-dk-swing-zip-wayfarer | 8 张 |
| 12-27 18:14 | full-gt-jn-dk-swing-zip-aviator | 8 张 |
| 12-27 18:14 | full-gt-jn-dk-swing-zip-clubmaster | 8 张 |
| 12-27 18:15 | full-gt-tt-af1-nb-aviator | 8 张 |
| 12-27 18:15 | full-gt-tt-af1-nb-clubmaster | 8 张 |
| 12-27 18:16 | full-gt-tt-af1-tabby26-ng | 8 张 |
| 12-27 18:16 | full-gt-tt-af1-tabby26-wayfarer | 8 张 |
| 12-27 18:17 | full-gt-tt-af1-tabby26-aviator | 8 张 |
| 12-27 18:17 | full-gt-tt-af1-tabby26-clubmaster | 8 张 |
| 12-27 18:18 | full-gt-tt-af1-brooklyn28-wayfarer | 8 张 |
| 12-27 18:18 | full-gt-tt-af1-brooklyn28-aviator | 8 张 |
| 12-27 18:18 | full-gt-tt-af1-brooklyn28-clubmaster | 8 张 |
| 12-27 18:18 | full-gt-tt-af1-swing-zip-ng | 8 张 |
| 12-27 18:19 | full-gt-tt-af1-swing-zip-wayfarer | 8 张 |
| 12-27 18:19 | full-gt-tt-af1-swing-zip-aviator | 8 张 |
| 12-27 18:20 | full-gt-tt-af1-swing-zip-clubmaster | 8 张 |
| 12-27 18:20 | full-gt-tt-am90-nb-wayfarer | 8 张 |
| 12-27 18:22 | full-gt-tt-am90-nb-aviator | 8 张 |
| 12-27 18:22 | full-gt-tt-am90-nb-clubmaster | 8 张 |
| 12-27 18:23 | full-gt-tt-am90-tabby26-ng | 8 张 |
| 12-27 18:23 | full-gt-tt-am90-tabby26-wayfarer | 8 张 |
| 12-27 18:24 | full-gt-tt-am90-tabby26-aviator | 8 张 |
| 12-27 18:24 | full-gt-tt-am90-tabby26-clubmaster | 8 张 |
| 12-27 18:25 | full-gt-tt-am90-brooklyn28-ng | 8 张 |
| 12-27 18:25 | full-gt-tt-am90-brooklyn28-wayfarer | 8 张 |
| 12-27 18:25 | full-gt-tt-am90-brooklyn28-aviator | 8 张 |
| 12-27 18:25 | full-gt-tt-am90-brooklyn28-clubmaster | 8 张 |
| 12-27 18:26 | full-gt-tt-am90-swing-zip-ng | 8 张 |
| 12-27 18:26 | full-gt-tt-am90-swing-zip-wayfarer | 8 张 |
| 12-27 18:27 | full-gt-tt-am90-swing-zip-aviator | 8 张 |
| 12-27 18:27 | full-gt-tt-am90-swing-zip-clubmaster | 8 张 |
| 12-27 18:28 | full-gt-tt-dk-nb-wayfarer | 8 张 |
| 12-27 18:29 | full-gt-os-af1-nb-wayfarer | 8 张 |
| 12-27 18:30 | full-gt-tt-dk-nb-aviator | 8 张 |
| 12-27 18:30 | full-gt-tt-dk-nb-clubmaster | 8 张 |
| 12-27 18:31 | full-gt-tt-dk-tabby26-ng | 8 张 |
| 12-27 18:31 | full-gt-tt-dk-tabby26-wayfarer | 8 张 |
| 12-27 18:40 | F0087 | 8 张 |
| 12-27 18:40 | F0088 | 8 张 |
| 12-27 18:42 | F0089 | 8 张 |
| 12-27 18:42 | F0090 | 8 张 |
| 12-27 18:43 | F0091 | 8 张 |
| 12-27 18:43 | F0092 | 8 张 |
| 12-27 18:45 | F0093 | 8 张 |
| 12-27 18:45 | F0094 | 8 张 |
| 12-27 18:47 | F0095 | 8 张 |
| 12-27 18:47 | F0096 | 8 张 |
| 12-27 18:49 | F0099 | 8 张 |
| 12-27 18:49 | F0100 | 8 张 |
| 12-27 18:50 | F0101 | 8 张 |
| 12-27 18:51 | F0102 | 8 张 |
| 12-27 18:52 | F0103 | 8 张 |
| 12-27 18:52 | F0104 | 8 张 |
| 12-27 18:54 | F0105 | 8 张 |
| 12-27 18:54 | F0106 | 8 张 |
| 12-27 18:56 | F0107 | 8 张 |
| 12-27 18:56 | F0108 | 8 张 |
| 12-27 18:58 | F0109 | 8 张 |
| 12-27 18:58 | F0110 | 8 张 |
| 12-27 19:01 | F0111 | 8 张 |
| 12-27 19:01 | F0112 | 8 张 |
| 12-27 19:03 | F0114 | 8 张 |
| 12-27 19:03 | F0130 | 8 张 |
| 12-27 19:04 | F0115 | 8 张 |
| 12-27 19:04 | F0116 | 8 张 |
| 12-27 19:28 | F0117 | 8 张 |
| 12-27 19:28 | F0118 | 8 张 |
| 12-27 19:30 | F0119 | 8 张 |
| 12-27 19:30 | F0120 | 8 张 |
| 12-27 19:31 | F0121 | 8 张 |
| 12-27 19:31 | F0122 | 8 张 |
| 12-27 19:33 | F0123 | 8 张 |
| 12-27 19:33 | F0124 | 8 张 |
| 12-27 19:38 | F0125 | 8 张 |
| 12-27 19:38 | F0126 | 8 张 |
| 12-27 19:39 | F0127 | 8 张 |
| 12-27 19:39 | F0128 | 8 张 |
| 12-27 19:42 | F0131 | 8 张 |
| 12-27 19:42 | F0132 | 8 张 |
| 12-27 20:10 | F0133 | 8 张 |
| 12-27 20:10 | F0134 | 8 张 |
| 12-27 20:12 | F0135 | 8 张 |
| 12-27 20:12 | F0136 | 8 张 |
| 12-27 20:14 | F0137 | 8 张 |
| 12-27 20:14 | F0138 | 8 张 |
| 12-27 20:16 | F0139 | 8 张 |
| 12-27 20:16 | F0140 | 8 张 |
| 12-27 20:17 | F0141 | 8 张 |
| 12-27 20:17 | F0142 | 8 张 |
| 12-27 20:19 | F0143 | 8 张 |
| 12-27 20:19 | F0144 | 8 张 |
| 12-27 20:22 | F0146 | 8 张 |
| 12-27 20:22 | F0162 | 8 张 |
| 12-27 20:24 | F0147 | 8 张 |
| 12-27 20:24 | F0148 | 8 张 |
| 12-27 20:26 | F0149 | 8 张 |
| 12-27 20:26 | F0150 | 8 张 |
