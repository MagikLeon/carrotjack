import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../engine/game_actions.dart';
import '../protocol/mp_messages.dart';
import '../protocol/protocol_version.dart';

/// Client-side network connection lifecycle state.
enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

/// Cross-platform WebSocket client wrapping `web_socket_channel`.
/// Handles protocol handshake, heartbeats, server clock offset estimation,
/// idempotent `actionId` generation, and exponential-backoff auto-reconnect.
class MpClient {
  MpClient({
    this.pingInterval = const Duration(seconds: 10),
    this.enableAutoReconnect = true,
  });

  final Duration pingInterval;
  final bool enableAutoReconnect;

  final StreamController<ConnectionStatus> _statusCtrl =
      StreamController<ConnectionStatus>.broadcast();
  final StreamController<ServerMessage> _messageCtrl =
      StreamController<ServerMessage>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  Uri? _endpoint;
  String? _deviceToken;
  String? _nickname;
  String? _playerId;
  int _serverClockOffsetMs = 0;
  int _reconnectAttempt = 0;
  int _actionCounter = 0;
  bool _manualDisconnect = false;
  bool _fatalProtocolError = false;
  bool _disposed = false;
  String? _lastErrorMessage;

  ConnectionStatus get status => _status;
  String? get playerId => _playerId;
  Uri? get endpoint => _endpoint;
  int get serverClockOffsetMs => _serverClockOffsetMs;
  String? get lastErrorMessage => _lastErrorMessage;

  Stream<ConnectionStatus> get statusStream => _statusCtrl.stream;
  Stream<ServerMessage> get messages => _messageCtrl.stream;

  /// Converts a server-side epoch millisecond timestamp into an equivalent local [DateTime].
  DateTime serverMsToLocalDateTime(int serverMs) {
    return DateTime.fromMillisecondsSinceEpoch(serverMs - _serverClockOffsetMs);
  }

