# 架构与数据流

## 1. 分层边界

```text
UI (lib/ui/) ──watch MatchViewState──▶ MatchController (lib/state/) ──dispatch(GameAction)──▶ 本地 GameEngine / 远端 WsRoomServer
      ▲                                        │                                                       │
      └──── ConnectionOverlay (外层网络遮罩) ◀──┴── 逐条播放 TriggerEvent + SoundService/Haptics ◀──────┘
```

- **`lib/engine/`（纯 Dart，无 Flutter 依赖）**：通过密封类 `GameAction`（`lib/engine/game_actions.dart`）驱动 `GameEngine.dispatch()`，每次返回不可变的新 `GameState`，配合手工 JSON 编解码（`lib/engine/serialization/engine_json.dart`）与视角防泄密投影（`lib/engine/projection/state_projector.dart`）供单机与联机服务端共用。
- **`lib/multiplayer/`（共享协议与权威房间服务）**：`models/`、`protocol/` 与 `server/`（`RoomActor`、`RoomManager`、`WsRoomServer`）保持纯 Dart 零第三方依赖，同一套权威 WebSocket 房间服务既可直接内嵌于局域网房主 App 的 `dart:io` 进程，也可由 `bin/carrotjack_server.dart` / `server/Dockerfile` 独立部署至公网；`client/mp_client.dart` 封装跨端 `web_socket_channel` 与退避重连，`lan/lan_discovery.dart` 负责 UDP 局域网房间广播与发现。
- **`lib/state/`（Riverpod 状态层）**：
  - `match_controller.dart` + `match_driver.dart` / `local_match_driver.dart` / `remote_match_driver.dart` + `match_view_state.dart`：`MatchController` 作为薄 Riverpod 门面负责玩家动作 API、音效/震动与状态持有，内部通过 `MatchSessionDriver` 策略接口分别委托 `LocalMatchDriver`（本地引擎与 AI 泵）与 `RemoteMatchDriver`（远端权威快照与追帧同步），两者共用 `MatchEventQueue` 顺序播放队列；对外统一输出 `MatchViewState`（含 `localPlayerId`、`localSeatIndex`、`phaseDeadline`、`seatPresence`、`rematchLabel`），确保局内 UI **零单/联机分支**。
  - `local_json_store.dart` + `multiplayer_controller.dart` + `player_profile_provider.dart`：`LocalJsonStore`（可由 `localJsonStoreProvider` 在测试中替换）统一收口本地 JSON 持久化与测试隔离；`player_profile_provider.dart`（`carrotjack_profile.json`）持久化 `deviceToken`/昵称、自定义公网服地址、联机入口页签与房主上次房间配置 `lastHostRoomConfig`；`multiplayer_controller.dart` 托管局域网建房/扫描、公网房间码连接及外层 `connectionStatusProvider`（单机恒为 `connected`，使 `ConnectionOverlay` 零开销隐身）。
  - `AppSettingsNotifier`（`carrotjack_settings.json`）共用 `LocalJsonStore` 自动持久化单机规则（卡池、AI 难度、商店体系偏好、动画速率 `animationSpeed`）与全局偏好（音效、震动、AI 极速演算 `fastAi`、表盘数字血量徽章）。
- **`lib/state/animation_timings.dart`（纯 Dart 时长真源）**：`AnimationSpeed`（`0.5x / 1x / 2x`，默认 `1x`）定义在纯 Dart `lib/engine/config/game_balance_config.dart` 并由此文件重新导出（保证云端纯 Dart 服务端 `RoomConfig` / `RoomActor` 零 `lib/state/` 依赖共享）；本文件定义 `MatchAnimationTimings`，供 `MatchController`、`TabletopBoard` 与 `MatchScreen` 共用。
- **`lib/audio/sound_service.dart`**：封装 `audioplayers` 4 路 `PlayerMode.lowLatency` 轮询播放池（`assets/audio/*.wav`），叠加触发不互相吞音。

## 2. 回合与商店生命周期

