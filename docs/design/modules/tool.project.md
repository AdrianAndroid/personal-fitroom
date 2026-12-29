# 工程生成（`tool.project`）

- 面：`toolchain` ｜ 层：`infra` ｜ 状态：已完成
- 更新：2026-12-29

## 入口
- `scripts/generate-project.sh`
- `apps/ios/project.yml`

## 改这里时一起看
- `tool.autotest`

## 负责
- 由 project.yml 生成 Xcode 工程（XcodeGen）
- 新文件自动进 target

## 不负责
- 签名与真机安装

## 不变量
- 工程文件由脚本生成，不手改 pbxproj

## 怎么验证
- `bash scripts/generate-project.sh`

## 关联变更
- `bootstrap-ios-mvp`
