# 巫数乱斗：改 (`carrotjack`)

> A 4-player roguelike deckbuilding Blackjack (21) card game built with Flutter, recreating the **Witch's Darkjack (巫数乱斗)** minigame from the *"Lucky Carrot's Games of Wonder"* event in *Arknights: Endfield*. Supports offline solo play, LAN multiplayer, and online 6-digit room-code multiplayer.

Android Flutter 4 人肉鸽构筑 21 点卡牌游戏，复刻《明日方舟：终末地》活动「“幸运萝卜”的妙趣游乐」中的小游戏**「巫数乱斗」（Witch's Darkjack）**。界面采用 YHMX 白底工业图纸风格，全部图标、卡背与音效均已离线打包在 `assets/` 中，不依赖外网资源。

## 核心亮点

- **4 人肉鸽构筑 21 点**：内置 55 种祝福、9 类卡包与 4 种附术牌面（多彩 / 黄金 / 回溯 / 王国），包含商店刷新与锁定、防泄密手牌投影以及完整发牌/爆牌/结算动画。
- **单机离线对战**：支持多档性格 AI 自由混编、自定义规则与动画倍速，淘汰后支持继续观战。
- **同 Wi-Fi / 热点局域网联机**：房主设备内嵌纯 Dart 权威 WebSocket 房间服务，通过 UDP 信标自动发现局域网房间（配手输 `IP:端口` 兜底），零外部服务器开黑。
- **公网 6 位房间码好友开房**：复用同一套零第三方依赖纯 Dart 权威房间服务（纯内存、约 20 MB 内存占用、零数据库），支持 6 位防混淆房间码、断线重连、房主自动移交、原房续战，以及不入库的客户端内置默认服配置。

## 本地开发与构建

### 前置环境

- **Dart SDK**：`^3.14.3`（对应 Flutter 工具链见 `pubspec.yaml`）
- **Android 构建**：Android SDK、JDK 17（`android/app/build.gradle.kts` 目标为 Java/Kotlin 17）
- **屏幕方向**：仅横屏运行（`lib/main.dart` 锁定 `landscapeLeft` / `landscapeRight` 与 `immersiveSticky`）

> Windows PowerShell 环境占位示例（按实际安装路径调整）：
> ```powershell
> $env:ANDROID_HOME = "<Android SDK 路径>"
> $env:JAVA_HOME = "<JDK 17 路径>"
> $env:GRADLE_USER_HOME = "<Gradle 缓存目录>"
> $env:PUB_HOSTED_URL = "https://pub.flutter-io.cn"
> $env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn"
> ```

### 常用命令（Windows PowerShell 5.1）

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
- Android 签名现状：本项目目前以本机 Debug 测试与分享为主，`android/app/build.gradle.kts` 的 `release` 当前使用 `debug` 签名配置；如需正式签名发布请自行配置 keystore。
- 运行布局压力与预览测试后，实测截图会写入本地 `test_screenshots/`（已在 `.gitignore` 中忽略）。

## 公网好友开房服务端部署

服务端直接复用主仓库的 `lib/engine/` 与 `lib/multiplayer/server/` 纯 Dart 零第三方依赖代码，提供 `/ws`（WebSocket）与 `/health`（健康检查）端点。

### 1. 本机试跑

```powershell
dart run bin/carrotjack_server.dart --port 8080
# 健康检查：http://127.0.0.1:8080/health
```

### 2. Docker 原生编译部署（推荐）

在仓库根目录执行：

```bash
docker build -f server/Dockerfile -t carrotjack-server .
docker run -d --restart unless-stopped --name carrotjack-server -p 127.0.0.1:8080:8080 carrotjack-server
```

配合 Caddy 反代（见 [server/Caddyfile.example](server/Caddyfile.example)）即可启用 `wss://play.your-domain.com`。

### 3. 给客户端内置默认公网服地址（可选，不入库）

如需打包给好友的 APK 默认留空直连你的自建服务、且不将个人服务器地址提交到仓库：

1. 将 [assets/config/multiplayer.example.json](assets/config/multiplayer.example.json) 复制为同目录下的 `assets/config/multiplayer.local.json`（已在 `.gitignore` 中忽略）。
2. 填入你的 `defaultCloudServerUrl`（如 `wss://play.your-domain.com`），或在构建时通过 `--dart-define=CLOUD_SERVER_URL=wss://...` 注入。
3. 详见 [server/README.md](server/README.md) 与 [docs/multiplayer.md](docs/multiplayer.md)。

