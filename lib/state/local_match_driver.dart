import 'dart:async';

import '../engine/ai/ai_strategy.dart';
import '../engine/game_actions.dart';
import '../engine/game_engine.dart';
import '../engine/models/game_state.dart';
import '../engine/models/player_model.dart';
import '../engine/projection/state_projector.dart';
import 'animation_timings.dart';
import 'match_driver.dart';
import 'match_view_state.dart';

/// Offline single-player session driver wrapping [GameEngine], clockwise reveal
/// & settlement pacing, AI decision/shop pumping, and sequential event playback.
class LocalMatchDriver implements MatchSessionDriver {
  LocalMatchDriver({
    required this._host,
    required this._engine,
    required this.localPlayerId,
    this.sessionNonce = 0,
    MatchAsyncDelay? delay,
  }) : _delay = delay ?? Future<void>.delayed,
       _hasCustomDelay = delay != null,
       _eventQueue = MatchEventQueue(delay: delay ?? Future<void>.delayed);

  final MatchDriverHost _host;
  final GameEngine _engine;
  final MatchAsyncDelay _delay;
  final bool _hasCustomDelay;
  final MatchEventQueue _eventQueue;
  final int sessionNonce;

  @override
  final String localPlayerId;

  @override
  bool get isRemote => false;

  bool _aiPumpRunning = false;
  bool _disposed = false;
  int _lastAnnouncedRound = 0;
  Completer<void>? _roundBannerCompleter;
  Timer? _roundBannerTimer;

  /// Commits initial engine state and kicks off the async AI/reveal pump.
  void start() {
    if (_disposed) return;
    _lastAnnouncedRound = 0;
    _completeRoundBannerWait();
    _host.updateUiMeta(
      MatchUiMeta(localPlayerId: localPlayerId, sessionNonce: sessionNonce),
    );
    _commitEngineState(_engine.state);
    _scheduleAiPump();
  }

  @override
  void skipRoundStartBanner() {
    if (_disposed) return;
    _completeRoundBannerWait();
  }

  @override
  void dispatchAction(GameAction action) {
    if (_disposed) return;
    if (action is ShopReadyAction) {
      // Complete any unfinished AI shop actions instantly so next round starts seamlessly.
      _flushAllAiShops(_engine);
    }
    final nextState = _engine.dispatch(action);
    _commitEngineState(nextState);
    _scheduleAiPump();
  }

  @override
  void requestRematch() {
    if (_disposed) return;
    _host.restartLocalMatch();
  }

  @override
  void quit() {
    dispose();
    _host.resetUiMeta();
    _host.emitState(null);
  }

  @override
  void dispose() {
    _disposed = true;
    _aiPumpRunning = false;
    _lastAnnouncedRound = 0;
    _completeRoundBannerWait();
    _eventQueue.clear();
  }

  void _completeRoundBannerWait() {
    _roundBannerTimer?.cancel();
    _roundBannerTimer = null;
    final pending = _roundBannerCompleter;
    _roundBannerCompleter = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
  }

