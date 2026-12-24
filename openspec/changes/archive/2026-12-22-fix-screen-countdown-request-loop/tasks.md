## 任务

- [x] 以 CPU 采样和请求处理栈定位负倒计时触发的重试循环。
- [x] 分离倒计时的绝对时间与墙钟，并限制并发和请求频率。
- [x] 验证定向回归及固定签名的本机更新。
- [x] 复测本机 CPU 并同步规格归档。

## 验证

- `swift test --filter 'ScreenHTMLTests|OffWorkCountdownTests|APIRouterTests/testScreen'` 共 42 项通过。另用 JavaScript 模拟响应后立即重入，验证只允许一个在途请求且一秒后可重试。
- `BuildOutput` 与覆盖安装后的 `/Applications` 均通过固定签名校验。安装后副屏接口返回页面版本 `2026-12-22.1`。
- 安装前 8 个有效 CPU 采样为 29.1%–65.4%。副屏重新加载后 11 个有效采样为 0.2%–5.7%，平均 2.65%。