## 核心模块概览

| 路径 | 职责 |
| --- | --- |
| `lib/main.dart` | 应用入口、横屏/沉浸模式、`ProviderScope` 与全局 `EnchantmentClockScope` |
| `lib/engine/` | 纯 Dart 规则引擎（零 Flutter 依赖），含命令分发、祝福/卡包目录、商店生成、计分、`TriggerEvent`、手工 JSON 编解码与防泄密 `StateProjector` |
| `lib/multiplayer/` | 联机核心：共享纯 Dart 协议与权威房间服务（`RoomActor`/`RoomManager`/`WsRoomServer`）、跨端 `MpClient` 与 UDP 局域网发现 |
| `bin/carrotjack_server.dart` & `server/` | 零第三方依赖云端独立房间服务入口、Docker 多阶段原生编译构建与 Caddy `wss://` 反代示例 |
| `lib/state/` | Riverpod 状态层：统一 `MatchViewState`、`MatchController`、`MultiplayerController` 与本地身份持久化 |
| `lib/audio/sound_service.dart` | 基于 `audioplayers` 的 4 路低延迟离线 WAV 音效池 |
| `lib/ui/screens/` | 首页、对局页（含商店覆盖层）、联机入口与大厅、图鉴页、规则与设置页 |
| `lib/ui/widgets/` | 牌桌图纸与发牌动画、卡牌与附术动效/兔兔肖像、结算与交互覆盖层、共享动画时钟、弹窗与图标封装 |
| `lib/ui/theme/` | YHMX 白底工业图纸主题、色板与工业风基础组件（`endfield_theme.dart`） |
| `assets/` | 离线资源：55 祝福图标、9 卡包图标、4 附术卡背（`assets/icons/enchantments/`）、1 普通卡背、9 合成 WAV 音效 |

## 延伸阅读

- 云端房间服务端部署与内置服说明：[server/README.md](server/README.md)
- 联机系统架构与协议边界：[docs/multiplayer.md](docs/multiplayer.md)
- 客户端架构与事件播放数据流：[docs/architecture.md](docs/architecture.md)
- UI 视觉规范与工业图纸设计：[docs/ui-style.md](docs/ui-style.md)
- 已拍板的核心设计决策：[docs/decisions.md](docs/decisions.md)
- 常见踩坑与重构约束：[docs/gotchas.md](docs/gotchas.md)
- 给 AI 工具的精简指令与索引：[AGENTS.md](AGENTS.md)

## 开源协议与版权声明 / License & Disclaimer

### 中文声明

- **非商业粉丝二创免责声明**：本项目由 **Magik Leon（神奇小凉 / sqxl）** 开发，为个人学习与交流性质的**非商业粉丝二创作品**，与**鹰角网络（Hypergryph）**无任何官方关联、授权或背书。
- **MIT 协议适用范围**：仓库根目录 [LICENSE](LICENSE) 中的 MIT 开源协议**仅适用于本仓库的原创源代码以及程序化生成的离线音效（`assets/audio/`）**。
- **第三方 / 官方美术素材排除声明**：MIT 开源协议**不涵盖**以下官方/第三方美术素材，相关素材版权均归原版权方所有；如原版权方提出异议，本项目将第一时间予以移除：
  - `assets/icons/blessings/`（55 个祝福图标）
  - `assets/icons/packs/`（9 个卡包图标）
  - `assets/icons/enchantments/`（4 张附术卡背）
  - `assets/cards/normal_back.jpg`（普通卡背）

### English Disclaimer & License Scope

- **Non-Commercial Fan Project**: This project is created by **Magik Leon (神奇小凉 / sqxl)** strictly for personal learning and non-commercial fan-creation purposes. It has **no official affiliation with, endorsement by, or connection to Hypergryph (鹰角网络)**.
- **Scope of the MIT License**: The MIT License in [LICENSE](LICENSE) applies **only to the original source code in this repository and the procedurally generated offline audio files (`assets/audio/`)**.
- **Excluded Art Assets**: The MIT License **does NOT cover** the following official/third-party art assets. All copyrights and intellectual property rights to these assets belong to their respective rights holders, and they will be promptly removed upon request:
  - `assets/icons/blessings/` (55 blessing icons)
  - `assets/icons/packs/` (9 card pack icons)
  - `assets/icons/enchantments/` (4 enchantment card backs)
  - `assets/cards/normal_back.jpg` (standard card back)
