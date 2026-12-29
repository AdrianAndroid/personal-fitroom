# 规格：app-no-bundled-assets

> 本文件由归档批次 `2026-12-29` 机械合并生成，**不要手改**：新增/修改需求请开新变更，
> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、
> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。
> 来源变更：`app-no-bundled-assets`；原始增量保留在各变更目录的 `specs/` 中。

## Requirements

### Requirement: App bundle 不含测试素材
<!-- source: app-no-bundled-assets -->
App 构建产物 SHALL NOT 包含任何示例图片、示例清单或内置 3D 模型；`FitRoom.app` 内 `.jpg` 数量 MUST 为 0。

#### Scenario: 全新安装首启
- **WHEN** 用户首次打开 App
- **THEN** 衣橱为空，只显示 `＋` 与录入引导，不出现任何示例衣服或成品图

### Requirement: 素材只从系统相册录入
<!-- source: app-no-bundled-assets -->
所有素材 MUST 由用户通过系统相册选择并写入 App 沙盒；App MUST NOT 从 bundle、仓库或网络预置素材。

#### Scenario: 录入一套衣服
- **WHEN** 用户点衣橱左上角 `＋` → 录入衣服 → 在某方位槽选图
- **THEN** 该槽立即显示预览；点完成后素材写入 `Documents/wardrobe/garments/<uuid>/` 并出现在衣橱，App 重启后仍在

#### Scenario: 删除素材
- **WHEN** 用户删除某件素材
- **THEN** 该素材从沙盒移除，衣橱不再显示，不出现任何内置兜底

### Requirement: 成品只来自服务返回并持久保留
<!-- source: app-no-bundled-assets -->
试穿成品 MUST 由服务响应提供，8 方位图由服务响应直接写入 `Application Support/FitRoom/Results/<成品 id>/` 持久保存（不再经过 `Caches/tryon-v2` 中转）；元数据随 `LocalSnapshot.results` 落盘。App MUST NOT 在 bundle 内预置成品，也 MUST NOT 自行合成成品。

#### Scenario: 正常试穿
- **WHEN** 用户选中人像与单品并发起试穿
- **THEN** App 上传图片到服务、显示全屏生成进度、下载 8 张、存成一条持久成品记录并在试穿页画布直接显示（不自动切 Tab）

#### Scenario: 下次打开还在
- **WHEN** 用户杀进程重开 App，且已有保存的成品
- **THEN** 「成品」Tab（第三位）按生成时间倒序列出全部成品，可进详情切 8 方位；没有成品时显示空态与「去试穿」

#### Scenario: 重新生成
- **WHEN** 用户在试穿页画布右上角点「重新生成」（当前组合已命中成品时才出现）
- **THEN** App 按该组合重新请求服务，成功后覆写同一条记录的 8 张图并刷新时间；失败时给出明确提示，不删除原成品

#### Scenario: 清理无主图片
- **WHEN** 用户在设置页点「清理无主图片」
- **THEN** 只删没有任何成品记录引用的目录（含写坏的 `.tmp` 残留），已有成品仍在「成品」Tab 正常显示

#### Scenario: 服务不可达
- **WHEN** 服务未启动或超时
- **THEN** 显示失败态与明确文案，可重试，不显示任何本地假成品

### Requirement: App 不出现编号概念
<!-- source: app-no-bundled-assets -->
App MUST NOT 在任何界面展示素材编号，也 MUST NOT 在请求中发送编号字段；试穿请求只携带图片与常规参数。
App MUST NOT 通过图片内容推断编号。

#### Scenario: 发起试穿
- **WHEN** 用户选中相册录入的人像与单品发起试穿
- **THEN** 请求只带图片（`model_image` / `garment_image*` / `category` / `views`），不带任何编号
- **AND** 服务按兜底套回放时，App 正常显示成品，不把它误判为失败
