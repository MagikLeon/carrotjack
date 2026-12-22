import 'dart:io';

import 'package:wushu_brawl/multiplayer/protocol/protocol_version.dart';
import 'package:wushu_brawl/multiplayer/server/room_actor.dart';
import 'package:wushu_brawl/multiplayer/server/ws_room_server.dart';

/// Standalone pure-Dart cloud room server entrypoint for 巫术乱斗.
///
/// Usage:
///   dart run bin/wushu_server.dart [--port 8080] [--host 0.0.0.0]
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
    '[wushu_server] listening on ws://$host:$boundPort/ws '
    '(health: http://$host:$boundPort/health, protocol: v$kMultiplayerProtocolVersion)',
  );

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('[wushu_server] received $signal, shutting down...');
    await server.stop();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
