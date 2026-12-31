import 'dart:async';
import 'dart:collection';
import 'dart:math';

import '../../engine/ai/ai_strategy.dart';
import '../../engine/config/game_balance_config.dart';
import '../../engine/game_actions.dart';
import '../../engine/game_engine.dart';
import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/round_modifier_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../engine/projection/state_projector.dart';
import '../models/room_models.dart';
import '../protocol/mp_messages.dart';

/// Server-side pacing & timeout scaling configuration.
/// Tests can lower intervals and [timeoutScale] to verify full matches & timeouts in milliseconds.
class RoomTimingConfig {
  const RoomTimingConfig({
    this.dealStepIntervalMs = 520,
    this.extraEventBeatMs = 450,
    this.settleStepIntervalMs = 620,
    this.settlementFinalBeatMs = 500,
    this.roundStartBannerBeatMs = 1200,
    this.aiDecisionDelayMs = 260,
    this.aiInteractionDelayMs = 240,
    this.aiShopStepDelayMs = 120,
    this.timeoutScale = 1.0,
    this.useAccurateEventPlayback = true,
  });

  static const RoomTimingConfig standard = RoomTimingConfig();

  static const RoomTimingConfig fastTest = RoomTimingConfig(
    dealStepIntervalMs: 12,
    extraEventBeatMs: 6,
    settleStepIntervalMs: 12,
    settlementFinalBeatMs: 12,
    roundStartBannerBeatMs: 0,
    aiDecisionDelayMs: 10,
    aiInteractionDelayMs: 10,
    aiShopStepDelayMs: 8,
    timeoutScale: 0.015,
    useAccurateEventPlayback: false,
  );

  final int dealStepIntervalMs;
  final int extraEventBeatMs;
  final int settleStepIntervalMs;
  final int settlementFinalBeatMs;

  /// Fixed 1x-compatible beat added before the first deal of each new round so
  /// all connected clients can display the round-start banner cleanly.
  final int roundStartBannerBeatMs;

  final int aiDecisionDelayMs;
  final int aiInteractionDelayMs;
  final int aiShopStepDelayMs;

  /// Multiplier applied to [TurnTimerPreset] seconds (1.0 in production).
  final double timeoutScale;

  /// When true (production), server pacing mirrors exact per-event client
  /// animation durations so blessing-heavy draws never outrun client playback.
  final bool useAccurateEventPlayback;

  Duration scaleTimeoutSeconds(int seconds) {
    final ms = max(30, (seconds * 1000 * timeoutScale).round());
    return Duration(milliseconds: ms);
  }
}

typedef RoomMessageSender = void Function(
  String playerId,
  ServerMessage message,
);

/// Pure Dart authoritative room state machine driving lobby, match lifecycle,
/// server-paced reveals/settlements, soft countdowns, reconnects, and rematches.
class RoomActor {
  RoomActor({
    required this.roomCode,
    required String hostPlayerId,
    required String hostNickname,
    required this._config,
    required this._sendToPlayer,
    this.allowHostTransfer = true,
    this.timing = RoomTimingConfig.standard,
    this.seedGenerator,
    DateTime Function()? clock,
  }) : _hostPlayerId = hostPlayerId,
       _clock = clock ?? DateTime.now {
    _seats = [
      RoomSeat(
        seatIndex: 0,
        seatType: SeatType.human,
        name: hostNickname,
        playerId: hostPlayerId,
        ready: true,
        isHost: true,
        presence: SeatPresence.online,
      ),
      for (int i = 1; i < 4; i++) _aiSeat(i),
    ];
  }

  static const List<String> _defaultAiNames = [
    '塞什卡信使',
    '卡兹戴尔巫师',
    '佩丽卡助手',
    '罗德岛书记',
  ];

  static const int _maxProcessedActionsPerPlayer = 64;

  final String roomCode;
  final bool allowHostTransfer;
  final RoomTimingConfig timing;
  final int? Function()? seedGenerator;
  final RoomMessageSender _sendToPlayer;
  final DateTime Function() _clock;

  RoomPhase _phase = RoomPhase.lobby;
  String _hostPlayerId;
  RoomConfig _config;
  late List<RoomSeat> _seats;

  GameEngine? _engine;
  int _seq = 0;
  bool _disposed = false;

  Timer? _pumpTimer;
  Timer? _phaseTimer;
  String? _activeDeadlineKey;
  int? _phaseDeadlineMs;

  final Map<String, Queue<String>> _processedActionIds = {};

  RoomPhase get phase => _phase;
  String get hostPlayerId => _hostPlayerId;
  bool get isEmpty => _seats.every((s) => !s.isHuman);
  bool get hasAnyOnlineHuman =>
      _seats.any((s) => s.isHuman && s.presence == SeatPresence.online);

  Iterable<String> get humanPlayerIds =>
      _seats.where((s) => s.isHuman).map((s) => s.playerId!);

  RoomSeat _aiSeat(int index) => RoomSeat(
    seatIndex: index,
    seatType: SeatType.ai,
    name: _defaultAiNames[index % _defaultAiNames.length],
    ready: true,
  );

