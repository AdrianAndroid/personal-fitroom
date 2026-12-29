# 变更归档索引

批次 `2026-12-29`：把当时 `openspec/changes/` 下的 22 个变更全部归档。
规格增量已机械合并进 `openspec/specs/`（每条带来源注释，不做语义裁决）；
有未勾选任务的变更在 `ARCHIVE.md` 里原样列出，没有伪造完成。

| 变更 | 首提 | 任务 | 归档位置 | 规格 |
|---|---|---|---|---|
| `bootstrap-ios-mvp` | 2026-12-23 | 0/70 | `2026-12-29-bootstrap-ios-mvp/` | `avatar-3d-studio`、`avatar-profile`、`identity-access`、`virtual-tryon-2d`、`wardrobe-2d` |
| `local-3d-mvp` | 2026-12-23 | 11/11 | `2026-12-29-local-3d-mvp/` | `local-3d-studio` |
| `asset-bootstrap` | 2026-12-24 | 16/16 | `2026-12-29-asset-bootstrap/` | `asset-distribution` |
| `asset-offline-cache` | 2026-12-24 | 27/27 | `2026-12-29-asset-offline-cache/` | `asset-distribution` |
| `outfit-looks-2d` | 2026-12-26 | 10/10 | `2026-12-29-outfit-looks-2d/` | `local-3d-studio` |
| `real-garment-textures` | 2026-12-26 | 16/16 | `2026-12-29-real-garment-textures/` | `local-3d-studio` |
| `tryon-2d-matrix` | 2026-12-26 | 12/12 | `2026-12-29-tryon-2d-matrix/` | `local-3d-studio` |
| `tryon-single-screen-ui` | 2026-12-26 | 14/14 | `2026-12-29-tryon-single-screen-ui/` | `local-3d-studio` |
| `wardrobe-categories` | 2026-12-26 | 11/11 | `2026-12-29-wardrobe-categories/` | `local-3d-studio` |
| `app-no-bundled-assets` | 2026-12-27 | 21/21 | `2026-12-29-app-no-bundled-assets/` | `app-no-bundled-assets` |
| `archive-3d-studio` | 2026-12-27 | 12/12 | (原地，旧约定归档) | - |
| `full-matrix-ai-assets` | 2026-12-27 | 12/18 | `2026-12-29-full-matrix-ai-assets/` | `full-matrix-ai-assets` |
| `intake-guide-thumbnails` | 2026-12-27 | 15/15 | `2026-12-29-intake-guide-thumbnails/` | `intake-guide-thumbnails` |
| `tryon-2d-view-angles` | 2026-12-27 | 14/14 | `2026-12-29-tryon-2d-view-angles/` | `local-3d-studio` |
| `tryon-mock-api` | 2026-12-27 | 41/41 | `2026-12-29-tryon-mock-api/` | `tryon-mock-api` |
| `tryon2d-app-integration` | 2026-12-27 | 13/13 | `2026-12-29-tryon2d-app-integration/` | `tryon-2d-app` |
| `tryon2d-full-matrix` | 2026-12-27 | 12/15 | `2026-12-29-tryon2d-full-matrix/` | `tryon-2d-matrix` |
| `wardrobe-intake-first` | 2026-12-27 | 27/37 | `2026-12-29-wardrobe-intake-first/` | `wardrobe-intake-first` |
| `mock-console-control-socket` | 2026-12-28 | 20/20 | `2026-12-29-mock-console-control-socket/` | — |
| `mock-console-desktop` | 2026-12-28 | 26/26 | `2026-12-29-mock-console-desktop/` | — |
| `mock-identify-garment-by-image` | 2026-12-28 | 8/8 | `2026-12-29-mock-identify-garment-by-image/` | — |
| `tryon-canvas-prefer-result` | 2026-12-28 | 7/7 | `2026-12-29-tryon-canvas-prefer-result/` | — |
| `design-ledger` | 2026-12-29 | 6/8 | `2026-12-29-design-ledger/` | — |

旧约定的 `archive-3d-studio/` 保持原位不动，只参与规格合并（3D 相关需求已被它移除）。
