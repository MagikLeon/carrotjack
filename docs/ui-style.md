# UI 风格约定（YHMX 白底工业图纸）

## 1. 视觉基调与色板入口

- **规范来源与命名**：`YHMX` 指外部视觉参考站点 **YHMX Art Library**（`https://yhmx6.github.io/YHMX/art-library/#guide`，亦记录于 `lib/ui/theme/endfield_theme.dart` 文件头注释）；具体色值、字号与组件实现一律以本地代码为准。仓库内 `Endfield*` 与 `Yh*` 为既有并存前缀，勿为统一命名而重构。
- **整体定位**：白底纸面 + 深炭黑仪表块 + 高对比信号黄/青/朱红语义点缀；仅横屏沉浸运行（`lib/main.dart` 锁定 `landscapeLeft` / `landscapeRight`）。
- **数值唯一来源**（不要在业务页面另抄色表或散落魔法色值）：
  - 主题色板、字号与基础容器：`lib/ui/theme/endfield_theme.dart`（`EndfieldColors`、`buildEndfieldTheme()`）。
  - 卡牌印刷色板、附术底色与 `3px` 微圆角常量：`lib/ui/widgets/playing_card_widget.dart`（`_CardBack.cardRadius` 与 `_EnchantmentSurfacePainter` 内置低饱和印刷色板）。

## 2. 组件与交互统一习惯

- **基础容器与按钮**：复用 `endfield_theme.dart` 的 `EndfieldGridBackground`、`ChamferPanel`（主面板直边 `cut: 0` 或仅右下切角）、`EndfieldButton`、`YhDiagonalStripes`。
- **装饰与文字留距**：斜杠装饰纹 `YhDiagonalStripes` 必须与文字并排留间距。
- **扑克牌与卡背**：
  - 牌面与卡背统一使用 `3px` 微圆角；四家手牌共用同一套 `PlayingCardWidget`（全程不缩卡：1～5 张平铺、6～8 张在 5 张宽内右盖左叠放，第 9 张起居中折为第二排并沿用 8 张步距）。
  - 数字牌（`2–10`）采用对角构图：左上角按卡宽等比放大点数与小花色（`10` 适度紧排），右下角使用紧贴卡边 `~1–2.5px` 的纯矢量 `_SuitPipPainter` 主花色，避免小牌撞车与跨机型字体留白漂移；王牌（`A`）在中偏右下采用克制的精密罗盘十字环 + 低透明放大水印花色包裹居中主花色，右上角补微缩四角星角标。
  - 所有卡背渲染统一 `BoxFit.fill`；首页展示牌高宽比固定为 `1.44`，其余页面不强行统一该比例。
  - `J/Q/K` 肖像牌使用 `saveLayer` + `BlendMode.clear` 真镂空萝卜兔剪影透出底色/附术箔片，对齐卡背半头身比例（大头巨耳 + 极简细身小脚 + 角色专属悬浮圆球手），花色主标移至左下角，右上角保留微缩王庭角标。
- **附术牌面**：保持低饱和印刷质感，共用 `EnchantmentClockScope`（12s 无缝循环时钟）。
- **商店与信息区**：
  - 常规祝福、附加祝福（深色底 + 黄强调）、卡牌包（青色顶条）、变化包（朱红顶条）必须一眼区分。
  - 锁定开关位于卡片顶部色条右侧（`锁定` / 黄底 `已锁` + 黄色外框），顶栏「刷新」旁显示 `已锁 N` 角标。
  - 售罄槽位保留灰阶淡化（`0.30` 透明）的原商品卡骨架并居中叠加炭黑底亮黄框倾斜印章（`已购买 / SOLD` 或 `已拆封 / OPENED`），不以纯空白灰块替代。
  - 触发祝福时，用右侧独立卡片展示触发源与效果明细，配合表盘数值飘字逐条呈现。
  - **狂想扩展徽章（`ReverieBadge`）**：位于 `lib/ui/widgets/blessing_badge.dart`，采用深青墨底 `EndfieldColors.cyanInk` + 白色 `FontWeight.w900` 字样（`fontSize: 8.5~9.5`，深色底附加 `EndfieldColors.cyan` 细描边），与黄色系 `附加` / `动效` 标签清晰区隔；统一用于图鉴卡片、商店祝福卡（置于标题下方以避开顶条 `锁定 / 折`）、祝福详情弹窗顶栏与推荐构筑芯片。
