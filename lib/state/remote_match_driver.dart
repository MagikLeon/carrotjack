import 'dart:async';

import '../engine/config/game_balance_config.dart';
import '../engine/game_actions.dart';
import '../engine/models/game_state.dart';
import '../engine/models/trigger_event.dart';
import 'match_driver.dart';
import 'match_view_state.dart';

/// Server-authoritative remote session driver (LAN or Cloud) handling action
/// forwarding, monotonic `seq` snapshot ingestion, sequential event playback,
/// and catch-up acceleration on severe bursts or phase transitions.
class RemoteMatchDriver implements MatchSessionDriver {
  RemoteMatchDriver({
    required this._host,
    required this.localPlayerId,
    required this._onDispatchAction,
    required this._onRematch,
    required this._onLeave,
    String rematchLabel = '返回房间',
    MatchRulesConfig hostRules = const MatchRulesConfig(),
    this.sessionNonce = 0,
    MatchAsyncDelay delay = Future<void>.delayed,
  }) : _initialRematchLabel = rematchLabel,
       _initialHostRules = hostRules,
       _eventQueue = MatchEventQueue(delay: delay);

  final MatchDriverHost _host;
  final void Function(GameAction action) _onDispatchAction;
  final void Function() _onRematch;
  final void Function() _onLeave;
  final String _initialRematchLabel;
  final MatchRulesConfig _initialHostRules;
  final MatchEventQueue _eventQueue;
  final int sessionNonce;

  @override
  final String localPlayerId;

  @override
  bool get isRemote => true;

  GameState? _latestState;
  int _latestSeq = 0;
  bool _playbackRunning = false;
  bool _disposed = false;

  /// Seeds initial multiplayer metadata (rematch label, quit warning, host rules).
  void start() {
    if (_disposed) return;
    _host.updateUiMeta(
      MatchUiMeta(
        localPlayerId: localPlayerId,
        rematchLabel: _initialRematchLabel,
        quitWarningText: '确认离场后，本局席位将由 AI 接管，且无法重返本局。',
        hostRulesOverride: _initialHostRules,
        sessionNonce: sessionNonce,
      ),
    );
  }

  /// Applies an authoritative snapshot + event batch pushed by the server.
  void applyMatchUpdate({
    required int seq,
    required GameState authoritativeState,
    required List<TriggerEvent> events,
    required Map<String, SeatPresence> seatPresence,
    DateTime? phaseDeadline,
    String? rematchLabel,
    MatchRulesConfig? hostRules,
  }) {
    if (_disposed) return;
    if (seq < _latestSeq) return;
    final previousState = _host.currentState ?? _latestState;
    _latestSeq = seq;
    _latestState = authoritativeState;

    final currentMeta = _host.uiMeta;
    _host.updateUiMeta(
      currentMeta.copyWith(
        localPlayerId: localPlayerId,
        phaseDeadline: phaseDeadline,
        clearPhaseDeadline: phaseDeadline == null,
        seatPresence: seatPresence,
        rematchLabel: rematchLabel ?? currentMeta.rematchLabel,
        hostRulesOverride: hostRules ?? currentMeta.hostRulesOverride,
      ),
    );

    if (events.isNotEmpty) {
      final baseline = MatchEventQueue.baselineSnapshotsFor(
        nextState: authoritativeState,
        previousState: previousState,
      );
      _eventQueue.enqueueAll(events, baselineSnapshots: baseline);
      if (!_playbackRunning) {
        _host.emitState(
          MatchEventQueue.seedPlaybackState(
            authoritativeState,
            _eventQueue.first,
            baselineSnapshots: baseline,
          ),
        );
        _startPlaybackLoop();
      }
      return;
    }

    if (!_playbackRunning && _eventQueue.isEmpty) {
      _host.emitState(MatchEventQueue.clearPlaybackState(authoritativeState));
    }
  }

  @override
  void dispatchAction(GameAction action) {
    if (_disposed) return;
    _onDispatchAction(action);
  }

  @override
  void skipRoundStartBanner() {}

  @override
  void requestRematch() {
    if (_disposed) return;
    _host.playUiClickFeedback();
    _onRematch();
  }

  @override
  void quit() {
    detach(invokeLeaveCallback: true);
  }

  /// Detaches this remote session cleanly. Disposes internal state and resets
  /// host UI/state BEFORE invoking [onLeave] to prevent re-entrancy loops.
  void detach({bool invokeLeaveCallback = false}) {
    final leaveCb = invokeLeaveCallback && !_disposed ? _onLeave : null;
    dispose();
    _host.resetUiMeta();
    _host.emitState(null);
    leaveCb?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    _playbackRunning = false;
    _latestState = null;
    _latestSeq = 0;
    _eventQueue.clear();
  }

  void _startPlaybackLoop() {
    if (_disposed || _playbackRunning) return;
    _playbackRunning = true;
    unawaited(_playPendingEvents());
  }

  Future<void> _playPendingEvents() async {
    try {
      await _eventQueue.drain(
        isAlive: () => !_disposed,
        baseStateProvider: () => _latestState,
        speedResolver: (remainingAfterPop, latest) {
          // Use the room host's authoritative animation speed; only accelerate
          // if a severe network burst causes a multi-step backlog or the match
          // has already crossed into settlement / shop / matchOver.
          final baseSpeed =
              _host.uiMeta.animationSpeedOverride ?? _host.localAnimationSpeed;
          final needCatchUp =
              remainingAfterPop >= 10 ||
              latest.phase == GamePhase.shop ||
              latest.phase == GamePhase.roundSettlement ||
              latest.phase == GamePhase.matchOver;
          return needCatchUp ? AnimationSpeed.fast : baseSpeed;
        },
        emitState: _host.emitState,
        onEventStart: (ev) =>
            _host.playEventFeedback(ev, localPlayerId: localPlayerId),
        onEventApply: (ev) =>
            _host.playEventApplyFeedback(ev, localPlayerId: localPlayerId),
      );
    } finally {
      if (!_disposed) {
        _playbackRunning = false;
      }
    }
  }
}
