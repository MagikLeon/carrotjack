import 'dart:io';

import 'package:carrotjack/multiplayer/protocol/protocol_version.dart';
import 'package:carrotjack/multiplayer/server/room_actor.dart';
import 'package:carrotjack/multiplayer/server/ws_room_server.dart';

/// Standalone pure-Dart cloud room server entrypoint for 巫数乱斗：改 (carrotjack).
///
/// Usage:
///   dart run bin/carrotjack_server.dart [--port 8080] [--host 0.0.0.0]
/// Environment variables:
///   PORT (default: 8080), HOST (default: 0.0.0.0)
Future<void> main(List<String> args) async {
  int port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  String host = Platform.environment['HOST'] ?? '0.0.0.0';

  for (int i = 0; i < args.length; i++) {
    final arg = args[i];
    if ((arg == '--port' || arg == '-p') && i + 1 < args.length) {
      port = int.tryParse(args[++i]) ?? port;
    } else if ((arg == '--host' || arg == '-h') && i + 1 < args.length) {
      host = args[++i];
    }
  }

  final server = WsRoomServer(
    singleRoomMode: false,
    allowHostTransfer: true,
    timing: RoomTimingConfig.standard,
  );

  final boundPort = await server.start(
    bindAddress: InternetAddress(host),
    port: port,
  );
  stdout.writeln(
    '[carrotjack_server] listening on ws://$host:$boundPort/ws '
    '(health: http://$host:$boundPort/health, protocol: v$kMultiplayerProtocolVersion)',
  );

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('[carrotjack_server] received $signal, shutting down...');
    await server.stop();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
