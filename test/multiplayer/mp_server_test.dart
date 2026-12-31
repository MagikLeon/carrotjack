import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/round_modifier_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/engine/rules/ember_rules.dart';
import 'package:carrotjack/multiplayer/models/room_models.dart';
import 'package:carrotjack/multiplayer/protocol/mp_messages.dart';
import 'package:carrotjack/multiplayer/protocol/protocol_version.dart';
import 'package:carrotjack/multiplayer/server/room_actor.dart';
import 'package:carrotjack/multiplayer/server/ws_room_server.dart';
import 'package:carrotjack/state/animation_timings.dart';

/// Lightweight real `dart:io` WebSocket test client for full-stack server testing.
class _TestWsClient {
  _TestWsClient._(this._socket) {
    _sub = _socket.listen(
      (dynamic raw) {
        if (raw is! String) return;
        final msg = ServerMessage.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        inbox.add(msg);
        if (msg is WelcomeServerMessage) {
          playerId = msg.playerId;
          resumedRoomCode = msg.resumedRoomCode;
        } else if (msg is RoomSnapshotServerMessage) {
          latestRoom = msg.room;
        } else if (msg is MatchUpdateServerMessage) {
          latestMatch = msg;
        }
        _notifyWaiters();
      },
      onDone: () {
        closed = true;
        _notifyWaiters();
      },
    );
  }

  final WebSocket _socket;
  late final StreamSubscription<dynamic> _sub;
  final List<ServerMessage> inbox = [];
  final List<void Function()> _waiters = [];

  String? playerId;
  String? resumedRoomCode;
  RoomSnapshot? latestRoom;
  MatchUpdateServerMessage? latestMatch;
  bool closed = false;
  int _actionSeq = 0;

  static Future<_TestWsClient> connect(
    int port, {
    required String deviceToken,
    required String nickname,
    int protocolVersion = kMultiplayerProtocolVersion,
    bool expectWelcome = true,
  }) async {
    final socket = await WebSocket.connect('ws://127.0.0.1:$port/ws');
    final client = _TestWsClient._(socket);
    client.send(
      HelloClientMessage(
        protocolVersion: protocolVersion,
        deviceToken: deviceToken,
        nickname: nickname,
      ),
    );
    if (expectWelcome) {
      await client.waitFor<WelcomeServerMessage>();
    }
    return client;
  }

  void send(ClientMessage msg) {
    _socket.add(jsonEncode(msg.toJson()));
  }

  String sendAction(GameAction action, {String? actionId}) {
    final id = actionId ?? '${playerId ?? 'u'}_act_${++_actionSeq}';
    send(DispatchActionClientMessage(actionId: id, action: action));
    return id;
  }

