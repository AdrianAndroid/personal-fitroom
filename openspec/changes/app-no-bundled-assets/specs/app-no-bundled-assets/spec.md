# 规格：App 零内置素材

## ADDED Requirements

### Requirement: App bundle 不含测试素材
App 构建产物 SHALL NOT 包含任何示例图片、示例清单或内置 3D 模型；`FitRoom.app` 内 `.jpg` 数量 MUST 为 0。

#### Scenario: 全新安装首启
- **WHEN** 用户首次打开 App
- **THEN** 衣橱为空，只显示 `＋` 与录入引导，不出现任何示例衣服或成品图

### Requirement: 素材只从系统相册录入
所有素材 MUST 由用户通过系统相册选择并写入 App 沙盒；App MUST NOT 从 bundle、仓库或网络预置素材。

#### Scenario: 录入一套衣服
- **WHEN** 用户点衣橱左上角 `＋` → 录入衣服 → 在某方位槽选图
- **THEN** 该槽立即显示预览；点完成后素材写入 `Documents/wardrobe/garments/<uuid>/` 并出现在衣橱，App 重启后仍在

#### Scenario: 删除素材
- **WHEN** 用户删除某件素材
- **THEN** 该素材从沙盒移除，衣橱不再显示，不出现任何内置兜底

### Requirement: 成品只来自服务返回
试穿成品 MUST 由服务响应提供，并只落在 `Caches/tryon/<served_code>/`；App MUST NOT 在 bundle 或库内保存成品，也 MUST NOT 把成品做成可长期管理的层级。

#### Scenario: 正常试穿
- **WHEN** 用户选中人像与单品并发起试穿
- **THEN** App 上传图片到服务、显示生成进度、下载 8 张并显示；再次试听同一组合时直接命中缓存

#### Scenario: 服务不可达
- **WHEN** 服务未启动或超时
- **THEN** 显示失败态与明确文案，可重试，不显示任何本地假成品

### Requirement: App 不出现编号概念
App MUST NOT 在任何界面展示素材编号，也 MUST NOT 在请求中发送编号字段；试穿请求只携带图片与常规参数。
App MUST NOT 通过图片内容推断编号。

#### Scenario: 发起试穿
- **WHEN** 用户选中相册录入的人像与单品发起试穿
- **THEN** 请求只带图片（`model_image` / `garment_image*` / `category` / `views`），不带任何编号
- **AND** 服务按兜底套回放时，App 正常显示成品，不把它误判为失败