- **桌面反馈**：四角 1:1 牌堆按座位朝外径向摆放（`0°/90°/180°/270°`），牌数角标始终水平正读；四席两行工位铭牌（站号 + 先手旗 + 祝福数，不带血条）紧贴各自手牌托盘并带 `2.2px` 席位色吸附边；中心双环水平椭圆表圈（指针舱保持正圆）的扇区高亮弧随指针联动（待机青色，活跃/触发黄色）。
  - **生存模式表盘**：内圈刻度轨按四扇区常驻 **10 格弧形生命槽**（`hp <= 本轮失败惩罚` 时强朱红警示、已淘汰席位暗灰空轨），并支持通过设置项 `showDialHpBadge`（默认关闭）在各扇区分数箱左上角叠加 `♥N` 精确徽章（与右上 `+extra` 呼应，保留完整 `点数上限 XX` 文案）。
  - **积分模式表盘与 Roster**：中心表盘隐藏 10 格弧形血槽与低血红警，常驻各扇区左上角数字积分徽章（`CarrotPointIcon + carrotPoints`）；非领先席位（含全员 0 分）使用中性低对比细边框，仅当 `leaderScore > 0` 时对领先者（含并列）采用信号黄底 `#FFEF00` + 深墨边框/文字/深墨图标高亮；右侧 Roster 在全员 0 分（`leaderScore == 0`）时名次位显示弱灰 `#-` 去噪，决算与商店阶段同行显示当轮总积分增量 `+Δ`；积分对局内打开 `RulesSettingsScreen` 时置灰禁用「表盘数字血量徽章」。
- **每轮开始浮窗（`RoundStartBanner`）**：位于 `lib/ui/widgets/round_start_banner.dart`，挂载于 `MatchScreen` 左侧牌桌区容器 `Stack` 正中（与 `UltimateVfxOverlay` 同层、与中心圆盘严格同心，宽度受牌桌容器约束不越过右侧边框），点击跳过或淡出完成后立即卸载不保留透明拦截层；视觉分两级——常规轮（生存全轮 / 积分第 1～6 轮）采用深墨窄顶条 + 纸白主体 + 右下切角，决胜轮（积分第 7～8 轮）保留高对比信号黄 + `YhDiagonalStripes` 斜纹强调；并预留可选肉鸽轮次词条副标签槽位。
- **终局结算弹窗（`MatchOverOverlay`）双标签布局约束**：积分模式下顶栏采用紧凑双标签（默认 `总榜战绩` / 可切 `我的复盘`）；`总榜战绩` 采用固定比例 6 列（排名 / 玩家 / 总积分 / 胜场 / 单轮最高 / 爆牌）4 人完整成绩表，高亮全场最高单轮分（`最高`）与 0 爆牌（`零爆`），确保首屏无滚动同时适配 `800×360` 与 `915×412` 零溢出；浅黄本机高亮行内 `CarrotPointIcon` 保持默认橙身绿叶配色，仅在实心高饱和信号黄底（如 `冠军总分` 徽章）使用深墨单色图标。
- **牌桌与右侧成员栏统一状态规范**：牌桌浮层徽章、中心表盘 `已淘汰` 标签与右侧成员栏芯片共用 `lib/ui/widgets/tabletop_board.dart` 的 `resolveSeatStatus` + `seatStatusStyle`（同帧同步防剧透），全部复用 `EndfieldColors` 原生令牌。
  - **牌桌浮层（分层半透明：底 `58%` + `1.2px` 边框 `72%` + 前景 `92%`，浅色字带微阴影以透出下方牌面）**：`爆牌`（`magenta` 底 / `ink` 框 / 白字）；`停牌`（`ink` 底 / `yellow` 框与字）；`抽牌`（`yellow` 底 / `ink` 框与字）；`已决策`（`emerald` 底 / `ink` 框 / 白字，与右栏绿色语义一致）；`已淘汰` 仅在中心表盘显示（`#232930` 底 / `dialRule` 框 / `dialMuted` 字）。
  - **右侧成员栏（`16%` 淡色无框底，色相向牌桌靠拢）**：`爆牌`（`magenta` / `magenta`）；`停牌`（`ink` / `ink`）；`抽牌`（`yellowDark` / `ink`）；`已决策`（`emerald` / `emerald`）；`已淘汰`（`#232930` / `#232930`，随行透明度 `0.45`）；`决策中`（`textSecondary` / `textSecondary`）。
