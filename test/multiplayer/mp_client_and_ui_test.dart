import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/game_engine.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/projection/state_projector.dart';
import 'package:carrotjack/multiplayer/client/local_server_config.dart';
import 'package:carrotjack/multiplayer/client/mp_client.dart';
import 'package:carrotjack/multiplayer/lan/lan_discovery.dart';
import 'package:carrotjack/multiplayer/models/room_models.dart';
import 'package:carrotjack/multiplayer/protocol/mp_messages.dart';
import 'package:carrotjack/multiplayer/protocol/protocol_version.dart';
import 'package:carrotjack/multiplayer/server/room_actor.dart';
import 'package:carrotjack/multiplayer/server/ws_room_server.dart';
import 'package:carrotjack/state/local_json_store.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/state/multiplayer_controller.dart';
import 'package:carrotjack/state/player_profile_provider.dart';
import 'package:carrotjack/ui/screens/home_screen.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/screens/multiplayer_entry_screen.dart';
import 'package:carrotjack/ui/screens/room_lobby_screen.dart';
import 'package:carrotjack/ui/screens/rules_settings_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/connection_overlay.dart';
import 'package:carrotjack/ui/widgets/enchantment_clock.dart';
import 'package:carrotjack/ui/widgets/pack_loot_overlay.dart';
import 'package:carrotjack/ui/widgets/player_info_dialog.dart';
import 'package:carrotjack/ui/widgets/tabletop_board.dart';

import '../helpers/screenshot_helper.dart';

class _MemoryLocalJsonStore implements LocalJsonStore {
  final Map<String, String> files = {};

  @override
  Future<Map<String, dynamic>?> read(String fileName) async {
    final raw = files[fileName];
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  @override
  Future<void> write(String fileName, Map<String, dynamic> data) async {
    files[fileName] = jsonEncode(data);
  }
}

class _StubMultiplayerController extends MultiplayerController {
  _StubMultiplayerController(this._initial);
  final MultiplayerSessionState _initial;
  final List<RoomConfig> updatedConfigs = [];

  @override
  MultiplayerSessionState build() => _initial;

  @override
  Future<void> startLanScan() async {}

  @override
  Future<void> stopLanScan() async {}

  @override
  void updateRoomConfig(RoomConfig config) {
    updatedConfigs.add(config);
    final room = state.room;
    if (room != null) {
      state = state.copyWith(
        room: RoomSnapshot(
          roomCode: room.roomCode,
          phase: room.phase,
          hostPlayerId: room.hostPlayerId,
          config: config,
          seats: room.seats,
          matchSeq: room.matchSeq,
        ),
      );
    }
  }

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