  Future<void> _waitForRoundStartBanner(AnimationSpeed speed) async {
    _completeRoundBannerWait();
    final waitDuration = MatchAnimationTimings.roundStartBannerWaitDuration(
      speed,
    );
    final completer = Completer<void>();
    _roundBannerCompleter = completer;
    try {
      if (_hasCustomDelay) {
        await Future.any<void>([_delay(waitDuration), completer.future]);
      } else {
        final timer = Timer(waitDuration, () {
          if (!completer.isCompleted) {
            completer.complete();
          }
        });
        _roundBannerTimer = timer;
        await completer.future;
      }
    } finally {
      _roundBannerTimer?.cancel();
      _roundBannerTimer = null;
      if (identical(_roundBannerCompleter, completer)) {
        _roundBannerCompleter = null;
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  /// Projects [raw] through [StateProjector] whenever 《盲盒牌桌》 still has any
  /// unrevealed opponent for [localPlayerId] (both mid-round and during
  /// [GamePhase.settlingEffects]) so single-player UI shares the exact same
  /// per-seat redaction invariants as multiplayer, while this driver retains
  /// the authoritative `_engine.state` for AI decisions.
  GameState _viewState(GameState raw) =>
      raw.hasAnyBlindHiddenOpponentFor(localPlayerId)
      ? StateProjector.projectForViewer(raw, localPlayerId)
      : raw;

  /// Commits [engineState] to host state; if the transition emitted
  /// [TriggerEvent]s, queues them for sequential one-by-one playback and seeds
  /// the first snapshot immediately so final numbers don't flicker prematurely.
  void _commitEngineState(GameState engineState) {
    final viewState = _viewState(engineState);
    final events = viewState.lastDispatchEvents;
    if (events.isNotEmpty) {
      final baseline = MatchEventQueue.baselineSnapshotsFor(
        nextState: viewState,
        previousState: _host.currentState,
      );
      _eventQueue.enqueueAll(events, baselineSnapshots: baseline);
      _host.emitState(
        MatchEventQueue.seedPlaybackState(
          viewState,
          events.first,
          baselineSnapshots: baseline,
        ),
      );
    } else {
      _host.emitState(MatchEventQueue.clearPlaybackState(viewState));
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
    if (_disposed || _aiPumpRunning) return;
    _aiPumpRunning = true;
    unawaited(_runAiPump());
  }

  Future<void> _runAiPump() async {
    try {
      while (!_disposed) {
        // Hold briefly before draining round-start events or dealing card 1
        // so the round-start banner plays cleanly (tappable to skip).
        final current = _engine.state;
        if (current.phase == GamePhase.resolvingStep &&
            current.stepNumber == 1 &&
            current.roundNumber > _lastAnnouncedRound) {
          _lastAnnouncedRound = current.roundNumber;
          await _waitForRoundStartBanner(_host.localAnimationSpeed);
          if (_disposed) return;
          continue;
        }

        // 0. Priority: finish playing every queued atomic TriggerEvent one-by-one!
        if (_eventQueue.isNotEmpty) {
          await _eventQueue.drain(
            isAlive: () => !_disposed,
            baseStateProvider: () => _viewState(_engine.state),
            speedResolver: (_, _) => _host.localAnimationSpeed,
            emitState: _host.emitState,
            onEventStart: (ev) => _host.playEventFeedback(
              ev,
              localPlayerId: localPlayerId,
              playCardDrawSfx: false,
            ),
            onEventApply: (ev) =>
                _host.playEventApplyFeedback(ev, localPlayerId: localPlayerId),
          );
          if (_disposed) return;
          continue;
        }

        final s = _engine.state;
        final fastAi = _host.fastAi;
        final speed = _host.localAnimationSpeed;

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
            await _delay(Duration(milliseconds: fastAi ? 60 : 240));
            if (_disposed) return;
            final ai = aiWithInteraction.first;
            final next = _engine.dispatch(
              AiStrategy.resolvePendingInteraction(
                state: _engine.state,
                ai: ai,
                rng: _engine.rng,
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
            if (_host.currentState?.activePointerSeatIndex != nextSeat) {
              _host.emitState(
                _viewState(_engine.state)
                    .copyWith(activePointerSeatIndex: nextSeat),
              );
            }
            // Beat 1: let the yellow needle rotate smoothly to the target seat
            await _delay(MatchAnimationTimings.pointerTurnWaitDuration(speed));
            if (_disposed) return;

            _host.playDealFeedback();
            final next = _engine.dispatch(const AdvanceStepRevealAction());
            _commitEngineState(next);
            continue;
          }

          break;
        }

        // 2. Clockwise settlement playback ("结算时" blessings played one-by-one per seat!)
        if (s.phase == GamePhase.settlingEffects) {
          if (s.settleQueue.isNotEmpty) {
            final nextSeat = s.settleQueue.first;
            if (_host.currentState?.activePointerSeatIndex != nextSeat) {
              _host.emitState(
                _viewState(_engine.state)
                    .copyWith(activePointerSeatIndex: nextSeat),
              );
            }
            await _delay(MatchAnimationTimings.pointerTurnWaitDuration(speed));
            if (_disposed) return;

            final next = _engine.dispatch(const AdvanceSettlementStepAction());
            _commitEngineState(next);

            // If this seat had no triggered settlement blessings, give a brief rhythmic beat.
            if (next.lastDispatchEvents.isEmpty) {
              await _delay(
                MatchAnimationTimings.settlementEmptyBeatDuration(speed),
              );
              if (_disposed) return;
            }
            continue;
          } else {
            // Final beat after last seat settled -> run ember cooling finale or open ranking modal!
            await _delay(
              s.emberCoolingResolvedThisRound
                  ? Duration(
                      milliseconds: MatchAnimationTimings.scaleMs(120, speed),
                    )
                  : MatchAnimationTimings.settlementFinalBeatDuration(speed),
            );
            if (_disposed) return;
            final next = _engine.dispatch(const AdvanceSettlementStepAction());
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

          final localHuman = s.playerByIdOrFallback(localPlayerId);
          final humanAlreadyDoneForStep =
              !localHuman.isAlive ||
              localHuman.stood ||
              localHuman.busted ||
              localHuman.stepDecision != StepDecision.none;

          final delayMs = fastAi ? 60 : (humanAlreadyDoneForStep ? 240 : 420);
          await _delay(Duration(milliseconds: delayMs));
          if (_disposed) return;

          final ai = undecidedAis.first;
          if (_engine.state.phase == GamePhase.stepDecision) {
            final currentAi = _engine.state.playerById(ai.id);
            if (currentAi.isAlive &&
                !currentAi.stood &&
                !currentAi.busted &&
                currentAi.stepDecision == StepDecision.none) {
              final next = _engine.dispatch(
                AiStrategy.decideStepAction(
                  state: _engine.state,
                  ai: currentAi,
                  rng: _engine.rng,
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

          await _delay(Duration(milliseconds: fastAi ? 30 : 140));
          if (_disposed) return;

          if (_engine.state.phase == GamePhase.shop) {
            final ai = _engine.state.playerById(activeAis.first.id);
            if (ai.isAlive &&
                (ai.hasPendingInteraction || !(ai.shopState?.ready ?? true))) {
              final next = _engine.dispatch(
                AiStrategy.decideShopAction(
                  state: _engine.state,
                  ai: ai,
                  rng: _engine.rng,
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
      if (!_disposed) {
        _aiPumpRunning = false;
      }
    }
  }
}