- **第 1 回合自动发牌与抽牌/落座钩子分层**：跳过决策阶段，按顺时针队列逐席通过 `AdvanceStepRevealAction` 发牌并转动中心指针；后续回合进入决策阶段。抽牌祝福流水线 `_applyOnDrawBlessings` 顶部严格串联 **`《“归一”》→《册封》→《换血》`**（早于全部同花/王庭抽牌祝福）；共享落座保留钩子 `_applyOnCardKeptBlessings` 仅由 `onCardEnteredHand` 与 `completeRetrospectKeep` 共同调用（严禁进入 `onCardRevealed` / `completeRetrospectDiscard`），统一承接 `faceCardsDrawnThisRound` 统计、《协同作战》与《聚沙成塔》。
- **结算逐席播放与火种轮末冷却压轴**：先进入 `GamePhase.settlingEffects`，按顺时针逐席执行 `AdvanceSettlementStepAction` 触发结算祝福；当 `settleQueue` 清空且 `!emberCoolingResolvedThisRound` 时，引擎预判本轮是否终局并收集本轮结算后存活席位集 `survivingAfterRoundIds`——若非终局且存在需要冷却的开轮火种，则置 `emberCoolingResolvedThisRound = true`、留驻 `settlingEffects` 发射两段式冷却事件（`MatchAnimationTimings.isEmberCoolingEvent`），下一拍再进 `_finalizeRoundSettlement()`；若即将终局或无火种冷却则零停顿直进 `GamePhase.roundSettlement` 排行弹窗。多人局需所有应确认真人提交 `ProceedFromSettlementAction`（或服务端超时 `force: true`）后统一进入商店/终局。
- **巫术商店**：支持购买、刷新、跨轮锁定与同时选效果+选牌的变化包（`ResolveChangeAction`）。单机模式下人类点「下一轮」前由 `_flushAllAiShops` 补完 AI 商店；联机模式下由服务端 `RoomActor` 后台推进 AI 席位，待全员真人就绪或超时后统一开下一轮。

## 3. `TriggerEvent` 顺序播放队列

- 引擎在一次 `dispatch()` 内将抽牌、附术消耗（`subjectCardId`）、桌面手牌变形（`cardMutations`）、删牌（`removedCardIds`）、防爆救援（如「暴君」）、爆牌、结算与商店触发按发生顺序写入 `GameState.lastDispatchEvents`（`lib/engine/models/game_state.dart`，事件定义见 `lib/engine/models/trigger_event.dart`）。
- 本地与远端驱动通过共享的 `MatchEventQueue.drain()`（`lib/state/match_driver.dart`，单事件节拍由 `MatchAnimationTimings.eventPhaseTimings` 拆分为前置演出与落地生效两段）逐条消费队列，利用 `event.seatDeltas` 中的 `VisualSeatSnapshot` 暂存表盘视觉快照，配合 `activePlaybackEvent` 与 `GameState.playbackEffectApplied` 驱动右侧触发卡与表盘数值飘字：对大招横幅、《盲盒牌桌》逐席揭示事件（`isBlindSeatRevealEvent`：`timing == settlement && modifierId == blindBoxTable`，全员统一 `scaleMs(520, speed) + 30ms` 翻牌/亮牌波 + `scaleMs(320, speed)` 落地停留，与纯 Dart `RoomActor` 精确锁步；单机 `LocalMatchDriver._viewState` 依据 `hasAnyBlindHiddenOpponentFor` 在 `settlingEffects` 期间同源复用 `StateProjector` 逐席脱敏）以及带表盘数值变化的附术消耗翻面、牌面变形、连续删牌，先在 `playbackEffectApplied = false` 下保持生效前快照并隐藏飘字播完动作，动作结束后再置 `true` 切至生效后快照并弹出飘字（大招落地时补发轻提示音），普通发牌飞行与纯数值祝福保持单段即时生效；队列播完后恢复最新真实状态。
- **一次性附术消耗翻面**（黄金 / 王国）：抽牌时暂保留附术外观，播到带 `subjectCardId` 的消耗事件时再执行抬起 → 翻至附术卡背 → 翻回白底普通牌的序列。
- **统一桌面卡牌变形保真**（`cardMutations`：`换血` / `传承` / `众魂` / `7的赠物` 等）：引擎通过 `BlessingEffects._diffHandMutations` 在 `TriggerEvent.cardMutations` 记录桌面手牌变更前后快照（同步接入 `EngineJson`）；`TabletopBoard` 在事件播到前通过统一 `visualCardOverrides` 维持变更前牌面（兼容前置发牌飞行、黄金/王国消耗及链式变形），播到该事件时在 `eventHoldMs` 节拍内执行微抬正面横翻与正读语义角标（附术变化复用 `ChangeGlyphIcon` 官方剪影图标）。
- **火种抽牌升阶传递与轮末冷却统一两段式编排**：
  - **抽牌升阶传递（`EmberRules.resolveAfterBustCheck`）**：在扣上限消耗翻面与三层防爆/爆牌结算完成后，未爆且触发 `1→2` / `2→3` 传出时，严格拆为先后两条独立事件——先发射 `$tier 阶火种拆解奖励`（金块与额外点数落地），再发射两段式传递事件（`MatchAnimationTimings.isEmberPassEvent`）；3 阶极限拆弹、炸膛与无目标熄灭维持单事件。
  - **统一节拍与角标防提前瞬移**：抽牌传递（`isEmberPassEvent`）与轮末冷却（`isEmberCoolingEvent`）合归 `MatchAnimationTimings.isEmberTransferEvent`，统一走两段节拍（Phase 1 轨迹/缩灭动画 `scaleMs(480, speed) + 30ms`，Phase 2 落点角标点亮与波纹 `scaleMs(260, speed)`）；`TabletopBoard.visualEmberTiersFor` 在前置事件与 Phase 1 期间保持轮末冷却原角标并隐藏所有未落地目标新角标（抽牌传递不复活原宿主已消耗的旧牌堆角标），进入 Phase 2 后切换落地。
