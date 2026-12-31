<div align="center">

<img src="docs/images/app_icon.png" width="112" height="112" alt="巫数乱斗：改 图标" />

# 巫数乱斗：改（`carrotjack`）

**Android Flutter 4 人肉鸽构筑 21 点卡牌游戏**  
基于《明日方舟：终末地》「“幸运萝卜”的妙趣游乐 · 巫数乱斗」的非官方二创扩展版  
支持 **单机离线对战** · **同 Wi-Fi / 热点局域网开黑** · **公网 6 位房间码好友联机**

<p>
  <a href="https://github.com/MagikLeon/carrotjack/releases/latest"><img src="https://img.shields.io/github/v/release/MagikLeon/carrotjack?style=flat-square&label=Release&color=F5C400" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/Flutter-Android%20%E6%A8%AA%E5%B1%8F-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter Android" />
  <img src="https://img.shields.io/badge/Dart-%5E3.14.3-0175C2?style=flat-square&logo=dart&logoColor=white" alt="Dart SDK" />
  <img src="https://img.shields.io/badge/Riverpod-3.x-2D3748?style=flat-square" alt="Riverpod" />
  <img src="https://img.shields.io/badge/%E6%9C%8D%E5%8A%A1%E7%AB%AF-%E7%BA%AF%20Dart%20%E9%9B%B6%E4%BE%9D%E8%B5%96-F5C400?style=flat-square" alt="Pure Dart Server" />
  <img src="https://img.shields.io/badge/License-MIT%EF%BC%88%E4%BB%85%E4%BB%A3%E7%A0%81%E4%B8%8E%E9%9F%B3%E6%95%88%EF%BC%89-16A34A?style=flat-square" alt="License" />
</p>

