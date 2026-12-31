# 常见踩坑与重构约束

下面这些点最容易在“顺手重构”或新开对话时不小心改坏，动相关代码前请先对照。

## 构建与依赖

1. **不要将 `material_ui` 替换为 `flutter/material.dart`**：当前工程基于 `package:material_ui/material_ui.dart`（`pubspec.yaml` 已声明），批量改导入会大面积破坏编译。
2. **不要删除 `dependency_overrides` 中的 `path_provider_android` 锁定**：`audioplayers` 间接依赖的 `path_provider_android >=2.3.0` 引入了 `:jni` 原生 C++/CMake 编译，在缺少完整 NDK sysroot 时会导致 Android 构建失败。必须保持 `path_provider_android: '>=2.2.0 <2.3.0'`（纯 Kotlin 版本）以完全绕过 NDK/CMake。

## 测试与异步

3. **含附术卡牌的页面不要用 `pumpAndSettle()`**：`HomeScreen` 和带附术卡的牌桌挂载了 `EnchantmentClockScope` 连续动画，调用 `pumpAndSettle()` 会直接超时。请使用定帧 `await tester.pump(const Duration(milliseconds: ...))`；需拍确定性关键帧截图时，可传入 `EnchantmentClockScope(pinnedPhase: ...)` 冻结时钟。
4. **交互测试中 `tap()` 后需先 `pump()` 一帧再推时间**：否则依赖 `TweenAnimationBuilder` / `AnimatedSwitcher` 的状态可能尚未起帧，导致断言读到旧文案。
5. **无头测试环境音效静默**：`SoundService` 通过检测 `TestWidgetsFlutterBinding` / `AutomatedTest` 自动跳过插件调用，重构时不要移除此保护，否则 Widget 测试会因缺少原生平台通道报错。
6. **截图测试的字体缓存、跨机回退与标签约定**：截图用例统一复用 `test/helpers/screenshot_helper.dart`（按进程单次缓存加载 Windows 本地字体与本机 Flutter SDK 图标字体，均有 `existsSync()` 保护，换机运行不报错，缺失时仅回退默认字形），并在用例或组上标注 `tags: const ['screenshots']`。根目录 `dart_test.yaml` 仅注册 `screenshots` 标签而**不写死 `skip`**（否则 `flutter test -t screenshots` 仍会被跳过），日常快速回归用 `flutter test -x screenshots`，拍图验收用 `flutter test -t screenshots`。

## 引擎规则

