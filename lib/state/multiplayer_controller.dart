import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../multiplayer/client/mp_client.dart';
import '../multiplayer/lan/lan_discovery.dart';
import '../multiplayer/models/room_models.dart';
import '../multiplayer/protocol/mp_messages.dart';
import '../multiplayer/server/room_actor.dart';
import '../multiplayer/server/ws_room_server.dart';
import 'match_controller.dart';
import 'player_profile_provider.dart';

/// Active multiplayer session transport mode.
enum MultiplayerMode { none, lanHost, lanClient, cloud }

/// Immutable state for the multiplayer lobby, LAN scanner, and connection status.
class MultiplayerSessionState {
  const MultiplayerSessionState({
    this.mode = MultiplayerMode.none,
    this.connectionStatus = ConnectionStatus.disconnected,
    this.localPlayerId,
    this.room,
    this.lanHostAddress,
    this.discoveredLanRooms = const [],
    this.isScanningLan = false,
    this.isBusy = false,
    this.errorMessage,
    this.noticeMessage,
  });

  final MultiplayerMode mode;
  final ConnectionStatus connectionStatus;
  final String? localPlayerId;
  final RoomSnapshot? room;

  /// Copyable `ip:port` shown to a LAN host so friends can connect even if UDP broadcast is blocked.
  final String? lanHostAddress;
  final List<LanRoomBeacon> discoveredLanRooms;
  final bool isScanningLan;
  final bool isBusy;
  final String? errorMessage;
  final String? noticeMessage;

  bool get isInSession => mode != MultiplayerMode.none;
  bool get isLanHost => mode == MultiplayerMode.lanHost;
  bool get isHost =>
      room != null &&
      localPlayerId != null &&
      room!.hostPlayerId == localPlayerId;

  RoomSeat? get localSeat => room == null || localPlayerId == null
      ? null
      : room!.seatByPlayerId(localPlayerId!);

  MultiplayerSessionState copyWith({
    MultiplayerMode? mode,
    ConnectionStatus? connectionStatus,
    String? localPlayerId,
    bool clearLocalPlayerId = false,
    RoomSnapshot? room,
    bool clearRoom = false,
    String? lanHostAddress,
    bool clearLanHostAddress = false,
    List<LanRoomBeacon>? discoveredLanRooms,
    bool? isScanningLan,
    bool? isBusy,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? noticeMessage,
    bool clearNoticeMessage = false,
  }) {
    return MultiplayerSessionState(
      mode: mode ?? this.mode,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      localPlayerId: clearLocalPlayerId
          ? null
          : (localPlayerId ?? this.localPlayerId),
      room: clearRoom ? null : (room ?? this.room),
      lanHostAddress: clearLanHostAddress
          ? null
          : (lanHostAddress ?? this.lanHostAddress),
      discoveredLanRooms: discoveredLanRooms ?? this.discoveredLanRooms,
      isScanningLan: isScanningLan ?? this.isScanningLan,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      noticeMessage: clearNoticeMessage
          ? null
          : (noticeMessage ?? this.noticeMessage),
    );
  }
}

/// Manages LAN host embedding, UDP LAN discovery, cloud/LAN WebSocket connection,
/// room lobby actions, and wiring incoming match updates into [MatchController].
class MultiplayerController extends Notifier<MultiplayerSessionState> {
  MpClient? _client;
  StreamSubscription<ConnectionStatus>? _statusSub;
  StreamSubscription<ServerMessage>? _msgSub;

  WsRoomServer? _lanServer;
  LanBroadcaster? _lanBroadcaster;
  LanScanner? _lanScanner;
  StreamSubscription<List<LanRoomBeacon>>? _lanScanSub;

  @override
  MultiplayerSessionState build() {
    ref.onDispose(() {
      unawaited(_teardownAll());
    });
    return const MultiplayerSessionState();
  }

  void clearError() {
    state = state.copyWith(clearErrorMessage: true, clearNoticeMessage: true);
  }

  // ===========================================================================
  // LAN Discovery Scanner
  // ===========================================================================

  Future<void> startLanScan() async {
    if (_lanScanner != null) return;
    final scanner = LanScanner();
    _lanScanner = scanner;
    _lanScanSub = scanner.roomsStream.listen((rooms) {
      state = state.copyWith(discoveredLanRooms: rooms);
    });
    final ok = await scanner.start();
    state = state.copyWith(
      isScanningLan: ok,
      discoveredLanRooms: scanner.currentRooms,
    );
  }