    test(
      'Host updating CardPoolMode broadcasts to guest and starts reverie match',
      () async {
        final server = WsRoomServer(timing: RoomTimingConfig.fastTest);
        final port = await server.start(
          bindAddress: InternetAddress.loopbackIPv4,
        );
        addTearDown(server.stop);

        final host = MpClient(enableAutoReconnect: false);
        final guest = MpClient(enableAutoReconnect: false);
        addTearDown(host.dispose);
        addTearDown(guest.dispose);

        final uri = Uri.parse('ws://127.0.0.1:$port/ws');
        await host.connect(uri: uri, deviceToken: 'pool_h', nickname: '房主');
        await guest.connect(uri: uri, deviceToken: 'pool_g', nickname: '队友');

        final hostCreated = host.messages.firstWhere(
          (m) => m is RoomSnapshotServerMessage,
        );
        host.send(const CreateRoomClientMessage());
        final roomCode =
            ((await hostCreated) as RoomSnapshotServerMessage).room.roomCode;

        final guestJoined = guest.messages.firstWhere(
          (m) => m is RoomSnapshotServerMessage && m.room.roomCode == roomCode,
        );
        guest.send(JoinRoomClientMessage(roomCode: roomCode));
        final initialGuestSnap =
            (await guestJoined) as RoomSnapshotServerMessage;
        expect(initialGuestSnap.room.config.cardPoolMode, CardPoolMode.classic);

        final hostUpdated = host.messages.firstWhere(
          (m) =>
              m is RoomSnapshotServerMessage &&
              m.room.config.cardPoolMode == CardPoolMode.reverie &&
              m.room.config.enableRoundModifiers,
        );
        final guestUpdated = guest.messages.firstWhere(
          (m) =>
              m is RoomSnapshotServerMessage &&
              m.room.config.cardPoolMode == CardPoolMode.reverie &&
              m.room.config.enableRoundModifiers,
        );
        host.send(
          const UpdateRoomConfigClientMessage(
            config: RoomConfig(
              cardPoolMode: CardPoolMode.reverie,
              enableRoundModifiers: true,
            ),
          ),
        );
        final hostSnap = (await hostUpdated) as RoomSnapshotServerMessage;
        final guestSnap = (await guestUpdated) as RoomSnapshotServerMessage;
        expect(hostSnap.room.config.cardPoolMode, CardPoolMode.reverie);
        expect(hostSnap.room.config.enableRoundModifiers, isTrue);
        expect(guestSnap.room.config.cardPoolMode, CardPoolMode.reverie);
        expect(guestSnap.room.config.enableRoundModifiers, isTrue);

        final guestReadySnap = host.messages.firstWhere(
          (m) => m is RoomSnapshotServerMessage && m.room.allNonHostHumansReady,
        );
        guest.send(const SetReadyClientMessage(ready: true));
        await guestReadySnap;

        final guestMatchUpdate = guest.messages.firstWhere(
          (m) => m is MatchUpdateServerMessage,
        );
        host.send(const StartMatchClientMessage());
        final matchMsg = (await guestMatchUpdate) as MatchUpdateServerMessage;
        expect(matchMsg.state.config.cardPoolMode, CardPoolMode.reverie);
        expect(matchMsg.state.config.enableRoundModifiers, isTrue);
      },
    );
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
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.points,
            enableRoundModifiers: true,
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

