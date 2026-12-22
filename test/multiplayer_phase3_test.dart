import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wushu_brawl/engine/config/game_balance_config.dart';
import 'package:wushu_brawl/engine/models/player_model.dart';
import 'package:wushu_brawl/multiplayer/client/mp_client.dart';
import 'package:wushu_brawl/multiplayer/lan/lan_discovery.dart';
import 'package:wushu_brawl/multiplayer/models/room_models.dart';
import 'package:wushu_brawl/multiplayer/protocol/mp_messages.dart';
import 'package:wushu_brawl/multiplayer/protocol/protocol_version.dart';
import 'package:wushu_brawl/multiplayer/server/room_actor.dart';
import 'package:wushu_brawl/multiplayer/server/ws_room_server.dart';
import 'package:wushu_brawl/state/multiplayer_controller.dart';
import 'package:wushu_brawl/state/player_profile_provider.dart';
import 'package:wushu_brawl/ui/screens/multiplayer_entry_screen.dart';
import 'package:wushu_brawl/ui/screens/room_lobby_screen.dart';
import 'package:wushu_brawl/ui/theme/endfield_theme.dart';
import 'package:wushu_brawl/ui/widgets/connection_overlay.dart';

class _StubMultiplayerController extends MultiplayerController {
  _StubMultiplayerController(this._initial);
  final MultiplayerSessionState _initial;

  @override
  MultiplayerSessionState build() => _initial;

  @override
  Future<void> startLanScan() async {}

  @override
  Future<void> stopLanScan() async {}
}

class _StubProfileNotifier extends PlayerProfileNotifier {
  _StubProfileNotifier(this._initial);
  final PlayerProfile _initial;

  @override
  PlayerProfile build() => _initial;
}

bool _mpFontsLoaded = false;

Future<void> _loadMpPreviewFonts() async {
  if (_mpFontsLoaded) return;
  _mpFontsLoaded = true;
  final fontCandidates = [
    (
      'Microsoft YaHei',
      [r'C:\Windows\Fonts\msyh.ttc', r'C:\Windows\Fonts\msyhbd.ttc'],
    ),
    (
      'MaterialIcons',
      [
        r'C:\tools\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf',
      ],
    ),
  ];
  for (final (family, paths) in fontCandidates) {
    final loader = FontLoader(family);
    bool added = false;
    for (final p in paths) {
      final f = File(p);
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
        added = true;
      }
    }
    if (added) {
      await loader.load();
    }
  }
}

