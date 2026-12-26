import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/game_engine.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/projection/state_projector.dart';
import 'package:carrotjack/multiplayer/client/local_server_config.dart';
import 'package:carrotjack/multiplayer/client/mp_client.dart';
import 'package:carrotjack/multiplayer/lan/lan_discovery.dart';
import 'package:carrotjack/multiplayer/models/room_models.dart';
import 'package:carrotjack/multiplayer/protocol/mp_messages.dart';
import 'package:carrotjack/multiplayer/protocol/protocol_version.dart';
import 'package:carrotjack/multiplayer/server/room_actor.dart';
import 'package:carrotjack/multiplayer/server/ws_room_server.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/state/multiplayer_controller.dart';
import 'package:carrotjack/state/player_profile_provider.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/screens/multiplayer_entry_screen.dart';
import 'package:carrotjack/ui/screens/room_lobby_screen.dart';
import 'package:carrotjack/ui/screens/rules_settings_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/connection_overlay.dart';
import 'package:carrotjack/ui/widgets/enchantment_clock.dart';
import 'package:carrotjack/ui/widgets/player_info_dialog.dart';
import 'package:carrotjack/ui/widgets/tabletop_board.dart';

import '../helpers/screenshot_helper.dart';

class _StubMultiplayerController extends MultiplayerController {
  _StubMultiplayerController(this._initial);
  final MultiplayerSessionState _initial;

  @override
  MultiplayerSessionState build() => _initial;

  @override
  Future<void> startLanScan() async {}

  @override
  Future<void> stopLanScan() async {}

  @override
  Future<void> leaveAndDisconnect() async {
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
}

class _StubProfileNotifier extends PlayerProfileNotifier {
  _StubProfileNotifier(this._initial);
  final PlayerProfile _initial;

  @override
  PlayerProfile build() => _initial;
}

class _FixedMatchCtrl extends MatchController {
  _FixedMatchCtrl(this._initial);
  final GameState _initial;
  int proceedCalls = 0;

  @override
  GameState? build() => _initial;

  @override
  void proceedFromSettlement() {
    proceedCalls++;
  }
}

class _FixedUiMeta extends MatchUiMetaNotifier {
  _FixedUiMeta(this._initial);
  final MatchUiMeta _initial;

  @override
  MatchUiMeta build() => _initial;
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

