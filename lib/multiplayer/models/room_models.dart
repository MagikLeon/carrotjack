import '../../engine/config/game_balance_config.dart';
import '../../engine/models/player_model.dart';

/// Online connectivity presence of a seat.
/// Single-player seats and AI seats are always [SeatPresence.online].
enum SeatPresence { online, offline }

/// Lifecycle phase of a multiplayer room.
enum RoomPhase { lobby, inMatch, postMatch }

/// Configurable room rules controlled by the room host in the lobby.
class RoomConfig {
  const RoomConfig({
    this.aiDifficulty = AiDifficulty.normal,
    this.timerPreset = TurnTimerPreset.standard,
    this.animationSpeed = AnimationSpeed.normal,
  });

  final AiDifficulty aiDifficulty;
  final TurnTimerPreset timerPreset;
  final AnimationSpeed animationSpeed;

  RoomConfig copyWith({
    AiDifficulty? aiDifficulty,
    TurnTimerPreset? timerPreset,
    AnimationSpeed? animationSpeed,
  }) {
    return RoomConfig(
      aiDifficulty: aiDifficulty ?? this.aiDifficulty,
      timerPreset: timerPreset ?? this.timerPreset,
      animationSpeed: animationSpeed ?? this.animationSpeed,
    );
  }

  Map<String, dynamic> toJson() => {
    'aiDifficulty': aiDifficulty.name,
    'timerPreset': timerPreset.name,
    'animationSpeed': animationSpeed.name,
  };

  static RoomConfig fromJson(Map<String, dynamic> m) {
    final diffName = m['aiDifficulty'] as String?;
    final timerName = m['timerPreset'] as String?;
    final speedName = m['animationSpeed'] as String?;
    return RoomConfig(
      aiDifficulty: AiDifficulty.values.firstWhere(
        (v) => v.name == diffName,
        orElse: () => AiDifficulty.normal,
      ),
      timerPreset: TurnTimerPreset.values.firstWhere(
        (v) => v.name == timerName,
        orElse: () => TurnTimerPreset.standard,
      ),
      animationSpeed: AnimationSpeed.values.firstWhere(
        (v) => v.name == speedName,
        orElse: () => AnimationSpeed.normal,
      ),
    );
  }
}

/// Snapshot of one of the 4 fixed seats in a room.
class RoomSeat {
  const RoomSeat({
    required this.seatIndex,
    required this.seatType,
    required this.name,
    this.playerId,
    this.ready = false,
    this.isHost = false,
    this.presence = SeatPresence.online,
  });

  final int seatIndex;
  final SeatType seatType;
  final String name;

  /// Human player ID when [seatType] == [SeatType.human]; null for AI backfill slots.
  final String? playerId;
  final bool ready;
  final bool isHost;
  final SeatPresence presence;

  bool get isHuman => seatType == SeatType.human && playerId != null;

  RoomSeat copyWith({
    SeatType? seatType,
    String? name,
    String? playerId,
    bool clearPlayerId = false,
    bool? ready,
    bool? isHost,
    SeatPresence? presence,
  }) {
    return RoomSeat(
      seatIndex: seatIndex,
      seatType: seatType ?? this.seatType,
      name: name ?? this.name,
      playerId: clearPlayerId ? null : (playerId ?? this.playerId),
      ready: ready ?? this.ready,
      isHost: isHost ?? this.isHost,
      presence: presence ?? this.presence,
    );
  }

  Map<String, dynamic> toJson() => {
    'seatIndex': seatIndex,
    'seatType': seatType.name,
    'name': name,
    if (playerId != null) 'playerId': playerId,
    'ready': ready,
    'isHost': isHost,
    'presence': presence.name,
  };

  static RoomSeat fromJson(Map<String, dynamic> m) {
    return RoomSeat(
      seatIndex: (m['seatIndex'] as num).toInt(),
      seatType: SeatType.values.firstWhere(
        (v) => v.name == m['seatType'],
        orElse: () => SeatType.ai,
      ),
      name: m['name'] as String,
      playerId: m['playerId'] as String?,
      ready: (m['ready'] as bool?) ?? false,
      isHost: (m['isHost'] as bool?) ?? false,
      presence: SeatPresence.values.firstWhere(
        (v) => v.name == m['presence'],
        orElse: () => SeatPresence.online,
      ),
    );
  }
}

/// Complete serializable snapshot of a multiplayer room (lobby / in-match / post-match).
class RoomSnapshot {
  const RoomSnapshot({
    required this.roomCode,
    required this.phase,
    required this.hostPlayerId,
    required this.config,
    required this.seats,
    this.matchSeq,
  });

  final String roomCode;
  final RoomPhase phase;
  final String hostPlayerId;
  final RoomConfig config;
  final List<RoomSeat> seats;
  final int? matchSeq;

  int get humanCount => seats.where((s) => s.isHuman).length;

  RoomSeat? seatByPlayerId(String playerId) {
    for (final s in seats) {
      if (s.playerId == playerId) return s;
    }
    return null;
  }

  bool get allNonHostHumansReady =>
      seats.where((s) => s.isHuman && !s.isHost).every((s) => s.ready);

  Map<String, dynamic> toJson() => {
    'roomCode': roomCode,
    'phase': phase.name,
    'hostPlayerId': hostPlayerId,
    'config': config.toJson(),
    'seats': [for (final s in seats) s.toJson()],
    if (matchSeq != null) 'matchSeq': matchSeq,
  };

  static RoomSnapshot fromJson(Map<String, dynamic> m) {
    return RoomSnapshot(
      roomCode: m['roomCode'] as String,
      phase: RoomPhase.values.firstWhere(
        (v) => v.name == m['phase'],
        orElse: () => RoomPhase.lobby,
      ),
      hostPlayerId: m['hostPlayerId'] as String,
      config: RoomConfig.fromJson(
        Map<String, dynamic>.from(m['config'] as Map),
      ),
      seats: List<RoomSeat>.unmodifiable(
        (m['seats'] as List).map(
          (e) => RoomSeat.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      ),
      matchSeq: (m['matchSeq'] as num?)?.toInt(),
    );
  }
}