[下载 APK](https://github.com/MagikLeon/carrotjack/releases/latest) · [界面预览](#界面预览) · [玩法速览](#30-秒玩法速览) · [快速体验](#快速体验与联机方式) · [系统架构](#系统架构与核心模块) · [本地构建](#本地开发与构建) · [服务端部署](#公网好友开房服务端部署) · [反馈与声明](#问题反馈与交流)

<br />

<img src="docs/images/home_screen.png" alt="巫数乱斗：改 首页主界面与附术卡牌展示" width="92%" />

</div>

---

## 核心亮点

- **4 人肉鸽构筑 21 点**：支持 **经典 / 狂想** 双卡池与 **生存淘汰 / 定轮积分（8 轮）** 双赛制，内置 **55 种原版官方祝福 + 10 种狂想扩展祝福**、**9 条牌局异变**、**9 类卡包**、**随机变化**与 **5 种附术牌面**（多彩 / 黄金 / 回溯 / 王国 + 狂想专属 **火种**），完整还原商店首购折扣、刷新与跨轮锁定、流派觉醒附加池、防泄密手牌投影以及发牌 / 爆牌 / 结算演出。
- **YHMX 工业图纸视觉 + 全离线资源**：白底工业图纸风格 UI、兔兔肖像牌与附术流光特效；全部图标、卡背与 14 个程序化合成 WAV 音效均已离线打包在 `assets/` 中，不依赖外网素材。
- **单机离线对战**：支持简单 / 普通 / 困难多档策略 AI 自由对战、0.5x / 1x / 2x 动画倍速切换，淘汰后支持继续留桌观战。
- **零服务器局域网联机**：房主手机内嵌纯 Dart 权威 WebSocket 房间服务，通过 UDP 信标自动发现同 Wi-Fi / 热点房间（配手输 `IP:端口` 兜底），不足 4 人自动补 AI。
- **公网 6 位房间码开黑**：复用同一套零第三方依赖纯 Dart 房间服务（纯内存运行、约 20 MB 占用、零数据库），支持 6 位防混淆房间码、断线保位重连、房主自动移交与原房续战。

---

## 界面预览

| 4 人牌桌实战（环形仪表盘 · 爆牌概率 · 抽/停决策） | 巫术商店构筑（首购特价 · 锁定 · 祝福 / 卡包 / 变化） |
| :---: | :---: |
| ![4 人牌桌实战](docs/images/match_table.png) | ![巫术商店构筑](docs/images/shop_overlay.png) |
| **祝福触发高光（例如「暴君」爆牌极限抬上限挽救）** | **联机房间大厅（局域网 / 房间码 · AI 补位 · 倒计时档位）** |
| ![祝福触发高光](docs/images/trigger_baojun.png) | ![联机房间大厅](docs/images/mp_lobby.png) |

---

## 30 秒玩法速览

### 单轮对局循环

```mermaid
flowchart LR
    Deal["开局发牌"] --> Choice["同步暗选：抽牌 / 停牌"]
    Choice --> Reveal["全桌揭示与祝福触发"]
    Reveal --> Settle["点数比拼与扣减萝卜点"]
    Settle --> Shop["巫术商店构筑牌库"]
    Shop --> Deal
```

### 基础规则速记

- **双赛制胜负规则**：**生存淘汰**下 4 名玩家开局各有 **10 点萝卜点**，每轮未夺得第 1 名或爆牌者扣除萝卜点（第 1 轮 `-1`、第 2～3 轮 `-2`、第 4 轮起 `-3`），归零即淘汰、存活至最后者获胜；**定轮积分**下固定对战 **8 轮**且无中途淘汰，每轮按名次累计萝卜积分（含回血 1:1 折算积分），8 轮结束后按总积分决出冠亚季军。
- **点数与构筑**：基础点数上限为 **21 点**、手牌上限 **15 张**、常规祝福槽位 **4 格**（另含不占格的附加祝福）；通过祝福联动与附术牌可大幅突破传统 21 点上限。
- **商店经济**：每轮按名次发放巫术金块（第 1～4 名依次为 `6 / 5 / 4 / 4`，爆牌保底 `3`），进店享受前 3 轮必出的首购折扣、每轮首次免费刷新及跨轮商品锁定。

### 5 种附术牌面一览

<div align="center">
  <img src="docs/images/enchanted_faces.png" alt="黄金、回溯、多彩、王国 4 种基础附术牌面与卡背对比" width="92%" />
  <br /><br />
  <img src="docs/images/ember_faces.png" alt="狂想专属附术·火种 1～3 阶递进牌面与消耗翻面卡背对比" width="92%" />
</div>

| 附术 | 持续性 | 触发效果 |
| --- | :---: | --- |
| **黄金** | 一次性 | 抽到这张牌时，获得 **5 巫术金块**，随后该牌失去附术·黄金。 |
| **回溯** | 永久 | 抽到这张牌时，可以选择**丢弃这张牌**，灵活规避爆牌风险。 |
| **多彩** | 永久 | 这张牌可以被视为**任意花色**，轻松触发同花与花色类祝福。 |
| **王国** | 一次性 | 抽到这张牌时，**本轮点数上限 +3**，随后该牌失去附术·王国。 |
| **火种（狂想）** | 一次性（传火） | 抽到时消耗并扣本轮上限；未爆获赏并升阶传出（3 阶拆弹），爆牌炸膛；整轮未触发轮末降 1 阶漂移（1 阶熄灭）。 |

---

## 快速体验与联机方式

### 获取与安装（Android）

- **直接安装（推荐）**：前往 [GitHub Releases 最新版](https://github.com/MagikLeon/carrotjack/releases/latest) 下载最新 `.apk` 安装包（游戏锁定横屏沉浸体验）。
- **自行编译**：如果想体验仓库最新提交或自定义内置公网服地址，请参考下方 [本地开发与构建](#本地开发与构建) 生成 `app-debug.apk`。

### 三种游玩模式

1. **单机离线**：首页选择 `简单 / 普通 / 困难` AI 强度，点击「开始 4 人对局」即可离线畅玩；右上角可随时查阅图鉴、牌库与结算日志。
2. **局域网开黑（同 Wi-Fi / 热点）**：任一玩家进入「联机对战 → 创建局域网房间」，同网段好友自动扫描加入（若路由器或热点拦截 UDP 广播，可直接在底部输入房主 `IP:端口` 直连）。
3. **好友异地开房（公网自建服）**：填入自建房间服务地址（或使用打包时内置的默认地址）创建房间，将 **6 位防混淆房间码** 发给好友即可随时入座开局。

---

## 系统架构与核心模块

同一套**零 Flutter 依赖的纯 Dart 规则引擎**，同时驱动单机离线、房主手机内嵌局域网服务与云端 Docker 独立房间服；联机状态下所有牌库与暗牌经过 `StateProjector` 裁剪后再下发，防止客户端泄密。

```mermaid
flowchart TD
    UI["Flutter 客户端 UI（Riverpod 状态层 + 牌桌与附术动效）"]
    Local["单机控制器（MatchController）"]
    MpClient["联机客户端（MpClient + UDP 局域网发现）"]
    LanSrv["房主内嵌局域网服务（同进程 WsRoomServer）"]
    CloudSrv["云端独立房间服务（bin/carrotjack_server.dart / Docker）"]
    Engine["纯 Dart 权威规则引擎（lib/engine/ · 零 Flutter 依赖 + StateProjector）"]

    UI --> Local
    UI --> MpClient
    Local --> Engine
    MpClient -- "同 Wi-Fi / 热点 WebSocket" --> LanSrv
    MpClient -- "公网 WSS + 6 位房间码" --> CloudSrv
    LanSrv --> Engine
    CloudSrv --> Engine
```

### 目录职责速查

| 路径 | 职责 |
| --- | --- |
| `lib/main.dart` | 应用入口、横屏 / 沉浸模式、`ProviderScope` 与全局 `EnchantmentClockScope` |
| `lib/engine/` | 纯 Dart 规则引擎（零 Flutter 依赖），含命令分发、祝福 / 卡包目录、商店生成、计分、`TriggerEvent`、手工 JSON 编解码与防泄密 `StateProjector` |
| `lib/multiplayer/` | 联机核心：共享纯 Dart 协议与权威房间服务（`RoomActor` / `RoomManager` / `WsRoomServer`）、跨端 `MpClient` 与 UDP 局域网发现 |
| `bin/carrotjack_server.dart` & `server/` | 零第三方依赖云端独立房间服务入口、Docker 多阶段原生编译构建与 Caddy `wss://` 反代示例 |
| `lib/state/` | Riverpod 状态层：统一 `MatchViewState`、`MatchController`、`MultiplayerController` 与本地身份持久化 |
| `lib/audio/sound_service.dart` | 基于 `audioplayers` 的 4 路低延迟离线 WAV 音效池 |
| `lib/ui/screens/` | 首页、对局页（含商店覆盖层）、联机入口与大厅、图鉴页、规则与设置页 |
| `lib/ui/widgets/` | 牌桌图纸与发牌动画、卡牌与附术动效 / 兔兔肖像、结算与交互覆盖层、共享动画时钟、弹窗与图标封装 |
| `lib/ui/theme/` | YHMX 白底工业图纸主题、色板与工业风基础组件（`endfield_theme.dart`） |
| `assets/` | 离线资源：55 原版祝福图标（`assets/icons/blessings/`）、狂想扩展素材（`assets/icons/reverie/`，含 10 狂想祝福、9 牌局异变与火种卡背）、9 卡包图标、11 变化效果图标、4 官方附术卡背（`assets/icons/enchantments/`）、1 普通卡背、14 个程序化合成 WAV 音效 |

---

## 本地开发与构建

### 前置环境

- **Dart SDK**：`^3.14.3`（对应 Flutter 工具链见 [pubspec.yaml](pubspec.yaml)）
- **Android 构建**：Android SDK、JDK 17（`android/app/build.gradle.kts` 目标为 Java / Kotlin 17）
- **屏幕方向**：仅横屏运行（`lib/main.dart` 锁定 `landscapeLeft` / `landscapeRight` 与 `immersiveSticky`）

<details>
<summary>点击展开：Windows PowerShell 环境变量占位示例</summary>

```powershell
# 按本机实际安装路径调整
$env:ANDROID_HOME = "<Android SDK 路径>"
$env:JAVA_HOME = "<JDK 17 路径>"
$env:GRADLE_USER_HOME = "<Gradle 缓存目录>"
$env:PUB_HOSTED_URL = "https://pub.flutter-io.cn"
$env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn"
```

</details>

### 常用命令（Windows PowerShell 5.1）

```powershell
# 1. 拉取依赖
flutter pub get

# 2. 静态检查与格式检查
flutter analyze
dart format --output=none --set-exit-if-changed lib test

# 3. 运行测试（全量 / 跳过截图快速回归 / 仅生成截图 / 按模块）
flutter test
flutter test -x screenshots
flutter test -t screenshots
flutter test test/engine

# 4. 启动调试、试跑联机服务端或构建 Debug APK
flutter run
dart run bin/carrotjack_server.dart --port 8080
flutter build apk --debug
```

- **Debug APK 输出位置**：`build/app/outputs/flutter-apk/app-debug.apk`
- **Release 签名说明**：公开仓库不包含正式签名私钥，本地直接执行 `flutter build apk --release` 会自动回退调试签名；如需使用自有正式签名，可复制 [android/key.properties.example](android/key.properties.example) 为 `android/key.properties`（已被 `.gitignore` 忽略）并填入本地密钥路径与口令。
- **布局实测截图**：运行布局压力与预览测试后，生成产物会写入本地 `test_screenshots/`（已在 `.gitignore` 中忽略）；本 README 展示图单独存放于 `docs/images/`。

---

## 公网好友开房服务端部署

服务端直接复用主仓库的 `lib/engine/` 与 `lib/multiplayer/server/` 纯 Dart 零第三方依赖代码，对外提供 `/ws`（WebSocket）与 `/health`（健康检查）端点。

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

<details>
<summary>点击展开：3. 给客户端内置默认公网服地址（可选，不入库）</summary>

如需打包给好友的 APK 默认留空直连你的自建服务、且不将个人服务器地址提交到仓库：

1. 将 [assets/config/multiplayer.example.json](assets/config/multiplayer.example.json) 复制为同目录下的 `assets/config/multiplayer.local.json`（已在 `.gitignore` 中忽略）。
2. 填入你的 `defaultCloudServerUrl`（如 `wss://play.your-domain.com`），或在构建时通过 `--dart-define=CLOUD_SERVER_URL=wss://...` 注入。
3. 详细配置与运维说明见 [server/README.md](server/README.md) 与 [docs/multiplayer.md](docs/multiplayer.md)。

</details>

---

## 延伸阅读

- 云端房间服务端部署与内置服说明：[server/README.md](server/README.md)
- 联机系统架构与协议边界：[docs/multiplayer.md](docs/multiplayer.md)
- 客户端架构与事件播放数据流：[docs/architecture.md](docs/architecture.md)
- UI 视觉规范与工业图纸设计：[docs/ui-style.md](docs/ui-style.md)
- 已拍板的核心设计决策：[docs/decisions.md](docs/decisions.md)
- 常见踩坑与重构约束：[docs/gotchas.md](docs/gotchas.md)
- 给 AI 工具的精简指令与索引：[AGENTS.md](AGENTS.md)

---

## 问题反馈与交流

游玩或部署过程中如果遇到任何问题、Bug，或者有祝福平衡性调整、交互优化与新玩法建议，欢迎直接在仓库提交 [GitHub Issue](https://github.com/MagikLeon/carrotjack/issues) 交流！

- **反馈界面或布局异常**：建议附上机型 / 屏幕分辨率与对应截图。
- **反馈规则或祝福触发异常**：建议说明当时持有的祝福组合、出牌顺序与预期效果，方便快速定位复现。
- **反馈联机问题**：建议注明是局域网还是公网模式、人数与断线/卡住的阶段。

---

## 开源协议与版权声明

- **非商业粉丝二创免责声明**：本项目由 **Magik Leon（神奇小凉 / sqxl）** 开发，为个人学习与交流性质的**非商业粉丝二创作品**，与**鹰角网络（Hypergryph）**无任何官方关联、授权或背书。
- **MIT 协议适用范围**：仓库根目录 [LICENSE](LICENSE) 中的 MIT 开源协议**仅适用于本仓库的原创源代码、程序化生成的离线音效（`assets/audio/`），以及本项目自制 / AI 辅助生成的狂想扩展美术素材（`assets/icons/reverie/`）**。
- **第三方 / 官方美术素材排除声明**：MIT 开源协议**不涵盖**以下原版官方 / 第三方美术素材及包含这些素材的展示图，相关素材版权均归原版权方所有；如原版权方提出异议，本项目将第一时间予以移除：
  - `assets/icons/blessings/`（原版 55 种官方祝福图标）
  - `assets/icons/packs/`（官方卡包与变化包图标）
  - `assets/icons/changes/`（官方变化效果、花色与附术单色剪影图标）
  - `assets/icons/enchantments/`（官方 4 种附术卡背素材）
  - `assets/cards/normal_back.jpg`（官方普通卡背）
  - `docs/images/`（仅用于本 README 非商业界面展示的图标与预览截图）
