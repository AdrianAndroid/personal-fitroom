# 换装技术路线调研：从参数化壳体到生成式试衣

- 调研日期：2026-12-24
- 调研状态：基于官方文档与论文的选型结论，**尚未完成真实 API 出图实测**
- 目标读者：后续接手的人或 AI
- 关联文档：`docs/dev-log/2026-12-23-realistic-avatar-clothing.md`（当前 3D 壳实现的操作记录）

## 1. 这次要解决的问题

写真数字人已经能加载、能换装，但用的是"参数化椭圆壳体"方案：按身高切片采出身体轮廓，逐层堆椭圆截面，再扫掠出袖子。

这条路的视觉上限很快就撞墙了：

- 只有宽度和深度两个参数，表达不出布料的重力和垂坠
- 没有骨骼，衣服和身体处在同一个坐标系里，身体一换姿势立刻穿模
- 没有布料材质，只有 `PhysicallyColor` 级别的纯色 + roughness

所以问题从"怎么把壳调得更贴合"变成了：**淘宝那套为什么那么自然？我们能不能用同样的办法？**

## 2. 淘宝那套是什么

淘宝的试衣服务叫 **AI 试穿（AI Try-On）**，背后的模型是 **Tstars-Tryon 1.0**，代表阿里巴巴淘宝/天猫团队，2026 年 4 月发布在 arXiv（2604.19748），19 位作者。

关键设计：**它根本不是 3D 换装**。

传统 VTON 做法是"抠掉原衣服区域，再往人身上贴新衣服"（inpainting 路线）。Tstars-Tryon 直接放弃这条思路，把试衣定义成**多图图像编辑任务**：输入人像 + 最多 6 张服装参考图，模型直接生成一张"这个人穿着这套衣服"的新照片。

架构上用统一的 MMDiT（Diffusion Transformer），能同时处理和协调多张参考图，让整套搭配自然融合。

训练分四阶段：

| 阶段 | 内容 | 解决的问题 |
|---|---|---|
| A | 基础预训练 | 通用图像生成能力 |
| B | 渐进提升分辨率 | 高分辨率合成的稳定性，不用全程高分辨率烧算力 |
| C | 试衣数据垂直 SFT | 按 8 个品类分别监控指标，防止"外套变好、鞋子退化" |
| D | RL 后训练（DiffusionNFT） | 四维奖励：服装保真度、身份一致性、背景保留、物理与结构逻辑 |

那个"物理与结构逻辑"维度是重点：**用奖励函数替代 3D 引擎的物理约束**，专门压制 AI 生成瑕疵（袖子穿进身体、扣子长错位置）。做法是每个条件采样 G 条轨迹，按 GRPO 风格算组内相对优势：

$$ A_i = \frac{R_i - \mathrm{mean}(\{R_j\}_{j=1}^{G})}{\mathrm{std}(\{R_j\}_{j=1}^{G})} $$

数据侧也不是人工标注，而是自动化的图像元素分解 + 检索召回 + 定制 captioner + VLM 后过滤 + 感知指标筛选，还会按"层次逻辑"合成叠穿搭配。

部署规模：淘宝 App 内已服务数百万用户、数千万次请求，论文称是当前最大规模的生产级 VTON 部署。

## 3. 它为什么"丝滑"

"丝滑"其实是两件不同的事，成因完全不同：

| | 视觉丝滑（边缘、光影、褶皱） | 交互丝滑（点一下就出） |
|---|---|---|
| 靠什么 | **没有几何，就没有穿模**。褶皱、垂坠、阴影都是生成模型一次性"画"出来的，边缘靠注意力机制融合 | 推理速度深度优化 + 算力放服务端 |
| 代价 | 输出是一张图，不是可旋转的模型 | 依赖网络与服务端资源 |

还有一层容易被忽略：衣服的质感直接来自**真实商品图的纹理先验**，不是程序化 PBR 材质，所以天生"像那件衣服"。

## 4. 但 Tstars-Tryon 拿不到

论文只放出了 **Tstars-VTON 评测集**，权重、训练数据、prompt rewriter 全部未公开，许可证 CC BY-NC-ND 4.0（非商业、禁止演绎）。论文和数据集页面都没有承诺任何 API、SDK 或权重发布。

想调它，唯一入口就是淘宝 App 里那个功能本身。**自己做产品复用不到。**

## 5. "中转"到底能不能绕过

这是最容易踩坑的地方，分两种完全不同的情况：

