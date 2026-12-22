import '../engine/config/game_balance_config.dart';
import '../engine/models/game_state.dart';
import '../engine/models/player_model.dart';
import '../multiplayer/models/room_models.dart';

export '../multiplayer/models/room_models.dart' show SeatPresence;

/// Auxiliary UI metadata attached to an active match session.
/// Drives countdowns, seat online badges, and rematch action labels purely from
/// data so in-match UI never branches on single-player vs multiplayer.
class MatchUiMeta {
  const MatchUiMeta({
    this.localPlayerId,
    this.phaseDeadline,
    this.seatPresence = const {},
    this.rematchLabel = '再来一局',
    this.quitWarningText = '当前牌桌进度将不会保存。',
    this.settingsAiManagedByHost = false,
    this.animationSpeedOverride,
  });

  /// Explicit local viewer player ID; when null, falls back to [GameState.humanPlayer].
  final String? localPlayerId;

  /// Optional phase timeout deadline; when null, countdown HUD is hidden.
  final DateTime? phaseDeadline;

  /// Per-player connectivity presence (missing keys default to [SeatPresence.online]).
  final Map<String, SeatPresence> seatPresence;

  /// Label for the primary post-match action button (e.g. '再来一局' or '返回房间').
  final String rematchLabel;

  /// Body text shown inside the quit-match confirmation dialog.
  final String quitWarningText;

  /// When true, AI difficulty, fastAi, and animation speed are controlled by the room host.
  final bool settingsAiManagedByHost;

  /// Host-synchronized animation speed for multiplayer rooms (null in single-player).
  final AnimationSpeed? animationSpeedOverride;

  MatchUiMeta copyWith({
    String? localPlayerId,
    bool clearLocalPlayerId = false,
    DateTime? phaseDeadline,
    bool clearPhaseDeadline = false,
    Map<String, SeatPresence>? seatPresence,
    String? rematchLabel,
    String? quitWarningText,
    bool? settingsAiManagedByHost,
    AnimationSpeed? animationSpeedOverride,
    bool clearAnimationSpeedOverride = false,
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
      quitWarningText: quitWarningText ?? this.quitWarningText,
      settingsAiManagedByHost:
          settingsAiManagedByHost ?? this.settingsAiManagedByHost,
      animationSpeedOverride: clearAnimationSpeedOverride
          ? null
          : (animationSpeedOverride ?? this.animationSpeedOverride),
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
    this.quitWarningText = '当前牌桌进度将不会保存。',
    this.animationSpeedOverride,
  });

  final GameState gameState;
  final String localPlayerId;
  final int localSeatIndex;
  final DateTime? phaseDeadline;
  final Map<String, SeatPresence> seatPresence;
  final String rematchLabel;
  final String quitWarningText;
  final AnimationSpeed? animationSpeedOverride;

  PlayerState get localPlayer => gameState.playerByIdOrFallback(localPlayerId);

  bool get isSpectating =>
      !localPlayer.isAlive && gameState.phase != GamePhase.matchOver;

  bool get hasAcknowledgedSettlement =>
      gameState.settlementReadyPlayerIds.contains(localPlayerId);

  SeatPresence presenceOf(String playerId) =>
      seatPresence[playerId] ?? SeatPresence.online;

  bool isLocalPlayer(String playerId) => playerId == localPlayerId;
}