- **图标资源**：祝福、卡包、变化效果、附术图标一律通过 `lib/ui/widgets/wushu_icon.dart` 加载本地打包 `.webp`，不引入外网图床。
  - **通用官方单色剪影（花色 & 附术）**：`assets/icons/changes/` 下不仅有变化效果图标（`toSeven` / `toAce` / `deleteCard`），还内置了**全套 4 花色（`spade` / `heart` / `diamond` / `club`）与 4 附术（`gold` / `kingdom` / `multicolor` / `retrospect`）官方单色剪影**；`wushu_icon.dart` 提供通用的去黑影任意着色组件 **`ChangeGlyphIcon.suit(suit, size:, color:)`** 与 **`ChangeGlyphIcon.enchantment(enchantment, size:, color:)`**。凡在徽章、角标、动效横幅等处展示花色或附术符号，优先复用该组件替代系统 Unicode 字符（`♠/♥/♦/♣`）以保持官方视觉统一并避免安卓跨机型字形与边距漂移。
  - **狂想扩展图标隔离与三层回退（`assets/icons/reverie/`）**：狂想祝福图标独立存放于 `assets/icons/reverie/`，与原版 `assets/icons/blessings/` 物理隔离；`BlessingIconWidget` 对 `BlessingSource.expanded` 严格执行 **专属图（`assets/icons/reverie/${id.name}.webp`）→ 通用底图（`assets/icons/reverie/default.webp`）→ 炭黑底色 + `Icons.auto_awesome` 代码兜底** 三层回退，不为单张狂想祝福编写定制 `CustomPainter`。
  - **萝卜积分图标单一替换入口（`CarrotPointIcon`）**：封装于 `lib/ui/widgets/wushu_icon.dart`（当前为纯矢量 `CustomPainter`，默认橙身绿叶，支持传入 `color` 在实心信号黄等高饱和底色上切换深墨单色）；全项目所有萝卜积分图标统一经此组件渲染，后续如需替换为 `.webp` 资源仅改此处即可全局生效。
- **触控与音效**：高频操作配轻量震动与 `SoundService` 音效（详见 `lib/state/match_controller.dart`），对局顶栏保留一键静音图标。

## 3. 明确否决的设计禁区

- **禁止**把白底工业图纸改成深黑全屏底色或高饱和霓虹风格。
- **禁止**在「多彩」附术牌面上加菱形交叉细网格（易产生纱窗感）。
- **禁止**给附术牌面底部重新加回厚重名称横条。
- **禁止**对 2D 牌桌做透视扭曲变换（保持清晰 2D 平面 + 图纸点阵/托盘/虚线槽）。
- **禁止**把玩家/牌堆等信息做成纯文本按钮替代可视化槽位（商店底栏应保留 4 格祝福方槽 + 附加槽 + 缩略卡背牌库）。
- **禁止**在首页展示柜等纯陈列场景复用 `PlayingCardWidget(selected: true)`（自带粗黑框与额外缩放）；改用外部柔和阴影与细黄导轨。
- **禁止**给首页右侧轮盘加入自动轮播。
- **禁止**让斜杠标签与正文重叠，或让中心指针箭头被圆盘色块覆盖。

## 4. 参考样板页面

- **首页主视觉与交互陈列**：`lib/ui/screens/home_screen.dart`（左侧排版命令栏 + 右侧无粗框旋转轮盘与 3D 翻牌说明条）。
- **对局牌桌、商店与触发播报**：`lib/ui/screens/match_screen.dart`（搭配 `lib/ui/widgets/tabletop_board.dart`）。

## 5. 视觉验收与屏幕基准

- 所有改到页面、卡牌、商店、牌桌样式的改动，必须运行以下命令（自动生成并覆盖 `test_screenshots/*.png`）并核对截图：
  ```powershell
  flutter test -t screenshots
  # 或仅跑单机布局/展示截图
  flutter test test/ui/layout_screenshots_test.dart
  ```
- 布局须同时兼容手机横屏（常规 **`915×412`**、紧凑 **`800×360`**）与平板横屏（16:10 **`1280×800`**、4:3 **`1024×768`**），确保 15 张满牌下零溢出、四角牌堆无遮挡、大屏下表盘居中且四席托盘/铭牌/牌堆保持紧凑贴合。
- **同步更新 `README.md` 展示图（`docs/images/`）**：若改动影响 README 展示页面，先运行 `flutter test -t screenshots` 生成最新截图，再按下列映射复制覆盖到 `docs/images/`（`docs/images/app_icon.png` 为应用图标，无需由测试生成）：
  - `docs/images/home_screen.png` ← `test_screenshots/preview_home_screen_915x412.png`（`test/ui/layout_screenshots_test.dart`）
  - `docs/images/match_table.png` ← `test_screenshots/stress_8cards_915x412.png`（`test/ui/layout_screenshots_test.dart`）
  - `docs/images/shop_overlay.png` ← `test_screenshots/preview_shop_icons_915x412.png`（`test/ui/layout_screenshots_test.dart`）
  - `docs/images/trigger_baojun.png` ← `test_screenshots/preview_trigger_baojun_915x412.png`（`test/ui/layout_screenshots_test.dart`）
  - `docs/images/enchanted_faces.png` ← `test_screenshots/preview_enchanted_faces_915x412.png`（`test/ui/layout_screenshots_test.dart`）
  - `docs/images/mp_lobby.png` ← `test_screenshots/mp_lobby_915x412.png`（`test/multiplayer/mp_client_and_ui_test.dart`）
