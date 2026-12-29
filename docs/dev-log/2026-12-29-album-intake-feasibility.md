# 单品能不能先进相册再走真实面板：可行性实测

日期 2026-12-29。用户要求「先把单品放进图库，再自动化测试导入，走整个流程」，并明确先只写需求。实测只验证前置条件，未改动任何 App 代码。

## 一、素材够不够

`test-assets/garment-multiview/` 共 **18 套单品**，每套 `front.jpg` + `back.jpg`，合计 36 张：

- 上装：02-blue-jacket、09-green-hoodie、17-gray-tshirt-360、18-dark-henley-360、06-vest-360、10-olive-trench-coat
- 下装：01-jeans、07-tan-trousers、08-orange-shorts
- 鞋：03-sneakers、13-air-max-90、14-dunk-low
- 包：04-leather-bag、15-brooklyn-bag、16-swing-zip-bag
- 眼镜：05-sunglasses、11-aviator-sunglasses、12-clubmaster-sunglasses

正好对应「录入衣服」的正面、背面两个槽，且够搭一整套组合。人像另有 1 套 8 方位；`tools/mock-tryon-api/pool/` 141 套成品。

## 二、模拟器：`simctl addmedia` 可用

在 iPhone 15 Pro（`1CB863B1…`，iOS 17.2）与 `iPhone15Pro-26`（`389C497D…`，iOS 26.2）两台模拟器上执行：

```
xcrun simctl bootstatus <UDID> -b
xcrun simctl addmedia <UDID> test-assets/garment-multiview/01-jeans/front.jpg .../back.jpg
```

结果：退出码 0，文件落到 `data/Media/DCIM/100APPLE/`，并且被 `data/Media/PhotoData/Photos.sqlite` 的 `ZASSET` 登记（`389C497D` 那台总数 6 → 8）。

## 三、顺序不可控（推翻了原先的断言假设）

灌进去的是 `front.jpg`(16849 B) 在前、`back.jpg`(16345 B) 在后，相册里落成：

| 文件名 | 大小 | 实际是 |
| --- | --- | --- |
| IMG_0007.JPG | 16345 B | back |
| IMG_0008.JPG | 16849 B | front |

**编号顺序与命令行参数顺序相反。** 系统按文件 mtime 与编号自行排，同批两图 mtime 相同时先后不可预测。因此「面板第一张 = 正面」这个断言假设不成立，需求里已删掉。

## 四、重复灌入不新增

对同一批文件再执行一次 `addmedia`，`ZASSET` 总数仍是 8，不产生新照片。意味着「想换顺序就再灌一次」也走不通；用例开始前必须重置相册。

## 五、真机侧：暂无法验证（缺容器）

`xcrun devicectl device info apps --device C2D45033…` 解析出开发 App 数 **0**，这台 iPhone 当前没装本 App，`--domain-type appDataContainer` 没有目标容器，`copy to` 无法验证。

已确认命令本身支持该 domain：

```
xcrun devicectl device copy to --device <UDID> --domain-type appDataContainer \
  --domain-identifier com.personal.fitroom.local --source <dir> --destination Documents/SeedPhotos
```

真机补测列为任务 8.25：先装 App、再推一对单品、用 `copy from` 拉回比对；未装 App 时脚本必须非零退出并提示，不许报成功。

## 六、需求因此改了哪几处

- `specs/automated-testing-tryon/spec.md`：原「单品按用例成对预置，选图结果可断言」改为「以文件哈希验真而非猜测顺序」——用入库素材两张图的 SHA-256 断言「都来自本次灌入且互不相同」，槽位归属交给 L1 单测；新增「禁止顺序断言」「重复灌入不新增」「容器不存在时不假装成功」三个场景。
- `design.md`：真流程小节写入本次实测数据与三条结论。
- `tasks.md`：8.15–8.18 改为真实面板用例 + 哈希验真 + 相册重置 + 槽位单测；8.25 为真机补测。

## 七、结论

模拟器这条路今天就能跑通，可作为 CI 门禁的基础；真机这条路的形式已确认（`devicectl` 支持 appDataContainer），但要在装了 App 之后才谈得上验证。全程未写一行 App 代码。
