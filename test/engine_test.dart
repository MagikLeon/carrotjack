import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:carrotjack/engine/ai/ai_strategy.dart';
import 'package:carrotjack/engine/catalog/blessing_catalog.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/game_engine.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/engine/rules/blessing_effects.dart';
import 'package:carrotjack/engine/rules/match_log_exporter.dart';
import 'package:carrotjack/engine/rules/score_calculator.dart';
import 'package:carrotjack/engine/rules/shop_generator.dart';
import 'package:carrotjack/engine/serialization/engine_json.dart';

void main() {
  group('Catalog & ScoreCalculator', () {
    test('Catalog contains all 55 official blessings (51 normal + 4 extra)', () {
      expect(BlessingCatalog.all.length, 55);
      expect(BlessingCatalog.normalBlessings.length, 51);
      expect(BlessingCatalog.extraBlessings.length, 4);
      expect(
        BlessingCatalog.extraBlessings.map((b) => b.id).toSet(),
        {
          BlessingId.caiJun,
          BlessingId.mingJie,
          BlessingId.guZhuYiZhi,
          BlessingId.xiaoFeiZhuYi,
        },
      );

      // Suit (同花) & Chromatic (彩花) are cleanly split into 7 + 7 blessings
      final suitIds = BlessingCatalog.all
          .where((b) => b.archetype == BlessingArchetype.suit)
          .map((b) => b.id)
          .toSet();
      final chromaticIds = BlessingCatalog.all
          .where((b) => b.archetype == BlessingArchetype.chromatic)
          .map((b) => b.id)
          .toSet();
      expect(suitIds, {
        BlessingId.bianXing,
        BlessingId.huiJu,
        BlessingId.jiQun,
        BlessingId.zhuangDa,
        BlessingId.tongHua,
        BlessingId.fenZhi,
        BlessingId.jiLei,
      });
      expect(chromaticIds, {
        BlessingId.huaCheYouXing,
        BlessingId.feiSeZhiXing,
        BlessingId.heiSeYouMo,
        BlessingId.zhaoShiChiCheng,
        BlessingId.zhaoShiAiDao,
        BlessingId.zhaoShiGuiZe,
        BlessingId.zhaoShiBenFang,
      });
    });

    test('Ace dynamically switches between 11 and 1 to avoid bust', () {
      final cards = [
        const PlayingCard(id: '1', suit: CardSuit.heart, rank: CardRank.ace),
        const PlayingCard(id: '2', suit: CardSuit.spade, rank: CardRank.seven),
      ];
      final res1 = ScoreCalculator.evaluate(hand: cards, pointLimit: 21);
      expect(res1.currentPoints, 18);
      expect(res1.isBusted, isFalse);

      final res2 = ScoreCalculator.evaluate(
        hand: [
          ...cards,
          const PlayingCard(id: '3', suit: CardSuit.club, rank: CardRank.nine),
        ],
        pointLimit: 21,
      );
      expect(res2.currentPoints, 17);
      expect(res2.isBusted, isFalse);
    });

    test('Multicolor enchantment satisfies same-suit checks', () {
      final hand = [
        const PlayingCard(id: '1', suit: CardSuit.heart, rank: CardRank.five),
        const PlayingCard(
          id: '2',
          suit: CardSuit.spade,
          rank: CardRank.eight,
          enchantment: CardEnchantment.multicolor,
        ),
      ];
      expect(ScoreCalculator.isAllSameSuit(hand), isTrue);
    });
  });

  group('Core Engine & Rules', () {
    test('Initial deal gives 4 players 10 unique cards each from 52-card deck', () {
      final engine = GameEngine(seed: 42);
      final s = engine.state;
      expect(s.players.length, 4);
      expect(s.roundNumber, 1);

      final allIds = <String>{};
      final allFaces = <String>{};
      for (final p in s.players) {
        expect(p.hp, 10);
        expect(p.gold, 0);
        expect(p.permanentDeck.length, 10);
        for (final c in p.permanentDeck) {
          allIds.add(c.id);
          allFaces.add('${c.suit.name}_${c.rank.name}');
        }
      }
      expect(allIds.length, 40);
      expect(allFaces.length, 40);
    });

    test('Shop discount applies to all blessing slots, reverts after 1 purchase, and refresh escalates 0/1/2/3', () {
      const config = GameBalanceConfig.standard;
      final rng = Random(7);
      const player = PlayerState(
        id: 'human',
        name: 'Test',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 30,
        permanentDeck: [],
        blessings: [],
      );

      final shop = ShopGenerator.generateShop(
        player: player,
        roundNumber: 1,
        config: config,
        rng: rng,
      );
      expect(shop.slots.length, 3);
      expect(shop.blessingDiscountActive, isTrue);
      expect(shop.slots.every((s) => s.kind == ShopItemKind.blessing), isTrue);

      // Round 1 refresh also stays 3 blessing-only slots; Round 2 expands to 5 slots
      final refreshedRound1 = ShopGenerator.generateShop(
        player: player,
        roundNumber: 1,
        config: config,
        rng: rng,
        preserveDiscountActive: shop.blessingDiscountActive,
        refreshesDone: 1,
      );
      expect(refreshedRound1.slots.length, 3);
      expect(
        refreshedRound1.slots.every((s) => s.kind == ShopItemKind.blessing),
        isTrue,
      );
      final round2Shop = ShopGenerator.generateShop(
        player: player,
        roundNumber: 2,
        config: config,
        rng: rng,
      );
      expect(round2Shop.slots.length, 5);

      // Every blessing shows discounted price before first purchase
      for (final slot in shop.slots) {
        final expected = slot.isExtraBlessing ? 6 : 3;
        expect(
          slot.effectivePrice(
            blessingDiscountActive: shop.blessingDiscountActive,
            normalDiscount: config.normalBlessingDiscountPrice,
            extraDiscount: config.extraBlessingDiscountPrice,
          ),
          expected,
        );
      }

      // Refresh cost sequence: 0, 1, 2, 3, 3
      expect(config.refreshCostForCount(0), 0);
      expect(config.refreshCostForCount(1), 1);
      expect(config.refreshCostForCount(2), 2);
      expect(config.refreshCostForCount(3), 3);
      expect(config.refreshCostForCount(4), 3);
    });

    test('Locked shop slots persist across refresh without duplicates or extra-blessing overflow, and clear on purchase', () {
      const config = GameBalanceConfig.standard;
      final rng = Random(42);

      // 1. Locking an extra blessing at 4/4 cap prevents rolling a 2nd extra blessing
      final owned4 = BlessingCatalog.normalBlessings
          .take(4)
          .map((b) => OwnedBlessing(id: b.id))
          .toList();
      final lockedExtra = ShopSlot(
        slotIndex: 2,
        kind: ShopItemKind.blessing,
        basePrice: config.extraBlessingPrice,
        purchased: false,
        locked: true,
        blessingId: BlessingCatalog.extraBlessings.first.id,
        isExtraBlessing: true,
      );
      final lockedPack = ShopSlot(
        slotIndex: 4,
        kind: ShopItemKind.cardPack,
        basePrice: config.cardPackPrice,
        purchased: false,
        locked: true,
        cardPackType: CardPackType.heart,
      );
      final fullPlayer = PlayerState(
        id: 'human',
        name: 'Full',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: const [],
        blessings: owned4,
      );

      for (int trial = 0; trial < 20; trial++) {
        final shop = ShopGenerator.generateShop(
          player: fullPlayer,
          roundNumber: 3,
          config: config,
          rng: rng,
          preserveDiscountActive: true,
          lockedSlots: [lockedExtra, lockedPack],
        );
        expect(shop.blessingDiscountActive, isTrue);
        expect(shop.slots[2].locked, isTrue);
        expect(shop.slots[2].blessingId, lockedExtra.blessingId);
        expect(shop.slots[4].locked, isTrue);
        expect(shop.slots[4].cardPackType, CardPackType.heart);
        final extraSlots = shop.slots
            .where((s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing)
            .toList();
        expect(extraSlots.length, 1);
      }

      // 2. Engine lifecycle: lock in shop -> refresh preserves lock & discount -> next round preserves lock
      final engine = GameEngine(config: config, seed: 123);
      var s = engine.state;
      // Fast-forward round 1 into Witch Shop
      int guard = 0;
      while (s.phase != GamePhase.shop && guard < 120) {
        guard++;
        if (s.phase == GamePhase.resolvingStep) {
          s = engine.dispatch(const AdvanceStepRevealAction());
        } else if (s.phase == GamePhase.stepDecision) {
          for (final p in s.alivePlayers) {
            if (!p.stood && !p.busted && p.stepDecision == StepDecision.none) {
              s = engine.dispatch(StandAction(playerId: p.id));
            }
          }
        } else if (s.phase == GamePhase.settlingEffects) {
          s = engine.dispatch(const AdvanceSettlementStepAction());
        } else if (s.phase == GamePhase.roundSettlement) {
          s = engine.dispatch(const ProceedFromSettlementAction(playerId: 'human'));
        } else {
          break;
        }
      }
      expect(s.phase, GamePhase.shop);
      final humanBefore = s.playerById('human');
      final origSlot1 = humanBefore.shopState!.slots[1];
      final origDiscount = humanBefore.shopState!.blessingDiscountActive;

      // Toggle lock on slot 1
      s = engine.dispatch(const ShopToggleLockAction(playerId: 'human', slotIndex: 1));
      expect(s.playerById('human').shopState!.slots[1].locked, isTrue);
      expect(s.playerById('human').lockedShopSlots.length, 1);

      // Refresh (free 1st refresh) keeps slot 1 locked & keeps same-round discount active
      s = engine.dispatch(const ShopRefreshAction(playerId: 'human'));
      final afterRefresh = s.playerById('human').shopState!;
      expect(afterRefresh.slots.length, 3);
      expect(afterRefresh.blessingDiscountActive, origDiscount);
      expect(afterRefresh.slots[1].locked, isTrue);
      expect(afterRefresh.slots[1].blessingId, origSlot1.blessingId);
      // No duplicate blessings across all 3 Round 1 slots
      final bIds = afterRefresh.slots
          .where((sl) => sl.kind == ShopItemKind.blessing)
          .map((sl) => sl.blessingId!)
          .toList();
      expect(bIds.toSet().length, bIds.length);

      // Proceed to round 2 -> locked slot stays stored during combat
      s = engine.dispatch(const ShopReadyAction(playerId: 'human'));
      for (final p in s.alivePlayers.where((pl) => pl.id != 'human')) {
        s = engine.dispatch(ShopReadyAction(playerId: p.id));
      }
      expect(s.roundNumber, 2);
      expect(s.playerById('human').lockedShopSlots.length, 1);
      expect(s.playerById('human').lockedShopSlots.first.blessingId, origSlot1.blessingId);

      // Fast-forward round 2 into Witch Shop -> locked slot reappears at index 1!
      guard = 0;
      while (s.phase != GamePhase.shop && guard < 120) {
        guard++;
        if (s.phase == GamePhase.resolvingStep) {
          s = engine.dispatch(const AdvanceStepRevealAction());
        } else if (s.phase == GamePhase.stepDecision) {
          for (final p in s.alivePlayers) {
            if (!p.stood && !p.busted && p.stepDecision == StepDecision.none) {
              s = engine.dispatch(StandAction(playerId: p.id));
            }
          }
        } else if (s.phase == GamePhase.settlingEffects) {
          s = engine.dispatch(const AdvanceSettlementStepAction());
        } else if (s.phase == GamePhase.roundSettlement) {
          s = engine.dispatch(const ProceedFromSettlementAction(playerId: 'human'));
        } else {
          break;
        }
      }
      if (s.phase == GamePhase.shop && s.playerById('human').isAlive) {
        final round2Slot1 = s.playerById('human').shopState!.slots[1];
        expect(round2Slot1.locked, isTrue);
        expect(round2Slot1.blessingId, origSlot1.blessingId);

        // Buying the locked slot clears its lock automatically
        final price = round2Slot1.effectivePrice(
          blessingDiscountActive: s.playerById('human').shopState!.blessingDiscountActive,
          normalDiscount: config.normalBlessingDiscountPrice,
          extraDiscount: config.extraBlessingDiscountPrice,
        );
        if (s.playerById('human').gold >= price) {
          s = engine.dispatch(const ShopBuySlotAction(playerId: 'human', slotIndex: 1));
          expect(s.playerById('human').shopState!.slots[1].purchased, isTrue);
          expect(s.playerById('human').shopState!.slots[1].locked, isFalse);
          expect(s.playerById('human').lockedShopSlots, isEmpty);
        } else {
          // Toggle unlock clears lockedShopSlots
          s = engine.dispatch(const ShopToggleLockAction(playerId: 'human', slotIndex: 1));
          expect(s.playerById('human').shopState!.slots[1].locked, isFalse);
          expect(s.playerById('human').lockedShopSlots, isEmpty);
        }
      }
    });

    test('Extra blessings NEVER spawn before 4 normal blessings, and spawn at most 1 when at 4/4 cap', () {
      const config = GameBalanceConfig.standard;
      final rng = Random(99);

      // 0..3 normal blessings -> zero extra blessings across 40 rolls
      for (int count = 0; count < 4; count++) {
        final owned = BlessingCatalog.normalBlessings
            .take(count)
            .map((b) => OwnedBlessing(id: b.id))
            .toList();
        final p = PlayerState(
          id: 'human',
          name: 'Test',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 50,
          permanentDeck: const [],
          blessings: owned,
        );
        for (int trial = 0; trial < 15; trial++) {
          final shop = ShopGenerator.generateShop(
            player: p,
            roundNumber: trial == 0 ? 1 : 2 + trial,
            config: config,
            rng: rng,
          );
          final extraCount = shop.slots
              .where((s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing)
              .length;
          expect(extraCount, 0);
        }
      }

      // 4/4 normal blessings -> zero normal blessings, and AT MOST 1 extra blessing per shop
      final fullNormalPlayer = PlayerState(
        id: 'human',
        name: 'Full',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: const [],
        blessings: BlessingCatalog.normalBlessings
            .take(4)
            .map((b) => OwnedBlessing(id: b.id))
            .toList(),
      );
      for (int trial = 0; trial < 20; trial++) {
        final shop = ShopGenerator.generateShop(
          player: fullNormalPlayer,
          roundNumber: 4 + trial,
          config: config,
          rng: rng,
        );
        final normalCount = shop.slots
            .where((s) => s.kind == ShopItemKind.blessing && !s.isExtraBlessing)
            .length;
        final extraCount = shop.slots
            .where((s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing)
            .length;
        expect(normalCount, 0);
        expect(extraCount, lessThanOrEqualTo(1));
        expect(extraCount, 1); // since 4 unowned extras exist
      }
    });

    test('Owned archetype weight multiplier boosts matching normal blessings, respects exclusions, ignores locks, and round-trips JSON', () {
      double sampleHitRate({
        required PlayerState player,
        required BlessingArchetype targetArchetype,
        required GameBalanceConfig config,
        List<ShopSlot> lockedSlots = const [],
        int trials = 2500,
      }) {
        final rng = Random(2026);
        int hits = 0;
        int totalNormalRolls = 0;
        for (int i = 0; i < trials; i++) {
          final shop = ShopGenerator.generateShop(
            player: player,
            roundNumber: 2,
            config: config,
            rng: rng,
            lockedSlots: lockedSlots,
          );
          for (final slot in shop.slots) {
            if (slot.kind == ShopItemKind.blessing &&
                !slot.isExtraBlessing &&
                !slot.locked) {
              totalNormalRolls++;
              if (BlessingCatalog.byId(slot.blessingId!).archetype ==
                  targetArchetype) {
                hits++;
              }
            }
          }
        }
        return hits / totalNormalRolls;
      }

      final suitOwner = PlayerState(
        id: 'human',
        name: 'Suit',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 30,
        permanentDeck: const [],
        blessings: const [
          OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.heart),
        ],
      );

      // 1. Default 2.5x boosts owned suit archetype clearly above uniform 1.0x
      // Theoretical slot-1 rate: 6/50 = 12.0% (1.0x) vs 15/59 = 25.4% (2.5x)
      final uniformRate = sampleHitRate(
        player: suitOwner,
        targetArchetype: BlessingArchetype.suit,
        config: const GameBalanceConfig(
          ownedArchetypeWeightMultiplier: 1.0,
          ownedArchetypeStackBonus: 0.0,
        ),
      );
      final boostedRate = sampleHitRate(
        player: suitOwner,
        targetArchetype: BlessingArchetype.suit,
        config: GameBalanceConfig.standard,
      );
      expect(uniformRate, closeTo(0.12, 0.02));
      expect(boostedRate, closeTo(0.25, 0.025));
      expect(boostedRate, greaterThan(uniformRate + 0.09));

      // 2. Owning a suit blessing does NOT boost chromatic blessings
      final chromaticRateForSuitOwner = sampleHitRate(
        player: suitOwner,
        targetArchetype: BlessingArchetype.chromatic,
        config: GameBalanceConfig.standard,
      );
      // Theoretical slot-1: 7 / (6*2.5 + 44) = 7/59 = 11.9%
      expect(chromaticRateForSuitOwner, closeTo(0.12, 0.02));

      // 3. Default stack bonus (+0.5) raises 2-owned weight to 3.0x, offsetting pool depletion
      final doubleChromaticOwner = suitOwner.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.huaCheYouXing),
          OwnedBlessing(id: BlessingId.feiSeZhiXing),
        ],
      );
      final stackedRate = sampleHitRate(
        player: doubleChromaticOwner,
        targetArchetype: BlessingArchetype.chromatic,
        config: GameBalanceConfig.standard,
      );
      // Theoretical slot-1: (5 * 3.0) / (5 * 3.0 + 44) = 15 / 59 = 25.4%
      expect(stackedRate, closeTo(0.25, 0.025));

      // 4. Utility archetype is excluded by default
      final utilityOwner = suitOwner.copyWith(
        blessings: const [OwnedBlessing(id: BlessingId.jinKuaiZengZhi)],
      );
      final utilityRate = sampleHitRate(
        player: utilityOwner,
        targetArchetype: BlessingArchetype.utility,
        config: const GameBalanceConfig(ownedArchetypeWeightMultiplier: 3.0),
      );
      // Theoretical: 3/50 = 6.0% (no boost despite 3.0x multiplier)
      expect(utilityRate, closeTo(0.06, 0.015));

      // 5. Locked-but-unowned slot does NOT count as owned archetype
      final noBlessingsPlayer = suitOwner.copyWith(blessings: const []);
      const lockedSevenSlot = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.blessing,
        basePrice: 6,
        purchased: false,
        locked: true,
        blessingId: BlessingId.qiDeJieFang,
      );
      final lockedOnlyRate = sampleHitRate(
        player: noBlessingsPlayer,
        targetArchetype: BlessingArchetype.seven,
        config: const GameBalanceConfig(ownedArchetypeWeightMultiplier: 3.0),
        lockedSlots: const [lockedSevenSlot],
      );
      // Theoretical: 5/50 = 10.0% (no boost from lock alone)
      expect(lockedOnlyRate, closeTo(0.10, 0.02));

      // 6. EngineJson config round-trip & backwards-compatible defaults
      const customConfig = GameBalanceConfig(
        ownedArchetypeWeightMultiplier: 1.75,
        ownedArchetypeStackBonus: 0.25,
        archetypeBoostExclusions: {
          BlessingArchetype.utility,
          BlessingArchetype.general,
        },
      );
      final encoded = EngineJson.configToJson(customConfig);
      final decoded = EngineJson.configFromJson(encoded);
      expect(decoded.ownedArchetypeWeightMultiplier, 1.75);
      expect(decoded.ownedArchetypeStackBonus, 0.25);
      expect(decoded.archetypeBoostExclusions, {
        BlessingArchetype.utility,
        BlessingArchetype.general,
      });

      final fallback = EngineJson.configFromJson(const {});
      expect(fallback.ownedArchetypeWeightMultiplier, 2.5);
      expect(fallback.ownedArchetypeStackBonus, 0.5);
      expect(fallback.archetypeBoostExclusions, {BlessingArchetype.utility});

      // 7. MatchRulesConfig round-trip, defaults, and toGameBalanceConfig()
      const customRules = MatchRulesConfig(
        aiDifficulty: AiDifficulty.hard,
        timerPreset: TurnTimerPreset.relaxed,
        animationSpeed: AnimationSpeed.fast,
        archetypeBoostPreset: ArchetypeBoostPreset.strong,
      );
      final decodedRules = MatchRulesConfig.fromJson(customRules.toJson());
      expect(decodedRules.aiDifficulty, AiDifficulty.hard);
      expect(decodedRules.timerPreset, TurnTimerPreset.relaxed);
      expect(decodedRules.animationSpeed, AnimationSpeed.fast);
      expect(decodedRules.archetypeBoostPreset, ArchetypeBoostPreset.strong);
      final strongBalance = decodedRules.toGameBalanceConfig();
      expect(strongBalance.timerPreset, TurnTimerPreset.relaxed);
      expect(strongBalance.ownedArchetypeWeightMultiplier, 4.0);
      expect(strongBalance.ownedArchetypeStackBonus, 1.0);

      final offBalance = const MatchRulesConfig(
        archetypeBoostPreset: ArchetypeBoostPreset.off,
      ).toGameBalanceConfig();
      expect(offBalance.ownedArchetypeWeightMultiplier, 1.0);
      expect(offBalance.ownedArchetypeStackBonus, 0.0);

      final spBalance = MatchRulesConfig.singlePlayerDefault.toGameBalanceConfig();
      expect(spBalance.timerPreset, TurnTimerPreset.unlimited);
      expect(spBalance.ownedArchetypeWeightMultiplier, 2.5);
      expect(spBalance.ownedArchetypeStackBonus, 0.5);

      final defaultRules = MatchRulesConfig.fromJson(const {});
      expect(defaultRules.aiDifficulty, AiDifficulty.normal);
      expect(defaultRules.timerPreset, TurnTimerPreset.standard);
      expect(defaultRules.animationSpeed, AnimationSpeed.normal);
      expect(defaultRules.archetypeBoostPreset, ArchetypeBoostPreset.standard);
    });

    test('Raw bust probability calculates exact percentage from drawPile without blessings', () {
      const hand = [
        PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.three),
        PlayingCard(id: 'h2', suit: CardSuit.spade, rank: CardRank.four),
        PlayingCard(id: 'h3', suit: CardSuit.diamond, rank: CardRank.king),
      ]; // 17 points
      const drawPile = [
        PlayingCard(id: 'd1', suit: CardSuit.heart, rank: CardRank.ace), // 18 safe
        PlayingCard(id: 'd2', suit: CardSuit.heart, rank: CardRank.four), // 21 safe
        PlayingCard(id: 'd3', suit: CardSuit.heart, rank: CardRank.five), // 22 bust
        PlayingCard(id: 'd4', suit: CardSuit.heart, rank: CardRank.six), // 23 bust
        PlayingCard(id: 'd5', suit: CardSuit.heart, rank: CardRank.seven), // 24 bust
        PlayingCard(id: 'd6', suit: CardSuit.heart, rank: CardRank.eight), // 25 bust
        PlayingCard(id: 'd7', suit: CardSuit.heart, rank: CardRank.ten), // 27 bust
      ]; // 5/7 = 71.4% -> 71%

      final res = ScoreCalculator.calculateRawBustProbability(
        hand: hand,
        drawPile: drawPile,
        pointLimit: 21,
      );
      expect(res.bustCount, 5);
      expect(res.totalCount, 7);
      expect(res.percent, 71);

      // Empty drawPile returns 0% bust probability (will auto-stand, no temp cards)
      final emptyRes = ScoreCalculator.calculateRawBustProbability(
        hand: hand,
        drawPile: const [],
        pointLimit: 21,
      );
      expect(emptyRes.bustCount, 0);
      expect(emptyRes.totalCount, 0);
      expect(emptyRes.percent, 0);
    });

    test('Empty personal drawPile auto-stands immediately without adding temporary cards', () {
      const cardA = PlayingCard(id: 'c1', suit: CardSuit.heart, rank: CardRank.six);
      const cardB = PlayingCard(id: 'c2', suit: CardSuit.spade, rank: CardRank.seven);
      final customState = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0, 1],
        players: const [
          PlayerState(
            id: 'human',
            name: 'EmptyDeck',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
            drawPile: [],
            hand: [cardA],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'HasOneCard',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [cardB],
            blessings: [],
            drawPile: [cardB],
            hand: [],
          ),
          PlayerState(
            id: 'ai_2',
            name: 'StoodA',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
            drawPile: [],
            stood: true,
          ),
          PlayerState(
            id: 'ai_3',
            name: 'StoodB',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
            drawPile: [],
            stood: true,
          ),
        ],
      );

      final engine = GameEngine.fromState(customState, seed: 5);
      // Seat 0 tries to draw with empty drawPile -> auto-stands, NO temp card added!
      engine.dispatch(const AdvanceStepRevealAction());
      expect(engine.state.players[0].stood, isTrue);
      expect(engine.state.players[0].hand.length, 1);

      // Seat 1 draws its last card (drawPile becomes empty) -> post-step transition auto-stands Seat 1 too!
      engine.dispatch(const AdvanceStepRevealAction());
      expect(engine.state.players[1].hand.length, 1);
      expect(engine.state.players[1].drawPile, isEmpty);
      expect(engine.state.players[1].stood, isTrue);
      // Since all alive players are now stood, round immediately enters settlingEffects!
      expect(engine.state.phase, GamePhase.settlingEffects);
    });

    test('Simultaneous 1-step Change Pack applies effect or skips cleanly', () {
      const c1 = PlayingCard(id: 'c1', suit: CardSuit.club, rank: CardRank.three);
      const c2 = PlayingCard(id: 'c2', suit: CardSuit.diamond, rank: CardRank.eight);
      const changeInteraction = PendingInteraction(
        id: 'chg_1',
        kind: PendingInteractionKind.chooseChangeCardAndEffect,
        title: '卡牌变化（4选1）',
        subtitle: '选择1项变化效果与1张卡牌，或放弃变化',
        cardCandidates: [c1, c2],
        changeOptions: [
          ChangeOption(
            id: 'opt_seven',
            label: '变为 7',
            kind: ChangeEffectKind.toSeven,
          ),
          ChangeOption(
            id: 'opt_del',
            label: '删除',
            kind: ChangeEffectKind.deleteCard,
          ),
        ],
      );

      final baseState = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: [
          const PlayerState(
            id: 'human',
            name: 'Admin',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 10,
            permanentDeck: [c1, c2],
            blessings: [],
            pendingInteractions: [changeInteraction],
          ),
        ],
      );

      // Case A: apply toSeven on c1 in one action
      final engApply = GameEngine.fromState(baseState, seed: 1);
      engApply.dispatch(
        const ResolveChangeAction(
          playerId: 'human',
          targetCardId: 'c1',
          optionId: 'opt_seven',
        ),
      );
      expect(engApply.state.players[0].hasPendingInteraction, isFalse);
      expect(engApply.state.players[0].permanentDeck.first.rank, CardRank.seven);
      expect(engApply.state.players[0].permanentDeck.length, 2);

      // Case B: skip leaves deck untouched
      final engSkip = GameEngine.fromState(baseState, seed: 1);
      engSkip.dispatch(
        const ResolveChangeAction(playerId: 'human', skip: true),
      );
      expect(engSkip.state.players[0].hasPendingInteraction, isFalse);
      expect(engSkip.state.players[0].permanentDeck.first.rank, CardRank.three);
    });

    test('Round settlement plays clockwise seat-by-seat in settlingEffects before opening roundSettlement', () {
      final royalHand = const [
        PlayingCard(id: 'j', suit: CardSuit.spade, rank: CardRank.jack),
        PlayingCard(id: 'q', suit: CardSuit.heart, rank: CardRank.queen),
        PlayingCard(id: 'k', suit: CardSuit.diamond, rank: CardRank.king),
      ];
      final simpleHand = const [
        PlayingCard(id: 's1', suit: CardSuit.club, rank: CardRank.ten),
        PlayingCard(id: 's2', suit: CardSuit.spade, rank: CardRank.eight),
      ];
      final state = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 3,
        startingPlayerIndex: 1,
        activePointerSeatIndex: 1,
        phase: GamePhase.settlingEffects,
        settleQueue: const [1, 2, 3, 0],
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 8,
            gold: 0,
            permanentDeck: royalHand,
            hand: royalHand,
            roundLimitBonus: 9,
            stood: true,
            blessings: const [
              OwnedBlessing(id: BlessingId.sanWeiMoWang),
              OwnedBlessing(id: BlessingId.lianYin),
            ],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: simpleHand,
            blessings: const [],
            hand: simpleHand,
            stood: true,
          ),
          PlayerState(
            id: 'ai_2',
            name: 'AI2',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: simpleHand,
            blessings: const [],
            hand: simpleHand,
            stood: true,
          ),
          PlayerState(
            id: 'ai_3',
            name: 'AI3',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: simpleHand,
            blessings: const [],
            hand: simpleHand,
            stood: true,
          ),
        ],
      );

      final engine = GameEngine.fromState(state, seed: 3);
      // Seats 1, 2, 3 settle in clockwise order
      for (final expectedSeat in [1, 2, 3]) {
        engine.dispatch(const AdvanceSettlementStepAction());
        expect(engine.state.phase, GamePhase.settlingEffects);
        expect(engine.state.activePointerSeatIndex, expectedSeat);
      }

      // Seat 0 (human) triggers 三位魔王 (66) + 联姻 (+3, +2HP)
      engine.dispatch(const AdvanceSettlementStepAction());
      expect(engine.state.phase, GamePhase.settlingEffects);
      expect(engine.state.activePointerSeatIndex, 0);
      expect(engine.state.settledScores['human']?.basePoints, 66);
      expect(engine.state.settledScores['human']?.finalPoints, 69);
      expect(engine.state.activeSettlementBanner, contains('三位魔王'));
      expect(engine.state.settleQueue, isEmpty);

      // Final advance transitions to roundSettlement with human ranked #1!
      engine.dispatch(const AdvanceSettlementStepAction());
      expect(engine.state.phase, GamePhase.roundSettlement);
      expect(engine.state.lastSettlement?.results.first.playerId, 'human');
      expect(engine.state.lastSettlement?.results.first.finalPoints, 69);
    });
    test('Step 1 skips decision and deals clockwise one-by-one; Step 2 only queues Draw players clockwise', () {
      final engine = GameEngine(seed: 12);
      final s0 = engine.state;
      final start = s0.startingPlayerIndex;

      // Round 1 Step 1 starts directly in resolvingStep with all 4 alive players clockwise
      expect(s0.phase, GamePhase.resolvingStep);
      expect(s0.stepNumber, 1);
      expect(
        s0.revealDrawQueue,
        [start, (start + 1) % 4, (start + 2) % 4, (start + 3) % 4],
      );

      // Advance 1 by 1 clockwise and verify pointer follows each dealt seat
      for (int i = 0; i < 4; i++) {
        final expectedSeat = (start + i) % 4;
        engine.dispatch(const AdvanceStepRevealAction());
        expect(engine.state.players[expectedSeat].hand.length, 1);
        if (i < 3) {
          expect(engine.state.activePointerSeatIndex, expectedSeat);
          expect(engine.state.phase, GamePhase.resolvingStep);
        }
      }

      // Now automatically in Step 2 decision phase!
      expect(engine.state.phase, GamePhase.stepDecision);
      expect(engine.state.stepNumber, 2);

      // Seats start and (start+2)%4 choose Draw; (start+1)%4 and (start+3)%4 choose Stand
      final drawSeatA = start;
      final standSeatA = (start + 1) % 4;
      final drawSeatB = (start + 2) % 4;
      final standSeatB = (start + 3) % 4;

      engine.dispatch(DrawCardAction(playerId: engine.state.players[drawSeatA].id));
      engine.dispatch(StandAction(playerId: engine.state.players[standSeatA].id));
      engine.dispatch(DrawCardAction(playerId: engine.state.players[drawSeatB].id));
      engine.dispatch(StandAction(playerId: engine.state.players[standSeatB].id));

      // Stand players locked immediately; reveal queue contains ONLY Draw players in clockwise order
      expect(engine.state.phase, GamePhase.resolvingStep);
      expect(engine.state.players[standSeatA].stood, isTrue);
      expect(engine.state.players[standSeatB].stood, isTrue);
      expect(engine.state.revealDrawQueue, [drawSeatA, drawSeatB]);
      expect(engine.state.activePointerSeatIndex, drawSeatA);

      engine.dispatch(const AdvanceStepRevealAction());
      expect(engine.state.players[drawSeatA].hand.length, 2);
      expect(engine.state.revealDrawQueue, [drawSeatB]);

      engine.dispatch(const AdvanceStepRevealAction());
      expect(engine.state.players[drawSeatB].hand.length, 2);
      expect(engine.state.players[standSeatA].hand.length, 1);
      expect(engine.state.players[standSeatB].hand.length, 1);
    });
  });

  group('Signature Archetype Combos', () {
    BlessingRuntime makeRt([int seed = 1]) {
      int cId = 0;
      int iId = 0;
      return BlessingRuntime(
        config: GameBalanceConfig.standard,
        rng: Random(seed),
        nextCardId: () => 'tc_${++cId}',
        nextInteractionId: () => 'ti_${++iId}',
      );
    }

    test('三位魔王 + 列王 + 联姻: J+Q+K raises limit to 30 and settles at 66 + 3 = 69 & heals 2 HP', () {
      final rt = makeRt();
      var p = const PlayerState(
        id: 'p1',
        name: 'Royal',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 7,
        gold: 0,
        permanentDeck: [],
        blessings: [
          OwnedBlessing(id: BlessingId.sanWeiMoWang),
          OwnedBlessing(id: BlessingId.lieWang),
          OwnedBlessing(id: BlessingId.lianYin),
        ],
      );

      final cards = [
        const PlayingCard(id: 'j', suit: CardSuit.spade, rank: CardRank.jack),
        const PlayingCard(id: 'q', suit: CardSuit.heart, rank: CardRank.queen),
        const PlayingCard(id: 'k', suit: CardSuit.diamond, rank: CardRank.king),
      ];

      var players = [p];
      for (final c in cards) {
        players = BlessingEffects.onCardEnteredHand(
          players: players,
          playerIndex: 0,
          drawnCard: c,
          rt: rt,
        );
      }

      p = players.first;
      expect(p.busted, isFalse);
      expect(p.pointLimit(21), 30);
      expect(p.gold, 3); // 列王 +1 x 3

      final settled = BlessingEffects.onSettlePlayer(p, rt);
      expect(settled.basePoints, 66);
      expect(settled.extraPoints, 3); // 联姻 +3
      expect(settled.finalPoints, 69);
      expect(settled.player.hp, 9); // healed +2
      expect(settled.player.gold, 6); // +3 from 联姻
    });

    test('7的挽歌 + 7的解放: 7+7+9=23 rescues to 21 then doubles to 42', () {
      final rt = makeRt();
      var p = const PlayerState(
        id: 'p1',
        name: 'Seven',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [
          PlayingCard(id: 'd1', suit: CardSuit.spade, rank: CardRank.two),
        ],
        blessings: [
          OwnedBlessing(id: BlessingId.qiDeWanGe),
          OwnedBlessing(id: BlessingId.qiDeJieFang),
        ],
      );

      final cards = [
        const PlayingCard(id: 'c1', suit: CardSuit.club, rank: CardRank.seven),
        const PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.seven),
        const PlayingCard(id: 'c3', suit: CardSuit.diamond, rank: CardRank.nine),
      ];

      var players = [p];
      for (final c in cards) {
        players = BlessingEffects.onCardEnteredHand(
          players: players,
          playerIndex: 0,
          drawnCard: c,
          rt: rt,
        );
      }

      p = players.first;
      expect(p.busted, isFalse);
      expect(p.qiDeWanGeUsedThisRound, isTrue);
      expect(p.permanentDeck.first.rank, CardRank.seven);

      final settled = BlessingEffects.onSettlePlayer(p, rt);
      expect(settled.basePoints, 42);
      expect(settled.finalPoints, 42);
      expect(settled.player.gold, 3);
    });

    test('命结 prevents bust and converts overflow into current points', () {
      final rt = makeRt();
      var p = const PlayerState(
        id: 'p1',
        name: 'Fate',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        blessings: [],
      );
      p = BlessingEffects.onObtainBlessing(p, BlessingId.mingJie, rt);
      expect(p.pointLimit(21), 24);

      var players = [p];
      for (final c in const [
        PlayingCard(id: '1', suit: CardSuit.spade, rank: CardRank.ten),
        PlayingCard(id: '2', suit: CardSuit.heart, rank: CardRank.ten),
        PlayingCard(id: '3', suit: CardSuit.club, rank: CardRank.seven),
      ]) {
        players = BlessingEffects.onCardEnteredHand(
          players: players,
          playerIndex: 0,
          drawnCard: c,
          rt: rt,
        );
      }

      p = players.first;
      expect(p.busted, isFalse);
      final score = ScoreCalculator.evaluate(
        hand: p.hand,
        pointLimit: p.pointLimit(21),
        pointAdjustment: p.roundPointAdjustment,
      );
      expect(score.currentPoints, 3); // 27 - 24 = 3
    });

    test('裁军 enforces 3-card FIFO hand limit without busting', () {
      final rt = makeRt();
      var p = const PlayerState(
        id: 'p1',
        name: 'Disarm',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        blessings: [OwnedBlessing(id: BlessingId.caiJun)],
      );

      var players = [p];
      for (final c in const [
        PlayingCard(id: '1', suit: CardSuit.spade, rank: CardRank.nine),
        PlayingCard(id: '2', suit: CardSuit.heart, rank: CardRank.five),
        PlayingCard(id: '3', suit: CardSuit.club, rank: CardRank.six),
        PlayingCard(id: '4', suit: CardSuit.diamond, rank: CardRank.ten),
      ]) {
        players = BlessingEffects.onCardEnteredHand(
          players: players,
          playerIndex: 0,
          drawnCard: c,
          rt: rt,
        );
      }

      p = players.first;
      expect(p.hand.length, 3);
      expect(p.hand.map((c) => c.id).toList(), ['2', '3', '4']);
      expect(p.busted, isFalse); // 5 + 6 + 10 = 21!
    });

    test('孤注一掷 blocks all gold gain while giving +6 limit and +6 extra points', () {
      final rt = makeRt();
      var p = const PlayerState(
        id: 'p1',
        name: 'AllIn',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 2,
        permanentDeck: [],
        blessings: [],
      );
      p = BlessingEffects.onObtainBlessing(p, BlessingId.guZhuYiZhi, rt);
      expect(p.pointLimit(21), 27);
      expect(p.totalExtraPoints, 6);

      p = BlessingEffects.addGold(p, 10);
      expect(p.gold, 2);
    });

    test('暴君 saves J+Q+K (30/21, overflow 9) and emits ordered [cardDraw, 暴君] events', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'j', suit: CardSuit.spade, rank: CardRank.jack),
          PlayingCard(id: 'q', suit: CardSuit.heart, rank: CardRank.queen),
        ],
        blessings: [OwnedBlessing(id: BlessingId.baoJun)],
      );

      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'k',
          suit: CardSuit.diamond,
          rank: CardRank.king,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();
      final res = updated.first;

      expect(res.busted, isFalse);
      expect(res.baoJunUsedThisRound, isTrue);
      expect(res.pointLimit(21), 31);
      expect(events.map((e) => e.timing).toList(), [
        TriggerTiming.cardDraw,
        TriggerTiming.bustPrevention,
      ]);
      expect(events[0].seatDeltas.first.scoreDelta, 10);
      expect(events[1].sourceName, '暴君');
      expect(events[1].seatDeltas.first.limitDelta, 10);
      expect(events[1].seatDeltas.first.snapshot?.pointLimit, 31);
    });

    test('暴君 + 歌利亚: even when overflow >= 11 still busts, 暴君 emits its own event BEFORE 爆牌', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        permanentLimitBonus: 5, // 歌利亚 +5 -> limit 26
        hand: [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.ten),
        ],
        blessings: [
          OwnedBlessing(id: BlessingId.geLiYa),
          OwnedBlessing(id: BlessingId.baoJun),
        ],
      );

      // Draw 8 -> 20 + 8 = 28, then 歌利亚 +10 -> 38 (overflow 12 >= 9) -> 暴君 +10 (limit 36) -> still busts!
      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'c3',
          suit: CardSuit.club,
          rank: CardRank.eight,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();
      final res = updated.first;

      expect(res.baoJunUsedThisRound, isTrue);
      expect(res.pointLimit(21), 36);
      expect(res.busted, isTrue);
      expect(events.map((e) => e.sourceName).toList(), [
        '抽牌 ♣8',
        '歌利亚',
        '暴君',
        '爆牌',
      ]);
      expect(events[1].seatDeltas.first.scoreDelta, 10);
      expect(events[2].seatDeltas.first.limitDelta, 10);
      expect(events[3].seatDeltas.first.snapshot?.busted, isTrue);
    });

    test('Multi-blessing draw emits sequential events with progressive VisualSeatSnapshots', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'ai_1',
        name: '塞什卡信使',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.ten),
        ],
        blessings: [
          OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.diamond),
          OwnedBlessing(id: BlessingId.feiSeZhiXing),
        ],
      );

      BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'h2',
          suit: CardSuit.diamond,
          rank: CardRank.eight,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();

      expect(events.map((e) => e.sourceName).toList(), [
        '抽牌 ♦8',
        '“壮大”',
        '绯色之形',
      ]);
      // Progressive snapshots: limit steps 21 -> 22 -> 23 one by one!
      expect(events[0].seatDeltas.first.scoreDelta, 8);
      expect(events[0].seatDeltas.first.snapshot?.pointLimit, 21);
      expect(events[1].seatDeltas.first.limitDelta, 1);
      expect(events[1].seatDeltas.first.snapshot?.pointLimit, 22);
      expect(events[1].effects.length, 2); // 点数上限 +1, 巫术金块 +1
      expect(events[2].seatDeltas.first.limitDelta, 1);
      expect(events[2].seatDeltas.first.snapshot?.pointLimit, 23);
    });

    test('黄金/王国 emit subjectCardId for consume-flip & 7的膨胀 emits removedCardIds', () {
      final rt = makeRt();
      const goldCard = PlayingCard(
        id: 'gc1',
        suit: CardSuit.heart,
        rank: CardRank.six,
        enchantment: CardEnchantment.gold,
      );
      const pGold = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [goldCard],
        blessings: [],
      );
      final afterGold = BlessingEffects.onCardEnteredHand(
        players: const [pGold],
        playerIndex: 0,
        drawnCard: goldCard,
        rt: rt,
      ).first;
      final goldEvents = rt.drainEvents();
      expect(afterGold.gold, 5);
      expect(afterGold.hand.first.enchantment, isNull);
      expect(goldEvents[1].enchantment, CardEnchantment.gold);
      expect(goldEvents[1].subjectCardId, 'gc1');

      // 7的膨胀 deleting 2 non-7 cards emits their IDs in order
      const sevenCard = PlayingCard(id: 's7', suit: CardSuit.club, rank: CardRank.seven);
      const badA = PlayingCard(id: 'b1', suit: CardSuit.spade, rank: CardRank.five);
      const badB = PlayingCard(id: 'b2', suit: CardSuit.diamond, rank: CardRank.nine);
      const pSeven = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [sevenCard, badA, badB],
        hand: [sevenCard, badA, badB],
        blessings: [OwnedBlessing(id: BlessingId.qiDePengZhang)],
      );
      final settled = BlessingEffects.onSettlePlayer(pSeven, rt);
      final sevenEvents = rt.drainEvents();
      expect(settled.player.permanentDeck.map((c) => c.id).toList(), ['s7']);
      expect(sevenEvents.single.sourceName, '7的膨胀');
      expect(sevenEvents.single.removedCardIds, ['b1', 'b2']);
    });

    test('换血 / 传承 / 众魂 / 7的赠物 emit ordered before->after cardMutations', () {
      final rt = makeRt();

      // 1. 换血 on a number card >= 5 emits cardMutation (8 -> 7)
      const eightHeart = PlayingCard(
        id: 'hx_8',
        suit: CardSuit.heart,
        rank: CardRank.eight,
      );
      const pHuanXue = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [eightHeart],
        blessings: [OwnedBlessing(id: BlessingId.huanXue)],
      );
      final afterHx = BlessingEffects.onCardEnteredHand(
        players: const [pHuanXue],
        playerIndex: 0,
        drawnCard: eightHeart,
        rt: rt,
      ).first;
      final hxEvents = rt.drainEvents();
      expect(afterHx.hand.single.rank, CardRank.seven);
      final hxEv = hxEvents.firstWhere((e) => e.blessingId == BlessingId.huanXue);
      expect(hxEv.cardMutations.length, 1);
      expect(hxEv.cardMutations.single.before.rank, CardRank.eight);
      expect(hxEv.cardMutations.single.after.rank, CardRank.seven);

      // 2. 传承 on consecutive face card without enchantment emits null -> gold
      const firstFace = PlayingCard(id: 'cc_j', suit: CardSuit.spade, rank: CardRank.jack);
      const secondFace = PlayingCard(id: 'cc_k', suit: CardSuit.heart, rank: CardRank.king);
      const pChuanCheng = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [firstFace, secondFace],
        hand: [firstFace],
        blessings: [OwnedBlessing(id: BlessingId.chuanCheng)],
      );
      final afterCc = BlessingEffects.onCardEnteredHand(
        players: const [pChuanCheng],
        playerIndex: 0,
        drawnCard: secondFace,
        rt: rt,
      ).first;
      final ccEvents = rt.drainEvents();
      expect(afterCc.hand.last.enchantment, CardEnchantment.gold);
      final ccEv = ccEvents.firstWhere((e) => e.blessingId == BlessingId.chuanCheng);
      expect(ccEv.cardMutations.length, 1);
      expect(ccEv.cardMutations.single.before.enchantment, isNull);
      expect(ccEv.cardMutations.single.after.enchantment, CardEnchantment.gold);

      // 3. 众魂 + 7的赠物 in settlement chain before -> mid -> after cleanly
      const c7a = PlayingCard(id: 's_7a', suit: CardSuit.heart, rank: CardRank.seven);
      const c7b = PlayingCard(id: 's_7b', suit: CardSuit.club, rank: CardRank.seven);
      const c2 = PlayingCard(id: 's_2', suit: CardSuit.spade, rank: CardRank.two);
      const c3 = PlayingCard(id: 's_3', suit: CardSuit.diamond, rank: CardRank.three);
      const pSettle = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [c7a, c7b, c2, c3],
        hand: [c7a, c7b, c2, c3],
        blessings: [
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.qiDeZengWu),
        ],
      );
      final settled = BlessingEffects.onSettlePlayer(pSettle, rt);
      final settleEvents = rt.drainEvents();
      final zhongHunEv =
          settleEvents.firstWhere((e) => e.blessingId == BlessingId.zhongHun);
      expect(zhongHunEv.cardMutations.length, 4);
      expect(
        zhongHunEv.cardMutations.every(
          (m) => m.before.enchantment == null && m.after.enchantment != null,
        ),
        isTrue,
      );
      final giftEv =
          settleEvents.firstWhere((e) => e.blessingId == BlessingId.qiDeZengWu);
      final zhongHunAfterById = {
        for (final m in zhongHunEv.cardMutations) m.cardId: m.after,
      };
      for (final m in giftEv.cardMutations) {
        expect(m.before.enchantment, zhongHunAfterById[m.cardId]?.enchantment);
        expect(m.after.enchantment, CardEnchantment.gold);
      }
      expect(
        settled.player.hand.where((c) => c.isSeven).every(
              (c) => c.enchantment == CardEnchantment.gold,
            ),
        isTrue,
      );
    });

    test('回溯 emits cardDraw preview on draw & discard event on discard; 裁军 emits discardedCard at index 0', () {
      const retroCard = PlayingCard(
        id: 'rc1',
        suit: CardSuit.heart,
        rank: CardRank.ten,
        enchantment: CardEnchantment.retrospect,
      );
      const otherCard = PlayingCard(
        id: 'oc1',
        suit: CardSuit.club,
        rank: CardRank.five,
      );
      final baseState = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0],
        players: [
          const PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [retroCard, otherCard],
            drawPile: [retroCard, otherCard],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [otherCard],
            drawPile: [otherCard],
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(baseState, seed: 7);
      final afterDraw = engine.dispatch(const AdvanceStepRevealAction());
      expect(afterDraw.humanPlayer.hand, isEmpty);
      expect(
        afterDraw.humanPlayer.currentInteraction?.kind,
        PendingInteractionKind.retrospectDiscard,
      );
      expect(afterDraw.lastDispatchEvents.length, 1);
      expect(afterDraw.lastDispatchEvents.first.timing, TriggerTiming.cardDraw);
      expect(
        afterDraw.lastDispatchEvents.first.enchantment,
        CardEnchantment.retrospect,
      );

      final afterDiscard = engine.dispatch(
        const ResolveRetrospectAction(playerId: 'human', discard: true),
      );
      expect(afterDiscard.humanPlayer.hand, isEmpty);
      expect(afterDiscard.humanPlayer.discardedThisRound.map((c) => c.id), ['rc1']);
      expect(afterDiscard.lastDispatchEvents.length, 1);
      final discardEv = afterDiscard.lastDispatchEvents.first;
      expect(discardEv.sourceName, '附术·回溯');
      expect(discardEv.enchantment, CardEnchantment.retrospect);
      expect(discardEv.discardedCard?.id, 'rc1');
      expect(discardEv.discardedHandIndex, isNull);

      // 裁军 dropping 1st card emits discardedCard + discardedHandIndex == 0
      final rt = makeRt();
      const c1 = PlayingCard(id: 'cj1', suit: CardSuit.spade, rank: CardRank.nine);
      const c2 = PlayingCard(id: 'cj2', suit: CardSuit.heart, rank: CardRank.five);
      const c3 = PlayingCard(id: 'cj3', suit: CardSuit.club, rank: CardRank.six);
      const c4 = PlayingCard(id: 'cj4', suit: CardSuit.diamond, rank: CardRank.ten);
      const pCaiJun = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [c1, c2, c3, c4],
        hand: [c1, c2, c3],
        blessings: [OwnedBlessing(id: BlessingId.caiJun)],
      );
      BlessingEffects.onCardEnteredHand(
        players: const [pCaiJun],
        playerIndex: 0,
        drawnCard: c4,
        rt: rt,
      );
      final cjEvents = rt.drainEvents();
      expect(cjEvents.length, greaterThanOrEqualTo(2));
      final cjDiscardEv = cjEvents.firstWhere((e) => e.sourceName == '裁军');
      expect(cjDiscardEv.discardedCard?.id, 'cj1');
      expect(cjDiscardEv.discardedHandIndex, 0);
    });

    test('复生 saves bust when overflow <= 2 (23/21 -> 23/23) and keeps player active', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 7,
        gold: 1,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.seven),
        ],
        blessings: [OwnedBlessing(id: BlessingId.fuSheng)],
      );

      // Draw 6 -> 23/21 (overflow 2) -> 复生 +2 permanent limit -> 23/23 (saved!)
      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'c3',
          suit: CardSuit.club,
          rank: CardRank.six,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();
      final res = updated.first;

      expect(res.busted, isFalse);
      expect(res.stood, isFalse);
      expect(res.fuShengUsedThisRound, isTrue);
      expect(res.hp, 8);
      expect(res.gold, 4);
      expect(res.permanentLimitBonus, 2);
      expect(res.pointLimit(21), 23);
      expect(events.map((e) => e.sourceName).toList(), ['抽牌 ♣6', '复生']);
      expect(events[1].timing, TriggerTiming.bustPrevention);
      expect(events[1].seatDeltas.first.limitDelta, 2);
      expect(events[1].seatDeltas.first.snapshot?.pointLimit, 23);
      expect(events[1].seatDeltas.first.snapshot?.busted, isFalse);
    });

    test('复生 when overflow >= 3 still busts and emits 复生 BEFORE 爆牌', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 7,
        gold: 0,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.eight),
        ],
        blessings: [OwnedBlessing(id: BlessingId.fuSheng)],
      );

      // Draw 7 -> 25/21 (overflow 4) -> 复生 +2 -> 25/23 -> still busts!
      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'c3',
          suit: CardSuit.diamond,
          rank: CardRank.seven,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();
      final res = updated.first;

      expect(res.busted, isTrue);
      expect(res.stood, isTrue);
      expect(res.fuShengUsedThisRound, isTrue);
      expect(res.hp, 8);
      expect(res.gold, 3);
      expect(res.pointLimit(21), 23);
      expect(events.map((e) => e.sourceName).toList(), ['抽牌 ♦7', '复生', '爆牌']);
      expect(events[1].timing, TriggerTiming.bustPrevention);
      expect(events[1].seatDeltas.first.snapshot?.busted, isFalse);
      expect(events[2].timing, TriggerTiming.bust);
      expect(events[2].seatDeltas.first.snapshot?.busted, isTrue);
    });

    test('Bust tier order: 暴君 -> 复生 two-step save (32/21 -> 32/31 -> 32/33)', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 6,
        gold: 0,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(id: 'c3', suit: CardSuit.club, rank: CardRank.two),
        ],
        blessings: [
          OwnedBlessing(id: BlessingId.baoJun),
          OwnedBlessing(id: BlessingId.fuSheng),
        ],
      );

      // Draw K (10) -> 32/21 (overflow 11 >= 9) -> 暴君 +10 (32/31, still busted)
      // -> 复生 +2 (32/33, saved!)
      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'c4',
          suit: CardSuit.diamond,
          rank: CardRank.king,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();
      final res = updated.first;

      expect(res.busted, isFalse);
      expect(res.stood, isFalse);
      expect(res.baoJunUsedThisRound, isTrue);
      expect(res.fuShengUsedThisRound, isTrue);
      expect(res.pointLimit(21), 33);
      expect(events.map((e) => e.sourceName).toList(), ['抽牌 ♦K', '暴君', '复生']);
    });

    test('Bust tier order: Tier 1 (复生) falls through to Tier 2 (7的挽歌) when still busted', () {
      final rt = makeRt();
      const deckCard = PlayingCard(id: 'd1', suit: CardSuit.club, rank: CardRank.four);
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 8,
        gold: 0,
        permanentDeck: [deckCard],
        hand: [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.seven),
        ],
        blessings: [
          OwnedBlessing(id: BlessingId.fuSheng),
          OwnedBlessing(id: BlessingId.qiDeWanGe),
        ],
      );

      // Draw 7 -> 24/21 -> 复生 +2 (24/23, still busted) -> 7的挽歌 sets score to 21 (saved!)
      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'c3',
          suit: CardSuit.diamond,
          rank: CardRank.seven,
        ),
        rt: rt,
      );
      final events = rt.drainEvents();
      final res = updated.first;

      expect(res.busted, isFalse);
      expect(res.fuShengUsedThisRound, isTrue);
      expect(res.qiDeWanGeUsedThisRound, isTrue);
      expect(res.pointLimit(21), 23);
      expect(events.map((e) => e.sourceName).toList(), ['抽牌 ♦7', '复生', '7的挽歌']);
      expect(events[2].seatDeltas.first.snapshot?.currentPoints, 21);
    });

    test('忌惮 raises all alive limits (+2) but never un-busts an already busted opponent', () {
      final rt = makeRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        blessings: [OwnedBlessing(id: BlessingId.jiDan)],
      );
      const p1AlreadyBusted = PlayerState(
        id: 'ai_1',
        name: 'AI1',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'b1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'b2', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(id: 'b3', suit: CardSuit.club, rank: CardRank.two),
        ],
        busted: true,
        stood: true,
        blessings: [],
      );

      final updated = BlessingEffects.onCardEnteredHand(
        players: const [p0, p1AlreadyBusted],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'd1',
          suit: CardSuit.diamond,
          rank: CardRank.five,
        ),
        rt: rt,
      );

      final opponentAfter = updated[1];
      expect(opponentAfter.pointLimit(21), 23);
      expect(opponentAfter.busted, isTrue);
      expect(opponentAfter.stood, isTrue);
    });

    test('Draw pipeline stage hooks: onBeforeDraw (入伍检查) and onCardRevealed (回溯) intercept cleanly', () {
      final rt = makeRt();
      final deck12 = List.generate(
        12,
        (i) => PlayingCard(
          id: 'dk_$i',
          suit: CardSuit.values[i % 4],
          rank: CardRank.numberRanks[i % CardRank.numberRanks.length],
        ),
      );
      final pEnlist = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: deck12,
        drawPile: deck12,
        blessings: const [OwnedBlessing(id: BlessingId.ruWuJianCha)],
      );

      final beforeRes = BlessingEffects.onBeforeDraw(
        players: [pEnlist],
        playerIndex: 0,
        rt: rt,
      );
      expect(beforeRes.intercepted, isTrue);
      expect(
        beforeRes.players.first.currentInteraction?.kind,
        PendingInteractionKind.enlistmentInspect,
      );
      expect(beforeRes.players.first.drawPile.length, 12);

      const retroCard = PlayingCard(
        id: 'rc_stage',
        suit: CardSuit.spade,
        rank: CardRank.nine,
        enchantment: CardEnchantment.retrospect,
      );
      const plainCard = PlayingCard(
        id: 'pc_stage',
        suit: CardSuit.heart,
        rank: CardRank.five,
      );
      const pPlain = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [retroCard, plainCard],
        blessings: [],
      );

      final revealIntercept = BlessingEffects.onCardRevealed(
        players: const [pPlain],
        playerIndex: 0,
        drawnCard: retroCard,
        rt: rt,
      );
      expect(revealIntercept.intercepted, isTrue);
      expect(
        revealIntercept.players.first.currentInteraction?.kind,
        PendingInteractionKind.retrospectDiscard,
      );
      expect(revealIntercept.players.first.hand, isEmpty);

      final revealPass = BlessingEffects.onCardRevealed(
        players: const [pPlain],
        playerIndex: 0,
        drawnCard: plainCard,
        rt: rt,
      );
      expect(revealPass.intercepted, isFalse);
      expect(revealPass.card.id, 'pc_stage');
    });

    test('Settlement 3-stage pipeline isolates hand mutations, scoring, and deck buffs (7的膨胀, 众魂 & 联姻)', () {
      // Case A: 众魂 runs in Stage 3 after Stage 2 scoring, so random 多彩 never triggers 集群 or inflates 花车游行
      const mixedHand = [
        PlayingCard(id: 'm1', suit: CardSuit.heart, rank: CardRank.two),
        PlayingCard(id: 'm2', suit: CardSuit.heart, rank: CardRank.three),
        PlayingCard(id: 'm3', suit: CardSuit.heart, rank: CardRank.four),
        PlayingCard(id: 'm4', suit: CardSuit.spade, rank: CardRank.five),
      ];
      for (int seed = 0; seed < 20; seed++) {
        final rt = makeRt(seed);
        const p = PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: mixedHand,
          hand: mixedHand,
          blessings: [
            OwnedBlessing(id: BlessingId.zhongHun),
            OwnedBlessing(id: BlessingId.jiQun),
            OwnedBlessing(id: BlessingId.huaCheYouXing),
          ],
        );
        final settled = BlessingEffects.onSettlePlayer(p, rt);
        final events = rt.drainEvents();
        // Stage 2: 花车游行 (+2 for heart + spade), 集群 does NOT trigger
        // Stage 3: 众魂 runs after 花车游行
        expect(settled.extraPoints, 2);
        expect(settled.player.gold, 0);
        expect(events.map((e) => e.sourceName).toList(), ['花车游行', '众魂']);
      }

      // Case B: 联姻(<2 faces) in Stage 3 never contaminates 众王之礼 or 7的赠物
      final rtB = makeRt(3);
      const cSeven = PlayingCard(id: 's7', suit: CardSuit.club, rank: CardRank.seven);
      const cJack = PlayingCard(id: 'fj', suit: CardSuit.heart, rank: CardRank.jack);
      const pLianYin = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [cSeven, cJack],
        hand: [cSeven, cJack],
        blessings: [
          OwnedBlessing(id: BlessingId.lianYin),
          OwnedBlessing(id: BlessingId.zhongWangZhiLi),
          OwnedBlessing(id: BlessingId.qiDeZengWu),
        ],
      );
      final settledLianYin = BlessingEffects.onSettlePlayer(pLianYin, rtB);
      final lianYinEvents = rtB.drainEvents();
      expect(settledLianYin.player.gold, 4); // 众王之礼 (+2 for 1 face) + 7的赠物 (+2 for initial 7)
      expect(lianYinEvents.map((e) => e.sourceName).toList(), [
        '众王之礼',
        '联姻',
        '7的赠物',
      ]);
      expect(settledLianYin.player.permanentDeck.every((c) => c.isFaceCard), isTrue);

      // Case C: Stage 1 7的膨胀 deletes non-7 cards & recalculates basePoints BEFORE Stage 2/3,
      // and never double-triggers its own pure-7 branch in Stage 3
      final rtC = makeRt(4);
      const pCombo = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [cSeven, cJack],
        hand: [cSeven, cJack],
        blessings: [
          OwnedBlessing(id: BlessingId.lianYin),
          OwnedBlessing(id: BlessingId.zhongWangZhiLi),
          OwnedBlessing(id: BlessingId.qiDePengZhang),
        ],
      );
      final settledCombo = BlessingEffects.onSettlePlayer(pCombo, rtC);
      final comboEvents = rtC.drainEvents();
      expect(settledCombo.basePoints, 7);
      expect(settledCombo.finalPoints, 7);
      expect(settledCombo.settledHand.map((c) => c.id).toList(), ['s7']);
      expect(settledCombo.player.gold, 0); // cJack deleted in Stage 1 -> 众王之礼 sees 0 faces
      expect(comboEvents.map((e) => e.sourceName).toList(), ['7的膨胀', '联姻']);
      expect(comboEvents.first.seatDeltas.single.scoreDelta, -10);
      expect(comboEvents.first.seatDeltas.single.snapshot?.currentPoints, 7);
      // 7的膨胀 removed cJack, did not add 2 sevens, and 联姻 converted the remaining s7 in deck
      expect(settledCombo.player.permanentDeck.map((c) => c.id).toList(), ['s7']);
      expect(settledCombo.player.permanentDeck.single.isFaceCard, isTrue);
    });

    test('7的膨胀 Stage 1 deletion recalculates points for 7的解放 & updates roundSettlement handSnapshot', () {
      // Subcase 1: [7, 6, 8] = 21 -> deletes 6 & 8 -> drops to 7 (does NOT trigger 7的解放)
      final rt1 = makeRt(11);
      const s7 = PlayingCard(id: 's7', suit: CardSuit.club, rank: CardRank.seven);
      const n6 = PlayingCard(id: 'n6', suit: CardSuit.heart, rank: CardRank.six);
      const n8 = PlayingCard(id: 'n8', suit: CardSuit.spade, rank: CardRank.eight);
      const pDrop = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [s7, n6, n8],
        hand: [s7, n6, n8],
        blessings: [
          OwnedBlessing(id: BlessingId.qiDePengZhang),
          OwnedBlessing(id: BlessingId.qiDeJieFang),
        ],
      );
      final resDrop = BlessingEffects.onSettlePlayer(pDrop, rt1);
      final evDrop = rt1.drainEvents();
      expect(resDrop.basePoints, 7);
      expect(resDrop.finalPoints, 7);
      expect(resDrop.settledHand.map((c) => c.id).toList(), ['s7']);
      expect(resDrop.player.hand.length, 3); // preserved for tabletop destroy animation
      expect(evDrop.map((e) => e.sourceName).toList(), ['7的膨胀']);
      expect(evDrop.single.removedCardIds, ['n6', 'n8']);
      expect(evDrop.single.seatDeltas.single.scoreDelta, -14);
      expect(evDrop.single.seatDeltas.single.snapshot?.currentPoints, 7);

      // Subcase 2: [7, 7, 7, 5] = 26 (limit 26, not busted) -> deletes 5 -> drops to 21 -> triggers 7的解放 (42)!
      final rt2 = makeRt(12);
      const s7a = PlayingCard(id: 'a7', suit: CardSuit.club, rank: CardRank.seven);
      const s7b = PlayingCard(id: 'b7', suit: CardSuit.heart, rank: CardRank.seven);
      const s7c = PlayingCard(id: 'c7', suit: CardSuit.diamond, rank: CardRank.seven);
      const n5 = PlayingCard(id: 'n5', suit: CardSuit.spade, rank: CardRank.five);
      const pUnlock21 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        roundLimitBonus: 5,
        permanentDeck: [s7a, s7b, s7c, n5],
        hand: [s7a, s7b, s7c, n5],
        blessings: [
          OwnedBlessing(id: BlessingId.qiDePengZhang),
          OwnedBlessing(id: BlessingId.qiDeJieFang),
        ],
      );
      final resUnlock = BlessingEffects.onSettlePlayer(pUnlock21, rt2);
      final evUnlock = rt2.drainEvents();
      expect(resUnlock.basePoints, 42);
      expect(resUnlock.finalPoints, 42);
      expect(resUnlock.player.gold, 3);
      expect(resUnlock.player.permanentDeck.length, 3); // no double-trigger pure-7 gift
      expect(evUnlock.map((e) => e.sourceName).toList(), ['7的膨胀', '7的解放']);
      expect(evUnlock[0].seatDeltas.single.scoreDelta, -5);
      expect(evUnlock[0].seatDeltas.single.snapshot?.currentPoints, 21);
      expect(evUnlock[1].seatDeltas.single.snapshot?.currentPoints, 42);

      // Subcase 3: Full GameEngine roundSettlement handSnapshot matches surviving cards
      final state = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.settlingEffects,
        settleQueue: const [0, 1],
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [s7, n6, n8],
            hand: [s7, n6, n8],
            stood: true,
            blessings: [OwnedBlessing(id: BlessingId.qiDePengZhang)],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [n8],
            hand: [n8],
            stood: true,
            blessings: [],
          ),
        ],
      );
      final engine = GameEngine.fromState(state, seed: 1);
      engine.dispatch(const AdvanceSettlementStepAction()); // human settles -> 7 pts
      engine.dispatch(const AdvanceSettlementStepAction()); // ai_1 settles -> 8 pts
      engine.dispatch(const AdvanceSettlementStepAction()); // finalize
      expect(engine.state.phase, GamePhase.roundSettlement);
      final humanRes = engine.state.lastSettlement!.results
          .firstWhere((r) => r.playerId == 'human');
      expect(humanRes.basePoints, 7);
      expect(humanRes.finalPoints, 7);
      expect(humanRes.handSnapshot.map((c) => c.id).toList(), ['s7']);
    });

    test('Busted settlement skips pure extra-point blessings, keeps gold on hybrids, and never un-busts on 7的膨胀', () {
      final rt = makeRt(5);
      const fiveHearts = [
        PlayingCard(id: 'h1', suit: CardSuit.heart, rank: CardRank.seven),
        PlayingCard(id: 'h2', suit: CardSuit.heart, rank: CardRank.six),
        PlayingCard(id: 'h3', suit: CardSuit.heart, rank: CardRank.five),
        PlayingCard(id: 'h4', suit: CardSuit.heart, rank: CardRank.four),
        PlayingCard(id: 'h5', suit: CardSuit.heart, rank: CardRank.three),
      ];
      const reserve = [
        PlayingCard(id: 'r1', suit: CardSuit.club, rank: CardRank.two),
        PlayingCard(id: 'r2', suit: CardSuit.club, rank: CardRank.three),
        PlayingCard(id: 'r3', suit: CardSuit.club, rank: CardRank.four),
      ];
      const bustedPlayer = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        busted: true,
        stood: true,
        permanentDeck: [...fiveHearts, ...reserve],
        drawPile: reserve,
        hand: fiveHearts,
        blessings: [
          OwnedBlessing(id: BlessingId.cuYong),
          OwnedBlessing(id: BlessingId.jiQun),
          OwnedBlessing(id: BlessingId.xiaoHaoZhan),
          OwnedBlessing(id: BlessingId.huaCheYouXing),
          OwnedBlessing(id: BlessingId.jinKuaiZengZhi),
        ],
      );

      final settled = BlessingEffects.onSettlePlayer(bustedPlayer, rt);
      final events = rt.drainEvents();

      expect(settled.basePoints, 0);
      expect(settled.extraPoints, 0);
      expect(settled.finalPoints, 0);
      // 簇拥 (+2 gold) + 集群 (+4 gold) + 金块增殖 (+3 gold) = 9
      expect(settled.player.gold, 9);
      // Pure extra-point blessings (消耗战, 花车游行) are skipped cleanly when busted
      expect(events.map((e) => e.sourceName).toList(), [
        '簇拥',
        '“集群”',
        '金块增殖',
      ]);
      // Hybrid events emit gold only, with no misleading extraDelta or extraUp item
      for (final ev in events.take(2)) {
        expect(ev.seatDeltas.single.extraDelta, isNull);
        expect(
          ev.effects.any((item) => item.icon == TriggerEffectIcon.extraUp),
          isFalse,
        );
        expect(ev.effects.single.icon, TriggerEffectIcon.gold);
      }

      // Busted + 7的膨胀: deletes non-7 cards from deck, stays busted at 0 pts with no scoreDelta
      final rt2 = makeRt(6);
      final bustedWithSeven = bustedPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDePengZhang),
          OwnedBlessing(id: BlessingId.jinKuaiZengZhi),
        ],
      );
      final settledBustedSeven = BlessingEffects.onSettlePlayer(bustedWithSeven, rt2);
      final bustedSevenEvents = rt2.drainEvents();
      expect(settledBustedSeven.player.busted, isTrue);
      expect(settledBustedSeven.basePoints, 0);
      expect(settledBustedSeven.finalPoints, 0);
      expect(settledBustedSeven.player.gold, 3);
      expect(settledBustedSeven.player.permanentDeck.length, 4); // h1 + 3 reserve
      expect(settledBustedSeven.settledHand.map((c) => c.id).toList(), ['h1']);
      expect(bustedSevenEvents.map((e) => e.sourceName).toList(), ['7的膨胀', '金块增殖']);
      expect(bustedSevenEvents.first.seatDeltas.single.scoreDelta, isNull);
      expect(bustedSevenEvents.first.seatDeltas.single.snapshot?.busted, isTrue);
    });

    test('Settlement gainCard synergies (7的膨胀 & 昭示奔放) emit settlement events without resetting score snapshot', () {
      final rt = makeRt(7);
      const pureSevens = [
        PlayingCard(id: 's1', suit: CardSuit.spade, rank: CardRank.seven),
        PlayingCard(id: 's2', suit: CardSuit.heart, rank: CardRank.seven),
        PlayingCard(id: 's3', suit: CardSuit.diamond, rank: CardRank.seven),
      ];
      const pSeven = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: pureSevens,
        hand: pureSevens,
        blessings: [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDePengZhang),
          OwnedBlessing(id: BlessingId.kuoJun),
        ],
      );

      final settled = BlessingEffects.onSettlePlayer(pSeven, rt);
      final events = rt.drainEvents();

      expect(settled.basePoints, 42);
      // 3 initial + 2 from 7的膨胀 + 2 copies from 扩军 = 7 cards
      expect(settled.player.permanentDeck.length, 7);
      expect(events.map((e) => e.sourceName).toList(), [
        '7的解放',
        '7的膨胀',
        '扩军',
        '扩军',
      ]);
      for (final ev in events) {
        expect(ev.timing, TriggerTiming.settlement);
        expect(ev.seatDeltas.single.snapshot?.currentPoints, 42);
      }

      // 昭示奔放 + 扩军 emits [昭示奔放, 扩军] with TriggerTiming.settlement
      const threeClubs = [
        PlayingCard(id: 'c1', suit: CardSuit.club, rank: CardRank.two),
        PlayingCard(id: 'c2', suit: CardSuit.club, rank: CardRank.three),
        PlayingCard(id: 'c3', suit: CardSuit.club, rank: CardRank.four),
      ];
      const pClub = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: threeClubs,
        hand: threeClubs,
        blessings: [
          OwnedBlessing(id: BlessingId.zhaoShiBenFang),
          OwnedBlessing(id: BlessingId.kuoJun),
        ],
      );
      final settledClub = BlessingEffects.onSettlePlayer(pClub, rt);
      final clubEvents = rt.drainEvents();
      expect(settledClub.player.permanentDeck.length, 5); // 3 + 1 + 1 copy
      expect(clubEvents.map((e) => e.sourceName).toList(), ['昭示奔放', '扩军']);
      expect(clubEvents.every((e) => e.timing == TriggerTiming.settlement), isTrue);
    });
  });

  group('Full 4-Player AI Match Simulations', () {
    test('Simulates 10 complete matches to matchOver without errors or deadlocks', () {
      for (int seed = 100; seed < 110; seed++) {
        final engine = GameEngine(
          seed: seed,
          aiDifficulty: AiDifficulty.values[seed % 3],
        );

        int guard = 0;
        while (engine.state.phase != GamePhase.matchOver && guard < 4000) {
          guard++;
          final state = engine.state;

          switch (state.phase) {
            case GamePhase.stepDecision:
              for (final p in state.alivePlayers) {
                if (!p.stood && !p.busted && p.stepDecision == StepDecision.none) {
                  engine.dispatch(
                    AiStrategy.decideStepAction(
                      state: state,
                      ai: p,
                      rng: engine.rng,
                    ),
                  );
                  break;
                }
              }
            case GamePhase.resolvingStep:
              bool handledInteraction = false;
              for (final p in state.alivePlayers) {
                if (p.hasPendingInteraction) {
                  engine.dispatch(
                    AiStrategy.resolvePendingInteraction(
                      state: state,
                      ai: p,
                      rng: engine.rng,
                    ),
                  );
                  handledInteraction = true;
                  break;
                }
              }
              if (!handledInteraction) {
                engine.dispatch(const AdvanceStepRevealAction());
              }
            case GamePhase.settlingEffects:
              engine.dispatch(const AdvanceSettlementStepAction());
            case GamePhase.roundSettlement:
              engine.dispatch(const ProceedFromSettlementAction(playerId: 'human'));
            case GamePhase.shop:
              for (final p in state.alivePlayers) {
                if (p.shopState != null && !p.shopState!.ready) {
                  engine.dispatch(
                    AiStrategy.decideShopAction(
                      state: state,
                      ai: p,
                      rng: engine.rng,
                    ),
                  );
                  break;
                }
              }
            case GamePhase.matchOver:
              break;
          }
        }

        expect(engine.state.phase, GamePhase.matchOver);
        expect(engine.state.winnerId, isNotNull);
        expect(guard, lessThan(4000));
      }
    });

    test('Tracks per-player bestRoundPoints across non-busted settlements and leaves busted-only null', () {
      const cTen = PlayingCard(id: 'bt1', suit: CardSuit.spade, rank: CardRank.ten);
      const cNine = PlayingCard(id: 'bt2', suit: CardSuit.heart, rank: CardRank.nine);
      const cEight = PlayingCard(id: 'bt3', suit: CardSuit.club, rank: CardRank.eight);
      const cKing = PlayingCard(id: 'bt4', suit: CardSuit.diamond, rank: CardRank.king);

      final round1State = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.settlingEffects,
        settleQueue: const [],
        settledScores: const {
          'human': SettledScoreSnapshot(
            basePoints: 19,
            extraPoints: 3,
            finalPoints: 22,
            triggeredNotes: [],
          ),
          'ai_1': SettledScoreSnapshot(
            basePoints: 18,
            extraPoints: 0,
            finalPoints: 18,
            triggeredNotes: [],
          ),
          'ai_2': SettledScoreSnapshot(
            basePoints: 28,
            extraPoints: 0,
            finalPoints: 28,
            triggeredNotes: [],
          ),
          'ai_3': SettledScoreSnapshot(
            basePoints: 20,
            extraPoints: 0,
            finalPoints: 20,
            triggeredNotes: [],
          ),
        },
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [cTen, cNine],
            hand: [cTen, cNine],
            permanentExtraPoints: 3,
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [cTen, cEight],
            hand: [cTen, cEight],
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_2',
            name: 'AI2',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [cTen, cKing, cEight],
            hand: [cTen, cKing, cEight],
            busted: true,
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_3',
            name: 'AI3',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [cTen, cKing],
            hand: [cTen, cKing],
            stood: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(round1State, seed: 42);
      final afterR1 = engine.dispatch(const AdvanceSettlementStepAction());
      expect(afterR1.phase, GamePhase.roundSettlement);
      expect(afterR1.playerById('human').bestRoundPoints, 22);
      expect(afterR1.playerById('ai_1').bestRoundPoints, 18);
      // Busted seat must NOT record its overflow score as bestRoundPoints.
      expect(afterR1.playerById('ai_2').bestRoundPoints, isNull);
      expect(afterR1.playerById('ai_3').bestRoundPoints, 20);

      // Next settlement with a lower score for human (17) keeps 22; higher score for ai_1 (21) updates to 21.
      final round2State = afterR1.copyWith(
        roundNumber: 2,
        phase: GamePhase.settlingEffects,
        settleQueue: const [],
        settledScores: const {
          'human': SettledScoreSnapshot(
            basePoints: 17,
            extraPoints: 0,
            finalPoints: 17,
            triggeredNotes: [],
          ),
          'ai_1': SettledScoreSnapshot(
            basePoints: 21,
            extraPoints: 0,
            finalPoints: 21,
            triggeredNotes: [],
          ),
          'ai_2': SettledScoreSnapshot(
            basePoints: 25,
            extraPoints: 0,
            finalPoints: 25,
            triggeredNotes: [],
          ),
          'ai_3': SettledScoreSnapshot(
            basePoints: 19,
            extraPoints: 0,
            finalPoints: 19,
            triggeredNotes: [],
          ),
        },
      );
      final engine2 = GameEngine.fromState(round2State, seed: 42);
      final afterR2 = engine2.dispatch(const AdvanceSettlementStepAction());
      expect(afterR2.playerById('human').bestRoundPoints, 22);
      expect(afterR2.playerById('ai_1').bestRoundPoints, 21);
      expect(afterR2.playerById('ai_2').bestRoundPoints, isNull);
      expect(afterR2.playerById('ai_3').bestRoundPoints, 20);
    });

    test('GameBalanceConfig goldForRank matches official round-scaling table for rounds 1..16', () {
      const cfg = GameBalanceConfig.standard;

      for (int round = 1; round <= 16; round++) {
        final expectedBonus = switch (round) {
          <= 5 => 0,
          6 => 2,
          7 => 3,
          _ => 4,
        };
        expect(cfg.goldBonusForRound(round), expectedBonus, reason: 'round $round bonus');
        expect(cfg.goldForRank(1, busted: false, roundNumber: round), 6 + expectedBonus, reason: 'R$round #1');
        expect(cfg.goldForRank(2, busted: false, roundNumber: round), 5 + expectedBonus, reason: 'R$round #2');
        expect(cfg.goldForRank(3, busted: false, roundNumber: round), 4 + expectedBonus, reason: 'R$round #3');
        expect(cfg.goldForRank(4, busted: false, roundNumber: round), 4 + expectedBonus, reason: 'R$round #4');
        expect(cfg.goldForRank(4, busted: true, roundNumber: round), 3 + expectedBonus, reason: 'R$round busted');
      }
    });

    test('Round settlement awards round-scaled gold for ranks and busted seats in rounds 5..8', () {
      const cTen = PlayingCard(id: 'rg1', suit: CardSuit.spade, rank: CardRank.ten);
      const cNine = PlayingCard(id: 'rg2', suit: CardSuit.heart, rank: CardRank.nine);
      const cEight = PlayingCard(id: 'rg3', suit: CardSuit.club, rank: CardRank.eight);
      const cSeven = PlayingCard(id: 'rg4', suit: CardSuit.diamond, rank: CardRank.seven);

      GameState settleRound(int roundNumber) {
        final state = GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: roundNumber,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          settleQueue: const [],
          settledScores: const {
            'human': SettledScoreSnapshot(
              basePoints: 20,
              extraPoints: 0,
              finalPoints: 20,
              triggeredNotes: [],
            ),
            'ai_1': SettledScoreSnapshot(
              basePoints: 19,
              extraPoints: 0,
              finalPoints: 19,
              triggeredNotes: [],
            ),
            'ai_2': SettledScoreSnapshot(
              basePoints: 17,
              extraPoints: 0,
              finalPoints: 17,
              triggeredNotes: [],
            ),
            'ai_3': SettledScoreSnapshot(
              basePoints: 27,
              extraPoints: 0,
              finalPoints: 27,
              triggeredNotes: [],
            ),
          },
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 0,
              permanentDeck: [cTen, cTen],
              hand: [cTen, cTen],
              stood: true,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_1',
              name: 'AI1',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 0,
              permanentDeck: [cTen, cNine],
              hand: [cTen, cNine],
              stood: true,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_2',
              name: 'AI2',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 0,
              permanentDeck: [cTen, cSeven],
              hand: [cTen, cSeven],
              stood: true,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_3',
              name: 'AI3',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 0,
              permanentDeck: [cTen, cNine, cEight],
              hand: [cTen, cNine, cEight],
              busted: true,
              stood: true,
              blessings: [],
            ),
          ],
        );
        return GameEngine.fromState(state, seed: 7).dispatch(const AdvanceSettlementStepAction());
      }

      // Round 5: #1 +6, #2 +5, #3 +4, busted +3
      final r5 = settleRound(5);
      expect(r5.playerById('human').gold, 6);
      expect(r5.playerById('ai_1').gold, 5);
      expect(r5.playerById('ai_2').gold, 4);
      expect(r5.playerById('ai_3').gold, 3);

      // Round 6: #1 +8, #2 +7, #3 +6, busted +5
      final r6 = settleRound(6);
      expect(r6.playerById('human').gold, 8);
      expect(r6.playerById('ai_1').gold, 7);
      expect(r6.playerById('ai_2').gold, 6);
      expect(r6.playerById('ai_3').gold, 5);

      // Round 7: #1 +9, #2 +8, #3 +7, busted +6
      final r7 = settleRound(7);
      expect(r7.playerById('human').gold, 9);
      expect(r7.playerById('ai_1').gold, 8);
      expect(r7.playerById('ai_2').gold, 7);
      expect(r7.playerById('ai_3').gold, 6);

      // Round 8: #1 +10, #2 +9, #3 +8, busted +7
      final r8 = settleRound(8);
      expect(r8.playerById('human').gold, 10);
      expect(r8.playerById('ai_1').gold, 9);
      expect(r8.playerById('ai_2').gold, 8);
      expect(r8.playerById('ai_3').gold, 7);
      expect(
        r8.lastSettlement!.results.map((r) => '${r.playerId}:${r.goldDelta}').toList(),
        ['human:10', 'ai_1:9', 'ai_2:8', 'ai_3:7'],
      );
    });
  });

  group('7的挽歌 / 结算改牌隔离 & 详细日志导出', () {
    BlessingRuntime makeTestRt([int seed = 101]) {
      int cardSeq = 500;
      int interSeq = 500;
      return BlessingRuntime(
        config: GameBalanceConfig.standard,
        rng: Random(seed),
        nextCardId: () => 'tc_${++cardSeq}',
        nextInteractionId: () => 'ti_${++interSeq}',
      );
    }

    test('7的挽歌 never mutates live hand into 7 or drifts score from 21 to 18 when drawn card is only non-7', () {
      final rt = makeTestRt(7);
      const c1 = PlayingCard(id: 'c1', suit: CardSuit.club, rank: CardRank.seven);
      const c2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.heart,
        rank: CardRank.seven,
        enchantment: CardEnchantment.retrospect,
      );
      const c3 = PlayingCard(id: 'c3', suit: CardSuit.club, rank: CardRank.ten);
      const c4 = PlayingCard(id: 'c4', suit: CardSuit.diamond, rank: CardRank.seven);

      const initial = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 4,
        gold: 1,
        permanentDeck: [c1, c2, c3, c4],
        drawPile: [c4],
        hand: [c1, c2],
        blessings: [
          OwnedBlessing(id: BlessingId.qiDeWanGe),
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeZhiZhuo),
        ],
      );

      final after = BlessingEffects.onCardEnteredHand(
        players: const [initial],
        playerIndex: 0,
        drawnCard: c3,
        rt: rt,
      ).single;
      final events = rt.drainEvents();

      expect(after.busted, isFalse);
      expect(after.qiDeWanGeUsedThisRound, isTrue);
      // Hand keeps c3 as 10 so score remains strictly 21 (never 18!)
      expect(after.hand.map((c) => c.rank).toList(), [
        CardRank.seven,
        CardRank.seven,
        CardRank.ten,
      ]);
      final liveScore = ScoreCalculator.evaluate(
        hand: after.hand,
        pointLimit: after.pointLimit(21),
        pointAdjustment: after.roundPointAdjustment,
      );
      expect(liveScore.currentPoints, 21);
      // Permanent deck updates c3 -> 7 for next round, and trigger event notes deferred effect
      expect(
        after.permanentDeck.firstWhere((c) => c.id == 'c3').rank,
        CardRank.seven,
      );
      final wanGeEvent = events.firstWhere((e) => e.sourceName == '7的挽歌');
      expect(wanGeEvent.effects.last.label, contains('下轮生效'));

      // Settling with 7的解放 doubles 21 -> 42 and awards +3 gold
      final settled = BlessingEffects.onSettlePlayer(after, rt);
      expect(settled.basePoints, 42);
      expect(settled.finalPoints, 42);
      expect(settled.player.gold, 4);
    });

    test('7的挽歌 prioritizes undrawn drawPile non-7 card over hand non-7 card', () {
      final rt = makeTestRt(19);
      const c1 = PlayingCard(id: 'c1', suit: CardSuit.club, rank: CardRank.seven);
      const c2 = PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.seven);
      const c3 = PlayingCard(id: 'c3', suit: CardSuit.club, rank: CardRank.ten);
      const dNon7 = PlayingCard(id: 'd1', suit: CardSuit.spade, rank: CardRank.four);

      const initial = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [c1, c2, c3, dNon7],
        drawPile: [dNon7],
        hand: [c1, c2],
        blessings: [OwnedBlessing(id: BlessingId.qiDeWanGe)],
      );

      final after = BlessingEffects.onCardEnteredHand(
        players: const [initial],
        playerIndex: 0,
        drawnCard: c3,
        rt: rt,
      ).single;

      expect(after.hand.last.rank, CardRank.ten);
      expect(after.drawPile.single.rank, CardRank.seven);
      expect(
        after.permanentDeck.firstWhere((c) => c.id == 'd1').rank,
        CardRank.seven,
      );
      expect(
        after.permanentDeck.firstWhere((c) => c.id == 'c3').rank,
        CardRank.ten,
      );
      final liveScore = ScoreCalculator.evaluate(
        hand: after.hand,
        pointLimit: after.pointLimit(21),
        pointAdjustment: after.roundPointAdjustment,
      );
      expect(liveScore.currentPoints, 21);
    });

    test('Settlement 联姻 and 昭示哀悼 mutate permanentDeck without altering settledHand display', () {
      final rt = makeTestRt(23);
      const s4 = PlayingCard(id: 's4', suit: CardSuit.spade, rank: CardRank.four);
      const s5 = PlayingCard(id: 's5', suit: CardSuit.spade, rank: CardRank.five);
      const s6 = PlayingCard(id: 's6', suit: CardSuit.spade, rank: CardRank.six);
      const p = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [s4, s5, s6],
        hand: [s4, s5, s6],
        stood: true,
        blessings: [
          OwnedBlessing(id: BlessingId.lianYin),
          OwnedBlessing(id: BlessingId.zhaoShiAiDao),
        ],
      );

      final settled = BlessingEffects.onSettlePlayer(p, rt);
      expect(settled.basePoints, 15);
      // Settled hand preserves the original scored hand ranks
      expect(settled.settledHand.map((c) => c.rank).toList(), [
        CardRank.four,
        CardRank.five,
        CardRank.six,
      ]);
      // Permanent deck received both mutations (1 face card from 联姻 + remaining number cards -1 from 昭示哀悼)
      expect(settled.player.permanentDeck.where((c) => c.isFaceCard).length, 1);
      final remainingNumbers = settled.player.permanentDeck
          .where((c) => c.isNumberCard)
          .map((c) => c.effectiveValue)
          .toList();
      expect(remainingNumbers.length, 2);
      expect(remainingNumbers.every((v) => v <= 5), isTrue);
    });

    test('GameEngine records detailed public battleLog and MatchLogExporter formats snapshot + timeline', () {
      final engine = GameEngine(seed: 42);
      // Reveal all 4 initial draws
      for (int i = 0; i < 4; i++) {
        engine.dispatch(const AdvanceStepRevealAction());
      }
      expect(engine.state.phase, GamePhase.stepDecision);
      // Stand everyone to reach settlement
      for (final p in engine.state.players) {
        engine.dispatch(StandAction(playerId: p.id));
      }

      final logs = engine.state.battleLog;
      expect(logs.any((l) => l.contains('抽牌')), isTrue);
      expect(logs.any((l) => l.contains('选择停牌')), isTrue);

      final exported = MatchLogExporter.buildDetailedLog(
        engine.state,
        localPlayerId: 'human',
        appVersion: 'v0.2.0+2',
      );
      expect(exported, contains('=== 巫数乱斗：改 v0.2.0+2｜详细战局日志导出 ==='));
      expect(exported, contains('--- 当前 4 席状态快照 ---'));
      expect(exported, contains('(真人/本机)'));
      expect(exported, contains('点数:'));
      expect(exported, contains('本轮一次性标记:'));
      expect(exported, contains('牌库('));
      expect(exported, contains('--- 战局时间线日志'));
      expect(exported, contains('抽牌'));
      expect(exported, contains('选择停牌'));
    });
  });
}