### 5.1 中转 Tstars / aitryon：不行

`aitryon`（阿里云百炼的 AI 试衣）是阿里自研闭源模型，只挂在自己的 DashScope 平台上。所谓"中转站能转 aitryon"，本质是**那些站自己买了一个百炼 key 再转卖给你**——能力仍是百炼那一套，你等于：

- 多付一层加价
- 把自己的真人照片交给第三方看（对写真数字人场景是实打实的隐私问题）
- 承担对方 key 被封、服务跑路的风险

这不是"绕过"，是"代购"。

### 5.2 中转开源模型：可以，但有许可证陷阱

反过来，开源 try-on 模型（IDM-VTON、CatVTON、OOTDiffusion）确实大量托管在 Replicate、fal.ai 这类平台上，能调。但 **IDM-VTON 和 CatVTON 的许可证明确只允许非商业用途**，很多教程不提这一点。如果 FitRoom 未来要上架或商用，这条线不能碰。

### 5.3 真正可用的替代：硅基流动

硅基流动（SiliconFlow）上有 **Qwen-Image-Edit**，官方博客列的四个能力里第四个就是 **Visual Try-On**——"模拟衣服、配饰、道具并真实地融合进画面"。价格 $0.04/张（约 ¥0.29），走标准 OpenAI 风格接口：

```json
POST https://api.siliconflow.cn/v1/images/generations
{
  "model": "Qwen/Qwen-Image-Edit-2509",
  "prompt": "让画面中的人物穿上第二张图里的这件上衣，保持人物面容、姿势和背景不变",
  "images": [
    { "url": "人物全身图" },
    { "url": "衣服平铺图" }
  ]
}
```

`Qwen-Image-Edit-2509` 最多接受 3 张输入图（老版本只接受 1 张），正好满足"人物 + 衣服 + 风格参考"。

注意这是**通用图像编辑模型**，不是专用试衣模型：没有专门的人体解析和服装 warp 模块，全靠 prompt 和参考图引导。稳定性、服装纹理保真、尺寸贴合度都会弱于专用模型，必须实测才知道够不够用。

## 6. 可落地方案横向对比

| 方案 | 价格/张 | 国内直连 | 商用许可 | 特点 |
|---|---|---|---|---|
| **硅基流动 Qwen-Image-Edit** | ≈¥0.29 | 是 | 是 | 通用编辑模型，支持 base64 直传，接入门槛最低 |
| 百炼 aitryon | ¥0.20 | 是 | 是 | 专用试衣模型，人体解析 + 贴合最稳 |
| 百炼 aitryon-plus | ¥0.50 | 是 | 是 | 质量更稳、更快 |
| 百炼 aitryon-parsing-v1 | ¥0.004 | 是 | 是 | 只做抠图，用于"保留原上装"场景 |
| fal.ai virtual-try-on | $0.04 | 需代理 | 是 | 一个端点多模型，背后是 FASHN / Kolors |
| FASHN 官方 API | $0.075/credit | 需代理 | 是 | 专用试衣，自动识别服装品类 |
| Replicate IDM-VTON | ≈$0.025 | 需代理 | **否** | 开源可改，许可证禁止商业使用 |
| Google Vertex | $0.06 | 需代理 | 是 | 需 GCP 项目 + 结算 |
| Kling 可灵 | $0.112/1K | 是 | 是 | 最长边限 2048px |

## 7. 决策

**先用硅基流动 Qwen-Image-Edit 验证可行性，跑通再决定要不要上专用模型。**

依据：

1. **门槛最低**：注册即送额度，支付宝充值，不需要建 OSS 桶（支持 base64 直传），一条 HTTP 请求就能出图
2. **一次验证两个致命疑问**：CG 渲染的写真人像能不能被试衣模型接受？换装后人脸会不会崩？这两个问题几毛钱就能验出来，不用先开百炼、先搞公网图床
3. **效果不够再升级**：如果 Qwen-Image-Edit 出来的衣服纹理糊、贴合差，说明通用编辑模型确实撑不住，那时再上 aitryon 或 FASHN，钱花得明白

## 8. 实施设计

### 8.1 产品形态：双模式

不论是哪家服务，这条路出来的都是**一张图**，不是可旋转的 3D 模型。所以最终形态一定是双模式：

```
试衣间 Tab
├── 3D 预览（已实现）      → 旋转看轮廓、换配色、即时反馈
└── 生成试穿照（待实现）    → 出图看真实上身效果
```

