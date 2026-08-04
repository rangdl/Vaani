# Vaani 项目长期笔记

## 构建环境（重要约定）
- 项目由 **fvm** 控制 Flutter 版本：`.fvmrc` 锁定 **Flutter 3.32.8**（fvm 4.0.5，SDK 在 `/d/software/fvm/cache/versions/3.32.8`）。
- **所有构建/分析/依赖命令必须用 `fvm flutter`**，不要直接用全局 `flutter`（全局是 3.41.5，会误判依赖约束、产生虚假的 pubspec 冲突）。
- `material_color_utilities`：**Flutter 3.32.8 的 SDK 将其钉在精确版本 0.11.1**，因此 pubspec 中必须用 `^0.11.1`。**切勿升到 ^0.13.0**——那只在全局 3.41.5 下成立，在真实 3.32.8 下会与 SDK 约束冲突导致 `fvm flutter pub get` 失败。

## 已完成的修复（按用户要求）
- **P0（崩溃/数据损失）**：缓存自毁 S1、启动白屏 S2/S3（改 GoRouter redirect）、token 强制解包 S4/S5、.first/firstWhere 崩溃 S6。
- **P1（资源/订阅泄漏）**：M1 播放器 positionStream 订阅取消、M2 摇一摇监听器泄漏与 invalidateSelf 风暴、M3 下载监听泄漏、M4 封面取色无界内存增长。
- **下载顺序（逐本顺序）**：用户要求把并发控制权交回设置页，未硬编码分组并发。provider 改读动态设置 + `ref.listen` 实时生效；设置页三个空 onPressed 接上滑块（1~8）；未改模型默认值、未做重置迁移。

## 待办
- P2（安全/正确性：token 加密存储、HTTP 超时、401 重认证、Hive 原子写入、schema 迁移）、P3（性能）、P4（代码卫生）尚未实施。
- 已知 info 级预存问题：大量 unnecessary_import（globals 已 re-export l10n）、use_build_context_synchronously、depend_on_referenced_packages（rxdart/clock/meta 等 transitively 引入）。
