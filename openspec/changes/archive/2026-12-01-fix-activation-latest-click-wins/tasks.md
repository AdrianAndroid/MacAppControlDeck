## 1. OpenSpec

- [x] 1.1 建立 `fix-activation-latest-click-wins` 变更与 `app-control` delta

## 2. 实现

- [x] 2.1 `ActivationGate`（token 递增 + isCurrent，线程安全）
- [x] 2.2 流水线与启动等待检查 token，过期返回 `superseded`
- [x] 2.3 快捷栏/菜单栏把 `superseded` 视为成功；接口如实返回状态

## 3. 验证

- [x] 3.1 `ActivationGateTests` 2 项全绿（唯一 token、并发）
- [x] 3.2 接口并发验证：0.15s 间隔触发 DevEco + ChatGPT，两次都完成、最终前台为 ChatGPT
- [x] 3.3 桌宠快捷栏单点仍可激活（`Dock 图标 AXPress -> true`）

## 4. 收尾

- [x] 4.1 同步规格与 README
- [x] 4.2 归档
