# Personal Fitroom

个人数字分身与 3D 试衣 App，优先支持 iOS，后续复用服务端、API 契约和 3D 资产规范扩展跨端。

## 当前状态

项目处于需求与技术设计阶段，尚未实现客户端和服务端代码。

首版范围：

- SwiftUI + RealityKit 参数化 3D 人偶；
- 上衣、下装、鞋三个槽位与预置 3D 服装；
- 换装、换色、旋转缩放、多套搭配、截图与分享；
- 个人衣服照片衣橱；
- 由服务端编排的异步 2D AI 照片试穿；
- Apple 登录、隐私授权、数据导出和账号删除。

明确不在首版实现：任意衣服照片自动生成可物理模拟的 3D 服装、全身扫描、实时布料和多姿势动画。

## 设计文档

完整需求和技术方案使用 [OpenSpec](https://github.com/Fission-AI/OpenSpec) 管理：

- [项目提案](openspec/changes/bootstrap-ios-mvp/proposal.md)
- [技术设计](openspec/changes/bootstrap-ios-mvp/design.md)
- [实施任务](openspec/changes/bootstrap-ios-mvp/tasks.md)
- [能力规格](openspec/changes/bootstrap-ios-mvp/specs/)

校验当前变更：

```bash
openspec validate bootstrap-ios-mvp --strict
```

实施时可在 Claude Code 中运行 `/opsx:apply`。
