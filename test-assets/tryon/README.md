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

## 复现

```bash
export SILICONFLOW_API_KEY=sk-xxxx
python3 tools/tryon_siliconflow.py \
  --person test-assets/tryon/model-front-white.png \
  --garment test-assets/tryon/hoodie-pink-1024.png \
  --out test-assets/tryon/result.png
```
