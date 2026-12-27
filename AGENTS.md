# AGENTS.md — 巫数乱斗：改 (`carrotjack`)

Android Flutter 4 人肉鸽构筑 21 点游戏（YHMX 白底工业图纸风格；开发早期曾用名「巫术乱斗 / `wushu_brawl`」，详见 `docs/decisions.md`），支持单机离线对战、同 Wi-Fi/热点局域网联机与公网好友开房。修改前请先核对本文约束与下方 `docs/` 索引。

## 常用命令（Windows PowerShell 5.1，用 `;` 不要用 `&&`）

```powershell
# 静态检查
flutter analyze
# 格式检查（仅检查不改写）
dart format --output=none --set-exit-if-changed lib test
# 测试（全量 / 日常快速回归跳过截图 / 仅生成截图 / 按模块）
flutter test
flutter test -x screenshots
flutter test -t screenshots
flutter test test/engine
flutter test test/ui/layout_screenshots_test.dart --name "Upgraded HomeScreen"
# 本机试跑公网联机房间服务端（纯 Dart）
dart run bin/carrotjack_server.dart --port 8080
# 构建 Debug APK
flutter build apk --debug
```

- 本项目**不使用** `build_runner`、`freezed` 或 `json_serializable`（仓库内无 `*.g.dart` / `*.freezed.dart`）。
- Windows 环境路径、镜像变量示例与 Debug APK 输出路径见 [README.md](README.md)。

## 目录与生成文件边界

- **禁止手改的生成/缓存产物**：`.dart_tool/`、`build/`、`android/.gradle/`、`android/.kotlin/`、`.flutter-plugins-dependencies`、`.metadata`、`android/local.properties`、`android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`、`test_screenshots/`（依赖改动应经 `flutter pub` 更新 `pubspec.lock`，截图产物经运行布局测试重新生成）。
- **纯 Dart 隔离**：`lib/engine/`、`lib/multiplayer/models/`、`lib/multiplayer/protocol/`、`lib/multiplayer/server/` 与 `bin/carrotjack_server.dart` 严禁引入 `package:flutter/*`、`package:material_ui/*`、`audioplayers` 或 `web_socket_channel`（保障云端独立 Dart 容器零第三方依赖编译）。
- **资源打包**：`pubspec.yaml` 中声明的 `assets/`（图标、卡背、音效）全部为离线本地文件，不要改成外网 URL。
- **测试目录与截图隔离**：测试按 `test/engine/`（纯引擎规则与模拟）、`test/state/`（会话驱动与状态层单测）、`test/multiplayer/`（协议、服务端与联机 UI）、`test/ui/`（资源盘检、交互动效与布局截图）、`test/helpers/` 镜像组织；凡落盘 `test_screenshots/*.png` 的用例必须复用 `test/helpers/screenshot_helper.dart` 并标注 `tags: const ['screenshots']`（已在 `dart_test.yaml` 注册），且功能/交互断言应放入常规测试，勿绑死在纯拍图用例里。

## 技术栈与依赖约定

- **UI 组件库导入**：本项目使用 `import 'package:material_ui/material_ui.dart';`，**不要**擅自改成 `package:flutter/material.dart`。
- **状态管理**：`flutter_riverpod`（`^3.5.0`），根部 `ProviderScope`，控制器与设置使用 `Notifier` / `NotifierProvider`（见 `lib/state/match_controller.dart`）。
- **路由方式**：命令式 `Navigator.of(context).push(MaterialPageRoute<void>(...))`，无 `go_router` 或命名路由表。
- **依赖红线**：未经用户确认禁止引入新依赖；**必须保留** `pubspec.yaml` 中 `dependency_overrides` 的 `path_provider_android: '>=2.2.0 <2.3.0'`（原因见 `docs/gotchas.md`）。
- **配置入口**：数值平衡与价格集中在 `lib/engine/config/game_balance_config.dart`；主题色板集中在 `lib/ui/theme/endfield_theme.dart`。

## 验证要求

1. 改代码后先跑 `flutter analyze`（须 `0 issues`）和 `flutter test -x screenshots`（日常快速回归）或 `flutter test`（全量）。
2. 改 UI / 卡牌 / 商店 / 牌桌后，跑 `flutter test -t screenshots` 并查看 `test_screenshots/` 下对应 PNG 实测截图，确认无溢出、无遮挡、比例正常后再打 `flutter build apk --debug`。
3. 涉及新玩法或大型交互改动时，先说明方案并确认后再改业务代码。

## `docs/` 触发式索引

- **涉及 UI、样式、配色、修改页面或新增组件前** → 先读 [docs/ui-style.md](docs/ui-style.md)
- **修改回合流程、商店状态、事件回放、AI 调度、音效或动画时钟** → 先读 [docs/architecture.md](docs/architecture.md)
- **涉及联机协议、房间状态机、云端服务端、局域网发现或内置联机地址配置前** → 先读 [docs/multiplayer.md](docs/multiplayer.md)
- **修改核心规则、商店刷新/锁定逻辑、卡背比例/填充方式、附术牌面/肖像牌视觉或体系命名** → 先读 [docs/decisions.md](docs/decisions.md)
- **新增依赖、写 Widget 测试、改 `Stack`/飞牌布局、改 Android 构建或处理 `暴君` 等触发顺序** → 先读 [docs/gotchas.md](docs/gotchas.md)

## 任务收尾沉淀（文档同步与本地 Backlog）

- **文档同步与知识沉淀（入库：`AGENTS.md` / `docs/`）**：
  - **触发时机**：以**任务收尾（验证通过后）**为主；若对话中用户明确纠偏/拍板关键取舍，或改前读 `docs/` 发现文档与现状代码已明显冲突，可在当轮顺带标注，收尾时一并提案。
  - **准入与路由**：**优先检视并「修正 / 删除」因本次改动而过时的旧条目**，再补充跨对话仍会踩的坑或代码看不出的拍板原因；常规功能迭代、代码自明细节及未验证猜测不提。默认落入 `docs/` 对应专题，仅全局红线、常用命令、目录边界、技术栈约定或 `docs/` 索引变动才更新 `AGENTS.md`。
  - **输出与确认**：在回复末尾列出 1～3 条精炼提案（标明目标文件、`修正/删除/新增` 与简短理由；无则不列，不硬凑），**严禁未经用户明确确认直接写入**（用户当轮已明确要求同步更新者除外）。
- **后续优化（本地不入库：`.plans/backlog.md`）**：
  - 任务收尾时，若本次确实存在**被延后的更优方案**或**高价值潜在优化点**（尚未实施的想法，勿混入 `docs/`），在回复末尾列出 1～3 条简要建议（无则不列，不硬凑）。
  - **仅经用户明确确认后**，才写入 `.plans/backlog.md`（若文件尚不存在则自动创建，每条 3～4 行写清「现状 / 优化方向 / 关联入口」；`.plans/` 在 `.gitignore` 中，仅作本地待办不入库）。
