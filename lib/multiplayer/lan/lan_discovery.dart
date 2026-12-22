import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/room_models.dart';
import '../protocol/protocol_version.dart';

/// UDP broadcast port used for zero-config LAN room discovery.
const int kLanDiscoveryPort = 41235;

/// Default TCP/WebSocket port used when hosting a LAN room on a device.
const int kDefaultLanWsPort = 41236;

/// Lightweight beacon advertised by a LAN host over UDP broadcast.
class LanRoomBeacon {
  const LanRoomBeacon({
    required this.roomCode,
    required this.hostName,
    required this.hostIp,
    required this.wsPort,
    required this.humanCount,
    required this.maxSeats,
    required this.phase,
    required this.protocolVersion,
    required this.lastSeen,
  });

  final String roomCode;
  final String hostName;
  final String hostIp;
  final int wsPort;
  final int humanCount;
  final int maxSeats;
  final RoomPhase phase;
  final int protocolVersion;
  final DateTime lastSeen;

  String get endpointDisplay => '$hostIp:$wsPort';
  Uri get wsUri => Uri.parse('ws://$hostIp:$wsPort/ws');

  Map<String, dynamic> toPayloadJson() => {
    'magic': 'wushu_brawl_lan_v1',
    'roomCode': roomCode,
    'hostName': hostName,
    'wsPort': wsPort,
    'humanCount': humanCount,
    'maxSeats': maxSeats,
    'phase': phase.name,
    'protocolVersion': protocolVersion,
  };

  static LanRoomBeacon? tryParse({
    required String raw,
    required String senderIp,
    DateTime? seenAt,
  }) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['magic'] != 'wushu_brawl_lan_v1') {
        return null;
      }
      return LanRoomBeacon(
        roomCode: decoded['roomCode'] as String,
        hostName: decoded['hostName'] as String,
        hostIp: senderIp,
        wsPort: (decoded['wsPort'] as num).toInt(),
        humanCount: (decoded['humanCount'] as num).toInt(),
        maxSeats: (decoded['maxSeats'] as num?)?.toInt() ?? 4,
        phase: RoomPhase.values.firstWhere(
          (p) => p.name == decoded['phase'],
          orElse: () => RoomPhase.lobby,
        ),
        protocolVersion:
            (decoded['protocolVersion'] as num?)?.toInt() ??
            kMultiplayerProtocolVersion,
        lastSeen: seenAt ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Resolves the device's best local IPv4 address for LAN peers to connect to.
Future<String?> resolveLocalLanIpv4() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    String? fallback;
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (ip.startsWith('192.168.') || ip.startsWith('10.')) {
          return ip;
        }
        if (ip.startsWith('172.')) {
          final parts = ip.split('.');
          final second = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
          if (second >= 16 && second <= 31) {
            return ip;
          }
        }
        fallback ??= ip;
      }
    }
    return fallback;
  } catch (_) {
    return null;
  }
}

/// Periodically broadcasts a LAN host's room metadata over UDP so peers on the
/// same Wi-Fi/hotspot discover it automatically without typing an IP address.
class LanBroadcaster {
  LanBroadcaster({
    required this.wsPort,
    required this.snapshotProvider,
    this.discoveryPort = kLanDiscoveryPort,
    this.interval = const Duration(milliseconds: 1200),
  });

  final int wsPort;
  final RoomSnapshot? Function() snapshotProvider;
  final int discoveryPort;
  final Duration interval;

  RawDatagramSocket? _socket;
  Timer? _timer;

  Future<void> start() async {
    if (_socket != null) return;
    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      _socket = socket;
      _sendOnce();
      _timer = Timer.periodic(interval, (_) => _sendOnce());
    } catch (_) {
      // LAN broadcast is best-effort; manual IP:port always works as fallback.
    }
  }

  void _sendOnce() {
    final socket = _socket;
    final snap = snapshotProvider();
    if (socket == null || snap == null) return;

    final hostSeat = snap.seatByPlayerId(snap.hostPlayerId);
    final payload = jsonEncode(
      LanRoomBeacon(
        roomCode: snap.roomCode,
        hostName: hostSeat?.name ?? '局域网房主',
        hostIp: '',
        wsPort: wsPort,
        humanCount: snap.humanCount,
        maxSeats: snap.seats.length,
        phase: snap.phase,
        protocolVersion: kMultiplayerProtocolVersion,
        lastSeen: DateTime.now(),
      ).toPayloadJson(),
    );
    final bytes = utf8.encode(payload);
    try {
      socket.send(bytes, InternetAddress('255.255.255.255'), discoveryPort);
    } catch (_) {
      // Ignore transient broadcast send failures (e.g. Wi-Fi switching).
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
  }
}

/// Listens for UDP LAN beacons and exposes a live, pruned list of rooms.
class LanScanner {
  LanScanner({
    this.discoveryPort = kLanDiscoveryPort,
    this.staleTimeout = const Duration(seconds: 5),
  });

  final int discoveryPort;
  final Duration staleTimeout;

  final StreamController<List<LanRoomBeacon>> _roomsCtrl =
      StreamController<List<LanRoomBeacon>>.broadcast();
  final Map<String, LanRoomBeacon> _discovered = {};

  RawDatagramSocket? _socket;
  Timer? _pruneTimer;
  bool _disposed = false;

  Stream<List<LanRoomBeacon>> get roomsStream => _roomsCtrl.stream;

  List<LanRoomBeacon> get currentRooms =>
      List<LanRoomBeacon>.unmodifiable(_discovered.values);

  Future<bool> start() async {
    if (_socket != null || _disposed) return true;
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      socket.broadcastEnabled = true;
      _socket = socket;

      socket.listen((event) {
        if (event != RawSocketEvent.read || _disposed) return;
        final datagram = socket.receive();
        if (datagram == null) return;
        final raw = utf8.decode(datagram.data, allowMalformed: true);
        final beacon = LanRoomBeacon.tryParse(
          raw: raw,
          senderIp: datagram.address.address,
        );
        if (beacon == null) return;
        _discovered['${beacon.hostIp}:${beacon.wsPort}'] = beacon;
        _emit();
      });

      _pruneTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        final cutoff = DateTime.now().subtract(staleTimeout);
        final before = _discovered.length;
        _discovered.removeWhere((_, b) => b.lastSeen.isBefore(cutoff));
        if (_discovered.length != before) {
          _emit();
        }
      });
      return true;
    } catch (_) {
      // Port busy or platform blocked UDP bind; user can still connect via manual IP:port.
      return false;
    }
  }

  void _emit() {
    if (!_roomsCtrl.isClosed) {
      _roomsCtrl.add(currentRooms);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _socket?.close();
    _socket = null;
    _discovered.clear();
    await _roomsCtrl.close();
  }
}
