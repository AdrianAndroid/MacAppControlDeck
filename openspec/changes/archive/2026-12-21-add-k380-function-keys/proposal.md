## Why

K380 重启后会恢复媒体键模式，需要在控制台中提供一次性恢复入口。

## What Changes

新增可开关的 K380 模块和内置快捷操作，调用随应用分发的 OpenLogi 命令行工具。

## Capabilities

- `k380-function-keys`：将已连接的 K380 顶排切换为标准 F1～F12。

## Impact

菜单栏、手机面板和 SwiftPM 资源包含新模块。支持 Apple Silicon 和 Intel。

## 非目标

不引入上游源码、登录项或自动重连监听。
