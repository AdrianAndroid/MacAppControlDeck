# desktop-pet（delta）

## ADDED Requirements

### Requirement: 快捷栏渲染与轮询开销

快捷栏 SHALL 避免重复昂贵操作：进程列表每轮询只枚举一次；排序结果按 revision 缓存，鼠标悬停等重绘不得重新排序；图标按路径缓存，不得每次重绘查 LaunchServices；桌宠位置未变化时不得触发窗口重排。

#### Scenario: 悬停重绘

- **WHEN** 鼠标在图标间移动触发多次重绘
- **THEN** 不重新计算排序、不重复读取应用图标
- **AND** 画面仍即时响应 hover 高亮与气泡

#### Scenario: 3 秒轮询

- **WHEN** 快捷栏可见并进入定时轮询
- **THEN** 每轮只枚举一次运行中进程，同时更新运行列表与「最近点击」状态
- **AND** 应用启动/退出仍由系统通知即时刷新

#### Scenario: 桌宠移动

- **WHEN** 拖动桌宠或窗口尺寸不变地移动
- **THEN** 快捷栏只做位置更新（`setFrameOrigin`），不重建视图、不重复 `orderFront`

#### Scenario: 尺寸变化

- **WHEN** 切换桌宠尺寸或换行模式改变条高
- **THEN** 按新尺寸重排窗口并重建一次视图