  Future<void> stopLanScan() async {
    await _lanScanSub?.cancel();
    _lanScanSub = null;
    final scanner = _lanScanner;
    _lanScanner = null;
    await scanner?.dispose();
    if (ref.mounted) {
      state = state.copyWith(isScanningLan: false);
    }
  }

  // ===========================================================================
  // Session Entry Points (LAN Host / LAN Client / Cloud Host / Cloud Client)
  // ===========================================================================

  /// Starts an embedded `dart:io` [WsRoomServer] on this device, broadcasts it on LAN,
  /// and connects the local host client.
  Future<bool> hostLanRoom({RoomConfig? config}) async {
    final effectiveConfig =
        config ?? ref.read(playerProfileProvider).lastHostRoomConfig;
    state = state.copyWith(
      isBusy: true,
      clearErrorMessage: true,
      clearNoticeMessage: true,
    );
    await _teardownSessionOnly();

    try {
      final server = WsRoomServer(
        singleRoomMode: true,
        allowHostTransfer: false,
        timing: RoomTimingConfig.standard,
      );
      int boundPort;
      try {
        boundPort = await server.start(port: kDefaultLanWsPort);
      } catch (_) {
        boundPort = await server.start(port: 0);
      }
      _lanServer = server;

      final localIp = await resolveLocalLanIpv4() ?? '127.0.0.1';
      final displayEndpoint = '$localIp:$boundPort';

      final broadcaster = LanBroadcaster(
        wsPort: boundPort,
        snapshotProvider: () => server.manager.primaryRoomSnapshot,
      );
      _lanBroadcaster = broadcaster;
      await broadcaster.start();

      final ok = await _connectClient(
        mode: MultiplayerMode.lanHost,
        uri: Uri.parse('ws://127.0.0.1:$boundPort/ws'),
        lanHostAddress: displayEndpoint,
      );
      if (!ok) {
        await _teardownSessionOnly();
        return false;
      }

      _client!.send(CreateRoomClientMessage(config: effectiveConfig));
      return await _waitForRoomSnapshot();
    } catch (e) {
      await _teardownSessionOnly();
      state = state.copyWith(isBusy: false, errorMessage: '启动局域网主机失败：$e');
      return false;
    }
  }

  /// Connects to a LAN host by [wsUri] (either discovered beacon or manual `ip:port`).
  Future<bool> joinLanRoom({required Uri wsUri, String? roomCode}) async {
    state = state.copyWith(
      isBusy: true,
      clearErrorMessage: true,
      clearNoticeMessage: true,
    );
    await _teardownSessionOnly();

    final ok = await _connectClient(
      mode: MultiplayerMode.lanClient,
      uri: wsUri,
    );
    if (!ok) return false;

    if (state.room == null) {
      _client!.send(JoinRoomClientMessage(roomCode: roomCode));
    }
    return await _waitForRoomSnapshot();
  }

  /// Connects to a cloud Dart room server and creates a new 6-char room.
  Future<bool> createCloudRoom({
    required Uri wsUri,
    RoomConfig? config,
    bool maskEndpointInError = false,
  }) async {
    final effectiveConfig =
        config ?? ref.read(playerProfileProvider).lastHostRoomConfig;
    state = state.copyWith(
      isBusy: true,
      clearErrorMessage: true,
      clearNoticeMessage: true,
    );
    await _teardownSessionOnly();

    final ok = await _connectClient(
      mode: MultiplayerMode.cloud,
      uri: wsUri,
      maskEndpointInError: maskEndpointInError,
    );
    if (!ok) return false;

    if (state.room == null) {
      _client!.send(CreateRoomClientMessage(config: effectiveConfig));
    }
    return await _waitForRoomSnapshot();
  }

  /// Connects to a cloud Dart room server and joins an existing 6-char room.
  Future<bool> joinCloudRoom({
    required Uri wsUri,
    required String roomCode,
    bool maskEndpointInError = false,
  }) async {
    state = state.copyWith(
      isBusy: true,
      clearErrorMessage: true,
      clearNoticeMessage: true,
    );
    await _teardownSessionOnly();

    final ok = await _connectClient(
      mode: MultiplayerMode.cloud,
      uri: wsUri,
      maskEndpointInError: maskEndpointInError,
    );
    if (!ok) return false;

    if (state.room == null) {
      _client!.send(
        JoinRoomClientMessage(roomCode: roomCode.trim().toUpperCase()),
      );
    }
    return await _waitForRoomSnapshot();
  }

  // ===========================================================================
  // Lobby Actions
  // ===========================================================================

  void setReady(bool ready) {
    _client?.send(SetReadyClientMessage(ready: ready));
  }

