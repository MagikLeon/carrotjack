import '../../engine/game_actions.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/trigger_event.dart';
import '../../engine/serialization/engine_json.dart';
import '../models/room_models.dart';

// =============================================================================
// Client -> Server messages
// =============================================================================

sealed class ClientMessage {
  const ClientMessage();

  Map<String, dynamic> toJson();

  static ClientMessage fromJson(Map<String, dynamic> m) {
    final type = m['type'] as String?;
    return switch (type) {
      'hello' => HelloClientMessage(
        protocolVersion: (m['protocolVersion'] as num).toInt(),
        deviceToken: m['deviceToken'] as String,
        nickname: m['nickname'] as String,
      ),
      'create_room' => CreateRoomClientMessage(
        config: m['config'] != null
            ? RoomConfig.fromJson(Map<String, dynamic>.from(m['config'] as Map))
            : const RoomConfig(),
      ),
      'join_room' => JoinRoomClientMessage(roomCode: m['roomCode'] as String?),
      'leave_room' => const LeaveRoomClientMessage(),
      'set_ready' => SetReadyClientMessage(ready: m['ready'] as bool),
      'update_room_config' => UpdateRoomConfigClientMessage(
        config: RoomConfig.fromJson(
          Map<String, dynamic>.from(m['config'] as Map),
        ),
      ),
      'kick_seat' => KickSeatClientMessage(
        seatIndex: (m['seatIndex'] as num).toInt(),
      ),
      'start_match' => const StartMatchClientMessage(),
      'return_to_lobby' => const ReturnToLobbyClientMessage(),
      'dispatch_action' => DispatchActionClientMessage(
        actionId: m['actionId'] as String,
        action: EngineJson.actionFromJson(
          Map<String, dynamic>.from(m['action'] as Map),
        ),
      ),
      'ping' => PingClientMessage(
        clientTimeMs: (m['clientTimeMs'] as num).toInt(),
      ),
      _ => throw FormatException('Unknown ClientMessage type "$type"'),
    };
  }
}

class HelloClientMessage extends ClientMessage {
  const HelloClientMessage({
    required this.protocolVersion,
    required this.deviceToken,
    required this.nickname,
  });

  final int protocolVersion;
  final String deviceToken;
  final String nickname;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'hello',
    'protocolVersion': protocolVersion,
    'deviceToken': deviceToken,
    'nickname': nickname,
  };
}

class CreateRoomClientMessage extends ClientMessage {
  const CreateRoomClientMessage({this.config = const RoomConfig()});
  final RoomConfig config;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'create_room',
    'config': config.toJson(),
  };
}

class JoinRoomClientMessage extends ClientMessage {
  const JoinRoomClientMessage({this.roomCode});

  /// Null/empty joins the active LAN room when server runs in single-room mode.
  final String? roomCode;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'join_room',
    if (roomCode != null) 'roomCode': roomCode,
  };
}

class LeaveRoomClientMessage extends ClientMessage {
  const LeaveRoomClientMessage();

  @override
  Map<String, dynamic> toJson() => const {'type': 'leave_room'};
}

class SetReadyClientMessage extends ClientMessage {
  const SetReadyClientMessage({required this.ready});
  final bool ready;

  @override
  Map<String, dynamic> toJson() => {'type': 'set_ready', 'ready': ready};
}

class UpdateRoomConfigClientMessage extends ClientMessage {
  const UpdateRoomConfigClientMessage({required this.config});
  final RoomConfig config;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'update_room_config',
    'config': config.toJson(),
  };
}

class KickSeatClientMessage extends ClientMessage {
  const KickSeatClientMessage({required this.seatIndex});
  final int seatIndex;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'kick_seat',
    'seatIndex': seatIndex,
  };
}

class StartMatchClientMessage extends ClientMessage {
  const StartMatchClientMessage();

  @override
  Map<String, dynamic> toJson() => const {'type': 'start_match'};
}

class ReturnToLobbyClientMessage extends ClientMessage {
  const ReturnToLobbyClientMessage();

  @override
  Map<String, dynamic> toJson() => const {'type': 'return_to_lobby'};
}

class DispatchActionClientMessage extends ClientMessage {
  const DispatchActionClientMessage({
    required this.actionId,
    required this.action,
  });

  final String actionId;
  final GameAction action;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'dispatch_action',
    'actionId': actionId,
    'action': EngineJson.actionToJson(action),
  };
}

class PingClientMessage extends ClientMessage {
  const PingClientMessage({required this.clientTimeMs});
  final int clientTimeMs;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'ping',
    'clientTimeMs': clientTimeMs,
  };
}

// =============================================================================
// Server -> Client messages
// =============================================================================