7. **爆牌三层顺序、事件不可合并与 `triggerCard` / `cardAlreadyRevealed` 边界**：`_evaluateBustHooks` 按「① 数值修正层（`暴君 → 复生`）→ ② 强制防爆层（`7的挽歌 → 巨像越界 → 命结`）→ ③ 确认爆牌落锁（不可逆 `busted = true`）」分层执行。数值修正层即使抬上限后仍爆牌，也必须**先**独立发出对应 `TriggerTiming.bustPrevention` 事件（`overrideBusted: false`）、**再**流向后续层级或发「爆牌」事件，保证前端逐条播报可见；同时严禁把 `busted` 改成动态推导 `currentPoints > pointLimit`，否则「忌惮」全体上限 +2 会误把已爆牌对手救回。另需注意：`completeRetrospectDiscard` 调用 `_evaluateBustHooks` 时 `triggerCard` 必须传 `null`（回溯丢弃绝不触发《巨像越界》），且对已揭牌回溯卡调用 `previewDrawOutcome` 时须传 `cardAlreadyRevealed: true`，避免重复模拟《换血》改点与《万花叠影》抽牌上限增益。
8. **商店刷新与锁定的防重约束**：`ShopGenerator.generateShop` 必须同时排除“已拥有祝福”和“已锁定祝福”，并把已锁定的附加祝福计入“最多 1 个附加祝福”上限；否则刷新会刷出重复祝福或第 2 个附加祝福。
9. **保持 `lib/engine/` 纯 Dart**：不要为了方便读取资源或颜色而在引擎里引入 Flutter/UI 包，所有 UI 图标路径与配色均留在 `lib/ui/`。
10. **牌库随机改牌不得改写当前桌面 `hand`**：盘中防爆（`7的挽歌`）与结算阶段改牌库（`联姻`、`昭示哀悼`）调用 `_mutateCardById` 时必须传 `mutateHand: false`（`7的挽歌` 优先挑未抽 `drawPile` 非 7 牌），防止当前桌面手牌牌面突兀变形导致 `roundPointAdjustment` 漂移（如 `21 → 18`）或结算弹窗展示手牌与计分错位；编写相关单测时须让 `hand` 与 `permanentDeck` 共享真实卡牌 ID。
11. **`EmberRules.resolveRoundEndCooling` 必须严格分两步执行并同步更新双牌堆**：第一步遍历存活席收集开轮未触发火种、立即对全部原主清火种（同步更新 `permanentDeck` 与 `drawPile`）并清空全员 `roundStartEmberIds`；第二步再按顺时针校验常态上限 `2`（与 `eligibleTargetPlayerIds`）后降 1 阶漂移。切勿按席序边清边漂导致先手占位阻塞或四角 `_DeckEmberBadge` 残留旧阶数。
12. **`EmberRules._passEmberToOpponent` 必须接收动态 `maxGlobalEmbersOverride`**：《火种空投》轮允许全桌临时超载至 `3` 颗火种，传雷时须传入 `emberAirdropActive ? config.emberAirdropMaxGlobalEmbers : config.maxGlobalEmbers`（空投轮 `3` / 常规轮 `2`），避免 3 颗超载轮传雷时被常态上限 `2` 误判满额而原地熄灭。
13. **抽牌变牌串联、落座保留边界与回溯上限预览同步**：`_applyOnDrawBlessings` 顶部必须严格按 `《“归一”》→《册封》→《换血》` 串联，且 `cardInHand: true` 重算分差时须传入 `ScoreCalculator.spadeBonusForModifier`；`_applyOnCardKeptBlessings` 仅由 `onCardEnteredHand` 与 `completeRetrospectKeep` 调用，绝不可进入 `onCardRevealed` / `completeRetrospectDiscard`；`previewDrawOutcome` 与 `InteractionOverlay` 须同步读写 `keepPreview.pointLimit`（禁止用静态当前上限覆盖）。
14. **《金本位》必须在 `onSettlePlayer` 最入口冻结 `initialGold`**：结算时必须读取进入 `onSettlePlayer` 瞬间捕获的 `initialGold`，严禁读实时 `cur.gold`，否则会被同层结算产金祝福/异变（如《踩线狂欢》《高压牌桌》《7的解放》等）二次污染当轮得分。

## 布局与动画

