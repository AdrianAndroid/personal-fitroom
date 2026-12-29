# Design

## 口径

| 块 | 内容 | 张数 | 状态 |
|---|---|---|---|
| 整图 | 6 上装（dh/gh/gt/ve/bj/ot）× 3 下装 × 3 鞋 × 8 方位 | 432 | 完成 |
| 配件层 | 3 包 + 3 墨镜，各 1 正面 + 4 生成 + 3 镜像 | 48 | 完成（未抠 alpha） |
| 长背带包 | Brooklyn28 × 3 下装 × 8 方位 | 24 | 完成 |
| 包×上装 L2 | 3 包 × 6 上装 × 8 方位 | 144 | 待做 |

## 生成方式

- 模型 `seedream_5.5`，1254×1881，`image_edit` 单次最多 10 条 request。
- 外套：参考图1 = 对应下装/鞋的 `gt-*` 正面图（保证同一人同一下装），参考图2 = 白底单品图（`refs/bj.jpg`、`refs/ot.jpg`）。白底单品图不是生成的，而是从仓库已有商品图集 `Resources/Garments/*-atlas.jpg` 左半裁出、白底正方化 768×768。
- 视角：每套只生成 front / fl45 / left / back / bl45，fr45 / right / br45 用 `sips -f horizontal` 本地镜像（秒级，不耗额度）。
- 视角提示词必须描述**人物朝向**（「左肩靠近镜头、脸朝画面右侧」「只见左侧身体」），不能说「相机移到左侧」。
- 侧视图最大坑：模型容易把长袖画成无袖马甲。对策是用该套已验证有袖的 `fl45` 图作参考，再要求「再往左转约 45 度，袖管完整包住手臂到手腕」。

## 目录与命名

```
assets/tryon2d-views/
  <套名>/front.jpg … br45.jpg        套名 = <上装>-<下装>-<鞋>，外套为 bj-/ot- 前缀
  b28-<下装>-af1/…                   长背带包配套图
  accessories/<配件id>/front.jpg …   配件层，配件id 与 Garment.textureID 一致
  refs/                              白底单品参考图（生成用，不进 App）
```

## 与 App 的关系

- 本次只产素材与清单（`manifest.json` v2：`setCount`/`totalImages`/`accessories`）。
- App 侧合成（配件层叠加、L2 取图优先级）另立变更，避免一次改动过大。
- 图片仍不入 git：`scripts/sync-8views.sh` 同步到 `Resources/TryOn2D/Views/`，folder reference 打包。

## 风险

- 镜像会让带包/带 logo 的方位左右互换，作为测试素材可接受；L2 与配件层生成时已按方位真实出图。
- `bl45` 偶发退化成近似正背，与 `back` 视觉重复，重跑成本高，测试素材暂接受。
