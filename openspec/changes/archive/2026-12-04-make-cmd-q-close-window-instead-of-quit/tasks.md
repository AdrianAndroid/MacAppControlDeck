# 任务：⌘Q 改为关闭窗口

## 1. OpenSpec

- [x] 1.1 建立 `make-cmd-q-close-window-instead-of-quit` 变更与 host-app-shell delta

## 2. 实现

- [x] 2.1 主菜单新增「关闭窗口」⌘Q，关闭当前活动窗口，进程继续常驻
- [x] 2.2 主菜单「退出」去掉 ⌘Q 绑定
- [x] 2.3 状态栏菜单「退出」同步去掉 ⌘Q 绑定

## 3. 验证

- [x] 3.1 `swift build` 通过
- [x] 3.2 `./Build/build.sh` + `./Build/verify-signing.sh` 稳定签名通过，覆盖安装
- [ ] 3.3 人工验收：设置窗口聚焦时按 ⌘Q 只关窗、服务仍可访问；点菜单「退出」才真正退出

## 4. 收尾

- [x] 4.1 同步 `openspec/specs/host-app-shell/spec.md` 与 README
- [x] 4.2 归档到 `openspec/changes/archive/2026-12-04-make-cmd-q-close-window-instead-of-quit/`
