# Tasks

## 1. 数据与资源
- [x] 1.1 `scripts/gen-combos.py` 从 `manifest.json` 生成 `combos.json` v2（54 组 + codes + accessoryBase）
- [x] 1.2 `scripts/sync-8views.sh` 跳过 `refs/`，把 75 套 + 6 配件同步进 `Resources/TryOn2D/Views`

## 2. 域模型
- [x] 2.1 `TryOn2DSlot` 增加 outerwear / bag / eyewear
- [x] 2.2 取图统一到 `Views/<目录>/<方位>.jpg`，front 回落顶层单图
- [x] 2.3 `resolve(top:bottom:shoes:bag:eyewear:)` 实现解析链与替身 note

## 3. UI
- [x] 3.1 右侧栏 5 项：上衣 / 下装 / 鞋 / 包 / 眼镜
- [x] 3.2 浮层新增「外套」「包」「眼镜」三节，包/眼镜带「不背 / 不戴」格
- [x] 3.3 画布显示替身提示，标题带上包/眼镜名

## 4. 验收（真机 iPhone 11）
- [x] 4.1 真机构建 + 安装 + 启动，截图核对：外套组合、包×上装、眼镜、无图回落
- [x] 4.2 提交并推送

## 5. 衣橱对齐试穿（追加）
- [x] 5.1 衣橱改成「大图 + 右侧窄栏 + 滑入浮层」同一骨架
- [x] 5.2 单品大图取图集正面/背面（GarmentTextures.side），左右按钮与横滑都能切
- [x] 5.3 窄栏 6 类别 + 浮层按类别分节，选中即穿上
