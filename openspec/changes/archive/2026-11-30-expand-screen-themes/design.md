# 副屏主题体系设计

## 分层

```
resolveTheme()
  ├─ QA 参数 ?capTheme=            （仅截图走查）
  ├─ 手动选择（ScreenDisplayConfig.theme != auto）
  ├─ 天气联动（白天族 + 迟滞）
  └─ 场景 + 时段（默认链路）
```

- 引擎 `state.theme` 仍返回 light / dusk / dark，只用于画房间色调；页面不再直接使用它换肤。
- 页面 `data-theme` 取 9 个主题 id 之一；CSS 每个主题一套完整令牌。

## 主题令牌（浅色家族 7 套）

| id | 场景/条件 | bg | bg-2 | ink | 观感 |
|---|---|---|---|---|---|
| morning | 公寓晨光 | #ece8e1 | #e4dfd6 | #1c1b19 | 暖米（现 light） |
| metro | 早高峰地铁 | #dee5e9 | #d2dbe0 | #1b2429 | 冷青 |
| office-am | 办公 10:00–14:00 | #e9ebe8 | #dfe2dd | #202420 | 冷白微绿 |
| office-pm | 办公 14:00–21:00 | #e7e3db | #ddd8ce | #241f18 | 暖灰 |
| rain | 雨天（白天族时） | #d4dade | #c8cfd4 | #1a2024 | 青灰 |
| snow | 雪天 | #eef1f4 | #e3e9ee | #1c2530 | 冷白 |
| mist | 雾/霾 | #e5e5e3 | #dadbd8 | #232322 | 灰白 |

深色家族沿用 dusk / dark。每套浅色主题 `--wx-asset-filter: none`，深色家族 `invert(1)`。旧 `light` 块保留为兜底别名（morning 同值）。

## 天气联动与迟滞

- 天气族由 `renderWeather` 拿到的 `now.icon` 经 `weatherKind()` 归为 rain / snow / fog（thunder 并入 rain）。
- 迟滞：候选族需连续两次天气渲染一致才切换；首次（当前无天气主题）立即生效。
- 只覆盖白天族主题（morning / metro / office-am / office-pm）；dusk / dark 不被天气改写。
- 天气关闭（`data-weather="off"`）清空天气主题；加载失败保持上次，不闪变。

## 手动选择（E）

- `ScreenDisplayConfig` 增加 `theme: String`，默认 `auto`；合法值 `auto` + 9 主题 id。
- `ScreenDisplaySettings` 持久化（UserDefaults key `screen.display.theme`），保存即触发 `ScreenEventHub` → 副屏整页重载（复用既有机制）。
- 设置 UI 在「设置 → 副屏 → 外观」加「页面主题」Picker，选项带中文名。

## 验证

- 单测：令牌齐全 / 对比度（WCAG ≥ 4.5）/ 主题 id 与设置侧合法值同步 / 优先级代码标记。
- 运行：`?capTheme=` QA 参数逐主题截图核对三张卡与天气图标（截图走查）。
