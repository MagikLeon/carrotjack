import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../protocol/mp_messages.dart';
import '../protocol/protocol_version.dart';
import 'room_actor.dart';
import 'room_manager.dart';

/// Zero-dependency pure `dart:io` WebSocket room server.
/// Runs identically inside a standalone cloud Dart binary (`wss://` behind TLS proxy)
/// or embedded inside a LAN host Android app (`ws://<lan-ip>:<port>/ws`).
class WsRoomServer {
  WsRoomServer({
    bool singleRoomMode = false,
    bool allowHostTransfer = true,
    RoomTimingConfig timing = RoomTimingConfig.standard,
    int? Function()? seedGenerator,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    manager = RoomManager(
      sendToPlayer: _sendToPlayer,
      singleRoomMode: singleRoomMode,
      allowHostTransfer: allowHostTransfer,
      timing: timing,
      seedGenerator: seedGenerator,
      clock: _clock,
    );
  }

  final DateTime Function() _clock;
  late final RoomManager manager;

  HttpServer? _httpServer;
  final Map<String, WebSocket> _socketsByPlayerId = {};
  final Set<WebSocket> _allSockets = {};

  bool get isRunning => _httpServer != null;
  int get port => _httpServer?.port ?? 0;
  InternetAddress? get address => _httpServer?.address;

  /// Binds and starts accepting HTTP `/health` and WebSocket `/ws` connections.
  Future<int> start({Object? bindAddress, int port = 0}) async {
    if (_httpServer != null) return _httpServer!.port;
    final server = await HttpServer.bind(
      bindAddress ?? InternetAddress.anyIPv4,
      port,
    );
    _httpServer = server;
    unawaited(_serveRequests(server));
    return server.port;
  }

  Future<void> _serveRequests(HttpServer server) async {
    await for (final request in server) {
      if (request.uri.path == '/health') {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'ok': true,
              'protocolVersion': kMultiplayerProtocolVersion,
              'rooms': manager.activeRoomCount,
            }),
          );
        await request.response.close();
        continue;
      }

      if (WebSocketTransformer.isUpgradeRequest(request)) {
        try {
          final socket = await WebSocketTransformer.upgrade(request);
          _attachSocket(socket);
        } catch (_) {
          // Ignore malformed upgrade attempts.
        }
        continue;
      }

      request.response
        ..statusCode = HttpStatus.notFound
        ..write('Not Found');
      await request.response.close();
    }
  }

  void _attachSocket(WebSocket socket) {
    _allSockets.add(socket);
    String? boundPlayerId;

    socket.listen(
      (dynamic raw) {
        if (raw is! String) return;
        Map<String, dynamic> decoded;
        try {
          final parsed = jsonDecode(raw);
          if (parsed is! Map) {
            _sendRaw(
              socket,
              const ErrorServerMessage(
                code: 'bad_json',
                message: '消息格式必须为 JSON 对象',
              ),
            );
            return;
          }
          decoded = Map<String, dynamic>.from(parsed);
        } catch (_) {
          _sendRaw(
            socket,
            const ErrorServerMessage(code: 'bad_json', message: '无法解析 JSON 消息'),
          );
          return;
        }

        ClientMessage msg;
        try {
          msg = ClientMessage.fromJson(decoded);
        } catch (e) {
          _sendRaw(
            socket,
            ErrorServerMessage(code: 'bad_message', message: '无效协议消息：$e'),
          );
          return;
        }

        if (boundPlayerId == null) {
          if (msg is! HelloClientMessage) {
            _sendRaw(
              socket,
              const ErrorServerMessage(
                code: 'handshake_required',
                message: '请先发送 hello 握手消息',
              ),
            );
            return;
          }
          if (msg.protocolVersion != kMultiplayerProtocolVersion) {
            _sendRaw(
              socket,
              const ErrorServerMessage(
                code: 'protocol_mismatch',
                message: '客户端与服务端协议版本不匹配，请更新到同一版本',
              ),
            );
            unawaited(
              socket.close(
                WebSocketStatus.policyViolation,
                'protocol_mismatch',
              ),
            );
            return;
          }

          final auth = manager.authenticate(
            deviceToken: msg.deviceToken,
            nickname: msg.nickname,
          );
          final pid = auth.playerId;

          // Replace stale socket if player reconnected before previous TCP socket closed.
          final previousSocket = _socketsByPlayerId[pid];
          _socketsByPlayerId[pid] = socket;
          boundPlayerId = pid;
          if (previousSocket != null && previousSocket != socket) {
            unawaited(
              previousSocket.close(WebSocketStatus.normalClosure, 'superseded'),
            );
          }

          _sendRaw(
            socket,
            WelcomeServerMessage(
              playerId: pid,
              protocolVersion: kMultiplayerProtocolVersion,
              serverTimeMs: _clock().millisecondsSinceEpoch,
              resumedRoomCode: auth.resumedRoomCode,
            ),
          );
          if (auth.resumedRoomCode != null) {
            manager.resumeSeatedRoom(pid);
          }
          return;
        }

        manager.handleClientMessage(boundPlayerId!, msg);
      },
      onDone: () {
        _allSockets.remove(socket);
        final pid = boundPlayerId;
        if (pid != null && _socketsByPlayerId[pid] == socket) {
          _socketsByPlayerId.remove(pid);
          manager.onPlayerDisconnected(pid);
        }
      },
      onError: (_) {
        _allSockets.remove(socket);
        final pid = boundPlayerId;
        if (pid != null && _socketsByPlayerId[pid] == socket) {
          _socketsByPlayerId.remove(pid);
          manager.onPlayerDisconnected(pid);
        }
      },
      cancelOnError: true,
    );
  }

  void _sendToPlayer(String playerId, ServerMessage message) {
    final socket = _socketsByPlayerId[playerId];
    if (socket == null || socket.readyState != WebSocket.open) return;
    _sendRaw(socket, message);
  }

  void _sendRaw(WebSocket socket, ServerMessage message) {
    if (socket.readyState != WebSocket.open) return;
    try {
      socket.add(jsonEncode(message.toJson()));
    } catch (_) {
      // Ignore write failures on half-closed sockets; onDone will clean up.
    }
  }

  Future<void> stop() async {
    final server = _httpServer;
    _httpServer = null;
    manager.dispose();
    final sockets = [..._allSockets];
    _allSockets.clear();
    _socketsByPlayerId.clear();
    for (final s in sockets) {
      try {
        await s.close(WebSocketStatus.goingAway, 'server_shutdown');
      } catch (_) {}
    }
    if (server != null) {
      await server.close(force: true);
    }
  }
}
