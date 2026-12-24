## ADDED Requirements

### Requirement: 手机页面按需查询
手机页面 SHALL 在初次打开、回前台、网络恢复或用户手动刷新时读取 Mac 状态和按钮。Mac SHALL 继续管理设置并响应读取和控制请求。

#### Scenario: 页面停留
- **WHEN** 用户保持手机控制页面打开且没有触发刷新
- **THEN** 页面不定时请求健康状态或按钮列表
