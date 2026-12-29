# 规格：素材优化流水线（抠图 / 多方位生成，后续接入）

> 本次变更只定义需求，不实现。落地排在成品 Tab 之后。

## ADDED Requirements

### Requirement: 原图与展示图分离
录入流程 MUST 先把用户所选原图单独保存（`originals/<角度>.jpg`），再把优化服务产出的图写为素材的展示图（`views/<角度>.png`）。App MUST NOT 把原图当展示图使用，选择器、试穿画布、成品详情 MUST NOT 显示原图。

#### Scenario: 正常录入
- **WHEN** 用户在某个方位槽选好图并点完成
- **THEN** 原图先落 `originals/`，随后调用优化服务；成功后展示图来自服务返回，衣橱里看到的是优化后的图

#### Scenario: 未完成优化
- **WHEN** 优化服务尚未返回或失败
- **THEN** 该素材不进入选择器（衣橱显示「待优化」状态并可重试），画布与选择器仍不出现原图

#### Scenario: 原图用途受限
- **WHEN** 读取 `originals/`
- **THEN** 仅用于重跑优化与计算内容指纹，MUST NOT 作为任何界面展示源

### Requirement: 优化服务契约
App SHALL 以「原图 + 类别（上衣/下装/鞋/包/眼镜/人像）+ 目标方位」调用优化服务；服务 MUST 返回至少正面一张，可返回多方位；允许透明底 PNG。返回的方位名 MUST 落在既有 8 方位枚举内。
接入顺序 SHALL 先接本地 mock（`/v1/garments/optimize`，形状对齐真实接口、只多一个素材编号参数），真实第三方接口留待后续切换，App 请求形状 MUST 保持不变。

#### Scenario: 先接本地 mock
- **WHEN** 开发与验收阶段
- **THEN** 优化请求发往本地 mock 服务，返回本地图模拟的透明底结果，不产生第三方计费，离线可用

#### Scenario: 将来切真实接口
- **WHEN** 用户在设置里填入真实优化服务地址与凭据
- **THEN** 同一套请求形状发往真实服务，除地址与凭据外不改代码

#### Scenario: 返回多方位
- **WHEN** 服务返回正面与两个侧面
- **THEN** 三个方位各自写入 `views/`，其余方位按既有规则回退到最接近方位

#### Scenario: 返回单张
- **WHEN** 服务只返回正面
- **THEN** 素材标记为「仅正面」，列表与详情按既有 `isFrontOnly` 规则提示

#### Scenario: 服务失败
- **WHEN** 超时、HTTP 错误或返回空
- **THEN** 素材保持「待优化」，给出失败原因与「重试」；MUST NOT 落一个半成品进选择器

### Requirement: 素材版本与重跑
每个素材 SHALL 带一个 `revision` 整数，优化成功写图时自增。素材 id 与内容指纹 MUST 在重跑前后保持不变。

#### Scenario: 重跑优化
- **WHEN** 用户对某素材点「重新优化」并成功
- **THEN** `revision` 加一，展示图被替换，素材 id 不变，衣橱排序与引用关系不变

#### Scenario: 重跑失败
- **WHEN** 重新优化失败
- **THEN** 沿用上一次成功的展示图，`revision` 不变，给出失败提示

#### Scenario: 旧成品不受影响
- **WHEN** 素材重跑后，此前生成的成品仍在列表中
- **THEN** 旧成品仍显示它当时那套图（其签名与目录未被改写），只是与新图不再对应

### Requirement: 身份判定先于优化
素材的身份 ONLY 由录入原图的结构指纹（16×16 dHash）决定；优化服务产出的图 MUST NOT 参与身份判定与查重。

#### Scenario: 同一原图二次录入
- **WHEN** 用户再次录入同一张原图
- **THEN** 在调用优化服务之前就命中查重提示（见 `tryon-cache-identity`），无需重复消耗 API

#### Scenario: 优化结果不稳定
- **WHEN** 同一原图两次优化产出的图不完全一样
- **THEN** 仍是同一个素材（同一 id、同一内容指纹），不因此产生第二个条目

### Requirement: 优化结果不进入版本控制与包体
优化产物 MUST 只存在于 App 沙盒或服务端素材目录，MUST NOT 打进 App bundle，MUST NOT 提交进 Git 仓库。

#### Scenario: 打包检查
- **WHEN** 检查构建产物
- **THEN** `FitRoom.app` 内 `.png` / `.jpg` 数量为 0（与零内置素材口径一致）