  RoomSnapshot buildSnapshot() => RoomSnapshot(
    roomCode: roomCode,
    phase: _phase,
    hostPlayerId: _hostPlayerId,
    config: _config,
    seats: List<RoomSeat>.unmodifiable(_seats),
    matchSeq: _engine == null ? null : _seq,
  );

  Map<String, SeatPresence> _buildSeatPresenceMap() {
    final engine = _engine;
    if (engine == null) {
      return {
        for (final s in _seats)
          if (s.playerId != null) s.playerId!: s.presence,
      };
    }
    final map = <String, SeatPresence>{};
    for (int i = 0; i < engine.state.players.length; i++) {
      final p = engine.state.players[i];
      final roomSeat = i < _seats.length ? _seats[i] : null;
      map[p.id] = (roomSeat != null && roomSeat.playerId == p.id)
          ? roomSeat.presence
          : SeatPresence.online;
    }
    return Map<String, SeatPresence>.unmodifiable(map);
  }

  // ===========================================================================
  // Lobby & Membership Management
  // ===========================================================================

  /// Joins [playerId] into an empty seat or resumes an existing seat if reconnecting.
  /// Returns an error message on failure, or null on success.
  String? joinOrReconnect({
    required String playerId,
    required String nickname,
  }) {
    if (_disposed) return '房间已关闭';

    final existingIdx = _seats.indexWhere((s) => s.playerId == playerId);
    if (existingIdx >= 0) {
      final existing = _seats[existingIdx];
      _seats[existingIdx] = existing.copyWith(
        name: _phase == RoomPhase.lobby ? nickname : existing.name,
        presence: SeatPresence.online,
      );
      _broadcastRoomSnapshot();
      if (_engine != null) {
        _syncPhaseDeadline(broadcastOnChange: false);
        _sendMatchUpdateToPlayer(playerId, events: const []);
        _broadcastPresenceRefresh(excludePlayerId: playerId);
      }
      return null;
    }

    if (_phase != RoomPhase.lobby) {
      return '对局已经开始，无法中途加入';
    }

    final openIdx = _seats.indexWhere((s) => !s.isHuman);
    if (openIdx < 0) {
      return '房间已满（4/4）';
    }

    _seats[openIdx] = RoomSeat(
      seatIndex: openIdx,
      seatType: SeatType.human,
      name: nickname,
      playerId: playerId,
      ready: false,
      isHost: false,
      presence: SeatPresence.online,
    );
    _broadcastRoomSnapshot();
    return null;
  }

  /// Voluntary leave from lobby or match.
  /// Returns true if the room became empty and should be cleaned up.
  bool leavePlayer(String playerId) {
    final idx = _seats.indexWhere((s) => s.playerId == playerId);
    if (idx < 0) return isEmpty;

    if (_phase == RoomPhase.lobby) {
      final wasHost = _seats[idx].isHost;
      _seats[idx] = _aiSeat(idx);
      if (wasHost) {
        _transferHostIfPossible();
      }
      if (!isEmpty) {
        _broadcastRoomSnapshot();
      }
      return isEmpty;
    }

    // Voluntary leave during inMatch: permanently hand the seat over to AI so
    // remaining players never wait on timeouts for a player who explicitly quit!
    if (_phase == RoomPhase.inMatch) {
      final departing = _seats[idx];
      final aiName = '${departing.name}[AI]';
      final wasHost = departing.isHost;
      _seats[idx] = RoomSeat(
        seatIndex: idx,
        seatType: SeatType.ai,
        name: aiName,
        ready: true,
        isHost: false,
        presence: SeatPresence.online,
      );
      if (wasHost && allowHostTransfer) {
        _transferHostIfPossible();
      }
      if (isEmpty) {
        return true;
      }
      _broadcastRoomSnapshot();
      if (_engine != null) {
        _dispatchAuthoritative(
          ConvertSeatToAiAction(playerId: playerId, aiName: aiName),
        );
      }
      return false;
    }

    // During postMatch: remove leaving human from lobby seat cleanly.
    final wasHost = _seats[idx].isHost;
    _seats[idx] = _aiSeat(idx);
    if (wasHost && allowHostTransfer) {
      _transferHostIfPossible();
    }
    if (!isEmpty) {
      _broadcastRoomSnapshot();
    }
    return isEmpty;
  }

  /// Socket disconnect handler.
  /// In lobby: frees the seat cleanly. In match/postMatch: preserves seat for seamless reconnect.
  bool onPlayerDisconnected(String playerId) {
    final idx = _seats.indexWhere((s) => s.playerId == playerId);
    if (idx < 0) return isEmpty;

    if (_phase == RoomPhase.lobby) {
      return leavePlayer(playerId);
    }

    _seats[idx] = _seats[idx].copyWith(presence: SeatPresence.offline);
    if (_seats[idx].isHost && allowHostTransfer) {
      _transferHostIfPossible();
    }
    _broadcastRoomSnapshot();
    if (_engine != null) {
      _syncPhaseDeadline(broadcastOnChange: false);
      _broadcastPresenceRefresh();
    }
    return false;
  }