15. **`Stack` 中排序的 `AnimatedPositioned` 必须保持为直接子节点且带稳定 `ValueKey`**：例如 `HomeScreen` 的旋转轮盘若在 `AnimatedPositioned` 外再包 `Builder`，会触发 `ParentDataWidget` 断言；若缺少稳定 `ValueKey`，改变 Z 轴顺序时 Flutter 会把动画错配给其他卡片导致乱飞。
16. **四角牌堆、15 张满牌极限留白与平板大屏几何坑**：四席手牌区、1:1 四角牌堆以及发牌飞行/翻面/弃置动画统一由 `TabletopBoard.build` 内的单源 `Rect` 与 `_resolveSeatCardGeometry` 驱动（`sidePad / sideVertPad` 动态分配留白）。调整卡宽、边距、表盘或牌堆尺寸后，必须重跑 `flutter test test/ui/layout_screenshots_test.dart` 并同时核对手机（`stress_15cards_800x360.png`、`stress_15cards_915x412.png`）与平板（`tablet_15cards_1280x800.png`、`tablet_15cards_1024x768.png`）截图；切记中心表盘 `centerY` 必须取上下手牌真实净空中点 `(topZoneBottom + bottomZoneTop) / 2`（不可用被 clamp 截断的高度从顶部下推），且席位铭牌/牌堆须直接锚定各自手牌托盘边缘、左右托盘不可拉满全高，避免平板大屏下表盘偏上或铭牌/牌堆与手牌脱节。
17. **卡背统一 `BoxFit.fill`**：全项目卡背出现于 3 处——`_CardBack`（`playing_card_widget.dart`）、四角牌堆（`tabletop_board.dart`）、商店底栏牌库缩略卡（`match_screen.dart`）。若改回 `BoxFit.cover`，两套不同比例卡背会再次出现裁切问题（另 `wushu_icon.dart` 的 `EnchantmentIconWidget` 将附术图用作小缩略图标，采用 `BoxFit.cover`，不要混淆）。
18. **不要在 `PlayingCardWidget` 上依赖 `selected: true` 做纯展示高亮**：该属性自带粗黑框与额外 1.05 倍缩放，在首页等展示场景会显得厚重，应像 `_HeroCardStage` 一样使用外部阴影与导轨指示。
19. **席位状态防剧透必须统一走 `resolveSeatStatus`**：引擎在 15 牌上限自动停牌或爆牌时会同步改写 `PlayerState.stood`，而 `VisualSeatSnapshot` 仅含 `busted` 不含 `stood`，且 `_executeStepReveal()` 会重置 `stepDecision`。因此 UI 推导 `effectiveStood` 时必须同时抑制 `isPendingSelfBust` 与 `isPlayingSelfDrawBatch`（牌桌浮层、中心表盘与右栏统一复用 `lib/ui/widgets/tabletop_board.dart` 的 `resolveSeatStatus` + `seatStatusStyle`），避免爆牌/15 牌落地前提前闪现「停牌」或已停牌席位触发反应时闪烁。
20. **局中切倍速必须在 `didUpdateWidget` 刷新持久 `AnimationController.duration`**：`TabletopBoard` 内的 `_flightController`、`_consumeController`、`_destroyController`（需带当前 `_activeDestroyIds.length`）、`_emberCoolingController`（区分 Phase 1 / Phase 2）以及 `_CornerDeckStack` 的 `_recoilController` 都需在 `widget.animationSpeed != oldWidget.animationSpeed` 时同步更新 `duration`，否则局中进设置页改倍速返回后不会即时生效。
21. **大号花色与牌桌铭牌的跨机型排版坑**：安卓各机型大号 `Text('♠/♥/♦/♣')` 自带较宽右侧 side-bearing（尤以 `♦/♠` 为甚），会导致贴边留白漂移，大号主花色应复用纯矢量 `_SuitPipPainter`；此外牌桌席位锚点（`_SeatCornerAnchor`）不可做成单行横排塞在角落（在高度刚过 `isTall` 阈值的真机上，领队旗会触发 `FittedBox` 单独缩水，且右下角沉底易与下方主玩家牌堆产生归属误读），须保持固定尺寸两行铭牌并紧贴各自手牌托盘边缘。
22. **单向复播 `AnimationController.forward(from: 0.0)` 勿监听 `dismissed` 清状态**：控制器上次播完停在 `completed (1.0)` 后，再次调用 `forward(from: 0.0)` 会先将值重置为 `0.0` 并**同步触发 `AnimationStatus.dismissed`**；若 `addStatusListener` 同时监听 `completed || dismissed` 清理临时快照/队列（如商店刷新动画），会导致第 2 次及以后复播被当场清空失效。单向复播控制器清理状态应**仅监听 `AnimationStatus.completed`**。
23. **勿在动效中条件增删 `PlayingCardWidget` 外层包装，且暗面火种须阻断卡背回退**：`PlayingCardWidget` 内置 `240ms` 入场 `TweenAnimationBuilder(0 -> 1)`，若动效期间按阈值条件包裹外层（如 `if (arc > 0.005) DecoratedBox(...)`）或启停时切换树层级，会触发卸载重挂并将透明度复位为 `0` 导致卡牌闪隐（须像 `_AdaptiveStackedHand._buildNormalCardSlot` 保持恒定包装层级）；此外当 `faceUp: false && backEnchantment == null` 渲染已解封（`isBlindHidden == false`）的火种卡时，`PlayingCardWidget._CardBack` 会回退读取 `card.enchantment` 泄漏 `ember.webp`，暗面翻牌前半程须显式传 `card.copyWith(isBlindHidden: true)` 强制伪装 `normal_back.jpg`。
