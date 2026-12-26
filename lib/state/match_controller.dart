import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_service.dart';
import '../engine/ai/ai_strategy.dart';
import '../engine/config/game_balance_config.dart';
import '../engine/game_actions.dart';
import '../engine/game_engine.dart';
import '../engine/models/blessing_model.dart';
import '../engine/models/card_model.dart';
import '../engine/models/game_state.dart';
import '../engine/models/player_model.dart';
import '../engine/models/trigger_event.dart';
import 'animation_timings.dart';
import 'match_view_state.dart';

class AppSettings {
  const AppSettings({
    this.matchRules = MatchRulesConfig.singlePlayerDefault,
    this.hapticsEnabled = true,
    this.sfxEnabled = true,
    this.fastAi = false,
    this.showDialHpBadge = false,
  });

  /// Shared match-level rules used for single-player matches.
  final MatchRulesConfig matchRules;

  /// Device-local preferences (never synced over multiplayer rooms).
  final bool hapticsEnabled;
  final bool sfxEnabled;
  final bool fastAi;
  final bool showDialHpBadge;

  AiDifficulty get aiDifficulty => matchRules.aiDifficulty;
  AnimationSpeed get animationSpeed => matchRules.animationSpeed;
  ArchetypeBoostPreset get archetypeBoostPreset =>
      matchRules.archetypeBoostPreset;