  String? setReady(String playerId, {required bool ready}) {
    if (_phase != RoomPhase.lobby) return '当前不在房间准备阶段';
    final idx = _seats.indexWhere((s) => s.playerId == playerId);
    if (idx < 0) return '你不在此房间中';
    if (_seats[idx].isHost) return null; // Host is always ready
    _seats[idx] = _seats[idx].copyWith(ready: ready);
    _broadcastRoomSnapshot();
    return null;
  }

  String? updateConfig(String playerId, RoomConfig nextConfig) {
    if (_phase != RoomPhase.lobby) return '仅可在房间大厅修改规则';
    if (playerId != _hostPlayerId) return '仅房主可修改房间配置';
    _config = nextConfig;
    _broadcastRoomSnapshot();
    return null;
  }

  /// Host kicks another human from lobby seat. Returns kicked playerId if successful.
  ({String? kickedPlayerId, String? error}) kickSeat(
    String requesterId,
    int seatIndex,
  ) {
    if (_phase != RoomPhase.lobby) {
      return (kickedPlayerId: null, error: '仅可在房间大厅移出玩家');
    }
    if (requesterId != _hostPlayerId) {
      return (kickedPlayerId: null, error: '仅房主可移出玩家');
    }
    if (seatIndex < 0 || seatIndex >= _seats.length) {
      return (kickedPlayerId: null, error: '无效席位');
    }
    final target = _seats[seatIndex];
    if (!target.isHuman || target.isHost) {
      return (kickedPlayerId: null, error: '无法移出该席位');
    }
    final kickedId = target.playerId!;
    _seats[seatIndex] = _aiSeat(seatIndex);
    _broadcastRoomSnapshot();
    return (kickedPlayerId: kickedId, error: null);
  }

  String? startMatch(String requesterId) {
    if (_phase != RoomPhase.lobby) return '对局已经在进行中';
    if (requesterId != _hostPlayerId) return '仅房主可开始对局';
    final snap = buildSnapshot();
    if (!snap.allNonHostHumansReady) {
      return '仍有玩家尚未准备';
    }

    _cancelAllTimers();
    _processedActionIds.clear();
    _seq = 0;

    final seatSetups = <SeatSetup>[
      for (int i = 0; i < 4; i++)
        _seats[i].isHuman
            ? SeatSetup(
                id: _seats[i].playerId!,
                name: _seats[i].name,
                seatType: SeatType.human,
              )
            : SeatSetup(
                id: 'ai_$i',
                name: _seats[i].name,
                seatType: SeatType.ai,
              ),
    ];

    _engine = GameEngine(
      config: _config.toGameBalanceConfig(),
      aiDifficulty: _config.aiDifficulty,
      seats: seatSetups,
      seed: seedGenerator?.call(),
    );
    _phase = RoomPhase.inMatch;

    final initialEvents = _engine!.state.lastDispatchEvents;
    _seq++;
    _broadcastRoomSnapshot();
    _syncPhaseDeadline(broadcastOnChange: false);
    _broadcastMatchUpdate(events: initialEvents);
    _scheduleServerPump(
      lastEvents: initialEvents,
      extraDelayMs: timing.roundStartBannerBeatMs,
    );
    return null;
  }

  /// Host returns everyone to the same lobby for a rematch after matchOver.
  String? returnToLobby(String requesterId) {
    if (_phase != RoomPhase.postMatch) return '当前对局尚未结束';
    if (requesterId != _hostPlayerId) return '仅房主可发起返回房间';

    _cancelAllTimers();
    _engine = null;
    _seq = 0;
    _processedActionIds.clear();
    _phase = RoomPhase.lobby;

    // Remove offline players who left during the match; keep all online humans seated.
    for (int i = 0; i < _seats.length; i++) {
      final seat = _seats[i];
      if (!seat.isHuman) continue;
      if (seat.presence == SeatPresence.offline) {
        _seats[i] = _aiSeat(i);
      } else {
        _seats[i] = seat.copyWith(ready: seat.isHost);
      }
    }
    if (_seats.every((s) => s.playerId != _hostPlayerId)) {
      _transferHostIfPossible();
    }

    _broadcastRoomSnapshot();
    return null;
  }

  // ===========================================================================
  // Client Action Handling
  // ===========================================================================

