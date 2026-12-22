import '../engine/models/game_state.dart';
import '../engine/models/player_model.dart';

/// Online connectivity presence of a seat.
/// Single-player seats and AI seats are always [SeatPresence.online].
enum SeatPresence { online, offline }

/// Auxiliary UI metadata attached to an active match session.
/// Drives countdowns, seat online badges, and rematch action labels purely from
/// data so in-match UI never branches on single-player vs multiplayer.
class MatchUiMeta {
  const MatchUiMeta({
    this.localPlayerId,
    this.phaseDeadline,
    this.seatPresence = const {},
    this.rematchLabel = '再来一局',
  });

  /// Explicit local viewer player ID; when null, falls back to [GameState.humanPlayer].
  final String? localPlayerId;

  /// Optional phase timeout deadline; when null, countdown HUD is hidden.
  final DateTime? phaseDeadline;

  /// Per-player connectivity presence (missing keys default to [SeatPresence.online]).
  final Map<String, SeatPresence> seatPresence;

  /// Label for the primary post-match action button (e.g. '再来一局' or '返回房间').
  final String rematchLabel;

  MatchUiMeta copyWith({
    String? localPlayerId,
    bool clearLocalPlayerId = false,
    DateTime? phaseDeadline,
    bool clearPhaseDeadline = false,
    Map<String, SeatPresence>? seatPresence,
    String? rematchLabel,
  }) {
    return MatchUiMeta(
      localPlayerId: clearLocalPlayerId
          ? null
          : (localPlayerId ?? this.localPlayerId),
      phaseDeadline: clearPhaseDeadline
          ? null
          : (phaseDeadline ?? this.phaseDeadline),
      seatPresence: seatPresence ?? this.seatPresence,
      rematchLabel: rematchLabel ?? this.rematchLabel,
    );
  }
}

/// Unified, perspective-aware view model consumed by [MatchScreen] and overlays.
class MatchViewState {
  const MatchViewState({
    required this.gameState,
    required this.localPlayerId,
    required this.localSeatIndex,
    this.phaseDeadline,
    this.seatPresence = const {},
    this.rematchLabel = '再来一局',
  });

  final GameState gameState;
  final String localPlayerId;
  final int localSeatIndex;
  final DateTime? phaseDeadline;
  final Map<String, SeatPresence> seatPresence;
  final String rematchLabel;

  PlayerState get localPlayer => gameState.playerByIdOrFallback(localPlayerId);

  bool get isSpectating =>
      !localPlayer.isAlive && gameState.phase != GamePhase.matchOver;

  bool get hasAcknowledgedSettlement =>
      gameState.settlementReadyPlayerIds.contains(localPlayerId);

  SeatPresence presenceOf(String playerId) =>
      seatPresence[playerId] ?? SeatPresence.online;

  bool isLocalPlayer(String playerId) => playerId == localPlayerId;
}
