# 规格：app-no-bundled-assets（本次变更的部分修订）

## MODIFIED Requirements

### Requirement: 成品只来自服务返回并持久记录
试穿成品 MUST 由服务响应提供，8 方位图写入「这次生成独占」的目录 `Application Support/FitRoom/Results/<记录 id>/` 持久保存，成品记录随 `LocalSnapshot.results` 落盘。App MUST NOT 在 bundle 内预置成品，MUST NOT 自行合成成品，MUST NOT 在记录或请求中保存/携带服务端编号。

#### Scenario: 正常试穿
- **WHEN** 用户选中人像与单品并成功生成
- **THEN** App 上传图片到服务、显示生成进度、新建一条成品记录并把 8 张图写入该记录目录；界面停留在 2D 试穿画布，不自动跳 Tab

#### Scenario: 下次打开仍有成品记录
- **WHEN** 用户杀进程重开 App
- **THEN** 「成品」Tab 列出既有成品记录（时间倒序），图从各自记录目录读取；记录与图 MUST 在 App 重启后仍存在

#### Scenario: 只存一处
- **WHEN** 生成成功
- **THEN** MUST NOT 再往 `Caches/tryon-v2/` 写成品副本；旧版本遗留的该目录在首次启动时**迁成只读历史成品**（见 `tryon-results-history` 的「旧版成品迁移」），MUST NOT 直接删除

#### Scenario: 服务不可达
- **WHEN** 服务未启动或超时
- **THEN** 显示失败态与明确文案，可重试，不显示任何本地假成品，不写入成品记录

#### Scenario: 零内置素材不被破坏
- **WHEN** 检查构建产物 `FitRoom.app`
- **THEN** 内 `.jpg` 数量 MUST 为 0，衣橱与成品列表均不出现任何预置内容