        // 4. RulesSettingsScreen clearly labels match format, card pool mode,
        //    round modifiers, AI difficulty, animation speed, archetype boost,
        //    and fastAi as host-managed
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
                      cardPoolMode: CardPoolMode.reverie,
                      matchFormat: MatchFormat.points,
                      enableRoundModifiers: true,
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
        expect(find.text('仅单机生效'), findsNothing);
        expect(find.text('房主统一控制'), findsNWidgets(6));
        expect(find.text('赛制模式'), findsOneWidget);
        expect(find.textContaining('当前 定轮积分'), findsOneWidget);
        expect(find.text('卡池模式'), findsOneWidget);
        expect(find.textContaining('当前 狂想'), findsOneWidget);
        expect(find.text('牌局异变'), findsOneWidget);
        expect(find.textContaining('当前 开启'), findsOneWidget);
        expect(find.text('商店体系偏好'), findsOneWidget);
        expect(find.textContaining('当前 强定向'), findsOneWidget);
        expect(find.text('AI 极速演算（仅单机生效）'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RulesSettingsScreen dims and disables dial HP badge switch during an active points match',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 360));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final pointsEngine = GameEngine(
          seed: 77,
          config: const GameBalanceConfig(matchFormat: MatchFormat.points),
        );
        final container = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(
              () => _FixedMatchCtrl(pointsEngine.state),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const RulesSettingsScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // Scroll left-side rules ListView down to verify Sections 05, 06, 07 are rendered.
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('定轮积分赛制（8 轮）'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('狂想附术·火种'), findsOneWidget);
        expect(find.text('牌局异变（9 种全局事件）'), findsOneWidget);

        // Scroll right-side settings down to dial HP badge toggle.
        final rightScroll = find.byType(SingleChildScrollView).first;
        await tester.drag(rightScroll, const Offset(0, -560));
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('表盘数字血量徽章'), findsOneWidget);
        expect(find.text('仅生存淘汰生效'), findsOneWidget);
        expect(find.textContaining('仅生存淘汰模式生效，定轮积分模式常驻显示数字积分'), findsOneWidget);

        final switches = tester
            .widgetList<Switch>(find.byType(Switch))
            .toList();
        expect(switches.last.onChanged, isNull);
        expect(container.read(appSettingsProvider).showDialHpBadge, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RoomLobbyScreen lets host switch MatchFormat & CardPoolMode on 800x360 while keeping guest read-only',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 360));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const baseRoom = RoomSnapshot(
          roomCode: 'RV21MP',
          phase: RoomPhase.lobby,
          hostPlayerId: 'p_1',
          config: RoomConfig(),
          seats: [
            RoomSeat(
              seatIndex: 0,
              seatType: SeatType.human,
              name: '房主',
              playerId: 'p_1',
              ready: true,
              isHost: true,
            ),
            RoomSeat(
              seatIndex: 1,
              seatType: SeatType.human,
              name: '队友',
              playerId: 'p_2',
              ready: false,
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

        final hostCtrl = _StubMultiplayerController(
          const MultiplayerSessionState(
            mode: MultiplayerMode.cloud,
            connectionStatus: ConnectionStatus.connected,
            localPlayerId: 'p_1',
            room: baseRoom,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              multiplayerControllerProvider.overrideWith(() => hostCtrl),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const RoomLobbyScreen(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('赛制模式'), findsOneWidget);
        expect(find.text(MatchFormat.survival.description), findsOneWidget);
        expect(find.text('卡池模式'), findsOneWidget);
        expect(find.text(CardPoolMode.classic.description), findsOneWidget);
        expect(find.text('牌局异变'), findsOneWidget);

        await tester.tap(find.text('定轮积分'));
        await tester.pump();
        expect(hostCtrl.updatedConfigs, hasLength(1));
        expect(hostCtrl.updatedConfigs.last.matchFormat, MatchFormat.points);
        expect(hostCtrl.updatedConfigs.last.enableRoundModifiers, isFalse);
        expect(find.text(MatchFormat.points.description), findsOneWidget);

        // Switching to Reverie auto-enables round modifiers
        await tester.tap(find.text('狂想'));
        await tester.pump();
        expect(hostCtrl.updatedConfigs, hasLength(2));
        expect(hostCtrl.updatedConfigs.last.cardPoolMode, CardPoolMode.reverie);
        expect(hostCtrl.updatedConfigs.last.matchFormat, MatchFormat.points);
        expect(hostCtrl.updatedConfigs.last.enableRoundModifiers, isTrue);
        expect(find.text(CardPoolMode.reverie.description), findsOneWidget);

        // Host can manually override round modifiers independently of Reverie
        final lobbyModRow = find.byKey(const Key('lobby_round_modifiers_row'));
        await tester.tap(
          find.descendant(of: lobbyModRow, matching: find.text('关闭')),
        );
        await tester.pump();
        expect(hostCtrl.updatedConfigs, hasLength(3));
        expect(hostCtrl.updatedConfigs.last.cardPoolMode, CardPoolMode.reverie);
        expect(hostCtrl.updatedConfigs.last.enableRoundModifiers, isFalse);

        // Non-host guest sees synced Points + Reverie + Modifiers config and cannot mutate it
        final guestCtrl = _StubMultiplayerController(
          MultiplayerSessionState(
            mode: MultiplayerMode.cloud,
            connectionStatus: ConnectionStatus.connected,
            localPlayerId: 'p_2',
            room: RoomSnapshot(
              roomCode: baseRoom.roomCode,
              phase: baseRoom.phase,
              hostPlayerId: baseRoom.hostPlayerId,
              config: baseRoom.config.copyWith(
                matchFormat: MatchFormat.points,
                cardPoolMode: CardPoolMode.reverie,
                enableRoundModifiers: true,
              ),
              seats: baseRoom.seats,
            ),
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('guest_lobby_scope'),
            overrides: [
              multiplayerControllerProvider.overrideWith(() => guestCtrl),
            ],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const RoomLobbyScreen(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text(MatchFormat.points.description), findsOneWidget);
        expect(find.text(CardPoolMode.reverie.description), findsOneWidget);
        expect(find.text('第 2 轮起触发异变（积分 3 次 / 生存间隔 1～2 轮）'), findsOneWidget);
        await tester.tap(find.text('生存淘汰'), warnIfMissed: false);
        await tester.tap(find.text('经典'), warnIfMissed: false);
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('lobby_round_modifiers_row')),
            matching: find.text('关闭'),
          ),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(guestCtrl.updatedConfigs, isEmpty);
        expect(find.text(MatchFormat.points.description), findsOneWidget);
        expect(find.text(CardPoolMode.reverie.description), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HomeScreen and RulesSettingsScreen keep MatchFormat, CardPoolMode, and AI difficulty synchronized in single-player',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 360));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.08,
                child: HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          container.read(appSettingsProvider).matchFormat,
          MatchFormat.survival,
        );
        expect(
          container.read(appSettingsProvider).cardPoolMode,
          CardPoolMode.classic,
        );
        expect(
          container.read(appSettingsProvider).enableRoundModifiers,
          isFalse,
        );
        expect(
          find.byKey(const Key('home_match_format_survival')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('home_match_format_points')),
          findsOneWidget,
        );
        expect(find.text('淘汰'), findsOneWidget);
        expect(find.text('积分'), findsOneWidget);
        expect(find.text('经典'), findsOneWidget);
        expect(find.text('狂想'), findsOneWidget);
        expect(find.text('简单'), findsNothing);
        expect(find.text('困难'), findsNothing);
        expect(
          find.textContaining('55+10 祝福 · 11 卡包变化 · 4+1 附术 · 9 异变'),
          findsOneWidget,
        );
        expect(find.text('经典 · 淘汰 · AI普通'), findsOneWidget);
        expect(find.text('赛制 · AI 难度 · 音效'), findsOneWidget);

        // Toggle to Points + Reverie on HomeScreen -> auto-enables round modifiers & updates sublabel
        await tester.tap(find.byKey(const Key('home_match_format_points')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('home_card_pool_reverie')));
        await tester.pump();
        expect(
          container.read(appSettingsProvider).matchFormat,
          MatchFormat.points,
        );
        expect(
          container.read(appSettingsProvider).cardPoolMode,
          CardPoolMode.reverie,
        );
        expect(
          container.read(appSettingsProvider).enableRoundModifiers,
          isTrue,
        );
        expect(find.text('狂想 · 积分 · 异变 · AI普通'), findsOneWidget);

        await tester.tap(find.text('规则与设置'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('赛制模式'), findsOneWidget);
        expect(
          find.text('${MatchFormat.points.description} · 单机修改于下局生效'),
          findsOneWidget,
        );
        expect(find.text('卡池模式'), findsOneWidget);
        expect(
          find.text('${CardPoolMode.reverie.description} · 单机修改于下局生效'),
          findsOneWidget,
        );
        expect(find.text('牌局异变'), findsOneWidget);

        // Adjust AI difficulty + revert card pool inside RulesSettingsScreen,
        // then manually override enableRoundModifiers -> reflects on HomeScreen
        final settingsScope = find.byType(RulesSettingsScreen);
        final hardFinder = find.descendant(
          of: settingsScope,
          matching: find.text('困难'),
        );
        await tester.ensureVisible(hardFinder);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(hardFinder);
        await tester.pump();

        final classicFinder = find.descendant(
          of: settingsScope,
          matching: find.text('经典'),
        );
        await tester.ensureVisible(classicFinder);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(classicFinder);
        await tester.pump();
        expect(
          container.read(appSettingsProvider).aiDifficulty,
          AiDifficulty.hard,
        );
        expect(
          container.read(appSettingsProvider).cardPoolMode,
          CardPoolMode.classic,
        );
        expect(
          container.read(appSettingsProvider).enableRoundModifiers,
          isFalse,
        );

        // Manual override: enable round modifiers while staying on classic pool
        final modRow = find.byKey(const Key('settings_round_modifiers_row'));
        final enableModBtn = find.descendant(
          of: modRow,
          matching: find.text('开启'),
        );
        await tester.ensureVisible(enableModBtn);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(enableModBtn);
        await tester.pump();
        expect(
          container.read(appSettingsProvider).cardPoolMode,
          CardPoolMode.classic,
        );
        expect(
          container.read(appSettingsProvider).enableRoundModifiers,
          isTrue,
        );

        await tester.tap(find.text('返回'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('经典 · 积分 · 异变 · AI困难'), findsOneWidget);

        // Starting single-player match passes MatchFormat.points & enableRoundModifiers=true
        container.read(matchControllerProvider.notifier).startNewMatch();
        expect(
          container.read(matchControllerProvider)?.config.matchFormat,
          MatchFormat.points,
        );
        expect(
          container.read(matchControllerProvider)?.config.enableRoundModifiers,
          isTrue,
        );
        container.read(matchControllerProvider.notifier).quitMatch();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HomeScreen card-back easter egg reveals 1-3 tier Ember cards with 2-line tier summaries on 800x360',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 360));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.12,
                child: HomeScreen(heroRandomSeed: 42),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // Rotate from Golden King (index 2) to ENDFIELD card back (index 0)
        await tester.tap(find.byKey(const Key('hero_prev')));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const Key('hero_prev')));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('ENDFIELD 卡背'), findsOneWidget);

        final seenTiers = <int>{};
        for (int attempt = 0; attempt < 40 && seenTiers.length < 3; attempt++) {
          // Flip open
          await tester.tap(find.byKey(const Key('hero_tap_back')));
          await tester.pump(const Duration(milliseconds: 500));
          for (final tier in const [1, 2, 3]) {
            if (find.text('附术·火种 $tier阶').evaluate().isNotEmpty) {
              seenTiers.add(tier);
              final expectedBody = switch (tier) {
                1 => '本轮上限 -1，未爆获得 2 金并升 2 阶传出；整轮未触发轮末熄灭。',
                2 => '本轮上限 -3，未爆获得 3 金与 3 额外点数并升阶传出；未触发轮末降阶漂移。',
                _ => '本轮上限 -5，未爆拆弹获得 4 金与 8 额外点数；未触发轮末降阶漂移。',
              };
              expect(find.text(expectedBody), findsOneWidget);
            }
          }
          expect(tester.takeException(), isNull);
          // Flip closed
          await tester.tap(find.byKey(const Key('hero_tap_back')));
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(seenTiers, containsAll(const [1, 2, 3]));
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
                () => _FixedUiMeta(const MatchUiMeta(localPlayerId: 'p1')),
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

    testWidgets(
      'Multiplayer shop PackLootOverlay renders only for purchasing seat and stays hidden on opponent screen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(915, 412));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const seats = [
          SeatSetup(id: 'p0', name: '零号买家', seatType: SeatType.human),
          SeatSetup(id: 'p1', name: '一号对手', seatType: SeatType.human),
          SeatSetup(id: 'ai2', name: 'AI2', seatType: SeatType.ai),
          SeatSetup(id: 'ai3', name: 'AI3', seatType: SeatType.ai),
        ];
        final base = GameEngine(
          seed: 61,
          config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
          seats: seats,
        ).state;
        const shopSlots = [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.cardPack,
            basePrice: 1,
            purchased: false,
            cardPackType: CardPackType.enchanted,
          ),
          ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.changePack,
            basePrice: 2,
            purchased: false,
            changePackType: ChangePackType.random,
          ),
        ];
        final players = [...base.players];
        players[0] = players[0].copyWith(
          gold: 0,
          blessings: const [
            OwnedBlessing(id: BlessingId.quanYuanZhengZhao),
            OwnedBlessing(id: BlessingId.kuoJun),
          ],
          freeAllPacksUsedThisShop: 0,
          shopState: const ShopState(
            slots: shopSlots,
            blessingDiscountActive: false,
            refreshesDone: 0,
            ready: false,
          ),
        );
        players[1] = players[1].copyWith(
          gold: 3,
          shopState: const ShopState(
            slots: shopSlots,
            blessingDiscountActive: false,
            refreshesDone: 0,
            ready: false,
          ),
        );
        final engine = GameEngine.fromState(
          base.copyWith(
            roundNumber: 2,
            stepNumber: 3,
            phase: GamePhase.shop,
            players: players,
          ),
          seed: 61,
        );

        // Buyer p0 purchases the free-all pack via authoritative engine
        final afterBuy = engine.dispatch(
          const ShopBuySlotAction(playerId: 'p0', slotIndex: 0),
        );
        expect(afterBuy.players[0].shopState?.lastPackLoot, isNotNull);

        // 1. Buyer perspective (p0) -> PackLootOverlay is shown with ×2 badge
        final projectedForBuyer = StateProjector.projectForViewer(
          afterBuy,
          'p0',
        );
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('mp_loot_buyer_scope'),
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchCtrl(projectedForBuyer),
              ),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  const MatchUiMeta(
                    localPlayerId: 'p0',
                    hostRulesOverride: MatchRulesConfig(
                      cardPoolMode: CardPoolMode.reverie,
                    ),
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
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsOneWidget);
        expect(find.text('全员征召 · 3 牌全收'), findsOneWidget);
        expect(find.text('×2 扩军翻倍（共入库 6 张）'), findsOneWidget);

        // 2. Opponent perspective (p1) -> Shop is visible with ZERO PackLootOverlay
        final projectedForOpponent = StateProjector.projectForViewer(
          afterBuy,
          'p1',
        );
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('mp_loot_opponent_scope'),
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchCtrl(projectedForOpponent),
              ),
              matchUiMetaProvider.overrideWith(
                () => _FixedUiMeta(
                  const MatchUiMeta(
                    localPlayerId: 'p1',
                    hostRulesOverride: MatchRulesConfig(
                      cardPoolMode: CardPoolMode.reverie,
                    ),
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
        expect(tester.takeException(), isNull);
        expect(find.text('巫术商店 // SHOP'), findsOneWidget);
        expect(find.byType(PackLootOverlay), findsNothing);
        expect(find.text('全员征召 · 3 牌全收'), findsNothing);
      },
    );
  });

  group(
    'Local Persistence (PlayerProfile, RoomConfig, AppSettings & Entry Tab)',
    () {
      test('PlayerProfileNotifier persists lastHostRoomConfig & preferredMultiplayerTab and handles legacy JSON', () async {
        final store = _MemoryLocalJsonStore();
        // Seed legacy profile lacking the new fields.
        await store.write(PlayerProfileNotifier.fileName, {
          'deviceToken': 'cj_legacy_001',
          'nickname': '老玩家',
          'cloudServerUrl': 'wss://legacy.example.com',
        });

        final c1 = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(store)],
        );
        addTearDown(c1.dispose);
        c1.read(playerProfileProvider);
        await Future<void>.delayed(Duration.zero);

        final loaded = c1.read(playerProfileProvider);
        expect(loaded.deviceToken, 'cj_legacy_001');
        expect(loaded.nickname, '老玩家');
        expect(loaded.preferredMultiplayerTab, MultiplayerEntryTab.lan);
        expect(loaded.lastHostRoomConfig.cardPoolMode, CardPoolMode.classic);

        const customRoom = RoomConfig(
          cardPoolMode: CardPoolMode.reverie,
          aiDifficulty: AiDifficulty.hard,
          timerPreset: TurnTimerPreset.relaxed,
          animationSpeed: AnimationSpeed.fast,
          archetypeBoostPreset: ArchetypeBoostPreset.strong,
        );
        await c1
            .read(playerProfileProvider.notifier)
            .setPreferredMultiplayerTab(MultiplayerEntryTab.cloud);
        await c1
            .read(playerProfileProvider.notifier)
            .setLastHostRoomConfig(customRoom);

        // Fresh container simulates full app restart.
        final c2 = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(store)],
        );
        addTearDown(c2.dispose);
        c2.read(playerProfileProvider);
        await Future<void>.delayed(Duration.zero);

        final restored = c2.read(playerProfileProvider);
        expect(restored.preferredMultiplayerTab, MultiplayerEntryTab.cloud);
        expect(restored.lastHostRoomConfig.toJson(), customRoom.toJson());
      });

