# Tasks

- [x] `signing.sh` 新增 `deck_ensure_frameworks_rpath`（幂等）
- [x] `package-release.sh` 在 lipo 合并后补 rpath；单架构分支同样补
- [x] 删除有问题的 v0.4.3 Release 与 tag，按修复脚本重建重发
- [x] 验证 universal 主程序含 `@executable_path/../Frameworks`、覆盖安装后正常启动
- [x] 核实 v0.4.2 发布包同样受影响并写入说明
- [x] 归档并同步 `openspec/specs/stable-code-signing/spec.md`
