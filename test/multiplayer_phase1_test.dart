import 'dart:convert';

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
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/engine/projection/state_projector.dart';
import 'package:carrotjack/engine/serialization/engine_json.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/enchantment_clock.dart';
import 'package:carrotjack/ui/widgets/tabletop_board.dart';

class _StaticMatchController extends MatchController {
  _StaticMatchController(this._initial);
  final GameState _initial;

  @override
  GameState? build() => _initial;
}

class _StaticUiMetaNotifier extends MatchUiMetaNotifier {
  _StaticUiMetaNotifier(this._initial);
  final MatchUiMeta _initial;

  @override
  MatchUiMeta build() => _initial;
}

void main() {
  group('Multi-human Engine Initialization & Settlement Sync', () {
    test('GameEngine initializes custom 4-seat SeatSetup cleanly', () {
      const seats = [
        SeatSetup(id: 'u_0', name: '甲', seatType: SeatType.human),
        SeatSetup(id: 'u_1', name: '乙', seatType: SeatType.human),
        SeatSetup(id: 'bot_2', name: '机器人丙', seatType: SeatType.ai),
        SeatSetup(id: 'u_3', name: '丁', seatType: SeatType.human),
      ];
      final engine = GameEngine(
        config: const GameBalanceConfig(timerPreset: TurnTimerPreset.standard),
        seed: 77,
        seats: seats,
      );
      final s = engine.state;
      expect(s.config.timerPreset, TurnTimerPreset.standard);
      expect(s.players.map((p) => p.id).toList(), [
        'u_0',
        'u_1',
        'bot_2',
        'u_3',
      ]);
      expect(s.players.map((p) => p.name).toList(), ['甲', '乙', '机器人丙', '丁']);
      expect(s.players.map((p) => p.seatType).toList(), [
        SeatType.human,
        SeatType.human,
        SeatType.ai,
        SeatType.human,
      ]);
      for (int i = 0; i < 4; i++) {
        expect(s.players[i].seatIndex, i);
        expect(s.players[i].permanentDeck.length, 10);
      }
    });

    test('ProceedFromSettlementAction waits for all alive humans unless force=true', () {
      const seats = [
        SeatSetup(id: 'p0', name: '一号', seatType: SeatType.human),
        SeatSetup(id: 'p1', name: '二号', seatType: SeatType.human),
        SeatSetup(id: 'ai2', name: 'AI2', seatType: SeatType.ai),
        SeatSetup(id: 'ai3', name: 'AI3', seatType: SeatType.ai),
      ];
      final engine = GameEngine(seed: 19, seats: seats);

      // Drive round 1 to roundSettlement
      while (engine.state.phase == GamePhase.resolvingStep) {
        engine.dispatch(const AdvanceStepRevealAction());
      }
      expect(engine.state.phase, GamePhase.stepDecision);
      for (final p in engine.state.alivePlayers) {
        engine.dispatch(StandAction(playerId: p.id));
      }
      while (engine.state.phase == GamePhase.settlingEffects) {
        engine.dispatch(const AdvanceSettlementStepAction());
      }
      expect(engine.state.phase, GamePhase.roundSettlement);
      expect(engine.state.settlementReadyPlayerIds, isEmpty);

      // First human confirms -> stays in roundSettlement waiting for p1
      final afterP0 = engine.dispatch(
        const ProceedFromSettlementAction(playerId: 'p0'),
      );
      expect(afterP0.phase, GamePhase.roundSettlement);
      expect(afterP0.settlementReadyPlayerIds, ['p0']);

      // Second human confirms -> transitions to shop and clears ready list
      final afterP1 = engine.dispatch(
        const ProceedFromSettlementAction(playerId: 'p1'),
      );
      expect(afterP1.phase, GamePhase.shop);
      expect(afterP1.settlementReadyPlayerIds, isEmpty);

      // Verify force=true advances immediately even with zero acknowledgments
      final forcedEngine = GameEngine.fromState(afterP0, seed: 19);
      final forced = forcedEngine.dispatch(
        const ProceedFromSettlementAction(playerId: 'system', force: true),
      );
      expect(forced.phase, GamePhase.shop);
    });
  });

  group('EngineJson Round-Trip Serialization', () {
    test('All 14 GameAction subclasses round-trip losslessly', () {
      final actions = <GameAction>[
        const DrawCardAction(playerId: 'p0'),
        const StandAction(playerId: 'p1'),
        const ResolveRetrospectAction(playerId: 'p0', discard: true),
        const ResolveEnlistmentAction(playerId: 'p1', chosenCardId: 'c_9'),
        const ResolveBlessingSuitAction(playerId: 'p2', suit: CardSuit.diamond),
        const ResolvePackCardAction(playerId: 'p0', chosenCardId: 'c_42'),
        const ResolvePackCardAction(playerId: 'p0'),
        const ResolveChangeAction(
          playerId: 'p3',
          targetCardId: 'c_1',
          optionId: 'opt_2',
        ),
        const ResolveChangeAction(playerId: 'p3', skip: true),
        const ShopBuySlotAction(playerId: 'p0', slotIndex: 2),
        const ShopToggleLockAction(playerId: 'p1', slotIndex: 4),
        const ShopRefreshAction(playerId: 'p2'),
        const ShopReadyAction(playerId: 'p3'),
        const ProceedFromSettlementAction(playerId: 'p0'),
        const ProceedFromSettlementAction(playerId: 'system', force: true),
        const AdvanceStepRevealAction(),
        const AdvanceSettlementStepAction(),
      ];

      for (final original in actions) {
        final rawJson = jsonEncode(EngineJson.actionToJson(original));
        final decoded = EngineJson.actionFromJson(
          jsonDecode(rawJson) as Map<String, dynamic>,
        );
        expect(decoded.runtimeType, original.runtimeType);
        expect(decoded.playerId, original.playerId);
        expect(
          EngineJson.actionToJson(decoded),
          EngineJson.actionToJson(original),
        );
      }
    });

    test('Rich GameState (shop, blessings, events, settlement) round-trips losslessly', () {
      const seats = [
        SeatSetup(id: 'p0', name: '甲', seatType: SeatType.human),
        SeatSetup(id: 'p1', name: '乙', seatType: SeatType.human),
        SeatSetup(id: 'p2', name: '丙', seatType: SeatType.ai),
        SeatSetup(id: 'p3', name: '丁', seatType: SeatType.ai),
      ];
      final engine = GameEngine(
        config: const GameBalanceConfig(timerPreset: TurnTimerPreset.relaxed),
        seed: 101,
        seats: seats,
      );
      engine.debugGrantBlessing(
        'p0',
        BlessingId.bianXing,
        suit: CardSuit.heart,
      );
      engine.debugGrantBlessing('p1', BlessingId.baoJun);

      while (engine.state.phase == GamePhase.resolvingStep) {
        engine.dispatch(const AdvanceStepRevealAction());
      }
      for (final p in engine.state.alivePlayers) {
        engine.dispatch(StandAction(playerId: p.id));
      }
      while (engine.state.phase == GamePhase.settlingEffects) {
        engine.dispatch(const AdvanceSettlementStepAction());
      }
      // Advance into shop
      engine.dispatch(const ProceedFromSettlementAction(playerId: 'p0'));
      engine.dispatch(const ProceedFromSettlementAction(playerId: 'p1'));
      engine.dispatch(const ShopToggleLockAction(playerId: 'p0', slotIndex: 0));

      final sampleEvent = TriggerEvent(
        id: 'ev_99',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '乙',
        timing: TriggerTiming.bustPrevention,
        sourceName: '暴君',
        sourceSubtitle: '王庭肖像',
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.limitUp, label: '本轮上限 +5'),
        ],
        blessingId: BlessingId.baoJun,
        enchantment: CardEnchantment.gold,
        subjectCardId: 'c_12',
        cardMutations: const [
          CardMutationRecord(
            before: PlayingCard(
              id: 'c_12',
              suit: CardSuit.heart,
              rank: CardRank.eight,
            ),
            after: PlayingCard(
              id: 'c_12',
              suit: CardSuit.heart,
              rank: CardRank.seven,
            ),
          ),
        ],
        removedCardIds: const ['c_3', 'c_4'],
        discardedCard: const PlayingCard(
          id: 'c_88',
          suit: CardSuit.spade,
          rank: CardRank.two,
          enchantment: CardEnchantment.retrospect,
          isTemporary: true,
          numberValueOverride: 1,
        ),
        discardedHandIndex: 0,
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            scoreDelta: -2,
            scoreBadgeText: '→21',
            limitDelta: 5,
            extraDelta: 3,
            snapshot: VisualSeatSnapshot(
              currentPoints: 21,
              pointLimit: 26,
              extraPoints: 3,
              busted: false,
            ),
          ),
        ],
      );

      final richState = engine.state.copyWith(
        lastDispatchEvents: [sampleEvent],
        activePlaybackEvent: sampleEvent,
        playbackSeatSnapshots: const {
          'p1': VisualSeatSnapshot(
            currentPoints: 21,
            pointLimit: 26,
            extraPoints: 3,
            busted: false,
          ),
        },
        settlementReadyPlayerIds: const ['p0'],
      );

      final encoded = jsonEncode(EngineJson.gameStateToJson(richState));
      final restored = EngineJson.gameStateFromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );

      expect(
        EngineJson.gameStateToJson(restored),
        EngineJson.gameStateToJson(richState),
      );
      expect(restored.config.timerPreset, TurnTimerPreset.relaxed);
      expect(
        restored.activePlaybackEvent?.discardedCard?.numberValueOverride,
        1,
      );
      expect(restored.players[0].shopState?.slots.first.locked, isTrue);
    });
  });

  group('StateProjector Anti-Cheat & Hidden-Info Invariants', () {
    test('Hides opponent decisions, shops, and interactions while sorting every drawPile', () {
      final enchantedTop = const PlayingCard(
        id: 'c_top',
        suit: CardSuit.heart,
        rank: CardRank.king,
        enchantment: CardEnchantment.gold,
      );
      final lowCard = const PlayingCard(
        id: 'c_low',
        suit: CardSuit.spade,
        rank: CardRank.ace,
      );
      final midCard = const PlayingCard(
        id: 'c_mid',
        suit: CardSuit.diamond,
        rank: CardRank.seven,
      );

      final players = [
        PlayerState(
          id: 'p0',
          name: '视角甲',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 8,
          permanentDeck: [enchantedTop, lowCard, midCard],
          drawPile: [enchantedTop, midCard, lowCard],
          blessings: const [],
          stepDecision: StepDecision.draw,
          shopState: const ShopState(
            slots: [
              ShopSlot(
                slotIndex: 0,
                kind: ShopItemKind.blessing,
                basePrice: 6,
                purchased: false,
                locked: true,
                blessingId: BlessingId.baoJun,
              ),
            ],
            blessingDiscountActive: true,
            refreshesDone: 1,
            ready: false,
          ),
          lockedShopSlots: const [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 6,
              purchased: false,
              locked: true,
              blessingId: BlessingId.baoJun,
            ),
          ],
          pendingInteractions: [
            PendingInteraction(
              id: 'i_self',
              kind: PendingInteractionKind.enlistmentInspect,
              title: '入伍检查',
              subtitle: '选 1 张',
              cardCandidates: [enchantedTop, lowCard],
            ),
          ],
        ),
        PlayerState(
          id: 'p1',
          name: '对手乙',
          seatIndex: 1,
          seatType: SeatType.human,
          hp: 10,
          gold: 5,
          permanentDeck: [enchantedTop, lowCard],
          drawPile: [enchantedTop, lowCard],
          blessings: const [],
          stepDecision: StepDecision.stand,
          shopState: const ShopState(
            slots: [
              ShopSlot(
                slotIndex: 0,
                kind: ShopItemKind.cardPack,
                basePrice: 1,
                purchased: false,
                cardPackType: CardPackType.small,
              ),
            ],
            blessingDiscountActive: false,
            refreshesDone: 2,
            ready: true,
          ),
          lockedShopSlots: const [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              locked: true,
              cardPackType: CardPackType.small,
            ),
          ],
          pendingInteractions: [
            PendingInteraction(
              id: 'i_opp',
              kind: PendingInteractionKind.retrospectDiscard,
              title: '回溯',
              subtitle: '弃留',
              cardCandidates: [midCard],
            ),
          ],
        ),
        const PlayerState(
          id: 'p2',
          name: 'AI丙',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 10,
          gold: 0,
          permanentDeck: [],
          blessings: [],
        ),
        const PlayerState(
          id: 'p3',
          name: 'AI丁',
          seatIndex: 3,
          seatType: SeatType.ai,
          hp: 10,
          gold: 0,
          permanentDeck: [],
          blessings: [],
        ),
      ];

      final raw = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        players: players,
      );

      final view = StateProjector.projectForViewer(raw, 'p0');
      final self = view.playerById('p0');
      final opp = view.playerById('p1');

      // 1. Both self and opponent drawPiles are sorted (spade A before heart K),
      //    yet real top-card enchantment cue (gold) is preserved!
      expect(self.drawPile.first.id, 'c_low');
      expect(self.visibleTopDrawEnchantment, CardEnchantment.gold);
      expect(opp.drawPile.first.id, 'c_low');
      expect(opp.visibleTopDrawEnchantment, CardEnchantment.gold);

      // 2. Self keeps own real decision, shop slots, locked slots, and interactions
      expect(self.stepDecision, StepDecision.draw);
      expect(self.shopState?.slots.length, 1);
      expect(self.lockedShopSlots.length, 1);
      expect(self.pendingInteractions.length, 1);

      // 3. Opponent's draw/stand is masked as lockedHidden; shop/locks/interactions stripped
      expect(opp.stepDecision, StepDecision.lockedHidden);
      expect(opp.shopState?.ready, isTrue);
      expect(opp.shopState?.slots, isEmpty);
      expect(opp.shopState?.refreshesDone, 0);
      expect(opp.lockedShopSlots, isEmpty);
      expect(opp.pendingInteractions, isEmpty);
    });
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
                () => _StaticMatchController(projectedForP2),
              ),
              matchUiMetaProvider.overrideWith(
                () => _StaticUiMetaNotifier(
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
                () => _StaticMatchController(spectateState),
              ),
              matchUiMetaProvider.overrideWith(
                () => _StaticUiMetaNotifier(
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
