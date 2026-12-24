# 虚拟试衣验证样张（2026-12-24）

用硅基流动 `Qwen/Qwen-Image-Edit-2509` 做的第一轮实测产物，用于判断"通用图像编辑模型能不能替代专用试衣模型"。

## 文件说明

| 文件 | 说明 |
|---|---|
| `model-front-white.png` | **输入 A**：人物正面全身，白底，1024×1536 |
| `model-front.png` | 输入的历史版本，左右黑边 —— `sips -p` 补边默认填黑导致的失误产物，保留用于对照 |
| `hoodie-pink-1024.png` | **输入 B**：粉色连帽拉链卫衣平铺图，1024×1024 |
| `result-01.png` | 第 1 次：服装版型最准，但构图被推近成半身，头被裁到嘴部以下 |
| `result-02.png` | 第 2 次：保住全身构图，但卫衣缩水成修身短款、帽子塌在肩上 |
| `result-03.png` | 第 3 次：全身 + 白底 + 帽子立起 + 拉链口袋齐全，但衣长少了约 15cm |
| `compare.png` | 四图横向对比（原图 / 01 / 02 / 03） |
| `meitu-result-01.jpg` | **美图 MeituHub 图片换装**首测结果，2048×2048，构图与版型同时保住 |
| `meitu-compare-01.png` | 美图对比图（人物原图 / 服装参考 / 换装结果），3749×1400 |

## 三次结果对照

| | 构图 | 卫衣版型 | 帽子 | 脸/姿势 | 判定 |
|---|---|---|---|---|---|
| 01 | ❌ 推近成半身 | ✅ 宽松长款、盖胯 | ✅ 立体 | ✅ | 服装最准，构图失败 |
| 02 | ✅ 全身 | ❌ 缩成修身短款 | ❌ 塌了 | ✅ 轻微变圆 | 构图对，衣服走样 |
| 03 | ✅ 全身 + 白底 | ⚠️ 帽子立、拉链口袋在，但衣长少约 15cm | ✅ | ✅ | 最均衡，未达标 |

三次都出现同一规律：**"保住构图"和"保住版型"只能二选一。**

## 实测参数

- 端点：`POST https://api.siliconflow.cn/v1/images/generations`
- 模型：`Qwen/Qwen-Image-Edit-2509`
- 多图：`image` = 人物，`image2` = 服装（base64 data URL 直传，无需图床）
- `image_size` 不支持，输出尺寸跟随输入
- 单张耗时 53–57 秒
- 单价 $0.04/张（约 ¥0.29），三轮共约 ¥0.87
- 输出强制带"AI 生成"水印，参数关不掉

## 根因

`Qwen-Image-Edit` 是通用图像编辑模型，把服装图当"风格参考"而非"必须逐寸复制的目标"。它没有服装编码器，不会锁住衣长、肩宽、袖长等几何量。一要求"构图别动"，它就把衣服当贴图处理，版型随之松动。

专用试衣模型（IDM-VTON / FASHN）的做法是：人物侧做 agnostic mask（抹掉原衣服），服装侧做 DensePose 对齐，再由 UNet 合成，版型由骨架和蒙版强约束，所以不跑。

## 追加：整套穿搭（上衣 + 裤子 + 鞋）

| 文件 | 说明 |
|---|---|
| `outfit-set-1536.png` | **输入 B'**：三件单品并排平铺 —— 粉色卫衣 + 米白阔腿裤 + 白球鞋 |
| `result-outfit.png` | 输出：三件一次换上 |

结果明显好于单品替换：

- ✅ 卫衣版型全对（oversize 落肩、帽子立体带抽绳、中央拉链、罗纹上下口、衣长盖胯）
- ⚠️ 裤子是九分，参考图是全长的（纵向尺寸又被压缩）
- ✅ 球鞋没问题
- ⚠️ 模型自作主张加了金属耳环（原图没有），换装时会"顺手补全造型"

**方法论收获**：把多件单品并排拼进一张图再传，比分别传多张效果好。模型会把它当"一套方案"整体理解，不会混淆哪件穿哪；同时也绕过了 `image` / `image2` / `image3` 只有 3 个槽位的限制。

## 改用专用试衣模型：美图 MeituHub（同日追加）

确定 `Qwen-Image-Edit` 走不通之后，改测美图的「图片换装」—— 这个是有服装编码的专用模型，不是通用编辑器。

### 结果

`meitu-compare-01.png` 从左到右：人物原图 / 服装参考 / 换装结果。

| 项 | 硅基流动 best-of-4 | 美图首测 |
|---|---|---|
| 构图 | 反复被推近或缩水 | 原样保留 |
| 衣长 | 少约 15cm | 正确（盖胯） |
| 帽子 | 塌 | 立住 |
| 拉链 + 口袋 | 时有时无 | 齐全 |
| 罗纹下摆/袖口 | 无 | 有 |
| 布料质感 | 平 | 有 |
| 手部 | — | 自然未变形 |
| 额外添加物 | 自作主张加金属耳环 | 无 |
| 水印 | 强制「AI生成」关不掉 | **无** |
| 输出尺寸 | 不固定 | 2048×2048 |

首测即达标，不需要多轮抽卡。

### 调用方式

MeituHub 有官方 CLI，不用自己实现 AK/SK 签名：

```bash
npx -y meitu-cli@latest config set-ak --value <ACCESS_KEY>
npx -y meitu-cli@latest config set-sk --value <SECRET_KEY>
npx -y meitu-cli@latest tools update

npx -y meitu-cli@latest image-outfit-swap \
  --image_url ./model-front-white.png \
  --clothes_image_url ./hoodie-pink-1024.png \
  --prompt "把人物身上的衣服换成参考图中的粉色连帽拉链卫衣，保留人物面部和身形" \
  --download-dir . --json
```

参数：`--image_url` 人物（必填）、`--clothes_image_url` 服装参考（可选）、`--prompt` 目标服装描述（必填）。**本地路径直接传，不需要图床**。

### 计费（实测纠正）

| 项 | 实际值 |
|---|---|
| 单价 | 10 Credits / 次 |
| 新用户赠送 | **50 Credits，仅够 5 次** |
| 充值价 | ¥69.99 / 500 Credits |
| 折算单价 | **≈ ¥1.4 / 张** |
| 对比硅基流动 | ¥0.29 / 张，贵约 5 倍 |

注意：社区流传的「美图 1000 次免费」指的是 `ai.meitu.com` 老平台按次计费接口的试用额度，与 MeituHub 这套 Credits 体系不是一回事。MeituHub 实际只送 50 Credits。

单次耗时约 20 秒，输出 2048×2048 无水印 JPG。

### 两套体系别搞混

| | 老平台 `ai.meitu.com` | MeituHub（本次用的） |
|---|---|---|
| 鉴权 | URL 带 `api_key` / `api_secret` | AK/SK + SDK-HMAC-SHA256 |
| 换装能力 | 「AI换装」= **模板式**，只能套平台预置衣服（`task` 里带模板 ID） | 「图片换装」= **可传自己的参考服装图** |
| 计费 | 按次 | Credits |

要传自己的衣服，必须用 MeituHub 的「图片换装」（doc id 14）；老平台的「AI换装」（doc id 129）做不到。

## 复现

```bash
export SILICONFLOW_API_KEY=sk-xxxx
python3 tools/tryon_siliconflow.py \
  --person test-assets/tryon/model-front-white.png \
  --garment test-assets/tryon/hoodie-pink-1024.png \
  --out test-assets/tryon/result.png
```
