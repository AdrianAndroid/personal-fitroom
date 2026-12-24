# Hyper3D 图生 3D 实测：换装图 → 3D 模型

> 日期：2026-12-24
> 目的：验证「美图换装出图 → 图生 3D → 可用 3D 资产」这条链路是否能跑通，并评估质量。

## 结论

链路打通了。一张换装图进去，出来一个 50 万面、带 PBR 贴图、T-Pose 的可用人形模型，usdz/glb 都能直接进 RealityKit。

- 模型：`hyper3d-gen2-260112`（影眸科技，托管在火山方舟）
- 消耗：30,000 tokens（免费额度内，未花钱）
- 耗时：约 2 分 24 秒（19:13:14 提交 → 19:15:38 完成）
- 产物：23 MB GLB，500,000 三角面，329,402 顶点
- 尺寸：1.718 × 1.902 × 0.436（米，宽×高×深）

## 输入

`test-assets/tryon/cg-tryon/cg-result-01.jpg` — 美图换装结果，1696×2528，CG 数字人穿绿卫衣 + 卡其裤 + 黑 Air Max。

## 调用方式

异步任务接口，两步：创建 → 轮询。

```bash
# 1. 创建任务
curl -X POST https://ark.cn-beijing.volces.com/api/v3/contents/generations/tasks \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ARK_API_KEY" \
  -d '{
    "model": "hyper3d-gen2-260112",
    "content": [
      {"type": "image_url", "image_url": {"url": "data:image/jpeg;base64,<base64>"}},
      {"type": "text", "text": "Full body human character, standing upright... --material PBR --mesh_mode Raw --quality_override 500000 --TAPose true"}
    ]
  }'
# → {"id":"cgt-20261224191314-wvlsl"}

# 2. 轮询
curl "https://ark.cn-beijing.volces.com/api/v3/contents/generations/tasks/cgt-20261224191314-wvlsl" \
  -H "Authorization: Bearer $ARK_API_KEY"
# → status: queued | running | succeeded | failed
# 成功时 content.file_url 给下载链接（有效期 7 天）
```

### 关键参数（写在 text 字段里，`--参数名 值` 形式）

| 参数 | 本次取值 | 说明 |
|---|---|---|
| `--TAPose` | `true` | **强制 T/A-Pose，人体重建必开**，否则姿势不可控、没法绑骨 |
| `--mesh_mode` | `Raw` | 三角面，范围 [500, 1,000,000]；`Quad` 是四边面 [1000, 200,000] |
| `--quality_override` | `500000` | 面数，建议 ≥150000 |
| `--material` | `PBR` | PBR / Shaded / All / None（None=白模） |
| `--addons` | 未设 | 设 `HighPack` 可出 4K 贴图，默认 2K |

## 效果评估

四视角渲染见 `hyper3d-cg-tryon-multiview.png`。

**做对的**
- 服装还原准确：绿卫衣的兜帽、抽绳、口袋、袖口螺纹都在；卡其裤的阔腿版型和前褶也对
- 鞋子认出来了，Air Max 的厚底造型在
- 头发重建了马尾，正面/背面都能看出来
- 面部五官完整，CG 脸没有崩
- **T-Pose 生效**，手臂平举，这是能绑骨换装的前提
- 带 PBR 贴图，颜色不是灰模

**有问题的**
1. **手指糊了** —— 五指粘成一片尖锥。单图重建的通病，手部信息量太小
2. **背面是"猜"的** —— 只有一张正面图，背面卫衣的兜帽形状、头发走向都是模型脑补的，跟真实背面不一致
3. **侧面偏薄** —— 深度 0.436m，虽然符合人体比例，但衣服层次感不足，看着像纸片
4. 马尾与头部的衔接处有断层

## 和之前方案比

| 方案 | 结果 |
|---|---|
| 混元 GLB 换装 | `skins=0`、`animations=0`，模型是死的，没法换装 |
| **Hyper3D 图生 3D** | **50 万面、PBR 贴图、T-Pose，可直接进 RealityKit** |

这是第一次拿到真正能用的 3D 资产。

## 下一步

1. **多视角输入**：Hyper3D 支持 1–5 张图。把 `test-assets/garment-multiview/` 里的多视角素材，或者用换装接口生成「正面/侧面/背面」三张，一起喂进去，解决"背面靠猜"的问题
2. **面数档位对比**：500000 已经不错，试 1000000 看手指有没有改善
3. **验证绑骨**：T-Pose 模型进 RealityKit 后能否加骨骼
4. **剩余额度**：150,000 tokens / 30,000 = 还能跑 4 次免费

## 成本

- 本次：0 元（免费额度）
- 正式计费：1.80 元/次（30K token × 0.06 元/K token）
- 资源包：150 元 100 次（1.5 元/次）、1000 元 1000 次（1.0 元/次）

## 复现

