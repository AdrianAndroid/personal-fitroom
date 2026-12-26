# Spec Delta

## MODIFIED Requirements

### Requirement: 试穿入口

系统 SHALL 只提供一个试穿入口：2D 试穿。3D 试穿 MUST NOT 出现在 Tab、衣橱、搭配等任何界面中；用户 MUST NOT 能通过任何点击进入 3D 场景。

#### Scenario: 启动落地 2D

- **WHEN** 用户冷启动 App
- **THEN** 首页是 2D 试穿页，Tab 栏里没有「3D 试穿」

#### Scenario: 衣橱选中不跳页

- **WHEN** 用户在衣橱里点一件单品
- **THEN** 该单品被标记为已穿上，页面停留在衣橱

#### Scenario: 搭配页不指向 3D

- **WHEN** 用户打开「搭配」页且没有任何搭配
- **THEN** 空态只说明当前不支持保存搭配，不出现「去试衣间」按钮

## REMOVED Requirements

### Requirement: 3D 人偶试穿与视角控制

**Reason**：产品现阶段只做 2D 搭配；3D 换装壳效果不达标（肩线、贴合、原模型自带衣物遮挡），继续维护只会拖慢主线。

**Migration**：3D 页面、ARKit 场景、程序化人偶与写真模型加载代码整体归档到仓库 `archive/3d-studio/`，恢复步骤见该目录 README 与本次变更的 design.md；持久化里的 `AvatarProfile` / `Outfit` / `CameraState` 字段保留不动，旧数据仍可读。