现有 3D 壳不白做：它解决"快速看轮廓"，生成式解决"看真实效果"。淘宝也是这个分工。

### 8.2 链路

```
┌─────────────────┐   ① 渲染全身正面图   ┌──────────────┐
│  FitRoom (iOS)  │ ──────────────────→ │  base64 直传  │
│  RealityKit 3D  │                      └──────┬───────┘
└────────┬────────┘                             │
         │ ② 提交 images[] + prompt               │
         ↓                                       ↓
   ┌──────────────────────────────────────────────┐
   │      硅基流动 Qwen-Image-Edit-2509            │
   └──────────────────────┬───────────────────────┘
                          │ ③ 返回结果图
                          ↓
              ┌───────────────────────┐
              │ 回显到 App「试穿照」    │
              └───────────────────────┘
```

### 8.3 若后续切百炼 aitryon 的关键约束

- 异步接口：`POST /api/v1/services/aigc/image2image/image-synthesis/`，必须带 `X-DashScope-Async: enable`，返回 `task_id`；查询走 `GET /api/v1/tasks/{task_id}`
- 参数：`person_image_url`（必填）、`top_garment_url`（上装/连衣裙）、`bottom_garment_url`（下装），后两者至少给一个
- 可选：`resolution`（-1 保持原图 / 1024 / 1280）、`restore_face`（默认 true 保留原脸）
- 任务耗时 15~30 秒，建议 3~5 秒轮询一次；结果 URL 有效期 24 小时
- **只接受公网 HTTP/HTTPS 图片链接，不支持本地路径**；百炼免费临时存储给的是 `oss://` 前缀，能否直通需实测，保险做法是自建 OSS 或静态服务
- 模特图要求：全身正面照、光照良好、手部完整、无遮挡、画面中有且仅有一个完整的人

## 9. 风险与待验证项

| # | 风险 / 待验证 | 影响 | 验证方式 |
|---|---|---|---|
| 1 | **CG 渲染人像能否作为"模特图"** | 最大不确定性。模型在真人数据上训练，3D 渲染图存在域差距 | 拿现有写真截图直接跑一次，看是否报 `InvalidPerson`、效果是否崩脸 |
| 2 | 通用编辑模型做试衣的保真度 | 服装纹理、版型可能走样 | 同一张人物 + 3 件衣服各跑一次，横向比对 |
| 3 | 公网图床 | aitryon 不接受本地文件 | 优先用硅基流动的 base64 规避；若必须用百炼则需 OSS |
| 4 | API Key 落在客户端 | 本地个人 App 可接受，但若分发则暴露 | 后续可用本机/云主机做一层代理 |
| 5 | 缺少服装平铺图素材 | 生成式试衣的输入是商品图，不是 3D 衣服 | 先准备几件白底平铺服装图做测试集 |
| 6 | 许可证 | IDM-VTON / CatVTON 非商用 | 商用只考虑百炼、硅基流动、FASHN、fal 等有商用许可的 |

## 10. 出处

- Tstars-Tryon 1.0 论文：https://arxiv.org/abs/2604.19748
- Tstars-Tryon 1.0 全文：https://arxiv.org/html/2604.19748v1
- 中文解读（含"闭源、仅放 benchmark"说明）：https://mllog.dev/en/posts/2026-04-26-tstars-tryon-virtual-try-on-mmdit/
- 开源情况说明：https://www.ngjoo.com/blog/2026-w17-tstars-tryon-deep-dive/
- 百炼 AI 试衣 API：https://help.aliyun.com/zh/model-studio/outfitanyone-api
- 百炼图片价格：https://help.aliyun.com/document_detail/610107.htm
- 百炼临时文件 URL：https://help.aliyun.com/zh/model-studio/get-temporary-file-url
- 硅基流动 Qwen-Image-Edit（含 Visual Try-On 能力说明）：https://www.siliconflow.com/es/blog/qwen-image-edit-now-available-on-siliconflow-advanced-text-semantic-and-appearance-editing
- 硅基流动图片生成接口文档：https://docs.siliconflow.cn/docs/api/images-generations-post
- fal.ai virtual try-on 定价：https://fal.ai/models/fal-ai/image-apps-v2/virtual-try-on/llms.txt
- FASHN API 定价：https://help.fashn.ai/plans-and-pricing/api-pricing
- 试衣 API 横向对比：https://www.corlen.io/blog/virtual-try-on-api-comparison-for-developers
- 开源模型许可证说明：https://genlook.app/developers/vs/open-source-models