```bash
# 渲染四视角（本地查看器）
cd tools/glb-render
cp <某个>.glb ./model.glb
python3 -m http.server 8765 &
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --enable-unsafe-swiftshader --use-angle=swiftshader \
  --window-size=1600,1200 --virtual-time-budget=90000 \
  --run-all-compositor-stages-before-draw \
  --screenshot=out.png "http://127.0.0.1:8765/index.html"
```

> 踩坑记录：macOS 的 ModelIO / SceneKit **不支持 .glb**（`MDLAsset` 报 "unknown extension"），所以走了 three.js + headless Chrome 的路子。必须带 `--enable-unsafe-swiftshader`，否则 WebGL 软渲染被拒，截出来是全白。
>
> 第二个坑：three.js 不能走 CDN。从 jsdelivr 加载时一旦网络抖动，脚本不执行、页面全白且没有任何报错。必须把 `three.min.js` 和 `GLTFLoader.js` 下到本地。

---

# 横向对比：Hyper3D-Gen2 vs Doubao-Seed3D-2.0

同一张换装图（`cg-result-01.jpg`），参数都按 50 万面档，跑出来的差别比预想的大。

| | Hyper3D-Gen2 | Doubao-Seed3D-2.0 |
|---|---|---|
| 三角面 | 500,000 | 499,825 |
| 顶点 | 329,402 | 324,439 |
| 尺寸（米） | 1.718 × 1.902 × 0.436 | 0.577 × 2.000 × 0.445 |
| 姿势 | **T-Pose（强制）** | 自然站姿，手臂垂下 |
| 耗时 | 2 分 24 秒 | 4 分 20 秒 |
| 产物 | 单个 .glb | zip（内含 `pbr/mesh_textured_pbr.glb`） |
| 消耗 | 30,000 tokens | 30,000 tokens |

## Seed3D 的优势

**贴图和细节明显更强。** 卫衣的布料褶皱、口袋走向、袖口螺纹都有层次；鞋子能看清 Nike 的 logo 和鞋型结构；头发是一缕一缕的，不是一整块。Hyper3D 那边贴图更"平"，像塑料件。

**姿势更自然。** 保留了原图的站姿，不是强行掰成 T-Pose。拿来给人看效果，Seed3D 更像"真人"。

**侧面厚度略好**（0.445 vs 0.436）。

## Hyper3D 的优势

**T-Pose 是硬需求。** 要往模型上套衣服或者绑骨骼，必须手臂展开、腋下留出空间。Seed3D 手臂贴身体，腋下几何粘在一起，后续做换装几乎没法拆。

**产物是单个 glb**，不用解压。

**快一倍**（2 分半 vs 4 分多）。

## 结论

- **只想"看"** → Seed3D，真实感更好
- **要做"换装"** → Hyper3D，T-Pose 是前提

这也暴露了 Seed3D 的一个疑点：它是豆包系模型，理论上应该有姿态控制参数，但当前文档里的参数没提到类似 `TAPose` 的东西，返回体里只有 `subdivisionlevel` 和 `fileformat`。需要进一步查 3D 生成 API 的完整参数表，看能不能强制它出 T-Pose。如果能，Seed3D 就是更好的选择（细节更好 + 免费额度 66 次 vs 5 次）。

## 产物位置

- `hyper3d-cg-tryon-multiview.png` — Hyper3D 四视角
- `seed3d-cg-tryon-multiview.png` — Seed3D 四视角
- `compare-hyper3d-vs-seed3d.png` — 拼接对比图
- `seed3d/pbr/mesh_textured_pbr.glb` — Seed3D 的 glb（gitignore，本地保留）
- `hyper3d-cg-tryon.glb` — Hyper3D 的 glb（gitignore，已传 Release `tryon-3d-v1`）

---

# 在线查看

**https://adrianandroid.github.io/personal-fitroom/**

浏览器直接打开就能拖拽旋转、缩放，底部有「正面 / 右侧 / 背面 / 左侧 / 自动旋转」五个按钮。

实现方式：

- 独立 `gh-pages` 分支，不走 main 的历史，避免 23MB 大文件污染主仓库
- 用 `@gltf-transform/cli optimize --compress quantize --texture-compress webp` 把模型从 **24.51 MB 压到 6.56 MB**（面数 50 万 → 21.4 万，几何减半但外观几乎无损）
- 页面自带 `three.min.js` / `GLTFLoader.js` / `OrbitControls.js`，全部本地依赖，不走 CDN
- 加 `.nojekyll` 跳过 Jekyll 处理

> 踩坑：GitHub Release 的下载链接（`release-assets.githubusercontent.com`）**不返回 CORS 头**，所以 Pages 页面不能直接 fetch Release 里的 glb。必须同源部署，这也是要压一个轻量版进 gh-pages 的原因。
>
> 踩坑 2：ark-common-storage 上的原始产物链接**有效期只有 7 天**，必须及时下载落盘，否则过期就取不到了。
