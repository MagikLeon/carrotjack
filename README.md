# 巫数乱斗：改 (`carrotjack`)

Android Flutter 4 人肉鸽构筑 21 点卡牌游戏，复刻《明日方舟：终末地》“幸运萝卜”的妙趣游乐。支持**单机离线对战**、**同 Wi-Fi / 热点局域网联机**与**公网 6 位房间码好友开房**（后两者共用同一套纯 Dart 权威 WebSocket 房间服务）。界面采用 YHMX 白底工业图纸风格，全部图标、卡背与音效均已离线打包在 `assets/` 中。

## 前置环境

- **Dart SDK**：`^3.14.3`（对应 Flutter 版本见本机工具链，详见 `pubspec.yaml`）
- **Android 构建**：Android SDK、JDK 17（`android/app/build.gradle.kts` 目标为 Java/Kotlin 17）
- **平台方向**：仅横屏运行（`lib/main.dart` 锁定 `landscapeLeft` / `landscapeRight` 与 `immersiveSticky`）

> 本机 Windows 环境占位示例（按实际安装路径调整；当前暂无 CI）：
> ```powershell
> $env:ANDROID_HOME = "<Android SDK 路径>"
> $env:JAVA_HOME = "<JDK 17 路径>"
> $env:GRADLE_USER_HOME = "<Gradle 缓存目录>"
> $env:PUB_HOSTED_URL = "https://pub.flutter-io.cn"
> $env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn"
> ```

## 本地常用命令（Windows PowerShell 5.1）

```powershell
# 1. 拉取依赖
flutter pub get

# 2. 静态检查与格式检查
flutter analyze
dart format --output=none --set-exit-if-changed lib test

# 3. 运行测试（全量 / 单文件）
flutter test
flutter test test/engine_test.dart

# 4. 启动调试、试跑联机服务端或构建 Debug APK
flutter run
dart run bin/carrotjack_server.dart --port 8080
flutter build apk --debug
```

- Debug APK 输出位置：`build/app/outputs/flutter-apk/app-debug.apk`
- Android 签名现状：本项目目前仅用于本机 Debug 测试、暂未规划正式发布签名，`android/app/build.gradle.kts` 的 `release` 当前使用 `debug` 签名配置。
- 运行布局压力与预览测试后，实测截图会写入 `test_screenshots/`。

## 核心模块概览

| 路径 | 职责 |
| --- | --- |
| `lib/main.dart` | 应用入口、横屏/沉浸模式、`ProviderScope` 与全局 `EnchantmentClockScope` |
| `lib/engine/` | 纯 Dart 规则引擎（零 Flutter 依赖），含命令分发、祝福/卡包目录、商店生成、计分、`TriggerEvent`、手工 JSON 编解码与防泄密 `StateProjector` |
| `lib/multiplayer/` | 联机核心：共享纯 Dart 协议与权威房间服务（`RoomActor`/`RoomManager`/`WsRoomServer`）、跨端 `MpClient` 与 UDP 局域网发现 |
| `bin/carrotjack_server.dart` & `server/` | 零第三方依赖云端独立房间服务入口、Docker 多阶段原生编译构建与 Caddy `wss://` 反代示例 |
| `lib/state/` | Riverpod 状态层：统一 `MatchViewState`、`MatchController`、`MultiplayerController` 与本地身份持久化 |
| `lib/audio/sound_service.dart` | 基于 `audioplayers` 的 4 路低延迟离线 WAV 音效池 |
| `lib/ui/screens/` | 首页、对局页（含商店覆盖层）、图鉴页、规则与设置页 |
| `lib/ui/widgets/` | 牌桌图纸与发牌动画、卡牌与附术动效/兔兔肖像、结算与交互覆盖层、共享动画时钟、弹窗与图标封装 |
| `lib/ui/theme/` | YHMX 白底工业图纸主题、色板与工业风基础组件（`endfield_theme.dart`） |
| `assets/` | 离线资源：55 祝福图标、9 卡包图标、4 附术卡背/图标（`assets/icons/enchantments/`）、1 普通卡背、9 合成 WAV 音效 |

## 延伸阅读

- 给 AI 工具的精简指令与索引：[AGENTS.md](AGENTS.md)
- 架构与事件播放数据流：[docs/architecture.md](docs/architecture.md)
- 已拍板的核心设计决策：[docs/decisions.md](docs/decisions.md)
- 常见踩坑与重构约束：[docs/gotchas.md](docs/gotchas.md)
