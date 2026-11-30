## 1. OpenSpec

- [x] 1.1 建立 `expand-screen-themes` 变更与 `remote-web-panel` 能力 delta

## 2. 页面（index.html）

- [x] 2.1 新增 6 套浅色主题令牌块（metro / office-am / office-pm / rain / snow / mist），旧 light 保留为兜底
- [x] 2.2 重写 `applyTheme`：QA 参数 > 手动 > 天气（迟滞）> 场景 + 时段
- [x] 2.3 `applyDisplay` 读取 `data.theme`，`renderWeather` 写入天气族并驱动重解析
- [x] 2.4 页面版本升级（2026-11-30.10）

## 3. Mac 设置

- [x] 3.1 `ScreenDisplayConfig` / `ScreenDisplaySettings` 增加 `theme`（默认 auto）
- [x] 3.2 设置 → 副屏 → 外观 增加「页面主题」选择器

## 4. 测试与验收

- [x] 4.1 ScreenHTMLTests：每套主题令牌齐全、wx-asset-filter 正确、ink/bg 对比度 ≥ 4.5、主题 id 与设置侧合法值同步
- [x] 4.2 ScreenDisplaySettingsTests：theme 默认 / 持久化 / 非法值归一
- [x] 4.3 `?capTheme=` 逐主题截图走查：9 套主题截图存 `Docs/verification/screen-themes/`（时钟 / 月历 / 天气卡 + 主图标）

## 5. 收尾

- [x] 5.1 同步 `openspec/specs/remote-web-panel/spec.md` 与 README
- [x] 5.2 归档到 `openspec/changes/archive/2026-11-30-expand-screen-themes/`
- [x] 5.3 构建、安装、重启，线上页面 2026-11-30.10，`/api/screen/display` 返回 theme=auto，线上页面确认新版本与主题生效