sealed class ServerMessage {
  const ServerMessage();

  Map<String, dynamic> toJson();

  static ServerMessage fromJson(Map<String, dynamic> m) {
    final type = m['type'] as String?;
    return switch (type) {
      'welcome' => WelcomeServerMessage(
        playerId: m['playerId'] as String,
        protocolVersion: (m['protocolVersion'] as num).toInt(),
        serverTimeMs: (m['serverTimeMs'] as num).toInt(),
        resumedRoomCode: m['resumedRoomCode'] as String?,
      ),
      'room_snapshot' => RoomSnapshotServerMessage(
        room: RoomSnapshot.fromJson(
          Map<String, dynamic>.from(m['room'] as Map),
        ),
      ),
      'match_update' => MatchUpdateServerMessage(
        seq: (m['seq'] as num).toInt(),
        state: EngineJson.gameStateFromJson(
          Map<String, dynamic>.from(m['state'] as Map),
        ),
        events: List<TriggerEvent>.unmodifiable(
          (m['events'] as List? ?? const []).map(
            (e) => EngineJson.triggerEventFromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          ),
        ),
        phaseDeadlineMs: (m['phaseDeadlineMs'] as num?)?.toInt(),
        serverTimeMs: (m['serverTimeMs'] as num).toInt(),
        seatPresence: Map<String, SeatPresence>.unmodifiable({
          for (final entry in (m['seatPresence'] as Map? ?? const {}).entries)
            entry.key as String: SeatPresence.values.firstWhere(
              (v) => v.name == entry.value,
              orElse: () => SeatPresence.online,
            ),
        }),
      ),
      'action_rejected' => ActionRejectedServerMessage(
        actionId: m['actionId'] as String,
        reason: m['reason'] as String,
      ),
      'error' => ErrorServerMessage(
        code: m['code'] as String,
        message: m['message'] as String,
      ),
      'pong' => PongServerMessage(
        clientTimeMs: (m['clientTimeMs'] as num).toInt(),
        serverTimeMs: (m['serverTimeMs'] as num).toInt(),
      ),
      _ => throw FormatException('Unknown ServerMessage type "$type"'),
    };
  }
}

class WelcomeServerMessage extends ServerMessage {
  const WelcomeServerMessage({
    required this.playerId,
    required this.protocolVersion,
    required this.serverTimeMs,
    this.resumedRoomCode,
  });

  final String playerId;
  final int protocolVersion;
  final int serverTimeMs;
  final String? resumedRoomCode;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'welcome',
    'playerId': playerId,
    'protocolVersion': protocolVersion,
    'serverTimeMs': serverTimeMs,
    if (resumedRoomCode != null) 'resumedRoomCode': resumedRoomCode,
  };
}

class RoomSnapshotServerMessage extends ServerMessage {
  const RoomSnapshotServerMessage({required this.room});
  final RoomSnapshot room;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'room_snapshot',
    'room': room.toJson(),
  };
}

class MatchUpdateServerMessage extends ServerMessage {
  const MatchUpdateServerMessage({
    required this.seq,
    required this.state,
    required this.events,
    required this.serverTimeMs,
    required this.seatPresence,
    this.phaseDeadlineMs,
  });

  final int seq;
  final GameState state;
  final List<TriggerEvent> events;
  final int? phaseDeadlineMs;
  final int serverTimeMs;
  final Map<String, SeatPresence> seatPresence;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'match_update',
    'seq': seq,
    'state': EngineJson.gameStateToJson(state),
    'events': [for (final ev in events) EngineJson.triggerEventToJson(ev)],
    if (phaseDeadlineMs != null) 'phaseDeadlineMs': phaseDeadlineMs,
    'serverTimeMs': serverTimeMs,
    'seatPresence': {
      for (final entry in seatPresence.entries) entry.key: entry.value.name,
    },
  };
}

class ActionRejectedServerMessage extends ServerMessage {
  const ActionRejectedServerMessage({
    required this.actionId,
    required this.reason,
  });

  final String actionId;
  final String reason;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'action_rejected',
    'actionId': actionId,
    'reason': reason,
  };
}

class ErrorServerMessage extends ServerMessage {
  const ErrorServerMessage({required this.code, required this.message});

  final String code;
  final String message;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'error',
    'code': code,
    'message': message,
  };
}

class PongServerMessage extends ServerMessage {
  const PongServerMessage({
    required this.clientTimeMs,
    required this.serverTimeMs,
  });

  final int clientTimeMs;
  final int serverTimeMs;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'pong',
    'clientTimeMs': clientTimeMs,
    'serverTimeMs': serverTimeMs,
  };
}
