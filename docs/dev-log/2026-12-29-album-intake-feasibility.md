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

## 五、真机侧：实测通过（先踩了一个判断错误）

第一次我用 `xcrun devicectl device info apps --device C2D45033…` 判断装没装，解析出开发 App 数 **0**，据此在需求里写下「真机缺容器、无法验证」。**这个判断是错的**——App 明明装着。

改判依据：`devicectl device info files --domain-type appDataContainer --domain-identifier com.personal.fitroom.local` 能正常列出容器，根下 `Documents`、`Library` 全在，`Library/Application Support/FitRoom/fitroom-local-state.json` 也读得到。所以 `device info apps` 那个列表并不覆盖本 App，不能用来判安装状态。

随后实测推文件：

```
xcrun devicectl device copy to --device C2D45033-0E97-5F3F-BD74-A0E97B808445 \
  --domain-type appDataContainer --domain-identifier com.personal.fitroom.local \
  --source test-assets/garment-multiview/01-jeans --destination Documents/SeedPhotos
```

结果成功：容器路径 `/private/var/mobile/Containers/Data/Application/678B1AB3-F357-471F-BE11-98BD522D7226/Documents/SeedPhotos`，`front.jpg` 与 `back.jpg` 各 16 KB 都在（时间戳沿用源文件 2026-12-24 13:56）。

结论：真机灌文件这条路是**通的**，只差 App 内 `-fitroom.seed-photos` 入口把这批文件用 `PHPhotoLibrary` 写进相册（属于实施阶段）。判安装状态一律用容器探测，不用 `info apps`。

## 六、需求因此改了哪几处

- `specs/automated-testing-tryon/spec.md`：原「单品按用例成对预置，选图结果可断言」改为「以文件哈希验真而非猜测顺序」——用入库素材两张图的 SHA-256 断言「都来自本次灌入且互不相同」，槽位归属交给 L1 单测；新增「禁止顺序断言」「重复灌入不新增」「容器不存在时不假装成功」三个场景。
- `design.md`：真流程小节写入本次实测数据与三条结论。
- `tasks.md`：8.15–8.18 改为真实面板用例 + 哈希验真 + 相册重置 + 槽位单测；8.25 为真机补测。

## 七、结论

两条路都已实测：模拟器 `simctl addmedia` 能灌，真机 `devicectl copy to appDataContainer` 能推。剩下的是 App 内灌图入口（`-fitroom.seed-photos`），属于实施阶段。全程未写一行 App 代码。