  void handleClientAction({
    required String senderPlayerId,
    required String actionId,
    required GameAction action,
  }) {
    if (_disposed) return;
    final engine = _engine;
    if (engine == null || _phase != RoomPhase.inMatch) {
      _sendToPlayer(
        senderPlayerId,
        ActionRejectedServerMessage(actionId: actionId, reason: '当前不在对局中'),
      );
      return;
    }

    // 1. Idempotency check
    final history = _processedActionIds.putIfAbsent(
      senderPlayerId,
      Queue<String>.new,
    );
    if (history.contains(actionId)) {
      return;
    }

    // 2. Reject system-only / forged actions
    if (action is AdvanceStepRevealAction ||
        action is AdvanceSettlementStepAction ||
        action is ConvertSeatToAiAction) {
      _sendToPlayer(
        senderPlayerId,
        ActionRejectedServerMessage(
          actionId: actionId,
          reason: '不允许客户端直接触发系统步进命令',
        ),
      );
      return;
    }
    if (action is ProceedFromSettlementAction && action.force) {
      _sendToPlayer(
        senderPlayerId,
        ActionRejectedServerMessage(
          actionId: actionId,
          reason: '不允许客户端强制跳过结算等待',
        ),
      );
      return;
    }
    if (action.playerId != senderPlayerId) {
      _sendToPlayer(
        senderPlayerId,
        ActionRejectedServerMessage(actionId: actionId, reason: '操作玩家身份不匹配'),
      );
      return;
    }
    final seatExists = _seats.any((s) => s.playerId == senderPlayerId);
    if (!seatExists) {
      _sendToPlayer(
        senderPlayerId,
        ActionRejectedServerMessage(actionId: actionId, reason: '你不在此对局席位中'),
      );
      return;
    }

    // Record actionId before dispatch
    history.addLast(actionId);
    while (history.length > _maxProcessedActionsPerPlayer) {
      history.removeFirst();
    }

    _dispatchAuthoritative(action);
  }

  void _dispatchAuthoritative(GameAction action) {
    final engine = _engine;
    if (engine == null || _disposed) return;

    final prevRound = engine.state.roundNumber;
    final nextState = engine.dispatch(action);
    final events = nextState.lastDispatchEvents;
    _seq++;

    if (nextState.phase == GamePhase.matchOver && _phase == RoomPhase.inMatch) {
      _phase = RoomPhase.postMatch;
      _cancelAllTimers();
      _broadcastRoomSnapshot();
      _broadcastMatchUpdate(events: events);
      return;
    }

    final enteredNewRound =
        nextState.roundNumber > prevRound &&
        nextState.phase == GamePhase.resolvingStep &&
        nextState.stepNumber == 1;
    _syncPhaseDeadline(broadcastOnChange: false);
    _broadcastMatchUpdate(events: events);
    _scheduleServerPump(
      lastEvents: events,
      extraDelayMs: enteredNewRound ? timing.roundStartBannerBeatMs : 0,
    );
  }

  // ===========================================================================
  // Server-Authoritative Pump (Deal Queue, Settlement Queue, AI Seats)
  // ===========================================================================

  int _scaleBeatMs(int baseMs) =>
      max(8, (baseMs / _config.animationSpeed.multiplier).round());

  /// Mirrors `MatchAnimationTimings.eventDurationMs` for a given [speed] so
  /// server step pacing stays synchronized with client playback even when many
  /// blessings chain together.
  static int clientEventDurationMsForSpeed(
    TriggerEvent ev,
    AnimationSpeed speed,
  ) {
    int scaleBeat(int baseMs) => max(8, (baseMs / speed.multiplier).round());
    final hasDialDelta = ev.seatDeltas.any(
      (d) =>
          d.resolvedScoreBadge != null ||
          d.resolvedLimitBadge != null ||
          d.resolvedExtraBadge != null,
    );
    if (ev.blessingId == BlessingId.sanWeiMoWang ||
        ev.blessingId == BlessingId.qiDeJieFang ||
        ev.blessingId == BlessingId.moWeiZhiJin) {
      return scaleBeat(1180) + 30 + scaleBeat(420);
    }
    if (ev.blessingId == BlessingId.tongHua ||
        (ev.blessingId == BlessingId.jiQun &&
            ev.effects.any((e) => e.icon == TriggerEffectIcon.extraUp))) {
      return scaleBeat(960) + 30 + scaleBeat(420);
    }
    if (ev.blessingId == BlessingId.baoJun ||
        ev.blessingId == BlessingId.qiDeWanGe ||
        ev.blessingId == BlessingId.mingJie) {
      return scaleBeat(860) + 30 + scaleBeat(360);
    }
    if (ev.timing == TriggerTiming.settlement &&
        ev.modifierId == RoundModifierId.blindBoxTable) {
      return scaleBeat(520) + 30 + scaleBeat(320);
    }
    if (ev.enchantment == CardEnchantment.ember &&
        ev.emberCoolingFromPlayerId != null &&
        (ev.timing == TriggerTiming.settlement ||
            (ev.timing == TriggerTiming.drawEffect &&
                ev.emberCoolingToPlayerId != null))) {
      return scaleBeat(480) + 30 + scaleBeat(260);
    }
    if (ev.subjectCardId != null &&
        (ev.enchantment == CardEnchantment.gold ||
            ev.enchantment == CardEnchantment.kingdom ||
            ev.enchantment == CardEnchantment.ember)) {
      return scaleBeat(960) + 30 + (hasDialDelta ? scaleBeat(300) : 0);
    }
    if (ev.discardedCard != null) {
      return scaleBeat(520) + 30;
    }
    if (ev.removedCardIds.isNotEmpty) {
      final count = max(1, ev.removedCardIds.length);
      return scaleBeat(440) +
          (count - 1) * scaleBeat(170) +
          30 +
          (hasDialDelta ? scaleBeat(320) : 0);
    }
    if (ev.cardMutations.isNotEmpty && hasDialDelta) {
      return scaleBeat(600) + 30 + scaleBeat(300);
    }
    return switch (ev.timing) {
      TriggerTiming.cardDraw => scaleBeat(270) + 30,
      TriggerTiming.bustPrevention => scaleBeat(820),
      TriggerTiming.bust => scaleBeat(640),
      TriggerTiming.roundStart ||
      TriggerTiming.drawEffect ||
      TriggerTiming.settlement ||
      TriggerTiming.shop => scaleBeat(660),
    };
  }

