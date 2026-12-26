# Proposal

## Why

当前只有上衣、下装、鞋三个固定槽位，且槽位选择是三等分、不滚动的按钮：类别数一多就挤满一行，包、眼镜、帽子这类配饰也无处安放。用户的核心诉求是「自己录入的衣服都能点选上身」，第一步必须先把衣橱的类别结构撑开。

## What Changes

- 槽位从 3 个扩展到 7 个类别：上衣、外套、下装、鞋、包、眼镜、帽子。
- 底部操作区改为两排横向滚动：第一排是类别，第二排是该类别下的单品；两排都支持左右滑动。
- 每个类别补充内置占位单品（含一个「拍照录入」占位入口，明确标注开发中，不发起任何生成任务）。
- 程序化人偶与写真数字人两条渲染路径都补齐新类别的占位几何，保证点选后能看到变化。
- 模拟器跳过 142 MB 写真模型加载，避免 Metal 软渲染崩溃，便于 UI 迭代；真机仍走写真数字人。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `local-3d-studio`: 三槽位换装扩展为七类别衣橱；新增类别/单品双排浏览要求。

## Impact

- 修改 `Domain/Garment.swift`、`Rendering/AvatarFactory.swift`、`Rendering/RealisticAvatarStore.swift`、`Features/Studio/StudioView.swift`。
- 本地快照无需升版本：槽位是字典键，旧数据只含已有类别，新增类别缺省为未穿着。
- 不新增网络请求、第三方依赖或付费调用。
