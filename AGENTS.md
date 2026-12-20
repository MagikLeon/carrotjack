# AGENTS.md — 巫术乱斗 (`wushu_brawl`)

单机 Android Flutter 4 人肉鸽构筑 21 点游戏（YHMX 白底工业图纸风格）。修改前请先核对本文约束与下方 `docs/` 索引。

## 常用命令（Windows PowerShell 5.1，用 `;` 不要用 `&&`）

```powershell
# 静态检查
flutter analyze
# 格式检查（仅检查不改写）
dart format --output=none --set-exit-if-changed lib test
# 测试（全量 / 单文件）
flutter test
flutter test test/engine_test.dart
flutter test test/layout_stress_test.dart --name "Upgraded HomeScreen"
# 构建 Debug APK
flutter build apk --debug
```

- 本项目**不使用** `build_runner`、`freezed` 或 `json_serializable`（仓库内无 `*.g.dart` / `*.freezed.dart`）。
- Windows 环境路径、镜像变量示例与 Debug APK 输出路径见 [README.md](README.md)。

## 目录与生成文件边界

- **禁止手改的生成/缓存产物**：`.dart_tool/`、`build/`、`android/.gradle/`、`android/.kotlin/`、`.flutter-plugins-dependencies`、`.metadata`、`android/local.properties`、`android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`、`test_screenshots/`（依赖改动应经 `flutter pub` 更新 `pubspec.lock`，截图产物经运行布局测试重新生成）。
- **纯 Dart 隔离**：`lib/engine/` 严禁引入 `package:flutter/*`、`package:material_ui/*` 或 `audioplayers`。
- **资源打包**：`pubspec.yaml` 中声明的 `assets/`（图标、卡背、音效）全部为离线本地文件，不要改成外网 URL。

## 技术栈与依赖约定

- **UI 组件库导入**：本项目使用 `import 'package:material_ui/material_ui.dart';`，**不要**擅自改成 `package:flutter/material.dart`。
- **状态管理**：`flutter_riverpod`（`^3.5.0`），根部 `ProviderScope`，控制器与设置使用 `Notifier` / `NotifierProvider`（见 `lib/state/match_controller.dart`）。
- **路由方式**：命令式 `Navigator.of(context).push(MaterialPageRoute<void>(...))`，无 `go_router` 或命名路由表。
- **依赖红线**：未经用户确认禁止引入新依赖；**必须保留** `pubspec.yaml` 中 `dependency_overrides` 的 `path_provider_android: '>=2.2.0 <2.3.0'`（原因见 `docs/gotchas.md`）。
- **配置入口**：数值平衡与价格集中在 `lib/engine/config/game_balance_config.dart`；主题色板集中在 `lib/ui/theme/endfield_theme.dart`。

## 验证要求

1. 改代码后先跑 `flutter analyze`（须 `0 issues`）和 `flutter test`（纯 Dart 规则 + 布局/交互测试）。
2. 改 UI / 卡牌 / 商店 / 牌桌后，查看 `test_screenshots/` 下对应 PNG 实测截图，确认无溢出、无遮挡、比例正常后再打 `flutter build apk --debug`。
3. 涉及新玩法或大型交互改动时，先说明方案并确认后再改业务代码。

## `docs/` 触发式索引

- **涉及 UI、样式、配色、修改页面或新增组件前** → 先读 [docs/ui-style.md](docs/ui-style.md)
- **修改回合流程、商店状态、事件回放、AI 调度、音效或动画时钟** → 先读 [docs/architecture.md](docs/architecture.md)
- **修改核心规则、商店刷新/锁定逻辑、卡背比例/填充方式、附术牌面/肖像牌视觉或体系命名** → 先读 [docs/decisions.md](docs/decisions.md)
- **新增依赖、写 Widget 测试、改 `Stack`/飞牌布局、改 Android 构建或处理 `暴君` 等触发顺序** → 先读 [docs/gotchas.md](docs/gotchas.md)

## 后续优化沉淀（本地 Backlog）

- 任务收尾时，若本次确实存在**被延后的更优方案**或**高价值潜在优化点**，可在回复末尾列出 1～3 条简要建议（无则不列，不硬凑）。
- **仅经用户明确确认后**，才写入 `.plans/backlog.md`（若文件尚不存在则自动创建，每条 3～4 行写清「现状 / 优化方向 / 关联入口」；`.plans/` 在 `.gitignore` 中，仅作本地待办不入库）。
