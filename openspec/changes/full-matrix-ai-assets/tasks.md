# 任务

## 1. 基础设施（已完成）

- [x] 1.1 `scripts/gen-full-matrix-queue.py` 生成 864 套队列，跳过已有 77 套
- [x] 1.2 `scripts/build-manifest.py` 分配 F0001–F0864 固定编号，输出 manifest.json / manifest.csv，支持 `--code` 单查
- [x] 1.3 `scripts/full-matrix-ingest.sh` 落盘 5 张 + 镜像 3 张 + 改队列状态 + 记台账
- [x] 1.4 `scripts/next-batch.py` 输出下一批任务（含锚点 URL / 参考图 URL）
- [x] 1.5 60 张参考图上传并缓存 `assets/tryon2d-refs-urls.json`
- [x] 1.6 `.gitignore` 排除生成图，只入库清单与脚本

## 2. 生成（进行中）

- [x] 2.1 gt-jn-af1 基底 8 套跑通并验收（F0006 F0007 F0008 F0010 F0011 F0012 F0014 F0015）
- [ ] 2.2 其余 53 个基底各建锚点套（已建 11 个：gt 全部 9 个 + gh-jn-af1 / gh-jn-am90，剩 43 个）
- [x] 2.3a `gt` 上装 9 个基底 144 套全部补齐（2026-12-27）
- [ ] 2.3b 剩余 655 套按基底补齐（→ 0）
- [x] 2.4 抽检：每批看 front/back，检查同套 8 方位是否同人、配件是否正确（本轮修掉 3 张上装漂移）

## 3. 交付

- [ ] 3.1 `manifest.json` 达到 complete=864
- [ ] 3.2 生成 864 套总览图，便于一眼验收
- [ ] 3.3 图片打包发布到 GitHub Release（约 1.2GB，本地不留多份）
- [ ] 3.4 App 侧按编号取图的接入（单独变更）

## 4. 文档

- [x] 4.1 `docs/prompts/full-matrix-generation.md` 可复制的会话执行提示词
- [x] 4.2 `docs/dev-log/2026-12-27-full-matrix-ai-generation.md`（含第 2 工作段续跑记录）
- [x] 4.3 提示词文档升级为活指针 + 必踩坑表