  Future<T> waitFor<T extends ServerMessage>({
    bool Function(T msg)? where,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    for (final m in inbox) {
      if (m is T && (where == null || where(m))) {
        return m;
      }
    }
    final completer = Completer<T>();
    void listener() {
      if (completer.isCompleted) return;
      for (final m in inbox) {
        if (m is T && (where == null || where(m))) {
          completer.complete(m);
          return;
        }
      }
    }

    _waiters.add(listener);
    try {
      return await completer.future.timeout(timeout);
    } finally {
      _waiters.remove(listener);
    }
  }

  Future<void> waitUntil(
    bool Function() predicate, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (predicate()) return;
    final completer = Completer<void>();
    void listener() {
      if (!completer.isCompleted && predicate()) {
        completer.complete();
      }
    }

    _waiters.add(listener);
    try {
      await completer.future.timeout(timeout);
    } finally {
      _waiters.remove(listener);
    }
  }

  void _notifyWaiters() {
    for (final cb in [..._waiters]) {
      cb();
    }
  }

  Future<void> close() async {
    await _sub.cancel();
    await _socket.close();
    closed = true;
  }
}

void main() {
  group('Protocol Codec & Handshake Validation', () {
    test('All ClientMessage and ServerMessage codecs round-trip cleanly', () {
      final clientMsgs = <ClientMessage>[
        const HelloClientMessage(
          protocolVersion: kMultiplayerProtocolVersion,
          deviceToken: 'dev_1',
          nickname: '测试员',
        ),
        const CreateRoomClientMessage(
          config: RoomConfig(
            aiDifficulty: AiDifficulty.hard,
            timerPreset: TurnTimerPreset.relaxed,
            animationSpeed: AnimationSpeed.fast,
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.points,
            enableRoundModifiers: true,
          ),
        ),
        const JoinRoomClientMessage(roomCode: 'ABC234'),
        const JoinRoomClientMessage(),
        const LeaveRoomClientMessage(),
        const SetReadyClientMessage(ready: true),
        const UpdateRoomConfigClientMessage(
          config: RoomConfig(
            timerPreset: TurnTimerPreset.unlimited,
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.points,
            enableRoundModifiers: true,
          ),
        ),
        const KickSeatClientMessage(seatIndex: 2),
        const StartMatchClientMessage(),
        const ReturnToLobbyClientMessage(),
        const DispatchActionClientMessage(
          actionId: 'a1',
          action: DrawCardAction(playerId: 'p_1'),
        ),
        const PingClientMessage(clientTimeMs: 123456),
      ];

      for (final msg in clientMsgs) {
        final raw = jsonEncode(msg.toJson());
        final decoded = ClientMessage.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        expect(decoded.runtimeType, msg.runtimeType);
        expect(decoded.toJson(), msg.toJson());
      }

      final serverMsgs = <ServerMessage>[
        const WelcomeServerMessage(
          playerId: 'p_1',
          protocolVersion: kMultiplayerProtocolVersion,
          serverTimeMs: 999,
          resumedRoomCode: 'XYZ789',
        ),
        const ActionRejectedServerMessage(actionId: 'a1', reason: 'invalid'),
        const ErrorServerMessage(code: 'err', message: 'boom'),
        const PongServerMessage(clientTimeMs: 100, serverTimeMs: 200),
      ];
      for (final msg in serverMsgs) {
        final raw = jsonEncode(msg.toJson());
        final decoded = ServerMessage.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        expect(decoded.runtimeType, msg.runtimeType);
        expect(decoded.toJson(), msg.toJson());
      }
    });

    test(
      'WsRoomServer serves /health and rejects mismatched protocolVersion',
      () async {
        final server = WsRoomServer(timing: RoomTimingConfig.fastTest);
        final port = await server.start(
          bindAddress: InternetAddress.loopbackIPv4,
        );
        addTearDown(server.stop);

        // 1. Check /health endpoint
        final httpClient = HttpClient();
        addTearDown(httpClient.close);
        final req = await httpClient.get('127.0.0.1', port, '/health');
        final resp = await req.close();
        expect(resp.statusCode, HttpStatus.ok);
        final body = jsonDecode(
          await utf8.decoder.bind(resp).join(),
        ) as Map<String, dynamic>;
        expect(body['ok'], isTrue);
        expect(kMultiplayerProtocolVersion, 4);
        expect(body['protocolVersion'], 4);

        // 2. Reject mismatched legacy v3 protocolVersion
        final badClient = await _TestWsClient.connect(
          port,
          deviceToken: 'bad_dev',
          nickname: '旧版',
          protocolVersion: 3,
          expectWelcome: false,
        );
        addTearDown(badClient.close);
        final err = await badClient.waitFor<ErrorServerMessage>(
          where: (m) => m.code == 'protocol_mismatch',
        );
        expect(err.code, 'protocol_mismatch');
      },
    );
  });

  group('WsRoomServer Full-Stack Multiplayer Integration', () {
    test('Lobby management: create, join 4/4, reject 5th, kick, config, host transfer', () async {
      final server = WsRoomServer(timing: RoomTimingConfig.fastTest);
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final c0 = await _TestWsClient.connect(
        port,
        deviceToken: 'd0',
        nickname: '房主甲',
      );
      final c1 = await _TestWsClient.connect(
        port,
        deviceToken: 'd1',
        nickname: '好友乙',
      );
      final c2 = await _TestWsClient.connect(
        port,
        deviceToken: 'd2',
        nickname: '好友丙',
      );
      final c3 = await _TestWsClient.connect(
        port,
        deviceToken: 'd3',
        nickname: '好友丁',
      );
      final c4 = await _TestWsClient.connect(
        port,
        deviceToken: 'd4',
        nickname: '第五人',
      );
      addTearDown(() async {
        for (final c in [c0, c1, c2, c3, c4]) {
          await c.close();
        }
      });

      c0.send(const CreateRoomClientMessage());
      final created = await c0.waitFor<RoomSnapshotServerMessage>();
      final code = created.room.roomCode;
      expect(code.length, 6);

      c1.send(JoinRoomClientMessage(roomCode: code));
      c2.send(JoinRoomClientMessage(roomCode: code));
      c3.send(JoinRoomClientMessage(roomCode: code));
      await c0.waitUntil(() => c0.latestRoom?.humanCount == 4);

      // 5th player rejected
      c4.send(JoinRoomClientMessage(roomCode: code));
      final fullErr = await c4.waitFor<ErrorServerMessage>();
      expect(fullErr.code, 'join_failed');

      // Host updates config (including CardPoolMode.reverie) and kicks seat 3
      c0.send(
        const UpdateRoomConfigClientMessage(
          config: RoomConfig(
            aiDifficulty: AiDifficulty.hard,
            timerPreset: TurnTimerPreset.relaxed,
            cardPoolMode: CardPoolMode.reverie,
          ),
        ),
      );
      await c1.waitUntil(
        () =>
            c1.latestRoom?.config.timerPreset == TurnTimerPreset.relaxed &&
            c1.latestRoom?.config.cardPoolMode == CardPoolMode.reverie,
      );
      expect(c1.latestRoom?.config.cardPoolMode, CardPoolMode.reverie);

      c0.send(const KickSeatClientMessage(seatIndex: 3));
      final kicked = await c3.waitFor<ErrorServerMessage>(
        where: (m) => m.code == 'kicked',
      );
      expect(kicked.code, 'kicked');
      await c0.waitUntil(() => c0.latestRoom?.humanCount == 3);

      // Host leaves -> host transfers automatically to c1
      c0.send(const LeaveRoomClientMessage());
      await c1.waitUntil(() => c1.latestRoom?.hostPlayerId == c1.playerId);
      expect(c1.latestRoom?.seats[1].isHost, isTrue);
    });

    test('4-human match end-to-end: hidden decisions, action security, matchOver, and rematch in same room', () async {
      int seed = 100;
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => seed++,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final clients = <_TestWsClient>[
        await _TestWsClient.connect(port, deviceToken: 'm0', nickname: '一号'),
        await _TestWsClient.connect(port, deviceToken: 'm1', nickname: '二号'),
        await _TestWsClient.connect(port, deviceToken: 'm2', nickname: '三号'),
        await _TestWsClient.connect(port, deviceToken: 'm3', nickname: '四号'),
      ];
      addTearDown(() async {
        for (final c in clients) {
          await c.close();
        }
      });

      clients[0].send(
        const CreateRoomClientMessage(
          config: RoomConfig(
            timerPreset: TurnTimerPreset.unlimited,
            cardPoolMode: CardPoolMode.reverie,
          ),
        ),
      );
      final code =
          (await clients[0].waitFor<RoomSnapshotServerMessage>()).room.roomCode;

      for (int i = 1; i < 4; i++) {
        clients[i].send(JoinRoomClientMessage(roomCode: code));
        await clients[i].waitUntil(
          () => clients[i].latestRoom?.roomCode == code,
        );
        clients[i].send(const SetReadyClientMessage(ready: true));
      }
      await clients[0].waitUntil(
        () =>
            clients[0].latestRoom?.humanCount == 4 &&
            (clients[0].latestRoom?.allNonHostHumansReady ?? false),
      );

      clients[0].send(const StartMatchClientMessage());

      // Wait until Step 1 auto-deal finishes and enters Step 2 stepDecision
      for (final c in clients) {
        await c.waitUntil(
          () => c.latestMatch?.state.phase == GamePhase.stepDecision,
        );
        expect(c.latestMatch?.state.config.cardPoolMode, CardPoolMode.reverie);
      }

      // Security checks: forged system command & mismatched playerId are rejected
      clients[1].sendAction(const AdvanceStepRevealAction());
      final rej1 = await clients[1].waitFor<ActionRejectedServerMessage>();
      expect(rej1.reason, isNotEmpty);

      clients[1].sendAction(
        StandAction(playerId: clients[0].playerId!),
        actionId: 'forged_id',
      );
      final rej2 = await clients[1].waitFor<ActionRejectedServerMessage>(
        where: (m) => m.actionId == 'forged_id',
      );
      expect(rej2.actionId, 'forged_id');

      // Hidden decision check: Player 0 chooses draw -> self sees draw, opponents see lockedHidden
      final p0SeqBefore = clients[0].latestMatch!.seq;
      clients[0].sendAction(
        DrawCardAction(playerId: clients[0].playerId!),
        actionId: 'idem_draw_1',
      );
      await clients[0].waitUntil(
        () => clients[0].latestMatch!.seq > p0SeqBefore,
      );
      await clients[1].waitUntil(
        () =>
            clients[1].latestMatch!.state
                .playerById(clients[0].playerId!)
                .stepDecision ==
            StepDecision.lockedHidden,
      );
      await clients[2].waitUntil(
        () =>
            clients[2].latestMatch!.state
                .playerById(clients[0].playerId!)
                .stepDecision ==
            StepDecision.lockedHidden,
      );
      expect(
        clients[0].latestMatch!.state
            .playerById(clients[0].playerId!)
            .stepDecision,
        StepDecision.draw,
      );

      // Idempotency check: resending identical actionId does not bump seq or reject
      final seqAfterFirst = clients[0].latestMatch!.seq;
      clients[0].sendAction(
        DrawCardAction(playerId: clients[0].playerId!),
        actionId: 'idem_draw_1',
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(clients[0].latestMatch!.seq, seqAfterFirst);

      // Drive the entire 4-human match cleanly to matchOver
      final sentMarkers = <String>{};
      final stopwatch = Stopwatch()..start();
      while (clients[0].latestMatch?.state.phase != GamePhase.matchOver) {
        if (stopwatch.elapsed > const Duration(seconds: 15)) {
          fail(
            'Match did not finish in time; phase=${clients[0].latestMatch?.state.phase}, '
            'round=${clients[0].latestMatch?.state.roundNumber}',
          );
        }

        for (final c in clients) {
          final m = c.latestMatch;
          if (m == null) continue;
          final s = m.state;
          final me = s.playerById(c.playerId!);

          if (me.hasPendingInteraction) {
            final inter = me.currentInteraction!;
            final key = '${c.playerId}:inter:${inter.id}';
            if (sentMarkers.add(key)) {
              switch (inter.kind) {
                case PendingInteractionKind.retrospectDiscard:
                  c.sendAction(
                    ResolveRetrospectAction(
                      playerId: c.playerId!,
                      discard: false,
                    ),
                  );
                case PendingInteractionKind.enlistmentInspect:
                  c.sendAction(
                    ResolveEnlistmentAction(
                      playerId: c.playerId!,
                      chosenCardId: inter.cardCandidates.first.id,
                    ),
                  );
                case PendingInteractionKind.chooseBlessingSuit:
                  c.sendAction(
                    ResolveBlessingSuitAction(
                      playerId: c.playerId!,
                      suit: CardSuit.spade,
                    ),
                  );
                case PendingInteractionKind.choosePackCard:
                  c.sendAction(ResolvePackCardAction(playerId: c.playerId!));
                case PendingInteractionKind.chooseChangeCardAndEffect:
                  c.sendAction(
                    ResolveChangeAction(playerId: c.playerId!, skip: true),
                  );
              }
            }
            continue;
          }

          if (s.phase == GamePhase.stepDecision &&
              me.isAlive &&
              !me.stood &&
              !me.busted &&
              me.stepDecision == StepDecision.none) {
            final key = '${c.playerId}:dec:${s.roundNumber}:${s.stepNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(StandAction(playerId: c.playerId!));
            }
          } else if (s.phase == GamePhase.roundSettlement &&
              !s.settlementReadyPlayerIds.contains(c.playerId!)) {
            final isOver = s.winnerId != null || s.alivePlayers.length <= 1;
            if (isOver || me.isAlive) {
              final key = '${c.playerId}:settle:${s.roundNumber}';
              if (sentMarkers.add(key)) {
                c.sendAction(
                  ProceedFromSettlementAction(playerId: c.playerId!),
                );
              }
            }
          } else if (s.phase == GamePhase.shop &&
              me.isAlive &&
              !(me.shopState?.ready ?? true)) {
            final key = '${c.playerId}:shop:${s.roundNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(ShopReadyAction(playerId: c.playerId!));
            }
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      // Match finished -> room is in postMatch
      for (final c in clients) {
        await c.waitUntil(() => c.latestRoom?.phase == RoomPhase.postMatch);
        expect(c.latestMatch?.state.winnerId, isNotNull);
      }

      // Host triggers return_to_lobby (再来一局 in the same room)
      clients[0].send(const ReturnToLobbyClientMessage());
      for (final c in clients) {
        await c.waitUntil(() => c.latestRoom?.phase == RoomPhase.lobby);
        expect(c.latestRoom?.roomCode, code);
        expect(c.latestRoom?.humanCount, 4);
      }
    });

    test('Disconnect preserves seat, uses non-destructive timeout fallback (no AI spending), and reconnect resumes seamlessly', () async {
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 2026,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final host = await _TestWsClient.connect(
        port,
        deviceToken: 'rc0',
        nickname: '房主',
      );
      final guest = await _TestWsClient.connect(
        port,
        deviceToken: 'rc1',
        nickname: '掉线者',
      );
      addTearDown(() async {
        await host.close();
        if (!guest.closed) await guest.close();
      });

      host.send(
        const CreateRoomClientMessage(
          config: RoomConfig(timerPreset: TurnTimerPreset.standard),
        ),
      );
      final code =
          (await host.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      guest.send(JoinRoomClientMessage(roomCode: code));
      await guest.waitUntil(() => guest.latestRoom?.roomCode == code);
      guest.send(const SetReadyClientMessage(ready: true));
      await host.waitUntil(
        () => host.latestRoom?.allNonHostHumansReady ?? false,
      );

      host.send(const StartMatchClientMessage());
      await host.waitUntil(
        () => host.latestMatch?.state.phase == GamePhase.stepDecision,
      );
      await guest.waitUntil(
        () => guest.latestMatch?.state.phase == GamePhase.stepDecision,
      );

      final guestId = guest.playerId!;
      final guestDeckBefore = guest.latestMatch!.state
          .playerById(guestId)
          .permanentDeck
          .map((c) => c.id)
          .toList();

      // Guest disconnects mid-round!
      await guest.close();
      await host.waitUntil(
        () => host.latestMatch?.seatPresence[guestId] == SeatPresence.offline,
      );

      // Host stands -> server decision timeout auto-stands offline guest -> enters roundSettlement
      host.sendAction(StandAction(playerId: host.playerId!));
      await host.waitUntil(
        () => host.latestMatch?.state.phase == GamePhase.roundSettlement,
      );

      // Host confirms settlement -> settlement timeout advances to shop
      host.sendAction(ProceedFromSettlementAction(playerId: host.playerId!));
      await host.waitUntil(
        () => host.latestMatch?.state.phase == GamePhase.shop,
      );

      final guestGoldInShop = host.latestMatch!.state.playerById(guestId).gold;
      expect(guestGoldInShop, greaterThan(0));

      // Host readies shop -> shop timeout readies offline guest WITHOUT spending gold or changing deck!
      host.sendAction(ShopReadyAction(playerId: host.playerId!));
      await host.waitUntil(
        () =>
            host.latestMatch?.state.roundNumber == 2 &&
            host.latestMatch?.state.phase == GamePhase.stepDecision,
      );

      final guestInRound2 = host.latestMatch!.state.playerById(guestId);
      expect(guestInRound2.gold, guestGoldInShop);
      expect(guestInRound2.blessings, isEmpty);
      expect(
        guestInRound2.permanentDeck.map((c) => c.id).toList(),
        guestDeckBefore,
      );

      // Guest reconnects with same deviceToken -> seamlessly resumes seat & state!
      final reconnected = await _TestWsClient.connect(
        port,
        deviceToken: 'rc1',
        nickname: '掉线者',
      );
      addTearDown(reconnected.close);
      expect(reconnected.playerId, guestId);
      expect(reconnected.resumedRoomCode, code);
      await reconnected.waitUntil(
        () =>
            reconnected.latestMatch?.state.roundNumber == 2 &&
            reconnected.latestMatch?.seatPresence[guestId] ==
                SeatPresence.online,
      );
      await host.waitUntil(
        () => host.latestMatch?.seatPresence[guestId] == SeatPresence.online,
      );
    });

    test('TurnTimerPreset.unlimited has no deadline while online, but starts grace countdown when blocker disconnects', () async {
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 303,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final p0 = await _TestWsClient.connect(
        port,
        deviceToken: 'u0',
        nickname: '在线甲',
      );
      final p1 = await _TestWsClient.connect(
        port,
        deviceToken: 'u1',
        nickname: '掉线乙',
      );
      addTearDown(() async {
        await p0.close();
        if (!p1.closed) await p1.close();
      });

      p0.send(
        const CreateRoomClientMessage(
          config: RoomConfig(timerPreset: TurnTimerPreset.unlimited),
        ),
      );
      final code =
          (await p0.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      p1.send(JoinRoomClientMessage(roomCode: code));
      await p1.waitUntil(() => p1.latestRoom?.roomCode == code);
      p1.send(const SetReadyClientMessage(ready: true));
      await p0.waitUntil(() => p0.latestRoom?.allNonHostHumansReady ?? false);

      p0.send(const StartMatchClientMessage());
      await p0.waitUntil(
        () => p0.latestMatch?.state.phase == GamePhase.stepDecision,
      );

      // Both online in unlimited mode -> no phaseDeadlineMs!
      expect(p0.latestMatch!.phaseDeadlineMs, isNull);

      // p0 stands, p1 disconnects -> anti-deadlock grace timer activates & auto-advances round!
      p0.sendAction(StandAction(playerId: p0.playerId!));
      await p1.close();
      await p0.waitUntil(
        () => p0.latestMatch?.state.phase == GamePhase.roundSettlement,
      );
      expect(p0.latestMatch!.state.phase, GamePhase.roundSettlement);
    });

    test('Voluntary LeaveRoomClientMessage during inMatch permanently converts seat to AI with zero timeout wait', () async {
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 404,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final p0 = await _TestWsClient.connect(
        port,
        deviceToken: 'lv0',
        nickname: '留局者',
      );
      final p1 = await _TestWsClient.connect(
        port,
        deviceToken: 'lv1',
        nickname: '离场者',
      );
      addTearDown(() async {
        await p0.close();
        if (!p1.closed) await p1.close();
      });

      p0.send(
        const CreateRoomClientMessage(
          config: RoomConfig(timerPreset: TurnTimerPreset.unlimited),
        ),
      );
      final code =
          (await p0.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      p1.send(JoinRoomClientMessage(roomCode: code));
      await p1.waitUntil(() => p1.latestRoom?.roomCode == code);
      p1.send(const SetReadyClientMessage(ready: true));
      await p0.waitUntil(() => p0.latestRoom?.allNonHostHumansReady ?? false);

      p0.send(const StartMatchClientMessage());
      await p0.waitUntil(
        () => p0.latestMatch?.state.phase == GamePhase.stepDecision,
      );

      final leavingId = p1.playerId!;
      // p1 explicitly leaves the match -> converted to AI immediately!
      p1.send(const LeaveRoomClientMessage());
      await p0.waitUntil(
        () =>
            p0.latestMatch?.state.playerById(leavingId).seatType == SeatType.ai,
      );
      expect(p0.latestMatch!.state.playerById(leavingId).name, '离场者[AI]');

      // Even under TurnTimerPreset.unlimited, p0 standing advances cleanly with AI taking over!
      p0.sendAction(StandAction(playerId: p0.playerId!));
      await p0.waitUntil(
        () => p0.latestMatch?.state.phase == GamePhase.roundSettlement,
      );

      // p0 alone confirming settlement enters shop immediately without waiting on departed seat!
      p0.sendAction(ProceedFromSettlementAction(playerId: p0.playerId!));
      await p0.waitUntil(() => p0.latestMatch?.state.phase == GamePhase.shop);
    });

    test('RoomTimingConfig adds fixed unscaled roundStartBannerBeatMs before new-round first deal', () async {
      expect(RoomTimingConfig.standard.roundStartBannerBeatMs, 1200);
      expect(RoomTimingConfig.fastTest.roundStartBannerBeatMs, 0);

      final firstDealArrived = Completer<int>();
      final stopwatch = Stopwatch();
      final actor = RoomActor(
        roomCode: 'BEAT01',
        hostPlayerId: 'h0',
        hostNickname: '房主',
        config: const RoomConfig(
          animationSpeed: AnimationSpeed.fast,
          timerPreset: TurnTimerPreset.unlimited,
        ),
        timing: const RoomTimingConfig(
          dealStepIntervalMs: 20,
          extraEventBeatMs: 6,
          settleStepIntervalMs: 12,
          settlementFinalBeatMs: 12,
          roundStartBannerBeatMs: 120,
          aiDecisionDelayMs: 10,
          aiInteractionDelayMs: 10,
          aiShopStepDelayMs: 8,
          timeoutScale: 0.015,
          useAccurateEventPlayback: false,
        ),
        seedGenerator: () => 505,
        sendToPlayer: (playerId, msg) {
          if (playerId == 'h0' &&
              msg is MatchUpdateServerMessage &&
              msg.seq == 2 &&
              !firstDealArrived.isCompleted) {
            firstDealArrived.complete(stopwatch.elapsedMilliseconds);
          }
        },
      );
      addTearDown(actor.dispose);

      stopwatch.start();
      expect(actor.startMatch('h0'), isNull);
      final elapsedMs = await firstDealArrived.future.timeout(
        const Duration(seconds: 2),
      );
      // Even at AnimationSpeed.fast (2x), fixed 120ms banner beat is NOT halved.
      expect(elapsedMs, greaterThanOrEqualTo(100));
    });

    test('Points format multiplayer match plays all 8 rounds without elimination and skips R8 shop to matchOver', () async {
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 808,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final host = await _TestWsClient.connect(
        port,
        deviceToken: 'pts_h',
        nickname: '积分房主',
      );
      final guest = await _TestWsClient.connect(
        port,
        deviceToken: 'pts_g',
        nickname: '积分队友',
      );
      addTearDown(() async {
        await host.close();
        await guest.close();
      });

      host.send(const CreateRoomClientMessage());
      final code =
          (await host.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      guest.send(JoinRoomClientMessage(roomCode: code));
      await guest.waitUntil(() => guest.latestRoom?.roomCode == code);

      // Host switches room to points format and broadcasts to guest.
      host.send(
        const UpdateRoomConfigClientMessage(
          config: RoomConfig(
            matchFormat: MatchFormat.points,
            timerPreset: TurnTimerPreset.unlimited,
          ),
        ),
      );
      await guest.waitUntil(
        () => guest.latestRoom?.config.matchFormat == MatchFormat.points,
      );
      guest.send(const SetReadyClientMessage(ready: true));
      await host.waitUntil(
        () => host.latestRoom?.allNonHostHumansReady ?? false,
      );

      host.send(const StartMatchClientMessage());
      await host.waitUntil(
        () => host.latestMatch?.state.phase == GamePhase.stepDecision,
      );
      expect(host.latestMatch?.state.config.matchFormat, MatchFormat.points);
      expect(guest.latestMatch?.state.config.matchFormat, MatchFormat.points);

      final clients = [host, guest];
      final sentMarkers = <String>{};
      final seenShopRounds = <int>{};
      final stopwatch = Stopwatch()..start();

      while (host.latestMatch?.state.phase != GamePhase.matchOver) {
        if (stopwatch.elapsed > const Duration(seconds: 15)) {
          fail(
            'Points match did not finish 8 rounds in time; '
            'phase=${host.latestMatch?.state.phase}, '
            'round=${host.latestMatch?.state.roundNumber}',
          );
        }

        for (final c in clients) {
          final m = c.latestMatch;
          if (m == null) continue;
          final s = m.state;
          final me = s.playerById(c.playerId!);

          if (s.phase == GamePhase.shop) {
            seenShopRounds.add(s.roundNumber);
          }

          if (me.hasPendingInteraction) {
            final inter = me.currentInteraction!;
            final key = '${c.playerId}:inter:${inter.id}';
            if (sentMarkers.add(key)) {
              switch (inter.kind) {
                case PendingInteractionKind.retrospectDiscard:
                  c.sendAction(
                    ResolveRetrospectAction(
                      playerId: c.playerId!,
                      discard: false,
                    ),
                  );
                case PendingInteractionKind.enlistmentInspect:
                  c.sendAction(
                    ResolveEnlistmentAction(
                      playerId: c.playerId!,
                      chosenCardId: inter.cardCandidates.first.id,
                    ),
                  );
                case PendingInteractionKind.chooseBlessingSuit:
                  c.sendAction(
                    ResolveBlessingSuitAction(
                      playerId: c.playerId!,
                      suit: CardSuit.spade,
                    ),
                  );
                case PendingInteractionKind.choosePackCard:
                  c.sendAction(ResolvePackCardAction(playerId: c.playerId!));
                case PendingInteractionKind.chooseChangeCardAndEffect:
                  c.sendAction(
                    ResolveChangeAction(playerId: c.playerId!, skip: true),
                  );
              }
            }
            continue;
          }

          if (s.phase == GamePhase.stepDecision &&
              me.isAlive &&
              !me.stood &&
              !me.busted &&
              me.stepDecision == StepDecision.none) {
            final key = '${c.playerId}:dec:${s.roundNumber}:${s.stepNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(StandAction(playerId: c.playerId!));
            }
          } else if (s.phase == GamePhase.roundSettlement &&
              !s.settlementReadyPlayerIds.contains(c.playerId!)) {
            final key = '${c.playerId}:settle:${s.roundNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(ProceedFromSettlementAction(playerId: c.playerId!));
            }
          } else if (s.phase == GamePhase.shop &&
              !(me.shopState?.ready ?? true)) {
            final key = '${c.playerId}:shop:${s.roundNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(ShopReadyAction(playerId: c.playerId!));
            }
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      await host.waitUntil(() => host.latestRoom?.phase == RoomPhase.postMatch);
      await guest.waitUntil(
        () => guest.latestRoom?.phase == RoomPhase.postMatch,
      );

      final finalState = host.latestMatch!.state;
      expect(finalState.roundNumber, 8);
      expect(finalState.winnerId, isNotNull);
      expect(finalState.players.every((p) => p.isAlive && p.hp == 10), isTrue);
      expect(seenShopRounds.contains(8), isFalse);
    });

    test('Reverie 全员征召 in multiplayer: only buyer snapshot receives shopState.lastPackLoot (3 cards), opponent sees null and no extra PendingInteraction', () async {
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 16,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final clients = <_TestWsClient>[
        await _TestWsClient.connect(port, deviceToken: 'qy0', nickname: '玩家A'),
        await _TestWsClient.connect(port, deviceToken: 'qy1', nickname: '玩家B'),
        await _TestWsClient.connect(port, deviceToken: 'qy2', nickname: '玩家C'),
        await _TestWsClient.connect(port, deviceToken: 'qy3', nickname: '玩家D'),
      ];
      addTearDown(() async {
        for (final c in clients) {
          await c.close();
        }
      });

      final playerA = clients[0];
      final playerB = clients[1];

      playerA.send(
        const CreateRoomClientMessage(
          config: RoomConfig(
            cardPoolMode: CardPoolMode.reverie,
            timerPreset: TurnTimerPreset.unlimited,
          ),
        ),
      );
      final code =
          (await playerA.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      for (int i = 1; i < clients.length; i++) {
        clients[i].send(JoinRoomClientMessage(roomCode: code));
        await clients[i].waitUntil(
          () => clients[i].latestRoom?.roomCode == code,
        );
        clients[i].send(const SetReadyClientMessage(ready: true));
      }
      await playerA.waitUntil(
        () =>
            playerA.latestRoom?.humanCount == 4 &&
            (playerA.latestRoom?.allNonHostHumansReady ?? false),
      );

      playerA.send(const StartMatchClientMessage());

      Future<void> standAndAdvanceToShop(int expectedRound) async {
        for (final c in clients) {
          await c.waitUntil(
            () =>
                c.latestMatch?.state.roundNumber == expectedRound &&
                c.latestMatch?.state.phase == GamePhase.stepDecision,
          );
        }
        for (final c in clients) {
          c.sendAction(StandAction(playerId: c.playerId!));
        }
        for (final c in clients) {
          await c.waitUntil(
            () =>
                c.latestMatch?.state.roundNumber == expectedRound &&
                c.latestMatch?.state.phase == GamePhase.roundSettlement,
          );
        }
        for (final c in clients) {
          c.sendAction(ProceedFromSettlementAction(playerId: c.playerId!));
        }
        for (final c in clients) {
          await c.waitUntil(
            () =>
                c.latestMatch?.state.roundNumber == expectedRound &&
                c.latestMatch?.state.phase == GamePhase.shop,
          );
        }
      }

      // Round 1 -> shop: Player A buys 全员征召 (deterministic slot 0 under seed 16)
      await standAndAdvanceToShop(1);
      final r1Slots = playerA.latestMatch!.state
          .playerById(playerA.playerId!)
          .shopState!
          .slots;
      final qySlotIdx = r1Slots.indexWhere(
        (sl) =>
            sl.kind == ShopItemKind.blessing &&
            sl.blessingId == BlessingId.quanYuanZhengZhao,
      );
      expect(qySlotIdx, greaterThanOrEqualTo(0));
      playerA.sendAction(
        ShopBuySlotAction(playerId: playerA.playerId!, slotIndex: qySlotIdx),
      );
      await playerA.waitUntil(
        () => playerA.latestMatch!.state
            .playerById(playerA.playerId!)
            .hasBlessing(BlessingId.quanYuanZhengZhao),
      );

      // Ready all 4 humans to enter Round 2 -> shop
      for (final c in clients) {
        c.sendAction(ShopReadyAction(playerId: c.playerId!));
      }
      await standAndAdvanceToShop(2);

      final pABefore = playerA.latestMatch!.state.playerById(playerA.playerId!);
      final r2Slots = pABefore.shopState!.slots;
      final packSlotIdx = r2Slots.indexWhere(
        (sl) => sl.kind == ShopItemKind.cardPack,
      );
      expect(packSlotIdx, greaterThanOrEqualTo(0));
      final expectedPackType = r2Slots[packSlotIdx].cardPackType!;
      final deckLenBefore = pABefore.permanentDeck.length;
      final goldBefore = pABefore.gold;
      final bSeqBefore = playerB.latestMatch!.seq;

      // Player A buys the card pack -> free 3-card haul via 全员征召!
      playerA.sendAction(
        ShopBuySlotAction(playerId: playerA.playerId!, slotIndex: packSlotIdx),
      );
      await playerA.waitUntil(
        () =>
            playerA.latestMatch!.state
                .playerById(playerA.playerId!)
                .shopState
                ?.lastPackLoot !=
            null,
      );
      await playerB.waitUntil(() => playerB.latestMatch!.seq > bSeqBefore);

      // Player A snapshot: complete lastPackLoot (3 cards), 0 gold spent, no PendingInteraction
      final pAAfterOwn = playerA.latestMatch!.state.playerById(
        playerA.playerId!,
      );
      final loot = pAAfterOwn.shopState!.lastPackLoot!;
      expect(loot.id, startsWith('loot_r2_s0_'));
      expect(loot.packType, expectedPackType);
      expect(loot.cards.length, 3);
      expect(loot.doubledByKuoJun, isFalse);
      expect(pAAfterOwn.gold, goldBefore);
      expect(pAAfterOwn.freeAllPacksUsedThisShop, 1);
      expect(pAAfterOwn.hasPendingInteraction, isFalse);
      expect(pAAfterOwn.permanentDeck.length, deckLenBefore + 3);

      // Player B snapshot: Player A's & Player B's lastPackLoot are both null, no extra PendingInteraction
      final pAInBView = playerB.latestMatch!.state.playerById(
        playerA.playerId!,
      );
      final pBInBView = playerB.latestMatch!.state.playerById(
        playerB.playerId!,
      );
      expect(pAInBView.shopState?.lastPackLoot, isNull);
      expect(pAInBView.freeAllPacksUsedThisShop, 0);
      expect(pAInBView.hasPendingInteraction, isFalse);
      expect(pAInBView.permanentDeck.length, deckLenBefore + 3);
      expect(pBInBView.shopState?.lastPackLoot, isNull);
      expect(pBInBView.hasPendingInteraction, isFalse);
    });

    test('Protocol v4 propagates enableRoundModifiers, runs 8-round Reverie points match with 3 unique modifiers, and redacts 《盲盒牌桌》 events over WS', () async {
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 2027,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final host = await _TestWsClient.connect(
        port,
        deviceToken: 'mod_h',
        nickname: '异变房主',
      );
      final guest = await _TestWsClient.connect(
        port,
        deviceToken: 'mod_g',
        nickname: '异变队友',
      );
      addTearDown(() async {
        await host.close();
        await guest.close();
      });

      host.send(const CreateRoomClientMessage());
      final code =
          (await host.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      guest.send(JoinRoomClientMessage(roomCode: code));
      await guest.waitUntil(() => guest.latestRoom?.roomCode == code);

      host.send(
        const UpdateRoomConfigClientMessage(
          config: RoomConfig(
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.points,
            enableRoundModifiers: true,
            timerPreset: TurnTimerPreset.unlimited,
          ),
        ),
      );
      await guest.waitUntil(
        () =>
            guest.latestRoom?.config.enableRoundModifiers == true &&
            guest.latestRoom?.config.cardPoolMode == CardPoolMode.reverie,
      );
      guest.send(const SetReadyClientMessage(ready: true));
      await host.waitUntil(
        () => host.latestRoom?.allNonHostHumansReady ?? false,
      );

      host.send(const StartMatchClientMessage());
      await host.waitUntil(
        () => host.latestMatch?.state.phase == GamePhase.stepDecision,
      );

      expect(host.latestMatch!.state.config.enableRoundModifiers, isTrue);
      expect(host.latestMatch!.state.scheduledModifierRounds.length, 3);
      expect(host.latestMatch!.state.activeRoundModifier, isNull);

      final clients = [host, guest];
      final sentMarkers = <String>{};
      final seenModifiers = <RoundModifierId>{};
      final stopwatch = Stopwatch()..start();

      while (host.latestMatch?.state.phase != GamePhase.matchOver) {
        if (stopwatch.elapsed > const Duration(seconds: 15)) {
          fail(
            'Reverie modifiers match timed out at round '
            '${host.latestMatch?.state.roundNumber} phase ${host.latestMatch?.state.phase}',
          );
        }

        final hostState = host.latestMatch?.state;
        if (hostState?.activeRoundModifier != null) {
          seenModifiers.add(hostState!.activeRoundModifier!);
          if (hostState.isBlindBoxActive) {
            final guestInHostView = hostState.playerById(guest.playerId!);
            expect(guestInHostView.hand.every((c) => c.isBlindHidden), isTrue);
          }
        }

        for (final c in clients) {
          final m = c.latestMatch;
          if (m == null) continue;
          final s = m.state;
          final me = s.playerById(c.playerId!);

          if (me.hasPendingInteraction) {
            final inter = me.currentInteraction!;
            final key = '${c.playerId}:inter:${inter.id}';
            if (sentMarkers.add(key)) {
              switch (inter.kind) {
                case PendingInteractionKind.retrospectDiscard:
                  c.sendAction(
                    ResolveRetrospectAction(
                      playerId: c.playerId!,
                      discard: false,
                    ),
                  );
                case PendingInteractionKind.enlistmentInspect:
                  c.sendAction(
                    ResolveEnlistmentAction(
                      playerId: c.playerId!,
                      chosenCardId: inter.cardCandidates.first.id,
                    ),
                  );
                case PendingInteractionKind.chooseBlessingSuit:
                  c.sendAction(
                    ResolveBlessingSuitAction(
                      playerId: c.playerId!,
                      suit: CardSuit.spade,
                    ),
                  );
                case PendingInteractionKind.choosePackCard:
                  c.sendAction(ResolvePackCardAction(playerId: c.playerId!));
                case PendingInteractionKind.chooseChangeCardAndEffect:
                  c.sendAction(
                    ResolveChangeAction(playerId: c.playerId!, skip: true),
                  );
              }
            }
            continue;
          }

          if (s.phase == GamePhase.stepDecision &&
              me.isAlive &&
              !me.stood &&
              !me.busted &&
              me.stepDecision == StepDecision.none) {
            final key = '${c.playerId}:dec:${s.roundNumber}:${s.stepNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(StandAction(playerId: c.playerId!));
            }
          } else if (s.phase == GamePhase.roundSettlement &&
              !s.settlementReadyPlayerIds.contains(c.playerId!)) {
            final key = '${c.playerId}:settle:${s.roundNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(ProceedFromSettlementAction(playerId: c.playerId!));
            }
          } else if (s.phase == GamePhase.shop &&
              !(me.shopState?.ready ?? true)) {
            final key = '${c.playerId}:shop:${s.roundNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(ShopReadyAction(playerId: c.playerId!));
            }
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      await host.waitUntil(() => host.latestRoom?.phase == RoomPhase.postMatch);
      expect(host.latestMatch!.state.roundNumber, 8);
      expect(host.latestMatch!.state.usedRoundModifiers.length, 3);
      expect(host.latestMatch!.state.usedRoundModifiers.toSet().length, 3);
      expect(seenModifiers.length, 3);

      // Verify any blind-box MatchUpdateServerMessage events sent to host redacted opponent draws
      for (final msg in host.inbox.whereType<MatchUpdateServerMessage>()) {
        if (msg.state.isBlindBoxActive) {
          for (final ev in msg.events) {
            if (ev.playerId != host.playerId &&
                ev.timing == TriggerTiming.cardDraw) {
              expect(ev.isBlindCardReveal, isTrue);
              expect(ev.sourceName, '抽牌（暗牌）');
            }
          }
        }
      }

      // Verify per-seat blind-box settlement updates over WS kept unrevealed seats
      // masked and emitted one blindBoxTable reveal event per revealed seat.
      final blindSettlingMsgs = host.inbox
          .whereType<MatchUpdateServerMessage>()
          .where(
            (m) =>
                m.state.activeRoundModifier == RoundModifierId.blindBoxTable &&
                m.state.phase == GamePhase.settlingEffects,
          )
          .toList();
      if (seenModifiers.contains(RoundModifierId.blindBoxTable)) {
        expect(blindSettlingMsgs, isNotEmpty);
        final sawRevealEvent = blindSettlingMsgs.any(
          (m) => m.events.any(MatchAnimationTimings.isBlindSeatRevealEvent),
        );
        expect(sawRevealEvent, isTrue);
        for (final m in blindSettlingMsgs) {
          for (final p in m.state.players) {
            if (m.state.isPlayerBlindHiddenFor(p.id, host.playerId!)) {
              expect(p.hand.every((c) => c.isBlindHidden), isTrue);
            }
          }
        }
      }
    });

    test('RoomActor._clientEventDurationMs stays lockstep-aligned with MatchAnimationTimings across 0.5x / 1x / 2x for blindSeatReveal', () {
      expect(kMultiplayerProtocolVersion, 4);

      const oppReveal = TriggerEvent(
        id: 'ev_rev_opp',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手',
        timing: TriggerTiming.settlement,
        sourceName: '盲盒揭晓',
        sourceSubtitle: '异变 · 逐席亮牌',
        modifierId: RoundModifierId.blindBoxTable,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '亮牌基础点数 19 / 上限 21',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            snapshot: VisualSeatSnapshot(
              currentPoints: 19,
              pointLimit: 21,
              extraPoints: 0,
              busted: false,
            ),
          ),
        ],
      );
      const selfReveal = TriggerEvent(
        id: 'ev_rev_self',
        seatIndex: 0,
        playerId: 'p0',
        playerName: '本机',
        timing: TriggerTiming.settlement,
        sourceName: '盲盒揭晓',
        sourceSubtitle: '异变 · 逐席亮牌',
        modifierId: RoundModifierId.blindBoxTable,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '亮牌基础点数 20 / 上限 21',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'p0',
            snapshot: VisualSeatSnapshot(
              currentPoints: 20,
              pointLimit: 21,
              extraPoints: 0,
              busted: false,
            ),
          ),
        ],
      );

      for (final speed in AnimationSpeed.values) {
        final expectedOpp = MatchAnimationTimings.eventDurationMs(
          oppReveal,
          speed: speed,
        );
        final expectedSelf = MatchAnimationTimings.eventDurationMs(
          selfReveal,
          speed: speed,
        );
        expect(expectedOpp, expectedSelf);
        expect(
          RoomActor.clientEventDurationMsForSpeed(oppReveal, speed),
          expectedOpp,
        );
        expect(
          RoomActor.clientEventDurationMsForSpeed(selfReveal, speed),
          expectedSelf,
        );
      }
    });

    test(
      'Ember cooling client/server lockstep timings match across all speeds',
      () {
        const driftEv = TriggerEvent(
          id: 'ev_cool_drift',
          seatIndex: 0,
          playerId: 'p0',
          playerName: 'A',
          timing: TriggerTiming.settlement,
          sourceName: '附术·火种',
          sourceSubtitle: '余烬冷却 · 降阶漂移',
          enchantment: CardEnchantment.ember,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '2阶 → 1阶 漂移至 B',
            ),
          ],
          emberCoolingFromPlayerId: 'p0',
          emberCoolingToPlayerId: 'p1',
          emberCoolingFromTier: 2,
          emberCoolingToTier: 1,
        );
        const extinguishEv = TriggerEvent(
          id: 'ev_cool_ext',
          seatIndex: 1,
          playerId: 'p1',
          playerName: 'B',
          timing: TriggerTiming.settlement,
          sourceName: '附术·火种',
          sourceSubtitle: '余烬冷却 · 原地熄灭',
          enchantment: CardEnchantment.ember,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '整轮未触发 · 1阶火种原地熄灭',
            ),
          ],
          emberCoolingFromPlayerId: 'p1',
          emberCoolingFromTier: 1,
        );

        const drawPassEv = TriggerEvent(
          id: 'ev_pass_upgrade',
          seatIndex: 0,
          playerId: 'p0',
          playerName: 'A',
          timing: TriggerTiming.drawEffect,
          sourceName: '附术·火种',
          sourceSubtitle: '火种升至 2 阶传出',
          enchantment: CardEnchantment.ember,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '1阶 → 2阶 传向 B',
            ),
          ],
          emberCoolingFromPlayerId: 'p0',
          emberCoolingToPlayerId: 'p1',
          emberCoolingFromTier: 1,
          emberCoolingToTier: 2,
        );

        expect(MatchAnimationTimings.isEmberCoolingEvent(driftEv), isTrue);
        expect(MatchAnimationTimings.isEmberCoolingEvent(extinguishEv), isTrue);
        expect(MatchAnimationTimings.isEmberCoolingEvent(drawPassEv), isFalse);
        expect(MatchAnimationTimings.isEmberPassEvent(drawPassEv), isTrue);
        expect(MatchAnimationTimings.isEmberTransferEvent(drawPassEv), isTrue);
        expect(MatchAnimationTimings.isTwoPhaseEvent(driftEv), isTrue);
        expect(MatchAnimationTimings.isTwoPhaseEvent(extinguishEv), isTrue);
        expect(MatchAnimationTimings.isTwoPhaseEvent(drawPassEv), isTrue);

        for (final speed in AnimationSpeed.values) {
          final phases = MatchAnimationTimings.eventPhaseTimings(
            driftEv,
            speed: speed,
          );
          expect(phases.animMs, MatchAnimationTimings.scaleMs(480, speed) + 30);
          expect(phases.applyHoldMs, MatchAnimationTimings.scaleMs(260, speed));
          expect(
            RoomActor.clientEventDurationMsForSpeed(driftEv, speed),
            MatchAnimationTimings.eventDurationMs(driftEv, speed: speed),
          );
          expect(
            RoomActor.clientEventDurationMsForSpeed(extinguishEv, speed),
            MatchAnimationTimings.eventDurationMs(extinguishEv, speed: speed),
          );
          expect(
            RoomActor.clientEventDurationMsForSpeed(drawPassEv, speed),
            MatchAnimationTimings.eventDurationMs(drawPassEv, speed: speed),
          );
        }
      },
    );

    test('Reverie round-end ember cooling emits cooling TriggerEvents in settlingEffects, scrubs roundStartEmberIds, caps embers at <= 2, and does not stall settlement-to-shop countdown', () async {
      // Seed 4 deterministically schedules 《火种空投》 on Round 2 with 4 standing
      // humans, triggering Scheme A round-end cooling (drift + normal-cap extinguish)
      // as two-phase settlement TriggerEvents and verifying the settlement soft-countdown
      // advances cleanly to shop.
      final server = WsRoomServer(
        timing: RoomTimingConfig.fastTest,
        seedGenerator: () => 4,
      );
      final port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.stop);

      final clients = <_TestWsClient>[
        await _TestWsClient.connect(port, deviceToken: 'cool_0', nickname: 'A'),
        await _TestWsClient.connect(port, deviceToken: 'cool_1', nickname: 'B'),
        await _TestWsClient.connect(port, deviceToken: 'cool_2', nickname: 'C'),
        await _TestWsClient.connect(port, deviceToken: 'cool_3', nickname: 'D'),
      ];
      addTearDown(() async {
        for (final c in clients) {
          await c.close();
        }
      });

      final host = clients[0];
      host.send(
        const CreateRoomClientMessage(
          config: RoomConfig(
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.points,
            enableRoundModifiers: true,
            timerPreset: TurnTimerPreset.standard,
          ),
        ),
      );
      final code =
          (await host.waitFor<RoomSnapshotServerMessage>()).room.roomCode;
      for (int i = 1; i < clients.length; i++) {
        clients[i].send(JoinRoomClientMessage(roomCode: code));
        await clients[i].waitUntil(
          () => clients[i].latestRoom?.roomCode == code,
        );
        clients[i].send(const SetReadyClientMessage(ready: true));
      }
      await host.waitUntil(
        () =>
            host.latestRoom?.humanCount == 4 &&
            (host.latestRoom?.allNonHostHumansReady ?? false),
      );
      host.send(const StartMatchClientMessage());

      final sentMarkers = <String>{};
      bool sawCoolingEvent = false;
      bool sawShopAfterCooling = false;
      int? coolingRound;
      final stopwatch = Stopwatch()..start();

      while (!sawShopAfterCooling) {
        if (stopwatch.elapsed > const Duration(seconds: 10)) {
          fail(
            'Reverie cooling regression match timed out at round '
            '${host.latestMatch?.state.roundNumber} phase ${host.latestMatch?.state.phase}',
          );
        }

        final hostMatch = host.latestMatch;
        if (hostMatch != null) {
          final s = hostMatch.state;
          // Client projection must ALWAYS scrub internal roundStartEmberIds
          expect(s.players.every((p) => p.roundStartEmberIds.isEmpty), isTrue);

          final coolingEvents = hostMatch.events
              .where(MatchAnimationTimings.isEmberCoolingEvent)
              .toList();
          if (s.phase == GamePhase.settlingEffects &&
              coolingEvents.isNotEmpty) {
            sawCoolingEvent = true;
            coolingRound = s.roundNumber;
            expect(s.activeRoundModifier, RoundModifierId.emberAirdrop);
            expect(s.emberCoolingResolvedThisRound, isTrue);
            expect(
              EmberRules.globalEmberCount(s.players),
              lessThanOrEqualTo(s.config.maxGlobalEmbers),
            );
          }

          if (s.phase == GamePhase.shop &&
              coolingRound != null &&
              s.roundNumber == coolingRound) {
            sawShopAfterCooling = true;
            expect(
              EmberRules.globalEmberCount(s.players),
              lessThanOrEqualTo(s.config.maxGlobalEmbers),
            );
            break;
          }
        }

        for (final c in clients) {
          final m = c.latestMatch;
          if (m == null) continue;
          final s = m.state;
          final me = s.playerById(c.playerId!);

          if (s.phase == GamePhase.stepDecision &&
              me.isAlive &&
              !me.stood &&
              !me.busted &&
              me.stepDecision == StepDecision.none) {
            final key = '${c.playerId}:dec:${s.roundNumber}:${s.stepNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(StandAction(playerId: c.playerId!));
            }
          } else if (s.phase == GamePhase.roundSettlement &&
              !s.settlementReadyPlayerIds.contains(c.playerId!)) {
            // On the cooling round, let the server's soft settlement countdown
            // auto-advance to shop so we prove cooling never stalls the timer!
            if (coolingRound != s.roundNumber) {
              final key = '${c.playerId}:settle:${s.roundNumber}';
              if (sentMarkers.add(key)) {
                c.sendAction(
                  ProceedFromSettlementAction(playerId: c.playerId!),
                );
              }
            }
          } else if (s.phase == GamePhase.shop &&
              !(me.shopState?.ready ?? true)) {
            final key = '${c.playerId}:shop:${s.roundNumber}';
            if (sentMarkers.add(key)) {
              c.sendAction(ShopReadyAction(playerId: c.playerId!));
            }
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(sawCoolingEvent, isTrue);
      expect(sawShopAfterCooling, isTrue);
    });
  });
}