        await captureScreenPng(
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

        await captureScreenPng(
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
        await captureScreenPng(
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
      tags: const ['screenshots'],
    );

    testWidgets(
      'Nickname edit dialog opens, cancels, and saves without TextEditingController disposal crash',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              playerProfileProvider.overrideWith(
                () => _StubProfileNotifier(
                  const PlayerProfile(deviceToken: 't1', nickname: '管理员'),
                ),
              ),
              multiplayerControllerProvider.overrideWith(
                () =>
                    _StubMultiplayerController(const MultiplayerSessionState()),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const MultiplayerEntryScreen(),
            ),
          ),
        );
        await tester.pump();

        // 1. Open dialog and tap 取消 -> pump past route exit animation -> zero crash!
        await tester.tap(find.text('代号：管理员'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('修改联机代号 // CALLSIGN'), findsOneWidget);

        await tester.tap(find.text('取消'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(find.text('代号：管理员'), findsOneWidget);

        // 2. Open dialog, enter new name, tap 保存 -> pump past exit animation -> updated & zero crash!
        await tester.tap(find.text('代号：管理员'));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.enterText(find.byType(TextField).last, '终末地管理');
        await tester.tap(find.text('保存'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(find.text('代号：终末地管理'), findsOneWidget);
      },
    );

    testWidgets(
      'Shop hides back to tabletop once ready, settlement shows countdown & ignores eliminated blockers, and settings marks AI host-managed',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Eliminated human never blocks settlement progression
        const seats = [
          SeatSetup(id: 'p0', name: '存活者', seatType: SeatType.human),
          SeatSetup(id: 'p1', name: '淘汰者', seatType: SeatType.human),
          SeatSetup(id: 'ai2', name: 'AI2', seatType: SeatType.ai),
          SeatSetup(id: 'ai3', name: 'AI3', seatType: SeatType.ai),
        ];
        final engine = GameEngine(seed: 12, seats: seats);
        while (engine.state.phase == GamePhase.resolvingStep) {
          engine.dispatch(const AdvanceStepRevealAction());
        }
        for (final p in engine.state.alivePlayers) {
          engine.dispatch(StandAction(playerId: p.id));
        }
        while (engine.state.phase == GamePhase.settlingEffects) {
          engine.dispatch(const AdvanceSettlementStepAction());
        }
        // Simulate p1 eliminated in this round -> p0 alone confirming proceeds to shop!
        final sPlayers = [...engine.state.players];
        sPlayers[1] = sPlayers[1].copyWith(hp: 0, eliminated: true);
        final settleState = engine.state.copyWith(players: sPlayers);
        final verifyEng = GameEngine.fromState(settleState, seed: 12);
        final afterP0 = verifyEng.dispatch(
          const ProceedFromSettlementAction(playerId: 'p0'),
        );
        expect(afterP0.phase, GamePhase.shop);

        // 2. Settlement overlay shows embedded countdown chip (5s suffix)
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('settle_countdown_scope'),
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchCtrl(settleState),
              ),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  MatchUiMeta(
                    localPlayerId: 'p0',
                    phaseDeadline: deadline,
                    hostRulesOverride: const MatchRulesConfig(),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.2,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.textContaining('后自动进入商店'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. Shop overlay closes cleanly to tabletop once local player is ready;
        //    tabletop & roster show 已就绪 for ready seats and 准备中 (roster only)
        //    for unready seats, clearing any stale 停牌 / 爆牌 flags.
        //    Note: p1 is eliminated in this fixture (shopState == null).
        final shopPlayers = [...afterP0.players];
        shopPlayers[0] = shopPlayers[0].copyWith(
          stood: true,
          shopState: shopPlayers[0].shopState!.copyWith(ready: true),
        );
        shopPlayers[2] = shopPlayers[2].copyWith(
          busted: true,
          shopState: shopPlayers[2].shopState!.copyWith(ready: true),
        );
        shopPlayers[3] = shopPlayers[3].copyWith(
          stood: true,
          shopState: shopPlayers[3].shopState!.copyWith(ready: false),
        );
        final shopReadyState = afterP0.copyWith(players: shopPlayers);
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('shop_ready_tabletop_scope'),
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchCtrl(shopReadyState),
              ),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  MatchUiMeta(
                    localPlayerId: 'p0',
                    phaseDeadline: DateTime.now().add(
                      const Duration(seconds: 40),
                    ),
                    hostRulesOverride: const MatchRulesConfig(),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.2,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('巫术商店 // SHOP'), findsNothing);
        expect(find.text('已就绪 · 等待其他玩家购物...'), findsOneWidget);
        expect(find.text('停牌'), findsNothing);
        expect(find.text('爆牌'), findsNothing);
        // 2 ready alive players (p0, p2) -> 2 on tabletop + 2 on roster = 4 total
        expect(find.text('已就绪'), findsNWidgets(4));
        // 1 unready alive player (p3) -> 0 on tabletop + 1 on roster = 1 total
        expect(find.text('准备中'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 4. RulesSettingsScreen clearly labels AI difficulty, fastAi, and animation speed as host-managed
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('mp_settings_scope'),
            overrides: [
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  const MatchUiMeta(
                    hostRulesOverride: MatchRulesConfig(
                      aiDifficulty: AiDifficulty.hard,
                      animationSpeed: AnimationSpeed.fast,
                      archetypeBoostPreset: ArchetypeBoostPreset.strong,
                    ),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const RulesSettingsScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('仅单机生效'), findsOneWidget);
        expect(find.text('房主统一控制'), findsNWidgets(2));
        expect(find.text('商店体系偏好'), findsOneWidget);
        expect(find.textContaining('当前 强定向'), findsOneWidget);
        expect(find.text('AI 极速演算（仅单机生效）'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    test('LocalServerConfig parses optional local JSON safely', () {
      expect(
        LocalServerConfig.parseDefaultCloudServerUrl(
          '{"defaultCloudServerUrl": "  ws://1.2.3.4:8080  "}',
        ),
        'ws://1.2.3.4:8080',
      );
      expect(LocalServerConfig.parseDefaultCloudServerUrl('{}'), '');
      expect(LocalServerConfig.parseDefaultCloudServerUrl('not-json'), '');
    });

    testWidgets(
      'Cloud tab keeps input blank and shows built-in server badge without exposing endpoint',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              playerProfileProvider.overrideWith(
                () => _StubProfileNotifier(
                  const PlayerProfile(
                    deviceToken: 't1',
                    nickname: '管理员',
                    hasBuiltInCloudServer: true,
                  ),
                ),
              ),
              multiplayerControllerProvider.overrideWith(
                () =>
                    _StubMultiplayerController(const MultiplayerSessionState()),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const MultiplayerEntryScreen(),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('好友异地开房'));
        await tester.pump();

        expect(find.text('已内置默认服 · 留空直连'), findsOneWidget);
        expect(find.text('留空默认连接内置联机服（也可填入自定义 wss:// 地址）'), findsOneWidget);
        final endpointField = tester.widget<TextField>(
          find.byType(TextField).first,
        );
        expect(endpointField.controller?.text, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Leaving RoomLobbyScreen pops only once back to MultiplayerEntryScreen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final navKey = GlobalKey<NavigatorState>();
        final lobbyState = MultiplayerSessionState(
          mode: MultiplayerMode.cloud,
          connectionStatus: ConnectionStatus.connected,
          localPlayerId: 'p0',
          room: const RoomSnapshot(
            roomCode: 'K7M9P2',
            phase: RoomPhase.lobby,
            hostPlayerId: 'p0',
            config: RoomConfig(),
            seats: [
              RoomSeat(
                seatIndex: 0,
                playerId: 'p0',
                name: '管理员',
                seatType: SeatType.human,
                presence: SeatPresence.online,
                isHost: true,
                ready: true,
              ),
              RoomSeat(
                seatIndex: 1,
                playerId: 'ai_1',
                name: '卡兹戴尔巫师',
                seatType: SeatType.ai,
                presence: SeatPresence.online,
                isHost: false,
                ready: true,
              ),
              RoomSeat(
                seatIndex: 2,
                playerId: 'ai_2',
                name: '佩丽卡助手',
                seatType: SeatType.ai,
                presence: SeatPresence.online,
                isHost: false,
                ready: true,
              ),
              RoomSeat(
                seatIndex: 3,
                playerId: 'ai_3',
                name: '罗德岛书记',
                seatType: SeatType.ai,
                presence: SeatPresence.online,
                isHost: false,
                ready: true,
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              playerProfileProvider.overrideWith(
                () => _StubProfileNotifier(
                  const PlayerProfile(deviceToken: 't1', nickname: '管理员'),
                ),
              ),
              multiplayerControllerProvider.overrideWith(
                () => _StubMultiplayerController(lobbyState),
              ),
            ],
            child: MaterialApp(
              navigatorKey: navKey,
              theme: buildEndfieldTheme(),
              home: const Scaffold(body: Center(child: Text('HOME_SENTINEL'))),
            ),
          ),
        );
        await tester.pump();

        // Push MultiplayerEntryScreen -> RoomLobbyScreen (same stack as real app)
        navKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const MultiplayerEntryScreen(),
          ),
        );
        await tester.pumpAndSettle();
        navKey.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const RoomLobbyScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.text('退出房间'), findsOneWidget);

        // Tap 退出房间 -> must pop ONCE to MultiplayerEntryScreen, NOT Home!
        await tester.tap(find.text('退出房间'));
        await tester.pumpAndSettle();
        expect(find.text('联机对战 // MULTIPLAYER LINK'), findsOneWidget);
        expect(find.text('HOME_SENTINEL'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Eliminated single-player spectator proceeds from settlement and shop deck hides temporary cards',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Single-player: only human is eliminated (requiredCount == 0), 2 AIs remain alive.
        final engine = GameEngine(seed: 11);
        final base = engine.state;
        final eliminatedHuman = base.players[0].copyWith(hp: 0);
        final spSettlement = base.copyWith(
          phase: GamePhase.roundSettlement,
          players: [
            eliminatedHuman,
            base.players[1],
            base.players[2],
            base.players[3],
          ],
          lastSettlement: RoundSettlementRecord(
            roundNumber: 1,
            results: [
              PlayerRoundResult(
                playerId: eliminatedHuman.id,
                playerName: eliminatedHuman.name,
                rank: 4,
                busted: true,
                basePoints: 24,
                extraPoints: 0,
                finalPoints: 24,
                pointLimit: 21,
                hpDelta: -1,
                goldDelta: 0,
                hpAfter: 0,
                handSnapshot: const [],
                notes: const [],
              ),
            ],
          ),
        );

        final ctrl = _FixedMatchCtrl(spSettlement);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              matchControllerProvider.overrideWith(() => ctrl),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  MatchUiMeta(localPlayerId: eliminatedHuman.id),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.2,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('继续观战'), findsOneWidget);

        await tester.tap(find.text('继续观战'));
        await tester.pump();
        expect(ctrl.proceedCalls, 1);

        // 2. Shop phase deck modal only displays permanentDeck (excludes last round's temporary cards).
        const tempCard = PlayingCard(
          id: 'temp_three_1',
          suit: CardSuit.heart,
          rank: CardRank.three,
          enchantment: CardEnchantment.gold,
          isTemporary: true,
        );
        final shopHuman = base.players[0].copyWith(
          drawPile: [...base.players[0].drawPile, tempCard],
          hand: const [tempCard],
        );
        final shopState = base.copyWith(
          phase: GamePhase.shop,
          players: [
            shopHuman,
            base.players[1],
            base.players[2],
            base.players[3],
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.2,
              child: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: EndfieldButton(
                      label: '打开牌库',
                      onPressed: () => showPlayerInfoDialog(
                        ctx,
                        player: shopHuman,
                        gameState: shopState,
                        initialTab: PlayerInfoTab.deck,
                        localPlayerId: shopHuman.id,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.text('打开牌库'));
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.text('总计 ${shopHuman.permanentDeck.length} 张'),
          findsOneWidget,
        );
        expect(find.text('临'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Relative Perspective & Data-Driven HUD', () {
    test(
      'TabletopBoard seat <-> visual slot mapping is bijective and clockwise',
      () {
        for (int localSeat = 0; localSeat < 4; localSeat++) {
          // Local player always maps to visual slot 0 (bottom)
          expect(TabletopBoard.toVisualSlot(localSeat, localSeat), 0);
          expect(TabletopBoard.toAbsoluteSeat(0, localSeat), localSeat);
          for (int slot = 0; slot < 4; slot++) {
            final abs = TabletopBoard.toAbsoluteSeat(slot, localSeat);
            expect(TabletopBoard.toVisualSlot(abs, localSeat), slot);
          }
        }
      },
    );

    testWidgets(
      'MatchScreen renders non-0 local seat at bottom with countdown, offline, and lockedHidden status without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const seats = [
          SeatSetup(id: 'p0', name: '零号房主', seatType: SeatType.human),
          SeatSetup(id: 'p1', name: '一号好友', seatType: SeatType.human),
          SeatSetup(id: 'p2', name: '二号自己', seatType: SeatType.human),
          SeatSetup(id: 'p3', name: '三号好友', seatType: SeatType.human),
        ];
        final engine = GameEngine(seed: 33, seats: seats);
        while (engine.state.phase == GamePhase.resolvingStep) {
          engine.dispatch(const AdvanceStepRevealAction());
        }
        // p0 already decided -> projected to lockedHidden for viewer p2
        engine.dispatch(const DrawCardAction(playerId: 'p0'));
        final projectedForP2 = StateProjector.projectForViewer(
          engine.state,
          'p2',
        );

        final deadline = DateTime.now().add(const Duration(seconds: 12));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchCtrl(projectedForP2),
              ),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  MatchUiMeta(
                    localPlayerId: 'p2',
                    phaseDeadline: deadline,
                    seatPresence: const {'p3': SeatPresence.offline},
                    rematchLabel: '返回房间',
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        final board = tester.widget<TabletopBoard>(find.byType(TabletopBoard));
        expect(board.localSeatIndex, 2);
        expect(board.localPlayerId, 'p2');

        // Data-driven HUD badges visible: countdown, offline chip, lockedHidden -> 已决策
        expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
        expect(find.text('离线'), findsOneWidget);
        expect(find.text('已决策'), findsWidgets);
        // Local player (Seat 2) can still act -> HIT / STAND visible
        expect(find.text('抽牌  HIT'), findsOneWidget);
        expect(find.text('停牌 STAND'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MatchScreen renders spectator card cleanly when local player is eliminated mid-match',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 360));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const seats = [
          SeatSetup(id: 'p0', name: '甲', seatType: SeatType.human),
          SeatSetup(id: 'p1', name: '乙', seatType: SeatType.human),
          SeatSetup(id: 'p2', name: '丙', seatType: SeatType.human),
          SeatSetup(id: 'p3', name: '丁', seatType: SeatType.ai),
        ];
        final engine = GameEngine(seed: 55, seats: seats);
        while (engine.state.phase == GamePhase.resolvingStep) {
          engine.dispatch(const AdvanceStepRevealAction());
        }
        final players = [...engine.state.players];
        players[1] = players[1].copyWith(
          hp: 0,
          eliminated: true,
          eliminatedRound: 1,
        );
        final spectateState = engine.state.copyWith(players: players);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchCtrl(spectateState),
              ),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  const MatchUiMeta(localPlayerId: 'p1'),
                ),
              ),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('观战中 // SPECTATING'), findsOneWidget);
        expect(find.text('抽牌  HIT'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