  /// Connects to [uri] and performs the `hello` handshake.
  /// Resolves once [WelcomeServerMessage] arrives (or throws on handshake failure).
  Future<WelcomeServerMessage> connect({
    required Uri uri,
    required String deviceToken,
    required String nickname,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    await disconnect();
    _manualDisconnect = false;
    _fatalProtocolError = false;
    _lastErrorMessage = null;
    _reconnectAttempt = 0;
    _endpoint = uri;
    _deviceToken = deviceToken;
    _nickname = nickname;

    final welcomeCompleter = Completer<WelcomeServerMessage>();
    late final StreamSubscription<ServerMessage> sub;
    sub = messages.listen((msg) {
      if (welcomeCompleter.isCompleted) return;
      if (msg is WelcomeServerMessage) {
        welcomeCompleter.complete(msg);
      } else if (msg is ErrorServerMessage &&
          (msg.code == 'protocol_mismatch' ||
              msg.code == 'handshake_required')) {
        welcomeCompleter.completeError(StateError(msg.message));
      }
    });

    try {
      _setStatus(ConnectionStatus.connecting);
      await _openSocket(isReconnect: false);
      return await welcomeCompleter.future.timeout(
        timeout,
        onTimeout: () => throw TimeoutException('连接服务端超时'),
      );
    } catch (e) {
      _lastErrorMessage = e.toString();
      await disconnect(finalStatus: ConnectionStatus.error);
      rethrow;
    } finally {
      await sub.cancel();
    }
  }

  Future<void> _openSocket({required bool isReconnect}) async {
    final uri = _endpoint;
    final token = _deviceToken;
    final nick = _nickname;
    if (uri == null || token == null || nick == null || _disposed) return;

    await _closeSocketOnly();

    try {
      final channel = WebSocketChannel.connect(uri);
      await channel.ready;
      if (_manualDisconnect || _disposed) {
        unawaited(channel.sink.close());
        return;
      }

      _channel = channel;
      _sub = channel.stream.listen(
        _onRawMessage,
        onDone: _onSocketClosed,
        onError: (_) => _onSocketClosed(),
        cancelOnError: true,
      );

      _sendNow(
        HelloClientMessage(
          protocolVersion: kMultiplayerProtocolVersion,
          deviceToken: token,
          nickname: nick,
        ),
      );

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(pingInterval, (_) {
        if (_status == ConnectionStatus.connected) {
          send(
            PingClientMessage(
              clientTimeMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        }
      });
    } catch (e) {
      _lastErrorMessage = e.toString();
      if (isReconnect) {
        _scheduleReconnect();
      } else {
        rethrow;
      }
    }
  }

  void _onRawMessage(dynamic raw) {
    if (raw is! String || _disposed) return;
    try {
      final parsed = jsonDecode(raw);
      if (parsed is! Map) return;
      final msg = ServerMessage.fromJson(Map<String, dynamic>.from(parsed));

      if (msg is WelcomeServerMessage) {
        _playerId = msg.playerId;
        _reconnectAttempt = 0;
        _lastErrorMessage = null;
        _serverClockOffsetMs =
            msg.serverTimeMs - DateTime.now().millisecondsSinceEpoch;
        _setStatus(ConnectionStatus.connected);
      } else if (msg is PongServerMessage) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final halfRtt = max(0, (now - msg.clientTimeMs) ~/ 2);
        _serverClockOffsetMs = (msg.serverTimeMs + halfRtt) - now;
      } else if (msg is MatchUpdateServerMessage) {
        _serverClockOffsetMs =
            msg.serverTimeMs - DateTime.now().millisecondsSinceEpoch;
      } else if (msg is ErrorServerMessage) {
        _lastErrorMessage = msg.message;
        if (msg.code == 'protocol_mismatch') {
          _fatalProtocolError = true;
        }
      }

      if (!_messageCtrl.isClosed) {
        _messageCtrl.add(msg);
      }
    } catch (_) {
      // Ignore malformed payloads from transport.
    }
  }

  void _onSocketClosed() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _channel = null;
    _sub = null;

    if (_disposed || _manualDisconnect) {
      _setStatus(ConnectionStatus.disconnected);
      return;
    }
    if (_fatalProtocolError || !enableAutoReconnect || _endpoint == null) {
      _setStatus(ConnectionStatus.error);
      return;
    }

    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _manualDisconnect || _endpoint == null) return;
    _setStatus(ConnectionStatus.reconnecting);
    _reconnectTimer?.cancel();

    final backoffSec = min(10, 1 << min(_reconnectAttempt, 4));
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: backoffSec), () {
      if (_disposed || _manualDisconnect) return;
      unawaited(_openSocket(isReconnect: true));
    });
  }

  void send(ClientMessage message) {
    if (_channel == null || _disposed) return;
    _sendNow(message);
  }

  String sendGameAction(GameAction action) {
    final id = '${_playerId ?? 'local'}_${++_actionCounter}';
    send(DispatchActionClientMessage(actionId: id, action: action));
    return id;
  }

  void _sendNow(ClientMessage message) {
    try {
      _channel?.sink.add(jsonEncode(message.toJson()));
    } catch (_) {
      // Transport closure handled by onDone/onError.
    }
  }

  Future<void> triggerManualReconnect() async {
    if (_endpoint == null || _disposed) return;
    _manualDisconnect = false;
    _fatalProtocolError = false;
    _reconnectTimer?.cancel();
    _reconnectAttempt = 0;
    _setStatus(ConnectionStatus.reconnecting);
    await _openSocket(isReconnect: true);
  }

  Future<void> _closeSocketOnly() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    final sub = _sub;
    _sub = null;
    final ch = _channel;
    _channel = null;
    await sub?.cancel();
    try {
      await ch?.sink.close();
    } catch (_) {}
  }

  Future<void> disconnect({
    ConnectionStatus finalStatus = ConnectionStatus.disconnected,
  }) async {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _closeSocketOnly();
    _playerId = null;
    _setStatus(finalStatus);
  }

  void _setStatus(ConnectionStatus next) {
    if (_status == next || _disposed) return;
    _status = next;
    if (!_statusCtrl.isClosed) {
      _statusCtrl.add(next);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _statusCtrl.close();
    await _messageCtrl.close();
  }
}