  /// Mirrors `MatchAnimationTimings.eventDurationMs` using this room's speed.
  int _clientEventDurationMs(TriggerEvent ev) =>
      clientEventDurationMsForSpeed(ev, _config.animationSpeed);

  int _delayForStep({
    required int baseMs,
    required List<TriggerEvent> lastEvents,
    int postBatchBreathMs = 140,
  }) {
    final scaledBase = _scaleBeatMs(baseMs);
    if (lastEvents.isEmpty) return scaledBase;
    if (!timing.useAccurateEventPlayback) {
      final extra = lastEvents.length > 1
          ? (lastEvents.length - 1) * _scaleBeatMs(timing.extraEventBeatMs)
          : 0;
      return scaledBase + extra;
    }
    int batchMs = 0;
    for (final ev in lastEvents) {
      batchMs += _clientEventDurationMs(ev);
    }
    return max(scaledBase, batchMs + _scaleBeatMs(postBatchBreathMs));
  }

  void _scheduleServerPump({
    List<TriggerEvent> lastEvents = const [],
    int extraDelayMs = 0,
  }) {
    _pumpTimer?.cancel();
    _pumpTimer = null;
    if (_disposed || _phase != RoomPhase.inMatch) return;
    final engine = _engine;
    if (engine == null) return;

    final s = engine.state;

    switch (s.phase) {
      case GamePhase.resolvingStep:
        final aiPending = s.alivePlayers.where(
          (p) => p.seatType == SeatType.ai && p.hasPendingInteraction,
        );
        if (aiPending.isNotEmpty) {
          _pumpTimer = Timer(
            Duration(
              milliseconds:
                  _delayForStep(
                    baseMs: timing.aiInteractionDelayMs,
                    lastEvents: lastEvents,
                    postBatchBreathMs: 100,
                  ) +
                  extraDelayMs,
            ),
            () {
              final cur = _engine;
              if (cur == null ||
                  _disposed ||
                  cur.state.phase != GamePhase.resolvingStep) {
                return;
              }
              final pending = cur.state.alivePlayers.where(
                (p) => p.seatType == SeatType.ai && p.hasPendingInteraction,
              );
              if (pending.isEmpty) return;
              _dispatchAuthoritative(
                AiStrategy.resolvePendingInteraction(
                  state: cur.state,
                  ai: pending.first,
                  rng: cur.rng,
                ),
              );
            },
          );
          return;
        }

        // Wait while any human resolves 回溯 or 入伍检查
        final humanPending = s.players.any(
          (p) => p.seatType == SeatType.human && p.hasPendingInteraction,
        );
        if (humanPending) return;

        if (s.revealDrawQueue.isNotEmpty) {
          _pumpTimer = Timer(
            Duration(
              milliseconds:
                  _delayForStep(
                    baseMs: timing.dealStepIntervalMs,
                    lastEvents: lastEvents,
                    postBatchBreathMs: 140,
                  ) +
                  extraDelayMs,
            ),
            () {
              final cur = _engine;
              if (cur == null ||
                  _disposed ||
                  cur.state.phase != GamePhase.resolvingStep) {
                return;
              }
              if (cur.state.players.any(
                (p) => p.seatType == SeatType.human && p.hasPendingInteraction,
              )) {
                return;
              }
              if (cur.state.revealDrawQueue.isEmpty) return;
              _dispatchAuthoritative(const AdvanceStepRevealAction());
            },
          );
        }
        return;

      case GamePhase.settlingEffects:
        final delayMs = _delayForStep(
          baseMs: s.settleQueue.isNotEmpty
              ? timing.settleStepIntervalMs
              : timing.settlementFinalBeatMs,
          lastEvents: lastEvents,
          postBatchBreathMs: 120,
        );
        _pumpTimer = Timer(Duration(milliseconds: delayMs), () {
          final cur = _engine;
          if (cur == null ||
              _disposed ||
              cur.state.phase != GamePhase.settlingEffects) {
            return;
          }
          _dispatchAuthoritative(const AdvanceSettlementStepAction());
        });
        return;

      case GamePhase.stepDecision:
        final undecidedAis = s.alivePlayers.where(
          (p) =>
              p.seatType == SeatType.ai &&
              !p.stood &&
              !p.busted &&
              p.stepDecision == StepDecision.none,
        );
        if (undecidedAis.isNotEmpty) {
          final targetId = undecidedAis.first.id;
          _pumpTimer = Timer(
            Duration(milliseconds: timing.aiDecisionDelayMs),
            () {
              final cur = _engine;
              if (cur == null ||
                  _disposed ||
                  cur.state.phase != GamePhase.stepDecision) {
                return;
              }
              final ai = cur.state.playerById(targetId);
              if (!ai.isAlive ||
                  ai.stood ||
                  ai.busted ||
                  ai.stepDecision != StepDecision.none) {
                _scheduleServerPump();
                return;
              }
              _dispatchAuthoritative(
                AiStrategy.decideStepAction(
                  state: cur.state,
                  ai: ai,
                  rng: cur.rng,
                ),
              );
            },
          );
        }
        return;

      case GamePhase.shop:
        final activeAis = s.alivePlayers.where(
          (p) =>
              p.seatType == SeatType.ai &&
              (p.hasPendingInteraction || !(p.shopState?.ready ?? true)),
        );
        if (activeAis.isNotEmpty) {
          final targetId = activeAis.first.id;
          _pumpTimer = Timer(
            Duration(milliseconds: timing.aiShopStepDelayMs),
            () {
              final cur = _engine;
              if (cur == null ||
                  _disposed ||
                  cur.state.phase != GamePhase.shop) {
                return;
              }
              final ai = cur.state.playerById(targetId);
              if (!ai.isAlive ||
                  (!ai.hasPendingInteraction &&
                      (ai.shopState?.ready ?? true))) {
                _scheduleServerPump();
                return;
              }
              _dispatchAuthoritative(
                AiStrategy.decideShopAction(
                  state: cur.state,
                  ai: ai,
                  rng: cur.rng,
                ),
              );
            },
          );
        }
        return;

      case GamePhase.roundSettlement:
      case GamePhase.matchOver:
        return;
    }
  }

