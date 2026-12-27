import '../engine/game_actions.dart';
import '../engine/models/game_state.dart';
import '../engine/models/trigger_event.dart';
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

  bool get isEmpty => _pending.isEmpty;
  bool get isNotEmpty => _pending.isNotEmpty;
  int get length => _pending.length;
  TriggerEvent get first => _pending.first;

  void enqueueAll(Iterable<TriggerEvent> events) {
    _pending.addAll(events);
  }

  void clear() {
    _pending.clear();
  }

  /// Seeds [baseState] with [event]'s pointer seat and initial visual seat
  /// snapshots so final post-dispatch numbers do not flicker prematurely.
  static GameState seedPlaybackState(GameState baseState, TriggerEvent event) {
    final initialSnaps = <String, VisualSeatSnapshot>{};
    for (final d in event.seatDeltas) {
      if (d.snapshot != null) {
        initialSnaps[d.playerId] = d.snapshot!;
      }
    }
    return baseState.copyWith(
      activePointerSeatIndex: event.seatIndex,
      activePlaybackEvent: event,
      playbackSeatSnapshots: initialSnaps,
    );
  }

  /// Clears active playback metadata once the event queue has finished draining.
  static GameState clearPlaybackState(GameState baseState) {
    return baseState.copyWith(
      clearActivePlaybackEvent: true,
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
  }) async {
    final snapshots = <String, VisualSeatSnapshot>{};

    while (_pending.isNotEmpty) {
      if (!isAlive()) return;
      final ev = _pending.removeAt(0);
      final latest = baseStateProvider();
      if (latest == null) return;

      final effectiveSpeed = speedResolver(_pending.length, latest);

      for (final d in ev.seatDeltas) {
        if (d.snapshot != null) {
          snapshots[d.playerId] = d.snapshot!;
        }
      }

      emitState(
        latest.copyWith(
          activePointerSeatIndex: ev.seatIndex,
          activePlaybackEvent: ev,
          playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable(
            Map<String, VisualSeatSnapshot>.from(snapshots),
          ),
        ),
      );

      onEventStart(ev);

      await delay(
        Duration(
          milliseconds: MatchAnimationTimings.eventDurationMs(
            ev,
            speed: effectiveSpeed,
          ),
        ),
      );
      if (!isAlive()) return;
    }

    final latest = baseStateProvider();
    if (latest != null && isAlive()) {
      emitState(clearPlaybackState(latest));
    }
  }
}
