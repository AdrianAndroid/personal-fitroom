## 为什么不用 sha256
App 上传前 `jpegData(compressionQuality: 0.9)` 重编码，字节必变。dHash 只看相邻像素亮度的相对关系，
重编码、缩放、轻微压缩都不敏感；实测同一张图重编码后距离 0–3。

## 指纹
- 灰度 → 缩到 17×16 → 逐行比较相邻像素，16×16=256 bit，存 64 位十六进制。
- 解码路径两条，结果必须自洽：
  - Pillow 可用时直接解码；
  - 系统 `/usr/bin/python3` 没有 Pillow（服务实际就跑它），用 macOS 自带 `sips` 转 17×16 BMP 再用标准库解；
  - 索引文件里记 `decoder`，换了路径会自动重建。
- 索引按**目录下所有视图**建（鞋没有 `front.jpg`，只有 `three-quarter.jpg` 等），每件单品多个指纹。

## 判定
- 按 `category` 分池比对，取该件所有视图的最小距离；
- `best <= 12` 且 `(次优 - best) >= 20` 才认定；参数走 `rules.json` 的
  `recognition_min_distance` / `recognition_min_margin`，可在线调。
- 实测：精确命中 0–3，次优普遍 39–109。

## 采用条件
- 上衣、下装、鞋三槽都认出来才用；否则退回 `fallback_on_missing_code`，任务标 `code_source=default`。
- 包/眼镜认得出就用，认不出按「不背 / 不戴」补全。

## App 侧
不需要改。只修了 `TryOn2DService` 的缓存签名：上装维度把 `.outerwear` 也算进去，
否则选外套时落盘目录与画布解析用的签名不一致，出完图离开页面再回来读不到缓存。