      test('AppSettingsNotifier persists all settings and forces single-player unlimited timer', () async {
        final store = _MemoryLocalJsonStore();
        final c1 = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(store)],
        );
        addTearDown(c1.dispose);

        final notifier = c1.read(appSettingsProvider.notifier);
        await Future<void>.delayed(Duration.zero);
        expect(c1.read(appSettingsProvider).enableRoundModifiers, isFalse);
        notifier.setMatchFormat(MatchFormat.points);
        notifier.setCardPoolMode(CardPoolMode.reverie);
        expect(c1.read(appSettingsProvider).enableRoundModifiers, isTrue);
        // Manual override persists independently of CardPoolMode
        notifier.setEnableRoundModifiers(false);
        expect(c1.read(appSettingsProvider).enableRoundModifiers, isFalse);
        notifier.setEnableRoundModifiers(true);
        notifier.setDifficulty(AiDifficulty.hard);
        notifier.setAnimationSpeed(AnimationSpeed.fast);
        notifier.setArchetypeBoostPreset(ArchetypeBoostPreset.off);
        notifier.setHaptics(false);
        notifier.setSfx(false);
        notifier.setFastAi(true);
        notifier.setShowDialHpBadge(true);
        await Future<void>.delayed(Duration.zero);

        final c2 = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(store)],
        );
        addTearDown(c2.dispose);
        c2.read(appSettingsProvider);
        await Future<void>.delayed(Duration.zero);

        final restored = c2.read(appSettingsProvider);
        expect(restored.matchFormat, MatchFormat.points);
        expect(restored.cardPoolMode, CardPoolMode.reverie);
        expect(restored.enableRoundModifiers, isTrue);
        expect(restored.aiDifficulty, AiDifficulty.hard);
        expect(restored.animationSpeed, AnimationSpeed.fast);
        expect(restored.archetypeBoostPreset, ArchetypeBoostPreset.off);
        expect(restored.matchRules.timerPreset, TurnTimerPreset.unlimited);
        expect(restored.hapticsEnabled, isFalse);
        expect(restored.sfxEnabled, isFalse);
        expect(restored.fastAi, isTrue);
        expect(restored.showDialHpBadge, isTrue);
      });

      test('MultiplayerController saves host RoomConfig, reuses it on next room creation, and ignores guest rooms', () async {
        final server = WsRoomServer(timing: RoomTimingConfig.fastTest);
        final port = await server.start(
          bindAddress: InternetAddress.loopbackIPv4,
        );
        addTearDown(server.stop);
        final uri = Uri.parse('ws://127.0.0.1:$port/ws');

        final hostStore = _MemoryLocalJsonStore();
        final hostContainer = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(hostStore)],
        );
        addTearDown(hostContainer.dispose);

        final hostMp = hostContainer.read(
          multiplayerControllerProvider.notifier,
        );
        expect(await hostMp.createCloudRoom(wsUri: uri), isTrue);

        const savedConfig = RoomConfig(
          cardPoolMode: CardPoolMode.reverie,
          aiDifficulty: AiDifficulty.hard,
          timerPreset: TurnTimerPreset.unlimited,
          animationSpeed: AnimationSpeed.fast,
          archetypeBoostPreset: ArchetypeBoostPreset.strong,
        );
        hostMp.updateRoomConfig(savedConfig);
        await Future<void>.delayed(const Duration(milliseconds: 80));

        // Guest with own saved preference joins host's room -> must NOT overwrite guest's saved config.
        final guestStore = _MemoryLocalJsonStore();
        await guestStore.write(PlayerProfileNotifier.fileName, {
          'deviceToken': 'cj_guest_pref',
          'nickname': '访客',
          'lastHostRoomConfig': const RoomConfig(
            aiDifficulty: AiDifficulty.easy,
            timerPreset: TurnTimerPreset.relaxed,
          ).toJson(),
        });
        final guestContainer = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(guestStore)],
        );
        addTearDown(guestContainer.dispose);
        guestContainer.read(playerProfileProvider);
        await Future<void>.delayed(Duration.zero);

        final roomCode = hostContainer
            .read(multiplayerControllerProvider)
            .room!
            .roomCode;
        final guestMp = guestContainer.read(
          multiplayerControllerProvider.notifier,
        );
        expect(
          await guestMp.joinCloudRoom(wsUri: uri, roomCode: roomCode),
          isTrue,
        );
        expect(
          guestContainer
              .read(playerProfileProvider)
              .lastHostRoomConfig
              .aiDifficulty,
          AiDifficulty.easy,
        );
        await guestMp.leaveAndDisconnect();
        await hostMp.leaveAndDisconnect();

        // Simulate host restarting app and creating a brand-new room without passing config.
        final hostRestarted = ProviderContainer(
          overrides: [localJsonStoreProvider.overrideWithValue(hostStore)],
        );
        addTearDown(hostRestarted.dispose);
        hostRestarted.read(playerProfileProvider);
        await Future<void>.delayed(Duration.zero);

        final hostMp2 = hostRestarted.read(
          multiplayerControllerProvider.notifier,
        );
        expect(await hostMp2.createCloudRoom(wsUri: uri), isTrue);
        final recreatedRoom = hostRestarted
            .read(multiplayerControllerProvider)
            .room!;
        expect(recreatedRoom.config.toJson(), savedConfig.toJson());
        await hostMp2.leaveAndDisconnect();
      });

      testWidgets(
        'MultiplayerEntryScreen restores saved Cloud tab and persists tab switches',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(915, 412));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          final store = _MemoryLocalJsonStore();
          await store.write(PlayerProfileNotifier.fileName, {
            'deviceToken': 'cj_tab_test',
            'nickname': '管理员',
            'preferredMultiplayerTab': MultiplayerEntryTab.cloud.name,
          });

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                localJsonStoreProvider.overrideWithValue(store),
                multiplayerControllerProvider.overrideWith(
                  () => _StubMultiplayerController(
                    const MultiplayerSessionState(),
                  ),
                ),
              ],
              child: MaterialApp(
                theme: buildEndfieldTheme(),
                home: const MultiplayerEntryScreen(),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          // Restored directly to Cloud panel
          expect(find.text('创建好友房间'), findsOneWidget);

          // Switching to LAN persists preferredMultiplayerTab = lan
          await tester.tap(find.text('局域网对战'));
          await tester.pump();
          final saved = await store.read(PlayerProfileNotifier.fileName);
          expect(
            saved?['preferredMultiplayerTab'],
            MultiplayerEntryTab.lan.name,
          );
          expect(tester.takeException(), isNull);
        },
      );
    },
  );
}
