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
          emberAirdropMaxGlobalEmbers: 4,
          emberAirdropLeaderTopWindow: 2,
          emberAirdropExtraPointsBonus: 5,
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
        freeAllPacksUsedThisShop: 1,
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
        freeAllPacksUsedThisShop: 2,
        roundStartEmberIds: const ['em_start_1'],
        guiYiUsedThisRound: true,
        ceFengUsedThisRound: true,
        faceCardsDrawnThisRound: 5,
        xieTongTriggersThisRound: 3,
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
      final coolingSampleEvent = const TriggerEvent(
        id: 'ev_cool_rt',
        seatIndex: 0,
        playerId: 'p0',
        playerName: '甲',
        timing: TriggerTiming.settlement,
        sourceName: '附术·火种',
        sourceSubtitle: '余烬冷却 · 降阶漂移',
        enchantment: CardEnchantment.ember,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.enchant,
            label: '2阶 → 1阶 漂移至 乙',
          ),
        ],
        emberCoolingFromPlayerId: 'p0',
        emberCoolingToPlayerId: 'p1',
        emberCoolingFromTier: 2,
        emberCoolingToTier: 1,
      );
      final richState = engine.state.copyWith(
        players: richPlayers,
        emberCoolingResolvedThisRound: true,
        activeRoundModifier: RoundModifierId.nightMarket,
        scheduledModifierRounds: const [2, 5, 7],
        usedRoundModifiers: const [
          RoundModifierId.emberAirdrop,
          RoundModifierId.nightMarket,
        ],
        normalRoundsSinceModifier: 1,
        lastDispatchEvents: [sampleEvent, coolingSampleEvent],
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
      expect(restored.config.emberAirdropMaxGlobalEmbers, 4);
      expect(restored.config.emberAirdropLeaderTopWindow, 2);
      expect(restored.config.emberAirdropExtraPointsBonus, 5);
      expect(restored.config.awakeningExtraWeightMultiplier, 3.0);
      expect(restored.activeRoundModifier, RoundModifierId.nightMarket);
      expect(restored.scheduledModifierRounds, const [2, 5, 7]);
      expect(restored.usedRoundModifiers, const [
        RoundModifierId.emberAirdrop,
        RoundModifierId.nightMarket,
      ]);
      expect(restored.normalRoundsSinceModifier, 1);
      expect(restored.players[0].freeAllPacksUsedThisShop, 1);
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
      expect(restored.players[1].freeAllPacksUsedThisShop, 2);
      expect(restored.players[1].roundStartEmberIds, const ['em_start_1']);
      expect(restored.players[1].guiYiUsedThisRound, isTrue);
      expect(restored.players[1].ceFengUsedThisRound, isTrue);
      expect(restored.players[1].faceCardsDrawnThisRound, 5);
      expect(restored.players[1].xieTongTriggersThisRound, 3);
      expect(restored.players[1].carrotPoints, 12);
      expect(restored.players[1].roundWinCount, 2);
      expect(restored.players[1].bustCount, 1);
      expect(restored.players[1].roundBonusCarrotPoints, 1);
      expect(restored.players[1].bestRoundPoints, 21);
      expect(restored.emberCoolingResolvedThisRound, isTrue);
      expect(restored.lastDispatchEvents.length, 2);
      final restoredCoolingEv = restored.lastDispatchEvents[1];
      expect(restoredCoolingEv.emberCoolingFromPlayerId, 'p0');
      expect(restoredCoolingEv.emberCoolingToPlayerId, 'p1');
      expect(restoredCoolingEv.emberCoolingFromTier, 2);
      expect(restoredCoolingEv.emberCoolingToTier, 1);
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

      // Missing v3/v2/v4-p3 optional fields default cleanly (backwards-compatible)
      final legacyPlayerJson = EngineJson.playerToJson(richPlayers[1])
        ..remove('sevenTransgressionCount')
        ..remove('colossusOverstepTriggeredThisRound')
        ..remove('freeAllPacksUsedThisShop')
        ..remove('roundStartEmberIds')
        ..remove('guiYiUsedThisRound')
        ..remove('ceFengUsedThisRound')
        ..remove('faceCardsDrawnThisRound')
        ..remove('xieTongTriggersThisRound')
        ..remove('shopSeenBlessingCounts')
        ..remove('carrotPoints')
        ..remove('roundWinCount')
        ..remove('bustCount')
        ..remove('roundBonusCarrotPoints');
      final decodedLegacy = EngineJson.playerFromJson(legacyPlayerJson);
      expect(decodedLegacy.sevenTransgressionCount, 0);
      expect(decodedLegacy.colossusOverstepTriggeredThisRound, isFalse);
      expect(decodedLegacy.freeAllPacksUsedThisShop, 0);
      expect(decodedLegacy.roundStartEmberIds, isEmpty);
      expect(decodedLegacy.guiYiUsedThisRound, isFalse);
      expect(decodedLegacy.ceFengUsedThisRound, isFalse);
      expect(decodedLegacy.faceCardsDrawnThisRound, 0);
      expect(decodedLegacy.xieTongTriggersThisRound, 0);
      expect(decodedLegacy.shopSeenBlessingCounts, isEmpty);
      expect(decodedLegacy.carrotPoints, 0);
      expect(decodedLegacy.roundWinCount, 0);
      expect(decodedLegacy.bustCount, 0);
      expect(decodedLegacy.roundBonusCarrotPoints, 0);

      // Default/empty v4-p3 fields are omitted from wire JSON
      final compactPlayerJson = EngineJson.playerToJson(decodedLegacy);
      expect(compactPlayerJson.containsKey('shopSeenBlessingCounts'), isFalse);
      expect(compactPlayerJson.containsKey('roundStartEmberIds'), isFalse);
      expect(compactPlayerJson.containsKey('guiYiUsedThisRound'), isFalse);
      expect(compactPlayerJson.containsKey('ceFengUsedThisRound'), isFalse);
      expect(compactPlayerJson.containsKey('faceCardsDrawnThisRound'), isFalse);
      expect(
        compactPlayerJson.containsKey('xieTongTriggersThisRound'),
        isFalse,
      );

      // Legacy JSON with removed emberCoolingNotes key still decodes cleanly (v4 compatible)
      final legacySettlementJson = <String, dynamic>{
        ...EngineJson.settlementRecordToJson(richSettlement),
        'emberCoolingNotes': const ['旧键忽略'],
      };
      final decodedLegacySettlement = EngineJson.settlementRecordFromJson(
        legacySettlementJson,
      );
      expect(decodedLegacySettlement.roundNumber, 7);
      expect(
        EngineJson.settlementRecordToJson(decodedLegacySettlement)
            .containsKey('emberCoolingNotes'),
        isFalse,
      );

      // Default false/null v4 ember cooling fields are omitted from wire JSON
      final defaultStateJson = EngineJson.gameStateToJson(
        restored.copyWith(emberCoolingResolvedThisRound: false),
      );
      expect(
        defaultStateJson.containsKey('emberCoolingResolvedThisRound'),
        isFalse,
      );
      expect(
        EngineJson.gameStateFromJson(defaultStateJson)
            .emberCoolingResolvedThisRound,
        isFalse,
      );
      final plainEvJson = EngineJson.triggerEventToJson(sampleEvent);
      expect(plainEvJson.containsKey('emberCoolingFromPlayerId'), isFalse);
      expect(plainEvJson.containsKey('emberCoolingToPlayerId'), isFalse);
      expect(plainEvJson.containsKey('emberCoolingFromTier'), isFalse);
      expect(plainEvJson.containsKey('emberCoolingToTier'), isFalse);

      final defaultConfigJson = EngineJson.configToJson(
        GameBalanceConfig.standard,
      );
      expect(
        defaultConfigJson.containsKey('emberAirdropMaxGlobalEmbers'),
        isFalse,
      );
      expect(
        defaultConfigJson.containsKey('emberAirdropLeaderTopWindow'),
        isFalse,
      );
      expect(
        defaultConfigJson.containsKey('emberAirdropExtraPointsBonus'),
        isFalse,
      );
      final decodedDefaultConfig = EngineJson.configFromJson(defaultConfigJson);
      expect(decodedDefaultConfig.emberAirdropMaxGlobalEmbers, 3);
      expect(decodedDefaultConfig.emberAirdropLeaderTopWindow, 3);
      expect(decodedDefaultConfig.emberAirdropExtraPointsBonus, 4);
    });

    test('_startNextRound resets per-round counters and P3 round flags', () {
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

      // Inject per-round counters & flags before transitioning into Round 2
      final injectedPlayers = [
        for (final p in engine.state.players)
          p.id == 'p0'
              ? p.copyWith(
                  sevenTransgressionCount: 2,
                  roundStartEmberIds: const ['em_old'],
                  guiYiUsedThisRound: true,
                  ceFengUsedThisRound: true,
                  faceCardsDrawnThisRound: 6,
                  xieTongTriggersThisRound: 4,
                )
              : p,
      ];
      final roundEngine = GameEngine.fromState(
        engine.state.copyWith(players: injectedPlayers),
        seed: 17,
      );
      for (final p in roundEngine.state.alivePlayers) {
        roundEngine.dispatch(ShopReadyAction(playerId: p.id));
      }
      expect(roundEngine.state.roundNumber, 2);
      final p0After = roundEngine.state.playerById('p0');
      expect(p0After.sevenTransgressionCount, 0);
      expect(p0After.roundStartEmberIds, isEmpty);
      expect(p0After.guiYiUsedThisRound, isFalse);
      expect(p0After.ceFengUsedThisRound, isFalse);
      expect(p0After.faceCardsDrawnThisRound, 0);
      expect(p0After.xieTongTriggersThisRound, 0);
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
          freeAllPacksUsedThisShop: 1,
          roundStartEmberIds: const ['em_self'],
          guiYiUsedThisRound: true,
          ceFengUsedThisRound: true,
          faceCardsDrawnThisRound: 3,
          xieTongTriggersThisRound: 2,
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
          freeAllPacksUsedThisShop: 2,
          roundStartEmberIds: const ['em_opp'],
          guiYiUsedThisRound: true,
          ceFengUsedThisRound: true,
          faceCardsDrawnThisRound: 4,
          xieTongTriggersThisRound: 1,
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

      // 2. Self keeps own real decision, shop slots, lastPackLoot, freeAllPacksUsedThisShop, locked slots, and interactions
      expect(self.stepDecision, StepDecision.draw);
      expect(self.freeAllPacksUsedThisShop, 1);
      expect(self.shopState?.slots.length, 1);
      expect(self.shopState?.lastPackLoot?.id, 'loot_self');
      expect(self.shopState?.lastPackLoot?.cards.length, 3);
      expect(self.shopState?.lastPackLoot?.doubledByKuoJun, isTrue);
      expect(self.lockedShopSlots.length, 1);
      expect(self.pendingInteractions.length, 1);

      // 3. Opponent's draw/stand is masked as lockedHidden; shop/loot/freeAllPacksUsedThisShop/locks/interactions stripped
      expect(opp.stepDecision, StepDecision.lockedHidden);
      expect(opp.freeAllPacksUsedThisShop, 0);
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

      // 5. shopSeenBlessingCounts & roundStartEmberIds are cleared for every seat and omitted from wire JSON;
      //    non-blind round keeps per-round P3 counters visible
      expect(self.shopSeenBlessingCounts, isEmpty);
      expect(opp.shopSeenBlessingCounts, isEmpty);
      expect(self.roundStartEmberIds, isEmpty);
      expect(opp.roundStartEmberIds, isEmpty);
      expect(self.guiYiUsedThisRound, isTrue);
      expect(self.ceFengUsedThisRound, isTrue);
      expect(self.faceCardsDrawnThisRound, 3);
      expect(self.xieTongTriggersThisRound, 2);
      expect(opp.guiYiUsedThisRound, isTrue);
      expect(opp.ceFengUsedThisRound, isTrue);
      expect(opp.faceCardsDrawnThisRound, 4);
      expect(opp.xieTongTriggersThisRound, 1);
      expect(
        EngineJson.playerToJson(self).containsKey('shopSeenBlessingCounts'),
        isFalse,
      );
      expect(
        EngineJson.playerToJson(opp).containsKey('shopSeenBlessingCounts'),
        isFalse,
      );
      expect(
        EngineJson.playerToJson(self).containsKey('roundStartEmberIds'),
        isFalse,
      );
      expect(
        EngineJson.playerToJson(opp).containsKey('roundStartEmberIds'),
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

    test('《盲盒牌桌》 redacts opponent hands, discards, drawPile IDs, points, events, and current-round logs until settlingEffects', () {
      const oppGoldHand = PlayingCard(
        id: 'opp_h1',
        suit: CardSuit.heart,
        rank: CardRank.king,
        enchantment: CardEnchantment.gold,
      );
      const oppEmberHand = PlayingCard(
        id: 'opp_h2',
        suit: CardSuit.diamond,
        rank: CardRank.nine,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const oppDiscarded = PlayingCard(
        id: 'opp_disc',
        suit: CardSuit.club,
        rank: CardRank.eight,
        enchantment: CardEnchantment.retrospect,
      );
      const oppDraw1 = PlayingCard(
        id: 'opp_d1',
        suit: CardSuit.heart,
        rank: CardRank.seven,
        enchantment: CardEnchantment.kingdom,
      );
      const oppDraw2 = PlayingCard(
        id: 'opp_d2',
        suit: CardSuit.club,
        rank: CardRank.five,
      );
      const selfHand = PlayingCard(
        id: 'self_h1',
        suit: CardSuit.heart,
        rank: CardRank.ten,
      );

      final oppDrawEvent = TriggerEvent(
        id: 'ev_opp_draw',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手乙',
        timing: TriggerTiming.cardDraw,
        sourceName: '抽牌 ♥K',
        sourceSubtitle: '新抽手牌',
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.scoreUp, label: '当前点数 +10'),
        ],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            scoreDelta: 10,
            snapshot: VisualSeatSnapshot(
              currentPoints: 19,
              pointLimit: 21,
              extraPoints: 4,
              busted: false,
            ),
          ),
        ],
      );
      final oppHuanXueEvent = TriggerEvent(
        id: 'ev_opp_hx',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手乙',
        timing: TriggerTiming.drawEffect,
        sourceName: '换血',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.huanXue,
        cardMutations: const [
          CardMutationRecord(
            before: PlayingCard(
              id: 'opp_h2',
              suit: CardSuit.diamond,
              rank: CardRank.nine,
            ),
            after: PlayingCard(
              id: 'opp_h2',
              suit: CardSuit.diamond,
              rank: CardRank.eight,
            ),
          ),
        ],
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreDown,
            label: '该牌点数 -1（变为 8）',
          ),
        ],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            scoreDelta: -1,
            snapshot: VisualSeatSnapshot(
              currentPoints: 18,
              pointLimit: 21,
              extraPoints: 4,
              busted: false,
            ),
          ),
        ],
      );
      final oppCaiJunEvent = TriggerEvent(
        id: 'ev_opp_cj',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手乙',
        timing: TriggerTiming.drawEffect,
        sourceName: '裁军',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.caiJun,
        discardedCard: oppDiscarded,
        discardedHandIndex: 0,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '丢弃第 1 张手牌 ♣8',
          ),
        ],
      );
      final oppBustEvent = TriggerEvent(
        id: 'ev_opp_bust',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手乙',
        timing: TriggerTiming.bust,
        sourceName: '爆牌',
        sourceSubtitle: '点数超出上限',
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.bust,
            label: '当前点数 24 / 上限 21',
          ),
        ],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            snapshot: VisualSeatSnapshot(
              currentPoints: 24,
              pointLimit: 21,
              extraPoints: 4,
              busted: true,
            ),
          ),
        ],
      );
      final selfJiDanEvent = TriggerEvent(
        id: 'ev_self_jidan',
        seatIndex: 0,
        playerId: 'p0',
        playerName: '视角甲',
        timing: TriggerTiming.drawEffect,
        sourceName: '忌惮',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.jiDan,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '所有玩家本轮点数上限 +2',
          ),
        ],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'p0',
            limitDelta: 2,
            snapshot: VisualSeatSnapshot(
              currentPoints: 10,
              pointLimit: 23,
              extraPoints: 0,
              busted: false,
            ),
          ),
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            limitDelta: 2,
            snapshot: VisualSeatSnapshot(
              currentPoints: 19,
              pointLimit: 23,
              extraPoints: 4,
              busted: false,
            ),
          ),
        ],
      );

      final raw = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        activeRoundModifier: RoundModifierId.blindBoxTable,
        players: [
          const PlayerState(
            id: 'p0',
            name: '视角甲',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 3,
            permanentDeck: [selfHand],
            hand: [selfHand],
            roundStartEmberIds: ['em_self_blind'],
            guiYiUsedThisRound: true,
            ceFengUsedThisRound: true,
            faceCardsDrawnThisRound: 2,
            xieTongTriggersThisRound: 1,
            blessings: [],
            pendingInteractions: [
              PendingInteraction(
                id: 'i_retro',
                kind: PendingInteractionKind.retrospectDiscard,
                title: '回溯',
                subtitle: '',
                cardCandidates: [selfHand],
              ),
            ],
          ),
          const PlayerState(
            id: 'p1',
            name: '对手乙',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [
              oppGoldHand,
              oppEmberHand,
              oppDiscarded,
              oppDraw1,
              oppDraw2,
            ],
            hand: [oppGoldHand, oppEmberHand],
            discardedThisRound: [oppDiscarded],
            drawPile: [oppDraw1, oppDraw2],
            roundPointAdjustment: 10,
            sevenTransgressionCount: 1,
            roundStartEmberIds: ['em_opp_blind'],
            guiYiUsedThisRound: true,
            ceFengUsedThisRound: true,
            faceCardsDrawnThisRound: 4,
            xieTongTriggersThisRound: 3,
            busted: true,
            blessings: [],
            roundLogs: ['抽到了 ♥K'],
          ),
        ],
        lastDispatchEvents: [
          oppDrawEvent,
          oppHuanXueEvent,
          oppCaiJunEvent,
          oppBustEvent,
          selfJiDanEvent,
        ],
        battleLog: const [
          '[R1·S2] 对手乙 抽牌 ♥10 → 10/21｜手牌[♥10]',
          '=== 第 2 轮开始（起始标识：视角甲｜异变：盲盒牌桌），自动进入首轮发牌 ===',
          '[R2·S1] 视角甲 抽牌 ♥10 → 10/21｜手牌[♥10]',
          '[R2·S2] 对手乙 抽牌 ♥K → 19/21 [爆牌]｜手牌[♥K ♦9]',
          '  ↳ 对手乙：换血：牌面点数 -1（变为 8）',
          '  ↳ 对手乙：爆牌！（24 / 21）',
          '  ↳ 对手乙：忌惮：全体本轮上限 +2',
          '[R2·S2] 对手乙 选择停牌（19/21｜手牌[♥K ♦9]）',
        ],
      );

      // 1. Mid-round resolvingStep (with active PendingInteraction!) and stepDecision keep isBlindBoxActive == true
      expect(raw.isBlindBoxActive, isTrue);
      expect(
        raw.copyWith(phase: GamePhase.stepDecision).isBlindBoxActive,
        isTrue,
      );

      final view = StateProjector.projectForViewer(raw, 'p0');
      final self = view.playerById('p0');
      final opp = view.playerById('p1');

      // Self remains completely visible (except internal roundStartEmberIds)
      expect(self.hand.single.rank, CardRank.ten);
      expect(self.hand.single.isBlindHidden, isFalse);
      expect(self.roundStartEmberIds, isEmpty);
      expect(self.guiYiUsedThisRound, isTrue);
      expect(self.ceFengUsedThisRound, isTrue);
      expect(self.faceCardsDrawnThisRound, 2);
      expect(self.xieTongTriggersThisRound, 1);

      // Opponent hand & discards masked: id kept, suit/rank masked to spade two, ember stripped, gold/retrospect back preserved
      expect(opp.hand.length, 2);
      expect(opp.hand[0].id, 'opp_h1');
      expect(opp.hand[0].isBlindHidden, isTrue);
      expect(opp.hand[0].suit, CardSuit.spade);
      expect(opp.hand[0].rank, CardRank.two);
      expect(opp.hand[0].enchantment, CardEnchantment.gold);
      expect(opp.hand[1].id, 'opp_h2');
      expect(opp.hand[1].isBlindHidden, isTrue);
      expect(
        opp.hand[1].enchantment,
        isNull,
      ); // ember disguised as normal back!
      expect(opp.discardedThisRound.single.id, 'opp_disc');
      expect(opp.discardedThisRound.single.isBlindHidden, isTrue);
      expect(opp.discardedThisRound.single.rank, CardRank.two);
      expect(
        opp.discardedThisRound.single.enchantment,
        CardEnchantment.retrospect,
      );

      // Opponent drawPile preserves exact length & top back cue, but synthetic IDs prevent diffing against permanentDeck
      expect(opp.permanentDeck.length, 5);
      expect(opp.drawPile.length, 2);
      expect(opp.drawPile.every((c) => c.isBlindHidden), isTrue);
      final permIds = opp.permanentDeck.map((c) => c.id).toSet();
      expect(opp.drawPile.any((c) => permIds.contains(c.id)), isFalse);
      expect(opp.visibleTopDrawEnchantment, CardEnchantment.kingdom);
      expect(opp.roundPointAdjustment, 0);
      expect(opp.sevenTransgressionCount, 0);
      expect(opp.roundStartEmberIds, isEmpty);
      expect(opp.guiYiUsedThisRound, isFalse);
      expect(opp.ceFengUsedThisRound, isFalse);
      expect(opp.faceCardsDrawnThisRound, 0);
      expect(opp.xieTongTriggersThisRound, 0);
      expect(opp.roundLogs, isEmpty);
      expect(opp.busted, isTrue);

      // Projected events redact opponent card faces & points while keeping public clues
      final evs = view.lastDispatchEvents;
      expect(evs[0].sourceName, '抽牌（暗牌）');
      expect(evs[0].isBlindCardReveal, isTrue);
      expect(evs[0].seatDeltas.single.scoreDelta, isNull);
      expect(evs[0].seatDeltas.single.snapshot?.currentPoints, 0);
      expect(evs[0].seatDeltas.single.snapshot?.extraPoints, 0);

      expect(evs[1].cardMutations, isEmpty);
      expect(evs[1].effects.single.label, '牌面点数 -1');
      expect(evs[1].seatDeltas.single.scoreDelta, isNull);

      expect(evs[2].discardedCard?.isBlindHidden, isTrue);
      expect(evs[2].discardedCard?.rank, CardRank.two);
      expect(evs[2].effects.single.label, '丢弃第 1 张手牌（暗牌）');

      expect(evs[3].effects.single.label, '点数超出上限');
      expect(evs[3].seatDeltas.single.snapshot?.busted, isTrue);
      expect(evs[3].seatDeltas.single.snapshot?.currentPoints, 0);

      // Viewer's own 忌惮 keeps viewer delta intact but sanitizes opponent snapshot
      expect(evs[4].seatDeltas[0].snapshot?.currentPoints, 10);
      expect(evs[4].seatDeltas[1].limitDelta, 2);
      expect(evs[4].seatDeltas[1].snapshot?.currentPoints, 0);
      expect(evs[4].seatDeltas[1].snapshot?.pointLimit, 23);

      // BattleLog keeps R1 and self R2 lines verbatim, redacts R2 opponent lines, keeps 忌惮 clue
      expect(view.battleLog[0], contains('♥10'));
      expect(view.battleLog[2], contains('视角甲 抽牌 ♥10'));
      expect(view.battleLog[3], '[R2·S2] 对手乙 暗置入手 1 张牌 [爆牌]');
      expect(view.battleLog[4], '  ↳ 对手乙：换血触发');
      expect(view.battleLog[5], '  ↳ 对手乙：爆牌！');
      expect(view.battleLog[6], '  ↳ 对手乙：忌惮：全体本轮上限 +2');
      expect(view.battleLog[7], '[R2·S2] 对手乙 选择停牌（盲盒隐藏）');

      // 2. Entering settlingEffects keeps unrevealed seats redacted until their ID enters blindRevealedPlayerIds
      final settlingUnrevealed = raw.copyWith(phase: GamePhase.settlingEffects);
      expect(settlingUnrevealed.isBlindBoxActive, isFalse);
      expect(settlingUnrevealed.isPlayerBlindHiddenFor('p1', 'p0'), isTrue);
      final unrevealedView = StateProjector.projectForViewer(
        settlingUnrevealed,
        'p0',
      );
      expect(unrevealedView.playerById('p1').hand[0].isBlindHidden, isTrue);
      expect(unrevealedView.playerById('p1').roundPointAdjustment, 0);

      // Once p1 is revealed during settlingEffects, p1's real hand & points lift redaction
      final settlingRevealed = settlingUnrevealed.copyWith(
        blindRevealedPlayerIds: const ['p1'],
      );
      expect(settlingRevealed.isPlayerBlindHiddenFor('p1', 'p0'), isFalse);
      final settlingView = StateProjector.projectForViewer(
        settlingRevealed,
        'p0',
      );
      expect(settlingView.playerById('p1').hand[0].rank, CardRank.king);
      expect(settlingView.playerById('p1').hand[0].isBlindHidden, isFalse);
      expect(settlingView.playerById('p1').roundPointAdjustment, 10);
      expect(settlingView.playerById('p1').roundStartEmberIds, isEmpty);
      expect(settlingView.playerById('p1').guiYiUsedThisRound, isTrue);
      expect(settlingView.playerById('p1').ceFengUsedThisRound, isTrue);
      expect(settlingView.playerById('p1').faceCardsDrawnThisRound, 4);
      expect(settlingView.playerById('p1').xieTongTriggersThisRound, 3);
    });

    test('《盲盒牌桌》 redacts opponent “归一” / 册封 mutation events & “归一”/册封/协同作战/聚沙成塔 battleLog lines', () {
      final oppGuiYiEvent = TriggerEvent(
        id: 'ev_opp_guiyi',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手乙',
        timing: TriggerTiming.drawEffect,
        sourceName: '“归一”',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.guiYi,
        cardMutations: const [
          CardMutationRecord(
            before: PlayingCard(
              id: 'opp_c1',
              suit: CardSuit.heart,
              rank: CardRank.six,
            ),
            after: PlayingCard(
              id: 'opp_c1',
              suit: CardSuit.spade,
              rank: CardRank.six,
            ),
          ),
        ],
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.card, label: '♥6 变为 ♠6'),
          TriggerEffectItem(icon: TriggerEffectIcon.scoreUp, label: '当前点数 +2'),
        ],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            scoreDelta: 2,
            snapshot: VisualSeatSnapshot(
              currentPoints: 18,
              pointLimit: 21,
              extraPoints: 6,
              busted: false,
            ),
          ),
        ],
      );
      final oppCeFengEvent = TriggerEvent(
        id: 'ev_opp_cefeng',
        seatIndex: 1,
        playerId: 'p1',
        playerName: '对手乙',
        timing: TriggerTiming.drawEffect,
        sourceName: '册封',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.ceFeng,
        cardMutations: const [
          CardMutationRecord(
            before: PlayingCard(
              id: 'opp_c1',
              suit: CardSuit.spade,
              rank: CardRank.six,
            ),
            after: PlayingCard(
              id: 'opp_c1',
              suit: CardSuit.spade,
              rank: CardRank.queen,
            ),
          ),
        ],
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.card, label: '♠6 转化为 ♠Q'),
          TriggerEffectItem(icon: TriggerEffectIcon.scoreUp, label: '当前点数 +4'),
        ],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'p1',
            scoreDelta: 4,
            snapshot: VisualSeatSnapshot(
              currentPoints: 22,
              pointLimit: 25,
              extraPoints: 6,
              busted: false,
            ),
          ),
        ],
      );

      final raw = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 3,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 1,
        phase: GamePhase.resolvingStep,
        activeRoundModifier: RoundModifierId.blindBoxTable,
        players: const [
          PlayerState(
            id: 'p0',
            name: '视角甲',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 5,
            permanentDeck: [],
            blessings: [],
          ),
          PlayerState(
            id: 'p1',
            name: '对手乙',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [],
            blessings: [],
          ),
        ],
        lastDispatchEvents: [oppGuiYiEvent, oppCeFengEvent],
        battleLog: const [
          '=== 第 3 轮开始（起始标识：视角甲｜异变：盲盒牌桌），自动进入首轮发牌 ===',
          '  ↳ 对手乙：“归一”：♥6 变为 ♠6',
          '  ↳ 对手乙：归一：♦4 变为 ♠4',
          '  ↳ 对手乙：册封：♠6 转化为 ♠Q',
          '  ↳ 对手乙：协同作战：♠Q 与手牌同点同色，本轮上限 +4、额外点数 +6（1/4）',
          '  ↳ 对手乙：聚沙成塔：小牌/A 入牌，本轮上限 +1',
        ],
      );

      final view = StateProjector.projectForViewer(raw, 'p0');
      final evs = view.lastDispatchEvents;

      // “归一” event redacted: no cardMutations, generic label, no scoreDelta/points leak
      expect(evs[0].blessingId, BlessingId.guiYi);
      expect(evs[0].isBlindCardReveal, isTrue);
      expect(evs[0].cardMutations, isEmpty);
      expect(evs[0].effects.single.label, '将抽到的暗牌变为选定花色');
      expect(evs[0].seatDeltas.single.scoreDelta, isNull);
      expect(evs[0].seatDeltas.single.snapshot?.currentPoints, 0);
      expect(evs[0].seatDeltas.single.snapshot?.extraPoints, 0);

      // 册封 event redacted: no cardMutations, generic label, no scoreDelta/points leak
      expect(evs[1].blessingId, BlessingId.ceFeng);
      expect(evs[1].isBlindCardReveal, isTrue);
      expect(evs[1].cardMutations, isEmpty);
      expect(evs[1].effects.single.label, '将抽到的暗牌转化为随机肖像牌');
      expect(evs[1].seatDeltas.single.scoreDelta, isNull);
      expect(evs[1].seatDeltas.single.snapshot?.currentPoints, 0);
      expect(evs[1].seatDeltas.single.snapshot?.extraPoints, 0);

      // BattleLog lines redact all card faces, suits, and secret counters
      expect(view.battleLog[1], '  ↳ 对手乙：“归一”触发（暗牌改色）');
      expect(view.battleLog[2], '  ↳ 对手乙：“归一”触发（暗牌改色）');
      expect(view.battleLog[3], '  ↳ 对手乙：册封触发（暗牌转为肖像）');
      expect(view.battleLog[4], '  ↳ 对手乙：协同作战触发（本轮上限 +4）');
      expect(view.battleLog[5], '  ↳ 对手乙：聚沙成塔触发（本轮上限 +1）');
      for (final line in view.battleLog.skip(1)) {
        expect(line, isNot(contains('♥')));
        expect(line, isNot(contains('♠')));
        expect(line, isNot(contains('♦')));
        expect(line, isNot(contains('Q')));
        expect(line, isNot(contains('小牌/A')));
      }
    });
  });
}
