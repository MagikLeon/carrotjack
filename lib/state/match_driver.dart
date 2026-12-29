import '../engine/game_actions.dart';
import '../engine/models/game_state.dart';
import '../engine/models/trigger_event.dart';
import '../engine/rules/score_calculator.dart';
import 'animation_timings.dart';
import 'match_view_state.dart';

/// Asynchronous delay function used by match session drivers (injectable in tests).
typedef MatchAsyncDelay = Future<void> Function(Duration duration);

/// Strategy contract for driving an active match session (local offline engine,
/// server-authoritative remote session, or future replay/spectator drivers).
abstract interface class MatchSessionDriver {
  /// Local perspective player ID rendered at the bottom seat.
  String get localPlayerId;

  /// Whether this session is driven by a remote authoritative server.
  bool get isRemote;

  /// Dispatches a player-initiated [GameAction] into the active session.
  void dispatchAction(GameAction action);

  /// Signals that the local player tapped to dismiss the round-start banner early.
  /// Local sessions immediately skip the pre-deal banner wait; remote sessions no-op.
  void skipRoundStartBanner();

  /// Requests starting a fresh match or returning to the multiplayer lobby.
  void requestRematch();

  /// Tears down the session and clears active match state/metadata.
  void quit();

  /// Idempotently cancels all in-flight async loops and clears queued events.
  void dispose();
}

/// Narrow host bridge implemented by `MatchController` so session drivers stay
/// decoupled from Riverpod `Ref` and can be unit-tested directly.
abstract interface class MatchDriverHost {
  GameState? get currentState;
  void emitState(GameState? state);

  MatchUiMeta get uiMeta;
  void updateUiMeta(MatchUiMeta meta);
  void resetUiMeta();

  AnimationSpeed get localAnimationSpeed;
  bool get fastAi;

  void playEventFeedback(
    TriggerEvent event, {
    required String localPlayerId,
    bool playCardDrawSfx = true,
  });

  /// Optional crisp impact cue when a two-phase event (e.g. ultimate banner)
  /// finishes its foreground animation and applies its dial score/extra change.
  void playEventApplyFeedback(
    TriggerEvent event, {
    required String localPlayerId,
  });

  void playDealFeedback();
  void playUiClickFeedback();
  void restartLocalMatch();
}

/// Shared sequential [TriggerEvent] playback queue used by both local and remote
/// match session drivers.
class MatchEventQueue {
  MatchEventQueue({this.delay = Future<void>.delayed});

  final MatchAsyncDelay delay;
  final List<TriggerEvent> _pending = [];
  final Map<String, VisualSeatSnapshot> _baselineSnapshots = {};

  bool get isEmpty => _pending.isEmpty;
  bool get isNotEmpty => _pending.isNotEmpty;
  int get length => _pending.length;
  TriggerEvent get first => _pending.first;

  void enqueueAll(
    Iterable<TriggerEvent> events, {
    Map<String, VisualSeatSnapshot>? baselineSnapshots,
  }) {
    if (_pending.isEmpty && baselineSnapshots != null) {
      _baselineSnapshots
        ..clear()
        ..addAll(baselineSnapshots);
    } else if (baselineSnapshots != null) {
      for (final entry in baselineSnapshots.entries) {
        _baselineSnapshots.putIfAbsent(entry.key, () => entry.value);
      }
    }
    _pending.addAll(events);
  }

  void clear() {
    _pending.clear();
    _baselineSnapshots.clear();
  }

  /// Derives pre-event visual dial snapshots for all seats prior to playing a
  /// new event batch. When transitioning into a brand new round (`roundStart`),
  /// resets round points/busted flags to the fresh-round baseline.
  static Map<String, VisualSeatSnapshot> baselineSnapshotsFor({
    required GameState nextState,
    GameState? previousState,
  }) {
    final sameRound =
        previousState != null &&
        previousState.roundNumber == nextState.roundNumber;
    if (sameRound) {
      return {
        for (final p in previousState.players)
          p.id: _snapshotForPlayer(previousState, p.id),
      };
    }
    return {
      for (final p in nextState.players)
        p.id: VisualSeatSnapshot(
          currentPoints: 0,
          pointLimit:
              nextState.config.defaultPointLimit + p.permanentLimitBonus,
          extraPoints: p.permanentExtraPoints,
          busted: false,
        ),
    };
  }

  static VisualSeatSnapshot _snapshotForPlayer(
    GameState state,
    String playerId,
  ) {
    final existing = state.playbackSeatSnapshots[playerId];
    if (existing != null) return existing;
    final p = state.playerById(playerId);
    final limit = p.pointLimit(state.config.defaultPointLimit);
    final settled = state.settledScores[playerId];
    if (settled != null) {
      return VisualSeatSnapshot(
        currentPoints: settled.basePoints,
        pointLimit: limit,
        extraPoints: settled.extraPoints,
        busted: p.busted,
      );
    }
    final score = ScoreCalculator.evaluate(
      hand: p.hand,
      pointLimit: limit,
      pointAdjustment: p.roundPointAdjustment,
      sevenTransgressionCount: p.sevenTransgressionCount,
    );
    return VisualSeatSnapshot(
      currentPoints: score.currentPoints,
      pointLimit: limit,
      extraPoints: p.totalExtraPoints,
      busted: p.busted,
    );
  }