Future<void> _captureScreenPng(
  WidgetTester tester, {
  required Size size,
  required Widget widget,
  required String fileName,
}) async {
  await tester.runAsync(_loadMpPreviewFonts);
  final boundaryKey = GlobalKey();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildEndfieldTheme(),
        home: widget,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
  expect(tester.takeException(), isNull);

  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('test_screenshots');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    File('${dir.path}${Platform.pathSeparator}$fileName')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  group('Endpoint Parser & LAN Beacon Codec', () {
    test(
      'parseMultiplayerEndpointUri normalizes LAN & Cloud inputs cleanly',
      () {
        expect(
          parseMultiplayerEndpointUri(
            '192.168.1.8',
            defaultSecure: false,
          ).toString(),
          'ws://192.168.1.8:41236/ws',
        );
        expect(
          parseMultiplayerEndpointUri(
            '192.168.1.8:9000',
            defaultSecure: false,
          ).toString(),
          'ws://192.168.1.8:9000/ws',
        );
        expect(
          parseMultiplayerEndpointUri(
            'play.example.com',
            defaultSecure: true,
          ).toString(),
          'wss://play.example.com/ws',
        );
        expect(
          parseMultiplayerEndpointUri(
            'https://play.example.com/custom',
            defaultSecure: true,
          ).toString(),
          'wss://play.example.com/custom',
        );
        expect(parseMultiplayerEndpointUri('   '), isNull);
      },
    );

    test('LanRoomBeacon round-trips payload JSON cleanly', () {
      final raw = jsonEncode(
        LanRoomBeacon(
          roomCode: 'AB23CD',
          hostName: '管理员',
          hostIp: '',
          wsPort: kDefaultLanWsPort,
          humanCount: 2,
          maxSeats: 4,
          phase: RoomPhase.lobby,
          protocolVersion: kMultiplayerProtocolVersion,
          lastSeen: DateTime.now(),
        ).toPayloadJson(),
      );
      final parsed = LanRoomBeacon.tryParse(
        raw: raw,
        senderIp: '192.168.31.12',
      );
      expect(parsed, isNotNull);
      expect(parsed!.roomCode, 'AB23CD');
      expect(parsed.hostIp, '192.168.31.12');
      expect(parsed.wsUri.toString(), 'ws://192.168.31.12:41236/ws');
    });
  });

  group('MpClient Real WebSocket Transport', () {
    test('MpClient connects to WsRoomServer, creates a room, and disconnects cleanly', () async {
      final server = WsRoomServer(timing: RoomTimingConfig.fastTest);
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final client = MpClient(enableAutoReconnect: false);
      addTearDown(client.dispose);

      final welcome = await client.connect(
        uri: Uri.parse('ws://127.0.0.1:$port/ws'),
        deviceToken: 'mp_cli_1',
        nickname: '客户端甲',
      );
      expect(welcome.playerId, isNotEmpty);
      expect(client.status, ConnectionStatus.connected);

      final roomFuture = client.messages.firstWhere(
        (m) => m is RoomSnapshotServerMessage,
      );
      client.send(const CreateRoomClientMessage());
      final snapMsg = (await roomFuture) as RoomSnapshotServerMessage;
      expect(snapMsg.room.roomCode.length, 6);
      expect(snapMsg.room.hostPlayerId, welcome.playerId);

      await client.disconnect();
      expect(client.status, ConnectionStatus.disconnected);
    });
  });

  group('Multiplayer UI Screens & ConnectionOverlay', () {
    testWidgets(
      'ConnectionOverlay is invisible when connected and shows reconnect modal when reconnecting',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // Connected (single-player default) -> zero overlay
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              multiplayerControllerProvider.overrideWith(
                () =>
                    _StubMultiplayerController(const MultiplayerSessionState()),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const ConnectionOverlay(
                child: Scaffold(body: Center(child: Text('TABLE_CONTENT'))),
              ),
            ),
          ),
        );
        expect(find.text('TABLE_CONTENT'), findsOneWidget);
        expect(find.text('立即重连'), findsNothing);

        // Reconnecting -> YHMX overlay visible
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('reconnecting_scope'),
            overrides: [
              multiplayerControllerProvider.overrideWith(
                () => _StubMultiplayerController(
                  const MultiplayerSessionState(
                    mode: MultiplayerMode.cloud,
                    connectionStatus: ConnectionStatus.reconnecting,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const ConnectionOverlay(
                child: Scaffold(body: Center(child: Text('TABLE_CONTENT'))),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('链路波动 // RECONNECTING'), findsOneWidget);
        expect(find.text('立即重连'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MultiplayerEntryScreen & RoomLobbyScreen render cleanly on 915x412 and 800x360',
      (tester) async {
        final sampleBeacon = LanRoomBeacon(
          roomCode: 'WK79MP',
          hostName: '管理员',
          hostIp: '192.168.1.18',
          wsPort: kDefaultLanWsPort,
          humanCount: 2,
          maxSeats: 4,
          phase: RoomPhase.lobby,
          protocolVersion: kMultiplayerProtocolVersion,
          lastSeen: DateTime.now(),
        );

        final entryState = MultiplayerSessionState(
          isScanningLan: true,
          discoveredLanRooms: [sampleBeacon],
        );

        await _captureScreenPng(
          tester,
          size: const Size(915, 412),
          fileName: 'mp_entry_915x412.png',
          widget: ProviderScope(
            overrides: [
              playerProfileProvider.overrideWith(
                () => _StubProfileNotifier(
                  const PlayerProfile(deviceToken: 't1', nickname: '管理员'),
                ),
              ),
              multiplayerControllerProvider.overrideWith(
                () => _StubMultiplayerController(entryState),
              ),
            ],
            child: const MultiplayerEntryScreen(),
          ),
        );

        final lobbyRoom = const RoomSnapshot(
          roomCode: 'WK79MP',
          phase: RoomPhase.lobby,
          hostPlayerId: 'p_1',
          config: RoomConfig(
            aiDifficulty: AiDifficulty.normal,
            timerPreset: TurnTimerPreset.standard,
          ),
          seats: [
            RoomSeat(
              seatIndex: 0,
              seatType: SeatType.human,
              name: '管理员',
              playerId: 'p_1',
              ready: true,
              isHost: true,
            ),
            RoomSeat(
              seatIndex: 1,
              seatType: SeatType.human,
              name: '塞什卡好友',
              playerId: 'p_2',
              ready: true,
            ),
            RoomSeat(
              seatIndex: 2,
              seatType: SeatType.ai,
              name: '卡兹戴尔巫师',
              ready: true,
            ),
            RoomSeat(
              seatIndex: 3,
              seatType: SeatType.ai,
              name: '佩丽卡助手',
              ready: true,
            ),
          ],
        );

        final lobbyState = MultiplayerSessionState(
          mode: MultiplayerMode.lanHost,
          connectionStatus: ConnectionStatus.connected,
          localPlayerId: 'p_1',
          lanHostAddress: '192.168.1.18:41236',
          room: lobbyRoom,
        );

        await _captureScreenPng(
          tester,
          size: const Size(915, 412),
          fileName: 'mp_lobby_915x412.png',
          widget: ProviderScope(
            overrides: [
              multiplayerControllerProvider.overrideWith(
                () => _StubMultiplayerController(lobbyState),
              ),
            ],
            child: const RoomLobbyScreen(),
          ),
        );

        // Compact 800x360 zero-overflow verification
        await _captureScreenPng(
          tester,
          size: const Size(800, 360),
          fileName: 'mp_lobby_800x360.png',
          widget: ProviderScope(
            overrides: [
              multiplayerControllerProvider.overrideWith(
                () => _StubMultiplayerController(lobbyState),
              ),
            ],
            child: const RoomLobbyScreen(),
          ),
        );
      },
    );
  });
}
