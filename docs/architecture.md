# 架构与数据流

## 1. 分层边界

```text
UI (lib/ui/) ──调用方法──▶ MatchController (lib/state/) ──dispatch(GameAction)──▶ GameEngine (lib/engine/)
      ▲                            │                                                       │
      └──── watch GameState ◀──────┴── 逐条播放 TriggerEvent + SoundService/Haptics ◀──────┘
```

- **`lib/engine/`（纯 Dart，无 Flutter 依赖）**：通过密封类 `GameAction`（`lib/engine/game_actions.dart`）驱动 `GameEngine.dispatch()`，每次返回不可变的新 `GameState`，为未来联机/回放预留命令边界。
- **`lib/state/match_controller.dart`（Riverpod `Notifier`）**：持有单机 `GameEngine` 实例与 `_pendingEvents` 队列；`AppSettingsNotifier` 管理 AI 难度、震动、音效开关与极速 AI。
- **`lib/audio/sound_service.dart`**：封装 `audioplayers` 4 路 `PlayerMode.lowLatency` 轮询播放池（`assets/audio/*.wav`），叠加触发不互相吞音。

## 2. 回合与商店生命周期

- **第 1 回合自动发牌**：跳过决策阶段，按顺时针队列逐席通过 `AdvanceStepRevealAction` 发牌并转动中心指针；后续回合进入决策阶段。
- **结算逐席播放**：先进入 `GamePhase.settlingEffects`，按顺时针逐席执行 `AdvanceSettlementStepAction` 触发结算祝福，队列清空后再进入 `GamePhase.roundSettlement` 排行弹窗。
- **巫术商店**：支持购买、刷新、跨轮锁定与同时选效果+选牌的变化包（`ResolveChangeAction`）。人类玩家点「下一轮」前，控制器通过 `_flushAllAiShops` 自动结算未完成操作的 AI 商店。

## 3. `TriggerEvent` 顺序播放队列

- 引擎在一次 `dispatch()` 内将抽牌、附术消耗（`subjectCardId`）、删牌（`removedCardIds`）、防爆救援（如「暴君」）、爆牌、结算与商店触发按发生顺序写入 `GameState.lastDispatchEvents`（`lib/engine/models/game_state.dart`，事件定义见 `lib/engine/models/trigger_event.dart`）。
- 控制器在 `_playPendingEvents()` 中逐条消费队列，利用 `event.seatDeltas` 中的 `VisualSeatSnapshot` 暂存表盘视觉快照，配合 `activePlaybackEvent` 驱动右侧触发卡与表盘数值飘字，队列播完后恢复最新真实状态。
- **一次性附术消耗翻面**（黄金 / 王国）：抽牌时暂保留附术外观，播到带 `subjectCardId` 的消耗事件时再执行抬起 → 翻至附术卡背 → 翻回白底普通牌的序列。

## 4. 共享附术动画时钟

- `EnchantmentClockScope`（挂在 `lib/main.dart` 的 `MaterialApp.builder`）维护**唯一一个** 12 秒无缝循环的 `AnimationController`。
- 各附术卡面通过 `attach()` / `detach()` 引用计数接入；当屏幕无附术卡牌时时钟自动停止，避免无谓重绘。
- 4 种附术动效均取 12 秒周期的整数倍频率（当前统一为 `phase * 3.0`，即 4 秒周期），确保首尾无缝衔接。
