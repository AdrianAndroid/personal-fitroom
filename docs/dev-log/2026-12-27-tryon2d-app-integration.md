# 2D 试穿接入外套 / 包 / 眼镜

## 做了什么

- `combos.json` 升 v2（`scripts/gen-combos.py` 从 manifest 生成）：54 组净搭配 + `codes`（单品 id → jn/af1 这类短代号）+ `accessoryBase = gt-jn-af1`。
- 取图统一：一律 `Views/<目录>/<方位>.jpg`，正面回落旧版 `TryOn2D/<目录>.jpg`。新增目录（`bagfit-*`、`b28-*`、`accessories/*`）本来就只有目录版。
- 解析链（`TryOn2DLibrary.resolve`）：
  1. 包 + 牛仔裤 + 白 AF1 → `bagfit-<包>-<上装>`（完全命中）
  2. 包 Brooklyn28 + 白 AF1 → `b28-<下装>-af1`（下装精确，上装若非灰短袖给替身提示）
  3. 包但下装/鞋不匹配 → 仍给 `bagfit-*`，提示「基于牛仔裤 + 白 AF1」
  4. 眼镜 + `gt-jn-af1` → `accessories/eyewear-<镜>`
  5. 净搭配 `<上装>-<下装>-<鞋>`
  6. 都没有 → 画布「这套组合还没有生成」
- UI：右侧栏 5 项（上衣/下装/鞋/包/眼镜）；浮层新增「外套」「包」「眼镜」三节，包/眼镜带「不背 / 不戴」格；画布左下角显示替身提示。
- `sync-8views.sh` 跳过 `refs/`，并支持 `accessories/<件>/` 多一层目录；同步后 76 个目录 / 648 张。

## 验证

- 真机 iPhone 11（UDID 00008030-001358121E04802E）：`xcodebuild test` 17 个单测 + 2 个 UI 测试全过。
  其中 `testResolvePicksAccessoryImages` 覆盖：包完全命中、包+替身下装、长背带包下装命中、眼镜命中、眼镜回落净搭配、外套走三段式。
- 已装机并启动，留一个运行中的客户端待验收。

## 已知限制

- 配件没有 alpha 抠图，所以「包 + 眼镜」「外套 + 包」这类叠加组合无法真正叠在一起：解析链每次只给一张最接近的整图，靠提示文案说明替身关系。
- `bagfit-*` 只覆盖 牛仔裤 + 白 AF1；其它下装/鞋会落到净搭配或带提示的替身图。
