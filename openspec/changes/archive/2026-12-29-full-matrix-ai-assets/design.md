# 设计

## 编号

```
F0001                                      F0864
└ gt-jn-af1-nb-ng          ...            └ ot-tt-dk-swing-zip-clubmaster
```

分配顺序固定：`for top in [gt,gh,dh,ve,bj,ot]: for bottom in [jn,tt,os]: for shoes in [af1,am90,dk]: for bag in [None,tabby26,brooklyn28,swing-zip]: for eye in [None,wayfarer,aviator,clubmaster]`。

- 编号是**主键**，客户端只按编号请求，不拼路径。
- 编号一旦分配永不复用；新增单品只能追加在 F0865 之后。
- 目录名 `<编号>__<组合短名>`，例：`F0007__gt-jn-af1-tabby26-aviator`，肉眼可读、`ls` 可按编号排序。

## 三套文件的分工

| 文件 | 用途 | 谁读 |
| --- | --- | --- |
| `assets/tryon2d-full-matrix-queue.json` | 生产队列：状态机 + 参考图路径 | 生成会话 |
| `assets/tryon2d-full-matrix/manifest.json` | 客户端清单：编号 → 8 张文件路径 + 中文名 | App / 测试脚本 |
| `assets/tryon2d-full-matrix/manifest.csv` | 同一份内容的表格版 | 人看 |

## 生产状态机

```
pending ──生成5张+镜像3张──> done
   │                          
   └──重跑2次仍不合格──> failed（留图，等人工判断）
existing：老 CG 素材直接可用，不重复生成
```

`done` 判定唯一标准：目标目录 8 个方位文件全部存在且非空。`full-matrix-ingest.sh` 落盘后自动改状态，避免人工记账出错。

## 参考图配比（决定一致性的关键）

一套图需要三张参考：

1. **人物锚点**（参考图 1）：该基底已验收的正面图。同基底所有组合共用，保证「同一个人」。
2. **配件挂基座图**（参考图 2/3）：`accessories/bag-<id>/front.jpg`、`accessories/eyewear-<id>/front.jpg`。用挂基座图而不是白底商品图 —— 商品图颜色与实挂不一致（Tabby26 白底是棕色、实挂是黑色）。
3. 该基底首套没有锚点时，用净搭配 CG 正面图 `<top>-<bottom>-<shoes>/front.jpg` 当参考图 1，跑完把它的 front URL 写进 `assets/tryon2d-anchors.json`。

## 5 生成 + 3 镜像

生成 `front / fl45 / left / back / bl45`，另三面用 `sips -f horizontal` 水平镜像 `fl45 / left / bl45` 得到 `fr45 / right / br45`。

- 省 37.5% 额度（8 → 5 次）。
- 代价：镜像会左右翻转人脸不对称细节与文字；本产品素材无文字，人脸不对称在测试数据里可接受。

## 批次节奏

- 一次 `image_edit` 提交 **10 个请求 = 2 套**（实测可用，再多返回体积过大、失败代价高）。
- 每批结束必做：`full-matrix-ingest.sh` 两套 → 抽看两张 front。
- 每 10 套：`python3 scripts/build-manifest.py` 刷新清单。
- 被限流就停，隔 3–5 分钟再继续；不要在限流状态下反复重试。

## 为什么不用图层叠加

实测两次，都不达标：

- 软边掩模：把基座上的灰袖口/皮肤以半透明混进 alpha，叠到绿卫衣上出现一圈灰白残影。
- 严格掩模：残影消失，但配件挂基座与目标衣服的**姿态不严格一致**（包贴着 T 恤渲染，卫衣更厚），包位置偏外 2–3cm，且真值图的包更贴身。

结论：叠加可以做「能看出来是什么」，做不到「能当成品图」。用户要的是模拟 AI 出图，所以走真生成。
