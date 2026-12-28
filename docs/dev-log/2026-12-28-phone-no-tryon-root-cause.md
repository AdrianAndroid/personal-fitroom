# 2026-12-28 手机端「选单品没反应、还是人像原片」的根因与修复

## 现象
iPhone 上的 FitRoom 在 2D 试穿里点单品，画布始终是「我的人像 · 还没换装」，服务端一条请求都没收到。

## 排查（都是实测，不是猜）
1. 用 `xcrun devicectl device copy from --domain-type appDataContainer` 把 App 的
   `Library/Application Support/FitRoom/fitroom-local-state.json` 拉下来：
   `settings.serviceBaseURLRaw` 是**空串**。`Caches/tryon-v2` 也是空的。
2. 空地址时 `autoGenerateIfNeeded` 第一道 guard 就返回（`baseURL(from:) == nil`），
   而界面上没有任何提示 —— 表现就是「点单品，什么都不发生」。
3. 手动把地址写进状态文件也不行：App 进程还在后台、内存里是空地址，
   任何一次持久化都会把文件覆盖回空串（踩过：写进去 → 重启 → 又空了）。
4. 改用**用户路径**：真机 UI 测试打开设置、在「服务地址」输入框里填入
   `http://192.168.18.192:8787` → 立刻发出请求（服务端 23:55:54 收到 job，识别 top=dh d=1、
   bottom=jn d=1、shoes=dk d=0、eyewear=clubmaster d=6），手机上 `Caches/tryon-v2/s54882348a4a6517b/`
   落下 8 张方位图。重装 App 后地址仍在。

## 结论
根因是**服务地址为空**（不是识别、不是缓存、不是网络）。地址配好后整条链路就通了。

## 本次改动
- `TryOn2DView`：地址为空时画布空态直接说「还没填试穿服务地址」+「去设置里填」按钮，
  不再假装无事发生；单品瓦片加 `accessibilityValue = 槽位`，自动化能按槽位选。
- 新增真机 UI 测试 `TryOnAutoFlowTests`：走设置填地址 → 逐槽选第一件 → 断言画布从
  「我的人像 · 还没换装」换成成品图，且不停在失败态。真机跑通（40s）。

## 池子现状（决定「换上衣能不能换图」）
- 864 套里已生成 209 套；但 **54 个「上衣×下装×鞋」基底全部有 nb-ng（不背包不戴镜）**，
  所以六件上衣之间互切、下装/鞋互切，都能拿到不同的成品。
- 带包/眼镜的组合只有部分就绪：没就绪时按 `same_base` 回落到同基底的 nb-ng（只有配饰被丢掉），
  Web 面板的「原因」列会写明 `same_base`。
