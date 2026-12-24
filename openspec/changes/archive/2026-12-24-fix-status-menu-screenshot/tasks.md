## 任务
- [x] 接通主菜单跟踪时的截图热键与冻结画面采集。
- [x] 完成定向回归、同签名安装和现有截图入口的实机验证。
- [x] 同步规格并归档。

## 验证

- `swift test --filter 'GlobalHotKeyTests|CaptureStatusBarEntryTests|CaptureRendererTests'` 共 15 项通过，包括实际 Carbon 注册、菜单按键匹配和恢复注册。
- 构建产物及覆盖安装后的应用通过固定签名校验。实机确认 F1 显示已启用，点击区域截图正常进入选区。本次自动化没有触发状态栏主菜单内的实体 F1，因此未直接验证输出里保留了该菜单。