  void updateRoomConfig(RoomConfig config) {
    if (state.isHost) {
      unawaited(
        ref.read(playerProfileProvider.notifier).setLastHostRoomConfig(config),
      );
    }
    _client?.send(UpdateRoomConfigClientMessage(config: config));
  }

  void kickSeat(int seatIndex) {
    _client?.send(KickSeatClientMessage(seatIndex: seatIndex));
  }

  void startMatch() {
    _client?.send(const StartMatchClientMessage());
  }

  void returnToLobby() {
    _client?.send(const ReturnToLobbyClientMessage());
  }

  Future<void> triggerManualReconnect() async {
    await _client?.triggerManualReconnect();
  }

  Future<void> leaveAndDisconnect() async {
    try {
      _client?.send(const LeaveRoomClientMessage());
    } catch (_) {}
    ref.read(matchControllerProvider.notifier).detachRemoteSession();
    await _teardownSessionOnly();
    state = state.copyWith(
      mode: MultiplayerMode.none,
      connectionStatus: ConnectionStatus.disconnected,
      clearLocalPlayerId: true,
      clearRoom: true,
      clearLanHostAddress: true,
      isBusy: false,
      clearErrorMessage: true,
    );
  }

  // ===========================================================================
  // Internal Transport Wiring
  // ===========================================================================

  Future<bool> _connectClient({
    required MultiplayerMode mode,
    required Uri uri,
    String? lanHostAddress,
    bool maskEndpointInError = false,
  }) async {
    final profile = ref.read(playerProfileProvider);
    final client = MpClient();
    _client = client;

    _statusSub = client.statusStream.listen((status) {
      state = state.copyWith(connectionStatus: status);
    });
    _msgSub = client.messages.listen(_onServerMessage);

    try {
      final welcome = await client.connect(
        uri: uri,
        deviceToken: profile.deviceToken,
        nickname: profile.nickname,
      );
      state = state.copyWith(
        mode: mode,
        connectionStatus: ConnectionStatus.connected,
        localPlayerId: welcome.playerId,
        lanHostAddress: lanHostAddress,
        clearLanHostAddress: lanHostAddress == null,
      );
      return true;
    } catch (e) {
      await _teardownSessionOnly();
      state = state.copyWith(
        mode: MultiplayerMode.none,
        connectionStatus: ConnectionStatus.disconnected,
        isBusy: false,
        errorMessage: maskEndpointInError
            ? '无法连接到内置联机服务器，请检查网络或稍后重试'
            : '无法连接到服务器：$e',
      );
      return false;
    }
  }

