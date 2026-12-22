import 'dart:math';

import '../models/room_models.dart';
import '../protocol/mp_messages.dart';
import 'room_actor.dart';

/// Pure in-memory room registry shared by both cloud server and LAN host mode.
class RoomManager {
  RoomManager({
    required this._sendToPlayer,
    this.singleRoomMode = false,
    this.allowHostTransfer = true,
    this.timing = RoomTimingConfig.standard,
    this.seedGenerator,
    Random? codeRng,
    DateTime Function()? clock,
  }) : _codeRng = codeRng ?? Random.secure(),
       _clock = clock ?? DateTime.now;

  /// Ambiguity-free 6-character alphabet (no 0/O/1/I).
  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final RoomMessageSender _sendToPlayer;

  /// When true (LAN host mode), only 1 active room exists and `join_room` without a code joins it.
  final bool singleRoomMode;
  final bool allowHostTransfer;
  final RoomTimingConfig timing;
  final int? Function()? seedGenerator;
  final Random _codeRng;
  final DateTime Function() _clock;

  final Map<String, RoomActor> _rooms = {};
  final Map<String, String> _deviceTokenToPlayerId = {};
  final Map<String, String> _playerIdToRoomCode = {};
  final Map<String, String> _playerNicknames = {};
  int _playerCounter = 0;

  int get activeRoomCount => _rooms.length;

  RoomSnapshot? get primaryRoomSnapshot =>
      _rooms.isEmpty ? null : _rooms.values.first.buildSnapshot();

  RoomActor? roomByCode(String code) => _rooms[code.toUpperCase()];

  RoomActor? roomForPlayer(String playerId) {
    final code = _playerIdToRoomCode[playerId];
    return code == null ? null : _rooms[code];
  }

  /// Registers or restores a player identity for [deviceToken].
  /// Does not push resumed room snapshots yet so the transport can send
  /// [WelcomeServerMessage] first, then call [resumeSeatedRoom].
  ({String playerId, String? resumedRoomCode}) authenticate({
    required String deviceToken,
    required String nickname,
  }) {
    final cleanNick = nickname.trim().isEmpty ? '管理员' : nickname.trim();
    final playerId = _deviceTokenToPlayerId.putIfAbsent(
      deviceToken,
      () => 'p_${++_playerCounter}',
    );
    _playerNicknames[playerId] = cleanNick;

    final prevCode = _playerIdToRoomCode[playerId];
    if (prevCode != null) {
      final room = _rooms[prevCode];
      if (room != null && room.humanPlayerIds.contains(playerId)) {
        return (playerId: playerId, resumedRoomCode: prevCode);
      } else {
        _playerIdToRoomCode.remove(playerId);
      }
    }
    return (playerId: playerId, resumedRoomCode: null);
  }

  /// Re-attaches an authenticated player to their existing room after welcome.
  void resumeSeatedRoom(String playerId) {
    final prevCode = _playerIdToRoomCode[playerId];
    if (prevCode == null) return;
    final room = _rooms[prevCode];
    if (room == null || !room.humanPlayerIds.contains(playerId)) {
      _playerIdToRoomCode.remove(playerId);
      return;
    }
    room.joinOrReconnect(
      playerId: playerId,
      nickname: _playerNicknames[playerId] ?? '管理员',
    );
  }

  void handleClientMessage(String playerId, ClientMessage message) {
    switch (message) {
      case HelloClientMessage():
        // Handshake is handled by the transport layer before dispatching here.
        return;

      case PingClientMessage():
        _sendToPlayer(
          playerId,
          PongServerMessage(
            clientTimeMs: message.clientTimeMs,
            serverTimeMs: _clock().millisecondsSinceEpoch,
          ),
        );
        return;

      case CreateRoomClientMessage():
        _handleCreateRoom(playerId, message.config);
        return;

      case JoinRoomClientMessage():
        _handleJoinRoom(playerId, message.roomCode);
        return;

      case LeaveRoomClientMessage():
        _handleLeaveRoom(playerId);
        return;

      case SetReadyClientMessage():
        final room = roomForPlayer(playerId);
        if (room == null) {
          _sendError(playerId, 'not_in_room', '当前不在任何房间内');
          return;
        }
        final err = room.setReady(playerId, ready: message.ready);
        if (err != null) _sendError(playerId, 'set_ready_failed', err);
        return;

      case UpdateRoomConfigClientMessage():
        final room = roomForPlayer(playerId);
        if (room == null) {
          _sendError(playerId, 'not_in_room', '当前不在任何房间内');
          return;
        }
        final err = room.updateConfig(playerId, message.config);
        if (err != null) _sendError(playerId, 'update_config_failed', err);
        return;

      case KickSeatClientMessage():
        final room = roomForPlayer(playerId);
        if (room == null) {
          _sendError(playerId, 'not_in_room', '当前不在任何房间内');
          return;
        }
        final res = room.kickSeat(playerId, message.seatIndex);
        if (res.error != null) {
          _sendError(playerId, 'kick_failed', res.error!);
        } else if (res.kickedPlayerId != null) {
          _playerIdToRoomCode.remove(res.kickedPlayerId);
          _sendError(res.kickedPlayerId!, 'kicked', '你已被房主移出房间');
        }
        return;

      case StartMatchClientMessage():
        final room = roomForPlayer(playerId);
        if (room == null) {
          _sendError(playerId, 'not_in_room', '当前不在任何房间内');
          return;
        }
        final err = room.startMatch(playerId);
        if (err != null) _sendError(playerId, 'start_match_failed', err);
        return;

      case ReturnToLobbyClientMessage():
        final room = roomForPlayer(playerId);
        if (room == null) {
          _sendError(playerId, 'not_in_room', '当前不在任何房间内');
          return;
        }
        final err = room.returnToLobby(playerId);
        if (err != null) _sendError(playerId, 'return_lobby_failed', err);
        return;

      case DispatchActionClientMessage():
        final room = roomForPlayer(playerId);
        if (room == null) {
          _sendToPlayer(
            playerId,
            ActionRejectedServerMessage(
              actionId: message.actionId,
              reason: '当前不在任何房间内',
            ),
          );
          return;
        }
        room.handleClientAction(
          senderPlayerId: playerId,
          actionId: message.actionId,
          action: message.action,
        );
        return;
    }
  }