  // ===========================================================================
  // Soft Countdown & Offline Anti-Deadlock Fallback
  // ===========================================================================

  bool _isPlayerOffline(String playerId) {
    for (final s in _seats) {
      if (s.playerId == playerId) {
        return s.presence == SeatPresence.offline;
      }
    }
    return false;
  }

  ({String? key, int? seconds}) _computeDesiredDeadline(GameState s) {
    final preset = s.config.timerPreset;

    switch (s.phase) {
      case GamePhase.resolvingStep:
        final pendingHumans = s.players
            .where(
              (p) => p.seatType == SeatType.human && p.hasPendingInteraction,
            )
            .toList();
        if (pendingHumans.isEmpty) return (key: null, seconds: null);
        final blocker = pendingHumans.first;
        final offline = _isPlayerOffline(blocker.id);
        final sec = offline
            ? (preset.interactionSeconds == null
                  ? preset.disconnectGraceSeconds
                  : min(
                      preset.interactionSeconds!,
                      preset.disconnectGraceSeconds,
                    ))
            : preset.interactionSeconds;
        if (sec == null) return (key: null, seconds: null);
        final interId = blocker.currentInteraction!.id;
        return (
          key:
              'inter:${s.roundNumber}:${s.stepNumber}:$interId:${offline ? 'dc' : 'on'}',
          seconds: sec,
        );

      case GamePhase.stepDecision:
        final undecidedHumans = s.alivePlayers
            .where(
              (p) =>
                  p.seatType == SeatType.human &&
                  !p.stood &&
                  !p.busted &&
                  p.stepDecision == StepDecision.none,
            )
            .toList();
        if (undecidedHumans.isEmpty) return (key: null, seconds: null);
        final allBlockersOffline = undecidedHumans.every(
          (p) => _isPlayerOffline(p.id),
        );
        final sec = allBlockersOffline
            ? (preset.decisionSeconds == null
                  ? preset.disconnectGraceSeconds
                  : min(preset.decisionSeconds!, preset.disconnectGraceSeconds))
            : preset.decisionSeconds;
        if (sec == null) return (key: null, seconds: null);
        return (
          key:
              'dec:${s.roundNumber}:${s.stepNumber}:${allBlockersOffline ? 'dc' : 'on'}',
          seconds: sec,
        );

      case GamePhase.roundSettlement:
        final alivePendingHumans = s.players
            .where(
              (p) =>
                  p.seatType == SeatType.human &&
                  p.isAlive &&
                  !s.settlementReadyPlayerIds.contains(p.id),
            )
            .toList();
        final anyOnlineHuman = _seats.any(
          (seat) => seat.isHuman && seat.presence == SeatPresence.online,
        );
        if (alivePendingHumans.isEmpty && !anyOnlineHuman) {
          return (key: null, seconds: null);
        }
        final allBlockersOffline =
            alivePendingHumans.isNotEmpty &&
            alivePendingHumans.every((p) => _isPlayerOffline(p.id));
        final sec = allBlockersOffline
            ? (preset.settlementSeconds == null
                  ? preset.disconnectGraceSeconds
                  : min(
                      preset.settlementSeconds!,
                      preset.disconnectGraceSeconds,
                    ))
            : (preset.settlementSeconds ??
                  (alivePendingHumans.isEmpty ? 5 : null));
        if (sec == null) return (key: null, seconds: null);
        return (
          key: 'settle:${s.roundNumber}:${allBlockersOffline ? 'dc' : 'on'}',
          seconds: sec,
        );

      case GamePhase.shop:
        final pendingHumans = s.alivePlayers
            .where(
              (p) =>
                  p.seatType == SeatType.human &&
                  (p.hasPendingInteraction || !(p.shopState?.ready ?? true)),
            )
            .toList();
        if (pendingHumans.isEmpty) return (key: null, seconds: null);
        final allBlockersOffline = pendingHumans.every(
          (p) => _isPlayerOffline(p.id),
        );
        final sec = allBlockersOffline
            ? (preset.shopSeconds == null
                  ? preset.disconnectGraceSeconds
                  : min(preset.shopSeconds!, preset.disconnectGraceSeconds))
            : preset.shopSeconds;
        if (sec == null) return (key: null, seconds: null);
        return (
          key: 'shop:${s.roundNumber}:${allBlockersOffline ? 'dc' : 'on'}',
          seconds: sec,
        );

      case GamePhase.settlingEffects:
      case GamePhase.matchOver:
        return (key: null, seconds: null);
    }
  }

