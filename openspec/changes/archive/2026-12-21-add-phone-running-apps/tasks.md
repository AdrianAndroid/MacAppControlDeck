## 任务

- [x] 接通独立来源偏好、运行列表、图标及点击。
- [x] 在设置和手机面板显示来源，增加内置打开入口。
- [x] 验证受影响的接口、面板、按钮及激活行为。
- [x] 同步规格并归档。

## 验证

- `APIRouterTests|PanelLayoutTests|PetDockSourceTests|ConfigStoreTests|AppDockRouterTests|ShortcutActionsTests` 共 62 项通过。
- `EndToEndActivationTests` 的计算器首次启动与已运行再激活两项通过。
- 从内置操作创建「打开手机面板」按钮并执行真实点击接口后，默认浏览器向验证服务器发出了 `GET /panel/`。
- 使用本机钥匙串中的固定身份构建，测试包与当前安装版的 designated requirement 相同。
- 主规格严格验证仍报告已有「胶囊三态主题」需求正文超过 500 字符，已通过 HEAD 基线复现。