  Future<bool> _waitForRoomSnapshot({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (state.room != null) {
      state = state.copyWith(isBusy: false);
      return true;
    }
    final client = _client;
    if (client == null) {
      state = state.copyWith(isBusy: false);
      return false;
    }

    final completer = Completer<bool>();
    late final StreamSubscription<ServerMessage> sub;
    sub = client.messages.listen((msg) {
      if (completer.isCompleted) return;
      if (msg is RoomSnapshotServerMessage) {
        completer.complete(true);
      } else if (msg is ErrorServerMessage) {
        completer.complete(false);
      }
    });

    try {
      final ok = await completer.future.timeout(
        timeout,
        onTimeout: () => false,
      );
      if (!ok && state.errorMessage == null) {
        state = state.copyWith(errorMessage: '加入房间超时，请检查房间码或网络');
      }
      state = state.copyWith(isBusy: false);
      if (!ok) {
        await leaveAndDisconnect();
      }
      return ok;
    } finally {
      await sub.cancel();
    }
  }

  void _onServerMessage(ServerMessage message) {
    final matchCtrl = ref.read(matchControllerProvider.notifier);

    switch (message) {
      case WelcomeServerMessage():
        state = state.copyWith(localPlayerId: message.playerId);
        return;

      case RoomSnapshotServerMessage():
        final prevPhase = state.room?.phase;
        final room = message.room;
        state = state.copyWith(room: room, clearErrorMessage: true);

        final pid = state.localPlayerId;
        if (room.phase == RoomPhase.inMatch && pid != null) {
          if (!matchCtrl.hasRemoteSession || prevPhase == RoomPhase.lobby) {
            final rematchLabel = room.hostPlayerId == pid ? '返回房间' : '等待房主重开';
            matchCtrl.attachRemoteSession(
              localPlayerId: pid,
              rematchLabel: rematchLabel,
              hostRules: room.config,
              onDispatchAction: (action) {
                _client?.sendGameAction(action);
              },
              onRematch: () {
                if (state.isHost) {
                  returnToLobby();
                } else {
                  state = state.copyWith(noticeMessage: '请等待房主点击「返回房间」开启下一局');
                }
              },
              onLeave: () {
                unawaited(leaveAndDisconnect());
              },
            );
          }
        } else if (room.phase == RoomPhase.lobby &&
            (prevPhase == RoomPhase.inMatch ||
                prevPhase == RoomPhase.postMatch)) {
          // Rematch transition back to lobby!
          matchCtrl.detachRemoteSession();
        }
        return;

      case MatchUpdateServerMessage():
        final pid = state.localPlayerId;
        final client = _client;
        if (pid == null || client == null) return;
        if (!matchCtrl.hasRemoteSession) {
          final isHost = state.room?.hostPlayerId == pid;
          matchCtrl.attachRemoteSession(
            localPlayerId: pid,
            rematchLabel: isHost ? '返回房间' : '等待房主重开',
            hostRules: state.room?.config ?? const RoomConfig(),
            onDispatchAction: (action) => _client?.sendGameAction(action),
            onRematch: () {
              if (state.isHost) returnToLobby();
            },
            onLeave: () => unawaited(leaveAndDisconnect()),
          );
        }
        final deadline = message.phaseDeadlineMs == null
            ? null
            : client.serverMsToLocalDateTime(message.phaseDeadlineMs!);
        final isHost = state.room?.hostPlayerId == pid;
        matchCtrl.applyRemoteMatchUpdate(
          seq: message.seq,
          authoritativeState: message.state,
          events: message.events,
          phaseDeadline: deadline,
          seatPresence: message.seatPresence,
          rematchLabel: isHost ? '返回房间' : '等待房主重开',
          hostRules: state.room?.config,
        );
        return;

      case ActionRejectedServerMessage():
        state = state.copyWith(noticeMessage: message.reason);
        return;

      case ErrorServerMessage():
        state = state.copyWith(errorMessage: message.message);
        if (message.code == 'kicked') {
          matchCtrl.detachRemoteSession();
          unawaited(_teardownSessionOnly());
          state = state.copyWith(
            mode: MultiplayerMode.none,
            connectionStatus: ConnectionStatus.disconnected,
            clearRoom: true,
            clearLocalPlayerId: true,
            clearLanHostAddress: true,
            errorMessage: message.message,
          );
        }
        return;

      case PongServerMessage():
        return;
    }
  }

  Future<void> _teardownSessionOnly() async {
    await _statusSub?.cancel();
    _statusSub = null;
    await _msgSub?.cancel();
    _msgSub = null;
    final client = _client;
    _client = null;
    await client?.dispose();

    _lanBroadcaster?.stop();
    _lanBroadcaster = null;

    final server = _lanServer;
    _lanServer = null;
    await server?.stop();
  }

  Future<void> _teardownAll() async {
    await stopLanScan();
    await _teardownSessionOnly();
  }
}

final multiplayerControllerProvider =
    NotifierProvider<MultiplayerController, MultiplayerSessionState>(
      MultiplayerController.new,
    );

/// Standalone connection status provider consumed by the outer [ConnectionOverlay].
/// Always reports [ConnectionStatus.connected] during single-player so [MatchScreen]
/// stays 100% decoupled from transport state.
final connectionStatusProvider = Provider<ConnectionStatus>((ref) {
  final mp = ref.watch(multiplayerControllerProvider);
  if (!mp.isInSession) return ConnectionStatus.connected;
  return mp.connectionStatus;
});

/// Parses a user-entered endpoint (e.g. `192.168.1.5`, `192.168.1.5:41236`,
/// `ws://...`, `wss://example.com`) into a normalized WebSocket [Uri].
Uri? parseMultiplayerEndpointUri(
  String rawInput, {
  bool defaultSecure = false,
  int defaultPort = kDefaultLanWsPort,
}) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) return null;

  String normalized = trimmed;
  if (!normalized.contains('://')) {
    normalized = '${defaultSecure ? 'wss' : 'ws'}://$normalized';
  }
  final parsed = Uri.tryParse(normalized);
  if (parsed == null || parsed.host.isEmpty) return null;

  final scheme = switch (parsed.scheme.toLowerCase()) {
    'http' => 'ws',
    'https' => 'wss',
    'ws' => 'ws',
    'wss' => 'wss',
    _ => null,
  };
  if (scheme == null) return null;

  final path = parsed.path.isEmpty || parsed.path == '/' ? '/ws' : parsed.path;
  final hasExplicitPort = parsed.hasPort;
  return Uri(
    scheme: scheme,
    host: parsed.host,
    port: hasExplicitPort ? parsed.port : (defaultSecure ? null : defaultPort),
    path: path,
  );
}