  void onPlayerDisconnected(String playerId) {
    final code = _playerIdToRoomCode[playerId];
    if (code == null) return;
    final room = _rooms[code];
    if (room == null) {
      _playerIdToRoomCode.remove(playerId);
      return;
    }
    final shouldRemoveRoom = room.onPlayerDisconnected(playerId);
    if (room.phase == RoomPhase.lobby) {
      _playerIdToRoomCode.remove(playerId);
    }
    if (shouldRemoveRoom) {
      _cleanupRoom(code);
    }
  }

  void _handleCreateRoom(String playerId, RoomConfig config) {
    if (_playerIdToRoomCode.containsKey(playerId)) {
      _handleLeaveRoom(playerId);
    }
    if (singleRoomMode && _rooms.isNotEmpty) {
      _sendError(playerId, 'room_exists', '局域网主机已有运行中的房间');
      return;
    }

    final code = _generateUniqueRoomCode();
    final nick = _playerNicknames[playerId] ?? '管理员';
    final room = RoomActor(
      roomCode: code,
      hostPlayerId: playerId,
      hostNickname: nick,
      config: config,
      sendToPlayer: _sendToPlayer,
      allowHostTransfer: allowHostTransfer,
      timing: timing,
      seedGenerator: seedGenerator,
      clock: _clock,
    );
    _rooms[code] = room;
    _playerIdToRoomCode[playerId] = code;
    _sendToPlayer(
      playerId,
      RoomSnapshotServerMessage(room: room.buildSnapshot()),
    );
  }

  void _handleJoinRoom(String playerId, String? rawCode) {
    final normalized = rawCode?.trim().toUpperCase();
    RoomActor? target;
    if (normalized == null || normalized.isEmpty) {
      if (singleRoomMode && _rooms.isNotEmpty) {
        target = _rooms.values.first;
      }
    } else {
      target = _rooms[normalized];
    }

    if (target == null) {
      _sendError(playerId, 'room_not_found', '未找到对应房间码');
      return;
    }

    final prevCode = _playerIdToRoomCode[playerId];
    if (prevCode != null && prevCode != target.roomCode) {
      _handleLeaveRoom(playerId);
    }

    final nick = _playerNicknames[playerId] ?? '玩家';
    final err = target.joinOrReconnect(playerId: playerId, nickname: nick);
    if (err != null) {
      _sendError(playerId, 'join_failed', err);
      return;
    }
    _playerIdToRoomCode[playerId] = target.roomCode;
  }

  void _handleLeaveRoom(String playerId) {
    final code = _playerIdToRoomCode[playerId];
    if (code == null) return;
    final room = _rooms[code];
    if (room == null) {
      _playerIdToRoomCode.remove(playerId);
      return;
    }
    final shouldRemoveRoom = room.leavePlayer(playerId);
    // Voluntary leave always releases the player's room binding (in lobby: seat freed;
    // in match: seat permanently handed over to AI).
    _playerIdToRoomCode.remove(playerId);
    if (shouldRemoveRoom) {
      _cleanupRoom(code);
    }
  }

  void _cleanupRoom(String code) {
    final room = _rooms.remove(code);
    if (room != null) {
      for (final pid in room.humanPlayerIds.toList()) {
        if (_playerIdToRoomCode[pid] == code) {
          _playerIdToRoomCode.remove(pid);
        }
      }
      room.dispose();
    }
  }

  String _generateUniqueRoomCode() {
    for (int attempt = 0; attempt < 50; attempt++) {
      final buf = StringBuffer();
      for (int i = 0; i < 6; i++) {
        buf.write(_codeAlphabet[_codeRng.nextInt(_codeAlphabet.length)]);
      }
      final code = buf.toString();
      if (!_rooms.containsKey(code)) return code;
    }
    return 'R${_clock().millisecondsSinceEpoch % 100000}';
  }

  void _sendError(String playerId, String code, String message) {
    _sendToPlayer(playerId, ErrorServerMessage(code: code, message: message));
  }

  void dispose() {
    for (final room in _rooms.values) {
      room.dispose();
    }
    _rooms.clear();
    _playerIdToRoomCode.clear();
  }
}
