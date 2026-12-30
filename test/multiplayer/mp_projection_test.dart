import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/game_engine.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/round_modifier_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/engine/projection/state_projector.dart';
import 'package:carrotjack/engine/serialization/engine_json.dart';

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
        config: const GameBalanceConfig(
          timerPreset: TurnTimerPreset.relaxed,
          cardPoolMode: CardPoolMode.reverie,
          matchFormat: MatchFormat.points,
          enableRoundModifiers: true,
          awakeningExtraWeightMultiplier: 3.0,
        ),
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
        enchantment: CardEnchantment.ember,
        modifierId: RoundModifierId.emberAirdrop,
        isBlindCardReveal: true,
        subjectCardId: 'c_12',
        cardMutations: const [
          CardMutationRecord(
            before: PlayingCard(
              id: 'c_12',
              suit: CardSuit.heart,
              rank: CardRank.eight,
              enchantment: CardEnchantment.ember,
              emberTier: 2,
            ),
            after: PlayingCard(
              id: 'c_12',
              suit: CardSuit.heart,
              rank: CardRank.seven,
              isBlindHidden: true,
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

      final sampleLoot = const ShopPackLoot(
        id: 'loot_42',
        packType: CardPackType.large,
        cards: [
          PlayingCard(id: 'l_1', suit: CardSuit.heart, rank: CardRank.eight),
          PlayingCard(
            id: 'l_2',
            suit: CardSuit.spade,
            rank: CardRank.nine,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(id: 'l_3', suit: CardSuit.club, rank: CardRank.ten),
        ],
        doubledByKuoJun: true,
      );
      final richPlayers = [...engine.state.players];
      richPlayers[0] = richPlayers[0].copyWith(
        freeAllPackUsedThisShop: true,
        goldTideGoldThisRound: 4,
        shopState: richPlayers[0].shopState?.copyWith(
          freeRefreshesRemaining: 2,
          changePackPriceOverride: 1,
          lastPackLoot: sampleLoot,
        ),
        pendingInteractions: const [
          PendingInteraction(
            id: 'inter_change_1',
            kind: PendingInteractionKind.chooseChangeCardAndEffect,
            title: '附术变化',
            subtitle: '选附术',
            changePackType: ChangePackType.enchantment,
            changeOptions: [
              ChangeOption(
                id: 'opt_ember',
                kind: ChangeEffectKind.toEnchantment,
                label: '附术·火种',
                enchantment: CardEnchantment.ember,
                disabledReason: '全桌已满 2 颗',
              ),
            ],
          ),
        ],
      );
      richPlayers[1] = richPlayers[1].copyWith(
        sevenTransgressionCount: 2,
        colossusOverstepTriggeredThisRound: true,
        freeAllPackUsedThisShop: true,
        carrotPoints: 12,
        roundWinCount: 2,
        bustCount: 1,
        roundBonusCarrotPoints: 1,
        bestRoundPoints: 21,
        shopSeenBlessingCounts: const {
          BlessingId.baoJun: 3,
          BlessingId.qiDeJieFang: 1,
        },
      );
      final richSettlement = RoundSettlementRecord(
        roundNumber: 7,
        results: const [
          PlayerRoundResult(
            playerId: 'p1',
            playerName: '乙',
            rank: 1,
            busted: false,
            basePoints: 21,
            extraPoints: 0,
            finalPoints: 21,
            pointLimit: 21,
            hpDelta: 0,
            goldDelta: 9,
            hpAfter: 10,
            pointsDelta: 9,
            rankPointsDelta: 8,
            bonusPointsDelta: 1,
            pointsAfter: 12,
            handSnapshot: [],
            notes: ['决胜轮×2'],
          ),
        ],
      );
      final richState = engine.state.copyWith(
        players: richPlayers,
        activeRoundModifier: RoundModifierId.nightMarket,
        scheduledModifierRounds: const [2, 5, 7],
        usedRoundModifiers: const [
          RoundModifierId.emberAirdrop,
          RoundModifierId.nightMarket,
        ],
        normalRoundsSinceModifier: 1,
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
        lastSettlement: richSettlement,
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
      expect(restored.config.cardPoolMode, CardPoolMode.reverie);
      expect(restored.config.matchFormat, MatchFormat.points);
      expect(restored.config.enableRoundModifiers, isTrue);
      expect(restored.config.isEmberEnabled, isTrue);
      expect(restored.config.isRoundModifiersEnabled, isTrue);
      expect(restored.config.awakeningExtraWeightMultiplier, 3.0);
      expect(restored.activeRoundModifier, RoundModifierId.nightMarket);
      expect(restored.scheduledModifierRounds, const [2, 5, 7]);
      expect(restored.usedRoundModifiers, const [
        RoundModifierId.emberAirdrop,
        RoundModifierId.nightMarket,
      ]);
      expect(restored.normalRoundsSinceModifier, 1);
      expect(restored.players[0].freeAllPackUsedThisShop, isTrue);
      expect(restored.players[0].goldTideGoldThisRound, 4);
      expect(restored.players[0].shopState?.freeRefreshesRemaining, 2);
      expect(restored.players[0].shopState?.changePackPriceOverride, 1);
      expect(
        restored
            .players[0]
            .pendingInteractions
            .first
            .changeOptions
            .first
            .disabledReason,
        '全桌已满 2 颗',
      );
      expect(
        restored.activePlaybackEvent?.modifierId,
        RoundModifierId.emberAirdrop,
      );
      expect(restored.activePlaybackEvent?.isBlindCardReveal, isTrue);
      expect(
        restored.activePlaybackEvent?.cardMutations.first.before.emberTier,
        2,
      );
      expect(
        restored.activePlaybackEvent?.cardMutations.first.after.isBlindHidden,
        isTrue,
      );

      // MatchRulesConfig.fromJson defaults missing enableRoundModifiers by cardPoolMode
      expect(
        MatchRulesConfig.fromJson(const {'cardPoolMode': 'classic'})
            .enableRoundModifiers,
        isFalse,
      );
      expect(
        MatchRulesConfig.fromJson(const {'cardPoolMode': 'reverie'})
            .enableRoundModifiers,
        isTrue,
      );
      expect(
        MatchRulesConfig.fromJson(const {
          'cardPoolMode': 'reverie',
          'enableRoundModifiers': false,
        }).enableRoundModifiers,
        isFalse,
      );
      expect(restored.players[0].shopState?.lastPackLoot?.id, 'loot_42');
      expect(
        restored.players[0].shopState?.lastPackLoot?.packType,
        CardPackType.large,
      );
      expect(restored.players[0].shopState?.lastPackLoot?.cards.length, 3);
      expect(
        restored.players[0].shopState?.lastPackLoot?.doubledByKuoJun,
        isTrue,
      );
      expect(restored.players[1].sevenTransgressionCount, 2);
      expect(restored.players[1].colossusOverstepTriggeredThisRound, isTrue);
      expect(restored.players[1].freeAllPackUsedThisShop, isTrue);
      expect(restored.players[1].carrotPoints, 12);
      expect(restored.players[1].roundWinCount, 2);
      expect(restored.players[1].bustCount, 1);
      expect(restored.players[1].roundBonusCarrotPoints, 1);
      expect(restored.players[1].bestRoundPoints, 21);
      expect(restored.lastSettlement?.results.first.pointsDelta, 9);
      expect(restored.lastSettlement?.results.first.rankPointsDelta, 8);
      expect(restored.lastSettlement?.results.first.bonusPointsDelta, 1);
      expect(restored.lastSettlement?.results.first.pointsAfter, 12);
      expect(restored.players[1].shopSeenBlessingCounts, const {
        BlessingId.baoJun: 3,
        BlessingId.qiDeJieFang: 1,
      });
      expect(
        restored.activePlaybackEvent?.discardedCard?.numberValueOverride,
        1,
      );
      expect(restored.players[0].shopState?.slots.first.locked, isTrue);

      // Missing v3/v2 optional fields default cleanly (backwards-compatible)
      final legacyPlayerJson = EngineJson.playerToJson(richPlayers[1])
        ..remove('sevenTransgressionCount')
        ..remove('colossusOverstepTriggeredThisRound')
        ..remove('freeAllPackUsedThisShop')
        ..remove('shopSeenBlessingCounts')
        ..remove('carrotPoints')
        ..remove('roundWinCount')
        ..remove('bustCount')
        ..remove('roundBonusCarrotPoints');
      final decodedLegacy = EngineJson.playerFromJson(legacyPlayerJson);
      expect(decodedLegacy.sevenTransgressionCount, 0);
      expect(decodedLegacy.colossusOverstepTriggeredThisRound, isFalse);
      expect(decodedLegacy.freeAllPackUsedThisShop, isFalse);
      expect(decodedLegacy.shopSeenBlessingCounts, isEmpty);
      expect(decodedLegacy.carrotPoints, 0);
      expect(decodedLegacy.roundWinCount, 0);
      expect(decodedLegacy.bustCount, 0);
      expect(decodedLegacy.roundBonusCarrotPoints, 0);

      // Empty shopSeenBlessingCounts is omitted from wire JSON
      expect(
        EngineJson.playerToJson(decodedLegacy)
            .containsKey('shopSeenBlessingCounts'),
        isFalse,
      );
    });

    test('_startNextRound resets sevenTransgressionCount to 0', () {
      const seats = [
        SeatSetup(id: 'p0', name: '甲', seatType: SeatType.human),
        SeatSetup(id: 'p1', name: '乙', seatType: SeatType.ai),
        SeatSetup(id: 'p2', name: '丙', seatType: SeatType.ai),
        SeatSetup(id: 'p3', name: '丁', seatType: SeatType.ai),
      ];
      final engine = GameEngine(seed: 17, seats: seats);
      while (engine.state.phase == GamePhase.resolvingStep) {
        engine.dispatch(const AdvanceStepRevealAction());
      }
      for (final p in engine.state.alivePlayers) {
        engine.dispatch(StandAction(playerId: p.id));
      }
      while (engine.state.phase == GamePhase.settlingEffects) {
        engine.dispatch(const AdvanceSettlementStepAction());
      }
      engine.dispatch(const ProceedFromSettlementAction(playerId: 'p0'));
      expect(engine.state.phase, GamePhase.shop);

      // Inject sevenTransgressionCount = 2 before transitioning into Round 2
      final injectedPlayers = [
        for (final p in engine.state.players)
          p.id == 'p0' ? p.copyWith(sevenTransgressionCount: 2) : p,
      ];
      final roundEngine = GameEngine.fromState(
        engine.state.copyWith(players: injectedPlayers),
        seed: 17,
      );
      for (final p in roundEngine.state.alivePlayers) {
        roundEngine.dispatch(ShopReadyAction(playerId: p.id));
      }
      expect(roundEngine.state.roundNumber, 2);
      expect(roundEngine.state.playerById('p0').sevenTransgressionCount, 0);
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
          sevenTransgressionCount: 1,
          colossusOverstepTriggeredThisRound: true,
          freeAllPackUsedThisShop: true,
          bestRoundPoints: 21,
          carrotPoints: 10,
          roundWinCount: 2,
          bustCount: 0,
          roundBonusCarrotPoints: 1,
          shopState: ShopState(
            slots: const [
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
            lastPackLoot: ShopPackLoot(
              id: 'loot_self',
              packType: CardPackType.heart,
              cards: [enchantedTop, midCard, lowCard],
              doubledByKuoJun: true,
            ),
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
          shopSeenBlessingCounts: const {
            BlessingId.baoJun: 2,
            BlessingId.zhongHun: 1,
          },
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
          sevenTransgressionCount: 2,
          colossusOverstepTriggeredThisRound: true,
          freeAllPackUsedThisShop: true,
          bestRoundPoints: 19,
          carrotPoints: 7,
          roundWinCount: 1,
          bustCount: 2,
          roundBonusCarrotPoints: 1,
          shopState: ShopState(
            slots: const [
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
            lastPackLoot: ShopPackLoot(
              id: 'loot_opp_secret',
              packType: CardPackType.small,
              cards: [lowCard, midCard, enchantedTop],
              doubledByKuoJun: false,
            ),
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
          shopSeenBlessingCounts: const {BlessingId.qiDeJieFang: 4},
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

      // 2. Self keeps own real decision, shop slots, lastPackLoot, freeAllPackUsedThisShop, locked slots, and interactions
      expect(self.stepDecision, StepDecision.draw);
      expect(self.freeAllPackUsedThisShop, isTrue);
      expect(self.shopState?.slots.length, 1);
      expect(self.shopState?.lastPackLoot?.id, 'loot_self');
      expect(self.shopState?.lastPackLoot?.cards.length, 3);
      expect(self.shopState?.lastPackLoot?.doubledByKuoJun, isTrue);
      expect(self.lockedShopSlots.length, 1);
      expect(self.pendingInteractions.length, 1);

      // 3. Opponent's draw/stand is masked as lockedHidden; shop/loot/freeAllPackUsedThisShop/locks/interactions stripped
      expect(opp.stepDecision, StepDecision.lockedHidden);
      expect(opp.freeAllPackUsedThisShop, isFalse);
      expect(opp.shopState?.ready, isTrue);
      expect(opp.shopState?.slots, isEmpty);
      expect(opp.shopState?.refreshesDone, 0);
      expect(opp.shopState?.lastPackLoot, isNull);
      expect(opp.lockedShopSlots, isEmpty);
      expect(opp.pendingInteractions, isEmpty);

      // 4. Public round & points standings state is preserved verbatim for both self & opponent
      expect(self.sevenTransgressionCount, 1);
      expect(opp.sevenTransgressionCount, 2);
      expect(self.colossusOverstepTriggeredThisRound, isTrue);
      expect(opp.colossusOverstepTriggeredThisRound, isTrue);
      expect(self.carrotPoints, 10);
      expect(self.roundWinCount, 2);
      expect(self.bustCount, 0);
      expect(self.bestRoundPoints, 21);
      expect(self.roundBonusCarrotPoints, 1);
      expect(opp.carrotPoints, 7);
      expect(opp.roundWinCount, 1);
      expect(opp.bustCount, 2);
      expect(opp.bestRoundPoints, 19);
      expect(opp.roundBonusCarrotPoints, 1);
      expect(self.drawPileProjected, isTrue);
      expect(opp.drawPileProjected, isTrue);

      // 5. shopSeenBlessingCounts is cleared for every seat (self & opponents) and omitted from wire JSON
      expect(self.shopSeenBlessingCounts, isEmpty);
      expect(opp.shopSeenBlessingCounts, isEmpty);
      expect(
        EngineJson.playerToJson(self).containsKey('shopSeenBlessingCounts'),
        isFalse,
      );
      expect(
        EngineJson.playerToJson(opp).containsKey('shopSeenBlessingCounts'),
        isFalse,
      );
    });

    test('Unenchanted real top card does not leak sorted-first enchantment after projection and JSON round-trip', () {
      const normalTop = PlayingCard(
        id: 'c_real_top',
        suit: CardSuit.diamond,
        rank: CardRank.seven,
      );
      const sortedFirstRetrospect = PlayingCard(
        id: 'c_sorted_first',
        suit: CardSuit.spade,
        rank: CardRank.seven,
        enchantment: CardEnchantment.retrospect,
      );
      const anotherCard = PlayingCard(
        id: 'c_tail',
        suit: CardSuit.club,
        rank: CardRank.seven,
      );

      final players = [
        const PlayerState(
          id: 'p0',
          name: '视角甲',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 3,
          permanentDeck: [normalTop, sortedFirstRetrospect, anotherCard],
          drawPile: [normalTop, sortedFirstRetrospect, anotherCard],
          blessings: [],
        ),
        const PlayerState(
          id: 'p1',
          name: '对手乙',
          seatIndex: 1,
          seatType: SeatType.human,
          hp: 10,
          gold: 3,
          permanentDeck: [normalTop, sortedFirstRetrospect],
          drawPile: [normalTop, sortedFirstRetrospect],
          blessings: [],
        ),
        const PlayerState(
          id: 'p2',
          name: 'AI丙',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 10,
          gold: 0,
          permanentDeck: [sortedFirstRetrospect, normalTop],
          drawPile: [sortedFirstRetrospect, normalTop],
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
        roundNumber: 6,
        stepNumber: 4,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        players: players,
      );

      // Local unprojected state reads drawPile.first directly.
      expect(raw.playerById('p0').visibleTopDrawEnchantment, isNull);
      expect(
        raw.playerById('p2').visibleTopDrawEnchantment,
        CardEnchantment.retrospect,
      );

      final projected = StateProjector.projectForViewer(raw, 'p0');
      final encoded = jsonEncode(EngineJson.gameStateToJson(projected));
      final restored = EngineJson.gameStateFromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );

      for (final state in [projected, restored]) {
        final self = state.playerById('p0');
        final opp = state.playerById('p1');
        final aiWithRealRetrospectTop = state.playerById('p2');

        // drawPile is sorted so spade 7 [retrospect] is at index 0,
        // yet real top card is unenchanted diamond 7 -> must render normal back (null).
        expect(self.drawPileProjected, isTrue);
        expect(self.drawPile.first.id, 'c_sorted_first');
        expect(self.drawPile.first.enchantment, CardEnchantment.retrospect);
        expect(self.visibleTopDrawEnchantment, isNull);

        expect(opp.drawPileProjected, isTrue);
        expect(opp.drawPile.first.id, 'c_sorted_first');
        expect(opp.visibleTopDrawEnchantment, isNull);

        // Seat whose real top card actually has retrospect still displays retrospect.
        expect(aiWithRealRetrospectTop.drawPileProjected, isTrue);
        expect(
          aiWithRealRetrospectTop.visibleTopDrawEnchantment,
          CardEnchantment.retrospect,
        );
      }
    });

    test('Top draw card with CardEnchantment.ember is always disguised as normal back for both self and opponents', () {
      const emberTop = PlayingCard(
        id: 'c_ember_top',
        suit: CardSuit.heart,
        rank: CardRank.nine,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const normalCard = PlayingCard(
        id: 'c_normal',
        suit: CardSuit.spade,
        rank: CardRank.five,
      );

      final raw = GameState(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        players: const [
          PlayerState(
            id: 'p0',
            name: '视角甲',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 3,
            permanentDeck: [emberTop, normalCard],
            drawPile: [emberTop, normalCard],
            blessings: [],
          ),
          PlayerState(
            id: 'p1',
            name: '对手乙',
            seatIndex: 1,
            seatType: SeatType.human,
            hp: 10,
            gold: 3,
            permanentDeck: [emberTop, normalCard],
            drawPile: [emberTop, normalCard],
            blessings: [],
          ),
          PlayerState(
            id: 'p2',
            name: 'AI丙',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
          PlayerState(
            id: 'p3',
            name: 'AI丁',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );

      // Even unprojected local state hides ember on top of drawPile.
      expect(raw.playerById('p0').visibleTopDrawEnchantment, isNull);
      expect(raw.playerById('p1').visibleTopDrawEnchantment, isNull);

      final projected = StateProjector.projectForViewer(raw, 'p0');
      expect(projected.playerById('p0').topDrawEnchantment, isNull);
      expect(projected.playerById('p0').visibleTopDrawEnchantment, isNull);
      expect(projected.playerById('p1').topDrawEnchantment, isNull);
      expect(projected.playerById('p1').visibleTopDrawEnchantment, isNull);

      // PlayingCard.copyWith automatically clears emberTier when clearing or switching enchantment.
      expect(emberTop.resolvedEmberTier, 2);
      expect(emberTop.copyWith(clearEnchantment: true).emberTier, isNull);
      expect(
        emberTop.copyWith(enchantment: CardEnchantment.gold).emberTier,
        isNull,
      );
      expect(emberTop.copyWith(emberTier: 5).emberTier, 3);
    });
  });
}