  void _syncPhaseDeadline({required bool broadcastOnChange}) {
    final engine = _engine;
    if (engine == null || _phase != RoomPhase.inMatch) {
      _phaseTimer?.cancel();
      _phaseTimer = null;
      _activeDeadlineKey = null;
      _phaseDeadlineMs = null;
      return;
    }

    final desired = _computeDesiredDeadline(engine.state);
    if (desired.key == _activeDeadlineKey) return;

    _phaseTimer?.cancel();
    _phaseTimer = null;
    _activeDeadlineKey = desired.key;

    if (desired.key == null || desired.seconds == null) {
      _phaseDeadlineMs = null;
    } else {
      final duration = timing.scaleTimeoutSeconds(desired.seconds!);
      _phaseDeadlineMs = _clock().add(duration).millisecondsSinceEpoch;
      final capturedKey = desired.key!;
      _phaseTimer = Timer(duration, () {
        if (_disposed || _activeDeadlineKey != capturedKey) return;
        _onPhaseTimeout();
      });
    }

    if (broadcastOnChange) {
      _broadcastPresenceRefresh();
    }
  }

  /// Non-destructive timeout fallback (never spends player gold or modifies deck).
  void _onPhaseTimeout() {
    final engine = _engine;
    if (engine == null || _disposed || _phase != RoomPhase.inMatch) return;

    _phaseTimer = null;
    _activeDeadlineKey = null;
    _phaseDeadlineMs = null;

    final s = engine.state;
    switch (s.phase) {
      case GamePhase.resolvingStep:
        for (final p in s.players) {
          if (p.seatType != SeatType.human || !p.hasPendingInteraction) {
            continue;
          }
          final inter = p.currentInteraction!;
          switch (inter.kind) {
            case PendingInteractionKind.retrospectDiscard:
              _dispatchAuthoritative(
                ResolveRetrospectAction(playerId: p.id, discard: false),
              );
              return;
            case PendingInteractionKind.enlistmentInspect:
              if (inter.cardCandidates.isNotEmpty) {
                _dispatchAuthoritative(
                  ResolveEnlistmentAction(
                    playerId: p.id,
                    chosenCardId: inter.cardCandidates.first.id,
                  ),
                );
                return;
              }
            case PendingInteractionKind.chooseBlessingSuit:
              _dispatchAuthoritative(
                ResolveBlessingSuitAction(playerId: p.id, suit: CardSuit.spade),
              );
              return;
            case PendingInteractionKind.choosePackCard:
              _dispatchAuthoritative(ResolvePackCardAction(playerId: p.id));
              return;
            case PendingInteractionKind.chooseChangeCardAndEffect:
              _dispatchAuthoritative(
                ResolveChangeAction(playerId: p.id, skip: true),
              );
              return;
          }
        }
        return;

      case GamePhase.stepDecision:
        final undecidedHumans = s.alivePlayers
            .where(
              (p) =>
                  p.seatType == SeatType.human &&
                  !p.stood &&
                  !p.busted &&
                  p.stepDecision == StepDecision.none,
            )
            .toList();
        for (final p in undecidedHumans) {
          if (_engine?.state.phase != GamePhase.stepDecision) break;
          _dispatchAuthoritative(StandAction(playerId: p.id));
        }
        return;

      case GamePhase.roundSettlement:
        _dispatchAuthoritative(
          const ProceedFromSettlementAction(playerId: 'system', force: true),
        );
        return;

      case GamePhase.shop:
        // Flush any remaining AI shopping so allReady can complete cleanly.
        int aiGuard = 0;
        while (_engine?.state.phase == GamePhase.shop && aiGuard < 100) {
          aiGuard++;
          final activeAi = _engine!.state.alivePlayers.where(
            (p) =>
                p.seatType == SeatType.ai &&
                (p.hasPendingInteraction || !(p.shopState?.ready ?? true)),
          );
          if (activeAi.isEmpty) break;
          _engine!.dispatch(
            AiStrategy.decideShopAction(
              state: _engine!.state,
              ai: activeAi.first,
              rng: _engine!.rng,
            ),
          );
        }

        final unreadyHumans = _engine!.state.alivePlayers
            .where(
              (p) =>
                  p.seatType == SeatType.human &&
                  (p.hasPendingInteraction || !(p.shopState?.ready ?? true)),
            )
            .toList();

        for (final h in unreadyHumans) {
          if (_engine?.state.phase != GamePhase.shop) break;
          // Resolve any dangling shop modal non-destructively (skip pack/change, default suit).
          int guard = 0;
          while (_engine!.state.phase == GamePhase.shop && guard < 10) {
            guard++;
            final cur = _engine!.state.playerById(h.id);
            final inter = cur.currentInteraction;
            if (inter == null) break;
            switch (inter.kind) {
              case PendingInteractionKind.choosePackCard:
                _engine!.dispatch(ResolvePackCardAction(playerId: h.id));
              case PendingInteractionKind.chooseChangeCardAndEffect:
                _engine!.dispatch(
                  ResolveChangeAction(playerId: h.id, skip: true),
                );
              case PendingInteractionKind.chooseBlessingSuit:
                _engine!.dispatch(
                  ResolveBlessingSuitAction(
                    playerId: h.id,
                    suit: CardSuit.spade,
                  ),
                );
              case PendingInteractionKind.retrospectDiscard:
                _engine!.dispatch(
                  ResolveRetrospectAction(playerId: h.id, discard: false),
                );
              case PendingInteractionKind.enlistmentInspect:
                if (inter.cardCandidates.isNotEmpty) {
                  _engine!.dispatch(
                    ResolveEnlistmentAction(
                      playerId: h.id,
                      chosenCardId: inter.cardCandidates.first.id,
                    ),
                  );
                }
            }
          }
          if (_engine!.state.phase == GamePhase.shop) {
            _dispatchAuthoritative(ShopReadyAction(playerId: h.id));
          }
        }
        return;

      case GamePhase.settlingEffects:
      case GamePhase.matchOver:
        return;
    }
  }