  /// Seeds [baseState] with [event]'s pointer seat and initial visual seat
  /// snapshots so final post-dispatch numbers do not flicker prematurely.
  static GameState seedPlaybackState(
    GameState baseState,
    TriggerEvent event, {
    Map<String, VisualSeatSnapshot>? baselineSnapshots,
  }) {
    if (MatchAnimationTimings.isTwoPhaseEvent(event)) {
      return baseState.copyWith(
        activePointerSeatIndex: event.seatIndex,
        activePlaybackEvent: event,
        playbackEffectApplied: false,
        playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
          Map<String, VisualSeatSnapshot>.from(baselineSnapshots ?? const {}),
        ),
      );
    }
    final initialSnaps = <String, VisualSeatSnapshot>{...?baselineSnapshots};
    for (final d in event.seatDeltas) {
      if (d.snapshot != null) {
        initialSnaps[d.playerId] = d.snapshot!;
      }
    }
    return baseState.copyWith(
      activePointerSeatIndex: event.seatIndex,
      activePlaybackEvent: event,
      playbackEffectApplied: true,
      playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
        initialSnaps,
      ),
    );
  }

  /// Clears active playback metadata once the event queue has finished draining.
  static GameState clearPlaybackState(GameState baseState) {
    return baseState.copyWith(
      clearActivePlaybackEvent: true,
      playbackEffectApplied: true,
      playbackSeatSnapshots: const {},
    );
  }

  /// Sequentially plays every queued [TriggerEvent] until empty or [isAlive]
  /// returns false, then restores the clean live state from [baseStateProvider].
  Future<void> drain({
    required bool Function() isAlive,
    required GameState? Function() baseStateProvider,
    required AnimationSpeed Function(int remainingAfterPop, GameState latest)
    speedResolver,
    required void Function(GameState state) emitState,
    required void Function(TriggerEvent event) onEventStart,
    void Function(TriggerEvent event)? onEventApply,
  }) async {
    final snapshots = Map<String, VisualSeatSnapshot>.from(_baselineSnapshots);

    while (_pending.isNotEmpty) {
      if (!isAlive()) return;
      final ev = _pending.removeAt(0);
      final latest = baseStateProvider();
      if (latest == null) return;

      final effectiveSpeed = speedResolver(_pending.length, latest);
      final phases = MatchAnimationTimings.eventPhaseTimings(
        ev,
        speed: effectiveSpeed,
      );

      if (phases.animMs > 0) {
        // Phase 1: play foreground/card animation while holding pre-event dial values.
        emitState(
          latest.copyWith(
            activePointerSeatIndex: ev.seatIndex,
            activePlaybackEvent: ev,
            playbackEffectApplied: false,
            playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
              Map<String, VisualSeatSnapshot>.from(snapshots),
            ),
          ),
        );

        onEventStart(ev);

        await delay(Duration(milliseconds: phases.animMs));
        if (!isAlive()) return;

        final latestAfterAnim = baseStateProvider();
        if (latestAfterAnim == null) return;

        // Phase 2: apply numeric deltas & pop dial badges cleanly after animation finishes.
        for (final d in ev.seatDeltas) {
          if (d.snapshot != null) {
            snapshots[d.playerId] = d.snapshot!;
          }
        }

        emitState(
          latestAfterAnim.copyWith(
            activePointerSeatIndex: ev.seatIndex,
            activePlaybackEvent: ev,
            playbackEffectApplied: true,
            playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
              Map<String, VisualSeatSnapshot>.from(snapshots),
            ),
          ),
        );

        onEventApply?.call(ev);

        if (phases.applyHoldMs > 0) {
          await delay(Duration(milliseconds: phases.applyHoldMs));
          if (!isAlive()) return;
        }
      } else {
        for (final d in ev.seatDeltas) {
          if (d.snapshot != null) {
            snapshots[d.playerId] = d.snapshot!;
          }
        }

        emitState(
          latest.copyWith(
            activePointerSeatIndex: ev.seatIndex,
            activePlaybackEvent: ev,
            playbackEffectApplied: true,
            playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
              Map<String, VisualSeatSnapshot>.from(snapshots),
            ),
          ),
        );

        onEventStart(ev);

        await delay(Duration(milliseconds: phases.applyHoldMs));
        if (!isAlive()) return;
      }
    }

    _baselineSnapshots.clear();
    final latest = baseStateProvider();
    if (latest != null && isAlive()) {
      emitState(clearPlaybackState(latest));
    }
  }
}