  AppSettings copyWith({
    MatchRulesConfig? matchRules,
    bool? hapticsEnabled,
    bool? sfxEnabled,
    bool? fastAi,
    bool? showDialHpBadge,
  }) {
    return AppSettings(
      matchRules: matchRules ?? this.matchRules,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      sfxEnabled: sfxEnabled ?? this.sfxEnabled,
      fastAi: fastAi ?? this.fastAi,
      showDialHpBadge: showDialHpBadge ?? this.showDialHpBadge,
    );
  }
}

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => const AppSettings();

  void updateMatchRules(MatchRulesConfig rules) {
    state = state.copyWith(matchRules: rules);
  }

  void setDifficulty(AiDifficulty difficulty) {
    state = state.copyWith(
      matchRules: state.matchRules.copyWith(aiDifficulty: difficulty),
    );
  }

  void setHaptics(bool enabled) {
    state = state.copyWith(hapticsEnabled: enabled);
  }

  void setSfx(bool enabled) {
    state = state.copyWith(sfxEnabled: enabled);
  }

  void setFastAi(bool enabled) {
    state = state.copyWith(fastAi: enabled);
  }

  void setAnimationSpeed(AnimationSpeed speed) {
    state = state.copyWith(
      matchRules: state.matchRules.copyWith(animationSpeed: speed),
    );
  }

  void setArchetypeBoostPreset(ArchetypeBoostPreset preset) {
    state = state.copyWith(
      matchRules: state.matchRules.copyWith(archetypeBoostPreset: preset),
    );
  }

  void setShowDialHpBadge(bool enabled) {
    state = state.copyWith(showDialHpBadge: enabled);
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

class MatchUiMetaNotifier extends Notifier<MatchUiMeta> {
  @override
  MatchUiMeta build() => const MatchUiMeta();

  void update(MatchUiMeta meta) {
    state = meta;
  }

  void reset() {
    state = const MatchUiMeta();
  }
}

final matchUiMetaProvider =
    NotifierProvider<MatchUiMetaNotifier, MatchUiMeta>(MatchUiMetaNotifier.new);

/// Unified perspective-aware view state for in-match UI.
/// Works seamlessly with both live matches and widget tests overriding
/// [matchControllerProvider] alone.
final matchViewStateProvider = Provider<MatchViewState?>((ref) {
  final gameState = ref.watch(matchControllerProvider);
  if (gameState == null) return null;

  final meta = ref.watch(matchUiMetaProvider);
  final localPlayer = meta.localPlayerId != null
      ? gameState.playerByIdOrFallback(meta.localPlayerId!)
      : gameState.humanPlayer;

  return MatchViewState(
    gameState: gameState,
    localPlayerId: localPlayer.id,
    localSeatIndex: localPlayer.seatIndex,
    phaseDeadline: meta.phaseDeadline,
    seatPresence: meta.seatPresence,
    rematchLabel: meta.rematchLabel,
    quitWarningText: meta.quitWarningText,
    hostRulesOverride: meta.hostRulesOverride,
  );
});

/// Local single-player Riverpod controller wrapping the pure Dart [GameEngine].
/// Structured around [GameAction] dispatch + sequential [TriggerEvent] playback
/// so every draw, blessing, enchantment, bust rescue (e.g. 暴君), and settlement
/// effect plays one-by-one cleanly with live dial delta popups.
class MatchController extends Notifier<GameState?> {
  GameEngine? _engine;
  String _localPlayerId = 'human';
  int _sessionToken = 0;
  bool _aiPumpRunning = false;
  final List<TriggerEvent> _pendingEvents = [];

  // Remote session hooks (null in local single-player mode).
  void Function(GameAction action)? _remoteActionDispatcher;
  VoidCallback? _remoteRematchHandler;
  VoidCallback? _remoteLeaveHandler;
  GameState? _latestRemoteState;
  int _latestRemoteSeq = 0;
  bool _remotePlaybackRunning = false;

  String get localPlayerId => _localPlayerId;
  bool get hasRemoteSession => _remoteActionDispatcher != null;

  @override
  GameState? build() => null;

  void startNewMatch({
    AiDifficulty? difficulty,
    List<SeatSetup>? seats,
    String? localPlayerId,
  }) {
    _sessionToken++;
    _aiPumpRunning = false;
    _remotePlaybackRunning = false;
    _remoteActionDispatcher = null;
    _remoteRematchHandler = null;
    _remoteLeaveHandler = null;
    _latestRemoteState = null;
    _latestRemoteSeq = 0;
    _pendingEvents.clear();

    final settings = ref.read(appSettingsProvider);
    final diff = difficulty ?? settings.aiDifficulty;

    _engine = GameEngine(
      config: settings.matchRules.toGameBalanceConfig(),
      aiDifficulty: diff,
      seats: seats,
    );
    _localPlayerId = localPlayerId ?? _engine!.state.humanPlayer.id;
    ref.read(matchUiMetaProvider.notifier).update(
          MatchUiMeta(localPlayerId: _localPlayerId),
        );
    _commitEngineState(_engine!.state);
    _hapticLight();
    _playSfx(GameSfx.uiClick);
    _scheduleAiPump();
  }

  /// Attaches a server-authoritative remote session (LAN or Cloud) so the exact
  /// same [MatchScreen] and event playback queue drive multiplayer matches.
  void attachRemoteSession({
    required String localPlayerId,
    required void Function(GameAction action) onDispatchAction,
    required VoidCallback onRematch,
    required VoidCallback onLeave,
    String rematchLabel = '返回房间',
    MatchRulesConfig hostRules = const MatchRulesConfig(),
  }) {
    _sessionToken++;
    _aiPumpRunning = false;
    _remotePlaybackRunning = false;
    _engine = null;
    _pendingEvents.clear();
    _latestRemoteState = null;
    _latestRemoteSeq = 0;
    _localPlayerId = localPlayerId;
    _remoteActionDispatcher = onDispatchAction;
    _remoteRematchHandler = onRematch;
    _remoteLeaveHandler = onLeave;

    ref.read(matchUiMetaProvider.notifier).update(
          MatchUiMeta(
            localPlayerId: localPlayerId,
            rematchLabel: rematchLabel,
            quitWarningText: '确认离场后，本局席位将由 AI 接管，且无法重返本局。',
            hostRulesOverride: hostRules,
          ),
        );
  }

  /// Applies an authoritative snapshot + event batch pushed by the server.
  void applyRemoteMatchUpdate({
    required int seq,
    required GameState authoritativeState,
    required List<TriggerEvent> events,
    required Map<String, SeatPresence> seatPresence,
    DateTime? phaseDeadline,
    String? rematchLabel,
    MatchRulesConfig? hostRules,
  }) {
    if (_remoteActionDispatcher == null) return;
    if (seq < _latestRemoteSeq) return;
    _latestRemoteSeq = seq;
    _latestRemoteState = authoritativeState;

    final currentMeta = ref.read(matchUiMetaProvider);
    ref.read(matchUiMetaProvider.notifier).update(
          currentMeta.copyWith(
            localPlayerId: _localPlayerId,
            phaseDeadline: phaseDeadline,
            clearPhaseDeadline: phaseDeadline == null,
            seatPresence: seatPresence,
            rematchLabel: rematchLabel ?? currentMeta.rematchLabel,
            hostRulesOverride: hostRules ?? currentMeta.hostRulesOverride,
          ),
        );

    if (events.isNotEmpty) {
      _pendingEvents.addAll(events);
      if (!_remotePlaybackRunning) {
        final first = _pendingEvents.first;
        final initialSnaps = <String, VisualSeatSnapshot>{};
        for (final d in first.seatDeltas) {
          if (d.snapshot != null) {
            initialSnaps[d.playerId] = d.snapshot!;
          }
        }
        state = authoritativeState.copyWith(
          activePointerSeatIndex: first.seatIndex,
          activePlaybackEvent: first,
          playbackSeatSnapshots: initialSnaps,
        );
        _startRemotePlaybackLoop();
      }
      return;
    }

    if (!_remotePlaybackRunning && _pendingEvents.isEmpty) {
      state = authoritativeState.copyWith(
        clearActivePlaybackEvent: true,
        playbackSeatSnapshots: const {},
      );
    }
  }

  /// Detaches a remote session cleanly (e.g. when returning to lobby for a rematch).
  void detachRemoteSession({bool invokeLeaveCallback = false}) {
    final leaveCb = invokeLeaveCallback ? _remoteLeaveHandler : null;
    _sessionToken++;
    _aiPumpRunning = false;
    _remotePlaybackRunning = false;
    _remoteActionDispatcher = null;
    _remoteRematchHandler = null;
    _remoteLeaveHandler = null;
    _latestRemoteState = null;
    _latestRemoteSeq = 0;
    _engine = null;
    _pendingEvents.clear();
    _localPlayerId = 'human';
    ref.read(matchUiMetaProvider.notifier).reset();
    state = null;
    leaveCb?.call();
  }

  void playAgainOrRematch() {
    if (_remoteRematchHandler != null) {
      _hapticLight();
      _playSfx(GameSfx.uiClick);
      _remoteRematchHandler!.call();
      return;
    }
    startNewMatch();
  }

  void quitMatch() {
    if (_remoteActionDispatcher != null) {
      detachRemoteSession(invokeLeaveCallback: true);
      return;
    }
    _sessionToken++;
    _aiPumpRunning = false;
    _remotePlaybackRunning = false;
    _pendingEvents.clear();
    _engine = null;
    _localPlayerId = 'human';
    ref.read(matchUiMetaProvider.notifier).reset();
    state = null;
  }

  void draw() {
    _hapticMedium();
    _playSfx(GameSfx.uiClick);
    _dispatchHuman(DrawCardAction(playerId: _localPlayerId));
  }

  void stand() {
    _hapticHeavy();
    _playSfx(GameSfx.standLock);
    _dispatchHuman(StandAction(playerId: _localPlayerId));
  }

  void resolveRetrospect({required bool discard}) {
    _hapticLight();
    _playSfx(GameSfx.uiClick);
    _dispatchHuman(
      ResolveRetrospectAction(playerId: _localPlayerId, discard: discard),
    );
  }

  void resolveEnlistment(String cardId) {
    _hapticLight();
    _playSfx(GameSfx.cardFlip);
    _dispatchHuman(
      ResolveEnlistmentAction(
        playerId: _localPlayerId,
        chosenCardId: cardId,
      ),
    );
  }

  void resolveBlessingSuit(CardSuit suit) {
    _hapticLight();
    _playSfx(GameSfx.blessingTrigger);
    _dispatchHuman(
      ResolveBlessingSuitAction(playerId: _localPlayerId, suit: suit),
    );
  }

  void resolvePackCard(String? cardId) {
    _hapticLight();
    _playSfx(cardId == null ? GameSfx.uiClick : GameSfx.cardFlip);
    _dispatchHuman(
      ResolvePackCardAction(
        playerId: _localPlayerId,
        chosenCardId: cardId,
      ),
    );
  }

  void resolveChange({
    String? targetCardId,
    String? optionId,
    bool skip = false,
  }) {
    _hapticMedium();
    _playSfx(skip ? GameSfx.uiClick : GameSfx.blessingTrigger);
    _dispatchHuman(
      ResolveChangeAction(
        playerId: _localPlayerId,
        targetCardId: targetCardId,
        optionId: optionId,
        skip: skip,
      ),
    );
  }

  void buyShopSlot(int slotIndex) {
    _hapticMedium();
    _playSfx(GameSfx.shopBuy);
    _dispatchHuman(
      ShopBuySlotAction(playerId: _localPlayerId, slotIndex: slotIndex),
    );
  }

  void toggleShopSlotLock(int slotIndex) {
    _hapticLight();
    _playSfx(GameSfx.lockToggle);
    _dispatchHuman(
      ShopToggleLockAction(playerId: _localPlayerId, slotIndex: slotIndex),
    );
  }

  void refreshShop() {
    _hapticLight();
    _playSfx(GameSfx.shopRefresh);
    _dispatchHuman(ShopRefreshAction(playerId: _localPlayerId));
  }

  void shopReady() {
    _hapticMedium();
    _playSfx(GameSfx.uiClick);
    if (_remoteActionDispatcher != null) {
      _remoteActionDispatcher!(ShopReadyAction(playerId: _localPlayerId));
      return;
    }
    final engine = _engine;
    if (engine == null) return;

    // Complete any unfinished AI shop actions instantly so next round starts seamlessly.
    _flushAllAiShops(engine);
    final nextState = engine.dispatch(
      ShopReadyAction(playerId: _localPlayerId),
    );
    _commitEngineState(nextState);
    _scheduleAiPump();
  }

  void proceedFromSettlement() {
    _hapticLight();
    if (_remoteActionDispatcher != null) {
      _remoteActionDispatcher!(
        ProceedFromSettlementAction(playerId: _localPlayerId),
      );
      return;
    }
    final engine = _engine;
    if (engine == null) return;
    final nextState = engine.dispatch(
      ProceedFromSettlementAction(playerId: _localPlayerId),
    );
    _commitEngineState(nextState);
    _scheduleAiPump();
  }

  void _dispatchHuman(GameAction action) {
    if (_remoteActionDispatcher != null) {
      _remoteActionDispatcher!(action);
      return;
    }
    final engine = _engine;
    if (engine == null) return;

    final nextState = engine.dispatch(action);
    _commitEngineState(nextState);
    _scheduleAiPump();
  }

  void _startRemotePlaybackLoop() {
    if (_remotePlaybackRunning) return;
    final token = _sessionToken;
    _remotePlaybackRunning = true;
    unawaited(_playRemotePendingEvents(token));
  }

  Future<void> _playRemotePendingEvents(int token) async {
    final snapshots = <String, VisualSeatSnapshot>{};
    try {
      while (_pendingEvents.isNotEmpty) {
        if (token != _sessionToken || _remoteActionDispatcher == null) return;
        final ev = _pendingEvents.removeAt(0);
        final latest = _latestRemoteState;
        if (latest == null) return;

        // Use the room host's authoritative animation speed; only accelerate if a
        // severe network burst causes a multi-step backlog or the match has
        // already crossed into settlement / shop / matchOver.
        final baseSpeed =
            ref.read(matchUiMetaProvider).animationSpeedOverride ??
                ref.read(appSettingsProvider).animationSpeed;
        final needCatchUp = _pendingEvents.length >= 10 ||
            latest.phase == GamePhase.shop ||
            latest.phase == GamePhase.roundSettlement ||
            latest.phase == GamePhase.matchOver;
        final effectiveSpeed =
            needCatchUp ? AnimationSpeed.fast : baseSpeed;

        for (final d in ev.seatDeltas) {
          if (d.snapshot != null) {
            snapshots[d.playerId] = d.snapshot!;
          }
        }

        state = latest.copyWith(
          activePointerSeatIndex: ev.seatIndex,
          activePlaybackEvent: ev,
          playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
            Map<String, VisualSeatSnapshot>.from(snapshots),
          ),
        );

        _playEventAudioAndHaptics(ev);

        await Future<void>.delayed(
          Duration(
            milliseconds: _durationMsForEvent(ev, speed: effectiveSpeed),
          ),
        );
        if (token != _sessionToken || _remoteActionDispatcher == null) return;
      }

      final latest = _latestRemoteState;
      if (latest != null && token == _sessionToken) {
        state = latest.copyWith(
          clearActivePlaybackEvent: true,
          playbackSeatSnapshots: const {},
        );
      }
    } finally {
      if (token == _sessionToken) {
        _remotePlaybackRunning = false;
      }
    }
  }

  void _playEventAudioAndHaptics(
    TriggerEvent ev, {
    bool playCardDrawSfx = true,
  }) {
    final isSelfEvent = ev.playerId == _localPlayerId;
    if (MatchAnimationTimings.isUltimateEvent(ev)) {
      final isHeavyUltimate = ev.blessingId == BlessingId.sanWeiMoWang ||
          ev.blessingId == BlessingId.moWeiZhiJin;
      if (isHeavyUltimate) {
        if (isSelfEvent) {
          _hapticBust();
        } else {
          _hapticMedium();
        }
      } else {
        if (isSelfEvent) {
          _hapticHeavy();
        } else {
          _hapticLight();
        }
      }
      final sfx = GameSfx.forUltimateBlessing(ev.blessingId) ??
          GameSfx.blessingTrigger;
      _playSfx(sfx, volumeScale: isSelfEvent ? 1.0 : 0.82);
    } else if (ev.timing == TriggerTiming.bust) {
      if (isSelfEvent) _hapticBust();
      _playSfx(GameSfx.bustAlarm, volumeScale: isSelfEvent ? 1.0 : 0.65);
    } else if (ev.discardedCard != null) {
      _hapticLight();
      _playSfx(GameSfx.cardFlip, volumeScale: isSelfEvent ? 0.95 : 0.68);
    } else if (ev.subjectCardId != null) {
      _hapticLight();
      _playSfx(GameSfx.cardFlip, volumeScale: isSelfEvent ? 1.0 : 0.72);
    } else if (ev.timing == TriggerTiming.cardDraw) {
      if (playCardDrawSfx) {
        _hapticLight();
        _playSfx(GameSfx.cardDeal, volumeScale: isSelfEvent ? 0.85 : 0.65);
      }
    } else {
      _hapticLight();
      _playSfx(
        GameSfx.blessingTrigger,
        volumeScale: isSelfEvent ? 0.92 : 0.62,
      );
    }
  }

  /// Commits [engineState] to Riverpod state; if the transition emitted
  /// [TriggerEvent]s, queues them for sequential one-by-one playback and seeds
  /// the first snapshot immediately so final numbers don't flicker prematurely.
  void _commitEngineState(GameState engineState) {
    final events = engineState.lastDispatchEvents;
    if (events.isNotEmpty) {
      _pendingEvents.addAll(events);
      final first = events.first;
      final initialSnaps = <String, VisualSeatSnapshot>{};
      for (final d in first.seatDeltas) {
        if (d.snapshot != null) {
          initialSnaps[d.playerId] = d.snapshot!;
        }
      }
      state = engineState.copyWith(
        activePointerSeatIndex: first.seatIndex,
        activePlaybackEvent: first,
        playbackSeatSnapshots: initialSnaps,
      );
    } else {
      state = engineState.copyWith(
        clearActivePlaybackEvent: true,
        playbackSeatSnapshots: const {},
      );
    }
  }

  void _flushAllAiShops(GameEngine engine) {
    int guard = 0;
    while (engine.state.phase == GamePhase.shop && guard < 200) {
      guard++;
      final pendingAi = engine.state.alivePlayers.where(
        (p) =>
            p.seatType == SeatType.ai &&
            (p.hasPendingInteraction || !(p.shopState?.ready ?? true)),
      );
      if (pendingAi.isEmpty) break;
      final ai = pendingAi.first;
      engine.dispatch(
        AiStrategy.decideShopAction(
          state: engine.state,
          ai: ai,
          rng: engine.rng,
        ),
      );
    }
  }

  void _scheduleAiPump() {
    if (_aiPumpRunning) return;
    final token = _sessionToken;
    _aiPumpRunning = true;
    unawaited(_runAiPump(token));
  }

  int _durationMsForEvent(TriggerEvent ev, {required AnimationSpeed speed}) {
    // Signature archetype ultimates (三位魔王 / 7的解放 / 末位之金 / 未爆牌集群 / 同化)
    if (MatchAnimationTimings.isUltimateEvent(ev)) {
      return MatchAnimationTimings.ultimateBannerWaitMsForEvent(ev, speed);
    }
    // One-shot enchantment consume flip (黄金 / 王国): lift -> flip to back -> hold -> flip back plain
    if (ev.subjectCardId != null &&
        (ev.enchantment == CardEnchantment.gold ||
            ev.enchantment == CardEnchantment.kingdom)) {
      return MatchAnimationTimings.consumeFlipWaitMs(speed);
    }
    // Single-card round discard (附术·回溯 / 裁军)
    if (ev.discardedCard != null) {
      return MatchAnimationTimings.discardWaitMs(speed);
    }
    // Sequential card destruction (e.g. 7的膨胀 deleting multiple non-7 cards)
    if (ev.removedCardIds.isNotEmpty) {
      return MatchAnimationTimings.destroyTotalWaitMs(
        ev.removedCardIds.length,
        speed,
      );
    }
    switch (ev.timing) {
      case TriggerTiming.cardDraw:
        return MatchAnimationTimings.dealFlightWaitMs(speed);
      case TriggerTiming.bustPrevention:
        return MatchAnimationTimings.bustPreventionHoldMs(speed);
      case TriggerTiming.bust:
        return MatchAnimationTimings.bustHoldMs(speed);
      case TriggerTiming.roundStart:
      case TriggerTiming.drawEffect:
      case TriggerTiming.settlement:
      case TriggerTiming.shop:
        return MatchAnimationTimings.eventHoldMs(speed);
    }
  }

  Future<void> _playPendingEvents(int token, GameEngine engine) async {
    final snapshots = <String, VisualSeatSnapshot>{};

    while (_pendingEvents.isNotEmpty) {
      if (token != _sessionToken || _engine != engine) return;
      final ev = _pendingEvents.removeAt(0);
      final speed = ref.read(appSettingsProvider).animationSpeed;

      for (final d in ev.seatDeltas) {
        if (d.snapshot != null) {
          snapshots[d.playerId] = d.snapshot!;
        }
      }

      state = engine.state.copyWith(
        activePointerSeatIndex: ev.seatIndex,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
          Map<String, VisualSeatSnapshot>.from(snapshots),
        ),
      );

      _playEventAudioAndHaptics(ev, playCardDrawSfx: false);

      await Future<void>.delayed(
        Duration(milliseconds: _durationMsForEvent(ev, speed: speed)),
      );
      if (token != _sessionToken || _engine != engine) return;
    }

    // All queued events finished -> restore clean live state!
    state = engine.state.copyWith(
      clearActivePlaybackEvent: true,
      playbackSeatSnapshots: const {},
    );
  }

  Future<void> _runAiPump(int token) async {
    try {
      while (token == _sessionToken && _engine != null) {
        final engine = _engine!;

        // 0. Priority: finish playing every queued atomic TriggerEvent one-by-one!
        if (_pendingEvents.isNotEmpty) {
          await _playPendingEvents(token, engine);
          if (token != _sessionToken || _engine != engine) return;
          continue;
        }

        final s = engine.state;
        final settings = ref.read(appSettingsProvider);
        final fastAi = settings.fastAi;
        final speed = settings.animationSpeed;

        if (s.phase == GamePhase.matchOver ||
            s.phase == GamePhase.roundSettlement) {
          break;
        }

        // 1. Resolving step: handle AI interactions or sequentially deal 1 seat clockwise!
        if (s.phase == GamePhase.resolvingStep) {
          final aiWithInteraction = s.alivePlayers.where(
            (p) => p.seatType == SeatType.ai && p.hasPendingInteraction,
          );
          if (aiWithInteraction.isNotEmpty) {
            await Future<void>.delayed(Duration(milliseconds: fastAi ? 60 : 240));
            if (token != _sessionToken || _engine != engine) return;
            final ai = aiWithInteraction.first;
            final next = engine.dispatch(
              AiStrategy.resolvePendingInteraction(
                state: engine.state,
                ai: ai,
                rng: engine.rng,
              ),
            );
            _commitEngineState(next);
            continue;
          }

          // Pause dealing queue while any human resolves 回溯 or 入伍检查
          if (s.players.any(
            (p) => p.seatType == SeatType.human && p.hasPendingInteraction,
          )) {
            break;
          }

          // Sequentially deal the next player in clockwise order with clear visual pacing!
          if (s.revealDrawQueue.isNotEmpty) {
            final nextSeat = s.revealDrawQueue.first;
            if (state?.activePointerSeatIndex != nextSeat) {
              state = engine.state.copyWith(activePointerSeatIndex: nextSeat);
            }
            // Beat 1: let the yellow needle rotate smoothly to the target seat
            await Future<void>.delayed(
              MatchAnimationTimings.pointerTurnWaitDuration(speed),
            );
            if (token != _sessionToken || _engine != engine) return;

            _hapticLight();
            _playSfx(GameSfx.cardDeal, volumeScale: 0.72);
            final next = engine.dispatch(const AdvanceStepRevealAction());
            _commitEngineState(next);
            continue;
          }

          break;
        }

        // 2. Clockwise settlement playback ("结算时" blessings played one-by-one per seat!)
        if (s.phase == GamePhase.settlingEffects) {
          if (s.settleQueue.isNotEmpty) {
            final nextSeat = s.settleQueue.first;
            if (state?.activePointerSeatIndex != nextSeat) {
              state = engine.state.copyWith(activePointerSeatIndex: nextSeat);
            }
            await Future<void>.delayed(
              MatchAnimationTimings.pointerTurnWaitDuration(speed),
            );
            if (token != _sessionToken || _engine != engine) return;

            final next = engine.dispatch(const AdvanceSettlementStepAction());
            _commitEngineState(next);

            // If this seat had no triggered settlement blessings, give a brief rhythmic beat.
            if (next.lastDispatchEvents.isEmpty) {
              await Future<void>.delayed(
                MatchAnimationTimings.settlementEmptyBeatDuration(speed),
              );
              if (token != _sessionToken || _engine != engine) return;
            }
            continue;
          } else {
            // Final beat after last seat settled -> open ranking modal!
            await Future<void>.delayed(
              MatchAnimationTimings.settlementFinalBeatDuration(speed),
            );
            if (token != _sessionToken || _engine != engine) return;
            final next = engine.dispatch(const AdvanceSettlementStepAction());
            _commitEngineState(next);
            continue;
          }
        }

        // 3. Step decision: AI seats decide smoothly.
        if (s.phase == GamePhase.stepDecision) {
          final undecidedAis = s.alivePlayers
              .where(
                (p) =>
                    p.seatType == SeatType.ai &&
                    !p.stood &&
                    !p.busted &&
                    p.stepDecision == StepDecision.none,
              )
              .toList();

          if (undecidedAis.isEmpty) {
            break;
          }

          final localHuman = s.playerByIdOrFallback(_localPlayerId);
          final humanAlreadyDoneForStep = !localHuman.isAlive ||
              localHuman.stood ||
              localHuman.busted ||
              localHuman.stepDecision != StepDecision.none;

          final delayMs = fastAi
              ? 60
              : (humanAlreadyDoneForStep ? 240 : 420);
          await Future<void>.delayed(Duration(milliseconds: delayMs));
          if (token != _sessionToken || _engine != engine) return;

          final ai = undecidedAis.first;
          if (engine.state.phase == GamePhase.stepDecision) {
            final currentAi = engine.state.playerById(ai.id);
            if (currentAi.isAlive &&
                !currentAi.stood &&
                !currentAi.busted &&
                currentAi.stepDecision == StepDecision.none) {
              final next = engine.dispatch(
                AiStrategy.decideStepAction(
                  state: engine.state,
                  ai: currentAi,
                  rng: engine.rng,
                ),
              );
              _commitEngineState(next);
            }
          }
          continue;
        }

        // 4. Shop phase: let AIs quietly do their shopping in the background.
        if (s.phase == GamePhase.shop) {
          final activeAis = s.alivePlayers
              .where(
                (p) =>
                    p.seatType == SeatType.ai &&
                    (p.hasPendingInteraction || !(p.shopState?.ready ?? true)),
              )
              .toList();

          if (activeAis.isEmpty) {
            break;
          }

          await Future<void>.delayed(Duration(milliseconds: fastAi ? 30 : 140));
          if (token != _sessionToken || _engine != engine) return;

          if (engine.state.phase == GamePhase.shop) {
            final ai = engine.state.playerById(activeAis.first.id);
            if (ai.isAlive &&
                (ai.hasPendingInteraction || !(ai.shopState?.ready ?? true))) {
              final next = engine.dispatch(
                AiStrategy.decideShopAction(
                  state: engine.state,
                  ai: ai,
                  rng: engine.rng,
                ),
              );
              _commitEngineState(next);
            }
          }
          continue;
        }

        break;
      }
    } finally {
      if (token == _sessionToken) {
        _aiPumpRunning = false;
      }
    }
  }

  void _playSfx(GameSfx sfx, {double volumeScale = 1.0}) {
    final enabled = ref.read(appSettingsProvider).sfxEnabled;
    if (!enabled) return;
    unawaited(
      SoundService.instance.play(
        sfx,
        enabled: true,
        volumeScale: volumeScale,
      ),
    );
  }

  void _hapticLight() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
  }

  void _hapticMedium() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
  }

  void _hapticHeavy() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
  }

  void _hapticBust() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.heavyImpact();
    }
  }
}

final matchControllerProvider =
    NotifierProvider<MatchController, GameState?>(MatchController.new);