  // ===========================================================================
  // Broadcasting Helpers
  // ===========================================================================

  void _transferHostIfPossible() {
    for (int i = 0; i < _seats.length; i++) {
      _seats[i] = _seats[i].copyWith(isHost: false);
    }

    int nextHostIdx = _seats.indexWhere(
      (s) => s.isHuman && s.presence == SeatPresence.online,
    );
    if (nextHostIdx < 0) {
      nextHostIdx = _seats.indexWhere((s) => s.isHuman);
    }
    if (nextHostIdx >= 0) {
      final chosen = _seats[nextHostIdx];
      _hostPlayerId = chosen.playerId!;
      _seats[nextHostIdx] = chosen.copyWith(isHost: true, ready: true);
    }
  }

  void _broadcastRoomSnapshot() {
    final msg = RoomSnapshotServerMessage(room: buildSnapshot());
    for (final s in _seats) {
      if (s.isHuman && s.presence == SeatPresence.online) {
        _sendToPlayer(s.playerId!, msg);
      }
    }
  }

  void _broadcastMatchUpdate({required List<TriggerEvent> events}) {
    for (final s in _seats) {
      if (s.isHuman && s.presence == SeatPresence.online) {
        _sendMatchUpdateToPlayer(s.playerId!, events: events);
      }
    }
  }

  void _broadcastPresenceRefresh({String? excludePlayerId}) {
    for (final s in _seats) {
      if (s.isHuman &&
          s.presence == SeatPresence.online &&
          s.playerId != excludePlayerId) {
        _sendMatchUpdateToPlayer(s.playerId!, events: const []);
      }
    }
  }

  void _sendMatchUpdateToPlayer(
    String viewerId, {
    required List<TriggerEvent> events,
  }) {
    final engine = _engine;
    if (engine == null) return;
    final projected = StateProjector.projectForViewer(engine.state, viewerId);
    final projectedEvents = StateProjector.projectEventsForViewer(
      engine.state,
      events,
      viewerId,
    );
    _sendToPlayer(
      viewerId,
      MatchUpdateServerMessage(
        seq: _seq,
        state: projected,
        events: projectedEvents,
        phaseDeadlineMs: _phaseDeadlineMs,
        serverTimeMs: _clock().millisecondsSinceEpoch,
        seatPresence: _buildSeatPresenceMap(),
      ),
    );
  }

  void _cancelAllTimers() {
    _pumpTimer?.cancel();
    _pumpTimer = null;
    _phaseTimer?.cancel();
    _phaseTimer = null;
    _activeDeadlineKey = null;
    _phaseDeadlineMs = null;
  }

  void dispose() {
    _disposed = true;
    _cancelAllTimers();
    _engine = null;
  }
}