- **体系大招横幅浮层（与牌桌零耦合）**：`UltimateVfxOverlay` + `ultimate_vfx_painters.dart` 独立挂载于 `MatchScreen` 牌桌外层 `Stack` 与 `CodexScreen` 图鉴预览层（不改动 `TabletopBoard` 几何），仅消费 `activePlaybackEvent` 与可选推导纯花色 `resolvedSuit`；当前覆盖 **8 个**大招并分 **3 档两段节拍**：
  - **终结技档**（三位魔王 / 7的解放 / 末位之金）：横幅 `1180ms + 30ms` + 表盘落地 `420ms`；
  - **同花快档**（“同化” / 未爆牌“集群”）：横幅 `960ms + 30ms` + 表盘落地 `420ms`；
  - **防爆逆转档**（暴君 / 7的挽歌 / 命结）：红灯截断横幅 `860ms + 30ms` + 表盘落地 `360ms`。
  - **新增体系大招 5 步改动清单（供后续扩展速查）**：
    1. **节拍与判定**：在 `lib/state/animation_timings.dart` 登记 `isUltimateBlessing` / `ultimateBannerBaseMsForEvent`（及 `isBreakerUltimateBlessing` 若属逆转档）；
    2. **联机服务端同步**：在纯 Dart `lib/multiplayer/server/room_actor.dart` 的 `_clientEventDurationMs` 镜像对应总时长（不引入 Flutter/`lib/state/` 依赖）；
    3. **音效与资产**：在 `lib/audio/sound_service.dart` 的 `GameSfx.forUltimateBlessing` 映射既有或新合成的离线 `assets/audio/ultimate_*.wav`；
    4. **矢量阵纹与横幅**：在 `lib/ui/widgets/ultimate_vfx_painters.dart` 新增 `UltimateVfxKind` 枚举与绘制分支，在 `lib/ui/widgets/ultimate_vfx_overlay.dart` 注册 `_UltimateSpec`、底栏公式与 `previewEventFor`（图鉴「动效」角标与试看会自动生效）；
    5. **回归与拍图验收**：更新 `test/ui/assets_integrity_test.dart`、`test/state/match_drivers_test.dart`、`test/ui/match_interaction_test.dart` 与 `test/ui/layout_screenshots_test.dart` 并检视实测截图。

## 4. 共享附术动画时钟

- `EnchantmentClockScope`（挂在 `lib/main.dart` 的 `MaterialApp.builder`）维护**唯一一个** 12 秒无缝循环的 `AnimationController`。
- 各附术卡面通过 `attach()` / `detach()` 引用计数接入；当屏幕无附术卡牌时时钟自动停止，避免无谓重绘。
- 4 种附术动效均取 12 秒周期的整数倍频率（当前统一为 `phase * 3.0`，即 4 秒周期），确保首尾无缝衔接。

## 5. 对局动画速率与安全余量

- **双轨解耦与联机房主统控**：`fastAi` 仅作用于单机 3 处纯 AI 思考/后台购物停顿（`resolvingStep` AI 盘中交互 `60/240ms`、`stepDecision` AI 决策 `60/240/420ms`、`shop` 后台购物 `30/140ms`）；全员（含人类与 AI）发牌、指针、附术翻面、删牌、事件停留与牌桌微动画统一由 `animationSpeed` 驱动，不再区分 `isHuman` 停留差异。联机模式下 `animationSpeed` 由房主在房间大厅通过 `RoomConfig.animationSpeed` 统一设定，同步缩放服务端步进节拍与全员客户端播放速率，局内设置页对该项与单机专属 AI 设置锁定只读。
- **固定安全余量铁律**：控制器等待 UI 动画的时长统一定义为 `scaleMs(uiAnimBaseMs, speed) + fixedMarginMs`（发牌飞行 / 附术消耗翻面 / 牌面变形 / 连续删牌 / 大招横幅 / 盲盒逐席翻牌 / 火种传递与冷却 `+30ms`，指针转向 `+20ms`），固定余量**不参与**倍速除法缩放，确保 `2x` 下不会截断动画。
- **原速边界**：`EnchantmentClockScope`（12s 附术环境光）、`HomeScreen` 轮盘与 `EndfieldButton` 按压反馈不接入对局倍速。
