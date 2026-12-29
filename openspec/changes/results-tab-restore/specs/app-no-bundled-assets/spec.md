# 规格：app-no-bundled-assets（本次变更的部分修订）

## MODIFIED Requirements

### Requirement: 成品只来自服务返回并持久记录
试穿成品 MUST 由服务响应提供，8 方位图落临时缓存 `Caches/tryon-v2/<本地签名>/`，**不再复制副本**；成品的**记录**（人像 id、单品 id、签名、时间、标题）MUST 随 `LocalSnapshot.results` 落盘持久保存。App MUST NOT 在 bundle 内预置成品，也 MUST NOT 自行合成成品，MUST NOT 在记录或请求中保存/携带服务端编号。

#### Scenario: 正常试穿
- **WHEN** 用户选中人像与单品并成功生成
- **THEN** App 上传图片到服务、显示生成进度、8 张图写入 `Caches/tryon-v2/<签名>/`，并按签名写入（或更新）一条成品记录；界面停留在 2D 试穿画布，不自动跳 Tab

#### Scenario: 下次打开仍有成品记录
- **WHEN** 用户杀进程重开 App
- **THEN** 「成品」Tab 列出既有成品记录（时间倒序），图从 `Caches/tryon-v2/` 读取；记录 MUST 在 App 重启后仍存在

#### Scenario: 缓存被系统清理
- **WHEN** `Caches/tryon-v2/<签名>/` 被系统或设置页清空
- **THEN** 成品记录仍在列表中，详情显示「图已被系统清理」并提供重出入口，MUST NOT 静默删除记录

#### Scenario: 服务不可达
- **WHEN** 服务未启动或超时
- **THEN** 显示失败态与明确文案，可重试，不显示任何本地假成品，不写入成品记录

#### Scenario: 零内置素材不被破坏
- **WHEN** 检查构建产物 `FitRoom.app`
- **THEN** 内 `.jpg` 数量 MUST 为 0，衣橱与成品列表均不出现任何预置内容
