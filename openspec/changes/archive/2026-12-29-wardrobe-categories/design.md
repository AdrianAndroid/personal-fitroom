# Design

## 类别模型

`GarmentSlot` 直接承担类别职责，声明顺序即 UI 展示顺序：

```
top 上衣 → outerwear 外套 → bottom 下装 → shoes 鞋 → bag 包 → eyewear 眼镜 → headwear 帽子
```

槽位是 `[GarmentSlot: GarmentSelection]` 的字典键，新增 case 不影响旧数据解码：旧快照只包含曾经出现过的类别，其余缺省即「未穿着」。因此 `LocalSnapshot.schemaVersion` 保持不变。

## 为什么不再用固定三列

三列等分在 7 个类别下每格只剩不到 50 pt，中文标签会被截断。改为胶囊 chip + 横向滚动，类别数量不再受限，也让「包 / 眼镜 / 帽子」这类低频配饰有位置。

第二排复用原有单品卡片（68×54 缩略块 + 名称），同样横向滚动，末尾追加一个「拍照录入」占位卡。

## 占位几何

新类别在两条渲染路径都要可见，否则点选后画面无变化，无法验收：

- `AvatarFactory`（程序化人偶）：盒子/球体拼装，与现有风格一致。
- `RealisticAvatarStore.makeClothing`（写真数字人）：沿用实测轮廓的椭圆截面堆叠，配饰用固定解剖锚点（眼镜 y≈1.61、帽子 y≈1.66、包挂在髋部）。

版型仍是占位，不承诺还原用户真实衣物；真实资产走后续「模板 + 贴图投射」变更。

## 模拟器策略

142 MB / 200 万面的写真模型在模拟器软渲染下会触发 Metal XPC 崩溃。`RealisticAvatarStore` 在 `targetEnvironment(simulator)` 下直接返回不可用，回退程序化人偶；真机路径不变。
