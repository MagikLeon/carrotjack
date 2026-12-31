import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:carrotjack/engine/ai/ai_strategy.dart';
import 'package:carrotjack/engine/catalog/blessing_catalog.dart';
import 'package:carrotjack/engine/catalog/round_modifier_catalog.dart';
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
import 'package:carrotjack/engine/rules/blessing_effects.dart';
import 'package:carrotjack/engine/rules/ember_rules.dart';
import 'package:carrotjack/engine/rules/match_log_exporter.dart';
import 'package:carrotjack/engine/rules/points_standings.dart';
import 'package:carrotjack/engine/rules/round_modifier_scheduler.dart';
import 'package:carrotjack/engine/rules/score_calculator.dart';
import 'package:carrotjack/engine/rules/shop_generator.dart';
import 'package:carrotjack/engine/serialization/engine_json.dart';

void main() {
  group('Catalog & ScoreCalculator', () {
    test('Catalog contains 55 official + 10 expanded (65 total) blessings with pooled queries', () {
      expect(BlessingCatalog.all.length, 65);
      expect(BlessingCatalog.officialBlessings.length, 55);
      expect(BlessingCatalog.expandedBlessings.length, 10);
      expect(BlessingCatalog.forMode(CardPoolMode.classic).length, 55);
      expect(BlessingCatalog.forMode(CardPoolMode.reverie).length, 65);

      // Legacy getters default to official/classic (51 normal + 4 extra)
      expect(BlessingCatalog.normalBlessings.length, 51);
      expect(BlessingCatalog.extraBlessings.length, 4);
      expect(
        BlessingCatalog.normalBlessingsFor(CardPoolMode.classic).length,
        51,
      );
      expect(BlessingCatalog.extraBlessingsFor(CardPoolMode.classic).length, 4);

      // Reverie mode exposes 53 normal + 12 extra
      expect(
        BlessingCatalog.normalBlessingsFor(CardPoolMode.reverie).length,
        53,
      );
      expect(
        BlessingCatalog.extraBlessingsFor(CardPoolMode.reverie).length,
        12,
      );
      expect(BlessingCatalog.extraBlessings.map((b) => b.id).toSet(), {
        BlessingId.caiJun,
        BlessingId.mingJie,
        BlessingId.guZhuYiZhi,
        BlessingId.xiaoFeiZhuYi,
      });
      expect(
        BlessingCatalog.extraBlessingsFor(CardPoolMode.reverie)
            .map((b) => b.id)
            .toSet(),
        {
          BlessingId.caiJun,
          BlessingId.mingJie,
          BlessingId.guZhuYiZhi,
          BlessingId.xiaoFeiZhuYi,
          BlessingId.qiDeJianYue,
          BlessingId.juXiangYueJie,
          BlessingId.wanHuaDieYing,
          BlessingId.guiYi,
          BlessingId.ceFeng,
          BlessingId.xieTongZuoZhan,
          BlessingId.juShaChengTa,
          BlessingId.jinBenWei,
        },
      );

      // Reverie expanded metadata & bidirectional mutual exclusion
      final gongMing = BlessingCatalog.byId(BlessingId.qiDeGongMing);
      expect(gongMing.isExpanded, isTrue);
      expect(gongMing.isSlotlessExtra, isFalse);
      expect(gongMing.isAwakeningExtra, isFalse);
      expect(gongMing.archetype, BlessingArchetype.seven);

      final zhengZhao = BlessingCatalog.byId(BlessingId.quanYuanZhengZhao);
      expect(zhengZhao.isExpanded, isTrue);
      expect(zhengZhao.isSlotlessExtra, isFalse);
      expect(zhengZhao.isAwakeningExtra, isFalse);
      expect(zhengZhao.archetype, BlessingArchetype.army);

      final jianYue = BlessingCatalog.byId(BlessingId.qiDeJianYue);
      expect(jianYue.isExpanded, isTrue);
      expect(jianYue.isSlotlessExtra, isTrue);
      expect(jianYue.isAwakeningExtra, isTrue);
      expect(jianYue.archetype, BlessingArchetype.extra);
      expect(jianYue.unlockArchetype, BlessingArchetype.seven);
      expect(jianYue.unlockMinCount, 2);
      expect(jianYue.mutuallyExclusiveWith, {BlessingId.caiJun});

      final juXiang = BlessingCatalog.byId(BlessingId.juXiangYueJie);
      expect(juXiang.isExpanded, isTrue);
      expect(juXiang.isSlotlessExtra, isTrue);
      expect(juXiang.isAwakeningExtra, isTrue);
      expect(juXiang.archetype, BlessingArchetype.extra);
      expect(juXiang.unlockArchetype, BlessingArchetype.heavyRisk);
      expect(juXiang.unlockMinCount, 2);
      expect(juXiang.mutuallyExclusiveWith, isEmpty);

      final wanHua = BlessingCatalog.byId(BlessingId.wanHuaDieYing);
      expect(wanHua.isExpanded, isTrue);
      expect(wanHua.isSlotlessExtra, isTrue);
      expect(wanHua.isAwakeningExtra, isTrue);
      expect(wanHua.archetype, BlessingArchetype.extra);
      expect(wanHua.unlockArchetype, BlessingArchetype.chromatic);
      expect(wanHua.unlockMinCount, 2);
      expect(wanHua.mutuallyExclusiveWith, {BlessingId.caiJun});

      final guiYi = BlessingCatalog.byId(BlessingId.guiYi);
      expect(guiYi.isExpanded, isTrue);
      expect(guiYi.isSlotlessExtra, isTrue);
      expect(guiYi.isAwakeningExtra, isTrue);
      expect(guiYi.requiresSuitChoice, isTrue);
      expect(guiYi.archetype, BlessingArchetype.extra);
      expect(guiYi.unlockArchetype, BlessingArchetype.suit);
      expect(guiYi.unlockMinCount, 2);
      expect(guiYi.mutuallyExclusiveWith, isEmpty);
      expect(guiYi.description, startsWith('附加祝福，不占用槽位。'));

      final ceFeng = BlessingCatalog.byId(BlessingId.ceFeng);
      expect(ceFeng.isExpanded, isTrue);
      expect(ceFeng.isSlotlessExtra, isTrue);
      expect(ceFeng.isAwakeningExtra, isTrue);
      expect(ceFeng.requiresSuitChoice, isFalse);
      expect(ceFeng.archetype, BlessingArchetype.extra);
      expect(ceFeng.unlockArchetype, BlessingArchetype.royal);
      expect(ceFeng.unlockMinCount, 2);
      expect(ceFeng.mutuallyExclusiveWith, isEmpty);
      expect(ceFeng.description, startsWith('附加祝福，不占用槽位。'));

      final xieTong = BlessingCatalog.byId(BlessingId.xieTongZuoZhan);
      expect(xieTong.isExpanded, isTrue);
      expect(xieTong.isSlotlessExtra, isTrue);
      expect(xieTong.isAwakeningExtra, isTrue);
      expect(xieTong.archetype, BlessingArchetype.extra);
      expect(xieTong.unlockArchetype, BlessingArchetype.army);
      expect(xieTong.unlockMinCount, 2);
      expect(xieTong.mutuallyExclusiveWith, isEmpty);
      expect(xieTong.description, startsWith('附加祝福，不占用槽位。'));

      final juSha = BlessingCatalog.byId(BlessingId.juShaChengTa);
      expect(juSha.isExpanded, isTrue);
      expect(juSha.isSlotlessExtra, isTrue);
      expect(juSha.isAwakeningExtra, isTrue);
      expect(juSha.archetype, BlessingArchetype.extra);
      expect(juSha.unlockArchetype, BlessingArchetype.general);
      expect(juSha.unlockMinCount, 2);
      expect(juSha.mutuallyExclusiveWith, {BlessingId.caiJun});
      expect(juSha.description, startsWith('附加祝福，不占用槽位。'));

      final jinBenWei = BlessingCatalog.byId(BlessingId.jinBenWei);
      expect(jinBenWei.isExpanded, isTrue);
      expect(jinBenWei.isSlotlessExtra, isTrue);
      expect(jinBenWei.isAwakeningExtra, isFalse);
      expect(jinBenWei.archetype, BlessingArchetype.extra);
      expect(jinBenWei.unlockArchetype, isNull);
      expect(jinBenWei.unlockMinCount, 0);
      expect(jinBenWei.mutuallyExclusiveWith, {BlessingId.guZhuYiZhi});
      expect(jinBenWei.description, startsWith('附加祝福，不占用槽位。'));

      final caiJun = BlessingCatalog.byId(BlessingId.caiJun);
      expect(caiJun.isExpanded, isFalse);
      expect(caiJun.mutuallyExclusiveWith, {
        BlessingId.qiDeJianYue,
        BlessingId.wanHuaDieYing,
        BlessingId.juShaChengTa,
      });

      final guZhu = BlessingCatalog.byId(BlessingId.guZhuYiZhi);
      expect(guZhu.isExpanded, isFalse);
      expect(guZhu.mutuallyExclusiveWith, {BlessingId.jinBenWei});

      // Bidirectional mutual exclusion invariant across entire catalog
      for (final def in BlessingCatalog.all) {
        for (final otherId in def.mutuallyExclusiveWith) {
          expect(
            BlessingCatalog.byId(otherId).mutuallyExclusiveWith,
            contains(def.id),
          );
        }
      }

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
    test(
      'Initial deal gives 4 players 10 unique cards each from 52-card deck',
      () {
        final engine = GameEngine(seed: 42);
        final s = engine.state;
        expect(s.players.length, 4);
        expect(s.roundNumber, 1);

        final allIds = <String>{};
        final allFaces = <String>{};
        for (final p in s.players) {
          expect(p.hp, 10);
          expect(p.gold, 3);
          expect(p.permanentDeck.length, 10);
          for (final c in p.permanentDeck) {
            allIds.add(c.id);
            allFaces.add('${c.suit.name}_${c.rank.name}');
          }
        }
        expect(allIds.length, 40);
        expect(allFaces.length, 40);
      },
    );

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
          s = engine.dispatch(
            const ProceedFromSettlementAction(playerId: 'human'),
          );
        } else {
          break;
        }
      }
      expect(s.phase, GamePhase.shop);
      final humanBefore = s.playerById('human');
      final origSlot1 = humanBefore.shopState!.slots[1];
      final origDiscount = humanBefore.shopState!.blessingDiscountActive;

      // Toggle lock on slot 1
      s = engine.dispatch(
        const ShopToggleLockAction(playerId: 'human', slotIndex: 1),
      );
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
      expect(
        s.playerById('human').lockedShopSlots.first.blessingId,
        origSlot1.blessingId,
      );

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
          s = engine.dispatch(
            const ProceedFromSettlementAction(playerId: 'human'),
          );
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
          blessingDiscountActive: s
              .playerById('human')
              .shopState!
              .blessingDiscountActive,
          normalDiscount: config.normalBlessingDiscountPrice,
          extraDiscount: config.extraBlessingDiscountPrice,
        );
        if (s.playerById('human').gold >= price) {
          s = engine.dispatch(
            const ShopBuySlotAction(playerId: 'human', slotIndex: 1),
          );
          expect(s.playerById('human').shopState!.slots[1].purchased, isTrue);
          expect(s.playerById('human').shopState!.slots[1].locked, isFalse);
          expect(s.playerById('human').lockedShopSlots, isEmpty);
        } else {
          // Toggle unlock clears lockedShopSlots
          s = engine.dispatch(
            const ShopToggleLockAction(playerId: 'human', slotIndex: 1),
          );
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
              .where(
                (s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing,
              )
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
        initialGold: 5,
        ownedArchetypeWeightMultiplier: 1.75,
        ownedArchetypeStackBonus: 0.25,
        archetypeBoostExclusions: {
          BlessingArchetype.utility,
          BlessingArchetype.general,
        },
        cardPoolMode: CardPoolMode.reverie,
        awakeningExtraWeightMultiplier: 2.5,
      );
      final encoded = EngineJson.configToJson(customConfig);
      final decoded = EngineJson.configFromJson(encoded);
      expect(decoded.initialGold, 5);
      expect(decoded.ownedArchetypeWeightMultiplier, 1.75);
      expect(decoded.ownedArchetypeStackBonus, 0.25);
      expect(decoded.archetypeBoostExclusions, {
        BlessingArchetype.utility,
        BlessingArchetype.general,
      });
      expect(decoded.cardPoolMode, CardPoolMode.reverie);
      expect(decoded.awakeningExtraWeightMultiplier, 2.5);

      final fallback = EngineJson.configFromJson(const {});
      expect(fallback.initialGold, 3);
      expect(fallback.ownedArchetypeWeightMultiplier, 2.5);
      expect(fallback.ownedArchetypeStackBonus, 0.5);
      expect(fallback.archetypeBoostExclusions, {BlessingArchetype.utility});
      expect(fallback.cardPoolMode, CardPoolMode.classic);
      expect(fallback.awakeningExtraWeightMultiplier, 2.0);

      // 7. MatchRulesConfig round-trip, defaults, and toGameBalanceConfig()
      const customRules = MatchRulesConfig(
        aiDifficulty: AiDifficulty.hard,
        timerPreset: TurnTimerPreset.relaxed,
        animationSpeed: AnimationSpeed.fast,
        archetypeBoostPreset: ArchetypeBoostPreset.strong,
        cardPoolMode: CardPoolMode.reverie,
      );
      final decodedRules = MatchRulesConfig.fromJson(customRules.toJson());
      expect(decodedRules.aiDifficulty, AiDifficulty.hard);
      expect(decodedRules.timerPreset, TurnTimerPreset.relaxed);
      expect(decodedRules.animationSpeed, AnimationSpeed.fast);
      expect(decodedRules.archetypeBoostPreset, ArchetypeBoostPreset.strong);
      expect(decodedRules.cardPoolMode, CardPoolMode.reverie);
      final strongBalance = decodedRules.toGameBalanceConfig();
      expect(strongBalance.timerPreset, TurnTimerPreset.relaxed);
      expect(strongBalance.ownedArchetypeWeightMultiplier, 4.0);
      expect(strongBalance.ownedArchetypeStackBonus, 1.0);
      expect(strongBalance.cardPoolMode, CardPoolMode.reverie);

      final offBalance = const MatchRulesConfig(
        archetypeBoostPreset: ArchetypeBoostPreset.off,
      ).toGameBalanceConfig();
      expect(offBalance.ownedArchetypeWeightMultiplier, 1.0);
      expect(offBalance.ownedArchetypeStackBonus, 0.0);
      expect(offBalance.cardPoolMode, CardPoolMode.classic);

      final spBalance = MatchRulesConfig.singlePlayerDefault
          .toGameBalanceConfig();
      expect(spBalance.timerPreset, TurnTimerPreset.unlimited);
      expect(spBalance.ownedArchetypeWeightMultiplier, 2.5);
      expect(spBalance.ownedArchetypeStackBonus, 0.5);
      expect(spBalance.cardPoolMode, CardPoolMode.classic);

      final defaultRules = MatchRulesConfig.fromJson(const {});
      expect(defaultRules.aiDifficulty, AiDifficulty.normal);
      expect(defaultRules.timerPreset, TurnTimerPreset.standard);
      expect(defaultRules.animationSpeed, AnimationSpeed.normal);
      expect(defaultRules.archetypeBoostPreset, ArchetypeBoostPreset.standard);
      expect(defaultRules.cardPoolMode, CardPoolMode.classic);
      expect(defaultRules.matchFormat, MatchFormat.survival);
    });

    test('MatchFormat config, points helpers, and JSON codecs round-trip with safe legacy defaults', () {
      // 1. MatchFormat metadata & MatchRulesConfig serialization / fallback
      expect(MatchFormat.survival.shortLabel, '淘汰');
      expect(MatchFormat.survival.label, '生存淘汰');
      expect(MatchFormat.points.shortLabel, '积分');
      expect(MatchFormat.points.label, '定轮积分');

      const pointsRules = MatchRulesConfig(
        cardPoolMode: CardPoolMode.reverie,
        matchFormat: MatchFormat.points,
      );
      final copiedRules = pointsRules.copyWith(
        matchFormat: MatchFormat.survival,
      );
      expect(copiedRules.matchFormat, MatchFormat.survival);
      expect(copiedRules.cardPoolMode, CardPoolMode.reverie);

      final rulesJson = pointsRules.toJson();
      expect(rulesJson['matchFormat'], 'points');
      final decodedRules = MatchRulesConfig.fromJson(rulesJson);
      expect(decodedRules.matchFormat, MatchFormat.points);
      expect(decodedRules.cardPoolMode, CardPoolMode.reverie);

      // Missing or unknown matchFormat safely falls back to MatchFormat.survival
      expect(
        MatchRulesConfig.fromJson(const {}).matchFormat,
        MatchFormat.survival,
      );
      expect(
        MatchRulesConfig.fromJson(const {'matchFormat': 'unknown_mode'})
            .matchFormat,
        MatchFormat.survival,
      );

      // 2. GameBalanceConfig points helpers
      final pointsConfig = pointsRules.toGameBalanceConfig();
      expect(pointsConfig.matchFormat, MatchFormat.points);
      expect(pointsConfig.isPointsFormat, isTrue);
      expect(pointsConfig.pointsMatchTotalRounds, 8);
      expect(pointsConfig.pointsByRank, const [4, 2, 1, 0]);
      expect(pointsConfig.pointsDoubleStartRound, 7);
      expect(pointsConfig.pointsHealMaxCarrotPerTrigger, 1);
      expect(pointsConfig.pointsHealOverflowGoldPerUnit, 3);

      expect(pointsConfig.isFinalDoubleRound(6), isFalse);
      expect(pointsConfig.isFinalDoubleRound(7), isTrue);
      expect(pointsConfig.isFinalDoubleRound(8), isTrue);
      expect(pointsConfig.pointsMultiplierForRound(6), 1);
      expect(pointsConfig.pointsMultiplierForRound(7), 2);
      expect(pointsConfig.pointsMultiplierForRound(8), 2);

      // Normal rounds 1..6: +4 / +2 / +1 / 0; busted always 0; out-of-bounds 0
      expect(pointsConfig.pointsForRank(1, busted: false, roundNumber: 1), 4);
      expect(pointsConfig.pointsForRank(2, busted: false, roundNumber: 6), 2);
      expect(pointsConfig.pointsForRank(3, busted: false, roundNumber: 3), 1);
      expect(pointsConfig.pointsForRank(4, busted: false, roundNumber: 4), 0);
      expect(pointsConfig.pointsForRank(0, busted: false, roundNumber: 1), 0);
      expect(pointsConfig.pointsForRank(5, busted: false, roundNumber: 1), 0);
      expect(pointsConfig.pointsForRank(1, busted: true, roundNumber: 1), 0);
      expect(pointsConfig.pointsForRank(2, busted: true, roundNumber: 7), 0);

      // Final double rounds 7..8: +8 / +4 / +2 / 0; busted still 0
      expect(pointsConfig.pointsForRank(1, busted: false, roundNumber: 7), 8);
      expect(pointsConfig.pointsForRank(2, busted: false, roundNumber: 7), 4);
      expect(pointsConfig.pointsForRank(3, busted: false, roundNumber: 8), 2);
      expect(pointsConfig.pointsForRank(4, busted: false, roundNumber: 8), 0);
      expect(pointsConfig.pointsForRank(1, busted: true, roundNumber: 8), 0);

      // Survival mode does not double
      expect(GameBalanceConfig.standard.isPointsFormat, isFalse);
      expect(GameBalanceConfig.standard.isFinalDoubleRound(7), isFalse);
      expect(GameBalanceConfig.standard.pointsMultiplierForRound(8), 1);

      // 3. EngineJson.configToJson / configFromJson round-trip & legacy fallback
      const customPointsConfig = GameBalanceConfig(
        matchFormat: MatchFormat.points,
        pointsMatchTotalRounds: 10,
        pointsByRank: [5, 3, 1, 0],
        pointsDoubleStartRound: 9,
        pointsHealMaxCarrotPerTrigger: 2,
        pointsHealOverflowGoldPerUnit: 4,
      );
      final decodedConfig = EngineJson.configFromJson(
        EngineJson.configToJson(customPointsConfig),
      );
      expect(decodedConfig.matchFormat, MatchFormat.points);
      expect(decodedConfig.pointsMatchTotalRounds, 10);
      expect(decodedConfig.pointsByRank, const [5, 3, 1, 0]);
      expect(decodedConfig.pointsDoubleStartRound, 9);
      expect(decodedConfig.pointsHealMaxCarrotPerTrigger, 2);
      expect(decodedConfig.pointsHealOverflowGoldPerUnit, 4);

      final legacyConfig = EngineJson.configFromJson(const {});
      expect(legacyConfig.matchFormat, MatchFormat.survival);
      expect(legacyConfig.pointsMatchTotalRounds, 8);
      expect(legacyConfig.pointsByRank, const [4, 2, 1, 0]);
      expect(legacyConfig.pointsDoubleStartRound, 7);
      expect(legacyConfig.pointsHealMaxCarrotPerTrigger, 1);
      expect(legacyConfig.pointsHealOverflowGoldPerUnit, 3);

      // 4. PlayerState & PlayerRoundResult new points fields round-trip & legacy fallback
      const pointsPlayer = PlayerState(
        id: 'p_pts',
        name: '积分测试',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 5,
        permanentDeck: [],
        blessings: [],
        bestRoundPoints: 21,
        carrotPoints: 14,
        roundWinCount: 3,
        bustCount: 1,
        roundBonusCarrotPoints: 1,
      );
      final playerJson = EngineJson.playerToJson(pointsPlayer);
      final decodedPlayer = EngineJson.playerFromJson(playerJson);
      expect(decodedPlayer.carrotPoints, 14);
      expect(decodedPlayer.roundWinCount, 3);
      expect(decodedPlayer.bustCount, 1);
      expect(decodedPlayer.roundBonusCarrotPoints, 1);
      expect(decodedPlayer.bestRoundPoints, 21);

      final legacyPlayerJson = Map<String, dynamic>.from(playerJson)
        ..remove('carrotPoints')
        ..remove('roundWinCount')
        ..remove('bustCount')
        ..remove('roundBonusCarrotPoints');
      final decodedLegacyPlayer = EngineJson.playerFromJson(legacyPlayerJson);
      expect(decodedLegacyPlayer.carrotPoints, 0);
      expect(decodedLegacyPlayer.roundWinCount, 0);
      expect(decodedLegacyPlayer.bustCount, 0);
      expect(decodedLegacyPlayer.roundBonusCarrotPoints, 0);

      const roundResult = PlayerRoundResult(
        playerId: 'p_pts',
        playerName: '积分测试',
        rank: 1,
        busted: false,
        basePoints: 21,
        extraPoints: 0,
        finalPoints: 21,
        pointLimit: 21,
        hpDelta: 0,
        goldDelta: 6,
        hpAfter: 10,
        pointsDelta: 5,
        rankPointsDelta: 4,
        bonusPointsDelta: 1,
        pointsAfter: 14,
        handSnapshot: [],
        notes: ['名次+4', '祝福+1'],
      );
      final resultJson = EngineJson.playerRoundResultToJson(roundResult);
      final decodedResult = EngineJson.playerRoundResultFromJson(resultJson);
      expect(decodedResult.pointsDelta, 5);
      expect(decodedResult.rankPointsDelta, 4);
      expect(decodedResult.bonusPointsDelta, 1);
      expect(decodedResult.pointsAfter, 14);

      final legacyResultJson = Map<String, dynamic>.from(resultJson)
        ..remove('pointsDelta')
        ..remove('rankPointsDelta')
        ..remove('bonusPointsDelta')
        ..remove('pointsAfter');
      final decodedLegacyResult = EngineJson.playerRoundResultFromJson(
        legacyResultJson,
      );
      expect(decodedLegacyResult.pointsDelta, 0);
      expect(decodedLegacyResult.rankPointsDelta, 0);
      expect(decodedLegacyResult.bonusPointsDelta, 0);
      expect(decodedLegacyResult.pointsAfter, 0);
    });

    test('Classic mode shop has zero expanded leaks across normal, extra, and locked slots', () {
      const classicConfig = GameBalanceConfig.standard;
      final rng = Random(2027);

      const basePlayer = PlayerState(
        id: 'human',
        name: 'Classic',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [],
      );

      // Normal pool rolls (including owned seven blessings) never leak expanded blessings
      final sevenNormalOwner = basePlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeYinLi),
        ],
      );
      for (int trial = 0; trial < 300; trial++) {
        final shop = ShopGenerator.generateShop(
          player: sevenNormalOwner,
          roundNumber: trial == 0 ? 1 : 2,
          config: classicConfig,
          rng: rng,
        );
        for (final slot in shop.slots) {
          if (slot.kind == ShopItemKind.blessing) {
            expect(
              BlessingCatalog.byId(slot.blessingId!).source,
              BlessingSource.official,
            );
          }
        }
      }

      // 4/4 full cap with >= 2 seven blessings still never leaks expanded extra blessings
      final fullSevenClassic = basePlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeYinLi),
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.zhongHun),
        ],
      );
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: fullSevenClassic,
          roundNumber: 4,
          config: classicConfig,
          rng: rng,
        );
        for (final slot in shop.slots) {
          if (slot.kind == ShopItemKind.blessing) {
            expect(
              BlessingCatalog.byId(slot.blessingId!).source,
              BlessingSource.official,
            );
          }
        }
      }

      // Locked expanded slots are automatically discarded in classic mode
      const invalidLockedNormal = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.blessing,
        basePrice: 6,
        purchased: false,
        locked: true,
        blessingId: BlessingId.qiDeGongMing,
      );
      const invalidLockedExtra = ShopSlot(
        slotIndex: 1,
        kind: ShopItemKind.blessing,
        basePrice: 10,
        purchased: false,
        locked: true,
        blessingId: BlessingId.qiDeJianYue,
        isExtraBlessing: true,
      );
      final cleanedClassic = ShopGenerator.generateShop(
        player: fullSevenClassic,
        roundNumber: 4,
        config: classicConfig,
        rng: rng,
        lockedSlots: const [invalidLockedNormal, invalidLockedExtra],
      );
      expect(cleanedClassic.slots.any((s) => s.locked), isFalse);
      expect(
        cleanedClassic.slots
            .where((s) => s.kind == ShopItemKind.blessing)
            .every(
              (s) =>
                  BlessingCatalog.byId(s.blessingId!).source ==
                  BlessingSource.official,
            ),
        isTrue,
      );
    });

    test('Reverie mode rolls 7的共鸣 in normal pool, gates 7的僭越 behind 4/4 + >=2 seven normals, and weights awakening ~2.0x', () {
      const reverieConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
      );
      final rng = Random(2028);

      // 1. Normal pool in reverie mode can roll 7的共鸣 & 全员征召
      const emptyPlayer = PlayerState(
        id: 'human',
        name: 'Reverie',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [],
      );
      int gongMingHits = 0;
      int zhengZhaoHits = 0;
      for (int trial = 0; trial < 300; trial++) {
        final shop = ShopGenerator.generateShop(
          player: emptyPlayer,
          roundNumber: 1,
          config: reverieConfig,
          rng: rng,
        );
        if (shop.slots.any((s) => s.blessingId == BlessingId.qiDeGongMing)) {
          gongMingHits++;
        }
        if (shop.slots.any(
          (s) => s.blessingId == BlessingId.quanYuanZhengZhao,
        )) {
          zhengZhaoHits++;
        }
      }
      expect(gongMingHits, greaterThan(0));
      expect(zhengZhaoHits, greaterThan(0));

      // 2. 4/4 normal cap with < 2 seven normal blessings NEVER rolls 7的僭越
      final oneSevenPlayer = emptyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.duoCheng),
        ],
      );
      for (int trial = 0; trial < 300; trial++) {
        final shop = ShopGenerator.generateShop(
          player: oneSevenPlayer,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shop.slots.any((s) => s.blessingId == BlessingId.qiDeJianYue),
          isFalse,
        );
      }

      // 3. 4/4 normal cap with >= 2 seven normal blessings rolls 7的僭越 at ~2.0x vs generic extras
      // Pool: 5 generic extras (4 official + 金本位, weight 1.0 each) + 7的僭越 (weight 2.0) => total 7.0
      // Expected: 7的僭越 = 2/7 (28.6%), each generic = 1/7 (14.3%), ratio ≈ 2.0x
      final twoSevenPlayer = emptyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeGongMing),
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.zhongHun),
        ],
      );
      final counts = <BlessingId, int>{};
      const trials = 6000;
      for (int trial = 0; trial < trials; trial++) {
        final shop = ShopGenerator.generateShop(
          player: twoSevenPlayer,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        final extras = shop.slots
            .where((s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing)
            .toList();
        expect(extras.length, 1);
        final id = extras.first.blessingId!;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      final awakeningCount = counts[BlessingId.qiDeJianYue] ?? 0;
      final genericTotal =
          (counts[BlessingId.caiJun] ?? 0) +
          (counts[BlessingId.mingJie] ?? 0) +
          (counts[BlessingId.guZhuYiZhi] ?? 0) +
          (counts[BlessingId.xiaoFeiZhuYi] ?? 0) +
          (counts[BlessingId.jinBenWei] ?? 0);
      final avgGenericCount = genericTotal / 5.0;
      expect(awakeningCount / trials, closeTo(2.0 / 7.0, 0.025));
      expect(awakeningCount / avgGenericCount, closeTo(2.0, 0.2));

      // 4. 巨像越界 gates behind >=2 heavyRisk normals, weights ~2.0x, and has zero mutual exclusions
      final oneHeavyPlayer = emptyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.kuoJun),
          OwnedBlessing(id: BlessingId.rongQiKuoZhang),
        ],
      );
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: oneHeavyPlayer,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shop.slots.any((s) => s.blessingId == BlessingId.juXiangYueJie),
          isFalse,
        );
      }

      final twoHeavyPlayer = emptyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.duoCheng),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.kuoJun),
        ],
      );
      int juXiangHits = 0;
      for (int trial = 0; trial < trials; trial++) {
        final shop = ShopGenerator.generateShop(
          player: twoHeavyPlayer,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        if (shop.slots.any((s) => s.blessingId == BlessingId.juXiangYueJie)) {
          juXiangHits++;
        }
      }
      expect(juXiangHits / trials, closeTo(2.0 / 7.0, 0.025));

      // 巨像越界 has no mutual exclusion (can roll even when owning both 裁军 and 命结)
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.juXiangYueJie, const [
          BlessingId.caiJun,
          BlessingId.mingJie,
          BlessingId.qiDeJianYue,
          BlessingId.wanHuaDieYing,
        ]),
        isFalse,
      );
      final heavyWithCaiJunAndMingJie = twoHeavyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.duoCheng),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.kuoJun),
          OwnedBlessing(id: BlessingId.caiJun),
          OwnedBlessing(id: BlessingId.mingJie),
        ],
      );
      int juXiangCoexistHits = 0;
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: heavyWithCaiJunAndMingJie,
          roundNumber: 5,
          config: reverieConfig,
          rng: rng,
        );
        if (shop.slots.any((s) => s.blessingId == BlessingId.juXiangYueJie)) {
          juXiangCoexistHits++;
        }
      }
      expect(juXiangCoexistHits, greaterThan(0));

      // 5. 万花叠影 gates behind >=2 chromatic normals and weights ~2.0x
      final oneChromaticPlayer = emptyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.huaCheYouXing),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.kuoJun),
          OwnedBlessing(id: BlessingId.rongQiKuoZhang),
        ],
      );
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: oneChromaticPlayer,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shop.slots.any((s) => s.blessingId == BlessingId.wanHuaDieYing),
          isFalse,
        );
      }

      final twoChromaticPlayer = emptyPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.huaCheYouXing),
          OwnedBlessing(id: BlessingId.feiSeZhiXing),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.kuoJun),
        ],
      );
      int wanHuaHits = 0;
      for (int trial = 0; trial < trials; trial++) {
        final shop = ShopGenerator.generateShop(
          player: twoChromaticPlayer,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        if (shop.slots.any((s) => s.blessingId == BlessingId.wanHuaDieYing)) {
          wanHuaHits++;
        }
      }
      expect(wanHuaHits / trials, closeTo(2.0 / 7.0, 0.025));
    });

    test('Bidirectional mutual exclusion guards shop rolling, cross-round locks, and _handleShopBuy', () {
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.qiDeJianYue, const [
          BlessingId.caiJun,
        ]),
        isTrue,
      );
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.caiJun, const [
          BlessingId.qiDeJianYue,
        ]),
        isTrue,
      );
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.qiDeJianYue, const [
          BlessingId.mingJie,
          BlessingId.qiDeJieFang,
        ]),
        isFalse,
      );

      const reverieConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
      );
      final rng = Random(2029);

      const baseFourWithSevens = [
        OwnedBlessing(id: BlessingId.qiDeJieFang),
        OwnedBlessing(id: BlessingId.qiDeYinLi),
        OwnedBlessing(id: BlessingId.shiFuZhe),
        OwnedBlessing(id: BlessingId.zhongHun),
      ];

      // 1. Owning 裁军 never rolls 7的僭越
      const playerWithCaiJun = PlayerState(
        id: 'human',
        name: 'CaiJunOwner',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [
          ...baseFourWithSevens,
          OwnedBlessing(id: BlessingId.caiJun),
        ],
      );
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: playerWithCaiJun,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shop.slots.any((s) => s.blessingId == BlessingId.qiDeJianYue),
          isFalse,
        );
      }

      // 2. Owning 7的僭越 never rolls 裁军
      const playerWithJianYue = PlayerState(
        id: 'human',
        name: 'JianYueOwner',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [
          ...baseFourWithSevens,
          OwnedBlessing(id: BlessingId.qiDeJianYue),
        ],
      );
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: playerWithJianYue,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shop.slots.any((s) => s.blessingId == BlessingId.caiJun),
          isFalse,
        );
      }

      // 3. Cross-round locked mutually-exclusive extra slot is discarded automatically
      const lockedJianYue = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.blessing,
        basePrice: 10,
        purchased: false,
        locked: true,
        blessingId: BlessingId.qiDeJianYue,
        isExtraBlessing: true,
      );
      const lockedCaiJun = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.blessing,
        basePrice: 10,
        purchased: false,
        locked: true,
        blessingId: BlessingId.caiJun,
        isExtraBlessing: true,
      );
      final shopDroppingJianYue = ShopGenerator.generateShop(
        player: playerWithCaiJun,
        roundNumber: 5,
        config: reverieConfig,
        rng: rng,
        lockedSlots: const [lockedJianYue],
      );
      expect(
        shopDroppingJianYue.slots.any(
          (s) => s.blessingId == BlessingId.qiDeJianYue,
        ),
        isFalse,
      );
      expect(shopDroppingJianYue.slots.any((s) => s.locked), isFalse);

      final shopDroppingCaiJun = ShopGenerator.generateShop(
        player: playerWithJianYue,
        roundNumber: 5,
        config: reverieConfig,
        rng: rng,
        lockedSlots: const [lockedCaiJun],
      );
      expect(
        shopDroppingCaiJun.slots.any((s) => s.blessingId == BlessingId.caiJun),
        isFalse,
      );
      expect(shopDroppingCaiJun.slots.any((s) => s.locked), isFalse);

      // 4. Two mutually-exclusive locked slots: second is discarded
      const secondLockedCaiJun = ShopSlot(
        slotIndex: 1,
        kind: ShopItemKind.blessing,
        basePrice: 10,
        purchased: false,
        locked: true,
        blessingId: BlessingId.caiJun,
        isExtraBlessing: true,
      );
      const cleanFourPlayer = PlayerState(
        id: 'human',
        name: 'CleanFour',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: baseFourWithSevens,
      );
      final conflictLocksShop = ShopGenerator.generateShop(
        player: cleanFourPlayer,
        roundNumber: 5,
        config: reverieConfig,
        rng: rng,
        lockedSlots: const [lockedJianYue, secondLockedCaiJun],
      );
      expect(conflictLocksShop.slots[0].locked, isTrue);
      expect(conflictLocksShop.slots[0].blessingId, BlessingId.qiDeJianYue);
      expect(conflictLocksShop.slots[1].locked, isFalse);
      expect(
        conflictLocksShop.slots.any((s) => s.blessingId == BlessingId.caiJun),
        isFalse,
      );

      // 5. _handleShopBuy blocks mutually-exclusive extra purchase in both directions
      // without deducting gold or consuming the first-purchase discount.
      GameState buildShopState({
        required PlayerState human,
        required ShopSlot slot0,
      }) {
        return GameState(
          config: reverieConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 4,
          stepNumber: 1,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.shop,
          players: [
            human.copyWith(
              shopState: ShopState(
                slots: [slot0],
                blessingDiscountActive: true,
                refreshesDone: 0,
                ready: false,
              ),
            ),
            const PlayerState(
              id: 'ai_1',
              name: 'AI1',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 10,
              permanentDeck: [],
              blessings: [],
            ),
            const PlayerState(
              id: 'ai_2',
              name: 'AI2',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 10,
              permanentDeck: [],
              blessings: [],
            ),
            const PlayerState(
              id: 'ai_3',
              name: 'AI3',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 10,
              permanentDeck: [],
              blessings: [],
            ),
          ],
        );
      }

      // Direction A: owns 裁军, attempts to buy 7的僭越
      final engineA = GameEngine.fromState(
        buildShopState(
          human: playerWithCaiJun.copyWith(gold: 20),
          slot0: const ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.qiDeJianYue,
            isExtraBlessing: true,
          ),
        ),
        seed: 1,
      );
      final afterA = engineA.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      final humanA = afterA.playerById('human');
      expect(humanA.gold, 20);
      expect(humanA.hasBlessing(BlessingId.qiDeJianYue), isFalse);
      expect(humanA.shopState!.blessingDiscountActive, isTrue);
      expect(humanA.shopState!.slots[0].purchased, isFalse);

      // Direction B: owns 7的僭越, attempts to buy 裁军
      final engineB = GameEngine.fromState(
        buildShopState(
          human: playerWithJianYue.copyWith(gold: 20),
          slot0: const ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.caiJun,
            isExtraBlessing: true,
          ),
        ),
        seed: 2,
      );
      final afterB = engineB.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      final humanB = afterB.playerById('human');
      expect(humanB.gold, 20);
      expect(humanB.hasBlessing(BlessingId.caiJun), isFalse);
      expect(humanB.shopState!.blessingDiscountActive, isTrue);
      expect(humanB.shopState!.slots[0].purchased, isFalse);

      // 6. 万花叠影 ↔ 裁军 bidirectional mutual exclusion (roll, locked-slot cleanup, _handleShopBuy)
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.wanHuaDieYing, const [
          BlessingId.caiJun,
        ]),
        isTrue,
      );
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.caiJun, const [
          BlessingId.wanHuaDieYing,
        ]),
        isTrue,
      );
      expect(
        ShopGenerator.hasMutualExclusion(BlessingId.wanHuaDieYing, const [
          BlessingId.mingJie,
          BlessingId.juXiangYueJie,
        ]),
        isFalse,
      );

      const baseFourWithChromatics = [
        OwnedBlessing(id: BlessingId.huaCheYouXing),
        OwnedBlessing(id: BlessingId.feiSeZhiXing),
        OwnedBlessing(id: BlessingId.zhongHun),
        OwnedBlessing(id: BlessingId.kuoJun),
      ];
      const chromaticWithCaiJun = PlayerState(
        id: 'human',
        name: 'ChromaticCaiJun',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [
          ...baseFourWithChromatics,
          OwnedBlessing(id: BlessingId.caiJun),
        ],
      );
      const chromaticWithWanHua = PlayerState(
        id: 'human',
        name: 'ChromaticWanHua',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [
          ...baseFourWithChromatics,
          OwnedBlessing(id: BlessingId.wanHuaDieYing),
        ],
      );

      for (int trial = 0; trial < 200; trial++) {
        final shopA = ShopGenerator.generateShop(
          player: chromaticWithCaiJun,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shopA.slots.any((s) => s.blessingId == BlessingId.wanHuaDieYing),
          isFalse,
        );
        final shopB = ShopGenerator.generateShop(
          player: chromaticWithWanHua,
          roundNumber: 4,
          config: reverieConfig,
          rng: rng,
        );
        expect(
          shopB.slots.any((s) => s.blessingId == BlessingId.caiJun),
          isFalse,
        );
      }

      const lockedWanHua = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.blessing,
        basePrice: 10,
        purchased: false,
        locked: true,
        blessingId: BlessingId.wanHuaDieYing,
        isExtraBlessing: true,
      );
      final dropWanHua = ShopGenerator.generateShop(
        player: chromaticWithCaiJun,
        roundNumber: 5,
        config: reverieConfig,
        rng: rng,
        lockedSlots: const [lockedWanHua],
      );
      expect(
        dropWanHua.slots.any((s) => s.blessingId == BlessingId.wanHuaDieYing),
        isFalse,
      );
      expect(dropWanHua.slots.any((s) => s.locked), isFalse);

      final dropCaiJunForWanHua = ShopGenerator.generateShop(
        player: chromaticWithWanHua,
        roundNumber: 5,
        config: reverieConfig,
        rng: rng,
        lockedSlots: const [lockedCaiJun],
      );
      expect(
        dropCaiJunForWanHua.slots.any((s) => s.blessingId == BlessingId.caiJun),
        isFalse,
      );
      expect(dropCaiJunForWanHua.slots.any((s) => s.locked), isFalse);

      final engineWanHuaBlocked = GameEngine.fromState(
        buildShopState(
          human: chromaticWithCaiJun.copyWith(gold: 20),
          slot0: const ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.wanHuaDieYing,
            isExtraBlessing: true,
          ),
        ),
        seed: 3,
      );
      final afterWanHuaBlocked = engineWanHuaBlocked.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(afterWanHuaBlocked.playerById('human').gold, 20);
      expect(
        afterWanHuaBlocked
            .playerById('human')
            .hasBlessing(BlessingId.wanHuaDieYing),
        isFalse,
      );
      expect(
        afterWanHuaBlocked.playerById('human').shopState!.slots[0].purchased,
        isFalse,
      );

      final engineCaiJunBlocked = GameEngine.fromState(
        buildShopState(
          human: chromaticWithWanHua.copyWith(gold: 20),
          slot0: const ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.caiJun,
            isExtraBlessing: true,
          ),
        ),
        seed: 4,
      );
      final afterCaiJunBlocked = engineCaiJunBlocked.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(afterCaiJunBlocked.playerById('human').gold, 20);
      expect(
        afterCaiJunBlocked.playerById('human').hasBlessing(BlessingId.caiJun),
        isFalse,
      );
      expect(
        afterCaiJunBlocked.playerById('human').shopState!.slots[0].purchased,
        isFalse,
      );
    });

    test('ShopSlot freeCardPackActive pricing, ShopPackLoot, and new PlayerState/ShopState fields round-trip JSON', () {
      const cardPackSlot = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.cardPack,
        basePrice: 1,
        purchased: false,
        cardPackType: CardPackType.large,
      );
      const changePackSlot = ShopSlot(
        slotIndex: 1,
        kind: ShopItemKind.changePack,
        basePrice: 2,
        purchased: false,
        changePackType: ChangePackType.random,
      );
      const normalBlessingSlot = ShopSlot(
        slotIndex: 2,
        kind: ShopItemKind.blessing,
        basePrice: 6,
        purchased: false,
        blessingId: BlessingId.quanYuanZhengZhao,
      );

      expect(
        cardPackSlot.effectivePrice(
          blessingDiscountActive: false,
          normalDiscount: 3,
          extraDiscount: 6,
        ),
        1,
      );
      expect(
        cardPackSlot.effectivePrice(
          blessingDiscountActive: false,
          normalDiscount: 3,
          extraDiscount: 6,
          freeCardPackActive: true,
        ),
        0,
      );
      // ChangePack and Blessing slots ignore freeCardPackActive
      expect(
        changePackSlot.effectivePrice(
          blessingDiscountActive: true,
          normalDiscount: 3,
          extraDiscount: 6,
          freeCardPackActive: true,
        ),
        2,
      );
      expect(
        normalBlessingSlot.effectivePrice(
          blessingDiscountActive: true,
          normalDiscount: 3,
          extraDiscount: 6,
          freeCardPackActive: true,
        ),
        3,
      );

      const loot = ShopPackLoot(
        id: 'loot_1',
        packType: CardPackType.enchanted,
        cards: [
          PlayingCard(
            id: 'c_1',
            suit: CardSuit.heart,
            rank: CardRank.ten,
            enchantment: CardEnchantment.multicolor,
          ),
          PlayingCard(
            id: 'c_2',
            suit: CardSuit.spade,
            rank: CardRank.eight,
            enchantment: CardEnchantment.retrospect,
          ),
          PlayingCard(
            id: 'c_3',
            suit: CardSuit.club,
            rank: CardRank.ace,
            enchantment: CardEnchantment.gold,
          ),
        ],
        doubledByKuoJun: true,
      );
      const shopWithLoot = ShopState(
        slots: [cardPackSlot, changePackSlot],
        blessingDiscountActive: false,
        refreshesDone: 1,
        ready: false,
        lastPackLoot: loot,
      );
      expect(shopWithLoot.lastPackLoot?.id, 'loot_1');
      expect(
        shopWithLoot.copyWith(clearLastPackLoot: true).lastPackLoot,
        isNull,
      );

      final shopDecoded = EngineJson.shopStateFromJson(
        EngineJson.shopStateToJson(shopWithLoot),
      );
      expect(shopDecoded.lastPackLoot, isNotNull);
      expect(shopDecoded.lastPackLoot!.id, 'loot_1');
      expect(shopDecoded.lastPackLoot!.packType, CardPackType.enchanted);
      expect(shopDecoded.lastPackLoot!.doubledByKuoJun, isTrue);
      expect(shopDecoded.lastPackLoot!.cards.length, 3);
      expect(
        shopDecoded.lastPackLoot!.cards[0].enchantment,
        CardEnchantment.multicolor,
      );

      final legacyShopJson = EngineJson.shopStateToJson(shopWithLoot)
        ..remove('lastPackLoot');
      expect(EngineJson.shopStateFromJson(legacyShopJson).lastPackLoot, isNull);

      final player = PlayerState(
        id: 'p_p2',
        name: '狂想二期',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 5,
        permanentDeck: const [],
        blessings: const [
          OwnedBlessing(id: BlessingId.quanYuanZhengZhao),
          OwnedBlessing(id: BlessingId.juXiangYueJie),
          OwnedBlessing(id: BlessingId.wanHuaDieYing),
        ],
        colossusOverstepTriggeredThisRound: true,
        freeAllPacksUsedThisShop: 2,
        shopState: shopWithLoot,
      );
      final playerJson = EngineJson.playerToJson(player);
      final decodedPlayer = EngineJson.playerFromJson(playerJson);
      expect(decodedPlayer.colossusOverstepTriggeredThisRound, isTrue);
      expect(decodedPlayer.freeAllPacksUsedThisShop, 2);
      expect(
        decodedPlayer.remainingFreeAllPacks(GameBalanceConfig.standard),
        0,
      );
      expect(decodedPlayer.shopState?.lastPackLoot?.id, 'loot_1');
      expect(decodedPlayer.hasBlessing(BlessingId.quanYuanZhengZhao), isTrue);
      expect(decodedPlayer.hasBlessing(BlessingId.juXiangYueJie), isTrue);
      expect(decodedPlayer.hasBlessing(BlessingId.wanHuaDieYing), isTrue);

      final legacyPlayerJson = Map<String, dynamic>.from(playerJson)
        ..remove('colossusOverstepTriggeredThisRound')
        ..remove('freeAllPacksUsedThisShop');
      final decodedLegacy = EngineJson.playerFromJson(legacyPlayerJson);
      expect(decodedLegacy.colossusOverstepTriggeredThisRound, isFalse);
      expect(decodedLegacy.freeAllPacksUsedThisShop, 0);
      expect(
        decodedLegacy.remainingFreeAllPacks(GameBalanceConfig.standard),
        2,
      );

      // Legacy bool key compatibility: freeAllPackUsedThisShop true -> 1, false -> 0
      final legacyBoolTrueJson = Map<String, dynamic>.from(legacyPlayerJson)
        ..['freeAllPackUsedThisShop'] = true;
      final decodedLegacyBoolTrue = EngineJson.playerFromJson(
        legacyBoolTrueJson,
      );
      expect(decodedLegacyBoolTrue.freeAllPacksUsedThisShop, 1);
      expect(
        decodedLegacyBoolTrue.remainingFreeAllPacks(GameBalanceConfig.standard),
        1,
      );

      final legacyBoolFalseJson = Map<String, dynamic>.from(legacyPlayerJson)
        ..['freeAllPackUsedThisShop'] = false;
      expect(
        EngineJson.playerFromJson(legacyBoolFalseJson).freeAllPacksUsedThisShop,
        0,
      );

      // GameBalanceConfig quanYuanZhengZhaoFreePacksPerShop round-trip & default 2
      const customPackConfig = GameBalanceConfig(
        quanYuanZhengZhaoFreePacksPerShop: 3,
      );
      final configJson = EngineJson.configToJson(customPackConfig);
      expect(
        EngineJson.configFromJson(configJson).quanYuanZhengZhaoFreePacksPerShop,
        3,
      );
      final legacyConfigJson = Map<String, dynamic>.from(configJson)
        ..remove('quanYuanZhengZhaoFreePacksPerShop');
      expect(
        EngineJson.configFromJson(legacyConfigJson)
            .quanYuanZhengZhaoFreePacksPerShop,
        2,
      );
    });

    test('Manual shop refresh excludes prior unlocked normal blessings and safely falls back when candidates run out', () {
      // 1. Engine-level repeated manual refreshes never repeat previous unlocked normal blessings
      final engine = GameEngine(
        config: const GameBalanceConfig(initialGold: 60),
        seed: 505,
      );
      var s = engine.state;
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
          s = engine.dispatch(
            const ProceedFromSettlementAction(playerId: 'human'),
          );
        } else {
          break;
        }
      }
      expect(s.phase, GamePhase.shop);

      for (int r = 0; r < 15; r++) {
        final prevUnlocked = {
          for (final slot in s.playerById('human').shopState!.slots)
            if (!slot.locked &&
                !slot.purchased &&
                slot.kind == ShopItemKind.blessing &&
                slot.blessingId != null)
              slot.blessingId!,
        };
        expect(prevUnlocked.length, 3);

        s = engine.dispatch(const ShopRefreshAction(playerId: 'human'));
        final nextUnlocked = {
          for (final slot in s.playerById('human').shopState!.slots)
            if (!slot.locked &&
                !slot.purchased &&
                slot.kind == ShopItemKind.blessing &&
                slot.blessingId != null)
              slot.blessingId!,
        };
        expect(nextUnlocked.length, 3);
        expect(nextUnlocked.intersection(prevUnlocked), isEmpty);
      }

      // 2. Fallback when remaining unowned normal pool is smaller than slot count or fully excluded
      const highCapConfig = GameBalanceConfig(maxNormalBlessings: 55);
      final allClassicNormals = BlessingCatalog.normalBlessingsFor(
        CardPoolMode.classic,
      );
      final keptTwo = allClassicNormals.sublist(0, 2);
      final ownedRest = allClassicNormals
          .sublist(2)
          .map((b) => OwnedBlessing(id: b.id))
          .toList();
      final scarcePlayer = PlayerState(
        id: 'human',
        name: 'Scarce',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: const [],
        blessings: ownedRest,
      );
      final rng = Random(77);

      // Partial exclusion: non-excluded card appears first, then safely falls back to excluded card
      final partialShop = ShopGenerator.generateShop(
        player: scarcePlayer,
        roundNumber: 1,
        config: highCapConfig,
        rng: rng,
        excludeOnRefresh: {keptTwo[0].id},
      );
      expect(partialShop.slots[0].blessingId, keptTwo[1].id);
      expect(partialShop.slots[1].blessingId, keptTwo[0].id);
      expect(partialShop.slots[2].kind, isNot(ShopItemKind.blessing));

      // Full exclusion: safely falls back to all remaining candidates without throwing
      final fullExcludeShop = ShopGenerator.generateShop(
        player: scarcePlayer,
        roundNumber: 1,
        config: highCapConfig,
        rng: rng,
        excludeOnRefresh: {keptTwo[0].id, keptTwo[1].id},
      );
      final rolledIds = fullExcludeShop.slots
          .where((sl) => sl.kind == ShopItemKind.blessing)
          .map((sl) => sl.blessingId!)
          .toSet();
      expect(rolledIds, {keptTwo[0].id, keptTwo[1].id});

      // Single-archetype exhaustion: Step 1 skips archetype whose only card is excluded
      // while another archetype still has non-excluded cards, then falls back on slot 3.
      final oneSeven = BlessingCatalog.byId(BlessingId.qiDeJieFang);
      final twoRoyals = [
        BlessingCatalog.byId(BlessingId.baoJun),
        BlessingCatalog.byId(BlessingId.lieWang),
      ];
      final keepSet = {oneSeven.id, twoRoyals[0].id, twoRoyals[1].id};
      final archExhaustPlayer = scarcePlayer.copyWith(
        blessings: allClassicNormals
            .where((b) => !keepSet.contains(b.id))
            .map((b) => OwnedBlessing(id: b.id))
            .toList(),
      );
      for (int trial = 0; trial < 20; trial++) {
        final shop = ShopGenerator.generateShop(
          player: archExhaustPlayer,
          roundNumber: 1,
          config: highCapConfig,
          rng: rng,
          excludeOnRefresh: {oneSeven.id},
        );
        expect(
          {shop.slots[0].blessingId, shop.slots[1].blessingId},
          {twoRoyals[0].id, twoRoyals[1].id},
        );
        expect(shop.slots[2].blessingId, oneSeven.id);
      }
    });

    test('Locked shop blessings do not double-count shopSeenBlessingCounts across refreshes or rounds', () {
      final engine = GameEngine(
        config: const GameBalanceConfig(initialGold: 40),
        seed: 321,
      );
      var s = engine.state;

      void advanceToShop() {
        int guard = 0;
        while (s.phase != GamePhase.shop && guard < 120) {
          guard++;
          if (s.phase == GamePhase.resolvingStep) {
            s = engine.dispatch(const AdvanceStepRevealAction());
          } else if (s.phase == GamePhase.stepDecision) {
            for (final p in s.alivePlayers) {
              if (!p.stood &&
                  !p.busted &&
                  p.stepDecision == StepDecision.none) {
                s = engine.dispatch(StandAction(playerId: p.id));
              }
            }
          } else if (s.phase == GamePhase.settlingEffects) {
            s = engine.dispatch(const AdvanceSettlementStepAction());
          } else if (s.phase == GamePhase.roundSettlement) {
            s = engine.dispatch(
              const ProceedFromSettlementAction(playerId: 'human'),
            );
          } else {
            break;
          }
        }
      }

      int totalSeen(PlayerState p) =>
          p.shopSeenBlessingCounts.values.fold(0, (a, b) => a + b);

      // Enter Round 1 shop: 3 newly generated normal blessings -> each recorded once
      advanceToShop();
      expect(s.phase, GamePhase.shop);
      var human = s.playerById('human');
      final round1Slots = human.shopState!.slots;
      expect(round1Slots.length, 3);
      expect(totalSeen(human), 3);
      for (final slot in round1Slots) {
        expect(human.shopSeenBlessingCounts[slot.blessingId!], 1);
      }

      // Lock slot 0 and refresh twice in Round 1
      final lockedId = round1Slots[0].blessingId!;
      s = engine.dispatch(
        const ShopToggleLockAction(playerId: 'human', slotIndex: 0),
      );
      for (int refreshIdx = 0; refreshIdx < 2; refreshIdx++) {
        final beforeCounts = Map<BlessingId, int>.from(
          s.playerById('human').shopSeenBlessingCounts,
        );
        final beforeSum = totalSeen(s.playerById('human'));

        s = engine.dispatch(const ShopRefreshAction(playerId: 'human'));
        human = s.playerById('human');

        expect(human.shopState!.slots[0].locked, isTrue);
        expect(human.shopState!.slots[0].blessingId, lockedId);
        // Locked blessing must NOT increment on refresh
        expect(human.shopSeenBlessingCounts[lockedId], 1);
        // Only the 2 newly generated unlocked blessings increment
        expect(totalSeen(human), beforeSum + 2);
        for (int i = 1; i < human.shopState!.slots.length; i++) {
          final id = human.shopState!.slots[i].blessingId!;
          expect(human.shopSeenBlessingCounts[id], (beforeCounts[id] ?? 0) + 1);
        }
      }

      // Advance to Round 2 shop while slot 0 remains locked
      final sumBeforeRound2 = totalSeen(s.playerById('human'));
      final countsBeforeRound2 = Map<BlessingId, int>.from(
        s.playerById('human').shopSeenBlessingCounts,
      );
      for (final p in s.alivePlayers) {
        s = engine.dispatch(ShopReadyAction(playerId: p.id));
      }
      expect(s.roundNumber, 2);
      advanceToShop();
      expect(s.phase, GamePhase.shop);

      human = s.playerById('human');
      expect(human.shopState!.slots[0].locked, isTrue);
      expect(human.shopState!.slots[0].blessingId, lockedId);
      // Locked blessing carried across rounds must STILL stay at 1
      expect(human.shopSeenBlessingCounts[lockedId], 1);

      final newlyGeneratedRound2Blessings = human.shopState!.slots
          .where(
            (sl) =>
                !sl.locked &&
                sl.kind == ShopItemKind.blessing &&
                sl.blessingId != null,
          )
          .map((sl) => sl.blessingId!)
          .toList();
      expect(
        totalSeen(human),
        sumBeforeRound2 + newlyGeneratedRound2Blessings.length,
      );
      for (final id in newlyGeneratedRound2Blessings) {
        expect(
          human.shopSeenBlessingCounts[id],
          (countsBeforeRound2[id] ?? 0) + 1,
        );
      }
    });

    test('Two-step normal sampling conserves Step 1 archetype probability, applies 0.15x intra-archetype decay, and auto-resets once all seen', () {
      // Player owns 2 classic seven blessings -> 4 seven blessings remain (each weight 3.0 -> sum 12.0),
      // 45 non-seven blessings remain (each weight 1.0 -> sum 45.0), total = 57.0.
      // Expected slot-0 seven probability = 12 / 57 ≈ 0.2105.
      const remainingSevens = [
        BlessingId.qiDeZhiZhuo,
        BlessingId.qiDeZengWu,
        BlessingId.qiDeWanGe,
        BlessingId.qiDePengZhang,
      ];
      const baseSevenPlayer = PlayerState(
        id: 'human',
        name: 'SevenBuilder',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeYinLi),
        ],
      );

      Map<BlessingId, int> sampleSlot0({
        required PlayerState player,
        Set<BlessingId> excludeOnRefresh = const {},
        int trials = 6000,
        int seed = 2029,
      }) {
        final rng = Random(seed);
        final hits = <BlessingId, int>{};
        for (int i = 0; i < trials; i++) {
          final shop = ShopGenerator.generateShop(
            player: player,
            roundNumber: 1,
            config: GameBalanceConfig.standard,
            rng: rng,
            excludeOnRefresh: excludeOnRefresh,
          );
          final id = shop.slots.first.blessingId!;
          hits[id] = (hits[id] ?? 0) + 1;
        }
        return hits;
      }

      const expectedSevenRate = 12.0 / 57.0;
      const trials = 6000;

      // 1. Seen counts skew intra-archetype weights by 0.15x while keeping Step 1 seven rate invariant
      final skewedPlayer = baseSevenPlayer.copyWith(
        shopSeenBlessingCounts: const {
          BlessingId.qiDeZhiZhuo: 1,
          BlessingId.qiDeZengWu: 1,
          BlessingId.qiDeWanGe: 1,
        },
      );
      final skewedHits = sampleSlot0(player: skewedPlayer, seed: 2030);
      final skewedSevenTotal = remainingSevens.fold<int>(
        0,
        (sum, id) => sum + (skewedHits[id] ?? 0),
      );
      expect(skewedSevenTotal / trials, closeTo(expectedSevenRate, 0.02));

      // Within seven: unseen qiDePengZhang weight = 1.0, each of 3 seen=1 cards = 0.15 -> 1.0 / 1.45 ≈ 68.97%
      final unseenHits = skewedHits[BlessingId.qiDePengZhang] ?? 0;
      final avgSeenHits =
          ((skewedHits[BlessingId.qiDeZhiZhuo] ?? 0) +
              (skewedHits[BlessingId.qiDeZengWu] ?? 0) +
              (skewedHits[BlessingId.qiDeWanGe] ?? 0)) /
          3.0;
      expect(
        unseenHits / skewedSevenTotal,
        closeTo(1.0 / (1.0 + 3 * kIntraArchetypeSeenWeightDecay), 0.035),
      );
      expect(
        unseenHits / avgSeenHits,
        closeTo(1.0 / kIntraArchetypeSeenWeightDecay, 1.5),
      );

      // 2. Refresh exclusion removes excluded cards from Step 2 WITHOUT weakening Step 1 seven rate
      final excludedHits = sampleSlot0(
        player: baseSevenPlayer,
        excludeOnRefresh: const {BlessingId.qiDeZhiZhuo, BlessingId.qiDeZengWu},
        seed: 2031,
      );
      expect(excludedHits[BlessingId.qiDeZhiZhuo] ?? 0, 0);
      expect(excludedHits[BlessingId.qiDeZengWu] ?? 0, 0);
      final excludedSevenTotal = remainingSevens.fold<int>(
        0,
        (sum, id) => sum + (excludedHits[id] ?? 0),
      );
      expect(excludedSevenTotal / trials, closeTo(expectedSevenRate, 0.02));

      // 3. Auto-reset: once all 4 remaining seven blessings have been seen equally, delta == 0 -> uniform 25% each
      final allSeenPlayer = baseSevenPlayer.copyWith(
        shopSeenBlessingCounts: const {
          BlessingId.qiDeZhiZhuo: 2,
          BlessingId.qiDeZengWu: 2,
          BlessingId.qiDeWanGe: 2,
          BlessingId.qiDePengZhang: 2,
        },
      );
      final allSeenHits = sampleSlot0(player: allSeenPlayer, seed: 2032);
      final allSeenSevenTotal = remainingSevens.fold<int>(
        0,
        (sum, id) => sum + (allSeenHits[id] ?? 0),
      );
      expect(allSeenSevenTotal / trials, closeTo(expectedSevenRate, 0.02));
      for (final id in remainingSevens) {
        expect((allSeenHits[id] ?? 0) / allSeenSevenTotal, closeTo(0.25, 0.04));
      }
    });

    test('Full-cap extra blessing pool applies refresh exclusion with safe fallback and 0.15x seen decay', () {
      const reverieConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
      );
      const fullTwoSevenPlayer = PlayerState(
        id: 'human',
        name: 'ExtraTester',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 50,
        permanentDeck: [],
        blessings: [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeGongMing),
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.zhongHun),
        ],
      );
      final rng = Random(2040);

      // 1. Refresh exclusion prevents repeating excluded extra blessings
      for (int trial = 0; trial < 200; trial++) {
        final shop = ShopGenerator.generateShop(
          player: fullTwoSevenPlayer,
          roundNumber: 5,
          config: reverieConfig,
          rng: rng,
          excludeOnRefresh: const {BlessingId.caiJun, BlessingId.qiDeJianYue},
        );
        final extraSlot = shop.slots.firstWhere(
          (s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing,
        );
        expect(extraSlot.blessingId, isNot(BlessingId.caiJun));
        expect(extraSlot.blessingId, isNot(BlessingId.qiDeJianYue));
      }

      // 2. Fallback when the only remaining unowned extra blessing is in excludeOnRefresh
      final oneExtraLeftPlayer = fullTwoSevenPlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.duoCheng),
          OwnedBlessing(id: BlessingId.caiJun),
          OwnedBlessing(id: BlessingId.mingJie),
          OwnedBlessing(id: BlessingId.guZhuYiZhi),
        ],
      );
      final fallbackExtraShop = ShopGenerator.generateShop(
        player: oneExtraLeftPlayer,
        roundNumber: 5,
        config: GameBalanceConfig.standard,
        rng: rng,
        excludeOnRefresh: const {BlessingId.xiaoFeiZhuYi},
      );
      final fallbackExtraSlot = fallbackExtraShop.slots.firstWhere(
        (s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing,
      );
      expect(fallbackExtraSlot.blessingId, BlessingId.xiaoFeiZhuYi);

      // 3. Soft 0.15x decay on seen extra blessings (preserving awakening 2.0x base weight)
      // Weights: qiDeJianYue = 2.0 * 0.15 = 0.30, caiJun = 1.0 * 0.15 = 0.15,
      //          mingJie / guZhuYiZhi / xiaoFeiZhuYi / jinBenWei = 1.0 each => total = 4.45.
      final seenExtraPlayer = fullTwoSevenPlayer.copyWith(
        shopSeenBlessingCounts: const {
          BlessingId.qiDeJianYue: 1,
          BlessingId.caiJun: 1,
        },
      );
      const trials = 6000;
      final counts = <BlessingId, int>{};
      for (int trial = 0; trial < trials; trial++) {
        final shop = ShopGenerator.generateShop(
          player: seenExtraPlayer,
          roundNumber: 5,
          config: reverieConfig,
          rng: rng,
        );
        final id = shop.slots
            .firstWhere(
              (s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing,
            )
            .blessingId!;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      const totalWeight =
          2.0 * kIntraArchetypeSeenWeightDecay +
          1.0 * kIntraArchetypeSeenWeightDecay +
          4.0;
      expect(
        (counts[BlessingId.qiDeJianYue] ?? 0) / trials,
        closeTo((2.0 * kIntraArchetypeSeenWeightDecay) / totalWeight, 0.02),
      );
      expect(
        (counts[BlessingId.caiJun] ?? 0) / trials,
        closeTo(kIntraArchetypeSeenWeightDecay / totalWeight, 0.015),
      );
      final unseenGenericCount =
          (counts[BlessingId.mingJie] ?? 0) +
          (counts[BlessingId.guZhuYiZhi] ?? 0) +
          (counts[BlessingId.xiaoFeiZhuYi] ?? 0) +
          (counts[BlessingId.jinBenWei] ?? 0);
      expect(unseenGenericCount / trials, closeTo(4.0 / totalWeight, 0.02));

      // 4. Auto-reset when all eligible extra blessings have been seen equally
      final allSeenExtraPlayer = fullTwoSevenPlayer.copyWith(
        shopSeenBlessingCounts: const {
          BlessingId.caiJun: 2,
          BlessingId.mingJie: 2,
          BlessingId.guZhuYiZhi: 2,
          BlessingId.xiaoFeiZhuYi: 2,
          BlessingId.jinBenWei: 2,
          BlessingId.qiDeJianYue: 2,
        },
      );
      int resetAwakeningHits = 0;
      for (int trial = 0; trial < trials; trial++) {
        final shop = ShopGenerator.generateShop(
          player: allSeenExtraPlayer,
          roundNumber: 5,
          config: reverieConfig,
          rng: rng,
        );
        final id = shop.slots
            .firstWhere(
              (s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing,
            )
            .blessingId!;
        if (id == BlessingId.qiDeJianYue) resetAwakeningHits++;
      }
      expect(resetAwakeningHits / trials, closeTo(2.0 / 7.0, 0.025));

      // 5. Engine-level refresh at 4/4 excludes previous unlocked extra blessing and tracks seen count
      final engine = GameEngine.fromState(
        GameState(
          config: reverieConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 5,
          stepNumber: 1,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.shop,
          players: [
            fullTwoSevenPlayer.copyWith(
              shopState: const ShopState(
                slots: [
                  ShopSlot(
                    slotIndex: 0,
                    kind: ShopItemKind.blessing,
                    basePrice: 10,
                    purchased: false,
                    blessingId: BlessingId.caiJun,
                    isExtraBlessing: true,
                  ),
                ],
                blessingDiscountActive: false,
                refreshesDone: 0,
                ready: false,
              ),
              shopSeenBlessingCounts: const {BlessingId.caiJun: 1},
            ),
            const PlayerState(
              id: 'ai_1',
              name: 'AI1',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 10,
              permanentDeck: [],
              blessings: [],
            ),
            const PlayerState(
              id: 'ai_2',
              name: 'AI2',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 10,
              permanentDeck: [],
              blessings: [],
            ),
            const PlayerState(
              id: 'ai_3',
              name: 'AI3',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 10,
              permanentDeck: [],
              blessings: [],
            ),
          ],
        ),
        seed: 2041,
      );
      final afterRefresh = engine.dispatch(
        const ShopRefreshAction(playerId: 'human'),
      );
      final refreshedHuman = afterRefresh.playerById('human');
      final refreshedExtraId = refreshedHuman.shopState!.slots
          .firstWhere(
            (s) => s.kind == ShopItemKind.blessing && s.isExtraBlessing,
          )
          .blessingId!;
      expect(refreshedExtraId, isNot(BlessingId.caiJun));
      expect(refreshedHuman.shopSeenBlessingCounts[BlessingId.caiJun], 1);
      expect(refreshedHuman.shopSeenBlessingCounts[refreshedExtraId], 1);
    });

    test('Raw bust probability calculates exact percentage from drawPile without blessings', () {
      const hand = [
        PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.three),
        PlayingCard(id: 'h2', suit: CardSuit.spade, rank: CardRank.four),
        PlayingCard(id: 'h3', suit: CardSuit.diamond, rank: CardRank.king),
      ]; // 17 points
      const drawPile = [
        PlayingCard(
          id: 'd1',
          suit: CardSuit.heart,
          rank: CardRank.ace,
        ), // 18 safe
        PlayingCard(
          id: 'd2',
          suit: CardSuit.heart,
          rank: CardRank.four,
        ), // 21 safe
        PlayingCard(
          id: 'd3',
          suit: CardSuit.heart,
          rank: CardRank.five,
        ), // 22 bust
        PlayingCard(
          id: 'd4',
          suit: CardSuit.heart,
          rank: CardRank.six,
        ), // 23 bust
        PlayingCard(
          id: 'd5',
          suit: CardSuit.heart,
          rank: CardRank.seven,
        ), // 24 bust
        PlayingCard(
          id: 'd6',
          suit: CardSuit.heart,
          rank: CardRank.eight,
        ), // 25 bust
        PlayingCard(
          id: 'd7',
          suit: CardSuit.heart,
          rank: CardRank.ten,
        ), // 27 bust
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
      const cardA = PlayingCard(
        id: 'c1',
        suit: CardSuit.heart,
        rank: CardRank.six,
      );
      const cardB = PlayingCard(
        id: 'c2',
        suit: CardSuit.spade,
        rank: CardRank.seven,
      );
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
      const c1 = PlayingCard(
        id: 'c1',
        suit: CardSuit.club,
        rank: CardRank.three,
      );
      const c2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.diamond,
        rank: CardRank.eight,
      );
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
      expect(
        engApply.state.players[0].permanentDeck.first.rank,
        CardRank.seven,
      );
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
      expect(s0.revealDrawQueue, [
        start,
        (start + 1) % 4,
        (start + 2) % 4,
        (start + 3) % 4,
      ]);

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

      engine.dispatch(
        DrawCardAction(playerId: engine.state.players[drawSeatA].id),
      );
      engine.dispatch(
        StandAction(playerId: engine.state.players[standSeatA].id),
      );
      engine.dispatch(
        DrawCardAction(playerId: engine.state.players[drawSeatB].id),
      );
      engine.dispatch(
        StandAction(playerId: engine.state.players[standSeatB].id),
      );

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

  group('Full 4-Player AI Match Simulations', () {
    test(
      'Simulates 10 complete matches to matchOver without errors or deadlocks',
      () {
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
                  if (!p.stood &&
                      !p.busted &&
                      p.stepDecision == StepDecision.none) {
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
                engine.dispatch(
                  const ProceedFromSettlementAction(playerId: 'human'),
                );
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
      },
    );

    test('Tracks per-player bestRoundPoints across non-busted settlements and leaves busted-only null', () {
      const cTen = PlayingCard(
        id: 'bt1',
        suit: CardSuit.spade,
        rank: CardRank.ten,
      );
      const cNine = PlayingCard(
        id: 'bt2',
        suit: CardSuit.heart,
        rank: CardRank.nine,
      );
      const cEight = PlayingCard(
        id: 'bt3',
        suit: CardSuit.club,
        rank: CardRank.eight,
      );
      const cKing = PlayingCard(
        id: 'bt4',
        suit: CardSuit.diamond,
        rank: CardRank.king,
      );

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
        expect(
          cfg.goldBonusForRound(round),
          expectedBonus,
          reason: 'round $round bonus',
        );
        expect(
          cfg.goldForRank(1, busted: false, roundNumber: round),
          6 + expectedBonus,
          reason: 'R$round #1',
        );
        expect(
          cfg.goldForRank(2, busted: false, roundNumber: round),
          5 + expectedBonus,
          reason: 'R$round #2',
        );
        expect(
          cfg.goldForRank(3, busted: false, roundNumber: round),
          4 + expectedBonus,
          reason: 'R$round #3',
        );
        expect(
          cfg.goldForRank(4, busted: false, roundNumber: round),
          4 + expectedBonus,
          reason: 'R$round #4',
        );
        expect(
          cfg.goldForRank(4, busted: true, roundNumber: round),
          3 + expectedBonus,
          reason: 'R$round busted',
        );
      }
    });

    test('Round settlement awards round-scaled gold for ranks and busted seats in rounds 5..8', () {
      const cTen = PlayingCard(
        id: 'rg1',
        suit: CardSuit.spade,
        rank: CardRank.ten,
      );
      const cNine = PlayingCard(
        id: 'rg2',
        suit: CardSuit.heart,
        rank: CardRank.nine,
      );
      const cEight = PlayingCard(
        id: 'rg3',
        suit: CardSuit.club,
        rank: CardRank.eight,
      );
      const cSeven = PlayingCard(
        id: 'rg4',
        suit: CardSuit.diamond,
        rank: CardRank.seven,
      );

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
        return GameEngine.fromState(
          state,
          seed: 7,
        ).dispatch(const AdvanceSettlementStepAction());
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
        r8.lastSettlement!.results
            .map((r) => '${r.playerId}:${r.goldDelta}')
            .toList(),
        ['human:10', 'ai_1:9', 'ai_2:8', 'ai_3:7'],
      );
    });
  });

  group('Detailed BattleLog & Exporter', () {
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
      expect(exported, contains('配置: 卡池 经典 (classic)'));
      expect(exported, contains('点数:'));
      expect(exported, contains('本轮一次性标记:'));
      expect(exported, contains('7的僭越=0/2'));
      expect(exported, contains('牌库('));
      expect(exported, contains('--- 战局时间线日志'));
      expect(exported, contains('抽牌'));
      expect(exported, contains('选择停牌'));
    });
  });

  group('AI Bust-Hook Risk Preview & Shop Anti-Synergy', () {
    GameState buildAiState({
      required PlayerState ai,
      AiDifficulty difficulty = AiDifficulty.normal,
      GamePhase phase = GamePhase.stepDecision,
      int stepNumber = 3,
    }) {
      return GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: difficulty,
        roundNumber: 3,
        stepNumber: stepNumber,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: phase,
        players: [ai],
      );
    }

    PlayerState makeAi({
      List<PlayingCard> hand = const [],
      List<PlayingCard> drawPile = const [],
      List<PlayingCard> permanentDeck = const [],
      List<PlayingCard> discardedThisRound = const [],
      List<OwnedBlessing> blessings = const [],
      int gold = 10,
      ShopState? shopState,
      List<PendingInteraction> pendingInteractions = const [],
    }) {
      return PlayerState(
        id: 'ai_1',
        name: '测试AI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: gold,
        permanentDeck: permanentDeck,
        drawPile: drawPile,
        hand: hand,
        discardedThisRound: discardedThisRound,
        blessings: blessings,
        shopState: shopState,
        pendingInteractions: pendingInteractions,
      );
    }

    test(
      'previewDrawOutcome mirrors Tier 1/2 bust chain and draw modifiers',
      () {
        const tenS = PlayingCard(
          id: 't1',
          suit: CardSuit.spade,
          rank: CardRank.ten,
        );
        const tenH = PlayingCard(
          id: 't2',
          suit: CardSuit.heart,
          rank: CardRank.ten,
        );
        const kingD = PlayingCard(
          id: 'k1',
          suit: CardSuit.diamond,
          rank: CardRank.king,
        );
        const twoC = PlayingCard(
          id: 'c2',
          suit: CardSuit.club,
          rank: CardRank.two,
        );
        const eightH = PlayingCard(
          id: 'h8',
          suit: CardSuit.heart,
          rank: CardRank.eight,
        );
        const multiFive = PlayingCard(
          id: 'm5',
          suit: CardSuit.spade,
          rank: CardRank.five,
          enchantment: CardEnchantment.multicolor,
        );

        // 暴君: 20 + 10 = 30 (overflow 9 >= 9 -> limit +10 = 31 -> savedByBaoJun)
        final baoJunAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [OwnedBlessing(id: BlessingId.baoJun)],
        );
        final baoJunRes = BlessingEffects.previewDrawOutcome(
          player: baoJunAi,
          card: kingD,
          defaultPointLimit: 21,
        );
        expect(baoJunRes.outcome, BustPreviewKind.savedByBaoJun);
        expect(baoJunRes.points, 30);
        expect(baoJunRes.pointLimit, 31);

        // 复生 + 7的挽歌 chain: 20 + 4 = 24 -> 复生 lifts limit to 23 (still 24 > 23)
        // -> 7的挽歌 saves and locks to 21!
        const fourS = PlayingCard(
          id: 's4',
          suit: CardSuit.spade,
          rank: CardRank.four,
        );
        final chainAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [
            OwnedBlessing(id: BlessingId.fuSheng),
            OwnedBlessing(id: BlessingId.qiDeWanGe),
          ],
        );
        final chainRes = BlessingEffects.previewDrawOutcome(
          player: chainAi,
          card: fourS,
          defaultPointLimit: 21,
        );
        expect(chainRes.outcome, BustPreviewKind.savedByQiDeWanGe);
        expect(chainRes.fuShengTriggered, isTrue);
        expect(chainRes.points, 21);

        // 换血 runs before 夺城: drawing 8 shifts to 7 first, so 夺城 (+4) does NOT fire
        final huanXueDuoChengAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [
            OwnedBlessing(id: BlessingId.huanXue),
            OwnedBlessing(id: BlessingId.duoCheng),
          ],
        );
        final hxdcRes = BlessingEffects.previewDrawOutcome(
          player: huanXueDuoChengAi,
          card: eightH,
          defaultPointLimit: 21,
        );
        expect(hxdcRes.isBusted, isTrue);
        expect(hxdcRes.points, 27);
        expect(hxdcRes.pointLimit, 21);

        // 绯色之形 + 黑色幽默 + 多彩牌 (+4 limit) + 双生子 new rank (+1 limit) = 26 limit
        final colorAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [
            OwnedBlessing(id: BlessingId.feiSeZhiXing),
            OwnedBlessing(id: BlessingId.heiSeYouMo),
            OwnedBlessing(id: BlessingId.shuangShengZi),
          ],
        );
        final colorRes = BlessingEffects.previewDrawOutcome(
          player: colorAi,
          card: multiFive,
          defaultPointLimit: 21,
        );
        expect(colorRes.outcome, BustPreviewKind.safe);
        expect(colorRes.points, 25);
        expect(colorRes.pointLimit, 26);

        // 复生 1~2pt overflow saved directly
        final fuShengAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [OwnedBlessing(id: BlessingId.fuSheng)],
        );
        final fuShengRes = BlessingEffects.previewDrawOutcome(
          player: fuShengAi,
          card: twoC,
          defaultPointLimit: 21,
        );
        expect(fuShengRes.outcome, BustPreviewKind.savedByFuSheng);
        expect(fuShengRes.points, 22);
        expect(fuShengRes.pointLimit, 23);
      },
    );

    test('Normal/Hard exploit 暴君, 复生 small overflow & 7的挽歌 while Easy stays conservative', () {
      const tenS = PlayingCard(
        id: 'h1',
        suit: CardSuit.spade,
        rank: CardRank.ten,
      );
      const tenH = PlayingCard(
        id: 'h2',
        suit: CardSuit.heart,
        rank: CardRank.ten,
      );
      const tenD = PlayingCard(
        id: 'd1',
        suit: CardSuit.diamond,
        rank: CardRank.ten,
      );
      const twoC = PlayingCard(
        id: 'd2',
        suit: CardSuit.club,
        rank: CardRank.two,
      );
      const threeS = PlayingCard(
        id: 'd3',
        suit: CardSuit.spade,
        rank: CardRank.three,
      );
      const nineS = PlayingCard(
        id: 'h3',
        suit: CardSuit.spade,
        rank: CardRank.nine,
      );

      // 1) 暴君 at 20/21 with all 10s in drawPile -> Normal/Hard draw, Easy stands
      final baoJunAi = makeAi(
        hand: const [tenS, tenH],
        drawPile: const [tenD, tenD, tenD],
        blessings: const [OwnedBlessing(id: BlessingId.baoJun)],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: baoJunAi, difficulty: AiDifficulty.normal),
          ai: baoJunAi,
          rng: Random(1),
        ),
        isA<DrawCardAction>(),
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: baoJunAi, difficulty: AiDifficulty.hard),
          ai: baoJunAi,
          rng: Random(1),
        ),
        isA<DrawCardAction>(),
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: baoJunAi, difficulty: AiDifficulty.easy),
          ai: baoJunAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );

      // 2) 复生 at 19/21 with 60% small-overflow (3 -> 22) and 40% bust (10 -> 29):
      // Hard takes the proactive 复生 farming EV; Normal stands (bustProb 0.40 > 0.35 near limit)
      final fuShengMixedAi = makeAi(
        hand: const [tenS, nineS],
        drawPile: const [threeS, threeS, threeS, tenD, tenD],
        blessings: const [OwnedBlessing(id: BlessingId.fuSheng)],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(
            ai: fuShengMixedAi,
            difficulty: AiDifficulty.hard,
          ),
          ai: fuShengMixedAi,
          rng: Random(1),
        ),
        isA<DrawCardAction>(),
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(
            ai: fuShengMixedAi,
            difficulty: AiDifficulty.normal,
          ),
          ai: fuShengMixedAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );

      // 3) 7的挽歌 at 19/21 with all 3s (19+3=22 <= 24 -> exact 21):
      // Normal/Hard draw (fixes old score <= 17 bug), Easy stands
      final wanGeAi = makeAi(
        hand: const [tenS, nineS],
        drawPile: const [threeS, twoC, threeS],
        blessings: const [OwnedBlessing(id: BlessingId.qiDeWanGe)],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: wanGeAi, difficulty: AiDifficulty.normal),
          ai: wanGeAi,
          rng: Random(1),
        ),
        isA<DrawCardAction>(),
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: wanGeAi, difficulty: AiDifficulty.easy),
          ai: wanGeAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );
    });

    test('命结 protects low-score pushes but avoids throwing away 20/21 on thin drawPile', () {
      const tenS = PlayingCard(
        id: 'm1',
        suit: CardSuit.spade,
        rank: CardRank.ten,
      );
      const tenH = PlayingCard(
        id: 'm2',
        suit: CardSuit.heart,
        rank: CardRank.ten,
      );
      const fourC = PlayingCard(
        id: 'm3',
        suit: CardSuit.club,
        rank: CardRank.four,
      );
      const tenD = PlayingCard(
        id: 'm4',
        suit: CardSuit.diamond,
        rank: CardRank.ten,
      );

      // 20/21 with only 2 cards left in drawPile -> stand instead of resetting to 9
      final highThinAi = makeAi(
        hand: const [tenS, tenH],
        drawPile: const [tenD, tenD],
        blessings: const [OwnedBlessing(id: BlessingId.mingJie)],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: highThinAi, difficulty: AiDifficulty.normal),
          ai: highThinAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: highThinAi, difficulty: AiDifficulty.hard),
          ai: highThinAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );

      // 14/21 with 5 cards left -> safely pushes with 命结 shield
      final midThickAi = makeAi(
        hand: const [tenS, fourC],
        drawPile: const [tenD, tenD, tenD, tenD, tenD],
        blessings: const [OwnedBlessing(id: BlessingId.mingJie)],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: midThickAi, difficulty: AiDifficulty.normal),
          ai: midThickAi,
          rng: Random(1),
        ),
        isA<DrawCardAction>(),
      );
    });

    test(
      'Retrospect & Enlistment AI interactions account for Tier 1/2 bust hooks',
      () {
        const tenS = PlayingCard(
          id: 'r1',
          suit: CardSuit.spade,
          rank: CardRank.ten,
        );
        const tenH = PlayingCard(
          id: 'r2',
          suit: CardSuit.heart,
          rank: CardRank.ten,
        );
        const twoC = PlayingCard(
          id: 'r3',
          suit: CardSuit.club,
          rank: CardRank.two,
          enchantment: CardEnchantment.retrospect,
        );
        const nineD = PlayingCard(
          id: 'r4',
          suit: CardSuit.diamond,
          rank: CardRank.nine,
          enchantment: CardEnchantment.retrospect,
        );

        // Retrospect keep triggers 复生 small overflow -> Normal AI keeps it!
        final retroFuShengAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [OwnedBlessing(id: BlessingId.fuSheng)],
          pendingInteractions: const [
            PendingInteraction(
              id: 'pi_1',
              kind: PendingInteractionKind.retrospectDiscard,
              title: '回溯',
              subtitle: '',
              cardCandidates: [twoC],
            ),
          ],
        );
        final keepAct = AiStrategy.resolvePendingInteraction(
          state: buildAiState(
            ai: retroFuShengAi,
            difficulty: AiDifficulty.normal,
            phase: GamePhase.resolvingStep,
          ),
          ai: retroFuShengAi,
          rng: Random(1),
        );
        expect((keepAct as ResolveRetrospectAction).discard, isFalse);

        // Retrospect keep would waste 命结 and drop 20 -> 8 -> Normal AI discards it!
        final retroMingJieAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [OwnedBlessing(id: BlessingId.mingJie)],
          pendingInteractions: const [
            PendingInteraction(
              id: 'pi_2',
              kind: PendingInteractionKind.retrospectDiscard,
              title: '回溯',
              subtitle: '',
              cardCandidates: [nineD],
            ),
          ],
        );
        final discardAct = AiStrategy.resolvePendingInteraction(
          state: buildAiState(
            ai: retroMingJieAi,
            difficulty: AiDifficulty.normal,
            phase: GamePhase.resolvingStep,
          ),
          ai: retroMingJieAi,
          rng: Random(1),
        );
        expect((discardAct as ResolveRetrospectAction).discard, isTrue);

        // Enlistment picks the 2 (复生 rescue) over 9 (bust) and 8 (bust)
        const eightS = PlayingCard(
          id: 'e1',
          suit: CardSuit.spade,
          rank: CardRank.eight,
        );
        final enlistAi = makeAi(
          hand: const [tenS, tenH],
          blessings: const [
            OwnedBlessing(id: BlessingId.ruWuJianCha),
            OwnedBlessing(id: BlessingId.fuSheng),
          ],
          pendingInteractions: const [
            PendingInteraction(
              id: 'pi_3',
              kind: PendingInteractionKind.enlistmentInspect,
              title: '入伍检查',
              subtitle: '',
              cardCandidates: [nineD, twoC, eightS],
            ),
          ],
        );
        final enlistAct = AiStrategy.resolvePendingInteraction(
          state: buildAiState(
            ai: enlistAi,
            difficulty: AiDifficulty.normal,
            phase: GamePhase.resolvingStep,
          ),
          ai: enlistAi,
          rng: Random(1),
        );
        expect((enlistAct as ResolveEnlistmentAction).chosenCardId, twoC.id);
      },
    );

    test('Shop AI avoids 7的膨胀 without 7-deck support and avoids 裁军 outside 3-card builds', () {
      const nonSevenDeck = [
        PlayingCard(id: 'n1', suit: CardSuit.spade, rank: CardRank.two),
        PlayingCard(id: 'n2', suit: CardSuit.heart, rank: CardRank.four),
        PlayingCard(id: 'n3', suit: CardSuit.club, rank: CardRank.six),
        PlayingCard(id: 'n4', suit: CardSuit.diamond, rank: CardRank.ten),
      ];
      const sevenDeck = [
        PlayingCard(id: 's1', suit: CardSuit.spade, rank: CardRank.seven),
        PlayingCard(id: 's2', suit: CardSuit.heart, rank: CardRank.seven),
        PlayingCard(id: 's3', suit: CardSuit.club, rank: CardRank.seven),
        PlayingCard(id: 's4', suit: CardSuit.diamond, rank: CardRank.six),
      ];

      // Discounted 7的膨胀 shop (refreshesDone=2 so no free refresh)
      const sevenExpShop = ShopState(
        slots: [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            blessingId: BlessingId.qiDePengZhang,
          ),
        ],
        blessingDiscountActive: true,
        refreshesDone: 2,
        ready: false,
      );

      // Non-7 AI skips discounted 7的膨胀 even with 10 gold
      final nonSevenAi = makeAi(
        permanentDeck: nonSevenDeck,
        blessings: const [OwnedBlessing(id: BlessingId.shiFuZhe)],
        gold: 10,
        shopState: sevenExpShop,
      );
      expect(
        AiStrategy.decideShopAction(
          state: buildAiState(ai: nonSevenAi, phase: GamePhase.shop),
          ai: nonSevenAi,
          rng: Random(1),
        ),
        isA<ShopReadyAction>(),
      );

      // Supported 7-deck AI buys 7的膨胀
      final sevenAi = makeAi(
        permanentDeck: sevenDeck,
        blessings: const [OwnedBlessing(id: BlessingId.qiDeYinLi)],
        gold: 10,
        shopState: sevenExpShop,
      );
      expect(
        AiStrategy.decideShopAction(
          state: buildAiState(ai: sevenAi, phase: GamePhase.shop),
          ai: sevenAi,
          rng: Random(1),
        ),
        isA<ShopBuySlotAction>(),
      );

      // Discounted 裁军 shop (extra blessing after 4 normal blessings)
      const caiJunShop = ShopState(
        slots: [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.caiJun,
            isExtraBlessing: true,
          ),
        ],
        blessingDiscountActive: true,
        refreshesDone: 2,
        ready: false,
      );

      // AI with 众魂 (conflict) skips discounted 裁军
      final zhongHunAi = makeAi(
        permanentDeck: nonSevenDeck,
        blessings: const [
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.duoCheng),
          OwnedBlessing(id: BlessingId.rongQiKuoZhang),
        ],
        gold: 10,
        shopState: caiJunShop,
      );
      expect(
        AiStrategy.decideShopAction(
          state: buildAiState(ai: zhongHunAi, phase: GamePhase.shop),
          ai: zhongHunAi,
          rng: Random(1),
        ),
        isA<ShopReadyAction>(),
      );

      // Royal 三位魔王 AI (no conflicts) happily buys 裁军
      final royalAi = makeAi(
        permanentDeck: nonSevenDeck,
        blessings: const [
          OwnedBlessing(id: BlessingId.sanWeiMoWang),
          OwnedBlessing(id: BlessingId.lieWang),
          OwnedBlessing(id: BlessingId.chuanCheng),
          OwnedBlessing(id: BlessingId.zhongWangZhiLi),
        ],
        gold: 10,
        shopState: caiJunShop,
      );
      expect(
        AiStrategy.decideShopAction(
          state: buildAiState(ai: royalAi, phase: GamePhase.shop),
          ai: royalAi,
          rng: Random(1),
        ),
        isA<ShopBuySlotAction>(),
      );
    });

    test('AI holding 裁军 stops promptly on strong 3-card hand and never cycles endlessly', () {
      const sevenS = PlayingCard(
        id: 'c1',
        suit: CardSuit.spade,
        rank: CardRank.seven,
      );
      const sixH = PlayingCard(
        id: 'c2',
        suit: CardSuit.heart,
        rank: CardRank.six,
      );
      const sixD = PlayingCard(
        id: 'c3',
        suit: CardSuit.diamond,
        rank: CardRank.six,
      );
      const twoC = PlayingCard(
        id: 'c4',
        suit: CardSuit.club,
        rank: CardRank.two,
      );

      // 7+6+6 = 19/21 without combo target -> stops right away (0 discards)
      final strongHandAi = makeAi(
        hand: const [sevenS, sixH, sixD],
        drawPile: const [twoC, twoC, twoC, twoC],
        blessings: const [OwnedBlessing(id: BlessingId.caiJun)],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: strongHandAi),
          ai: strongHandAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );

      // Even chasing 三位魔王 with low points, hard cap at 6 discards stops cycling
      final capAi = makeAi(
        hand: const [twoC, twoC, twoC],
        drawPile: const [twoC, twoC, twoC],
        discardedThisRound: const [twoC, twoC, twoC, twoC, twoC, twoC],
        blessings: const [
          OwnedBlessing(id: BlessingId.caiJun),
          OwnedBlessing(id: BlessingId.sanWeiMoWang),
        ],
      );
      expect(
        AiStrategy.decideStepAction(
          state: buildAiState(ai: capAi),
          ai: capAi,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );
    });
  });

  group('MatchFormat.points Engine Rules, Standings & Log Exporter', () {
    const pointsConfig = GameBalanceConfig(matchFormat: MatchFormat.points);

    PlayerState makePointsSeat({
      required String id,
      required String name,
      required int seatIndex,
      List<PlayingCard> hand = const [],
      bool busted = false,
      int carrotPoints = 0,
      int roundWinCount = 0,
      int bustCount = 0,
      int? bestRoundPoints,
      int roundBonusCarrotPoints = 0,
      int gold = 3,
    }) {
      return PlayerState(
        id: id,
        name: name,
        seatIndex: seatIndex,
        seatType: seatIndex == 0 ? SeatType.human : SeatType.ai,
        hp: 10,
        gold: gold,
        permanentDeck: hand,
        blessings: const [],
        hand: hand,
        stood: true,
        busted: busted,
        carrotPoints: carrotPoints,
        roundWinCount: roundWinCount,
        bustCount: bustCount,
        bestRoundPoints: bestRoundPoints,
        roundBonusCarrotPoints: roundBonusCarrotPoints,
      );
    }

    List<PlayingCard> cardsForTotal(String prefix, int total) {
      final cards = <PlayingCard>[];
      int remaining = total;
      int idx = 0;
      while (remaining > 0) {
        final take = remaining >= 10 ? 10 : remaining;
        final rank = switch (take) {
          10 => CardRank.ten,
          9 => CardRank.nine,
          8 => CardRank.eight,
          7 => CardRank.seven,
          6 => CardRank.six,
          5 => CardRank.five,
          4 => CardRank.four,
          3 => CardRank.three,
          2 => CardRank.two,
          _ => CardRank.ace,
        };
        cards.add(
          PlayingCard(
            id: '${prefix}_${idx++}',
            suit: CardSuit.values[idx % CardSuit.values.length],
            rank: rank,
          ),
        );
        remaining -= take;
      }
      return cards;
    }

    GameState settlePointsRound({
      required int roundNumber,
      required List<PlayerState> players,
    }) {
      final state = GameState(
        config: pointsConfig,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: roundNumber,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.settlingEffects,
        players: players,
        settleQueue: [for (int i = 0; i < players.length; i++) i],
      );
      final engine = GameEngine.fromState(state, seed: 77);
      var s = engine.state;
      int guard = 0;
      while (s.phase == GamePhase.settlingEffects && guard < 20) {
        guard++;
        s = engine.dispatch(const AdvanceSettlementStepAction());
      }
      expect(s.phase, GamePhase.roundSettlement);
      return s;
    }

    test('Full 8-round points match: no elimination, R1-R7 enter shop, R8 sets winnerId and skips shop to matchOver', () {
      final engine = GameEngine(
        config: pointsConfig,
        aiDifficulty: AiDifficulty.normal,
        seed: 2026,
      );
      final rng = Random(2026);
      var s = engine.state;

      for (final p in s.players) {
        expect(p.carrotPoints, 0);
        expect(p.hp, 10);
        expect(p.eliminated, isFalse);
      }

      final prevTotals = {for (final p in s.players) p.id: 0};
      int shopsEntered = 0;
      int settledRounds = 0;
      int guard = 0;

      while (s.phase != GamePhase.matchOver && guard < 4000) {
        guard++;
        switch (s.phase) {
          case GamePhase.resolvingStep:
            final pending = s.players.where(
              (p) => p.isAlive && p.hasPendingInteraction,
            );
            if (pending.isNotEmpty) {
              final p = pending.first;
              s = engine.dispatch(
                AiStrategy.resolvePendingInteraction(state: s, ai: p, rng: rng),
              );
            } else {
              s = engine.dispatch(const AdvanceStepRevealAction());
            }
          case GamePhase.stepDecision:
            for (final p in s.alivePlayers) {
              if (!p.stood &&
                  !p.busted &&
                  p.stepDecision == StepDecision.none) {
                s = engine.dispatch(
                  AiStrategy.decideStepAction(state: s, ai: p, rng: rng),
                );
              }
            }
          case GamePhase.settlingEffects:
            s = engine.dispatch(const AdvanceSettlementStepAction());
          case GamePhase.roundSettlement:
            settledRounds++;
            expect(s.roundNumber, settledRounds);
            expect(s.alivePlayers.length, 4);
            for (final p in s.players) {
              expect(p.hp, 10);
              expect(p.eliminated, isFalse);
            }
            for (final r in s.lastSettlement!.results) {
              expect(r.hpDelta, 0);
              expect(r.hpAfter, 10);
              expect(r.pointsDelta, r.rankPointsDelta + r.bonusPointsDelta);
              expect(prevTotals[r.playerId]! + r.pointsDelta, r.pointsAfter);
              expect(s.playerById(r.playerId).carrotPoints, r.pointsAfter);
              prevTotals[r.playerId] = r.pointsAfter;
            }
            if (settledRounds < 8) {
              expect(s.winnerId, isNull);
            } else {
              expect(s.winnerId, isNotNull);
              final standings = PointsStandingsCalculator.rankFinalStandings(s);
              expect(s.winnerId, standings.first.player.id);
            }
            s = engine.dispatch(
              const ProceedFromSettlementAction(playerId: 'human'),
            );
            if (settledRounds < 8) {
              expect(s.phase, GamePhase.shop);
              shopsEntered++;
            } else {
              expect(s.phase, GamePhase.matchOver);
            }
          case GamePhase.shop:
            for (final p in s.alivePlayers) {
              if (p.hasPendingInteraction) {
                s = engine.dispatch(
                  AiStrategy.resolvePendingInteraction(
                    state: s,
                    ai: p,
                    rng: rng,
                  ),
                );
              } else if (!(p.shopState?.ready ?? true)) {
                s = engine.dispatch(ShopReadyAction(playerId: p.id));
              }
            }
            if (s.phase == GamePhase.resolvingStep) {
              // Every new round clears roundBonusCarrotPoints
              for (final p in s.players) {
                expect(p.roundBonusCarrotPoints, 0);
              }
            }
          case GamePhase.matchOver:
            break;
        }
      }

      expect(s.phase, GamePhase.matchOver);
      expect(settledRounds, 8);
      expect(shopsEntered, 7);
      expect(s.roundNumber, 8);
      expect(s.winnerId, isNotNull);
      expect(s.lastSettlement, isNotNull);
      expect(s.lastSettlement!.roundNumber, 8);
      for (final p in s.players) {
        expect(p.hp, 10);
        expect(p.eliminated, isFalse);
      }
    });

    test('Standard skip ranking (1-1-3-4 / 1-2-2-4 / 1-2-3-3) and R7/R8 x2 multiplier', () {
      // 1) 1-1-3-4 tie in normal round 3 -> +4, +4, +1, 0
      final r3Tie1134 = settlePointsRound(
        roundNumber: 3,
        players: [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            hand: cardsForTotal('a', 21),
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            hand: cardsForTotal('b', 21),
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            hand: cardsForTotal('c', 19),
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            hand: cardsForTotal('d', 18),
          ),
        ],
      );
      final byId1134 = {
        for (final r in r3Tie1134.lastSettlement!.results) r.playerId: r,
      };
      expect(byId1134['p0']!.rank, 1);
      expect(byId1134['p0']!.rankPointsDelta, 4);
      expect(byId1134['p1']!.rank, 1);
      expect(byId1134['p1']!.rankPointsDelta, 4);
      expect(byId1134['p2']!.rank, 3);
      expect(byId1134['p2']!.rankPointsDelta, 1);
      expect(byId1134['p3']!.rank, 4);
      expect(byId1134['p3']!.rankPointsDelta, 0);
      expect(r3Tie1134.playerById('p0').roundWinCount, 1);
      expect(r3Tie1134.playerById('p1').roundWinCount, 1);
      expect(r3Tie1134.playerById('p2').roundWinCount, 0);
      expect(r3Tie1134.playerById('p3').roundWinCount, 0);

      // 2) 1-2-2-4 tie in normal round 4 -> +4, +2, +2, 0
      final r4Tie1224 = settlePointsRound(
        roundNumber: 4,
        players: [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            hand: cardsForTotal('a', 21),
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            hand: cardsForTotal('b', 19),
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            hand: cardsForTotal('c', 19),
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            hand: cardsForTotal('d', 15),
          ),
        ],
      );
      final byId1224 = {
        for (final r in r4Tie1224.lastSettlement!.results) r.playerId: r,
      };
      expect(byId1224['p0']!.rank, 1);
      expect(byId1224['p0']!.rankPointsDelta, 4);
      expect(byId1224['p1']!.rank, 2);
      expect(byId1224['p1']!.rankPointsDelta, 2);
      expect(byId1224['p2']!.rank, 2);
      expect(byId1224['p2']!.rankPointsDelta, 2);
      expect(byId1224['p3']!.rank, 4);
      expect(byId1224['p3']!.rankPointsDelta, 0);

      // 3) 1-2-3-3 tie in R7 final double round -> +8, +4, +2, +2
      final r7Tie1233 = settlePointsRound(
        roundNumber: 7,
        players: [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            hand: cardsForTotal('a', 21),
            carrotPoints: 10,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            hand: cardsForTotal('b', 20),
            carrotPoints: 8,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            hand: cardsForTotal('c', 18),
            carrotPoints: 6,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            hand: cardsForTotal('d', 18),
            carrotPoints: 4,
          ),
        ],
      );
      final byId1233 = {
        for (final r in r7Tie1233.lastSettlement!.results) r.playerId: r,
      };
      expect(byId1233['p0']!.rank, 1);
      expect(byId1233['p0']!.rankPointsDelta, 8);
      expect(byId1233['p0']!.pointsAfter, 18);
      expect(byId1233['p1']!.rank, 2);
      expect(byId1233['p1']!.rankPointsDelta, 4);
      expect(byId1233['p1']!.pointsAfter, 12);
      expect(byId1233['p2']!.rank, 3);
      expect(byId1233['p2']!.rankPointsDelta, 2);
      expect(byId1233['p2']!.pointsAfter, 8);
      expect(byId1233['p3']!.rank, 3);
      expect(byId1233['p3']!.rankPointsDelta, 2);
      expect(byId1233['p3']!.pointsAfter, 6);
      expect(r7Tie1233.winnerId, isNull); // R7 is not final yet
      expect(
        r7Tie1233.battleLog.any((l) => l.contains('萝卜积分 +8（总计18）')),
        isTrue,
      );

      // 4) R8 final double round -> +8, +4, +2, 0 and winnerId set immediately
      final r8Final = settlePointsRound(
        roundNumber: 8,
        players: [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            hand: cardsForTotal('a', 21),
            carrotPoints: 10,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            hand: cardsForTotal('b', 20),
            carrotPoints: 10,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            hand: cardsForTotal('c', 19),
            carrotPoints: 10,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            hand: cardsForTotal('d', 18),
            carrotPoints: 10,
          ),
        ],
      );
      expect(r8Final.winnerId, 'p0');
      expect(r8Final.playerById('p0').carrotPoints, 18);
      expect(r8Final.playerById('p1').carrotPoints, 14);
      expect(r8Final.playerById('p2').carrotPoints, 12);
      expect(r8Final.playerById('p3').carrotPoints, 10);
    });

    test('Busted iron law: tied busts & all-bust always score +0 and never increment roundWinCount', () {
      // 1 non-busted + 3 busted in R7 (busted seats share rank 2, still +0!)
      final r7PartialBust = settlePointsRound(
        roundNumber: 7,
        players: [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            hand: cardsForTotal('a', 17),
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            hand: cardsForTotal('b', 25),
            busted: true,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            hand: cardsForTotal('c', 26),
            busted: true,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            hand: cardsForTotal('d', 27),
            busted: true,
          ),
        ],
      );
      final partialById = {
        for (final r in r7PartialBust.lastSettlement!.results) r.playerId: r,
      };
      expect(partialById['p0']!.rank, 1);
      expect(partialById['p0']!.rankPointsDelta, 8);
      expect(r7PartialBust.playerById('p0').roundWinCount, 1);
      expect(r7PartialBust.playerById('p0').bustCount, 0);
      for (final id in ['p1', 'p2', 'p3']) {
        expect(partialById[id]!.rank, 2);
        expect(partialById[id]!.rankPointsDelta, 0);
        expect(partialById[id]!.pointsDelta, 0);
        expect(r7PartialBust.playerById(id).carrotPoints, 0);
        expect(r7PartialBust.playerById(id).roundWinCount, 0);
        expect(r7PartialBust.playerById(id).bustCount, 1);
        expect(r7PartialBust.playerById(id).bestRoundPoints, isNull);
      }

      // All 4 busted in R8 -> nobody gains points or roundWinCount
      final r8AllBust = settlePointsRound(
        roundNumber: 8,
        players: [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            hand: cardsForTotal('a', 25),
            busted: true,
            carrotPoints: 5,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            hand: cardsForTotal('b', 26),
            busted: true,
            carrotPoints: 5,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            hand: cardsForTotal('c', 27),
            busted: true,
            carrotPoints: 5,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            hand: cardsForTotal('d', 28),
            busted: true,
            carrotPoints: 5,
          ),
        ],
      );
      for (final r in r8AllBust.lastSettlement!.results) {
        expect(r.rankPointsDelta, 0);
        expect(r.pointsDelta, 0);
        expect(r.pointsAfter, 5);
        expect(r8AllBust.playerById(r.playerId).roundWinCount, 0);
        expect(r8AllBust.playerById(r.playerId).bustCount, 1);
      }
      expect(r8AllBust.winnerId, isNotNull);
    });

    test('PointsStandingsCalculator: live standings highlight only when leaderScore > 0 and 4-level final tie-breakers', () {
      GameState makeStateWith(
        List<PlayerState> players, {
        RoundSettlementRecord? settlement,
      }) {
        return GameState(
          config: pointsConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 8,
          stepNumber: 1,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.matchOver,
          players: players,
          lastSettlement: settlement,
        );
      }

      // 1. Live standings: R1 all 0 -> no leader highlight
      final liveZero = PointsStandingsCalculator.rankLiveStandings(
        makeStateWith([
          makePointsSeat(id: 'p0', name: 'A', seatIndex: 0, carrotPoints: 0),
          makePointsSeat(id: 'p1', name: 'B', seatIndex: 1, carrotPoints: 0),
          makePointsSeat(id: 'p2', name: 'C', seatIndex: 2, carrotPoints: 0),
          makePointsSeat(id: 'p3', name: 'D', seatIndex: 3, carrotPoints: 0),
        ]),
      );
      expect(liveZero.leaderScore, 0);
      expect(liveZero.hasLeader, isFalse);
      for (final e in liveZero.entries) {
        expect(e.rank, 1);
        expect(e.isLeader, isFalse);
      }

      // Live standings: tied leaders > 0 -> both highlighted, skip rank 3
      final liveTied = PointsStandingsCalculator.rankLiveStandings(
        makeStateWith([
          makePointsSeat(id: 'p0', name: 'A', seatIndex: 0, carrotPoints: 6),
          makePointsSeat(id: 'p1', name: 'B', seatIndex: 1, carrotPoints: 12),
          makePointsSeat(id: 'p2', name: 'C', seatIndex: 2, carrotPoints: 12),
          makePointsSeat(id: 'p3', name: 'D', seatIndex: 3, carrotPoints: 2),
        ]),
      );
      expect(liveTied.leaderScore, 12);
      expect(liveTied.hasLeader, isTrue);
      expect(liveTied.rankOf('p1'), 1);
      expect(liveTied.rankOf('p2'), 1);
      expect(liveTied.rankOf('p0'), 3);
      expect(liveTied.rankOf('p3'), 4);
      expect(liveTied.isLeader('p1'), isTrue);
      expect(liveTied.isLeader('p2'), isTrue);
      expect(liveTied.isLeader('p0'), isFalse);
      expect(liveTied.isLeader('p3'), isFalse);

      // 2. Final standings 4-level tie-breaker cascade + bestRoundPoints == null as 0
      PlayerRoundResult rr(String id, int finalPts, {bool busted = false}) =>
          PlayerRoundResult(
            playerId: id,
            playerName: id,
            rank: 1,
            busted: busted,
            basePoints: finalPts,
            extraPoints: 0,
            finalPoints: finalPts,
            pointLimit: 21,
            hpDelta: 0,
            goldDelta: 4,
            hpAfter: 10,
            handSnapshot: const [],
            notes: const [],
          );

      // Same carrotPoints (16):
      // p0 wins on roundWinCount (3 > 2)
      // p1 vs p2: same wins (2), p1 wins on bestRoundPoints (21 > 19)
      // p2 vs p3: p2 has best 19; p3 has best null (0) -> p2 ahead
      final cascadeState = makeStateWith(
        [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            carrotPoints: 16,
            roundWinCount: 3,
            bestRoundPoints: 20,
            bustCount: 0,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            carrotPoints: 16,
            roundWinCount: 2,
            bestRoundPoints: 21,
            bustCount: 1,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            carrotPoints: 16,
            roundWinCount: 2,
            bestRoundPoints: 19,
            bustCount: 0,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            carrotPoints: 16,
            roundWinCount: 2,
            bestRoundPoints: null,
            bustCount: 4,
          ),
        ],
        settlement: RoundSettlementRecord(
          roundNumber: 8,
          results: [
            rr('p0', 18),
            rr('p1', 21),
            rr('p2', 19),
            rr('p3', 0, busted: true),
          ],
        ),
      );
      final cascade = PointsStandingsCalculator.rankFinalStandings(
        cascadeState,
      );
      expect(cascade.map((e) => e.player.id).toList(), [
        'p0',
        'p1',
        'p2',
        'p3',
      ]);
      expect(cascade.map((e) => e.rank).toList(), [1, 2, 3, 4]);
      expect(cascade[0].isWinner, isTrue);
      expect(cascade[0].isTiedWinner, isFalse);
      expect(cascade[0].isZeroBust, isTrue);
      expect(cascade[0].isTopSingleRound, isFalse);
      expect(cascade[1].isTopSingleRound, isTrue);
      expect(cascade[1].isZeroBust, isFalse);
      expect(cascade[2].isZeroBust, isTrue);
      expect(cascade[3].lastRoundPoints, 0);

      // 3. Level-4 tie-breaker (lastRoundPoints) breaks tie when first 3 equal;
      // busted in last round counts as 0.
      final level4State = makeStateWith(
        [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            carrotPoints: 14,
            roundWinCount: 2,
            bestRoundPoints: 21,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            carrotPoints: 14,
            roundWinCount: 2,
            bestRoundPoints: 21,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            carrotPoints: 14,
            roundWinCount: 2,
            bestRoundPoints: 21,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            carrotPoints: 10,
            roundWinCount: 1,
            bestRoundPoints: 18,
          ),
        ],
        settlement: RoundSettlementRecord(
          roundNumber: 8,
          results: [
            rr('p0', 25, busted: true), // busted -> lastRoundPoints = 0
            rr('p1', 20),
            rr('p2', 17),
            rr('p3', 15),
          ],
        ),
      );
      final level4 = PointsStandingsCalculator.rankFinalStandings(level4State);
      expect(level4.map((e) => e.player.id).toList(), ['p1', 'p2', 'p0', 'p3']);
      expect(level4.map((e) => e.rank).toList(), [1, 2, 3, 4]);
      expect(level4[0].lastRoundPoints, 20);
      expect(level4[1].lastRoundPoints, 17);
      expect(level4[2].lastRoundPoints, 0);
      // Tied top single round (21) across p0, p1, p2
      expect(level4[0].isTopSingleRound, isTrue);
      expect(level4[1].isTopSingleRound, isTrue);
      expect(level4[2].isTopSingleRound, isTrue);
      expect(level4[3].isTopSingleRound, isFalse);

      // 4. All 4 criteria identical -> shared tied winners (1, 1, 3, 4);
      // all null bestRoundPoints -> nobody gets isTopSingleRound.
      final tiedWinnersState = makeStateWith(
        [
          makePointsSeat(
            id: 'p0',
            name: 'A',
            seatIndex: 0,
            carrotPoints: 8,
            roundWinCount: 0,
            bestRoundPoints: null,
            bustCount: 8,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'B',
            seatIndex: 1,
            carrotPoints: 8,
            roundWinCount: 0,
            bestRoundPoints: null,
            bustCount: 8,
          ),
          makePointsSeat(
            id: 'p2',
            name: 'C',
            seatIndex: 2,
            carrotPoints: 4,
            roundWinCount: 0,
            bestRoundPoints: null,
            bustCount: 8,
          ),
          makePointsSeat(
            id: 'p3',
            name: 'D',
            seatIndex: 3,
            carrotPoints: 0,
            roundWinCount: 0,
            bestRoundPoints: null,
            bustCount: 8,
          ),
        ],
        settlement: RoundSettlementRecord(
          roundNumber: 8,
          results: [
            rr('p0', 0, busted: true),
            rr('p1', 0, busted: true),
            rr('p2', 0, busted: true),
            rr('p3', 0, busted: true),
          ],
        ),
      );
      final tied = PointsStandingsCalculator.rankFinalStandings(
        tiedWinnersState,
      );
      expect(tied.map((e) => e.rank).toList(), [1, 1, 3, 4]);
      expect(tied[0].isWinner, isTrue);
      expect(tied[0].isTiedWinner, isTrue);
      expect(tied[1].isWinner, isTrue);
      expect(tied[1].isTiedWinner, isTrue);
      expect(tied[2].isTiedWinner, isFalse);
      expect(tied.every((e) => !e.isTopSingleRound), isTrue);
      expect(tied.every((e) => !e.isZeroBust), isTrue);
    });

    test('MatchLogExporter formats points format header, config, and seat stats while keeping survival format intact', () {
      final settledPoints = settlePointsRound(
        roundNumber: 3,
        players: [
          makePointsSeat(
            id: 'p0',
            name: '管理员',
            seatIndex: 0,
            hand: cardsForTotal('a', 21),
            carrotPoints: 8,
            roundWinCount: 2,
            bestRoundPoints: 21,
            bustCount: 0,
            gold: 5,
          ),
          makePointsSeat(
            id: 'p1',
            name: 'AI1',
            seatIndex: 1,
            hand: cardsForTotal('b', 25),
            busted: true,
            carrotPoints: 2,
            roundWinCount: 0,
            bestRoundPoints: null,
            bustCount: 1,
            gold: 3,
          ),
        ],
      );

      final exported = MatchLogExporter.buildDetailedLog(
        settledPoints,
        localPlayerId: 'p0',
        appVersion: 'v0.4.0',
      );
      expect(exported, contains('轮次: 第 3/8 轮'));
      expect(exported, contains('配置: 卡池 经典 (classic)｜赛制 定轮积分 (points)'));
      expect(exported, contains('萝卜积分 12｜胜场 3｜最高单轮 21｜爆牌 0｜金块 11'));
      expect(exported, contains('萝卜积分 2｜胜场 0｜最高单轮 0｜爆牌 2｜金块 6'));
      expect(exported, isNot(contains('｜HP 10/10')));

      // Survival mode still exports HP and survival label
      final survivalEngine = GameEngine(seed: 42);
      final survivalExport = MatchLogExporter.buildDetailedLog(
        survivalEngine.state,
        localPlayerId: 'human',
      );
      expect(survivalExport, contains('轮次: 第 1 轮'));
      expect(
        survivalExport,
        contains('配置: 卡池 经典 (classic)｜赛制 生存淘汰 (survival)'),
      );
      expect(survivalExport, contains('｜HP 10/10'));
    });

    test('GameEngine resets colossusOverstepTriggeredThisRound in _startNextRound and completes full overstep round lifecycle', () {
      const cardH1 = PlayingCard(
        id: 'h1',
        suit: CardSuit.spade,
        rank: CardRank.nine,
      );
      const cardH2 = PlayingCard(
        id: 'h2',
        suit: CardSuit.heart,
        rank: CardRank.nine,
      );
      const cardDraw10 = PlayingCard(
        id: 'd10',
        suit: CardSuit.club,
        rank: CardRank.ten,
      );
      const cardOpp = PlayingCard(
        id: 'o1',
        suit: CardSuit.diamond,
        rank: CardRank.ten,
      );

      final initialState = GameState(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0],
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 5,
            permanentDeck: [cardH1, cardH2, cardDraw10],
            drawPile: [cardDraw10],
            hand: [cardH1, cardH2],
            blessings: [OwnedBlessing(id: BlessingId.juXiangYueJie)],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [cardOpp],
            drawPile: [],
            hand: [cardOpp],
            stood: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(initialState, seed: 99);
      // 1. Human draws 10 -> 28 / 21 -> 巨像越界 triggers, preserves 28 points and forces stand!
      var s = engine.dispatch(const AdvanceStepRevealAction());
      final humanAfterDraw = s.playerById('human');
      expect(humanAfterDraw.busted, isFalse);
      expect(humanAfterDraw.stood, isTrue);
      expect(humanAfterDraw.colossusOverstepTriggeredThisRound, isTrue);
      expect(s.phase, GamePhase.settlingEffects);

      // 2. Settle round -> 28 base + (3 * 4 + 12) extra = 52 final points, wins rank 1!
      while (s.phase == GamePhase.settlingEffects) {
        s = engine.dispatch(const AdvanceSettlementStepAction());
      }
      expect(s.phase, GamePhase.roundSettlement);
      final humanRes = s.lastSettlement!.results.firstWhere(
        (r) => r.playerId == 'human',
      );
      expect(humanRes.busted, isFalse);
      expect(humanRes.basePoints, 28);
      expect(humanRes.extraPoints, 24);
      expect(humanRes.finalPoints, 52);
      expect(humanRes.rank, 1);

      // 3. Proceed to shop -> ready all -> Round 2 resets colossusOverstepTriggeredThisRound to false
      s = engine.dispatch(const ProceedFromSettlementAction(playerId: 'human'));
      expect(s.phase, GamePhase.shop);
      s = engine.dispatch(const ShopReadyAction(playerId: 'human'));
      s = engine.dispatch(const ShopReadyAction(playerId: 'ai_1'));
      expect(s.roundNumber, 2);
      expect(s.playerById('human').colossusOverstepTriggeredThisRound, isFalse);
    });

    test('GameEngine resets freeAllPacksUsedThisShop on entering shop (_advanceFromSettlementNow) and starting next round (_startNextRound) with classic zero-regression', () {
      const cardH = PlayingCard(
        id: 'h1',
        suit: CardSuit.heart,
        rank: CardRank.ten,
      );
      const cardA = PlayingCard(
        id: 'a1',
        suit: CardSuit.spade,
        rank: CardRank.nine,
      );
      final settlementState = GameState(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.roundSettlement,
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 5,
            permanentDeck: [cardH],
            hand: [cardH],
            stood: true,
            freeAllPacksUsedThisShop: 2, // stale counter before entering shop
            blessings: [OwnedBlessing(id: BlessingId.quanYuanZhengZhao)],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [cardA],
            hand: [cardA],
            stood: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(settlementState, seed: 555);
      // 1. Entering shop via _advanceFromSettlementNow resets freeAllPacksUsedThisShop -> 0
      var s = engine.dispatch(
        const ProceedFromSettlementAction(playerId: 'human'),
      );
      expect(s.phase, GamePhase.shop);
      expect(s.playerById('human').freeAllPacksUsedThisShop, 0);
      expect(s.playerById('human').remainingFreeAllPacks(s.config), 2);

      // Round 2 shop (5 slots) includes a cardPack slot under seed 555 -> trigger free-all buy
      final packSlotIdx = s
          .playerById('human')
          .shopState!
          .slots
          .indexWhere((sl) => sl.kind == ShopItemKind.cardPack);
      expect(packSlotIdx, greaterThanOrEqualTo(0));
      s = engine.dispatch(
        ShopBuySlotAction(playerId: 'human', slotIndex: packSlotIdx),
      );
      expect(s.playerById('human').freeAllPacksUsedThisShop, 1);
      expect(s.playerById('human').remainingFreeAllPacks(s.config), 1);
      expect(
        s.playerById('human').shopState!.lastPackLoot?.id,
        startsWith('loot_r2_s0_'),
      );

      // 2. Ready both players -> _startNextRound resets freeAllPacksUsedThisShop -> 0
      s = engine.dispatch(const ShopReadyAction(playerId: 'human'));
      s = engine.dispatch(const ShopReadyAction(playerId: 'ai_1'));
      expect(s.roundNumber, 3);
      expect(s.playerById('human').freeAllPacksUsedThisShop, 0);
      expect(s.playerById('human').shopState, isNull);

      // 3. Classic mode zero-regression: buying a card pack in classic mode always costs 1 gold & creates choosePackCard
      final classicState = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 5,
            permanentDeck: [cardH],
            blessings: [],
            shopState: ShopState(
              slots: [
                ShopSlot(
                  slotIndex: 0,
                  kind: ShopItemKind.cardPack,
                  basePrice: 1,
                  purchased: false,
                  cardPackType: CardPackType.small,
                ),
              ],
              blessingDiscountActive: true,
              refreshesDone: 0,
              ready: false,
            ),
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [cardA],
            blessings: [],
          ),
        ],
      );
      final classicEngine = GameEngine.fromState(classicState, seed: 556);
      final classicAfter = classicEngine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(classicAfter.playerById('human').gold, 4);
      expect(classicAfter.playerById('human').freeAllPacksUsedThisShop, 0);
      expect(classicAfter.playerById('human').shopState!.lastPackLoot, isNull);
      expect(
        classicAfter.playerById('human').currentInteraction?.kind,
        PendingInteractionKind.choosePackCard,
      );
    });
  });

  group('附术·火种 Shop Caps, Anti-Bury Shuffle & AI', () {
    test('EmberRules deduplicates card IDs across deck/hand/drawPile/discard and ignores eliminated players', () {
      const emberA = PlayingCard(
        id: 'eA',
        suit: CardSuit.heart,
        rank: CardRank.five,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      const emberDead = PlayingCard(
        id: 'eDead',
        suit: CardSuit.spade,
        rank: CardRank.six,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const pAlive = PlayerState(
        id: 'p0',
        name: 'Alive',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [emberA],
        drawPile: [emberA],
        discardedThisRound: [emberA],
        blessings: [],
      );
      const pEliminated = PlayerState(
        id: 'p1',
        name: 'Dead',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 0,
        eliminated: true,
        gold: 0,
        permanentDeck: [emberDead],
        blessings: [],
      );

      expect(EmberRules.playerEmberCount(pAlive), 1);
      expect(EmberRules.playerHasEmber(pAlive), isTrue);
      expect(EmberRules.globalEmberCount(const [pAlive, pEliminated]), 1);
      // Top-card ember back disguise: visibleTopDrawEnchantment returns null
      expect(pAlive.visibleTopDrawEnchantment, isNull);
    });

    test('Anti-bury shuffle places ember within top 6 when drawPile.length > 6 and leaves <= 6 untouched', () {
      final deck10 = <PlayingCard>[
        for (int i = 0; i < 9; i++)
          PlayingCard(id: 'p_$i', suit: CardSuit.club, rank: CardRank.two),
        const PlayingCard(
          id: 'ember_last',
          suit: CardSuit.heart,
          rank: CardRank.five,
          enchantment: CardEnchantment.ember,
          emberTier: 1,
        ),
      ];

      final seenIndices = <int>{};
      for (int seed = 0; seed < 120; seed++) {
        final rng = Random(seed);
        final shuffled = [...deck10]..shuffle(rng);
        final adjusted = EmberRules.applyAntiBuryShuffle(shuffled, rng);
        final emberIdx = adjusted.indexWhere((c) => c.isEmber);
        expect(emberIdx, inInclusiveRange(0, 5));
        seenIndices.add(emberIdx);
      }
      // Should spread across the top 6 window, not pin to index 0
      expect(seenIndices.length, greaterThanOrEqualTo(4));

      // Length <= 6: unchanged
      final deck6 = deck10.sublist(4);
      expect(deck6.length, 6);
      final untouched = EmberRules.applyAntiBuryShuffle(deck6, Random(1));
      expect(identical(untouched, deck6), isTrue);

      // End-to-end GameEngine._startNextRound enforces top-6 placement
      const reverieConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
      );
      final shopState = GameState(
        config: reverieConfig,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 1,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: deck10,
            blessings: const [],
            shopState: const ShopState(
              slots: [],
              blessingDiscountActive: false,
              refreshesDone: 0,
              ready: false,
            ),
          ),
          const PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [
              PlayingCard(id: 'a1', suit: CardSuit.spade, rank: CardRank.two),
            ],
            blessings: [],
            shopState: ShopState(
              slots: [],
              blessingDiscountActive: false,
              refreshesDone: 0,
              ready: true,
            ),
          ),
        ],
      );
      for (int seed = 1; seed <= 30; seed++) {
        final engine = GameEngine.fromState(shopState, seed: seed);
        final next = engine.dispatch(const ShopReadyAction(playerId: 'human'));
        expect(next.roundNumber, 2);
        final idx = next
            .playerById('human')
            .drawPile
            .indexWhere((c) => c.isEmber);
        expect(idx, inInclusiveRange(0, 5));
      }
    });

    test('Shop ember whitelist, classic exclusion, per-player/global cap disabling, live guard, and paid defuse', () {
      final rng = Random(42);
      int seq = 0;

      // 1. Classic mode never rolls ember in packs or change options
      for (int i = 0; i < 60; i++) {
        final cards = ShopGenerator.generatePackCandidates(
          packType: CardPackType.enchanted,
          count: 3,
          rng: rng,
          nextId: () => 'cl_${++seq}',
          allowEmber: false,
        );
        expect(cards.any((c) => c.isEmber), isFalse);
      }
      final classicEnchOpts = ShopGenerator.generateChangeOptions(
        changePackType: ChangePackType.enchantment,
        randomChoiceCount: 4,
        rng: rng,
        enableEmber: false,
      );
      expect(classicEnchOpts.length, 4);
      expect(
        classicEnchOpts.any((o) => o.enchantment == CardEnchantment.ember),
        isFalse,
      );

      // 2. Reverie mode: enchanted pack caps ember at <= 1 per pack (initial tier 1)
      bool sawEmberInPack = false;
      for (int i = 0; i < 60; i++) {
        final cards = ShopGenerator.generatePackCandidates(
          packType: CardPackType.enchanted,
          count: 10,
          rng: rng,
          nextId: () => 'rv_${++seq}',
          allowEmber: true,
          maxEmberCards: 1,
        );
        final embers = cards.where((c) => c.isEmber).toList();
        expect(embers.length, lessThanOrEqualTo(1));
        if (embers.isNotEmpty) {
          sawEmberInPack = true;
          expect(embers.first.resolvedEmberTier, 1);
        }
      }
      expect(sawEmberInPack, isTrue);

      // 3. Reverie random change pool includes ember when under cap, omits when capped
      bool sawEmberInRandom = false;
      for (int i = 0; i < 80; i++) {
        final opts = ShopGenerator.generateChangeOptions(
          changePackType: ChangePackType.random,
          randomChoiceCount: 4,
          rng: rng,
          enableEmber: true,
          emberDisabledReason: null,
        );
        if (opts.any((o) => o.enchantment == CardEnchantment.ember)) {
          sawEmberInRandom = true;
          break;
        }
      }
      expect(sawEmberInRandom, isTrue);

      for (int i = 0; i < 60; i++) {
        final opts = ShopGenerator.generateChangeOptions(
          changePackType: ChangePackType.random,
          randomChoiceCount: 4,
          rng: rng,
          enableEmber: true,
          emberDisabledReason: '全桌已满 2 颗',
        );
        expect(
          opts.any((o) => o.enchantment == CardEnchantment.ember),
          isFalse,
        );
      }

      // 4. GameEngine: 附术变化 shows disabled reason when player holds 1 ember or global holds 2,
      // rejects bypass, and allows paid defuse via overwriting or deleting the ember card.
      const reverieConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
      );
      const hEmber = PlayingCard(
        id: 'h_e',
        suit: CardSuit.heart,
        rank: CardRank.four,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const hPlain = PlayingCard(
        id: 'h_p',
        suit: CardSuit.club,
        rank: CardRank.five,
      );
      const a1Ember = PlayingCard(
        id: 'a1_e',
        suit: CardSuit.spade,
        rank: CardRank.three,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      const a2Ember = PlayingCard(
        id: 'a2_e',
        suit: CardSuit.diamond,
        rank: CardRank.six,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );

      const shopSlotChange = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.changePack,
        basePrice: 2,
        purchased: false,
        changePackType: ChangePackType.enchantment,
      );

      // 4a. Personal cap reached (human holds hEmber)
      final personalCapState = GameState(
        config: reverieConfig,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 10,
            permanentDeck: [hEmber, hPlain],
            blessings: [],
            shopState: ShopState(
              slots: [shopSlotChange],
              blessingDiscountActive: false,
              refreshesDone: 0,
              ready: false,
            ),
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [a1Ember],
            blessings: [],
          ),
        ],
      );
      final engPersonal = GameEngine.fromState(personalCapState, seed: 9);
      var s = engPersonal.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      final inter = s.playerById('human').currentInteraction!;
      expect(inter.changeOptions.length, 5);
      final emberOpt = inter.changeOptions.firstWhere(
        (o) => o.enchantment == CardEnchantment.ember,
      );
      expect(emberOpt.disabledReason, '已持有火种');

      // Attempting to bypass disabled option is ignored (interaction remains open)
      s = engPersonal.dispatch(
        ResolveChangeAction(
          playerId: 'human',
          targetCardId: 'h_p',
          optionId: emberOpt.id,
        ),
      );
      expect(s.playerById('human').hasPendingInteraction, isTrue);
      expect(EmberRules.playerEmberCount(s.playerById('human')), 1);

      // Paid defuse: overwrite h_e with 黄金 -> frees personal & global slot immediately!
      s = engPersonal.dispatch(
        const ResolveChangeAction(
          playerId: 'human',
          targetCardId: 'h_e',
          optionId: 'ench_gold',
        ),
      );
      expect(s.playerById('human').hasPendingInteraction, isFalse);
      expect(EmberRules.playerEmberCount(s.playerById('human')), 0);
      expect(EmberRules.globalEmberCount(s.players), 1);
      final defusedCard = s
          .playerById('human')
          .permanentDeck
          .firstWhere((c) => c.id == 'h_e');
      expect(defusedCard.enchantment, CardEnchantment.gold);
      expect(defusedCard.emberTier, isNull);

      // 4b. Global cap reached (ai_1 + ai_2 hold 2 embers; human holds 0)
      final globalCapState = personalCapState.copyWith(
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 10,
            permanentDeck: [hPlain],
            blessings: [],
            shopState: ShopState(
              slots: [shopSlotChange],
              blessingDiscountActive: false,
              refreshesDone: 0,
              ready: false,
            ),
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [a1Ember],
            blessings: [],
          ),
          PlayerState(
            id: 'ai_2',
            name: 'AI2',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [a2Ember],
            blessings: [],
          ),
        ],
      );
      final engGlobal = GameEngine.fromState(globalCapState, seed: 10);
      var gs = engGlobal.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      final gEmberOpt = gs
          .playerById('human')
          .currentInteraction!
          .changeOptions
          .firstWhere((o) => o.enchantment == CardEnchantment.ember);
      expect(gEmberOpt.disabledReason, '全桌已满 2 颗');

      // 4c. Live race guard: human has enabled ember option, but global fills to 2 before submit
      final raceState = globalCapState.copyWith(
        players: [
          globalCapState.players[0].copyWith(
            pendingInteractions: const [
              PendingInteraction(
                id: 'race_i',
                kind: PendingInteractionKind.chooseChangeCardAndEffect,
                title: '附术变化',
                subtitle: '',
                cardCandidates: [hPlain],
                changePackType: ChangePackType.enchantment,
                changeOptions: [
                  ChangeOption(
                    id: 'ench_ember',
                    kind: ChangeEffectKind.toEnchantment,
                    label: '赋予附术·火种',
                    enchantment: CardEnchantment.ember,
                  ),
                  ChangeOption(
                    id: 'ench_gold',
                    kind: ChangeEffectKind.toEnchantment,
                    label: '赋予附术·黄金',
                    enchantment: CardEnchantment.gold,
                  ),
                ],
              ),
            ],
          ),
          globalCapState.players[1],
          globalCapState.players[2],
        ],
      );
      final engRace = GameEngine.fromState(raceState, seed: 11);
      final afterRace = engRace.dispatch(
        const ResolveChangeAction(
          playerId: 'human',
          targetCardId: 'h_p',
          optionId: 'ench_ember',
        ),
      );
      expect(afterRace.playerById('human').hasPendingInteraction, isTrue);
      expect(EmberRules.globalEmberCount(afterRace.players), 2);
      expect(
        afterRace
            .playerById('human')
            .currentInteraction!
            .changeOptions
            .first
            .disabledReason,
        '全桌已满 2 颗',
      );

      // 4d. Delete card defuse frees slot immediately
      final deleteDefuseState = personalCapState.copyWith(
        players: [
          personalCapState.players[0].copyWith(
            pendingInteractions: const [
              PendingInteraction(
                id: 'del_i',
                kind: PendingInteractionKind.chooseChangeCardAndEffect,
                title: '随机变化',
                subtitle: '',
                cardCandidates: [hEmber, hPlain],
                changePackType: ChangePackType.random,
                changeOptions: [
                  ChangeOption(
                    id: 'rand_delete',
                    kind: ChangeEffectKind.deleteCard,
                    label: '删除该卡牌',
                  ),
                ],
              ),
            ],
          ),
          personalCapState.players[1],
        ],
      );
      final engDel = GameEngine.fromState(deleteDefuseState, seed: 12);
      final afterDel = engDel.dispatch(
        const ResolveChangeAction(
          playerId: 'human',
          targetCardId: 'h_e',
          optionId: 'rand_delete',
        ),
      );
      expect(EmberRules.playerHasEmber(afterDel.playerById('human')), isFalse);
      expect(EmberRules.globalEmberCount(afterDel.players), 1);
    });

    test('全员征召 + 附术牌包 + 扩军 respects ember player/global cap and AI handles disabled ember & pack selection cleanly', () {
      const reverieConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
      );
      const hPlain = PlayingCard(
        id: 'hp1',
        suit: CardSuit.heart,
        rank: CardRank.four,
      );
      const enchantedSlot = ShopSlot(
        slotIndex: 0,
        kind: ShopItemKind.cardPack,
        basePrice: 1,
        purchased: false,
        cardPackType: CardPackType.enchanted,
      );

      for (int seed = 1; seed <= 30; seed++) {
        final state = GameState(
          config: reverieConfig,
          aiDifficulty: AiDifficulty.hard,
          roundNumber: 2,
          stepNumber: 1,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.shop,
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 5,
              permanentDeck: [hPlain],
              blessings: [
                OwnedBlessing(id: BlessingId.quanYuanZhengZhao),
                OwnedBlessing(id: BlessingId.kuoJun),
              ],
              shopState: ShopState(
                slots: [enchantedSlot],
                blessingDiscountActive: false,
                refreshesDone: 0,
                ready: false,
              ),
            ),
            PlayerState(
              id: 'ai_1',
              name: 'AI1',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: [
                PlayingCard(
                  id: 'a1_e',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  enchantment: CardEnchantment.ember,
                  emberTier: 1,
                ),
              ],
              blessings: [],
            ),
          ],
        );
        final eng = GameEngine.fromState(state, seed: seed);
        final after = eng.dispatch(
          const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
        );
        expect(
          EmberRules.playerEmberCount(after.playerById('human')),
          lessThanOrEqualTo(1),
        );
        expect(
          EmberRules.globalEmberCount(after.players),
          lessThanOrEqualTo(2),
        );
      }

      // AI skips disabled ember option and avoids blindly picking ember over basic enchantments
      const aiWithDisabledEmber = PlayerState(
        id: 'ai_1',
        name: 'AI1',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 5,
        permanentDeck: [
          PlayingCard(
            id: 'c_ember',
            suit: CardSuit.heart,
            rank: CardRank.five,
            enchantment: CardEnchantment.ember,
            emberTier: 2,
          ),
          PlayingCard(id: 'c_plain', suit: CardSuit.club, rank: CardRank.six),
        ],
        blessings: [],
        pendingInteractions: [
          PendingInteraction(
            id: 'ai_chg',
            kind: PendingInteractionKind.chooseChangeCardAndEffect,
            title: '附术变化',
            subtitle: '',
            cardCandidates: [
              PlayingCard(
                id: 'c_ember',
                suit: CardSuit.heart,
                rank: CardRank.five,
                enchantment: CardEnchantment.ember,
                emberTier: 2,
              ),
              PlayingCard(
                id: 'c_plain',
                suit: CardSuit.club,
                rank: CardRank.six,
              ),
            ],
            changePackType: ChangePackType.enchantment,
            changeOptions: [
              ChangeOption(
                id: 'ench_ember',
                kind: ChangeEffectKind.toEnchantment,
                label: '赋予附术·火种',
                enchantment: CardEnchantment.ember,
                disabledReason: '已持有火种',
              ),
              ChangeOption(
                id: 'ench_gold',
                kind: ChangeEffectKind.toEnchantment,
                label: '赋予附术·黄金',
                enchantment: CardEnchantment.gold,
              ),
            ],
          ),
        ],
      );
      final aiChangeState = GameState(
        config: reverieConfig,
        aiDifficulty: AiDifficulty.hard,
        roundNumber: 2,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: const [aiWithDisabledEmber],
      );
      final aiAct = AiStrategy.resolvePendingInteraction(
        state: aiChangeState,
        ai: aiWithDisabledEmber,
        rng: Random(7),
      );
      expect(aiAct, isA<ResolveChangeAction>());
      final changeAct = aiAct as ResolveChangeAction;
      expect(changeAct.optionId, 'ench_gold');
      // AI prefers defusing its held ember card when applying a non-ember enchantment!
      expect(changeAct.targetCardId, 'c_ember');

      // Raw bust probability does not leak ember's -tier penalty, whereas previewDrawOutcome accounts for it
      const emberSeven = PlayingCard(
        id: 'e7',
        suit: CardSuit.spade,
        rank: CardRank.seven,
        enchantment: CardEnchantment.ember,
        emberTier: 3,
      );
      const pRisk = PlayerState(
        id: 'p0',
        name: 'Risk',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [emberSeven],
        drawPile: [emberSeven],
        hand: [
          PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.ten),
          PlayingCard(id: 'h2', suit: CardSuit.heart, rank: CardRank.three),
        ],
        blessings: [],
      );
      // Raw bust prob: 13 + 7 = 20 <= 21 -> 0% (does NOT leak -5 ember penalty!)
      final rawProb = ScoreCalculator.calculateRawBustProbability(
        hand: pRisk.hand,
        drawPile: pRisk.drawPile,
        pointLimit: 21,
      );
      expect(rawProb.percent, 0);
      // Deterministic draw preview accounts for -5 limit -> 20 > 16 -> busted
      final preview = BlessingEffects.previewDrawOutcome(
        player: pRisk,
        card: emberSeven,
        defaultPointLimit: 21,
      );
      expect(preview.pointLimit, 16);
      expect(preview.isBusted, isTrue);
    });
  });

  group('RoundModifierScheduler & 《狂欢夜市》 Shop Rules (T3)', () {
    test('Disabled modifiers never trigger and consume zero RNG', () {
      const disabledPoints = GameBalanceConfig(
        matchFormat: MatchFormat.points,
        cardPoolMode: CardPoolMode.reverie,
        enableRoundModifiers: false,
      );
      final rngA = Random(42);
      final rngB = Random(42);

      final sched = RoundModifierScheduler.schedulePointsModifierRounds(
        config: disabledPoints,
        rng: rngA,
      );
      expect(sched, isEmpty);
      expect(rngA.nextInt(100000), rngB.nextInt(100000));

      final rngC = Random(99);
      final rngD = Random(99);
      for (int r = 1; r <= 8; r++) {
        final roll = RoundModifierScheduler.rollForRound(
          config: disabledPoints,
          nextRound: r,
          scheduledModifierRounds: const [],
          usedRoundModifiers: const [],
          normalRoundsSinceModifier: 2,
          rng: rngC,
        );
        expect(roll.activeModifier, isNull);
      }
      expect(rngC.nextInt(100000), rngD.nextInt(100000));
    });

    test('Points format schedules 3 non-adjacent unique modifiers across [R2~3], [R4~5], [R6~8] with conditional filters', () {
      const reveriePoints = GameBalanceConfig(
        matchFormat: MatchFormat.points,
        cardPoolMode: CardPoolMode.reverie,
        enableRoundModifiers: true,
      );
      const classicPoints = GameBalanceConfig(
        matchFormat: MatchFormat.points,
        cardPoolMode: CardPoolMode.classic,
        enableRoundModifiers: true,
      );

      bool sawR8Trigger = false;
      for (int seed = 0; seed < 120; seed++) {
        final config = seed.isEven ? reveriePoints : classicPoints;
        final rng = Random(seed + 1000);
        final scheduled = RoundModifierScheduler.schedulePointsModifierRounds(
          config: config,
          rng: rng,
        );
        expect(scheduled.length, 3);
        expect(scheduled[0], inInclusiveRange(2, 3));
        expect(scheduled[1], inInclusiveRange(4, 5));
        expect(scheduled[2], inInclusiveRange(6, 8));
        expect(scheduled[1] - scheduled[0], greaterThanOrEqualTo(2));
        expect(scheduled[2] - scheduled[1], greaterThanOrEqualTo(2));
        if (scheduled[2] == 8) sawR8Trigger = true;

        var used = const <RoundModifierId>[];
        var normalSince = 0;
        final triggeredRounds = <int>[];
        final triggeredMods = <RoundModifierId>[];

        for (int r = 1; r <= 8; r++) {
          final roll = RoundModifierScheduler.rollForRound(
            config: config,
            nextRound: r,
            scheduledModifierRounds: scheduled,
            usedRoundModifiers: used,
            normalRoundsSinceModifier: normalSince,
            rng: rng,
          );
          used = roll.usedModifiers;
          normalSince = roll.normalRoundsSinceModifier;
          if (r == 1) {
            expect(roll.activeModifier, isNull);
          }
          final mod = roll.activeModifier;
          if (mod != null) {
            triggeredRounds.add(r);
            triggeredMods.add(mod);
            if (!config.isEmberEnabled) {
              expect(mod, isNot(RoundModifierId.emberAirdrop));
            }
            if (r > 5) {
              expect(mod, isNot(RoundModifierId.thinDeckSprint));
            }
            if (r == 8) {
              expect(mod, isNot(RoundModifierId.nightMarket));
              expect(mod, isNot(RoundModifierId.goldTide));
            }
          }
        }
        expect(triggeredRounds, scheduled);
        expect(triggeredMods.toSet().length, 3);
      }
      expect(sawR8Trigger, isTrue);

      // Direct eligibility verification: goldTide excluded on points R8, allowed on points R7 & survival R8
      expect(
        RoundModifierScheduler.eligibleModifiers(
          config: reveriePoints,
          roundNumber: 8,
        ),
        isNot(contains(RoundModifierId.goldTide)),
      );
      expect(
        RoundModifierScheduler.eligibleModifiers(
          config: reveriePoints,
          roundNumber: 7,
        ),
        contains(RoundModifierId.goldTide),
      );
      expect(
        RoundModifierScheduler.eligibleModifiers(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.survival,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          roundNumber: 8,
        ),
        contains(RoundModifierId.goldTide),
      );

      // Catalog text reflects updated emberAirdrop overload & goldTide final-round ban
      final airdropDef = RoundModifierCatalog.byId(
        RoundModifierId.emberAirdrop,
      );
      expect(airdropDef.description, contains('领跑者'));
      expect(airdropDef.description, contains('3 颗'));
      expect(airdropDef.description, contains('4 额外点数'));
      final goldTideDef = RoundModifierCatalog.byId(RoundModifierId.goldTide);
      expect(goldTideDef.description, contains('定轮积分末轮不出现'));
    });

    test('Survival format guarantees R2~3 first modifier, 1..2 normal-round gap, no repeats before cycle reset', () {
      const reverieSurvival = GameBalanceConfig(
        matchFormat: MatchFormat.survival,
        cardPoolMode: CardPoolMode.reverie,
        enableRoundModifiers: true,
      );

      for (int seed = 0; seed < 60; seed++) {
        final rng = Random(seed + 5000);
        var used = const <RoundModifierId>[];
        var normalSince = 0;
        int? lastModRound;
        RoundModifierId? lastMod;
        final allSeen = <RoundModifierId>[];

        for (int r = 1; r <= 24; r++) {
          final roll = RoundModifierScheduler.rollForRound(
            config: reverieSurvival,
            nextRound: r,
            scheduledModifierRounds: const [],
            usedRoundModifiers: used,
            normalRoundsSinceModifier: normalSince,
            rng: rng,
          );
          used = roll.usedModifiers;
          normalSince = roll.normalRoundsSinceModifier;

          if (r == 1) {
            expect(roll.activeModifier, isNull);
            continue;
          }
          final mod = roll.activeModifier;
          if (mod != null) {
            if (lastModRound == null) {
              expect(r, inInclusiveRange(2, 3));
            } else {
              final normalGap = r - lastModRound - 1;
              expect(normalGap, inInclusiveRange(1, 2));
            }
            if (lastMod != null) {
              expect(mod, isNot(lastMod));
            }
            if (r > 5) {
              expect(mod, isNot(RoundModifierId.thinDeckSprint));
            }
            lastModRound = r;
            lastMod = mod;
            allSeen.add(mod);
          }
        }
        // First 8 modifiers (at most 8 eligible after R5) must have zero duplicates
        expect(allSeen.length, greaterThanOrEqualTo(8));
        expect(allSeen.take(8).toSet().length, 8);
      }
    });

    test('《狂欢夜市》 grants 3 free refreshes (4th costs 3g), discounts change packs to 1g across locks/refreshes, and resets next round', () {
      const config = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
        enableRoundModifiers: true,
      );
      const lockedChangeFromPrev = ShopSlot(
        slotIndex: 4,
        kind: ShopItemKind.changePack,
        basePrice: 2,
        purchased: false,
        locked: true,
        changePackType: ChangePackType.enchantment,
      );
      final basePlayer = PlayerState(
        id: 'human',
        name: '夜市测试',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 10,
        permanentDeck: const [
          PlayingCard(id: 'c1', suit: CardSuit.heart, rank: CardRank.five),
          PlayingCard(id: 'c2', suit: CardSuit.spade, rank: CardRank.six),
        ],
        blessings: const [],
        lockedShopSlots: const [lockedChangeFromPrev],
      );
      final ai1 = const PlayerState(
        id: 'ai_1',
        name: 'AI1',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 10,
        permanentDeck: [
          PlayingCard(id: 'a1', suit: CardSuit.club, rank: CardRank.seven),
        ],
        blessings: [],
      );

      final preShopState = GameState(
        config: config,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.roundSettlement,
        activeRoundModifier: RoundModifierId.nightMarket,
        players: [
          basePlayer,
          ai1,
          ai1.copyWith(name: 'AI2', hp: 0, eliminated: true),
          ai1.copyWith(name: 'AI3', hp: 0, eliminated: true),
        ],
      );

      final engine = GameEngine.fromState(preShopState, seed: 303);
      var s = engine.dispatch(
        const ProceedFromSettlementAction(playerId: 'human'),
      );
      expect(s.phase, GamePhase.shop);

      var human = s.playerById('human');
      var shop = human.shopState!;
      expect(shop.freeRefreshesRemaining, 3);
      expect(shop.changePackPriceOverride, 1);
      // Previously locked change pack is normalized to 1g inside 《狂欢夜市》!
      expect(shop.slots[4].kind, ShopItemKind.changePack);
      expect(shop.slots[4].locked, isTrue);
      expect(shop.slots[4].basePrice, 1);

      // 1st, 2nd, 3rd refreshes are all 0 gold, while refreshesDone increments 1 -> 2 -> 3
      final goldStart = human.gold;
      for (int i = 1; i <= 3; i++) {
        s = engine.dispatch(const ShopRefreshAction(playerId: 'human'));
        human = s.playerById('human');
        shop = human.shopState!;
        expect(human.gold, goldStart);
        expect(shop.refreshesDone, i);
        expect(shop.freeRefreshesRemaining, 3 - i);
        expect(shop.changePackPriceOverride, 1);
        expect(shop.slots[4].basePrice, 1);
      }

      // 4th refresh falls through to refreshCosts[3] == 3 gold!
      s = engine.dispatch(const ShopRefreshAction(playerId: 'human'));
      human = s.playerById('human');
      shop = human.shopState!;
      expect(human.gold, goldStart - 3);
      expect(shop.refreshesDone, 4);
      expect(shop.freeRefreshesRemaining, 0);

      // Buying the discounted change pack costs exactly 1 gold
      final goldBeforeBuy = human.gold;
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 4),
      );
      human = s.playerById('human');
      expect(human.gold, goldBeforeBuy - 1);
      s = engine.dispatch(
        const ResolveChangeAction(playerId: 'human', skip: true),
      );

      // Verify a changePack locked during 《狂欢夜市》 restores to 2g in a normal shop
      final restoredNormalShop = ShopGenerator.generateShop(
        player: human,
        roundNumber: 3,
        config: config,
        rng: Random(7),
        lockedSlots: const [
          ShopSlot(
            slotIndex: 4,
            kind: ShopItemKind.changePack,
            basePrice: 1,
            purchased: false,
            locked: true,
            changePackType: ChangePackType.suit,
          ),
        ],
      );
      expect(restoredNormalShop.freeRefreshesRemaining, 0);
      expect(restoredNormalShop.changePackPriceOverride, isNull);
      expect(restoredNormalShop.slots[4].basePrice, 2);

      // AI takes advantage of 《狂欢夜市》 free refreshes when slots aren't worth buying
      final aiWithFreeRefresh = ai1.copyWith(
        gold: 1,
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 6,
              purchased: false,
              blessingId: BlessingId.baoJun,
            ),
          ],
          blessingDiscountActive: false,
          refreshesDone: 2,
          ready: false,
          freeRefreshesRemaining: 1,
          changePackPriceOverride: 1,
        ),
      );
      final aiAct = AiStrategy.decideShopAction(
        state: s.copyWith(players: [human, aiWithFreeRefresh]),
        ai: aiWithFreeRefresh,
        rng: Random(5),
      );
      expect(aiAct, isA<ShopRefreshAction>());
    });
  });

  group('Round Step Cap (maxStepsPerRound = 21)', () {
    test('EngineJson.configToJson/configFromJson round-trips maxStepsPerRound and defaults to 21', () {
      expect(GameBalanceConfig.standard.maxStepsPerRound, 21);

      const custom = GameBalanceConfig(maxStepsPerRound: 15);
      final encoded = EngineJson.configToJson(custom);
      expect(encoded['maxStepsPerRound'], 15);
      final decoded = EngineJson.configFromJson(encoded);
      expect(decoded.maxStepsPerRound, 15);

      final legacy = EngineJson.configFromJson(const {});
      expect(legacy.maxStepsPerRound, 21);
    });

    test('Step 21 completes draws and Retrospect interaction before force-standing remaining active seats, and skips forced logs if all naturally ended', () {
      const retroCard = PlayingCard(
        id: 'r_card',
        suit: CardSuit.heart,
        rank: CardRank.four,
        enchantment: CardEnchantment.retrospect,
      );
      const reserveHuman = PlayingCard(
        id: 'h_res',
        suit: CardSuit.spade,
        rank: CardRank.three,
      );
      const aiDraw1 = PlayingCard(
        id: 'a1_draw',
        suit: CardSuit.club,
        rank: CardRank.two,
      );
      const aiReserve1 = PlayingCard(
        id: 'a1_res',
        suit: CardSuit.diamond,
        rank: CardRank.three,
      );

      final stateAtStep21 = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 21,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 4,
            permanentDeck: [retroCard, reserveHuman],
            drawPile: [retroCard, reserveHuman],
            hand: [
              PlayingCard(id: 'h0', suit: CardSuit.club, rank: CardRank.five),
            ],
            blessings: [],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [aiDraw1, aiReserve1],
            drawPile: [aiDraw1, aiReserve1],
            hand: [
              PlayingCard(id: 'a1_0', suit: CardSuit.heart, rank: CardRank.six),
            ],
            blessings: [],
          ),
          PlayerState(
            id: 'ai_2',
            name: 'AI2',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            drawPile: [],
            hand: [
              PlayingCard(
                id: 'a2_0',
                suit: CardSuit.spade,
                rank: CardRank.nine,
              ),
            ],
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_3',
            name: 'AI3',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            drawPile: [],
            hand: [
              PlayingCard(id: 'a3_0', suit: CardSuit.spade, rank: CardRank.ten),
              PlayingCard(id: 'a3_1', suit: CardSuit.heart, rank: CardRank.ten),
              PlayingCard(id: 'a3_2', suit: CardSuit.club, rank: CardRank.five),
            ],
            busted: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(stateAtStep21, seed: 11);
      var s = engine.dispatch(const DrawCardAction(playerId: 'human'));
      expect(s.phase, GamePhase.stepDecision);
      s = engine.dispatch(const DrawCardAction(playerId: 'ai_1'));
      expect(s.phase, GamePhase.resolvingStep);
      expect(s.revealDrawQueue, const [0, 1]);

      // Seat 0 draws Retrospect card -> must pause for Retrospect interaction before any forced stand.
      s = engine.dispatch(const AdvanceStepRevealAction());
      expect(s.phase, GamePhase.resolvingStep);
      expect(s.stepNumber, 21);
      expect(s.playerById('human').hasPendingInteraction, isTrue);
      expect(
        s.playerById('human').currentInteraction!.kind,
        PendingInteractionKind.retrospectDiscard,
      );
      expect(s.playerById('human').stood, isFalse);

      // Resolving Retrospect keeps seat 1 still queued in revealDrawQueue.
      s = engine.dispatch(
        const ResolveRetrospectAction(playerId: 'human', discard: false),
      );
      expect(s.phase, GamePhase.resolvingStep);
      expect(s.revealDrawQueue, const [1]);
      expect(s.playerById('human').hand.length, 2);
      expect(s.playerById('human').stood, isFalse);

      // Seat 1 finishes drawing -> queue empties at step 21 -> all active seats force-stand into settlingEffects.
      s = engine.dispatch(const AdvanceStepRevealAction());
      expect(s.phase, GamePhase.settlingEffects);
      expect(s.stepNumber, 21);
      expect(s.playerById('human').stood, isTrue);
      expect(s.playerById('human').stepDecision, StepDecision.none);
      expect(s.playerById('human').roundLogs, contains('达到单轮 21 回合上限，强制停牌'));
      expect(s.playerById('ai_1').stood, isTrue);
      expect(s.playerById('ai_1').stepDecision, StepDecision.none);
      expect(s.playerById('ai_1').hand.length, 2);
      expect(s.playerById('ai_1').roundLogs, contains('达到单轮 21 回合上限，强制停牌'));
      expect(
        s.playerById('ai_2').roundLogs.any((l) => l.contains('强制停牌')),
        isFalse,
      );
      expect(s.playerById('ai_3').busted, isTrue);
      expect(
        s.playerById('ai_3').roundLogs.any((l) => l.contains('强制停牌')),
        isFalse,
      );
      expect(
        s.battleLog
            .where((l) => l == '[R2·S21] 达到单轮 21 回合上限，全员强制停牌进入结算')
            .length,
        1,
      );

      final exported = MatchLogExporter.buildDetailedLog(
        s,
        localPlayerId: 'human',
      );
      expect(exported, contains('轮次: 第 2 轮 第 21/21 回合'));

      // Natural stand on step 21 must NOT emit forced-stand logs.
      final naturalEngine = GameEngine.fromState(stateAtStep21, seed: 12);
      var ns = naturalEngine.dispatch(const StandAction(playerId: 'human'));
      ns = naturalEngine.dispatch(const StandAction(playerId: 'ai_1'));
      expect(ns.phase, GamePhase.settlingEffects);
      expect(ns.stepNumber, 21);
      expect(
        ns.playerById('human').roundLogs.any((l) => l.contains('强制停牌')),
        isFalse,
      );
      expect(
        ns.playerById('ai_1').roundLogs.any((l) => l.contains('强制停牌')),
        isFalse,
      );
      expect(ns.battleLog.any((l) => l.contains('强制停牌')), isFalse);
    });

    test('Infinite draw loop (裁军 + 一即为三 + 扩军 + 新兵训练) terminates cleanly at step 21 without deadlock', () {
      final lowDeck = [
        for (int i = 0; i < 6; i++)
          PlayingCard(
            id: 'loop_c_$i',
            suit: CardSuit.values[i % CardSuit.values.length],
            rank: i.isEven ? CardRank.two : CardRank.three,
          ),
      ];
      final loopState = GameState(
        config: const GameBalanceConfig(matchFormat: MatchFormat.points),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 3,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0],
        players: [
          PlayerState(
            id: 'human',
            name: '循环构建者',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 10,
            permanentDeck: lowDeck,
            drawPile: lowDeck,
            hand: const [],
            permanentLimitBonus: 20,
            blessings: const [
              OwnedBlessing(id: BlessingId.caiJun),
              OwnedBlessing(id: BlessingId.yiJiWeiSan),
              OwnedBlessing(id: BlessingId.kuoJun),
              OwnedBlessing(id: BlessingId.xinBingXunLian),
            ],
          ),
          const PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            drawPile: [],
            hand: [
              PlayingCard(id: 's1', suit: CardSuit.spade, rank: CardRank.ten),
            ],
            stood: true,
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_2',
            name: 'AI2',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            drawPile: [],
            hand: [
              PlayingCard(id: 's2', suit: CardSuit.heart, rank: CardRank.ten),
            ],
            stood: true,
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_3',
            name: 'AI3',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            drawPile: [],
            hand: [
              PlayingCard(id: 's3', suit: CardSuit.club, rank: CardRank.ten),
            ],
            stood: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(loopState, seed: 2026);
      var s = engine.state;
      int guard = 0;
      while (s.phase != GamePhase.settlingEffects && guard < 200) {
        guard++;
        final human = s.playerById('human');
        if (human.hasPendingInteraction) {
          final inter = human.currentInteraction!;
          if (inter.kind == PendingInteractionKind.retrospectDiscard) {
            s = engine.dispatch(
              const ResolveRetrospectAction(playerId: 'human', discard: false),
            );
          } else if (inter.kind == PendingInteractionKind.enlistmentInspect) {
            s = engine.dispatch(
              ResolveEnlistmentAction(
                playerId: 'human',
                chosenCardId: inter.cardCandidates.first.id,
              ),
            );
          }
        } else if (s.phase == GamePhase.resolvingStep) {
          s = engine.dispatch(const AdvanceStepRevealAction());
        } else if (s.phase == GamePhase.stepDecision) {
          s = engine.dispatch(const DrawCardAction(playerId: 'human'));
        } else {
          break;
        }
      }

      expect(guard, lessThan(200));
      expect(s.phase, GamePhase.settlingEffects);
      expect(s.stepNumber, 21);
      final humanAfter = s.playerById('human');
      expect(humanAfter.busted, isFalse);
      expect(humanAfter.stood, isTrue);
      expect(humanAfter.drawPile, isNotEmpty);
      expect(humanAfter.hand.length, lessThanOrEqualTo(3));
      expect(humanAfter.roundLogs, contains('达到单轮 21 回合上限，强制停牌'));
      expect(s.battleLog, contains('[R3·S21] 达到单轮 21 回合上限，全员强制停牌进入结算'));
    });
  });

  group('Blind Box Per-Seat Settlement Reveal (T3a)', () {
    test('isPlayerBlindHiddenFor & hasAnyBlindHiddenOpponentFor act as single source of truth across all phases', () {
      final baseState = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        activeRoundModifier: RoundModifierId.blindBoxTable,
        players: const [
          PlayerState(
            id: 'p0',
            name: '本机',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 3,
            permanentDeck: [],
            blessings: [],
          ),
          PlayerState(
            id: 'p1',
            name: '对手一',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [],
            blessings: [],
          ),
          PlayerState(
            id: 'p2',
            name: '对手二',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );

      // Mid-round: self is never hidden, all opponents are hidden.
      expect(baseState.isPlayerBlindHiddenFor('p0', 'p0'), isFalse);
      expect(baseState.isPlayerBlindHiddenFor('p1', 'p0'), isTrue);
      expect(baseState.isPlayerBlindHiddenFor('p2', 'p0'), isTrue);
      expect(baseState.hasAnyBlindHiddenOpponentFor('p0'), isTrue);

      final resolving = baseState.copyWith(phase: GamePhase.resolvingStep);
      expect(resolving.isPlayerBlindHiddenFor('p1', 'p0'), isTrue);
      expect(resolving.hasAnyBlindHiddenOpponentFor('p0'), isTrue);

      // Settling: unrevealed opponents stay hidden; revealed opponents unseal one by one.
      final settlingEmpty = baseState.copyWith(
        phase: GamePhase.settlingEffects,
        blindRevealedPlayerIds: const [],
      );
      expect(settlingEmpty.isPlayerBlindHiddenFor('p0', 'p0'), isFalse);
      expect(settlingEmpty.isPlayerBlindHiddenFor('p1', 'p0'), isTrue);
      expect(settlingEmpty.isPlayerBlindHiddenFor('p2', 'p0'), isTrue);
      expect(settlingEmpty.hasAnyBlindHiddenOpponentFor('p0'), isTrue);

      final settlingPartial = settlingEmpty.copyWith(
        blindRevealedPlayerIds: const ['p1'],
      );
      expect(settlingPartial.isPlayerBlindHiddenFor('p1', 'p0'), isFalse);
      expect(settlingPartial.isPlayerBlindHiddenFor('p2', 'p0'), isTrue);
      expect(settlingPartial.hasAnyBlindHiddenOpponentFor('p0'), isTrue);

      final settlingAllOpps = settlingEmpty.copyWith(
        blindRevealedPlayerIds: const ['p1', 'p2'],
      );
      expect(settlingAllOpps.isPlayerBlindHiddenFor('p1', 'p0'), isFalse);
      expect(settlingAllOpps.isPlayerBlindHiddenFor('p2', 'p0'), isFalse);
      expect(settlingAllOpps.hasAnyBlindHiddenOpponentFor('p0'), isFalse);

      // Post-settlement phases never hide.
      for (final phase in [
        GamePhase.roundSettlement,
        GamePhase.shop,
        GamePhase.matchOver,
      ]) {
        final s = settlingEmpty.copyWith(phase: phase);
        expect(s.isPlayerBlindHiddenFor('p1', 'p0'), isFalse);
        expect(s.hasAnyBlindHiddenOpponentFor('p0'), isFalse);
      }

      // Non-blind round never hides.
      final normalRound = baseState.copyWith(clearActiveRoundModifier: true);
      expect(normalRound.isPlayerBlindHiddenFor('p1', 'p0'), isFalse);
      expect(normalRound.hasAnyBlindHiddenOpponentFor('p0'), isFalse);
    });

    test('Final draw transitioning into settlingEffects never leaks unrevealed opponent hands or draw events', () {
      const oppInitialCard = PlayingCard(
        id: 'opp_c1',
        suit: CardSuit.heart,
        rank: CardRank.king,
        enchantment: CardEnchantment.gold,
      );
      const oppBustCard = PlayingCard(
        id: 'opp_c2',
        suit: CardSuit.diamond,
        rank: CardRank.queen,
      );
      const oppThirdCard = PlayingCard(
        id: 'opp_c3',
        suit: CardSuit.club,
        rank: CardRank.ten,
      );
      const oppStoodCard = PlayingCard(
        id: 'opp2_c1',
        suit: CardSuit.spade,
        rank: CardRank.nine,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const humanCard = PlayingCard(
        id: 'hum_c1',
        suit: CardSuit.heart,
        rank: CardRank.ten,
      );

      final preFinalDraw = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 1,
        phase: GamePhase.resolvingStep,
        activeRoundModifier: RoundModifierId.blindBoxTable,
        revealDrawQueue: const [1],
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 3,
            permanentDeck: [humanCard],
            drawPile: [],
            hand: [humanCard],
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_1',
            name: '对手甲',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [oppInitialCard, oppBustCard, oppThirdCard],
            drawPile: [oppThirdCard],
            hand: [oppInitialCard, oppBustCard],
            blessings: [],
          ),
          PlayerState(
            id: 'ai_2',
            name: '对手乙',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [oppStoodCard],
            drawPile: [],
            hand: [oppStoodCard],
            stood: true,
            roundPointAdjustment: 4,
            sevenTransgressionCount: 1,
            blessings: [],
            roundLogs: ['抽到 ♠9'],
          ),
          PlayerState(
            id: 'ai_3',
            name: '对手丙',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [],
            drawPile: [],
            hand: [
              PlayingCard(id: 'a3_1', suit: CardSuit.club, rank: CardRank.king),
              PlayingCard(
                id: 'a3_2',
                suit: CardSuit.heart,
                rank: CardRank.queen,
              ),
              PlayingCard(
                id: 'a3_3',
                suit: CardSuit.spade,
                rank: CardRank.five,
              ),
            ],
            busted: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(preFinalDraw, seed: 42);
      final afterFinalDraw = engine.dispatch(const AdvanceStepRevealAction());

      // Transitioned immediately into settlingEffects, with zero seats revealed yet!
      expect(afterFinalDraw.phase, GamePhase.settlingEffects);
      expect(afterFinalDraw.blindRevealedPlayerIds, isEmpty);
      expect(afterFinalDraw.playerById('ai_1').busted, isTrue);

      final projected = StateProjector.projectForViewer(
        afterFinalDraw,
        'human',
      );
      // All opponents (including newly busted ai_1, stood ai_2, already-busted ai_3) stay redacted!
      for (final oppId in const ['ai_1', 'ai_2', 'ai_3']) {
        final opp = projected.playerById(oppId);
        expect(opp.hand.every((c) => c.isBlindHidden), isTrue);
        expect(opp.roundLogs, isEmpty);
      }
      expect(projected.playerById('ai_1').hand.first.id, 'opp_c1');
      expect(
        projected.playerById('ai_1').hand.first.enchantment,
        CardEnchantment.gold,
      );
      expect(projected.playerById('ai_2').hand.single.enchantment, isNull);
      expect(projected.playerById('ai_2').roundPointAdjustment, 0);
      expect(projected.playerById('ai_2').sevenTransgressionCount, 0);

      // Final draw & bust events in lastDispatchEvents are also redacted!
      final drawEv = projected.lastDispatchEvents.firstWhere(
        (e) => e.timing == TriggerTiming.cardDraw,
      );
      expect(drawEv.sourceName, '抽牌（暗牌）');
      expect(drawEv.isBlindCardReveal, isTrue);
      expect(drawEv.seatDeltas.single.snapshot?.currentPoints, 0);
      final bustEv = projected.lastDispatchEvents.firstWhere(
        (e) => e.timing == TriggerTiming.bust,
      );
      expect(bustEv.effects.single.label, '点数超出上限');
      expect(bustEv.seatDeltas.single.snapshot?.busted, isTrue);
      expect(bustEv.seatDeltas.single.snapshot?.currentPoints, 0);

      // Current-round battle log stays redacted for opponents.
      expect(
        projected.battleLog.any(
          (l) => l.contains('♣10') || l.contains('30/21'),
        ),
        isFalse,
      );
    });

    test('AdvanceSettlementStepAction reveals clockwise one seat at a time before blessings, including busted opponents and self, and round-trips EngineJson', () {
      const demonJ = PlayingCard(
        id: 'd_j',
        suit: CardSuit.spade,
        rank: CardRank.jack,
      );
      const demonQ = PlayingCard(
        id: 'd_q',
        suit: CardSuit.heart,
        rank: CardRank.queen,
      );
      const demonK = PlayingCard(
        id: 'd_k',
        suit: CardSuit.club,
        rank: CardRank.king,
      );
      const sevenCard = PlayingCard(
        id: 's_7',
        suit: CardSuit.heart,
        rank: CardRank.seven,
      );
      const tenCard = PlayingCard(
        id: 's_10',
        suit: CardSuit.diamond,
        rank: CardRank.ten,
      );
      const busted1 = PlayingCard(
        id: 'b_1',
        suit: CardSuit.spade,
        rank: CardRank.king,
      );
      const busted2 = PlayingCard(
        id: 'b_2',
        suit: CardSuit.heart,
        rank: CardRank.queen,
      );
      const busted3 = PlayingCard(
        id: 'b_3',
        suit: CardSuit.club,
        rank: CardRank.five,
      );
      const human1 = PlayingCard(
        id: 'h_1',
        suit: CardSuit.heart,
        rank: CardRank.nine,
      );
      const human2 = PlayingCard(
        id: 'h_2',
        suit: CardSuit.spade,
        rank: CardRank.eight,
      );

      final settlingStart = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 3,
        stepNumber: 4,
        startingPlayerIndex: 1,
        activePointerSeatIndex: 1,
        phase: GamePhase.settlingEffects,
        activeRoundModifier: RoundModifierId.blindBoxTable,
        settleQueue: const [1, 2, 3, 0],
        blindRevealedPlayerIds: const [],
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 4,
            permanentDeck: [human1, human2],
            hand: [human1, human2],
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_1',
            name: '魔王席',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 8,
            gold: 4,
            permanentDeck: [demonJ, demonQ, demonK],
            hand: [demonJ, demonQ, demonK],
            permanentLimitBonus: 14,
            roundExtraPoints: 3,
            stood: true,
            blessings: [OwnedBlessing(id: BlessingId.sanWeiMoWang)],
          ),
          PlayerState(
            id: 'ai_2',
            name: '膨胀席',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [sevenCard, tenCard],
            hand: [sevenCard, tenCard],
            stood: true,
            blessings: [OwnedBlessing(id: BlessingId.qiDePengZhang)],
          ),
          PlayerState(
            id: 'ai_3',
            name: '爆牌席',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [busted1, busted2, busted3],
            hand: [busted1, busted2, busted3],
            roundExtraPoints: 5,
            busted: true,
            blessings: [],
          ),
        ],
      );

      // Empty blindRevealedPlayerIds is omitted from JSON and defaults to empty.
      final emptyJson = EngineJson.gameStateToJson(settlingStart);
      expect(emptyJson.containsKey('blindRevealedPlayerIds'), isFalse);
      expect(
        EngineJson.gameStateFromJson(emptyJson).blindRevealedPlayerIds,
        isEmpty,
      );

      final engine = GameEngine.fromState(settlingStart, seed: 99);

      // Step 1: Seat 1 (ai_1, 三位魔王) reveals BEFORE 三位魔王 fires.
      final s1 = engine.dispatch(const AdvanceSettlementStepAction());
      expect(s1.blindRevealedPlayerIds, const ['ai_1']);
      expect(s1.lastDispatchEvents.length, 2);
      final reveal1 = s1.lastDispatchEvents[0];
      expect(reveal1.playerId, 'ai_1');
      expect(reveal1.timing, TriggerTiming.settlement);
      expect(reveal1.modifierId, RoundModifierId.blindBoxTable);
      expect(reveal1.sourceName, '盲盒揭晓');
      expect(reveal1.sourceSubtitle, '异变 · 逐席亮牌');
      expect(reveal1.effects.map((e) => e.label).toList(), const [
        '亮牌基础点数 30 / 上限 35',
        '已有额外点数 +3',
      ]);
      expect(reveal1.seatDeltas.single.snapshot?.currentPoints, 30);
      expect(reveal1.seatDeltas.single.snapshot?.pointLimit, 35);
      expect(reveal1.seatDeltas.single.snapshot?.extraPoints, 3);
      expect(reveal1.seatDeltas.single.snapshot?.busted, isFalse);

      final demonEv = s1.lastDispatchEvents[1];
      expect(demonEv.blessingId, BlessingId.sanWeiMoWang);
      expect(demonEv.seatDeltas.single.snapshot?.currentPoints, 66);

      // EngineJson round-trip preserves blindRevealedPlayerIds.
      final s1Json = EngineJson.gameStateToJson(s1);
      expect(s1Json['blindRevealedPlayerIds'], const ['ai_1']);
      expect(
        EngineJson.gameStateFromJson(s1Json).blindRevealedPlayerIds,
        const ['ai_1'],
      );

      // Projection after Step 1: ai_1 is unmasked, ai_2 & busted ai_3 remain masked!
      final view1 = StateProjector.projectForViewer(s1, 'human');
      expect(
        view1.playerById('ai_1').hand.every((c) => !c.isBlindHidden),
        isTrue,
      );
      expect(view1.playerById('ai_1').hand[0].rank, CardRank.jack);
      expect(
        view1.playerById('ai_2').hand.every((c) => c.isBlindHidden),
        isTrue,
      );
      expect(
        view1.playerById('ai_3').hand.every((c) => c.isBlindHidden),
        isTrue,
      );
      expect(
        view1.lastDispatchEvents[0].seatDeltas.single.snapshot?.currentPoints,
        30,
      );
      expect(
        view1.lastDispatchEvents[1].seatDeltas.single.snapshot?.currentPoints,
        66,
      );

      // Cross-seat event projection during settlingEffects keeps revealed ai_1 delta
      // intact while stripping unrevealed ai_2 delta points.
      final multiSeatEv = TriggerEvent(
        id: 'ev_cross',
        seatIndex: 1,
        playerId: 'ai_1',
        playerName: '魔王席',
        timing: TriggerTiming.settlement,
        sourceName: '测试跨席',
        sourceSubtitle: '测试',
        effects: const [],
        seatDeltas: const [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'ai_1',
            scoreDelta: 5,
            snapshot: VisualSeatSnapshot(
              currentPoints: 30,
              pointLimit: 35,
              extraPoints: 3,
              busted: false,
            ),
          ),
          TriggerSeatDelta(
            seatIndex: 2,
            playerId: 'ai_2',
            scoreDelta: 4,
            limitDelta: 2,
            snapshot: VisualSeatSnapshot(
              currentPoints: 17,
              pointLimit: 23,
              extraPoints: 2,
              busted: false,
            ),
          ),
        ],
      );
      final projectedCross = StateProjector.projectEventsForViewer(s1, [
        multiSeatEv,
      ], 'human').single;
      expect(projectedCross.seatDeltas[0].scoreDelta, 5);
      expect(projectedCross.seatDeltas[0].snapshot?.currentPoints, 30);
      expect(projectedCross.seatDeltas[1].scoreDelta, isNull);
      expect(projectedCross.seatDeltas[1].limitDelta, 2);
      expect(projectedCross.seatDeltas[1].snapshot?.currentPoints, 0);
      expect(projectedCross.seatDeltas[1].snapshot?.extraPoints, 0);
      expect(projectedCross.seatDeltas[1].snapshot?.pointLimit, 23);

      // Step 2: Seat 2 (ai_2, 7的膨胀) reveals with pre-deletion basePoints 17 BEFORE 7的膨胀 fires.
      final s2 = engine.dispatch(const AdvanceSettlementStepAction());
      expect(s2.blindRevealedPlayerIds, const ['ai_1', 'ai_2']);
      expect(s2.lastDispatchEvents.length, 2);
      final reveal2 = s2.lastDispatchEvents[0];
      expect(reveal2.playerId, 'ai_2');
      expect(reveal2.timing, TriggerTiming.settlement);
      expect(reveal2.modifierId, RoundModifierId.blindBoxTable);
      expect(reveal2.effects.single.label, '亮牌基础点数 17 / 上限 21');
      expect(reveal2.seatDeltas.single.snapshot?.currentPoints, 17);
      expect(reveal2.seatDeltas.single.snapshot?.extraPoints, 0);
      expect(s2.lastDispatchEvents[1].blessingId, BlessingId.qiDePengZhang);
      expect(s2.lastDispatchEvents[1].removedCardIds, const ['s_10']);
      expect(
        s2.lastDispatchEvents[1].seatDeltas.single.snapshot?.currentPoints,
        7,
      );

      final view2 = StateProjector.projectForViewer(s2, 'human');
      expect(
        view2.playerById('ai_2').hand.every((c) => !c.isBlindHidden),
        isTrue,
      );
      expect(
        view2.playerById('ai_3').hand.every((c) => c.isBlindHidden),
        isTrue,
      );

      // Step 3: Seat 3 (ai_3, busted) reveals with busted label and 0 points/extra snapshot.
      final s3 = engine.dispatch(const AdvanceSettlementStepAction());
      expect(s3.blindRevealedPlayerIds, const ['ai_1', 'ai_2', 'ai_3']);
      expect(s3.lastDispatchEvents.length, 1);
      final reveal3 = s3.lastDispatchEvents.single;
      expect(reveal3.playerId, 'ai_3');
      expect(reveal3.timing, TriggerTiming.settlement);
      expect(reveal3.modifierId, RoundModifierId.blindBoxTable);
      expect(reveal3.effects.single.label, '本轮已爆牌 · 翻开 3 张手牌');
      expect(reveal3.seatDeltas.single.snapshot?.currentPoints, 0);
      expect(reveal3.seatDeltas.single.snapshot?.extraPoints, 0);
      expect(reveal3.seatDeltas.single.snapshot?.busted, isTrue);

      final view3 = StateProjector.projectForViewer(s3, 'human');
      expect(
        view3.playerById('ai_3').hand.every((c) => !c.isBlindHidden),
        isTrue,
      );
      expect(view3.hasAnyBlindHiddenOpponentFor('human'), isFalse);

      // Step 4: Seat 0 (human, self) also emits its own reveal event for uniform 4-seat pacing.
      final s4 = engine.dispatch(const AdvanceSettlementStepAction());
      expect(s4.blindRevealedPlayerIds, const [
        'ai_1',
        'ai_2',
        'ai_3',
        'human',
      ]);
      expect(s4.lastDispatchEvents.length, 1);
      final reveal4 = s4.lastDispatchEvents.single;
      expect(reveal4.playerId, 'human');
      expect(reveal4.timing, TriggerTiming.settlement);
      expect(reveal4.modifierId, RoundModifierId.blindBoxTable);
      expect(reveal4.effects.single.label, '亮牌基础点数 17 / 上限 21');
      expect(reveal4.seatDeltas.single.snapshot?.currentPoints, 17);

      // Step 5: Queue empty -> finalizes into roundSettlement.
      final s5 = engine.dispatch(const AdvanceSettlementStepAction());
      expect(s5.phase, GamePhase.roundSettlement);
    });
  });
}
