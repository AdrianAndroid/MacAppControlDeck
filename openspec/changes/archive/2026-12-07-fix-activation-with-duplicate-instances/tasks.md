# 任务：多实例 / 无窗口应用的激活修复

## 1. OpenSpec

- [x] 1.1 建立 `fix-activation-with-duplicate-instances` 变更与 app-control delta

## 2. 实现

- [x] 2.1 `runningApp` 按「前台 > 有窗口 > regular > 第一个」挑实例，新增 `runningApps`
- [x] 2.2 成功判定要求 regular 应用存在未最小化窗口（仅授权辅助功能时）
- [x] 2.3 无窗口时走 LSOpen reopen，让应用自己重开窗口
- [x] 2.4 最终反馈区分「没有窗口」与「窗口没跟过来」
- [x] 2.5 诊断日志窗口数统计全部实例

## 3. 验证

- [x] 3.1 真机排查确认 Chrome 3 实例、其中 2 个 0 窗口，`runningApp` 命中错误实例
- [x] 3.2 `swift build` 通过，`swift test --filter ActivationGateTests`：2 项全绿
- [x] 3.3 `./Build/build.sh` + `./Build/verify-signing.sh` 稳定签名通过，覆盖安装
- [ ] 3.4 人工验收：在别的应用前台时点 Chrome 能出窗口/切到 Chrome 窗口

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/app-control/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-12-07-fix-activation-with-duplicate-instances/`
