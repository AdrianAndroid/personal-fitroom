# model-001 / 混元 V3.6 2M

- 生成平台：腾讯混元 3D Studio
- 模型：V3.6
- 输入：`test-assets/avatars/model-001/views/` 多视图
- 导出时间：2026-12-23
- 页面参数：约 1,998,944 面、1,159,875 顶点，开启纹理生成
- Release：<https://github.com/AdrianAndroid/personal-fitroom/releases/tag/v0.1.0>

## 原始文件

大体积原始模型通过 GitHub Release 分发，不提交到普通 Git 历史：

| 文件 | 大小（约） | 用途 |
| --- | ---: | --- |
| `hunyuan-v36-2m.fbx` | 163 MiB | 修模、骨骼和后续处理母版 |
| `hunyuan-v36-2m.glb` | 64 MiB | 网格、材质检查与格式转换 |
| `hunyuan-v36-2m.usdz` | 142 MiB | Apple 生态加载测试；未完成 RealityKit 验证 |
| `hunyuan-v36-2m.stl` | 95 MiB | 纯几何用途，不建议作为 App 纹理资产 |
| `hunyuan-v36-2m.zip` | 50 MiB | OBJ、MTL 与 PBR 纹理 |
| `hunyuan-v36-2m.mp4` | 324 KiB | 旋转展示 |
| `hunyuan-v36-2m-preview.gif` | 414 KiB | 旋转展示 |
| `hunyuan-v36-2m-SHA256SUMS.txt` | 校验清单 | 7 个二进制/压缩附件的 SHA-256 |

`SHA256SUMS.txt`（Release 附件名为 `hunyuan-v36-2m-SHA256SUMS.txt`）是下载前本地原始文件的 SHA-256 清单。在下载目录执行 `shasum -a 256 -c SHA256SUMS.txt` 可核对；如清单不在下载目录，请将其与模型文件放在同一目录后执行。

## 已检查的 GLB 结构

对 `hunyuan-v36-2m.glb` 的二进制 JSON 块检查结果：

- 1 个 node；
- 1 个 mesh；
- 1 个 material；
- 3 张 texture / image；
- `skins = 0`，`animations = 0`；
- 未使用 glTF 扩展。

因此它目前是**带纹理的静态完整人像**，没有已确认的骨骼、蒙皮或独立服装部件，不能直接接入当前上衣、下装、鞋三槽位换装。

## 待验证

- [ ] 下载后校验 SHA-256；
- [ ] 检查正面、侧面、背面、手指、鞋和腰部边缘；
- [ ] 验证 USDZ 在 iPhone / RealityKit 中的材质、尺度和内存；
- [ ] 减面、压缩纹理并控制 App 包体；
- [ ] 验证 FBX 是否能够拆出独立身体与服装、重新拓扑和绑定；
- [ ] 记录实际生成耗时、账号额度和商用/数据条款。

这些文件只用于技术与产品效果验证。测试输入原图含“豆包 AI 生成”标识，不作为真实人物身份相似度的验收依据。
