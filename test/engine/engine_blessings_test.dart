import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:carrotjack/engine/ai/ai_strategy.dart';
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
import 'package:carrotjack/engine/rules/blessing_effects.dart';
import 'package:carrotjack/engine/rules/ember_rules.dart';
import 'package:carrotjack/engine/rules/score_calculator.dart';

void main() {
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
        const PlayingCard(
          id: 'c3',
          suit: CardSuit.diamond,
          rank: CardRank.nine,
        ),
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

    test(
      '孤注一掷 blocks all gold gain while giving +6 limit and +6 extra points',
      () {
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
      },
    );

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
        hand: [PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.ten)],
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

    test(
      '黄金/王国 emit subjectCardId for consume-flip & 7的膨胀 emits removedCardIds',
      () {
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
        const sevenCard = PlayingCard(
          id: 's7',
          suit: CardSuit.club,
          rank: CardRank.seven,
        );
        const badA = PlayingCard(
          id: 'b1',
          suit: CardSuit.spade,
          rank: CardRank.five,
        );
        const badB = PlayingCard(
          id: 'b2',
          suit: CardSuit.diamond,
          rank: CardRank.nine,
        );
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
      },
    );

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
      final hxEv = hxEvents.firstWhere(
        (e) => e.blessingId == BlessingId.huanXue,
      );
      expect(hxEv.cardMutations.length, 1);
      expect(hxEv.cardMutations.single.before.rank, CardRank.eight);
      expect(hxEv.cardMutations.single.after.rank, CardRank.seven);

      // 2. 传承 on consecutive face card without enchantment emits null -> gold
      const firstFace = PlayingCard(
        id: 'cc_j',
        suit: CardSuit.spade,
        rank: CardRank.jack,
      );
      const secondFace = PlayingCard(
        id: 'cc_k',
        suit: CardSuit.heart,
        rank: CardRank.king,
      );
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
      final ccEv = ccEvents.firstWhere(
        (e) => e.blessingId == BlessingId.chuanCheng,
      );
      expect(ccEv.cardMutations.length, 1);
      expect(ccEv.cardMutations.single.before.enchantment, isNull);
      expect(ccEv.cardMutations.single.after.enchantment, CardEnchantment.gold);

      // 3. 众魂 + 7的赠物 in settlement chain before -> mid -> after cleanly
      const c7a = PlayingCard(
        id: 's_7a',
        suit: CardSuit.heart,
        rank: CardRank.seven,
      );
      const c7b = PlayingCard(
        id: 's_7b',
        suit: CardSuit.club,
        rank: CardRank.seven,
      );
      const c2 = PlayingCard(
        id: 's_2',
        suit: CardSuit.spade,
        rank: CardRank.two,
      );
      const c3 = PlayingCard(
        id: 's_3',
        suit: CardSuit.diamond,
        rank: CardRank.three,
      );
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
      final zhongHunEv = settleEvents.firstWhere(
        (e) => e.blessingId == BlessingId.zhongHun,
      );
      expect(zhongHunEv.cardMutations.length, 4);
      expect(
        zhongHunEv.cardMutations.every(
          (m) => m.before.enchantment == null && m.after.enchantment != null,
        ),
        isTrue,
      );
      final giftEv = settleEvents.firstWhere(
        (e) => e.blessingId == BlessingId.qiDeZengWu,
      );
      final zhongHunAfterById = {
        for (final m in zhongHunEv.cardMutations) m.cardId: m.after,
      };
      for (final m in giftEv.cardMutations) {
        expect(m.before.enchantment, zhongHunAfterById[m.cardId]?.enchantment);
        expect(m.after.enchantment, CardEnchantment.gold);
      }
      expect(
        settled.player.hand
            .where((c) => c.isSeven)
            .every((c) => c.enchantment == CardEnchantment.gold),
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
      expect(afterDiscard.humanPlayer.discardedThisRound.map((c) => c.id), [
        'rc1',
      ]);
      expect(afterDiscard.lastDispatchEvents.length, 1);
      final discardEv = afterDiscard.lastDispatchEvents.first;
      expect(discardEv.sourceName, '附术·回溯');
      expect(discardEv.enchantment, CardEnchantment.retrospect);
      expect(discardEv.discardedCard?.id, 'rc1');
      expect(discardEv.discardedHandIndex, isNull);

      // 裁军 dropping 1st card emits discardedCard + discardedHandIndex == 0
      final rt = makeRt();
      const c1 = PlayingCard(
        id: 'cj1',
        suit: CardSuit.spade,
        rank: CardRank.nine,
      );
      const c2 = PlayingCard(
        id: 'cj2',
        suit: CardSuit.heart,
        rank: CardRank.five,
      );
      const c3 = PlayingCard(
        id: 'cj3',
        suit: CardSuit.club,
        rank: CardRank.six,
      );
      const c4 = PlayingCard(
        id: 'cj4',
        suit: CardSuit.diamond,
        rank: CardRank.ten,
      );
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
      const deckCard = PlayingCard(
        id: 'd1',
        suit: CardSuit.club,
        rank: CardRank.four,
      );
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

    test('回溯 triggers all on-draw blessings before decision, defers 裁军/scoring/bust to keep, and never double-triggers', () {
      const h1 = PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.two);
      const h2 = PlayingCard(
        id: 'h2',
        suit: CardSuit.spade,
        rank: CardRank.three,
      );
      const h3 = PlayingCard(
        id: 'h3',
        suit: CardSuit.diamond,
        rank: CardRank.four,
      );
      const retroHeartSix = PlayingCard(
        id: 'rc_h6',
        suit: CardSuit.heart,
        rank: CardRank.six,
        enchantment: CardEnchantment.retrospect,
      );
      const filler = PlayingCard(
        id: 'f1',
        suit: CardSuit.club,
        rank: CardRank.two,
      );

      GameState makeRetroState({required List<OwnedBlessing> blessings}) =>
          GameState(
            config: GameBalanceConfig.standard,
            aiDifficulty: AiDifficulty.normal,
            roundNumber: 1,
            stepNumber: 2,
            startingPlayerIndex: 0,
            activePointerSeatIndex: 0,
            phase: GamePhase.resolvingStep,
            revealDrawQueue: const [0],
            players: [
              PlayerState(
                id: 'human',
                name: '管理员',
                seatIndex: 0,
                seatType: SeatType.human,
                hp: 10,
                gold: 0,
                permanentDeck: const [h1, h2, h3, retroHeartSix, filler],
                drawPile: const [retroHeartSix, filler],
                hand: const [h1, h2, h3],
                blessings: blessings,
              ),
              const PlayerState(
                id: 'ai_1',
                name: 'AI1',
                seatIndex: 1,
                seatType: SeatType.ai,
                hp: 10,
                gold: 0,
                permanentDeck: [filler],
                drawPile: [filler],
                blessings: [],
              ),
            ],
          );

      // Case A: Draw 回溯 ♥6 with 换血 + 绯色之形 + 忌惮 + 裁军 -> discard keeps blessings & does NOT trigger 裁军
      final engineDiscard = GameEngine.fromState(
        makeRetroState(
          blessings: const [
            OwnedBlessing(id: BlessingId.huanXue),
            OwnedBlessing(id: BlessingId.feiSeZhiXing),
            OwnedBlessing(id: BlessingId.jiDan),
            OwnedBlessing(id: BlessingId.caiJun),
          ],
        ),
        seed: 11,
      );
      final afterDraw = engineDiscard.dispatch(const AdvanceStepRevealAction());
      final pAfterDraw = afterDraw.humanPlayer;
      // Card is still unseated (not in hand) and 裁军 has NOT dropped h1 yet
      expect(pAfterDraw.hand.map((c) => c.id), ['h1', 'h2', 'h3']);
      expect(
        pAfterDraw.currentInteraction?.kind,
        PendingInteractionKind.retrospectDiscard,
      );
      // 换血 mutated ♥6 -> ♥5 in permanentDeck AND in pending interaction candidate
      expect(
        pAfterDraw.currentInteraction?.cardCandidates.first.effectiveValue,
        5,
      );
      expect(
        pAfterDraw.permanentDeck
            .firstWhere((c) => c.id == 'rc_h6')
            .effectiveValue,
        5,
      );
      // 忌惮 (+2 all) + 绯色之形 (+1 heart) already applied before modal!
      expect(pAfterDraw.roundLimitBonus, 3);
      expect(afterDraw.players[1].roundLimitBonus, 2);
      // Events order: cardDraw preview first, then 换血 (with mutation & 0 scoreDelta), 忌惮, 绯色之形
      expect(afterDraw.lastDispatchEvents.first.timing, TriggerTiming.cardDraw);
      final hxEv = afterDraw.lastDispatchEvents.firstWhere(
        (e) => e.blessingId == BlessingId.huanXue,
      );
      expect(hxEv.cardMutations.length, 1);
      expect(hxEv.cardMutations.first.before.effectiveValue, 6);
      expect(hxEv.cardMutations.first.after.effectiveValue, 5);
      expect(hxEv.seatDeltas.first.scoreDelta, 0);

      final afterDiscard = engineDiscard.dispatch(
        const ResolveRetrospectAction(playerId: 'human', discard: true),
      );
      // Discarding preserves 3-card hand untouched (裁军 did NOT fire) & preserves all draw blessings
      expect(afterDiscard.humanPlayer.hand.map((c) => c.id), [
        'h1',
        'h2',
        'h3',
      ]);
      expect(afterDiscard.humanPlayer.discardedThisRound.map((c) => c.id), [
        'rc_h6',
      ]);
      expect(afterDiscard.humanPlayer.roundLimitBonus, 3);
      expect(afterDiscard.humanPlayer.busted, isFalse);

      // Case B: Keep -> seats mutated ♥5, triggers 裁军 (drops h1), does NOT double-trigger 换血/忌惮/绯色之形
      final engineKeep = GameEngine.fromState(
        makeRetroState(
          blessings: const [
            OwnedBlessing(id: BlessingId.huanXue),
            OwnedBlessing(id: BlessingId.feiSeZhiXing),
            OwnedBlessing(id: BlessingId.jiDan),
            OwnedBlessing(id: BlessingId.caiJun),
          ],
        ),
        seed: 11,
      );
      engineKeep.dispatch(const AdvanceStepRevealAction());
      final afterKeep = engineKeep.dispatch(
        const ResolveRetrospectAction(playerId: 'human', discard: false),
      );
      expect(afterKeep.humanPlayer.hand.map((c) => c.id), [
        'h2',
        'h3',
        'rc_h6',
      ]);
      expect(afterKeep.humanPlayer.hand.last.effectiveValue, 5);
      expect(afterKeep.humanPlayer.discardedThisRound.map((c) => c.id), ['h1']);
      // No double trigger: limit bonus stays +3 (not +6), ♥5 stays 5 (not 4)
      expect(afterKeep.humanPlayer.roundLimitBonus, 3);
      expect(afterKeep.players[1].roundLimitBonus, 2);
      expect(
        afterKeep.lastDispatchEvents.any(
          (e) => e.blessingId == BlessingId.caiJun,
        ),
        isTrue,
      );
      expect(
        afterKeep.lastDispatchEvents.any(
          (e) => e.blessingId == BlessingId.huanXue,
        ),
        isFalse,
      );
    });

    test('回溯 triggers 列王 when unseated and evaluates bust after discard if 虚张声势 lowers limit below hand', () {
      const faceK = PlayingCard(
        id: 'fk',
        suit: CardSuit.spade,
        rank: CardRank.king,
      );
      const retroQ = PlayingCard(
        id: 'rq',
        suit: CardSuit.heart,
        rank: CardRank.queen,
        enchantment: CardEnchantment.retrospect,
      );
      const nineA = PlayingCard(
        id: 'n9a',
        suit: CardSuit.spade,
        rank: CardRank.nine,
      );
      const nineB = PlayingCard(
        id: 'n9b',
        suit: CardSuit.club,
        rank: CardRank.nine,
      );
      const filler = PlayingCard(
        id: 'f2',
        suit: CardSuit.diamond,
        rank: CardRank.two,
      );

      // 1. 列王 triggers on unseated face-card 回溯 draw even if player discards it
      final lieWangEngine = GameEngine.fromState(
        GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 2,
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
              gold: 0,
              permanentDeck: [faceK, retroQ, filler],
              drawPile: [retroQ, filler],
              hand: [faceK],
              blessings: [OwnedBlessing(id: BlessingId.lieWang)],
            ),
          ],
        ),
        seed: 5,
      );
      final lwDraw = lieWangEngine.dispatch(const AdvanceStepRevealAction());
      expect(lwDraw.humanPlayer.roundLimitBonus, 3);
      expect(lwDraw.humanPlayer.gold, 1);
      expect(lwDraw.humanPlayer.lieWangTriggersThisRound, 1);
      final lwDiscard = lieWangEngine.dispatch(
        const ResolveRetrospectAction(playerId: 'human', discard: true),
      );
      expect(lwDiscard.humanPlayer.roundLimitBonus, 3);
      expect(lwDiscard.humanPlayer.gold, 1);

      // 2. 虚张声势 (-5 limit on draw): hand is 18/21 -> limit drops to 16; not busted until decision,
      //    and discarding still evaluates bust (18 > 16)
      final xzsEngine = GameEngine.fromState(
        GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 2,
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
              gold: 0,
              permanentDeck: [nineA, nineB, retroQ, filler],
              drawPile: [retroQ, filler],
              hand: [nineA, nineB],
              blessings: [OwnedBlessing(id: BlessingId.xuZhangShengShi)],
            ),
          ],
        ),
        seed: 5,
      );
      final xzsDraw = xzsEngine.dispatch(const AdvanceStepRevealAction());
      expect(xzsDraw.humanPlayer.roundLimitBonus, -5);
      expect(xzsDraw.humanPlayer.busted, isFalse);
      final xzsDiscard = xzsEngine.dispatch(
        const ResolveRetrospectAction(playerId: 'human', discard: true),
      );
      expect(xzsDiscard.humanPlayer.busted, isTrue);
      expect(xzsDiscard.humanPlayer.stood, isTrue);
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
      const cSeven = PlayingCard(
        id: 's7',
        suit: CardSuit.club,
        rank: CardRank.seven,
      );
      const cJack = PlayingCard(
        id: 'fj',
        suit: CardSuit.heart,
        rank: CardRank.jack,
      );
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
      expect(
        settledLianYin.player.gold,
        4,
      ); // 众王之礼 (+2 for 1 face) + 7的赠物 (+2 for initial 7)
      expect(lianYinEvents.map((e) => e.sourceName).toList(), [
        '众王之礼',
        '联姻',
        '7的赠物',
      ]);
      expect(
        settledLianYin.player.permanentDeck.every((c) => c.isFaceCard),
        isTrue,
      );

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
      expect(
        settledCombo.player.gold,
        0,
      ); // cJack deleted in Stage 1 -> 众王之礼 sees 0 faces
      expect(comboEvents.map((e) => e.sourceName).toList(), ['7的膨胀', '联姻']);
      expect(comboEvents.first.seatDeltas.single.scoreDelta, -10);
      expect(comboEvents.first.seatDeltas.single.snapshot?.currentPoints, 7);
      // 7的膨胀 removed cJack, did not add 2 sevens, and 联姻 converted the remaining s7 in deck
      expect(settledCombo.player.permanentDeck.map((c) => c.id).toList(), [
        's7',
      ]);
      expect(settledCombo.player.permanentDeck.single.isFaceCard, isTrue);
    });

    test('7的膨胀 Stage 1 deletion recalculates points for 7的解放 & updates roundSettlement handSnapshot', () {
      // Subcase 1: [7, 6, 8] = 21 -> deletes 6 & 8 -> drops to 7 (does NOT trigger 7的解放)
      final rt1 = makeRt(11);
      const s7 = PlayingCard(
        id: 's7',
        suit: CardSuit.club,
        rank: CardRank.seven,
      );
      const n6 = PlayingCard(
        id: 'n6',
        suit: CardSuit.heart,
        rank: CardRank.six,
      );
      const n8 = PlayingCard(
        id: 'n8',
        suit: CardSuit.spade,
        rank: CardRank.eight,
      );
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
      expect(
        resDrop.player.hand.length,
        3,
      ); // preserved for tabletop destroy animation
      expect(evDrop.map((e) => e.sourceName).toList(), ['7的膨胀']);
      expect(evDrop.single.removedCardIds, ['n6', 'n8']);
      expect(evDrop.single.seatDeltas.single.scoreDelta, -14);
      expect(evDrop.single.seatDeltas.single.snapshot?.currentPoints, 7);

      // Subcase 2: [7, 7, 7, 5] = 26 (limit 26, not busted) -> deletes 5 -> drops to 21 -> triggers 7的解放 (42)!
      final rt2 = makeRt(12);
      const s7a = PlayingCard(
        id: 'a7',
        suit: CardSuit.club,
        rank: CardRank.seven,
      );
      const s7b = PlayingCard(
        id: 'b7',
        suit: CardSuit.heart,
        rank: CardRank.seven,
      );
      const s7c = PlayingCard(
        id: 'c7',
        suit: CardSuit.diamond,
        rank: CardRank.seven,
      );
      const n5 = PlayingCard(
        id: 'n5',
        suit: CardSuit.spade,
        rank: CardRank.five,
      );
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
      expect(
        resUnlock.player.permanentDeck.length,
        3,
      ); // no double-trigger pure-7 gift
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
      engine.dispatch(
        const AdvanceSettlementStepAction(),
      ); // human settles -> 7 pts
      engine.dispatch(
        const AdvanceSettlementStepAction(),
      ); // ai_1 settles -> 8 pts
      engine.dispatch(const AdvanceSettlementStepAction()); // finalize
      expect(engine.state.phase, GamePhase.roundSettlement);
      final humanRes = engine.state.lastSettlement!.results.firstWhere(
        (r) => r.playerId == 'human',
      );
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
      expect(events.map((e) => e.sourceName).toList(), ['簇拥', '“集群”', '金块增殖']);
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
      final settledBustedSeven = BlessingEffects.onSettlePlayer(
        bustedWithSeven,
        rt2,
      );
      final bustedSevenEvents = rt2.drainEvents();
      expect(settledBustedSeven.player.busted, isTrue);
      expect(settledBustedSeven.basePoints, 0);
      expect(settledBustedSeven.finalPoints, 0);
      expect(settledBustedSeven.player.gold, 3);
      expect(
        settledBustedSeven.player.permanentDeck.length,
        4,
      ); // h1 + 3 reserve
      expect(settledBustedSeven.settledHand.map((c) => c.id).toList(), ['h1']);
      expect(bustedSevenEvents.map((e) => e.sourceName).toList(), [
        '7的膨胀',
        '金块增殖',
      ]);
      expect(bustedSevenEvents.first.seatDeltas.single.scoreDelta, isNull);
      expect(
        bustedSevenEvents.first.seatDeltas.single.snapshot?.busted,
        isTrue,
      );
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
      expect(
        clubEvents.every((e) => e.timing == TriggerTiming.settlement),
        isTrue,
      );
    });
  });

  group('7的挽歌 / 结算改牌隔离', () {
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
      const c1 = PlayingCard(
        id: 'c1',
        suit: CardSuit.club,
        rank: CardRank.seven,
      );
      const c2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.heart,
        rank: CardRank.seven,
        enchantment: CardEnchantment.retrospect,
      );
      const c3 = PlayingCard(id: 'c3', suit: CardSuit.club, rank: CardRank.ten);
      const c4 = PlayingCard(
        id: 'c4',
        suit: CardSuit.diamond,
        rank: CardRank.seven,
      );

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

    test(
      '7的挽歌 prioritizes undrawn drawPile non-7 card over hand non-7 card',
      () {
        final rt = makeTestRt(19);
        const c1 = PlayingCard(
          id: 'c1',
          suit: CardSuit.club,
          rank: CardRank.seven,
        );
        const c2 = PlayingCard(
          id: 'c2',
          suit: CardSuit.heart,
          rank: CardRank.seven,
        );
        const c3 = PlayingCard(
          id: 'c3',
          suit: CardSuit.club,
          rank: CardRank.ten,
        );
        const dNon7 = PlayingCard(
          id: 'd1',
          suit: CardSuit.spade,
          rank: CardRank.four,
        );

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
      },
    );

    test('Settlement 联姻 and 昭示哀悼 mutate permanentDeck without altering settledHand display', () {
      final rt = makeTestRt(23);
      const s4 = PlayingCard(
        id: 's4',
        suit: CardSuit.spade,
        rank: CardRank.four,
      );
      const s5 = PlayingCard(
        id: 's5',
        suit: CardSuit.spade,
        rank: CardRank.five,
      );
      const s6 = PlayingCard(
        id: 's6',
        suit: CardSuit.spade,
        rank: CardRank.six,
      );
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

    test('绯色之形 and 黑色幽默 grant +1 on plain matching suit and +2 each on multicolor (+8 with 夺城 on multicolor 8)', () {
      final rt = makeTestRt(31);
      const basePlayer = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        hand: [],
        blessings: [
          OwnedBlessing(id: BlessingId.feiSeZhiXing),
          OwnedBlessing(id: BlessingId.heiSeYouMo),
          OwnedBlessing(id: BlessingId.duoCheng),
        ],
      );

      // Plain heart 5 -> only 绯色之形 (+1)
      final afterPlain = BlessingEffects.onCardEnteredHand(
        players: const [basePlayer],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'plain_h5',
          suit: CardSuit.heart,
          rank: CardRank.five,
        ),
        rt: rt,
      );
      expect(afterPlain[0].roundLimitBonus, 1);
      rt.drainEvents();

      // Multicolor 8 -> 夺城 (+4) + 绯色之形 (+2) + 黑色幽默 (+2) = +8
      final afterMulti8 = BlessingEffects.onCardEnteredHand(
        players: const [basePlayer],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'multi_s8',
          suit: CardSuit.spade,
          rank: CardRank.eight,
          enchantment: CardEnchantment.multicolor,
        ),
        rt: rt,
      );
      expect(afterMulti8[0].roundLimitBonus, 8);
      final events = rt.drainEvents();
      final feiSe = events.firstWhere(
        (e) => e.blessingId == BlessingId.feiSeZhiXing,
      );
      final heiSe = events.firstWhere(
        (e) => e.blessingId == BlessingId.heiSeYouMo,
      );
      expect(feiSe.seatDeltas.first.limitDelta, 2);
      expect(heiSe.seatDeltas.first.limitDelta, 2);
    });
  });

  group('Reverie Seven Blessings (7的共鸣 & 7的僭越)', () {
    BlessingRuntime makeReverieRt([int seed = 77]) {
      int cId = 0;
      int iId = 0;
      return BlessingRuntime(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        rng: Random(seed),
        nextCardId: () => 'rc_${++cId}',
        nextInteractionId: () => 'ri_${++iId}',
      );
    }

    PlayingCard seven(
      String id, {
      CardSuit suit = CardSuit.spade,
      CardEnchantment? enchantment,
    }) => PlayingCard(
      id: id,
      suit: suit,
      rank: CardRank.seven,
      enchantment: enchantment,
    );

    test('7的共鸣 counts all 7s across settledHand + drawPile + discardedThisRound and runs after 7的解放 without doubling', () {
      final rt = makeReverieRt();
      final h1 = seven('h1', suit: CardSuit.spade);
      final h2 = seven('h2', suit: CardSuit.heart);
      final h3 = seven('h3', suit: CardSuit.diamond);
      final d1 = seven('d1', suit: CardSuit.club);
      final d2 = seven('d2', suit: CardSuit.spade);
      const dNon = PlayingCard(
        id: 'd_non',
        suit: CardSuit.heart,
        rank: CardRank.four,
      );
      final disc1 = seven('disc1', suit: CardSuit.diamond);
      const discNon = PlayingCard(
        id: 'disc_non',
        suit: CardSuit.club,
        rank: CardRank.nine,
      );

      final p = PlayerState(
        id: 'p1',
        name: 'Resonance',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [h1, h2, h3, d1, d2, dNon, disc1, discNon],
        hand: [h1, h2, h3],
        drawPile: [d1, d2, dNon],
        discardedThisRound: [disc1, discNon],
        stood: true,
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeGongMing),
        ],
      );

      final settled = BlessingEffects.onSettlePlayer(p, rt);
      final events = rt.drainEvents();

      // 7的解放 doubles 21 -> 42; 7的共鸣 counts 3 + 2 + 1 = 6 sevens -> +12 extra (not doubled)
      expect(settled.basePoints, 42);
      expect(settled.extraPoints, 12);
      expect(settled.finalPoints, 54);
      expect(settled.player.gold, 3);
      expect(events.map((e) => e.blessingId).toList(), [
        BlessingId.qiDeJieFang,
        BlessingId.qiDeGongMing,
      ]);
      final gongMingEv = events.last;
      expect(gongMingEv.timing, TriggerTiming.settlement);
      expect(gongMingEv.seatDeltas.single.extraDelta, 12);
      expect(gongMingEv.seatDeltas.single.snapshot?.currentPoints, 42);
    });

    test('7的共鸣 does not trigger with < 3 sevens in hand or when busted', () {
      final rt = makeReverieRt();
      final pTwoSevens = PlayerState(
        id: 'p1',
        name: 'TwoSevens',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [seven('h1'), seven('h2'), seven('d1'), seven('d2')],
        hand: [
          seven('h1'),
          seven('h2'),
          const PlayingCard(id: 'f1', suit: CardSuit.club, rank: CardRank.five),
        ],
        drawPile: [seven('d1'), seven('d2')],
        stood: true,
        blessings: const [OwnedBlessing(id: BlessingId.qiDeGongMing)],
      );

      final resTwo = BlessingEffects.onSettlePlayer(pTwoSevens, rt);
      expect(resTwo.extraPoints, 0);
      expect(resTwo.finalPoints, 19);
      expect(rt.drainEvents(), isEmpty);

      final pBusted = PlayerState(
        id: 'p2',
        name: 'BustedSevens',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [seven('h1'), seven('h2'), seven('h3'), seven('d1')],
        hand: [
          seven('h1'),
          seven('h2'),
          seven('h3'),
          const PlayingCard(id: 'f2', suit: CardSuit.club, rank: CardRank.five),
        ],
        drawPile: [seven('d1')],
        busted: true,
        stood: true,
        blessings: const [OwnedBlessing(id: BlessingId.qiDeGongMing)],
      );

      final resBusted = BlessingEffects.onSettlePlayer(pBusted, rt);
      expect(resBusted.extraPoints, 0);
      expect(resBusted.finalPoints, 0);
      expect(rt.drainEvents(), isEmpty);
    });

    test('7的僭越 locks 4th and 5th 7 at 21, settles +21/+42 after 7的解放 and 7的共鸣, and busts on 6th 7', () {
      final rt = makeReverieRt();
      final s1 = seven('s1');
      final s2 = seven('s2', suit: CardSuit.heart);
      final s3 = seven('s3', suit: CardSuit.diamond);
      final s4 = seven('s4', suit: CardSuit.club);
      final s5 = seven('s5', suit: CardSuit.spade);
      final s6 = seven('s6', suit: CardSuit.heart);

      final basePlayer = PlayerState(
        id: 'p1',
        name: 'Transgressor',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [s1, s2, s3, s4, s5, s6],
        hand: [s1, s2, s3],
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeGongMing),
          OwnedBlessing(id: BlessingId.qiDeJianYue),
        ],
      );

      // 4th 7 -> 1st transgression
      final after4 = BlessingEffects.onCardEnteredHand(
        players: [basePlayer],
        playerIndex: 0,
        drawnCard: s4,
        rt: rt,
      ).single;
      final events4 = rt.drainEvents();
      expect(after4.busted, isFalse);
      expect(after4.sevenTransgressionCount, 1);
      final score4 = ScoreCalculator.evaluate(
        hand: after4.hand,
        pointLimit: after4.pointLimit(21),
        pointAdjustment: after4.roundPointAdjustment,
        sevenTransgressionCount: after4.sevenTransgressionCount,
      );
      expect(score4.currentPoints, 21);
      final jianYue4 = events4.firstWhere(
        (e) => e.blessingId == BlessingId.qiDeJianYue,
      );
      expect(jianYue4.timing, TriggerTiming.drawEffect);
      expect(jianYue4.effects.single.label, '四七也是二十一！点数锁定 21');
      expect(jianYue4.seatDeltas.single.scoreBadgeText, '→21');
      expect(jianYue4.seatDeltas.single.snapshot?.currentPoints, 21);
      expect(jianYue4.seatDeltas.single.snapshot?.busted, isFalse);

      // Raw bust probability respects sevenTransgressionCount
      final rawProb = ScoreCalculator.calculateRawBustProbability(
        hand: after4.hand,
        drawPile: const [
          PlayingCard(id: 'p2', suit: CardSuit.spade, rank: CardRank.two),
          PlayingCard(id: 'p5', suit: CardSuit.heart, rank: CardRank.five),
        ],
        pointLimit: 24,
        sevenTransgressionCount: after4.sevenTransgressionCount,
      );
      expect(rawProb.bustCount, 1);
      expect(rawProb.percent, 50);

      // Settlement at 4 sevens: 7的解放(42) -> 7的共鸣(+8) -> 7的僭越(+21) = 71
      final settled4 = BlessingEffects.onSettlePlayer(after4, rt);
      final settleEvents4 = rt.drainEvents();
      expect(settled4.basePoints, 42);
      expect(settled4.extraPoints, 29);
      expect(settled4.finalPoints, 71);
      expect(settleEvents4.map((e) => e.blessingId).toList(), [
        BlessingId.qiDeJieFang,
        BlessingId.qiDeGongMing,
        BlessingId.qiDeJianYue,
      ]);
      expect(
        settleEvents4.last.effects.single.label,
        allOf(contains('不管三七二十一！'), contains('本轮额外点数 +21')),
      );
      expect(settleEvents4.last.seatDeltas.single.extraDelta, 21);
      expect(settleEvents4.last.seatDeltas.single.snapshot?.currentPoints, 42);

      // 5th 7 -> 2nd transgression
      final after5 = BlessingEffects.onCardEnteredHand(
        players: [after4],
        playerIndex: 0,
        drawnCard: s5,
        rt: rt,
      ).single;
      final events5 = rt.drainEvents();
      expect(after5.busted, isFalse);
      expect(after5.sevenTransgressionCount, 2);
      final score5 = ScoreCalculator.evaluate(
        hand: after5.hand,
        pointLimit: after5.pointLimit(21),
        pointAdjustment: after5.roundPointAdjustment,
        sevenTransgressionCount: after5.sevenTransgressionCount,
      );
      expect(score5.currentPoints, 21);
      final jianYue5 = events5.firstWhere(
        (e) => e.blessingId == BlessingId.qiDeJianYue,
      );
      expect(jianYue5.effects.single.label, '五七还是二十一！点数锁定 21');
      expect(jianYue5.seatDeltas.single.scoreBadgeText, '→21');

      // Settlement at 5 sevens: 7的解放(42) -> 7的共鸣(+10) -> 7的僭越(+42) = 94
      final settled5 = BlessingEffects.onSettlePlayer(after5, rt);
      final settleEvents5 = rt.drainEvents();
      expect(settled5.basePoints, 42);
      expect(settled5.extraPoints, 52);
      expect(settled5.finalPoints, 94);
      expect(settleEvents5.map((e) => e.blessingId).toList(), [
        BlessingId.qiDeJieFang,
        BlessingId.qiDeGongMing,
        BlessingId.qiDeJianYue,
      ]);
      expect(
        settleEvents5.last.effects.single.label,
        allOf(contains('不管三七二十一！'), contains('本轮额外点数 +42')),
      );
      expect(settleEvents5.last.seatDeltas.single.extraDelta, 42);

      // 6th 7 -> exceeds 2-trigger cap and busts (42 - 14 = 28 > 21)
      final after6 = BlessingEffects.onCardEnteredHand(
        players: [after5],
        playerIndex: 0,
        drawnCard: s6,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(after6.sevenTransgressionCount, 2);
      expect(after6.busted, isTrue);

      final settled6 = BlessingEffects.onSettlePlayer(after6, rt);
      final settleEvents6 = rt.drainEvents();
      expect(settled6.finalPoints, 0);
      expect(
        settleEvents6.where((e) => e.blessingId == BlessingId.qiDeJianYue),
        isEmpty,
      );
    });

    test('7的僭越 still triggers when pointLimit is shifted by 忌惮', () {
      final rt = makeReverieRt();
      final p = PlayerState(
        id: 'p1',
        name: 'JiDanSeven',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [seven('s1'), seven('s2'), seven('s3'), seven('s4')],
        hand: [seven('s1'), seven('s2'), seven('s3')],
        permanentLimitBonus: -5,
        roundLimitBonus: 10, // pointLimit = 26 != 21, while preDrawPoints == 21
        blessings: const [
          OwnedBlessing(id: BlessingId.jiDan),
          OwnedBlessing(id: BlessingId.qiDeJianYue),
        ],
      );

      final after = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: seven('s4'),
        rt: rt,
      ).single;

      expect(after.busted, isFalse);
      expect(after.sevenTransgressionCount, 1);
      expect(after.pointLimit(21), 28); // 26 + 2 from 忌惮
      final score = ScoreCalculator.evaluate(
        hand: after.hand,
        pointLimit: after.pointLimit(21),
        pointAdjustment: after.roundPointAdjustment,
        sevenTransgressionCount: after.sevenTransgressionCount,
      );
      expect(score.currentPoints, 21);
    });

    test(
      '7的僭越 triggers after 换血 shifts drawn 8 into 7 (both engine and preview)',
      () {
        final rt = makeReverieRt();
        const card8 = PlayingCard(
          id: 'c8',
          suit: CardSuit.club,
          rank: CardRank.eight,
        );
        final p = PlayerState(
          id: 'p1',
          name: 'BloodSeven',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: [seven('s1'), seven('s2'), seven('s3'), card8],
          hand: [seven('s1'), seven('s2'), seven('s3')],
          blessings: const [
            OwnedBlessing(id: BlessingId.huanXue),
            OwnedBlessing(id: BlessingId.qiDeJianYue),
          ],
        );

        final preview = BlessingEffects.previewDrawOutcome(
          player: p,
          card: card8,
          defaultPointLimit: 21,
        );
        expect(preview.sevenTransgressionTriggered, isTrue);
        expect(preview.points, 21);
        expect(preview.isBusted, isFalse);

        final after = BlessingEffects.onCardEnteredHand(
          players: [p],
          playerIndex: 0,
          drawnCard: card8,
          rt: rt,
        ).single;
        final events = rt.drainEvents();

        expect(after.busted, isFalse);
        expect(after.sevenTransgressionCount, 1);
        expect(after.hand.last.isSeven, isTrue);
        expect(events.map((e) => e.sourceName).toList(), [
          '抽牌 ♣8',
          '换血',
          '7的僭越',
        ]);
      },
    );

    test('7的僭越 retrospect keep vs discard and cardAlreadyRevealed preview skips duplicate 换血', () {
      final rt = makeReverieRt();
      const retro8 = PlayingCard(
        id: 'r8',
        suit: CardSuit.heart,
        rank: CardRank.eight,
        enchantment: CardEnchantment.retrospect,
      );
      final p = PlayerState(
        id: 'p1',
        name: 'RetroSeven',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [seven('s1'), seven('s2'), seven('s3'), retro8],
        hand: [seven('s1'), seven('s2'), seven('s3')],
        blessings: const [
          OwnedBlessing(id: BlessingId.huanXue),
          OwnedBlessing(id: BlessingId.qiDeJianYue),
        ],
      );

      // Reveal runs 换血 (8 -> 7) and intercepts with retrospect interaction
      final revealed = BlessingEffects.onCardRevealed(
        players: [p],
        playerIndex: 0,
        drawnCard: retro8,
        rt: rt,
      );
      rt.drainEvents();
      expect(revealed.intercepted, isTrue);
      expect(revealed.card.isSeven, isTrue);
      final pendingPlayer = revealed.players.single;
      expect(pendingPlayer.sevenTransgressionCount, 0);

      // Preview with cardAlreadyRevealed: true must NOT apply 换血 a second time (7 must not become 6)
      final overlayPreview = BlessingEffects.previewDrawOutcome(
        player: pendingPlayer,
        card: revealed.card,
        defaultPointLimit: 21,
        includeBustHooks: false,
        cardAlreadyRevealed: true,
      );
      expect(overlayPreview.sevenTransgressionTriggered, isTrue);
      expect(overlayPreview.points, 21);
      expect(overlayPreview.isBusted, isFalse);

      // Discard path: does NOT trigger 7的僭越
      final discarded = BlessingEffects.completeRetrospectDiscard(
        players: [pendingPlayer],
        playerIndex: 0,
        discardedCard: revealed.card,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(discarded.sevenTransgressionCount, 0);
      expect(discarded.busted, isFalse);
      expect(discarded.hand.length, 3);
      expect(discarded.discardedThisRound.single.id, 'r8');

      // Keep path: triggers 7的僭越 and locks score at 21
      final kept = BlessingEffects.completeRetrospectKeep(
        players: [pendingPlayer],
        playerIndex: 0,
        drawnCard: revealed.card,
        rt: rt,
      ).single;
      final keepEvents = rt.drainEvents();
      expect(kept.sevenTransgressionCount, 1);
      expect(kept.busted, isFalse);
      expect(kept.hand.length, 4);
      final keptScore = ScoreCalculator.evaluate(
        hand: kept.hand,
        pointLimit: kept.pointLimit(21),
        pointAdjustment: kept.roundPointAdjustment,
        sevenTransgressionCount: kept.sevenTransgressionCount,
      );
      expect(keptScore.currentPoints, 21);
      expect(
        keepEvents.any(
          (e) =>
              e.blessingId == BlessingId.qiDeJianYue &&
              e.effects.single.label == '四七也是二十一！点数锁定 21',
        ),
        isTrue,
      );
    });

    test('5th card drawing a 2 after 1st 7的僭越 smoothly chains into 7的挽歌 rescue to 21', () {
      final rt = makeReverieRt();
      const card2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.diamond,
        rank: CardRank.two,
      );
      const deckCard = PlayingCard(
        id: 'd_other',
        suit: CardSuit.club,
        rank: CardRank.four,
      );
      final p = PlayerState(
        id: 'p1',
        name: 'ElegyChain',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [
          seven('s1'),
          seven('s2'),
          seven('s3'),
          seven('s4'),
          card2,
          deckCard,
        ],
        drawPile: [deckCard],
        hand: [seven('s1'), seven('s2'), seven('s3'), seven('s4')],
        sevenTransgressionCount: 1,
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJianYue),
          OwnedBlessing(id: BlessingId.qiDeWanGe),
          OwnedBlessing(id: BlessingId.qiDeJieFang),
        ],
      );

      final after = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: card2,
        rt: rt,
      ).single;

      // 30 - 7 = 23 <= 24 -> 7的挽歌 rescues back to 21
      expect(after.busted, isFalse);
      expect(after.qiDeWanGeUsedThisRound, isTrue);
      expect(after.sevenTransgressionCount, 1);
      final score = ScoreCalculator.evaluate(
        hand: after.hand,
        pointLimit: after.pointLimit(21),
        pointAdjustment: after.roundPointAdjustment,
        sevenTransgressionCount: after.sevenTransgressionCount,
      );
      expect(score.currentPoints, 21);

      final settled = BlessingEffects.onSettlePlayer(after, rt);
      expect(settled.basePoints, 42);
      expect(settled.extraPoints, 21);
      expect(settled.finalPoints, 63);
    });

    test('AiStrategy greedily draws with 7的僭越, keeps retrospect 7, and values 7的共鸣/7的僭越 in shop', () {
      const config = GameBalanceConfig(cardPoolMode: CardPoolMode.reverie);
      final rng = Random(11);

      GameState makeState(
        PlayerState ai, {
        GamePhase phase = GamePhase.stepDecision,
      }) {
        return GameState(
          config: config,
          aiDifficulty: AiDifficulty.hard,
          roundNumber: 3,
          stepNumber: 4,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: phase,
          players: [ai],
        );
      }

      // 1. Greedy draw: >= 75% sevens overrides 7的解放 21pt hard stop
      final greedyAi = PlayerState(
        id: 'ai_1',
        name: 'AI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 10,
        permanentDeck: [
          seven('h1'),
          seven('h2'),
          seven('h3'),
          seven('d1'),
          seven('d2'),
          seven('d3'),
          const PlayingCard(id: 'n1', suit: CardSuit.club, rank: CardRank.two),
        ],
        hand: [seven('h1'), seven('h2'), seven('h3')],
        drawPile: [
          seven('d1'),
          seven('d2'),
          seven('d3'),
          const PlayingCard(id: 'n1', suit: CardSuit.club, rank: CardRank.two),
        ],
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeJianYue),
        ],
      );
      expect(
        AiStrategy.decideStepAction(
          state: makeState(greedyAi),
          ai: greedyAi,
          rng: rng,
        ),
        isA<DrawCardAction>(),
      );

      // 2. Conservative stand when 7 ratio < 75% and nonSevenCount > 1
      final cautiousAi = greedyAi.copyWith(
        drawPile: [
          seven('d1'),
          const PlayingCard(id: 'n1', suit: CardSuit.club, rank: CardRank.two),
          const PlayingCard(
            id: 'n2',
            suit: CardSuit.heart,
            rank: CardRank.five,
          ),
          const PlayingCard(
            id: 'n3',
            suit: CardSuit.spade,
            rank: CardRank.nine,
          ),
        ],
      );
      expect(
        AiStrategy.decideStepAction(
          state: makeState(cautiousAi),
          ai: cautiousAi,
          rng: rng,
        ),
        isA<StandAction>(),
      );

      // 3. Hard stop after 2 transgressions reached
      final cappedAi = greedyAi.copyWith(
        hand: [seven('h1'), seven('h2'), seven('h3'), seven('h4'), seven('h5')],
        drawPile: [seven('d1'), seven('d2')],
        sevenTransgressionCount: 2,
      );
      expect(
        AiStrategy.decideStepAction(
          state: makeState(cappedAi),
          ai: cappedAi,
          rng: rng,
        ),
        isA<StandAction>(),
      );

      // 4. Retrospect decision keeps 7 (even with 换血 already applied) and discards 6th 7
      final retroCard = seven('r7', enchantment: CardEnchantment.retrospect);
      final retroKeepAi = greedyAi.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.huanXue),
          OwnedBlessing(id: BlessingId.qiDeJianYue),
        ],
        pendingInteractions: [
          PendingInteraction(
            id: 'i1',
            kind: PendingInteractionKind.retrospectDiscard,
            title: '附术·回溯',
            subtitle: '保留或丢弃',
            cardCandidates: [retroCard],
          ),
        ],
      );
      final keepAct = AiStrategy.resolvePendingInteraction(
        state: makeState(retroKeepAi, phase: GamePhase.resolvingStep),
        ai: retroKeepAi,
        rng: rng,
      );
      expect(keepAct, isA<ResolveRetrospectAction>());
      expect((keepAct as ResolveRetrospectAction).discard, isFalse);

      final retroDiscardAi = cappedAi.copyWith(
        pendingInteractions: [
          PendingInteraction(
            id: 'i2',
            kind: PendingInteractionKind.retrospectDiscard,
            title: '附术·回溯',
            subtitle: '保留或丢弃',
            cardCandidates: [retroCard],
          ),
        ],
      );
      final discardAct = AiStrategy.resolvePendingInteraction(
        state: makeState(retroDiscardAi, phase: GamePhase.resolvingStep),
        ai: retroDiscardAi,
        rng: rng,
      );
      expect(discardAct, isA<ResolveRetrospectAction>());
      expect((discardAct as ResolveRetrospectAction).discard, isTrue);

      // 5. Shop scoring actively buys 7的共鸣 and 7的僭越 in a 7-archetype build
      final shopAiForGongMing = PlayerState(
        id: 'ai_shop1',
        name: 'AI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 10,
        permanentDeck: [seven('a1'), seven('a2'), seven('a3'), seven('a4')],
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeYinLi),
        ],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 6,
              purchased: false,
              blessingId: BlessingId.qiDeGongMing,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.blessing,
              basePrice: 6,
              purchased: false,
              blessingId: BlessingId.shuangShengZi,
            ),
          ],
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
        ),
      );
      final buyGongMing = AiStrategy.decideShopAction(
        state: makeState(shopAiForGongMing, phase: GamePhase.shop),
        ai: shopAiForGongMing,
        rng: rng,
      );
      expect(buyGongMing, isA<ShopBuySlotAction>());
      expect((buyGongMing as ShopBuySlotAction).slotIndex, 0);

      final shopAiForJianYue = PlayerState(
        id: 'ai_shop2',
        name: 'AI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 12,
        permanentDeck: [seven('a1'), seven('a2'), seven('a3'), seven('a4')],
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeGongMing),
          OwnedBlessing(id: BlessingId.qiDeYinLi),
          OwnedBlessing(id: BlessingId.qiDeWanGe),
        ],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 9,
              purchased: false,
              blessingId: BlessingId.qiDeJianYue,
              isExtraBlessing: true,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.cardPack,
              basePrice: 2,
              purchased: false,
              cardPackType: CardPackType.small,
            ),
          ],
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
        ),
      );
      final buyJianYue = AiStrategy.decideShopAction(
        state: makeState(shopAiForJianYue, phase: GamePhase.shop),
        ai: shopAiForJianYue,
        rng: rng,
      );
      expect(buyJianYue, isA<ShopBuySlotAction>());
      expect((buyJianYue as ShopBuySlotAction).slotIndex, 0);
    });
  });

  group('MatchFormat.points Healing Conversion (复生 / 三位魔王)', () {
    const pointsConfig = GameBalanceConfig(matchFormat: MatchFormat.points);

    BlessingRuntime makePointsRt([int seed = 1]) {
      int cId = 0;
      int iId = 0;
      return BlessingRuntime(
        config: pointsConfig,
        rng: Random(seed),
        nextCardId: () => 'pc_${++cId}',
        nextInteractionId: () => 'pi_${++iId}',
      );
    }

    test('healHpDetailed preserves survival maxHp=10 cap and converts points mode without cap', () {
      const survivalPlayer = PlayerState(
        id: 'p1',
        name: 'Survival',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 9,
        gold: 2,
        permanentDeck: [],
        blessings: [],
      );
      final survRes = BlessingEffects.healHpDetailed(
        survivalPlayer,
        2,
        GameBalanceConfig.standard,
        reason: '测试',
      );
      expect(survRes.player.hp, 10);
      expect(survRes.hpRecovered, 1);
      expect(survRes.pointsGained, 0);
      expect(survRes.player.carrotPoints, 0);
      expect(survRes.player.gold, 2);
      expect(survRes.player.roundLogs.last, '测试（恢复 2 萝卜点）');

      // Points mode: already has 15 carrotPoints (>10), hp=10, amount=2 -> +1 point & +3 overflow gold
      const pointsPlayer = PlayerState(
        id: 'p2',
        name: 'Points',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 2,
        carrotPoints: 15,
        permanentDeck: [],
        blessings: [],
      );
      final ptsRes = BlessingEffects.healHpDetailed(
        pointsPlayer,
        2,
        pointsConfig,
        reason: '测试',
      );
      expect(ptsRes.player.hp, 10);
      expect(ptsRes.hpRecovered, 0);
      expect(ptsRes.pointsGained, 1);
      expect(ptsRes.overflowGoldRequested, 3);
      expect(ptsRes.overflowGoldGained, 3);
      expect(ptsRes.goldBlockedByGuZhu, isFalse);
      expect(ptsRes.player.carrotPoints, 16);
      expect(ptsRes.player.roundBonusCarrotPoints, 1);
      expect(ptsRes.player.gold, 5);

      // With 孤注一掷: still grants +1 carrotPoint, overflow gold blocked by addGold
      final guZhuPlayer = pointsPlayer.copyWith(
        blessings: const [OwnedBlessing(id: BlessingId.guZhuYiZhi)],
      );
      final blockedRes = BlessingEffects.healHpDetailed(
        guZhuPlayer,
        2,
        pointsConfig,
        reason: '测试',
      );
      expect(blockedRes.pointsGained, 1);
      expect(blockedRes.overflowGoldRequested, 3);
      expect(blockedRes.overflowGoldGained, 0);
      expect(blockedRes.goldBlockedByGuZhu, isTrue);
      expect(blockedRes.player.carrotPoints, 16);
      expect(blockedRes.player.roundBonusCarrotPoints, 1);
      expect(blockedRes.player.gold, 2);
    });

    test('复生 in points mode grants +1 uncapped carrotPoint, updates TriggerEvent text, and does not double-count', () {
      final rt = makePointsRt();
      const p0 = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 1,
        carrotPoints: 14,
        permanentDeck: [],
        hand: [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.ten),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.seven),
        ],
        blessings: [OwnedBlessing(id: BlessingId.fuSheng)],
      );

      // Draw 6 -> 23/21 -> 复生 saves (+2 limit -> 23/23), +1 carrotPoint, +3 gold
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
      expect(res.hp, 10);
      expect(res.carrotPoints, 15);
      expect(res.roundBonusCarrotPoints, 1);
      expect(res.gold, 4);
      final fsEvent = events.firstWhere(
        (e) => e.blessingId == BlessingId.fuSheng,
      );
      expect(fsEvent.effects.map((e) => e.label).toList(), [
        '萝卜积分 +1',
        '永久点数上限 +2',
        '巫术金块 +3',
      ]);
      expect(res.roundLogs.any((l) => l.contains('复生（萝卜积分 +1）')), isTrue);
    });

    test('三位魔王 in points mode converts to +1 carrotPoint & +3 overflow gold (or blocked by 孤注一掷)', () {
      final rt = makePointsRt();
      const cards = [
        PlayingCard(id: 'j', suit: CardSuit.spade, rank: CardRank.jack),
        PlayingCard(id: 'q', suit: CardSuit.heart, rank: CardRank.queen),
        PlayingCard(id: 'k', suit: CardSuit.diamond, rank: CardRank.king),
      ];
      const basePlayer = PlayerState(
        id: 'p1',
        name: 'Royal',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 2,
        carrotPoints: 18,
        permanentLimitBonus: 9, // limit 30
        permanentDeck: cards,
        hand: cards,
        blessings: [OwnedBlessing(id: BlessingId.sanWeiMoWang)],
      );

      // Without 孤注一掷
      final settled = BlessingEffects.onSettlePlayer(basePlayer, rt);
      final events = rt.drainEvents();
      expect(settled.basePoints, 66);
      expect(settled.player.hp, 10);
      expect(settled.player.carrotPoints, 19);
      expect(settled.player.roundBonusCarrotPoints, 1);
      expect(settled.player.gold, 5); // +3 overflow gold
      final demonEvent = events.single;
      expect(demonEvent.effects.map((e) => e.label).toList(), [
        '当前点数变为 66',
        '萝卜积分 +1',
        '溢出折算 +3 金块',
      ]);

      // With 孤注一掷: overflow gold blocked with explicit TriggerEvent label
      final guZhuPlayer = basePlayer.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.sanWeiMoWang),
          OwnedBlessing(id: BlessingId.guZhuYiZhi),
        ],
      );
      final settledGuZhu = BlessingEffects.onSettlePlayer(guZhuPlayer, rt);
      final guZhuEvents = rt.drainEvents();
      expect(settledGuZhu.basePoints, 66);
      expect(settledGuZhu.player.carrotPoints, 19);
      expect(settledGuZhu.player.roundBonusCarrotPoints, 1);
      expect(settledGuZhu.player.gold, 2); // blocked!
      expect(guZhuEvents.single.effects.map((e) => e.label).toList(), [
        '当前点数变为 66',
        '萝卜积分 +1',
        '孤注一掷：无法获得溢出金块',
      ]);
    });

    test('End-to-end R7 settlement: 复生 + 三位魔王 bonus points are NOT doubled and NOT double-counted, and reset on next round', () {
      const cardJ = PlayingCard(
        id: 'j',
        suit: CardSuit.spade,
        rank: CardRank.jack,
      );
      const cardQ = PlayingCard(
        id: 'q',
        suit: CardSuit.heart,
        rank: CardRank.queen,
      );
      const cardK = PlayingCard(
        id: 'k',
        suit: CardSuit.diamond,
        rank: CardRank.king,
      );
      const oppCard = PlayingCard(
        id: 'o1',
        suit: CardSuit.club,
        rank: CardRank.ten,
      );

      // Human starts R7 with 15 carrotPoints, permanentLimitBonus +8 (limit 29),
      // holding J+Q (20) and drawing K (30/29 -> overflow 1 -> 复生 raises limit to 31 & +1 point).
      // Then in settlement 三位魔王 triggers (J+Q+K -> 66 & +1 point, +3 overflow gold).
      // R7 rank 1 gives +8 rank points; bonus points remain +2 (NOT x2) -> total +10 -> 25!
      final initialState = GameState(
        config: pointsConfig,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 7,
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
            gold: 0,
            carrotPoints: 15,
            permanentLimitBonus: 8,
            permanentDeck: [cardJ, cardQ, cardK],
            drawPile: [cardK],
            hand: [cardJ, cardQ],
            blessings: [
              OwnedBlessing(id: BlessingId.fuSheng),
              OwnedBlessing(id: BlessingId.sanWeiMoWang),
            ],
          ),
          PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            carrotPoints: 10,
            permanentDeck: [oppCard],
            drawPile: [],
            hand: [oppCard],
            stood: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(initialState, seed: 5);
      // 1. Human draws K -> 复生 saves & grants +1 carrotPoint (15 -> 16, roundBonus = 1).
      // Since drawPile is now empty, human auto-stands and enters settlingEffects!
      var s = engine.dispatch(const AdvanceStepRevealAction());
      expect(s.playerById('human').busted, isFalse);
      expect(s.playerById('human').carrotPoints, 16);
      expect(s.playerById('human').roundBonusCarrotPoints, 1);
      expect(s.phase, GamePhase.settlingEffects);

      // 2. Advance settlement steps -> 三位魔王 triggers (+1 carrotPoint -> 17, roundBonus = 2)
      while (s.phase == GamePhase.settlingEffects) {
        s = engine.dispatch(const AdvanceSettlementStepAction());
      }
      expect(s.phase, GamePhase.roundSettlement);

      final humanResult = s.lastSettlement!.results.firstWhere(
        (r) => r.playerId == 'human',
      );
      expect(humanResult.rank, 1);
      expect(humanResult.rankPointsDelta, 8); // R7 rank 1 = 4 * 2
      expect(
        humanResult.bonusPointsDelta,
        2,
      ); // 复生 (+1) + 三位魔王 (+1), NOT doubled
      expect(humanResult.pointsDelta, 10);
      expect(
        humanResult.pointsAfter,
        25,
      ); // 15 + 10 == 25 (no double-counting!)
      expect(s.playerById('human').carrotPoints, 25);
      expect(
        s.battleLog.any((l) => l.contains('萝卜积分 +10[名次+8/祝福+2]（总计25）')),
        isTrue,
      );

      // 3. Proceed to shop then ready all -> R8 starts and resets roundBonusCarrotPoints to 0
      s = engine.dispatch(const ProceedFromSettlementAction(playerId: 'human'));
      expect(s.phase, GamePhase.shop);
      s = engine.dispatch(const ShopReadyAction(playerId: 'human'));
      s = engine.dispatch(const ShopReadyAction(playerId: 'ai_1'));
      expect(s.roundNumber, 8);
      expect(s.playerById('human').roundBonusCarrotPoints, 0);
      expect(s.playerById('human').carrotPoints, 25);
    });
  });

  group('Reverie P2 Blessings (巨像越界 / 万花叠影)', () {
    BlessingRuntime makeReverieRt([int seed = 1]) {
      int cId = 0;
      int iId = 0;
      return BlessingRuntime(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        rng: Random(seed),
        nextCardId: () => 'rp2_c_${++cId}',
        nextInteractionId: () => 'rp2_i_${++iId}',
      );
    }

    PlayingCard makeCard(
      String id,
      CardRank rank, {
      CardSuit suit = CardSuit.spade,
      CardEnchantment? enchantment,
    }) => PlayingCard(id: id, suit: suit, rank: rank, enchantment: enchantment);

    GameState makeStepState(
      PlayerState player, {
      AiDifficulty difficulty = AiDifficulty.hard,
      GamePhase phase = GamePhase.stepDecision,
    }) => GameState(
      config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
      aiDifficulty: difficulty,
      roundNumber: 4,
      stepNumber: 3,
      startingPlayerIndex: 0,
      activePointerSeatIndex: 0,
      phase: phase,
      players: [
        player,
        const PlayerState(
          id: 'opp',
          name: 'Opp',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: [],
          blessings: [],
          stood: true,
        ),
      ],
    );

    test('巨像越界: ≥8 number card prevents bust, preserves points & forces stand; J/Q/K/A and ≤7 bust normally', () {
      // 1. Trigger with 8, 9, 10
      for (final rank in [CardRank.eight, CardRank.nine, CardRank.ten]) {
        final rt = makeReverieRt();
        final p = PlayerState(
          id: 'p1',
          name: 'Colossus',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: const [],
          hand: [
            makeCard('h1', CardRank.nine),
            makeCard('h2', CardRank.nine, suit: CardSuit.heart),
          ], // 18 points
          blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
        );

        final after = BlessingEffects.onCardEnteredHand(
          players: [p],
          playerIndex: 0,
          drawnCard: makeCard('d1', rank, suit: CardSuit.club),
          rt: rt,
        ).first;
        final events = rt.drainEvents();
        final expectedPoints = 18 + rank.baseValue;

        expect(after.busted, isFalse);
        expect(after.stood, isTrue);
        expect(after.colossusOverstepTriggeredThisRound, isTrue);
        final score = ScoreCalculator.evaluate(
          hand: after.hand,
          pointLimit: after.pointLimit(21),
          pointAdjustment: after.roundPointAdjustment,
        );
        expect(score.currentPoints, expectedPoints);

        final ev = events.singleWhere(
          (e) => e.blessingId == BlessingId.juXiangYueJie,
        );
        expect(ev.timing, TriggerTiming.bustPrevention);
        expect(ev.seatDeltas.single.scoreBadgeText, '越界停牌');
        expect(ev.seatDeltas.single.snapshot?.currentPoints, expectedPoints);
        expect(ev.seatDeltas.single.snapshot?.busted, isFalse);
      }

      // 2. Non-qualifying ranks (7, J, Q, K, A) must NOT trigger 巨像越界
      for (final rank in [
        CardRank.seven,
        CardRank.jack,
        CardRank.queen,
        CardRank.king,
        CardRank.ace,
      ]) {
        final rt = makeReverieRt();
        final p = PlayerState(
          id: 'p1',
          name: 'Colossus',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: const [],
          // 21 points so even Ace (1) overflows to 22
          hand: [
            makeCard('h1', CardRank.ten),
            makeCard('h2', CardRank.ten, suit: CardSuit.heart),
            makeCard('h3', CardRank.ace, suit: CardSuit.diamond),
          ],
          blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
        );

        final after = BlessingEffects.onCardEnteredHand(
          players: [p],
          playerIndex: 0,
          drawnCard: makeCard('d1', rank, suit: CardSuit.club),
          rt: rt,
        ).first;
        expect(after.busted, isTrue, reason: '${rank.label} must not trigger');
        expect(after.colossusOverstepTriggeredThisRound, isFalse);
      }
    });

    test('巨像越界 + 换血: 8 shifted to 7 does not trigger on EITHER normal draw or retrospect keep; 9 shifted to 8 triggers on both; retrospect discard never triggers', () {
      // A. Normal draw: 换血 shifts 8 -> 7 => busts without triggering 巨像越界
      final rtNormal8 = makeReverieRt();
      final base = PlayerState(
        id: 'p1',
        name: 'Swap',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [makeCard('d8', CardRank.eight)],
        hand: [
          makeCard('h1', CardRank.ten),
          makeCard('h2', CardRank.seven, suit: CardSuit.heart),
        ], // 17 points; +7 = 24 > 21
        blessings: const [
          OwnedBlessing(id: BlessingId.huanXue),
          OwnedBlessing(id: BlessingId.juXiangYueJie),
        ],
      );
      final afterNormal8 = BlessingEffects.onCardEnteredHand(
        players: [base],
        playerIndex: 0,
        drawnCard: makeCard('d8', CardRank.eight),
        rt: rtNormal8,
      ).first;
      expect(afterNormal8.busted, isTrue);
      expect(afterNormal8.colossusOverstepTriggeredThisRound, isFalse);

      // B. Retrospect keep: 8[回溯] is reduced to 7 in onCardRevealed, so completeRetrospectKeep behaves identically (busts, no 巨像越界)
      final rtRetro8 = makeReverieRt();
      final retro8 = makeCard(
        'r8',
        CardRank.eight,
        enchantment: CardEnchantment.retrospect,
      );
      final baseRetro8 = base.copyWith(permanentDeck: [retro8]);
      final revealed8 = BlessingEffects.onCardRevealed(
        players: [baseRetro8],
        playerIndex: 0,
        drawnCard: retro8,
        rt: rtRetro8,
      );
      expect(revealed8.intercepted, isTrue);
      expect(revealed8.card.effectiveValue, 7);
      final candidate8 =
          revealed8.players.first.currentInteraction!.cardCandidates.first;
      expect(candidate8.effectiveValue, 7);

      final afterRetroKeep8 = BlessingEffects.completeRetrospectKeep(
        players: [
          revealed8.players.first.copyWith(pendingInteractions: const []),
        ],
        playerIndex: 0,
        drawnCard: candidate8,
        rt: rtRetro8,
      ).first;
      expect(afterRetroKeep8.busted, isTrue);
      expect(afterRetroKeep8.colossusOverstepTriggeredThisRound, isFalse);

      // C. Normal draw vs Retrospect keep with 9 + 换血 (9 -> 8): BOTH trigger 巨像越界 and keep 25 points!
      final rtNormal9 = makeReverieRt();
      final afterNormal9 = BlessingEffects.onCardEnteredHand(
        players: [
          base.copyWith(permanentDeck: [makeCard('d9', CardRank.nine)]),
        ],
        playerIndex: 0,
        drawnCard: makeCard('d9', CardRank.nine),
        rt: rtNormal9,
      ).first;
      expect(afterNormal9.busted, isFalse);
      expect(afterNormal9.stood, isTrue);
      expect(afterNormal9.colossusOverstepTriggeredThisRound, isTrue);

      final rtRetro9 = makeReverieRt();
      final retro9 = makeCard(
        'r9',
        CardRank.nine,
        enchantment: CardEnchantment.retrospect,
      );
      final revealed9 = BlessingEffects.onCardRevealed(
        players: [
          base.copyWith(permanentDeck: [retro9]),
        ],
        playerIndex: 0,
        drawnCard: retro9,
        rt: rtRetro9,
      );
      final candidate9 =
          revealed9.players.first.currentInteraction!.cardCandidates.first;
      expect(candidate9.effectiveValue, 8);
      final afterRetroKeep9 = BlessingEffects.completeRetrospectKeep(
        players: [
          revealed9.players.first.copyWith(pendingInteractions: const []),
        ],
        playerIndex: 0,
        drawnCard: candidate9,
        rt: rtRetro9,
      ).first;
      expect(afterRetroKeep9.busted, isFalse);
      expect(afterRetroKeep9.stood, isTrue);
      expect(afterRetroKeep9.colossusOverstepTriggeredThisRound, isTrue);

      // D. Retrospect discard NEVER triggers 巨像越界 even if existing hand exceeds limit (e.g., 虚张声势)
      final rtDiscard = makeReverieRt();
      final retro10 = makeCard(
        'r10',
        CardRank.ten,
        enchantment: CardEnchantment.retrospect,
      );
      final bluffPlayer = PlayerState(
        id: 'p1',
        name: 'Bluff',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [retro10],
        hand: [
          makeCard('h1', CardRank.ten),
          makeCard('h2', CardRank.nine, suit: CardSuit.heart),
        ], // 19 points
        blessings: const [
          OwnedBlessing(
            id: BlessingId.xuZhangShengShi,
          ), // -5 limit on draw -> 16
          OwnedBlessing(id: BlessingId.juXiangYueJie),
        ],
      );
      final revealed10 = BlessingEffects.onCardRevealed(
        players: [bluffPlayer],
        playerIndex: 0,
        drawnCard: retro10,
        rt: rtDiscard,
      );
      final afterDiscard = BlessingEffects.completeRetrospectDiscard(
        players: [
          revealed10.players.first.copyWith(pendingInteractions: const []),
        ],
        playerIndex: 0,
        discardedCard: retro10,
        rt: rtDiscard,
      ).first;
      expect(afterDiscard.busted, isTrue);
      expect(afterDiscard.colossusOverstepTriggeredThisRound, isFalse);
    });

    test('巨像越界 strict _evaluateBustHooks order: 暴君 -> 复生 -> 7的挽歌 -> 巨像越界 -> 命结', () {
      // 1. 暴君 saves overflow >= 9 -> 巨像越界 NOT consumed
      final rtBaoJun = makeReverieRt();
      final pBaoJun = PlayerState(
        id: 'p1',
        name: 'BaoJun',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: const [],
        hand: [
          makeCard('h1', CardRank.ten),
          makeCard('h2', CardRank.ten, suit: CardSuit.heart),
        ], // 20 + 10 = 30 -> overflow 9 -> 暴君 +10 (limit 31) saves!
        blessings: const [
          OwnedBlessing(id: BlessingId.baoJun),
          OwnedBlessing(id: BlessingId.juXiangYueJie),
        ],
      );
      final afterBaoJun = BlessingEffects.onCardEnteredHand(
        players: [pBaoJun],
        playerIndex: 0,
        drawnCard: makeCard('d1', CardRank.ten, suit: CardSuit.club),
        rt: rtBaoJun,
      ).first;
      expect(afterBaoJun.busted, isFalse);
      expect(afterBaoJun.stood, isFalse);
      expect(afterBaoJun.baoJunUsedThisRound, isTrue);
      expect(afterBaoJun.colossusOverstepTriggeredThisRound, isFalse);

      // 2a. 复生 saves overflow <= 2 (23 / 21 -> 23 / 23) -> 巨像越界 NOT consumed
      final rtFuShengSave = makeReverieRt();
      final pFuShengSave = PlayerState(
        id: 'p1',
        name: 'FuShengSave',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 8,
        gold: 0,
        permanentDeck: const [],
        hand: [
          makeCard('h1', CardRank.seven),
          makeCard('h2', CardRank.seven, suit: CardSuit.heart),
        ], // 14 + 9 = 23 / 21 -> 复生 raises limit to 23 and saves!
        blessings: const [
          OwnedBlessing(id: BlessingId.fuSheng),
          OwnedBlessing(id: BlessingId.juXiangYueJie),
        ],
      );
      final afterFsSave = BlessingEffects.onCardEnteredHand(
        players: [pFuShengSave],
        playerIndex: 0,
        drawnCard: makeCard('d1', CardRank.nine, suit: CardSuit.club),
        rt: rtFuShengSave,
      ).first;
      expect(afterFsSave.busted, isFalse);
      expect(afterFsSave.stood, isFalse);
      expect(afterFsSave.fuShengUsedThisRound, isTrue);
      expect(afterFsSave.colossusOverstepTriggeredThisRound, isFalse);

      // 2b. 复生 cannot save overflow > 2 (25 / 21 -> 25 / 23) -> cascades to 巨像越界!
      final rtFuShengCascade = makeReverieRt();
      final pFuShengCascade = pFuShengSave.copyWith(
        hand: [
          makeCard('h1', CardRank.eight),
          makeCard('h2', CardRank.eight, suit: CardSuit.heart),
        ], // 16 + 9 = 25 / 21 -> 复生 (+2 limit -> 23) still bust -> 巨像越界 saves at 25!
      );
      final afterFsCascade = BlessingEffects.onCardEnteredHand(
        players: [pFuShengCascade],
        playerIndex: 0,
        drawnCard: makeCard('d1', CardRank.nine, suit: CardSuit.club),
        rt: rtFuShengCascade,
      ).first;
      final fsCascadeEvents = rtFuShengCascade.drainEvents();
      expect(afterFsCascade.busted, isFalse);
      expect(afterFsCascade.stood, isTrue);
      expect(afterFsCascade.fuShengUsedThisRound, isTrue);
      expect(afterFsCascade.colossusOverstepTriggeredThisRound, isTrue);
      expect(afterFsCascade.pointLimit(21), 23);
      final bustPrevIds = fsCascadeEvents
          .where((e) => e.timing == TriggerTiming.bustPrevention)
          .map((e) => e.blessingId)
          .toList();
      expect(bustPrevIds, [BlessingId.fuSheng, BlessingId.juXiangYueJie]);

      // 3. 7的挽歌 runs BEFORE 巨像越界 when points <= 24; 巨像越界 runs when points > 24
      final rtWanGe = makeReverieRt();
      final pWanGe = PlayerState(
        id: 'p1',
        name: 'WanGe',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [makeCard('deck2', CardRank.two)],
        hand: [
          makeCard('h1', CardRank.seven),
          makeCard('h2', CardRank.seven, suit: CardSuit.heart),
        ], // 14 + 10 = 24 -> 7的挽歌 saves first!
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeWanGe),
          OwnedBlessing(id: BlessingId.juXiangYueJie),
        ],
      );
      final afterWanGe = BlessingEffects.onCardEnteredHand(
        players: [pWanGe],
        playerIndex: 0,
        drawnCard: makeCard('d1', CardRank.ten, suit: CardSuit.club),
        rt: rtWanGe,
      ).first;
      expect(afterWanGe.busted, isFalse);
      expect(afterWanGe.stood, isFalse);
      expect(afterWanGe.qiDeWanGeUsedThisRound, isTrue);
      expect(afterWanGe.colossusOverstepTriggeredThisRound, isFalse);

      final rtOver24 = makeReverieRt();
      final afterOver24 = BlessingEffects.onCardEnteredHand(
        players: [
          pWanGe.copyWith(
            hand: [
              makeCard('h1', CardRank.eight),
              makeCard('h2', CardRank.seven, suit: CardSuit.heart),
            ], // 15 + 10 = 25 > 24 -> skips 7的挽歌, triggers 巨像越界!
          ),
        ],
        playerIndex: 0,
        drawnCard: makeCard('d1', CardRank.ten, suit: CardSuit.club),
        rt: rtOver24,
      ).first;
      expect(afterOver24.busted, isFalse);
      expect(afterOver24.stood, isTrue);
      expect(afterOver24.qiDeWanGeUsedThisRound, isFalse);
      expect(afterOver24.colossusOverstepTriggeredThisRound, isTrue);

      // 4. 巨像越界 runs BEFORE 命结 on ≥8 draw; 命结 handles ≤7 draw
      final rtMingJie = makeReverieRt();
      final pMingJie = PlayerState(
        id: 'p1',
        name: 'MingJie',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: const [],
        hand: [
          makeCard('h1', CardRank.eight),
          makeCard('h2', CardRank.eight, suit: CardSuit.heart),
        ], // 16; limit = 21 + 3 (命结) = 24
        permanentLimitBonus: 3,
        blessings: const [
          OwnedBlessing(id: BlessingId.juXiangYueJie),
          OwnedBlessing(id: BlessingId.mingJie),
        ],
      );
      final afterColossusFirst = BlessingEffects.onCardEnteredHand(
        players: [pMingJie],
        playerIndex: 0,
        drawnCard: makeCard('d9', CardRank.nine, suit: CardSuit.club), // 25/24
        rt: rtMingJie,
      ).first;
      expect(afterColossusFirst.busted, isFalse);
      expect(afterColossusFirst.stood, isTrue);
      expect(afterColossusFirst.colossusOverstepTriggeredThisRound, isTrue);
      expect(afterColossusFirst.mingJieUsedThisRound, isFalse);

      final rtMingJieFallback = makeReverieRt();
      final afterMingJieFallback = BlessingEffects.onCardEnteredHand(
        players: [
          pMingJie.copyWith(
            hand: [
              makeCard('h1', CardRank.ten),
              makeCard('h2', CardRank.ten, suit: CardSuit.heart),
            ], // 20 + 7 = 27 / 24 -> 7 < 8 -> skips 巨像越界, 命结 resets to 3!
          ),
        ],
        playerIndex: 0,
        drawnCard: makeCard('d7', CardRank.seven, suit: CardSuit.club),
        rt: rtMingJieFallback,
      ).first;
      expect(afterMingJieFallback.busted, isFalse);
      expect(afterMingJieFallback.stood, isFalse);
      expect(afterMingJieFallback.colossusOverstepTriggeredThisRound, isFalse);
      expect(afterMingJieFallback.mingJieUsedThisRound, isTrue);
    });

    test('巨像越界 settlement: +4 per ≥8 number card (excluding J/Q/K/A/≤7), +12 if overstepped, skipped if busted', () {
      final rt = makeReverieRt();
      // 1. Not overstepped: 2 heavy cards (8, 10) + 1 face card (K, excluded) = +8 extra
      final normalHand = [
        makeCard('c1', CardRank.eight),
        makeCard('c2', CardRank.ten, suit: CardSuit.heart),
        makeCard('c3', CardRank.king, suit: CardSuit.club),
      ];
      final pNormal = PlayerState(
        id: 'p1',
        name: 'Normal',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentLimitBonus: 10,
        permanentDeck: normalHand,
        hand: normalHand,
        blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
      );
      final settledNormal = BlessingEffects.onSettlePlayer(pNormal, rt);
      expect(settledNormal.basePoints, 28);
      expect(settledNormal.extraPoints, 8); // 2 * 4
      expect(settledNormal.finalPoints, 36);

      // 2. Overstepped: 3 heavy cards (8, 9, 10 = 27 base) + 3*4 + 12 = 27 + 24 = 51 final
      final overstepHand = [
        makeCard('c1', CardRank.eight),
        makeCard('c2', CardRank.nine, suit: CardSuit.heart),
        makeCard('c3', CardRank.ten, suit: CardSuit.club),
      ];
      final pOverstep = pNormal.copyWith(
        permanentLimitBonus: 0,
        hand: overstepHand,
        permanentDeck: overstepHand,
        stood: true,
        colossusOverstepTriggeredThisRound: true,
      );
      final settledOverstep = BlessingEffects.onSettlePlayer(pOverstep, rt);
      expect(settledOverstep.basePoints, 27);
      expect(settledOverstep.extraPoints, 24); // 3*4 + 12
      expect(settledOverstep.finalPoints, 51);

      // 3. Busted: skipped completely
      rt.drainEvents();
      final pBusted = pOverstep.copyWith(busted: true);
      final settledBusted = BlessingEffects.onSettlePlayer(pBusted, rt);
      expect(settledBusted.basePoints, 0);
      expect(settledBusted.extraPoints, 0);
      expect(settledBusted.finalPoints, 0);
      expect(
        rt.drainEvents().where((e) => e.blessingId == BlessingId.juXiangYueJie),
        isEmpty,
      );
    });

    test('巨像越界 previewDrawOutcome & AiStrategy (risk, retrospect, enlistment, shop)', () {
      final p = PlayerState(
        id: 'ai_1',
        name: 'AI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 12,
        permanentDeck: [
          makeCard('p1', CardRank.eight),
          makeCard('p2', CardRank.nine),
          makeCard('p3', CardRank.ten),
          makeCard('p4', CardRank.nine, suit: CardSuit.heart),
        ],
        hand: [
          makeCard('h1', CardRank.ten),
          makeCard('h2', CardRank.nine, suit: CardSuit.heart),
        ], // 19 / 21 (margin = 2)
        drawPile: [
          makeCard('d1', CardRank.eight),
          makeCard('d2', CardRank.nine),
          makeCard('d3', CardRank.ten),
        ],
        blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
      );

      // 1. previewDrawOutcome with includeBustHooks true vs false
      final rawPreview = BlessingEffects.previewDrawOutcome(
        player: p,
        card: makeCard('d9', CardRank.nine),
        defaultPointLimit: 21,
        includeBustHooks: false,
      );
      expect(rawPreview.outcome, BustPreviewKind.busted);

      final hookPreview = BlessingEffects.previewDrawOutcome(
        player: p,
        card: makeCard('d9', CardRank.nine),
        defaultPointLimit: 21,
        includeBustHooks: true,
      );
      expect(hookPreview.outcome, BustPreviewKind.savedByColossusOverstep);
      expect(hookPreview.points, 28);
      expect(hookPreview.pointLimit, 21);

      // 2. cardAlreadyRevealed avoids double-applying 换血 (8->7 already happened -> busted; already-shifted 8 stays 8 -> savedByColossusOverstep)
      final pSwap = p.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.huanXue),
          OwnedBlessing(id: BlessingId.juXiangYueJie),
        ],
      );
      final unrevealed8 = BlessingEffects.previewDrawOutcome(
        player: pSwap,
        card: makeCard('s8', CardRank.eight),
        defaultPointLimit: 21,
        cardAlreadyRevealed: false,
      );
      expect(unrevealed8.outcome, BustPreviewKind.busted); // 8->7

      final revealed8 = BlessingEffects.previewDrawOutcome(
        player: pSwap,
        card: makeCard('s8', CardRank.eight), // e.g., was 9 shifted to 8
        defaultPointLimit: 21,
        cardAlreadyRevealed: true,
      );
      expect(revealed8.outcome, BustPreviewKind.savedByColossusOverstep);
      expect(revealed8.points, 27);

      // 3. Hard AI draws at 19/21 when drawPile is 8/9/10 with 巨像越界
      final rng = Random(7);
      expect(
        AiStrategy.decideStepAction(
          state: makeStepState(p, difficulty: AiDifficulty.hard),
          ai: p,
          rng: rng,
        ),
        isA<DrawCardAction>(),
      );

      // 4. Retrospect AI keeps ≥8 card that triggers 巨像越界 (and still discards if ruining exact 21 with 7的解放)
      final retro9 = makeCard(
        'r9',
        CardRank.nine,
        enchantment: CardEnchantment.retrospect,
      );
      final pRetro = p.copyWith(
        pendingInteractions: [
          PendingInteraction(
            id: 'i1',
            kind: PendingInteractionKind.retrospectDiscard,
            title: '附术·回溯',
            subtitle: '保留或丢弃',
            cardCandidates: [retro9],
          ),
        ],
      );
      final retroAct = AiStrategy.resolvePendingInteraction(
        state: makeStepState(pRetro, phase: GamePhase.resolvingStep),
        ai: pRetro,
        rng: rng,
      ) as ResolveRetrospectAction;
      expect(retroAct.discard, isFalse);

      // 5. Enlistment AI prefers high-point 10 overstep (29 + 16) over safe 2 (21)
      final cSmall = makeCard('e2', CardRank.two);
      final cTen = makeCard('e10', CardRank.ten);
      final pEnlist = p.copyWith(
        pendingInteractions: [
          PendingInteraction(
            id: 'i2',
            kind: PendingInteractionKind.enlistmentInspect,
            title: '入伍检查',
            subtitle: '选 1 张',
            cardCandidates: [cSmall, cTen],
          ),
        ],
      );
      final enlistAct = AiStrategy.resolvePendingInteraction(
        state: makeStepState(pEnlist, phase: GamePhase.resolvingStep),
        ai: pEnlist,
        rng: rng,
      ) as ResolveEnlistmentAction;
      expect(enlistAct.chosenCardId, cTen.id);

      // 6. Shop AI prioritizes buying 巨像越界 in heavyRisk archetype
      final pShop = p.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.shiFuZhe),
          OwnedBlessing(id: BlessingId.duoCheng),
          OwnedBlessing(id: BlessingId.fuSheng),
          OwnedBlessing(id: BlessingId.geLiYa),
        ],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 10,
              purchased: false,
              blessingId: BlessingId.juXiangYueJie,
              isExtraBlessing: true,
            ),
            ShopSlot(
              slotIndex: 1,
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
      );
      final buyAct = AiStrategy.decideShopAction(
        state: makeStepState(pShop, phase: GamePhase.shop),
        ai: pShop,
        rng: rng,
      ) as ShopBuySlotAction;
      expect(buyAct.slotIndex, 0);
    });

    test('万花叠影: multicolor draw +1 limit, previewDrawOutcome cardAlreadyRevealed, settlement +3/card & +10 at ≥6, bust skip, AI shop', () {
      final rt = makeReverieRt();
      final multiCard = makeCard(
        'm1',
        CardRank.five,
        enchantment: CardEnchantment.multicolor,
      );
      final plainCard = makeCard('p1', CardRank.five, suit: CardSuit.heart);

      // 1. Draw multicolor card -> roundLimitBonus +1; plain card -> +0
      var p = const PlayerState(
        id: 'p1',
        name: 'Chromatic',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 12,
        permanentDeck: [],
        blessings: [OwnedBlessing(id: BlessingId.wanHuaDieYing)],
      );

      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: multiCard,
        rt: rt,
      ).first;
      final drawEvents = rt.drainEvents();
      expect(p.roundLimitBonus, 1);
      expect(p.pointLimit(21), 22);
      final whEvent = drawEvents.singleWhere(
        (e) => e.blessingId == BlessingId.wanHuaDieYing,
      );
      expect(whEvent.timing, TriggerTiming.drawEffect);
      expect(whEvent.seatDeltas.single.limitDelta, 1);

      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: plainCard,
        rt: rt,
      ).first;
      expect(p.roundLimitBonus, 1); // unchanged on plain card
      expect(
        rt.drainEvents().where((e) => e.blessingId == BlessingId.wanHuaDieYing),
        isEmpty,
      );

      // 2. previewDrawOutcome: cardAlreadyRevealed false simulates +1 limit; true does NOT double-count
      final pNearLimit = p.copyWith(
        roundLimitBonus: 0,
        hand: [
          makeCard('h1', CardRank.ten),
          makeCard('h2', CardRank.seven, suit: CardSuit.heart),
        ], // 17 / 21
      );
      final preReveal = BlessingEffects.previewDrawOutcome(
        player: pNearLimit,
        card: makeCard(
          'm5',
          CardRank.five,
          enchantment: CardEnchantment.multicolor,
        ), // 22 vs 21+1=22 -> safe!
        defaultPointLimit: 21,
        cardAlreadyRevealed: false,
      );
      expect(preReveal.outcome, BustPreviewKind.safe);
      expect(preReveal.pointLimit, 22);

      // If already revealed (roundLimitBonus already +1), cardAlreadyRevealed: true must NOT add another +1 (stays 22, not 23)
      final alreadyRevealed = BlessingEffects.previewDrawOutcome(
        player: pNearLimit.copyWith(roundLimitBonus: 1),
        card: makeCard(
          'm5',
          CardRank.five,
          enchantment: CardEnchantment.multicolor,
        ),
        defaultPointLimit: 21,
        cardAlreadyRevealed: true,
      );
      expect(alreadyRevealed.outcome, BustPreviewKind.safe);
      expect(alreadyRevealed.pointLimit, 22);

      // 3. Settlement: 5 multicolor cards -> +15; 6 multicolor cards -> 6*3 + 10 = +28; busted -> 0
      List<PlayingCard> multiHand(int count) => [
        for (int i = 0; i < count; i++)
          makeCard(
            'mc_$i',
            CardRank.two,
            suit: CardSuit.values[i % 4],
            enchantment: CardEnchantment.multicolor,
          ),
      ];

      final settled5 = BlessingEffects.onSettlePlayer(
        p.copyWith(hand: multiHand(5), permanentLimitBonus: 10),
        rt,
      );
      expect(settled5.basePoints, 10);
      expect(settled5.extraPoints, 15);
      expect(settled5.finalPoints, 25);

      final settled6 = BlessingEffects.onSettlePlayer(
        p.copyWith(hand: multiHand(6), permanentLimitBonus: 10),
        rt,
      );
      expect(settled6.basePoints, 12);
      expect(settled6.extraPoints, 28); // 6*3 + 10
      expect(settled6.finalPoints, 40);

      rt.drainEvents();
      final settledBust = BlessingEffects.onSettlePlayer(
        p.copyWith(hand: multiHand(6), busted: true),
        rt,
      );
      expect(settledBust.extraPoints, 0);
      expect(settledBust.finalPoints, 0);
      expect(
        rt.drainEvents().where((e) => e.blessingId == BlessingId.wanHuaDieYing),
        isEmpty,
      );

      // 4. AI shop scoring prioritizes 万花叠影 in chromatic builds
      final pShop = PlayerState(
        id: 'ai_1',
        name: 'ChromaticAI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 12,
        permanentDeck: multiHand(4),
        blessings: const [
          OwnedBlessing(id: BlessingId.huaCheYouXing),
          OwnedBlessing(id: BlessingId.feiSeZhiXing),
          OwnedBlessing(id: BlessingId.zhaoShiChiCheng),
          OwnedBlessing(id: BlessingId.zhaoShiBenFang),
        ],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 10,
              purchased: false,
              blessingId: BlessingId.wanHuaDieYing,
              isExtraBlessing: true,
            ),
            ShopSlot(
              slotIndex: 1,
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
      );
      final buyAct = AiStrategy.decideShopAction(
        state: makeStepState(pShop, phase: GamePhase.shop),
        ai: pShop,
        rng: Random(11),
      ) as ShopBuySlotAction;
      expect(buyAct.slotIndex, 0);
    });
  });

  group('Reverie P2: 全员征召 (Shop Engine & AI)', () {
    const reverieConfig = GameBalanceConfig(cardPoolMode: CardPoolMode.reverie);

    GameState makeShopState({
      required PlayerState human,
      int roundNumber = 2,
      GameBalanceConfig config = reverieConfig,
      AiDifficulty difficulty = AiDifficulty.hard,
    }) {
      return GameState(
        config: config,
        aiDifficulty: difficulty,
        roundNumber: roundNumber,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: [
          human,
          const PlayerState(
            id: 'ai_1',
            name: 'AI1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: [],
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
    }

    test('全员征召 grants 2 0-gold 3-card pack hauls with loot_r_s_ ids, no PendingInteraction, 3rd pack reverts to 1-gold 3-choose-1, changePack unaffected', () {
      const baseDeck = [
        PlayingCard(id: 'init_1', suit: CardSuit.spade, rank: CardRank.five),
      ];
      final human = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0, // 0 gold can still buy both free-all packs!
        permanentDeck: baseDeck,
        blessings: const [OwnedBlessing(id: BlessingId.quanYuanZhengZhao)],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.changePack,
              basePrice: 2,
              purchased: false,
              changePackType: ChangePackType.random,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              locked: true,
              cardPackType: CardPackType.heart,
            ),
            ShopSlot(
              slotIndex: 2,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.large,
            ),
            ShopSlot(
              slotIndex: 3,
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
      );

      final engine = GameEngine.fromState(
        makeShopState(human: human, roundNumber: 3),
        seed: 101,
      );

      // 1. Change pack is NOT free -> buying at 0 gold does nothing
      var s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(s.playerById('human').shopState!.slots[0].purchased, isFalse);
      expect(s.playerById('human').freeAllPacksUsedThisShop, 0);
      expect(s.playerById('human').remainingFreeAllPacks(s.config), 2);
      expect(s.playerById('human').hasPendingInteraction, isFalse);

      // 2. First card pack at 0 gold -> free all-3 haul (1/2), unlocks slot, no PendingInteraction
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 1),
      );
      final pAfterFirst = s.playerById('human');
      expect(pAfterFirst.gold, 0);
      expect(pAfterFirst.freeAllPacksUsedThisShop, 1);
      expect(pAfterFirst.remainingFreeAllPacks(s.config), 1);
      expect(pAfterFirst.shopState!.slots[1].purchased, isTrue);
      expect(pAfterFirst.shopState!.slots[1].locked, isFalse);
      expect(pAfterFirst.shopState!.blessingDiscountActive, isTrue);
      expect(pAfterFirst.hasPendingInteraction, isFalse);
      expect(s.lastDispatchEvents, isEmpty);

      final loot1 = pAfterFirst.shopState!.lastPackLoot;
      expect(loot1, isNotNull);
      expect(loot1!.id, startsWith('loot_r3_s0_'));
      expect(loot1.packType, CardPackType.heart);
      expect(loot1.cards.length, 3);
      expect(loot1.doubledByKuoJun, isFalse);
      expect(loot1.cards.every((c) => c.suit == CardSuit.heart), isTrue);
      expect(pAfterFirst.permanentDeck.length, baseDeck.length + 3);
      expect(
        pAfterFirst.permanentDeck.sublist(1).map((c) => c.id).toList(),
        loot1.cards.map((c) => c.id).toList(),
      );
      expect(
        s.battleLog.any((l) => l.contains('全员征召（1/2）') && l.contains('红桃牌牌包')),
        isTrue,
      );

      // 3. Second card pack in same shop is ALSO 0 gold free all-3 haul (2/2)!
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 2),
      );
      final pAfterSecond = s.playerById('human');
      expect(pAfterSecond.gold, 0);
      expect(pAfterSecond.freeAllPacksUsedThisShop, 2);
      expect(pAfterSecond.remainingFreeAllPacks(s.config), 0);
      expect(pAfterSecond.shopState!.slots[2].purchased, isTrue);
      expect(pAfterSecond.hasPendingInteraction, isFalse);
      expect(pAfterSecond.permanentDeck.length, baseDeck.length + 6);
      final loot2 = pAfterSecond.shopState!.lastPackLoot;
      expect(loot2, isNotNull);
      expect(loot2!.id, startsWith('loot_r3_s0_'));
      expect(loot2.id, isNot(loot1.id));
      expect(loot2.packType, CardPackType.large);
      expect(loot2.cards.length, 3);
      expect(
        s.battleLog.any((l) => l.contains('全员征召（2/2）') && l.contains('大牌牌包')),
        isTrue,
      );

      // 4. Third card pack in same shop reverts to 1 gold: cannot buy with 0 gold
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 3),
      );
      expect(s.playerById('human').shopState!.slots[3].purchased, isFalse);
      expect(s.playerById('human').shopState!.lastPackLoot?.id, loot2.id);

      // Give 3 gold to verify paid 3rd cardPack & paid changePack
      final enginePaid = GameEngine.fromState(
        s.copyWith(
          players: [s.playerById('human').copyWith(gold: 3), s.players[1]],
        ),
        seed: 102,
      );
      var sp = enginePaid.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 3),
      );
      final pAfterThird = sp.playerById('human');
      expect(pAfterThird.gold, 2); // paid 1 gold
      expect(pAfterThird.freeAllPacksUsedThisShop, 2);
      expect(pAfterThird.shopState!.slots[3].purchased, isTrue);
      expect(pAfterThird.shopState!.lastPackLoot, isNull); // cleared!
      expect(
        pAfterThird.currentInteraction?.kind,
        PendingInteractionKind.choosePackCard,
      );
      expect(pAfterThird.currentInteraction!.cardCandidates.length, 3);

      // Resolve choosePackCard -> then verify changePack costs 2 gold
      sp = enginePaid.dispatch(const ResolvePackCardAction(playerId: 'human'));
      sp = enginePaid.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(sp.playerById('human').gold, 0); // paid 2 gold
      expect(
        sp.playerById('human').currentInteraction?.kind,
        PendingInteractionKind.chooseChangeCardAndEffect,
      );
    });

    test('Buying a paid pack first, then buying 全员征召 in the same shop still grants full 2 immediate 0-gold all-3 hauls', () {
      final human = PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold:
            4, // 1 gold for pack 0 + 3 gold for discounted 全员征召 -> 0 gold left
        permanentDeck: const [
          PlayingCard(id: 'd1', suit: CardSuit.club, rank: CardRank.four),
        ],
        blessings: const [],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.small,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.blessing,
              basePrice: 5,
              purchased: false,
              blessingId: BlessingId.quanYuanZhengZhao,
            ),
            ShopSlot(
              slotIndex: 2,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.face,
            ),
            ShopSlot(
              slotIndex: 3,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.heart,
            ),
          ],
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
        ),
      );

      final engine = GameEngine.fromState(
        makeShopState(human: human, roundNumber: 2),
        seed: 202,
      );

      // 1. Buy pack 0 normally for 1 gold -> 3-choose-1, freeAllPacksUsedThisShop stays 0
      var s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(s.playerById('human').gold, 3);
      expect(s.playerById('human').freeAllPacksUsedThisShop, 0);
      expect(
        s.playerById('human').currentInteraction?.kind,
        PendingInteractionKind.choosePackCard,
      );
      final pickId = s
          .playerById('human')
          .currentInteraction!
          .cardCandidates
          .first
          .id;
      s = engine.dispatch(
        ResolvePackCardAction(playerId: 'human', chosenCardId: pickId),
      );
      expect(s.playerById('human').permanentDeck.length, 2);

      // 2. Buy 全员征召 for discounted 3 gold -> 0 gold left, freeAllPacksUsedThisShop still 0 (2 remaining)
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 1),
      );
      expect(s.playerById('human').gold, 0);
      expect(
        s.playerById('human').hasBlessing(BlessingId.quanYuanZhengZhao),
        isTrue,
      );
      expect(s.playerById('human').freeAllPacksUsedThisShop, 0);
      expect(s.playerById('human').remainingFreeAllPacks(s.config), 2);

      // 3. Immediately buy pack 2 for 0 gold -> all 3 face cards enter deck directly (1/2)
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 2),
      );
      final afterFirst = s.playerById('human');
      expect(afterFirst.gold, 0);
      expect(afterFirst.freeAllPacksUsedThisShop, 1);
      expect(afterFirst.remainingFreeAllPacks(s.config), 1);
      expect(afterFirst.hasPendingInteraction, isFalse);
      expect(afterFirst.permanentDeck.length, 5); // 2 + 3
      expect(afterFirst.shopState!.lastPackLoot, isNotNull);
      expect(afterFirst.shopState!.lastPackLoot!.id, startsWith('loot_r2_s0_'));
      expect(afterFirst.shopState!.lastPackLoot!.packType, CardPackType.face);
      expect(afterFirst.shopState!.lastPackLoot!.cards.length, 3);

      // 4. Immediately buy pack 3 for 0 gold -> all 3 heart cards enter deck directly (2/2)
      s = engine.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 3),
      );
      final afterSecond = s.playerById('human');
      expect(afterSecond.gold, 0);
      expect(afterSecond.freeAllPacksUsedThisShop, 2);
      expect(afterSecond.remainingFreeAllPacks(s.config), 0);
      expect(afterSecond.hasPendingInteraction, isFalse);
      expect(afterSecond.permanentDeck.length, 8); // 5 + 3
      expect(afterSecond.shopState!.lastPackLoot, isNotNull);
      expect(afterSecond.shopState!.lastPackLoot!.packType, CardPackType.heart);
      expect(afterSecond.shopState!.lastPackLoot!.cards.length, 3);
    });

    test('全员征召 synergies: 扩军 (+6 cards & doubledByKuoJun), 汇聚 (+6 limit/+6 gold), 新兵训练 (6 rolls), 消费主义 (only 1 roll)', () {
      // Test across multiple seeds to verify:
      // - 扩军 always adds 6 cards and sets doubledByKuoJun == true (loot.cards stays 3)
      // - 汇聚 (heart) on heart pack always grants +6 permanentLimitBonus and +6 gold
      // - 消费主义 NEVER increments permanentExtraPoints by more than 1 in a single free-all buy
      // - 新兵训练 can exceed 3 triggers (proving all 6 gained cards roll it)
      int maxXinBingLimitGain = 0;
      int xiaoFeiHitCount = 0;
      int xiaoFeiMissCount = 0;

      for (int seed = 1; seed <= 40; seed++) {
        final human = PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: const [],
          blessings: const [
            OwnedBlessing(id: BlessingId.quanYuanZhengZhao),
            OwnedBlessing(id: BlessingId.kuoJun),
            OwnedBlessing(id: BlessingId.huiJu, chosenSuit: CardSuit.heart),
            OwnedBlessing(id: BlessingId.xinBingXunLian),
            OwnedBlessing(id: BlessingId.xiaoFeiZhuYi),
          ],
          shopState: const ShopState(
            slots: [
              ShopSlot(
                slotIndex: 0,
                kind: ShopItemKind.cardPack,
                basePrice: 1,
                purchased: false,
                cardPackType: CardPackType.heart,
              ),
            ],
            blessingDiscountActive: false,
            refreshesDone: 0,
            ready: false,
          ),
        );

        final engine = GameEngine.fromState(
          makeShopState(human: human, roundNumber: 4),
          seed: seed,
        );
        final after = engine
            .dispatch(const ShopBuySlotAction(playerId: 'human', slotIndex: 0))
            .playerById('human');

        expect(after.hasPendingInteraction, isFalse);
        expect(after.permanentDeck.length, 6); // 3 cards * 2 (扩军)
        expect(after.gold, 6); // 汇聚 +1 gold * 6 heart cards
        expect(after.shopState!.lastPackLoot, isNotNull);
        expect(after.shopState!.lastPackLoot!.cards.length, 3);
        expect(after.shopState!.lastPackLoot!.doubledByKuoJun, isTrue);

        // 消费主义 runs exactly ONCE per purchase (0 or 1, never >= 2)
        expect(after.permanentExtraPoints, anyOf(0, 1));
        if (after.permanentExtraPoints == 1) {
          xiaoFeiHitCount++;
        } else {
          xiaoFeiMissCount++;
        }

        // 汇聚 contributes exactly +6 permanentLimitBonus; remainder is from 新兵训练 (0..6)
        final xinBingBonus = after.permanentLimitBonus - 6;
        expect(xinBingBonus, inInclusiveRange(0, 6));
        if (xinBingBonus > maxXinBingLimitGain) {
          maxXinBingLimitGain = xinBingBonus;
        }
      }

      expect(xiaoFeiHitCount, greaterThan(0));
      expect(xiaoFeiMissCount, greaterThan(0));
      expect(maxXinBingLimitGain, greaterThan(3));
    });

    test('Subsequent shop actions (toggleLock, refresh, non-free buy, ready) clear lastPackLoot', () {
      PlayerState buildReadyToLootPlayer() => PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 10,
        permanentDeck: const [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.six),
        ],
        blessings: const [OwnedBlessing(id: BlessingId.quanYuanZhengZhao)],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.small,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.blessing,
              basePrice: 5,
              purchased: false,
              blessingId: BlessingId.kuoJun,
            ),
          ],
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
        ),
      );

      // 1. Toggle lock clears lastPackLoot
      final eLock = GameEngine.fromState(
        makeShopState(human: buildReadyToLootPlayer()),
        seed: 301,
      );
      eLock.dispatch(const ShopBuySlotAction(playerId: 'human', slotIndex: 0));
      expect(
        eLock.state.playerById('human').shopState!.lastPackLoot,
        isNotNull,
      );
      eLock.dispatch(
        const ShopToggleLockAction(playerId: 'human', slotIndex: 1),
      );
      expect(eLock.state.playerById('human').shopState!.lastPackLoot, isNull);

      // 2. Refresh clears lastPackLoot
      final eRefresh = GameEngine.fromState(
        makeShopState(human: buildReadyToLootPlayer()),
        seed: 302,
      );
      eRefresh.dispatch(
        const ShopBuySlotAction(playerId: 'human', slotIndex: 0),
      );
      expect(
        eRefresh.state.playerById('human').shopState!.lastPackLoot,
        isNotNull,
      );
      eRefresh.dispatch(const ShopRefreshAction(playerId: 'human'));
      expect(
        eRefresh.state.playerById('human').shopState!.lastPackLoot,
        isNull,
      );

      // 3. Non-free buy (blessing) clears lastPackLoot
      final eBuy = GameEngine.fromState(
        makeShopState(human: buildReadyToLootPlayer()),
        seed: 303,
      );
      eBuy.dispatch(const ShopBuySlotAction(playerId: 'human', slotIndex: 0));
      expect(eBuy.state.playerById('human').shopState!.lastPackLoot, isNotNull);
      eBuy.dispatch(const ShopBuySlotAction(playerId: 'human', slotIndex: 1));
      expect(eBuy.state.playerById('human').shopState!.lastPackLoot, isNull);

      // 4. ShopReady clears lastPackLoot (keep AI not-ready so we stay in shop to inspect)
      final eReady = GameEngine.fromState(
        makeShopState(human: buildReadyToLootPlayer()).copyWith(
          players: [
            buildReadyToLootPlayer(),
            const PlayerState(
              id: 'ai_1',
              name: 'AI1',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: [],
              blessings: [],
              shopState: ShopState(
                slots: [],
                blessingDiscountActive: false,
                refreshesDone: 0,
                ready: false,
              ),
            ),
          ],
        ),
        seed: 304,
      );
      eReady.dispatch(const ShopBuySlotAction(playerId: 'human', slotIndex: 0));
      expect(
        eReady.state.playerById('human').shopState!.lastPackLoot,
        isNotNull,
      );
      eReady.dispatch(const ShopReadyAction(playerId: 'human'));
      expect(eReady.state.phase, GamePhase.shop);
      expect(eReady.state.playerById('human').shopState!.ready, isTrue);
      expect(eReady.state.playerById('human').shopState!.lastPackLoot, isNull);
    });

    test('AiStrategy prioritizes 0-gold free-all cardPack (even at 0 gold or alongside discounted staple) and values 全员征召 in army builds', () {
      final rng = Random(404);

      // 1. At 0 gold with 全员征召 active, AI buys the 0-gold cardPack instead of standing ready
      final zeroGoldAi = PlayerState(
        id: 'ai_1',
        name: 'ArmyAI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: const [],
        blessings: const [OwnedBlessing(id: BlessingId.quanYuanZhengZhao)],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 5,
              purchased: false,
              blessingId: BlessingId.zhongHun,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.small,
            ),
            ShopSlot(
              slotIndex: 2,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.enchanted,
            ),
          ],
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
        ),
      );
      final zeroGoldAct = AiStrategy.decideShopAction(
        state: makeShopState(human: zeroGoldAi),
        ai: zeroGoldAi,
        rng: rng,
      );
      expect(zeroGoldAct, isA<ShopBuySlotAction>());
      // Prefers the enchanted pack among 0-gold packs
      expect((zeroGoldAct as ShopBuySlotAction).slotIndex, 2);

      // 1b. After 1st free-all pack used (1/2), AI at 0 gold still buys the 2nd 0-gold cardPack
      final secondFreeAi = zeroGoldAi.copyWith(
        freeAllPacksUsedThisShop: 1,
        shopState: zeroGoldAi.shopState!.copyWith(
          slots: [
            zeroGoldAi.shopState!.slots[0],
            zeroGoldAi.shopState!.slots[1],
            zeroGoldAi.shopState!.slots[2].copyWith(purchased: true),
          ],
        ),
      );
      final secondFreeAct = AiStrategy.decideShopAction(
        state: makeShopState(human: secondFreeAi),
        ai: secondFreeAi,
        rng: rng,
      );
      expect(secondFreeAct, isA<ShopBuySlotAction>());
      expect((secondFreeAct as ShopBuySlotAction).slotIndex, 1);

      // 1c. After both free-all packs used (2/2) at 0 gold (and refresh already used), AI stands ready
      final exhaustedAi = secondFreeAi.copyWith(
        freeAllPacksUsedThisShop: 2,
        shopState: secondFreeAi.shopState!.copyWith(refreshesDone: 1),
      );
      final exhaustedAct = AiStrategy.decideShopAction(
        state: makeShopState(human: exhaustedAi),
        ai: exhaustedAi,
        rng: rng,
      );
      expect(exhaustedAct, isA<ShopReadyAction>());

      // 2. Even with 10 gold and a discounted staple blessing, AI grabs the 0-gold free-all pack first
      final richAi = zeroGoldAi.copyWith(gold: 10);
      final richAct = AiStrategy.decideShopAction(
        state: makeShopState(human: richAi),
        ai: richAi,
        rng: rng,
      );
      expect(richAct, isA<ShopBuySlotAction>());
      expect((richAct as ShopBuySlotAction).slotIndex, 2);

      // 3. Army build (扩军 / 新兵训练 / 消耗战 / 兵源完备) strongly prefers buying 全员征召 over an unrelated staple
      final armyBuilderAi = PlayerState(
        id: 'ai_1',
        name: 'ArmyAI',
        seatIndex: 0,
        seatType: SeatType.ai,
        hp: 10,
        gold: 10,
        permanentDeck: const [],
        blessings: const [
          OwnedBlessing(id: BlessingId.kuoJun),
          OwnedBlessing(id: BlessingId.xinBingXunLian),
        ],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 5,
              purchased: false,
              blessingId: BlessingId.rongQiKuoZhang, // universal staple
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.blessing,
              basePrice: 5,
              purchased: false,
              blessingId: BlessingId.quanYuanZhengZhao,
            ),
          ],
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
        ),
      );
      final armyPick = AiStrategy.decideShopAction(
        state: makeShopState(human: armyBuilderAi),
        ai: armyBuilderAi,
        rng: rng,
      );
      expect(armyPick, isA<ShopBuySlotAction>());
      expect((armyPick as ShopBuySlotAction).slotIndex, 1);

      // Also check synergy with 消耗战 + 兵源完备
      final armyBuilder2 = armyBuilderAi.copyWith(
        blessings: const [
          OwnedBlessing(id: BlessingId.xiaoHaoZhan),
          OwnedBlessing(id: BlessingId.bingYuanWanBei),
        ],
      );
      final armyPick2 = AiStrategy.decideShopAction(
        state: makeShopState(human: armyBuilder2),
        ai: armyBuilder2,
        rng: rng,
      );
      expect(armyPick2, isA<ShopBuySlotAction>());
      expect((armyPick2 as ShopBuySlotAction).slotIndex, 1);
    });
  });

  group('附术·火种 (CardEnchantment.ember) Rules & Combos', () {
    BlessingRuntime makeReverieRt([int seed = 1]) {
      int cId = 0;
      int iId = 0;
      return BlessingRuntime(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        rng: Random(seed),
        nextCardId: () => 'ec_${++cId}',
        nextInteractionId: () => 'ei_${++iId}',
      );
    }

    test('Tier 1/2 non-bust consume (-1/-3 limit), reward, and escalate-pass to opponent; Tier 3 (-5 limit) defuses & destroys', () {
      expect(EmberRules.limitPenaltyForTier(1), 1);
      expect(EmberRules.limitPenaltyForTier(2), 3);
      expect(EmberRules.limitPenaltyForTier(3), 5);
      expect(EmberRules.tierFromLimitDelta(-1), 1);
      expect(EmberRules.tierFromLimitDelta(-3), 2);
      expect(EmberRules.tierFromLimitDelta(-5), 3);

      final rt = makeReverieRt(11);
      const emberT1 = PlayingCard(
        id: 'e1',
        suit: CardSuit.heart,
        rank: CardRank.five,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      const oppPlain = PlayingCard(
        id: 'op1',
        suit: CardSuit.spade,
        rank: CardRank.six,
      );
      const oppGold = PlayingCard(
        id: 'op_g',
        suit: CardSuit.club,
        rank: CardRank.four,
        enchantment: CardEnchantment.gold,
      );

      const carrier = PlayerState(
        id: 'p0',
        name: 'Carrier',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 1,
        permanentDeck: [emberT1],
        hand: [PlayingCard(id: 'h1', suit: CardSuit.club, rank: CardRank.ten)],
        blessings: [],
      );
      const opp = PlayerState(
        id: 'p1',
        name: 'Opp',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [oppGold, oppPlain],
        drawPile: [oppGold, oppPlain],
        blessings: [],
      );

      // Tier 1 draw: 10 + 5 = 15 <= 20 (limit 21 - 1) -> +2 gold, pass Tier 2 to oppPlain
      final afterT1 = BlessingEffects.onCardEnteredHand(
        players: const [carrier, opp],
        playerIndex: 0,
        drawnCard: emberT1,
        rt: rt,
      );
      final eventsT1 = rt.drainEvents();
      final p0AfterT1 = afterT1[0];
      final p1AfterT1 = afterT1[1];

      expect(p0AfterT1.busted, isFalse);
      expect(p0AfterT1.pointLimit(21), 20);
      expect(p0AfterT1.gold, 3); // 1 + 2
      expect(p0AfterT1.roundExtraPoints, 0);
      expect(p0AfterT1.permanentDeck.first.enchantment, isNull);
      expect(p0AfterT1.hand.last.enchantment, isNull);
      expect(EmberRules.playerHasEmber(p0AfterT1), isFalse);

      // Opp received Tier 2 ember on oppPlain (never overwriting oppGold)
      expect(EmberRules.playerHasEmber(p1AfterT1), isTrue);
      final passedDeckCard = p1AfterT1.permanentDeck.firstWhere(
        (c) => c.id == 'op1',
      );
      final passedPileCard = p1AfterT1.drawPile.firstWhere(
        (c) => c.id == 'op1',
      );
      expect(passedDeckCard.enchantment, CardEnchantment.ember);
      expect(passedDeckCard.resolvedEmberTier, 2);
      expect(passedPileCard.enchantment, CardEnchantment.ember);
      expect(passedPileCard.resolvedEmberTier, 2);
      expect(
        p1AfterT1.permanentDeck.firstWhere((c) => c.id == 'op_g').enchantment,
        CardEnchantment.gold,
      );

      // Events emit in strict order: consume flip (-limit) -> reward (+gold) -> pass transfer (1 -> 2)
      final consumeEvIdx = eventsT1.indexWhere(
        (e) =>
            e.enchantment == CardEnchantment.ember && e.subjectCardId != null,
      );
      final consumeEv = eventsT1[consumeEvIdx];
      expect(consumeEv.subjectCardId, 'e1');
      expect(consumeEv.seatDeltas.first.limitDelta, -1);

      final postBustEmberEvs = eventsT1
          .where(
            (e) =>
                e.enchantment == CardEnchantment.ember &&
                e.subjectCardId == null,
          )
          .toList();
      expect(postBustEmberEvs.length, 2);
      final rewardEv = postBustEmberEvs[0];
      final passEv = postBustEmberEvs[1];
      expect(eventsT1.indexOf(rewardEv), greaterThan(consumeEvIdx));
      expect(eventsT1.indexOf(passEv), greaterThan(eventsT1.indexOf(rewardEv)));
      expect(rewardEv.emberCoolingToPlayerId, isNull);
      expect(
        rewardEv.effects.any((e) => e.icon == TriggerEffectIcon.gold),
        isTrue,
      );
      expect(passEv.sourceSubtitle, contains('2 阶'));
      expect(passEv.emberCoolingFromPlayerId, 'p0');
      expect(passEv.emberCoolingToPlayerId, 'p1');
      expect(passEv.emberCoolingFromTier, 1);
      expect(passEv.emberCoolingToTier, 2);

      // Tier 2 draw by Opp: 6 <= 18 (21 - 3) -> +3 gold, +3 extra, pass Tier 3 back to p0
      final afterT2 = BlessingEffects.onCardEnteredHand(
        players: afterT1,
        playerIndex: 1,
        drawnCard: passedPileCard,
        rt: rt,
      );
      final eventsT2 = rt.drainEvents();
      expect(afterT2[1].busted, isFalse);
      expect(afterT2[1].pointLimit(21), 18); // 21 - 3
      final consumeEvT2 = eventsT2.firstWhere(
        (e) =>
            e.enchantment == CardEnchantment.ember && e.subjectCardId != null,
      );
      expect(consumeEvT2.seatDeltas.first.limitDelta, -3);
      expect(afterT2[1].gold, 3);
      expect(afterT2[1].roundExtraPoints, 3);
      expect(EmberRules.playerHasEmber(afterT2[1]), isFalse);
      expect(EmberRules.playerHasEmber(afterT2[0]), isTrue);
      final tier3Card = afterT2[0].permanentDeck.firstWhere((c) => c.isEmber);
      expect(tier3Card.resolvedEmberTier, 3);

      // Tier 3 draw (extreme defuse) with 火种空投 bonus: +4 +2 = +6 gold, +8 +4 = +12 extra, destroyed!
      final p0ReadyT3 = afterT2[0].copyWith(
        hand: const [],
        roundLimitBonus: 0,
        roundExtraPoints: 0,
        gold: 0,
        permanentDeck: [tier3Card],
      );
      final afterT3 = BlessingEffects.onCardEnteredHand(
        players: [p0ReadyT3, afterT2[1]],
        playerIndex: 0,
        drawnCard: tier3Card,
        rt: rt,
        activeRoundModifier: RoundModifierId.emberAirdrop,
      );
      final eventsT3 = rt.drainEvents();
      expect(afterT3[0].busted, isFalse);
      expect(afterT3[0].pointLimit(21), 16); // 21 - 5
      final consumeEvT3 = eventsT3.firstWhere(
        (e) =>
            e.enchantment == CardEnchantment.ember && e.subjectCardId != null,
      );
      expect(consumeEvT3.seatDeltas.first.limitDelta, -5);
      expect(afterT3[0].gold, 6); // 4 base + 2 airdrop
      expect(afterT3[0].roundExtraPoints, 12); // 8 base + 4 airdrop
      expect(EmberRules.globalEmberCount(afterT3), 0);

      // previewDrawOutcome mirrors -1 / -3 / -5 limit penalties
      const previewPlayer = PlayerState(
        id: 'pv',
        name: 'PV',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        hand: [PlayingCard(id: 'h10', suit: CardSuit.club, rank: CardRank.ten)],
        blessings: [],
      );
      for (final entry in [(1, 20), (2, 18), (3, 16)]) {
        final pv = BlessingEffects.previewDrawOutcome(
          player: previewPlayer,
          card: PlayingCard(
            id: 'pv_e${entry.$1}',
            suit: CardSuit.heart,
            rank: CardRank.five,
            enchantment: CardEnchantment.ember,
            emberTier: entry.$1,
          ),
          defaultPointLimit: 21,
        );
        expect(pv.pointLimit, entry.$2);
      }
    });

    test('Bust-prevention saves (复生 / 命结 / 巨像越界) count as non-bust for ember reward & pass/defuse', () {
      final rt = makeReverieRt(22);
      const emberT2 = PlayingCard(
        id: 'e2',
        suit: CardSuit.diamond,
        rank: CardRank.ten,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const oppCard = PlayingCard(
        id: 'oc1',
        suit: CardSuit.club,
        rank: CardRank.three,
      );

      // 1. 复生 saves 10 + 10 = 20 against limit 18 (21 - 3, overflow = 2) -> 复生 raises limit to 20 -> NOT busted!
      const carrierFuSheng = PlayerState(
        id: 'p0',
        name: 'FuSheng',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 8,
        gold: 0,
        permanentDeck: [emberT2],
        hand: [PlayingCard(id: 'h1', suit: CardSuit.spade, rank: CardRank.ten)],
        blessings: [OwnedBlessing(id: BlessingId.fuSheng)],
      );
      const opp = PlayerState(
        id: 'p1',
        name: 'Opp',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [oppCard],
        drawPile: [oppCard],
        blessings: [],
      );

      final res1 = BlessingEffects.onCardEnteredHand(
        players: const [carrierFuSheng, opp],
        playerIndex: 0,
        drawnCard: emberT2,
        rt: rt,
      );
      rt.drainEvents();
      expect(res1[0].busted, isFalse);
      expect(res1[0].fuShengUsedThisRound, isTrue);
      expect(res1[0].gold, 6); // 复生 +3 & Tier 2 ember +3
      expect(res1[0].roundExtraPoints, 3);
      expect(EmberRules.playerHasEmber(res1[1]), isTrue);
      expect(
        res1[1].permanentDeck.firstWhere((c) => c.isEmber).resolvedEmberTier,
        3,
      );

      // 2. 巨像越界 saves heavy number card carrying Tier 3 ember -> forced stand + Tier 3 defuse
      const heavyEmberT3 = PlayingCard(
        id: 'e3',
        suit: CardSuit.spade,
        rank: CardRank.nine,
        enchantment: CardEnchantment.ember,
        emberTier: 3,
      );
      const carrierColossus = PlayerState(
        id: 'p0',
        name: 'Colossus',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [heavyEmberT3],
        hand: [
          PlayingCard(id: 'h1', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(id: 'h2', suit: CardSuit.club, rank: CardRank.five),
        ],
        blessings: [OwnedBlessing(id: BlessingId.juXiangYueJie)],
      );
      final res2 = BlessingEffects.onCardEnteredHand(
        players: const [carrierColossus, opp],
        playerIndex: 0,
        drawnCard: heavyEmberT3,
        rt: rt,
      );
      rt.drainEvents();
      expect(res2[0].busted, isFalse);
      expect(res2[0].stood, isTrue);
      expect(res2[0].colossusOverstepTriggeredThisRound, isTrue);
      expect(res2[0].gold, 4);
      expect(res2[0].roundExtraPoints, 8);
      expect(EmberRules.globalEmberCount(res2), 0);
    });

    test('Bust explosion destroys ember with no carrier reward and grants +0/+1/+2 gold to alive opponents (respecting 孤注一掷)', () {
      final rt = makeReverieRt(33);
      PlayerState makeOpp(
        String id,
        int seat, {
        bool eliminated = false,
        bool guZhu = false,
      }) => PlayerState(
        id: id,
        name: id,
        seatIndex: seat,
        seatType: SeatType.ai,
        hp: eliminated ? 0 : 10,
        eliminated: eliminated,
        gold: 0,
        permanentDeck: const [
          PlayingCard(id: 'c', suit: CardSuit.club, rank: CardRank.two),
        ],
        blessings: guZhu
            ? const [OwnedBlessing(id: BlessingId.guZhuYiZhi)]
            : const [],
      );

      for (final tier in [1, 2, 3]) {
        final emberCard = PlayingCard(
          id: 'boom_$tier',
          suit: CardSuit.spade,
          rank: CardRank.ten,
          enchantment: CardEnchantment.ember,
          emberTier: tier,
        );
        final carrier = PlayerState(
          id: 'p0',
          name: 'Carrier',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 2,
          permanentDeck: [emberCard],
          hand: const [
            PlayingCard(id: 'h1', suit: CardSuit.heart, rank: CardRank.ten),
            PlayingCard(id: 'h2', suit: CardSuit.club, rank: CardRank.five),
          ],
          blessings: const [],
        );
        final players = [
          carrier,
          makeOpp('alive_1', 1),
          makeOpp('guzhu_2', 2, guZhu: true),
          makeOpp('dead_3', 3, eliminated: true),
        ];

        final after = BlessingEffects.onCardEnteredHand(
          players: players,
          playerIndex: 0,
          drawnCard: emberCard,
          rt: rt,
        );
        rt.drainEvents();
        final expectedOppGold = tier == 1 ? 0 : (tier == 2 ? 1 : 2);
        expect(after[0].busted, isTrue);
        expect(after[0].gold, 2); // no reward
        expect(after[0].roundExtraPoints, 0);
        expect(EmberRules.globalEmberCount(after), 0);
        expect(after[1].gold, expectedOppGold);
        expect(after[2].gold, 0); // 孤注一掷 blocks gold
        expect(after[3].gold, 0); // eliminated player gets nothing
      }
    });

    test('No eligible opponent safely extinguishes ember while carrier still keeps survival reward', () {
      final rt = makeReverieRt(44);
      const emberT2 = PlayingCard(
        id: 'e2',
        suit: CardSuit.heart,
        rank: CardRank.four,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const carrier = PlayerState(
        id: 'p0',
        name: 'Carrier',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 1,
        permanentDeck: [emberT2],
        blessings: [],
      );
      // Opp 1 already holds an ember; Opp 2 has only enchanted cards; Opp 3 is eliminated.
      const oppWithEmber = PlayerState(
        id: 'p1',
        name: 'HasEmber',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [
          PlayingCard(
            id: 'o1_e',
            suit: CardSuit.spade,
            rank: CardRank.two,
            enchantment: CardEnchantment.ember,
            emberTier: 1,
          ),
          PlayingCard(id: 'o1_p', suit: CardSuit.club, rank: CardRank.three),
        ],
        blessings: [],
      );
      const oppAllEnchanted = PlayerState(
        id: 'p2',
        name: 'AllEnch',
        seatIndex: 2,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [
          PlayingCard(
            id: 'o2_g',
            suit: CardSuit.diamond,
            rank: CardRank.five,
            enchantment: CardEnchantment.gold,
          ),
        ],
        blessings: [],
      );
      const oppDead = PlayerState(
        id: 'p3',
        name: 'Dead',
        seatIndex: 3,
        seatType: SeatType.ai,
        hp: 0,
        eliminated: true,
        gold: 0,
        permanentDeck: [
          PlayingCard(id: 'o3_p', suit: CardSuit.heart, rank: CardRank.two),
        ],
        blessings: [],
      );

      final after = BlessingEffects.onCardEnteredHand(
        players: const [carrier, oppWithEmber, oppAllEnchanted, oppDead],
        playerIndex: 0,
        drawnCard: emberT2,
        rt: rt,
      );
      final events = rt.drainEvents();

      expect(after[0].busted, isFalse);
      expect(after[0].gold, 4); // 1 + 3
      expect(after[0].roundExtraPoints, 3);
      expect(EmberRules.playerHasEmber(after[0]), isFalse);
      expect(
        EmberRules.globalEmberCount(after),
        1,
      ); // only oppWithEmber's original ember
      expect(
        events.any(
          (e) => e.effects.any((it) => it.label.contains('无合适目标，火种安全熄灭')),
        ),
        isTrue,
      );
    });

    test('3-tier fallback target card selection prioritizes drawPile[0..2] -> drawPile[3..] -> permanentDeck without mutating hand', () {
      final rng = Random(55);
      const c0 = PlayingCard(
        id: 'c0',
        suit: CardSuit.spade,
        rank: CardRank.two,
        enchantment: CardEnchantment.gold,
      );
      const c1 = PlayingCard(
        id: 'c1',
        suit: CardSuit.heart,
        rank: CardRank.three,
      );
      const c2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.club,
        rank: CardRank.four,
        enchantment: CardEnchantment.retrospect,
      );
      const c3 = PlayingCard(
        id: 'c3',
        suit: CardSuit.diamond,
        rank: CardRank.five,
      );
      const cHand = PlayingCard(
        id: 'cH',
        suit: CardSuit.spade,
        rank: CardRank.six,
      );

      // Tier 1: c1 is the only unenchanted card in drawPile[0..2]
      const targetTier1 = PlayerState(
        id: 't',
        name: 'T',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [c0, c1, c2, c3, cHand],
        drawPile: [c0, c1, c2, c3],
        hand: [cHand],
        blessings: [],
      );
      for (int i = 0; i < 20; i++) {
        expect(EmberRules.pickPassTargetCardId(targetTier1, rng), 'c1');
      }

      // Tier 2: drawPile[0..2] all enchanted -> falls back to drawPile[3] (c3)
      final targetTier2 = targetTier1.copyWith(
        permanentDeck: [
          c0,
          c1.copyWith(enchantment: CardEnchantment.kingdom),
          c2,
          c3,
          cHand,
        ],
        drawPile: [
          c0,
          c1.copyWith(enchantment: CardEnchantment.kingdom),
          c2,
          c3,
        ],
      );
      for (int i = 0; i < 20; i++) {
        expect(EmberRules.pickPassTargetCardId(targetTier2, rng), 'c3');
      }

      // Tier 3: drawPile has no unenchanted cards -> falls back to permanentDeck (cHand) without mutating hand
      final targetTier3 = targetTier2.copyWith(
        permanentDeck: [
          c0,
          c1.copyWith(enchantment: CardEnchantment.kingdom),
          c2,
          c3.copyWith(enchantment: CardEnchantment.multicolor),
          cHand,
        ],
        drawPile: [
          c0,
          c1.copyWith(enchantment: CardEnchantment.kingdom),
          c2,
          c3.copyWith(enchantment: CardEnchantment.multicolor),
        ],
      );
      expect(EmberRules.pickPassTargetCardId(targetTier3, rng), 'cH');
      final applied = EmberRules.applyEmberToCard(targetTier3, 'cH', 2);
      expect(
        applied.permanentDeck.firstWhere((c) => c.id == 'cH').isEmber,
        isTrue,
      );
      expect(
        applied.permanentDeck.firstWhere((c) => c.id == 'cH').resolvedEmberTier,
        2,
      );
      // Active tabletop hand must remain unmutated!
      expect(applied.hand.first.enchantment, isNull);
    });

    test('Pending revealDrawQueue opponent skips drawPile[0] across all 3 tiers (drawPile[1..3] -> drawPile[4..] -> permanentDeck excluding top) and safely extinguishes when only top card is unenchanted', () {
      final rng = Random(77);
      const topCard = PlayingCard(
        id: 'top0',
        suit: CardSuit.spade,
        rank: CardRank.two,
      );
      const c1 = PlayingCard(
        id: 'c1',
        suit: CardSuit.heart,
        rank: CardRank.three,
        enchantment: CardEnchantment.gold,
      );
      const c2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.club,
        rank: CardRank.four,
      );
      const c3 = PlayingCard(
        id: 'c3',
        suit: CardSuit.diamond,
        rank: CardRank.five,
        enchantment: CardEnchantment.kingdom,
      );
      const c4 = PlayingCard(
        id: 'c4',
        suit: CardSuit.spade,
        rank: CardRank.six,
      );
      const cHand = PlayingCard(
        id: 'cH',
        suit: CardSuit.heart,
        rank: CardRank.seven,
      );

      // Tier 1 (skipTopDrawCard: true): skips top0, picks c2 from drawPile[1..3]
      const targetSkipT1 = PlayerState(
        id: 't1',
        name: 'T1',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [topCard, c1, c2, c3, c4, cHand],
        drawPile: [topCard, c1, c2, c3, c4],
        hand: [cHand],
        blessings: [],
      );
      for (int i = 0; i < 20; i++) {
        expect(
          EmberRules.pickPassTargetCardId(
            targetSkipT1,
            rng,
            skipTopDrawCard: true,
          ),
          'c2',
        );
      }

      // Tier 2 (skipTopDrawCard: true): drawPile[1..3] all enchanted -> falls back to drawPile[4] (c4), never top0
      final targetSkipT2 = targetSkipT1.copyWith(
        permanentDeck: [
          topCard,
          c1,
          c2.copyWith(enchantment: CardEnchantment.retrospect),
          c3,
          c4,
          cHand,
        ],
        drawPile: [
          topCard,
          c1,
          c2.copyWith(enchantment: CardEnchantment.retrospect),
          c3,
          c4,
        ],
      );
      for (int i = 0; i < 20; i++) {
        expect(
          EmberRules.pickPassTargetCardId(
            targetSkipT2,
            rng,
            skipTopDrawCard: true,
          ),
          'c4',
        );
      }

      // Tier 3 (skipTopDrawCard: true): drawPile[1..] all enchanted -> falls back to permanentDeck (cHand), still excluding top0!
      final targetSkipT3 = targetSkipT2.copyWith(
        permanentDeck: [
          topCard,
          c1,
          c2.copyWith(enchantment: CardEnchantment.retrospect),
          c3,
          c4.copyWith(enchantment: CardEnchantment.multicolor),
          cHand,
        ],
        drawPile: [
          topCard,
          c1,
          c2.copyWith(enchantment: CardEnchantment.retrospect),
          c3,
          c4.copyWith(enchantment: CardEnchantment.multicolor),
        ],
      );
      for (int i = 0; i < 20; i++) {
        expect(
          EmberRules.pickPassTargetCardId(
            targetSkipT3,
            rng,
            skipTopDrawCard: true,
          ),
          'cH',
        );
      }

      // Only top0 is unenchanted -> skipTopDrawCard returns null (never wraps back via permanentDeck!)
      final targetOnlyTop = targetSkipT3.copyWith(
        permanentDeck: [
          topCard,
          c1,
          c2.copyWith(enchantment: CardEnchantment.retrospect),
          c3,
          c4.copyWith(enchantment: CardEnchantment.multicolor),
          cHand.copyWith(enchantment: CardEnchantment.gold),
        ],
        hand: [cHand.copyWith(enchantment: CardEnchantment.gold)],
      );
      expect(
        EmberRules.pickPassTargetCardId(
          targetOnlyTop,
          rng,
          skipTopDrawCard: true,
        ),
        isNull,
      );
      // Contrast: when NOT pending (already drew/stood), top0 IS still eligible
      expect(
        EmberRules.pickPassTargetCardId(
          targetOnlyTop,
          rng,
          skipTopDrawCard: false,
        ),
        'top0',
      );

      // Opponent selection excludes a pending opponent whose only unenchanted card is drawPile[0],
      // extinguishing safely while carrier keeps survival reward.
      final rt = makeReverieRt(78);
      const emberT1 = PlayingCard(
        id: 'em_pass',
        suit: CardSuit.heart,
        rank: CardRank.four,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      const carrier = PlayerState(
        id: 'p0',
        name: 'Carrier',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 1,
        permanentDeck: [emberT1],
        blessings: [],
      );
      final afterExtinguish = BlessingEffects.onCardEnteredHand(
        players: [carrier, targetOnlyTop],
        playerIndex: 0,
        drawnCard: emberT1,
        rt: rt,
        pendingRevealDrawSeats: const {1},
      );
      final extEvents = rt.drainEvents();
      expect(afterExtinguish[0].gold, 3); // carrier still receives +2 gold
      expect(EmberRules.globalEmberCount(afterExtinguish), 0);
      expect(afterExtinguish[1].drawPile.first.enchantment, isNull);
      expect(
        extEvents.any(
          (e) => e.effects.any((it) => it.label.contains('无合适目标，火种安全熄灭')),
        ),
        isTrue,
      );

      // If another eligible opponent exists (e.g. already drew/stood with only top0 unenchanted),
      // opponent selection skips the ineligible pending seat and passes to the eligible seat.
      final stoodOpp = PlayerState(
        id: 't2',
        name: 'T2Stood',
        seatIndex: 2,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        stood: true,
        permanentDeck: targetOnlyTop.permanentDeck,
        drawPile: targetOnlyTop.drawPile,
        hand: targetOnlyTop.hand,
        blessings: const [],
      );
      final afterFallbackOpp = BlessingEffects.onCardEnteredHand(
        players: [carrier, targetOnlyTop, stoodOpp],
        playerIndex: 0,
        drawnCard: emberT1,
        rt: rt,
        pendingRevealDrawSeats: const {1},
      );
      rt.drainEvents();
      expect(EmberRules.playerHasEmber(afterFallbackOpp[1]), isFalse);
      expect(EmberRules.playerHasEmber(afterFallbackOpp[2]), isTrue);
      expect(afterFallbackOpp[2].drawPile.first.isEmber, isTrue);
      expect(afterFallbackOpp[2].drawPile.first.resolvedEmberTier, 2);
    });

    test('GameEngine same-step clockwise reveal never chains ember onto next queued seat drawPile[0] (normal draw & 入伍检查)', () {
      const p0Ember = PlayingCard(
        id: 'p0_e1',
        suit: CardSuit.heart,
        rank: CardRank.four,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      const p0Plain = PlayingCard(
        id: 'p0_p2',
        suit: CardSuit.club,
        rank: CardRank.three,
      );
      const p1Top = PlayingCard(
        id: 'p1_top',
        suit: CardSuit.spade,
        rank: CardRank.five,
      );
      const p1Next = PlayingCard(
        id: 'p1_next',
        suit: CardSuit.diamond,
        rank: CardRank.six,
      );

      const config = GameBalanceConfig(cardPoolMode: CardPoolMode.reverie);
      final state = GameState(
        config: config,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0, 1],
        players: const [
          PlayerState(
            id: 'p0',
            name: 'P0',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [p0Ember, p0Plain],
            drawPile: [p0Ember, p0Plain],
            blessings: [],
          ),
          PlayerState(
            id: 'p1',
            name: 'P1',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [p1Top, p1Next],
            drawPile: [p1Top, p1Next],
            blessings: [],
          ),
          PlayerState(
            id: 'p2',
            name: 'P2',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 0,
            eliminated: true,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
          PlayerState(
            id: 'p3',
            name: 'P3',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 0,
            eliminated: true,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(state, seed: 99);
      // Seat 0 draws Tier 1 ember while Seat 1 is still in revealDrawQueue ->
      // Tier 2 ember must land on p1_next (drawPile[1]), NEVER p1_top (drawPile[0]).
      engine.dispatch(const AdvanceStepRevealAction());
      expect(engine.state.players[0].pointLimit(21), 20);
      expect(engine.state.players[0].gold, 2);
      expect(engine.state.revealDrawQueue, const [1]);
      expect(engine.state.players[1].drawPile[0].id, 'p1_top');
      expect(engine.state.players[1].drawPile[0].enchantment, isNull);
      expect(engine.state.players[1].drawPile[1].id, 'p1_next');
      expect(engine.state.players[1].drawPile[1].isEmber, isTrue);
      expect(engine.state.players[1].drawPile[1].resolvedEmberTier, 2);

      // Next reveal pops Seat 1: flips clean p1_top, NO same-step ember detonation!
      engine.dispatch(const AdvanceStepRevealAction());
      expect(engine.state.players[1].hand.last.id, 'p1_top');
      expect(engine.state.players[1].pointLimit(21), 21);
      expect(engine.state.players[1].gold, 0);
      expect(EmberRules.playerHasEmber(engine.state.players[1]), isTrue);

      // Also verify 入伍检查 (enlistmentInspect) preserves remaining revealDrawQueue guard!
      final p0LargeDeck = <PlayingCard>[
        p0Ember,
        for (int i = 0; i < 11; i++)
          PlayingCard(id: 'p0_d$i', suit: CardSuit.club, rank: CardRank.two),
      ];
      final enlistState = state.copyWith(
        revealDrawQueue: const [0, 1],
        players: [
          state.players[0].copyWith(
            permanentDeck: p0LargeDeck,
            drawPile: p0LargeDeck,
            blessings: const [OwnedBlessing(id: BlessingId.ruWuJianCha)],
          ),
          state.players[1],
          state.players[2],
          state.players[3],
        ],
      );
      final enlistEngine = GameEngine.fromState(enlistState, seed: 101);
      enlistEngine.dispatch(const AdvanceStepRevealAction());
      expect(enlistEngine.state.revealDrawQueue, const [1]);
      expect(
        enlistEngine.state.players[0].currentInteraction?.kind,
        PendingInteractionKind.enlistmentInspect,
      );
      enlistEngine.dispatch(
        const ResolveEnlistmentAction(playerId: 'p0', chosenCardId: 'p0_e1'),
      );
      // Even after enlistment interaction, Seat 1's p1_top was still skipped!
      expect(enlistEngine.state.players[1].drawPile[0].id, 'p1_top');
      expect(enlistEngine.state.players[1].drawPile[0].enchantment, isNull);
      expect(enlistEngine.state.players[1].drawPile[1].id, 'p1_next');
      expect(enlistEngine.state.players[1].drawPile[1].isEmber, isTrue);
      expect(enlistEngine.state.players[1].drawPile[1].resolvedEmberTier, 2);
    });

    test('扩军 strips ember on duplicated card, 玫瑰回应 strips ember on opponent copy, and 裁军 discard never triggers/consumes ember', () {
      final rt = makeReverieRt(66);
      const emberCard = PlayingCard(
        id: 'e1',
        suit: CardSuit.spade,
        rank: CardRank.nine,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );

      // 1. 扩军 copy strips ember
      const kuoJunPlayer = PlayerState(
        id: 'p0',
        name: 'KuoJun',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [],
        blessings: [OwnedBlessing(id: BlessingId.kuoJun)],
      );
      final afterGain = BlessingEffects.gainCard(kuoJunPlayer, emberCard, rt);
      expect(afterGain.permanentDeck.length, 2);
      expect(afterGain.permanentDeck.where((c) => c.isEmber).length, 1);
      expect(afterGain.permanentDeck.last.enchantment, isNull);
      expect(afterGain.permanentDeck.last.emberTier, isNull);

      // 2. 玫瑰回应 copy to opponents strips ember
      const roseOwner = PlayerState(
        id: 'p0',
        name: 'Rose',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [emberCard],
        drawPile: [emberCard],
        blessings: [OwnedBlessing(id: BlessingId.meiGuiHuiYing)],
      );
      const opp = PlayerState(
        id: 'p1',
        name: 'Opp',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 10,
        gold: 0,
        permanentDeck: [
          PlayingCard(id: 'o1', suit: CardSuit.club, rank: CardRank.two),
        ],
        drawPile: [
          PlayingCard(id: 'o1', suit: CardSuit.club, rank: CardRank.two),
        ],
        blessings: [],
      );
      final afterRose = BlessingEffects.onRoundStartAll([roseOwner, opp], rt);
      rt.drainEvents();
      expect(EmberRules.playerHasEmber(afterRose[0]), isTrue);
      expect(EmberRules.playerHasEmber(afterRose[1]), isFalse);

      // 3. 裁军 FIFO drop of an index-0 ember card does NOT consume or trigger ember
      const caiJunPlayer = PlayerState(
        id: 'p0',
        name: 'CaiJun',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [emberCard],
        hand: [
          emberCard,
          PlayingCard(id: 'h2', suit: CardSuit.heart, rank: CardRank.four),
          PlayingCard(id: 'h3', suit: CardSuit.club, rank: CardRank.five),
        ],
        blessings: [OwnedBlessing(id: BlessingId.caiJun)],
      );
      final afterCaiJun = BlessingEffects.onCardEnteredHand(
        players: const [caiJunPlayer, opp],
        playerIndex: 0,
        drawnCard: const PlayingCard(
          id: 'h4',
          suit: CardSuit.diamond,
          rank: CardRank.six,
        ),
        rt: rt,
      );
      rt.drainEvents();
      expect(afterCaiJun[0].pointLimit(21), 21); // no -1 limit penalty
      expect(afterCaiJun[0].gold, 0); // no ember reward
      expect(afterCaiJun[0].permanentDeck.first.isEmber, isTrue);
      expect(EmberRules.playerHasEmber(afterCaiJun[1]), isFalse);
    });

    test('Random enchantment blessings (randomEnchantment / 一即为三 / 众魂 / 7的膨胀 / 精英化 / 众王之礼 / 食腐者) never roll ember', () {
      final rt = makeReverieRt(77);
      for (int i = 0; i < 200; i++) {
        expect(rt.randomEnchantment(), isNot(CardEnchantment.ember));
      }

      // Exercise 一即为三, 众魂, 7的膨胀, 众王之礼, 精英化, 食腐者 across repeated runs
      for (int seed = 0; seed < 25; seed++) {
        final runRt = makeReverieRt(100 + seed);
        var p = PlayerState(
          id: 'p0',
          name: 'RandomTest',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: [
            for (int k = 0; k < 12; k++)
              PlayingCard(
                id: 'd_$k',
                suit: CardSuit.spade,
                rank: CardRank.seven,
              ),
          ],
          blessings: const [],
        );
        p = BlessingEffects.onObtainBlessing(
          p,
          BlessingId.zhongWangZhiLi,
          runRt,
        );
        p = BlessingEffects.onObtainBlessing(p, BlessingId.jingYingHua, runRt);
        p = BlessingEffects.onObtainBlessing(p, BlessingId.shiFuZhe, runRt);
        p = p.copyWith(
          blessings: [
            ...p.blessings,
            const OwnedBlessing(id: BlessingId.yiJiWeiSan),
            const OwnedBlessing(id: BlessingId.zhongHun),
            const OwnedBlessing(id: BlessingId.qiDePengZhang),
          ],
          hand: const [
            PlayingCard(id: 'd_0', suit: CardSuit.spade, rank: CardRank.seven),
            PlayingCard(id: 'd_1', suit: CardSuit.spade, rank: CardRank.seven),
            PlayingCard(id: 'd_2', suit: CardSuit.spade, rank: CardRank.seven),
          ],
        );
        final drawn = BlessingEffects.onCardEnteredHand(
          players: [p],
          playerIndex: 0,
          drawnCard: const PlayingCard(
            id: 'd_3',
            suit: CardSuit.spade,
            rank: CardRank.seven,
          ),
          rt: runRt,
        );
        final settled = BlessingEffects.onSettlePlayer(drawn.first, runRt);
        runRt.drainEvents();
        expect(EmberRules.playerHasEmber(settled.player), isFalse);
      }
    });
  });

  group('9 Round Modifiers Engine Rules (T3)', () {
    BlessingRuntime makeModRt(
      RoundModifierId? modifier, {
      int seed = 42,
      CardPoolMode pool = CardPoolMode.reverie,
    }) {
      int cId = 0;
      int iId = 0;
      return BlessingRuntime(
        config: GameBalanceConfig(
          cardPoolMode: pool,
          enableRoundModifiers: true,
        ),
        rng: Random(seed),
        nextCardId: () => 'mc_${++cId}',
        nextInteractionId: () => 'mi_${++iId}',
        activeRoundModifier: modifier,
      );
    }

    test('《火种空投》 blue-shell overload: locks leader (top-3 tier-2 drop or promote to tier-3), upgrades others (+1 max 3), fills up to min(3, alive), and awards +2 gold +4 extra', () {
      final rt = makeModRt(RoundModifierId.emberAirdrop, seed: 12);
      const t1Ember = PlayingCard(
        id: 'e1',
        suit: CardSuit.heart,
        rank: CardRank.four,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      const p0Plain = PlayingCard(
        id: 'p0_2',
        suit: CardSuit.club,
        rank: CardRank.five,
      );
      const p1Plain = PlayingCard(
        id: 'p1_1',
        suit: CardSuit.spade,
        rank: CardRank.six,
      );
      const p2Plain = PlayingCard(
        id: 'p2_1',
        suit: CardSuit.diamond,
        rank: CardRank.three,
      );
      const p3Plain = PlayingCard(
        id: 'p3_1',
        suit: CardSuit.heart,
        rank: CardRank.two,
      );
      // p1 has highest HP (10 > 8/7/6) -> sole survival leader without ember
      final players = const [
        PlayerState(
          id: 'p0',
          name: '甲',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 8,
          gold: 0,
          permanentDeck: [t1Ember, p0Plain],
          drawPile: [t1Ember, p0Plain],
          blessings: [],
        ),
        PlayerState(
          id: 'p1',
          name: '乙',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 0,
          permanentDeck: [p1Plain],
          drawPile: [p1Plain],
          blessings: [],
        ),
        PlayerState(
          id: 'p2',
          name: '丙',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 7,
          gold: 0,
          permanentDeck: [p2Plain],
          drawPile: [p2Plain],
          blessings: [],
        ),
        PlayerState(
          id: 'p3',
          name: '丁',
          seatIndex: 3,
          seatType: SeatType.ai,
          hp: 6,
          gold: 0,
          permanentDeck: [p3Plain],
          drawPile: [p3Plain],
          blessings: [],
        ),
      ];

      final afterStart = BlessingEffects.onRoundStartModifier(
        players: players,
        startingPlayerIndex: 0,
        modifier: RoundModifierId.emberAirdrop,
        rt: rt,
      );
      final startEvents = rt.drainEvents();
      expect(startEvents.single.modifierId, RoundModifierId.emberAirdrop);
      expect(
        startEvents.single.effects.any(
          (e) => e.label.contains('锁定领跑者 乙') && e.label.contains('前 3 张'),
        ),
        isTrue,
      );
      expect(
        startEvents.single.effects.any(
          (e) => e.label.contains('+2 金') && e.label.contains('+4 额外点数'),
        ),
        isTrue,
      );
      // Leader p1 got a tier-2 ember in both permanentDeck and drawPile
      expect(afterStart[1].permanentDeck.single.resolvedEmberTier, 2);
      expect(afterStart[1].drawPile.single.resolvedEmberTier, 2);
      // Non-leader p0's tier-1 ember upgraded +1 to tier-2
      expect(afterStart[0].permanentDeck.first.resolvedEmberTier, 2);
      expect(afterStart[0].drawPile.first.resolvedEmberTier, 2);
      // Global ember count overloaded to tempCap = min(3, 4) = 3
      expect(EmberRules.globalEmberCount(afterStart), 3);
      final extraDropSeats = afterStart
          .skip(2)
          .where(EmberRules.playerHasEmber)
          .toList();
      expect(extraDropSeats.length, 1);
      expect(extraDropSeats.single.permanentDeck.single.resolvedEmberTier, 2);
      expect(extraDropSeats.single.drawPile.single.resolvedEmberTier, 2);

      // Drawing p0's tier-2 ember without busting under 《火种空投》:
      // +3 base +2 airdrop = 5 gold, +3 base +4 airdrop = +7 extra,
      // and passes tier-3 to the remaining un-embered seat (3-ember cap override works!)
      final afterDraw = BlessingEffects.onCardEnteredHand(
        players: afterStart,
        playerIndex: 0,
        drawnCard: afterStart[0].drawPile.first,
        rt: rt,
        activeRoundModifier: RoundModifierId.emberAirdrop,
      );
      final drawEvents = rt.drainEvents();
      expect(afterDraw[0].busted, isFalse);
      expect(afterDraw[0].gold, 5);
      expect(afterDraw[0].roundExtraPoints, 7);
      expect(EmberRules.globalEmberCount(afterDraw), 3);
      final postBustEmberEvs = drawEvents
          .where(
            (e) =>
                e.enchantment == CardEnchantment.ember &&
                e.subjectCardId == null,
          )
          .toList();
      expect(postBustEmberEvs.length, 2);
      final rewardEv = postBustEmberEvs[0];
      final passEv = postBustEmberEvs[1];
      expect(rewardEv.seatDeltas.single.extraDelta, 7);
      expect(
        rewardEv.effects.any(
          (e) => e.icon == TriggerEffectIcon.extraUp && e.label.contains('+7'),
        ),
        isTrue,
      );
      expect(passEv.emberCoolingFromPlayerId, 'p0');
      expect(passEv.emberCoolingToPlayerId, isNotNull);
      expect(passEv.emberCoolingFromTier, 2);
      expect(passEv.emberCoolingToTier, 3);
    });

    test('《黄金潮汐》 ignores step 1 auto-deal, grants +1 gold per active draw up to 6, and counts retrospect once on reveal', () {
      final rt = makeModRt(RoundModifierId.goldTide);
      const plain = PlayingCard(
        id: 'c1',
        suit: CardSuit.heart,
        rank: CardRank.two,
      );
      const retro = PlayingCard(
        id: 'c_retro',
        suit: CardSuit.club,
        rank: CardRank.three,
        enchantment: CardEnchantment.retrospect,
      );
      var p = const PlayerState(
        id: 'p0',
        name: '甲',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [plain, retro],
        blessings: [],
      );

      // Step 1 auto-deal (isActiveDraw: false) -> 0 gold
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: plain,
        rt: rt,
        isActiveDraw: false,
      ).single;
      rt.drainEvents();
      expect(p.gold, 0);
      expect(p.goldTideGoldThisRound, 0);

      // Retrospect active draw -> +1 gold on reveal; keeping or discarding does NOT double-count
      final rev = BlessingEffects.onCardRevealed(
        players: [p],
        playerIndex: 0,
        drawnCard: retro,
        rt: rt,
        isActiveDraw: true,
      );
      rt.drainEvents();
      expect(rev.intercepted, isTrue);
      expect(rev.players.single.gold, 1);
      expect(rev.players.single.goldTideGoldThisRound, 1);

      final kept = BlessingEffects.completeRetrospectKeep(
        players: rev.players,
        playerIndex: 0,
        drawnCard: rev.card,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(kept.gold, 1);
      expect(kept.goldTideGoldThisRound, 1);

      final discarded = BlessingEffects.completeRetrospectDiscard(
        players: rev.players,
        playerIndex: 0,
        discardedCard: rev.card,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(discarded.gold, 1);
      expect(discarded.goldTideGoldThisRound, 1);

      // 7 more active draws -> caps strictly at 6 total gold this round
      var cur = discarded.copyWith(hand: const [], roundLimitBonus: 50);
      for (int i = 0; i < 7; i++) {
        cur = BlessingEffects.onCardEnteredHand(
          players: [cur],
          playerIndex: 0,
          drawnCard: PlayingCard(
            id: 'g_$i',
            suit: CardSuit.diamond,
            rank: CardRank.two,
          ),
          rt: rt,
          isActiveDraw: true,
        ).single;
        rt.drainEvents();
      }
      expect(cur.gold, 6);
      expect(cur.goldTideGoldThisRound, 6);
    });

    test('《薄牌竞速》 grants +8 extra points when non-bust settledHand <= 2 (including after 7的膨胀 deletion)', () {
      final rt = makeModRt(RoundModifierId.thinDeckSprint);
      const s7 = PlayingCard(
        id: 's7',
        suit: CardSuit.spade,
        rank: CardRank.seven,
      );
      const h7 = PlayingCard(
        id: 'h7',
        suit: CardSuit.heart,
        rank: CardRank.seven,
      );
      const c4 = PlayingCard(
        id: 'c4',
        suit: CardSuit.club,
        rank: CardRank.four,
      );

      // 3 cards without 7的膨胀 -> no bonus
      const p3 = PlayerState(
        id: 'p0',
        name: '甲',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [s7, h7, c4],
        hand: [s7, h7, c4],
        stood: true,
        blessings: [],
      );
      final res3 = BlessingEffects.onSettlePlayer(p3, rt);
      rt.drainEvents();
      expect(res3.extraPoints, 0);
      expect(res3.finalPoints, 18);

      // 3 cards WITH 7的膨胀 -> deletes c4 leaving 2 sevens -> triggers +8!
      final pExpand = p3.copyWith(
        blessings: const [OwnedBlessing(id: BlessingId.qiDePengZhang)],
      );
      final resExpand = BlessingEffects.onSettlePlayer(pExpand, rt);
      final events = rt.drainEvents();
      expect(resExpand.settledHand.length, 2);
      expect(resExpand.basePoints, 14);
      expect(resExpand.extraPoints, 8);
      expect(resExpand.finalPoints, 22);
      expect(
        events.any((e) => e.modifierId == RoundModifierId.thinDeckSprint),
        isTrue,
      );

      // Busted 2-card hand -> no bonus
      final pBust = p3.copyWith(hand: const [s7, h7], busted: true);
      final resBust = BlessingEffects.onSettlePlayer(pBust, rt);
      rt.drainEvents();
      expect(resBust.extraPoints, 0);
      expect(resBust.finalPoints, 0);
    });

    test('《踩线狂欢》 checks frozen original basePoints == limit BEFORE 三位魔王 & 7的解放 and excludes 巨像越界', () {
      final rt = makeModRt(RoundModifierId.onTheLine);
      const s7 = PlayingCard(
        id: 's7',
        suit: CardSuit.spade,
        rank: CardRank.seven,
      );
      const h7 = PlayingCard(
        id: 'h7',
        suit: CardSuit.heart,
        rank: CardRank.seven,
      );
      const d7 = PlayingCard(
        id: 'd7',
        suit: CardSuit.diamond,
        rank: CardRank.seven,
      );

      // 21/21 + 7的解放 -> 踩线狂欢 (+10 extra, +4 gold) BEFORE 7的解放 (21->42, +3 gold) -> 52 pts, 7 gold
      const pSeven = PlayerState(
        id: 'p0',
        name: '甲',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [s7, h7, d7],
        hand: [s7, h7, d7],
        stood: true,
        blessings: [OwnedBlessing(id: BlessingId.qiDeJieFang)],
      );
      final resSeven = BlessingEffects.onSettlePlayer(pSeven, rt);
      final evSeven = rt.drainEvents();
      expect(resSeven.basePoints, 42);
      expect(resSeven.extraPoints, 10);
      expect(resSeven.finalPoints, 52);
      expect(resSeven.player.gold, 7);
      expect(evSeven.first.modifierId, RoundModifierId.onTheLine);
      expect(evSeven[1].blessingId, BlessingId.qiDeJieFang);

      // 三位魔王 (J+Q+K = 30) with limit 30 -> triggers 踩线狂欢 BEFORE 三位魔王 sets 66!
      const j = PlayingCard(id: 'j', suit: CardSuit.spade, rank: CardRank.jack);
      const q = PlayingCard(
        id: 'q',
        suit: CardSuit.heart,
        rank: CardRank.queen,
      );
      const k = PlayingCard(id: 'k', suit: CardSuit.club, rank: CardRank.king);
      const pDemonAt30 = PlayerState(
        id: 'p1',
        name: '乙',
        seatIndex: 1,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [j, q, k],
        hand: [j, q, k],
        roundLimitBonus: 9, // limit = 30
        stood: true,
        blessings: [OwnedBlessing(id: BlessingId.sanWeiMoWang)],
      );
      final resDemon30 = BlessingEffects.onSettlePlayer(pDemonAt30, rt);
      rt.drainEvents();
      expect(resDemon30.basePoints, 66);
      expect(resDemon30.extraPoints, 10);
      expect(resDemon30.finalPoints, 76);
      expect(resDemon30.player.gold, 4);

      // 三位魔王 with limit 66 (originalBase 30 != 66) -> must NOT falsely trigger 踩线狂欢!
      final pDemonAt66 = pDemonAt30.copyWith(roundLimitBonus: 45);
      final resDemon66 = BlessingEffects.onSettlePlayer(pDemonAt66, rt);
      rt.drainEvents();
      expect(resDemon66.basePoints, 66);
      expect(resDemon66.extraPoints, 0);
      expect(resDemon66.player.gold, 0);

      // 巨像越界 flag prevents 踩线狂欢 even if limit later rose to match score
      final pOverstep = pSeven.copyWith(
        blessings: const [],
        colossusOverstepTriggeredThisRound: true,
      );
      final resOverstep = BlessingEffects.onSettlePlayer(pOverstep, rt);
      rt.drainEvents();
      expect(resOverstep.extraPoints, 0);
      expect(resOverstep.player.gold, 0);
    });

    test('《高压牌桌》 reduces all alive round limits by -3 at round start and awards +4 gold at settlement when originalBase >= limit - 3', () {
      final rt = makeModRt(RoundModifierId.highPressureTable);
      const c10 = PlayingCard(
        id: 'c10',
        suit: CardSuit.heart,
        rank: CardRank.ten,
      );
      const c5 = PlayingCard(
        id: 'c5',
        suit: CardSuit.club,
        rank: CardRank.five,
      );
      const c4 = PlayingCard(
        id: 'c4',
        suit: CardSuit.diamond,
        rank: CardRank.four,
      );
      final players = const [
        PlayerState(
          id: 'p0',
          name: '甲',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 0,
          permanentDeck: [c10, c5],
          blessings: [],
        ),
        PlayerState(
          id: 'p1',
          name: '乙',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 0,
          permanentDeck: [c10, c4],
          blessings: [],
        ),
        PlayerState(
          id: 'p2',
          name: '死',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 0,
          eliminated: true,
          gold: 0,
          permanentDeck: [],
          blessings: [],
        ),
      ];

      final started = BlessingEffects.onRoundStartModifier(
        players: players,
        startingPlayerIndex: 0,
        modifier: RoundModifierId.highPressureTable,
        rt: rt,
      );
      final startEv = rt.drainEvents().single;
      expect(startEv.modifierId, RoundModifierId.highPressureTable);
      expect(startEv.seatDeltas.length, 2);
      expect(started[0].pointLimit(21), 18);
      expect(started[1].pointLimit(21), 18);
      expect(started[2].roundLimitBonus, 0);

      // 15 >= 18 - 3 -> +4 gold
      final resPass = BlessingEffects.onSettlePlayer(
        started[0].copyWith(hand: const [c10, c5], stood: true),
        rt,
      );
      rt.drainEvents();
      expect(resPass.player.gold, 4);

      // 14 < 18 - 3 -> 0 gold
      final resMiss = BlessingEffects.onSettlePlayer(
        started[1].copyWith(hand: const [c10, c4], stood: true),
        rt,
      );
      rt.drainEvents();
      expect(resMiss.player.gold, 0);

      // Busted -> 0 gold
      final resBust = BlessingEffects.onSettlePlayer(
        started[0].copyWith(hand: const [c10, c5], busted: true, stood: true),
        rt,
      );
      rt.drainEvents();
      expect(resBust.player.gold, 0);
    });

    test('《黑桃刺客》 adds +2 per spade/multicolor before Ace downgrade without polluting effectiveValue, integrates preview/AI/bustProb, and settles +4 extra per spade', () {
      final rt = makeModRt(RoundModifierId.spadeAssassin);
      const spadeA = PlayingCard(
        id: 'sa',
        suit: CardSuit.spade,
        rank: CardRank.ace,
      );
      const spade8 = PlayingCard(
        id: 's8',
        suit: CardSuit.spade,
        rank: CardRank.eight,
      );
      const multi7 = PlayingCard(
        id: 'm7',
        suit: CardSuit.heart,
        rank: CardRank.seven,
        enchantment: CardEnchantment.multicolor,
      );
      const spade7 = PlayingCard(
        id: 's7',
        suit: CardSuit.spade,
        rank: CardRank.seven,
      );
      const heart9 = PlayingCard(
        id: 'h9',
        suit: CardSuit.heart,
        rank: CardRank.nine,
      );

      // ♠A + ♠8: 11+8+4=23 > 21 -> Ace downgrades to 1 -> 1+8+4=13 (safe!)
      final aceScore = ScoreCalculator.evaluate(
        hand: const [spadeA, spade8],
        pointLimit: 21,
        spadeBonusPerCard: ScoreCalculator.spadeBonusForModifier(
          RoundModifierId.spadeAssassin,
        ),
      );
      expect(aceScore.currentPoints, 13);
      expect(aceScore.acesAsEleven, 0);
      expect(aceScore.isBusted, isFalse);

      // Multicolor counts as spade: ♥7[多彩] + ♠7 = 7+7+4 = 18
      // Drawing ♠7 with 夺城 must NOT trigger 夺城 (effectiveValue stays 7, not 9!)
      const pDuoCheng = PlayerState(
        id: 'p0',
        name: '甲',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [multi7, spade7],
        hand: [multi7],
        blessings: [OwnedBlessing(id: BlessingId.duoCheng)],
      );
      final afterDraw = BlessingEffects.onCardEnteredHand(
        players: const [pDuoCheng],
        playerIndex: 0,
        drawnCard: spade7,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(afterDraw.roundLimitBonus, 0); // 夺城 did NOT trigger on ♠7!
      expect(afterDraw.busted, isFalse);

      // Raw bust probability & previewDrawOutcome account for +2 spade bonus:
      // Hand is ♥7[多彩] + ♠7 (18 pts); drawing ♠8 adds 8+2=10 -> 28 bust; drawing ♥2 adds 2 -> 20 safe
      final prob = ScoreCalculator.calculateRawBustProbability(
        hand: afterDraw.hand,
        drawPile: const [
          spade8,
          PlayingCard(id: 'h2', suit: CardSuit.heart, rank: CardRank.two),
        ],
        pointLimit: 21,
        spadeBonusPerCard: 2,
      );
      expect(prob.bustCount, 1);
      expect(prob.percent, 50);

      final previewSpade = BlessingEffects.previewDrawOutcome(
        player: afterDraw,
        card: const PlayingCard(
          id: 's3',
          suit: CardSuit.spade,
          rank: CardRank.three,
        ),
        defaultPointLimit: 21,
        spadeBonusPerCard: 2,
      );
      // 18 + 3 + 2 = 23 > 21 -> busted!
      expect(previewSpade.points, 23);
      expect(previewSpade.isBusted, isTrue);

      // AI stands when hand is 19 under 《黑桃刺客》 and only remaining card is ♠2 (19+2+2=23 bust!)
      final aiState = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.hard,
        roundNumber: 2,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        activeRoundModifier: RoundModifierId.spadeAssassin,
        players: [
          PlayerState(
            id: 'ai_1',
            name: 'AI',
            seatIndex: 0,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: const [
              heart9,
              spade8,
              PlayingCard(id: 's2', suit: CardSuit.spade, rank: CardRank.two),
            ],
            hand: const [heart9, spade8], // 9 + 8 + 2 = 19
            drawPile: const [
              PlayingCard(id: 's2', suit: CardSuit.spade, rank: CardRank.two),
            ],
            blessings: const [],
          ),
        ],
      );
      expect(
        AiStrategy.decideStepAction(
          state: aiState,
          ai: aiState.players.first,
          rng: Random(1),
        ),
        isA<StandAction>(),
      );

      // Settlement: 2 spade-matching cards (multi7 + spade7) -> +8 extra points, base 18 -> final 26
      final settled = BlessingEffects.onSettlePlayer(afterDraw, rt);
      final settleEvents = rt.drainEvents();
      expect(settled.basePoints, 18);
      expect(settled.extraPoints, 8);
      expect(settled.finalPoints, 26);
      expect(settleEvents.single.modifierId, RoundModifierId.spadeAssassin);
    });

    test('《附术狂欢》 grants 1 basic enchantment (never ember) at round start and awards +3 extra on kept enchanted cards (including consumed one-shots & retrospect keep, excluding discard)', () {
      final rt = makeModRt(RoundModifierId.enchantmentCarnival, seed: 19);
      const c1 = PlayingCard(
        id: 'c1',
        suit: CardSuit.heart,
        rank: CardRank.four,
      );
      const c2 = PlayingCard(
        id: 'c2',
        suit: CardSuit.spade,
        rank: CardRank.five,
      );
      const p0 = PlayerState(
        id: 'p0',
        name: '甲',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 10,
        gold: 0,
        permanentDeck: [c1, c2],
        drawPile: [c1, c2],
        blessings: [],
      );

      // Round start: grants 1 basic enchantment (never ember) synced in permanentDeck & drawPile
      for (int seed = 0; seed < 30; seed++) {
        final runRt = makeModRt(
          RoundModifierId.enchantmentCarnival,
          seed: seed,
        );
        final started = BlessingEffects.onRoundStartModifier(
          players: const [p0],
          startingPlayerIndex: 0,
          modifier: RoundModifierId.enchantmentCarnival,
          rt: runRt,
        );
        runRt.drainEvents();
        final enchantedDeck = started[0].permanentDeck
            .where((c) => c.enchantment != null)
            .toList();
        expect(enchantedDeck.length, 1);
        expect(enchantedDeck.single.enchantment, isNot(CardEnchantment.ember));
        expect(
          started[0].drawPile
              .firstWhere((c) => c.id == enchantedDeck.single.id)
              .enchantment,
          enchantedDeck.single.enchantment,
        );
      }

      // Drawing one-shot gold card -> consumed to null, yet 《附术狂欢》 checks rawEnchantment BEFORE consume -> +3 extra!
      const goldCard = PlayingCard(
        id: 'g1',
        suit: CardSuit.diamond,
        rank: CardRank.six,
        enchantment: CardEnchantment.gold,
      );
      final afterGold = BlessingEffects.onCardEnteredHand(
        players: [
          p0.copyWith(permanentDeck: const [goldCard]),
        ],
        playerIndex: 0,
        drawnCard: goldCard,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(afterGold.hand.single.enchantment, isNull);
      expect(afterGold.roundExtraPoints, 3);

      // Drawing plain card -> +0 extra
      final afterPlain = BlessingEffects.onCardEnteredHand(
        players: [afterGold],
        playerIndex: 0,
        drawnCard: c1,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(afterPlain.roundExtraPoints, 3);

      // Retrospect keep -> +3 extra; retrospect discard -> +0 extra
      const retroCard = PlayingCard(
        id: 'r1',
        suit: CardSuit.club,
        rank: CardRank.three,
        enchantment: CardEnchantment.retrospect,
      );
      final rev = BlessingEffects.onCardRevealed(
        players: [afterPlain],
        playerIndex: 0,
        drawnCard: retroCard,
        rt: rt,
      );
      rt.drainEvents();
      expect(rev.players.single.roundExtraPoints, 3);

      final discarded = BlessingEffects.completeRetrospectDiscard(
        players: rev.players,
        playerIndex: 0,
        discardedCard: rev.card,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(discarded.roundExtraPoints, 3);

      final kept = BlessingEffects.completeRetrospectKeep(
        players: rev.players,
        playerIndex: 0,
        drawnCard: rev.card,
        rt: rt,
      ).single;
      rt.drainEvents();
      expect(kept.roundExtraPoints, 6);
    });
  });

  group('Scheme A Round-End Ember Cooling & Blue-Shell 《火种空投》 Upgrades (T2)', () {
    List<PlayingCard> makePlainDeck(String prefix, int count) {
      return [
        for (int i = 0; i < count; i++)
          PlayingCard(
            id: '${prefix}_$i',
            suit: CardSuit.values[i % CardSuit.values.length],
            rank: CardRank.values[1 + (i % 8)],
          ),
      ];
    }

    PlayerState makeSeat({
      required int seatIndex,
      required String name,
      int hp = 10,
      int carrotPoints = 0,
      bool eliminated = false,
      required List<PlayingCard> deck,
      List<PlayingCard>? drawPile,
      List<PlayingCard> hand = const [],
      List<String> roundStartEmberIds = const [],
    }) {
      return PlayerState(
        id: 'p$seatIndex',
        name: name,
        seatIndex: seatIndex,
        seatType: seatIndex == 0 ? SeatType.human : SeatType.ai,
        hp: hp,
        carrotPoints: carrotPoints,
        eliminated: eliminated,
        gold: 0,
        permanentDeck: deck,
        drawPile: drawPile ?? deck,
        hand: hand,
        blessings: const [],
        roundStartEmberIds: roundStartEmberIds,
      );
    }

    test('clearEmberFromCard clears permanentDeck & drawPile synchronously without mutating hand', () {
      const emberCard = PlayingCard(
        id: 'c_e',
        suit: CardSuit.heart,
        rank: CardRank.five,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      const otherCard = PlayingCard(
        id: 'c_g',
        suit: CardSuit.club,
        rank: CardRank.six,
        enchantment: CardEnchantment.gold,
      );
      final p = makeSeat(
        seatIndex: 0,
        name: '甲',
        deck: const [emberCard, otherCard],
        drawPile: const [emberCard, otherCard],
        hand: const [emberCard],
      );

      final cleared = EmberRules.clearEmberFromCard(p, 'c_e');
      expect(cleared.permanentDeck.first.enchantment, isNull);
      expect(cleared.permanentDeck.first.emberTier, isNull);
      expect(cleared.drawPile.first.enchantment, isNull);
      expect(cleared.drawPile.first.emberTier, isNull);
      // Unrelated enchantment preserved; hand untouched
      expect(cleared.permanentDeck[1].enchantment, CardEnchantment.gold);
      expect(cleared.hand.single.enchantment, CardEnchantment.ember);
      expect(cleared.hand.single.resolvedEmberTier, 2);
    });

    test('resolveRoundEndCooling: Tier 1 extinguishes, Tier 2/3 cool & drift, two-step swap avoids clockwise blocking, eligibleTargetPlayerIds skips dying seats, newly passed embers stay untouched', () {
      const config = GameBalanceConfig(cardPoolMode: CardPoolMode.reverie);

      // Case 1: Tier 1 untouched round-start ember extinguishes safely; newly passed ember stays untouched
      final p0Deck = [
        const PlayingCard(
          id: 'e_t1',
          suit: CardSuit.spade,
          rank: CardRank.three,
          enchantment: CardEnchantment.ember,
          emberTier: 1,
        ),
        ...makePlainDeck('p0', 3),
      ];
      final p1Deck = [
        const PlayingCard(
          id: 'e_new',
          suit: CardSuit.heart,
          rank: CardRank.four,
          enchantment: CardEnchantment.ember,
          emberTier: 2,
        ),
        ...makePlainDeck('p1', 3),
      ];
      final case1 = EmberRules.resolveRoundEndCooling(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '甲',
            deck: p0Deck,
            roundStartEmberIds: const ['e_t1'],
          ),
          makeSeat(
            seatIndex: 1,
            name: '乙',
            deck: p1Deck,
            roundStartEmberIds: const [], // newly passed mid-round
          ),
        ],
        startingPlayerIndex: 0,
        config: config,
        rng: Random(7),
      );
      expect(EmberRules.playerHasEmber(case1.players[0]), isFalse);
      expect(case1.players[0].drawPile.first.isEmber, isFalse);
      expect(case1.players[0].roundStartEmberIds, isEmpty);
      expect(EmberRules.playerHasEmber(case1.players[1]), isTrue);
      expect(case1.players[1].permanentDeck.first.resolvedEmberTier, 2);
      expect(case1.entries.length, 1);
      expect(case1.entries.single.fromPlayerId, 'p0');
      expect(case1.entries.single.fromTier, 1);
      expect(case1.entries.single.isDrift, isFalse);
      expect(case1.entries.single.toPlayerId, isNull);
      expect(case1.battleLogs.single, contains('[余烬冷却]'));

      // Case 2: Two-step guardrail — 2 alive seats BOTH hold untouched Tier 2/3 round-start embers;
      // Step 1 clears both first so Step 2 cleanly swaps/drifts Tier 2->1 and Tier 3->2 without blocking!
      final s0Deck = [
        const PlayingCard(
          id: 's0_e2',
          suit: CardSuit.spade,
          rank: CardRank.five,
          enchantment: CardEnchantment.ember,
          emberTier: 2,
        ),
        ...makePlainDeck('s0', 2),
      ];
      final s1Deck = [
        const PlayingCard(
          id: 's1_e3',
          suit: CardSuit.diamond,
          rank: CardRank.six,
          enchantment: CardEnchantment.ember,
          emberTier: 3,
        ),
        ...makePlainDeck('s1', 2),
      ];
      final case2 = EmberRules.resolveRoundEndCooling(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '甲',
            deck: s0Deck,
            roundStartEmberIds: const ['s0_e2'],
          ),
          makeSeat(
            seatIndex: 1,
            name: '乙',
            deck: s1Deck,
            roundStartEmberIds: const ['s1_e3'],
          ),
        ],
        startingPlayerIndex: 0,
        config: config,
        rng: Random(9),
      );
      expect(EmberRules.globalEmberCount(case2.players), 2);
      expect(
        case2.players[0].permanentDeck
            .singleWhere((c) => c.isEmber)
            .resolvedEmberTier,
        2,
      );
      expect(
        case2.players[0].drawPile
            .singleWhere((c) => c.isEmber)
            .resolvedEmberTier,
        2,
      );
      expect(
        case2.players[1].permanentDeck
            .singleWhere((c) => c.isEmber)
            .resolvedEmberTier,
        1,
      );
      expect(
        case2.players[1].drawPile
            .singleWhere((c) => c.isEmber)
            .resolvedEmberTier,
        1,
      );
      expect(case2.entries.length, 2);
      expect(case2.entries[0].fromPlayerId, 'p0');
      expect(case2.entries[0].toPlayerId, 'p1');
      expect(case2.entries[0].fromTier, 2);
      expect(case2.entries[0].toTier, 1);
      expect(case2.entries[1].fromPlayerId, 'p1');
      expect(case2.entries[1].toPlayerId, 'p0');
      expect(case2.entries[1].fromTier, 3);
      expect(case2.entries[1].toTier, 2);

      // Case 3: Airdrop 3-ember overload smoothly cools back to normal maxGlobalEmbers (2)
      final overloadSeats = [
        makeSeat(
          seatIndex: 0,
          name: '甲',
          deck: [
            const PlayingCard(
              id: 'ov_0',
              suit: CardSuit.heart,
              rank: CardRank.four,
              enchantment: CardEnchantment.ember,
              emberTier: 3,
            ),
            ...makePlainDeck('ov0', 3),
          ],
          roundStartEmberIds: const ['ov_0'],
        ),
        makeSeat(
          seatIndex: 1,
          name: '乙',
          deck: [
            const PlayingCard(
              id: 'ov_1',
              suit: CardSuit.club,
              rank: CardRank.five,
              enchantment: CardEnchantment.ember,
              emberTier: 2,
            ),
            ...makePlainDeck('ov1', 3),
          ],
          roundStartEmberIds: const ['ov_1'],
        ),
        makeSeat(
          seatIndex: 2,
          name: '丙',
          deck: [
            const PlayingCard(
              id: 'ov_2',
              suit: CardSuit.spade,
              rank: CardRank.six,
              enchantment: CardEnchantment.ember,
              emberTier: 2,
            ),
            ...makePlainDeck('ov2', 3),
          ],
          roundStartEmberIds: const ['ov_2'],
        ),
        makeSeat(
          seatIndex: 3,
          name: '丁',
          deck: makePlainDeck('ov3', 4),
          roundStartEmberIds: const [],
        ),
      ];
      final case3 = EmberRules.resolveRoundEndCooling(
        players: overloadSeats,
        startingPlayerIndex: 0,
        config: config,
        rng: Random(15),
      );
      expect(EmberRules.globalEmberCount(case3.players), 2);
      expect(case3.entries.length, 3);
      expect(case3.entries[2].isDrift, isFalse);
      expect(case3.entries[2].capFull, isTrue);
      expect(case3.players.every((p) => p.roundStartEmberIds.isEmpty), isTrue);

      // Case 4: No eligible opponent (all opponents' cards already enchanted) -> extinguishes safely
      final enchantedOppDeck = const [
        PlayingCard(
          id: 'og1',
          suit: CardSuit.heart,
          rank: CardRank.five,
          enchantment: CardEnchantment.gold,
        ),
      ];
      final case4 = EmberRules.resolveRoundEndCooling(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '甲',
            deck: [
              const PlayingCard(
                id: 'nt_e2',
                suit: CardSuit.club,
                rank: CardRank.four,
                enchantment: CardEnchantment.ember,
                emberTier: 2,
              ),
            ],
            roundStartEmberIds: const ['nt_e2'],
          ),
          makeSeat(seatIndex: 1, name: '乙', deck: enchantedOppDeck),
        ],
        startingPlayerIndex: 0,
        config: config,
        rng: Random(3),
      );
      expect(EmberRules.globalEmberCount(case4.players), 0);
      expect(case4.entries.single.isDrift, isFalse);

      // Case 5: eligibleTargetPlayerIds skips soon-to-be-eliminated seat p1 and drifts only to p2
      final case5 = EmberRules.resolveRoundEndCooling(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '甲',
            deck: [
              const PlayingCard(
                id: 'el_e2',
                suit: CardSuit.club,
                rank: CardRank.four,
                enchantment: CardEnchantment.ember,
                emberTier: 2,
              ),
              ...makePlainDeck('el0', 2),
            ],
            roundStartEmberIds: const ['el_e2'],
          ),
          makeSeat(seatIndex: 1, name: '乙', deck: makePlainDeck('el1', 3)),
          makeSeat(seatIndex: 2, name: '丙', deck: makePlainDeck('el2', 3)),
        ],
        startingPlayerIndex: 0,
        config: config,
        rng: Random(5),
        eligibleTargetPlayerIds: const {'p0', 'p2'},
      );
      expect(case5.entries.single.isDrift, isTrue);
      expect(case5.entries.single.toPlayerId, 'p2');
      expect(EmberRules.playerHasEmber(case5.players[1]), isFalse);
      expect(EmberRules.playerHasEmber(case5.players[2]), isTrue);
    });

    test('GameEngine lifecycle: cooling emits two-phase TriggerEvents at settlingEffects finale, skips zero-cooling/terminal rounds, and skips dying seats in survival mode', () {
      const pointsConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
        matchFormat: MatchFormat.points,
      );

      const emberCard = PlayingCard(
        id: 'eng_e2',
        suit: CardSuit.heart,
        rank: CardRank.five,
        enchantment: CardEnchantment.ember,
        emberTier: 2,
      );
      final p0 = makeSeat(
        seatIndex: 0,
        name: '甲',
        deck: const [
          PlayingCard(id: 'p0_a', suit: CardSuit.club, rank: CardRank.six),
          emberCard,
        ],
        drawPile: const [emberCard],
        hand: const [
          PlayingCard(id: 'p0_a', suit: CardSuit.club, rank: CardRank.six),
        ],
        roundStartEmberIds: const ['eng_e2'],
      ).copyWith(stood: true);
      final p1 = makeSeat(
        seatIndex: 1,
        name: '乙',
        deck: makePlainDeck('eng_p1', 4),
        hand: const [
          PlayingCard(id: 'p1_h', suit: CardSuit.spade, rank: CardRank.eight),
        ],
      ).copyWith(stood: true);
      final p2 = makeSeat(
        seatIndex: 2,
        name: '丙',
        deck: makePlainDeck('eng_p2', 4),
        hand: const [
          PlayingCard(id: 'p2_h', suit: CardSuit.diamond, rank: CardRank.seven),
        ],
      ).copyWith(stood: true);
      final p3 = makeSeat(
        seatIndex: 3,
        name: '丁',
        deck: makePlainDeck('eng_p3', 4),
        hand: const [
          PlayingCard(id: 'p3_h', suit: CardSuit.heart, rank: CardRank.nine),
        ],
      ).copyWith(stood: true);

      final engine = GameEngine.fromState(
        GameState(
          config: pointsConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          players: [p0, p1, p2, p3],
          settleQueue: const [0, 1, 2, 3],
        ),
        seed: 42,
      );

      // Settle all 4 seats -> settleQueue becomes empty, cooling not yet resolved
      for (int i = 0; i < 4; i++) {
        engine.dispatch(const AdvanceSettlementStepAction());
      }
      expect(engine.state.phase, GamePhase.settlingEffects);
      expect(engine.state.settleQueue, isEmpty);
      expect(engine.state.emberCoolingResolvedThisRound, isFalse);

      // Next AdvanceSettlementStepAction resolves cooling in settlingEffects and emits TriggerEvent!
      engine.dispatch(const AdvanceSettlementStepAction());
      expect(engine.state.phase, GamePhase.settlingEffects);
      expect(engine.state.emberCoolingResolvedThisRound, isTrue);
      expect(engine.state.lastDispatchEvents.length, 1);
      final coolingEv = engine.state.lastDispatchEvents.single;
      expect(coolingEv.timing, TriggerTiming.settlement);
      expect(coolingEv.enchantment, CardEnchantment.ember);
      expect(coolingEv.emberCoolingFromPlayerId, 'p0');
      expect(coolingEv.emberCoolingFromTier, 2);
      expect(coolingEv.emberCoolingToPlayerId, isNotNull);
      expect(coolingEv.emberCoolingToTier, 1);
      expect(engine.state.battleLog.any((l) => l.contains('[余烬冷却]')), isTrue);
      expect(EmberRules.playerHasEmber(engine.state.players[0]), isFalse);
      expect(engine.state.players[0].roundStartEmberIds, isEmpty);

      final receiver = engine.state.playerById(
        coolingEv.emberCoolingToPlayerId!,
      );
      expect(
        receiver.permanentDeck.singleWhere((c) => c.isEmber).resolvedEmberTier,
        1,
      );
      expect(
        receiver.drawPile.singleWhere((c) => c.isEmber).resolvedEmberTier,
        1,
      );

      // Next AdvanceSettlementStepAction transitions cleanly to roundSettlement!
      engine.dispatch(const AdvanceSettlementStepAction());
      expect(engine.state.phase, GamePhase.roundSettlement);
      expect(engine.state.winnerId, isNull);
      expect(engine.state.lastDispatchEvents, isEmpty);

      // Advance into shop -> next round: verify _startNextRound captures roundStartEmberIds & resets flag
      engine.dispatch(
        const ProceedFromSettlementAction(playerId: 'p0', force: true),
      );
      expect(engine.state.phase, GamePhase.shop);
      for (final pl in engine.state.players) {
        engine.dispatch(ShopReadyAction(playerId: pl.id));
      }
      expect(engine.state.roundNumber, 2);
      expect(engine.state.emberCoolingResolvedThisRound, isFalse);
      final r2Receiver = engine.state.playerById(receiver.id);
      expect(
        r2Receiver.roundStartEmberIds,
        EmberRules.playerEmberIds(r2Receiver).toList(),
      );
      expect(r2Receiver.roundStartEmberIds.length, 1);

      // Zero-cooling round: goes directly from empty settleQueue to roundSettlement with zero extra beat
      final noCoolEngine = GameEngine.fromState(
        GameState(
          config: pointsConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 2,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          players: [
            p0.copyWith(roundStartEmberIds: const []),
            p1,
            p2,
            p3,
          ],
          settleQueue: const [0, 1, 2, 3],
        ),
        seed: 42,
      );
      for (int i = 0; i < 4; i++) {
        noCoolEngine.dispatch(const AdvanceSettlementStepAction());
      }
      noCoolEngine.dispatch(const AdvanceSettlementStepAction());
      expect(noCoolEngine.state.phase, GamePhase.roundSettlement);
      expect(noCoolEngine.state.lastDispatchEvents, isEmpty);

      // Terminal points round (Round 8): cooling MUST NOT run (zero extra beat)
      final finalEngine = GameEngine.fromState(
        GameState(
          config: pointsConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 8,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          players: [p0, p1, p2, p3],
          settleQueue: const [0, 1, 2, 3],
        ),
        seed: 42,
      );
      for (int i = 0; i < 4; i++) {
        finalEngine.dispatch(const AdvanceSettlementStepAction());
      }
      finalEngine.dispatch(const AdvanceSettlementStepAction());
      expect(finalEngine.state.phase, GamePhase.roundSettlement);
      expect(finalEngine.state.winnerId, isNotNull);
      expect(finalEngine.state.lastDispatchEvents, isEmpty);
      expect(EmberRules.playerHasEmber(finalEngine.state.players[0]), isTrue);

      // Survival mode: p1 & p2 have 1 HP (will die on Round 1 damage 1 because p3 wins with 9 pts),
      // leaving only p0 & p3 alive -> p0's Tier-2 ember MUST drift strictly to p3 (never dying p1/p2)!
      const survivalConfig = GameBalanceConfig(
        cardPoolMode: CardPoolMode.reverie,
        matchFormat: MatchFormat.survival,
      );
      final survEngine = GameEngine.fromState(
        GameState(
          config: survivalConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          players: [
            p0.copyWith(hp: 5),
            p1.copyWith(hp: 1),
            p2.copyWith(hp: 1),
            p3.copyWith(hp: 5),
          ],
          settleQueue: const [0, 1, 2, 3],
        ),
        seed: 19,
      );
      for (int i = 0; i < 4; i++) {
        survEngine.dispatch(const AdvanceSettlementStepAction());
      }
      survEngine.dispatch(const AdvanceSettlementStepAction());
      expect(survEngine.state.phase, GamePhase.settlingEffects);
      expect(survEngine.state.lastDispatchEvents.length, 1);
      expect(
        survEngine.state.lastDispatchEvents.single.emberCoolingToPlayerId,
        'p3',
      );
      expect(EmberRules.playerHasEmber(survEngine.state.players[1]), isFalse);
      expect(EmberRules.playerHasEmber(survEngine.state.players[2]), isFalse);
      expect(EmberRules.playerHasEmber(survEngine.state.players[3]), isTrue);

      // Survival mode terminal round (only p3 survives after damage -> <= 1 alive): skips cooling!
      final survTerminal = GameEngine.fromState(
        GameState(
          config: survivalConfig,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          players: [
            p0.copyWith(hp: 1),
            p1.copyWith(hp: 1),
            p2.copyWith(hp: 1),
            p3.copyWith(hp: 5),
          ],
          settleQueue: const [0, 1, 2, 3],
        ),
        seed: 19,
      );
      for (int i = 0; i < 4; i++) {
        survTerminal.dispatch(const AdvanceSettlementStepAction());
      }
      survTerminal.dispatch(const AdvanceSettlementStepAction());
      expect(survTerminal.state.phase, GamePhase.roundSettlement);
      expect(survTerminal.state.winnerId, 'p3');
      expect(survTerminal.state.lastDispatchEvents, isEmpty);
      expect(EmberRules.playerHasEmber(survTerminal.state.players[0]), isTrue);
    });

    test('《火种空投》 points leader lock (top-3 drop & existing ember tier-3 promotion), anti-bury no-op on indices 0..2, leader-all-enchanted safe fallback, and 3-ember pass vs normal 2-cap', () {
      int cid = 0;
      int iid = 0;
      BlessingRuntime makePointsAirdropRt(int seed) => BlessingRuntime(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          matchFormat: MatchFormat.points,
          enableRoundModifiers: true,
        ),
        rng: Random(seed),
        nextCardId: () => 'pa_${++cid}',
        nextInteractionId: () => 'pi_${++iid}',
        activeRoundModifier: RoundModifierId.emberAirdrop,
      );

      // 1. Points leader (p2 has 12 carrotPoints) with NO ember -> Tier-2 dropped in drawPile[0..2],
      //    and subsequent applyAntiBuryShuffle(topWindow: 6) keeps exact index untouched!
      final leaderDeck = makePlainDeck('lead', 10);
      final afterDrop = BlessingEffects.onRoundStartModifier(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '甲',
            carrotPoints: 4,
            deck: makePlainDeck('a0', 8),
          ),
          makeSeat(
            seatIndex: 1,
            name: '乙',
            carrotPoints: 6,
            deck: makePlainDeck('a1', 8),
          ),
          makeSeat(
            seatIndex: 2,
            name: '领跑丙',
            carrotPoints: 12,
            deck: leaderDeck,
          ),
          makeSeat(
            seatIndex: 3,
            name: '丁',
            carrotPoints: 2,
            deck: makePlainDeck('a3', 8),
          ),
        ],
        startingPlayerIndex: 0,
        modifier: RoundModifierId.emberAirdrop,
        rt: makePointsAirdropRt(101),
      );
      expect(EmberRules.globalEmberCount(afterDrop), 3);
      final leaderIdxInPile = afterDrop[2].drawPile.indexWhere(
        (c) => c.isEmber,
      );
      expect(leaderIdxInPile, inInclusiveRange(0, 2));
      expect(afterDrop[2].drawPile[leaderIdxInPile].resolvedEmberTier, 2);

      // Anti-bury shuffle with topWindow=6 MUST skip embers already in indices 0..2
      final postAntiBury = EmberRules.applyAntiBuryShuffle(
        afterDrop[2].drawPile,
        Random(999),
        topWindow: 6,
      );
      expect(identical(postAntiBury, afterDrop[2].drawPile), isTrue);
      expect(postAntiBury.indexWhere((c) => c.isEmber), leaderIdxInPile);

      // 2. Leader ALREADY holding a Tier-1 ember buried at index 7 -> promoted directly to Tier-3 & pulled into 0..2!
      final buriedLeaderDeck = [
        ...makePlainDeck('bl', 7),
        const PlayingCard(
          id: 'bl_e1',
          suit: CardSuit.spade,
          rank: CardRank.four,
          enchantment: CardEnchantment.ember,
          emberTier: 1,
        ),
        ...makePlainDeck('bl_tail', 2),
      ];
      final afterPromote = BlessingEffects.onRoundStartModifier(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '领跑甲',
            carrotPoints: 20,
            deck: buriedLeaderDeck,
          ),
          makeSeat(
            seatIndex: 1,
            name: '乙',
            carrotPoints: 8,
            deck: makePlainDeck('b1', 8),
          ),
          makeSeat(
            seatIndex: 2,
            name: '丙',
            carrotPoints: 6,
            deck: makePlainDeck('b2', 8),
          ),
          makeSeat(
            seatIndex: 3,
            name: '丁',
            carrotPoints: 4,
            deck: makePlainDeck('b3', 8),
          ),
        ],
        startingPlayerIndex: 0,
        modifier: RoundModifierId.emberAirdrop,
        rt: makePointsAirdropRt(202),
      );
      final promotedIdx = afterPromote[0].drawPile.indexWhere((c) => c.isEmber);
      expect(promotedIdx, inInclusiveRange(0, 2));
      expect(afterPromote[0].drawPile[promotedIdx].resolvedEmberTier, 3);
      expect(
        afterPromote[0].permanentDeck
            .singleWhere((c) => c.isEmber)
            .resolvedEmberTier,
        3,
      );
      expect(EmberRules.globalEmberCount(afterPromote), 3);

      // 3. Leader safe fallback: leader has NO ember and ALL leader cards are enchanted ->
      //    skips leader safely and fills all 3 remaining alive opponents to tempCap = 3!
      final allEnchantedLeaderDeck = const [
        PlayingCard(
          id: 'en1',
          suit: CardSuit.heart,
          rank: CardRank.three,
          enchantment: CardEnchantment.gold,
        ),
        PlayingCard(
          id: 'en2',
          suit: CardSuit.club,
          rank: CardRank.four,
          enchantment: CardEnchantment.multicolor,
        ),
      ];
      final afterFallback = BlessingEffects.onRoundStartModifier(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '全附术领跑',
            carrotPoints: 30,
            deck: allEnchantedLeaderDeck,
          ),
          makeSeat(
            seatIndex: 1,
            name: '乙',
            carrotPoints: 10,
            deck: makePlainDeck('f1', 6),
          ),
          makeSeat(
            seatIndex: 2,
            name: '丙',
            carrotPoints: 8,
            deck: makePlainDeck('f2', 6),
          ),
          makeSeat(
            seatIndex: 3,
            name: '丁',
            carrotPoints: 4,
            deck: makePlainDeck('f3', 6),
          ),
        ],
        startingPlayerIndex: 0,
        modifier: RoundModifierId.emberAirdrop,
        rt: makePointsAirdropRt(303),
      );
      expect(EmberRules.playerHasEmber(afterFallback[0]), isFalse);
      expect(EmberRules.globalEmberCount(afterFallback), 3);
      expect(EmberRules.playerHasEmber(afterFallback[1]), isTrue);
      expect(EmberRules.playerHasEmber(afterFallback[2]), isTrue);
      expect(EmberRules.playerHasEmber(afterFallback[3]), isTrue);

      // 4. 2-alive survival match -> tempCap = min(3, 2) = 2 (never exceeds aliveCount)
      final twoAlive = BlessingEffects.onRoundStartModifier(
        players: [
          makeSeat(
            seatIndex: 0,
            name: '甲',
            hp: 9,
            deck: makePlainDeck('s2a', 6),
          ),
          makeSeat(
            seatIndex: 1,
            name: '乙',
            hp: 5,
            deck: makePlainDeck('s2b', 6),
          ),
          makeSeat(
            seatIndex: 2,
            name: '丙',
            hp: 0,
            eliminated: true,
            deck: makePlainDeck('s2c', 6),
          ),
        ],
        startingPlayerIndex: 0,
        modifier: RoundModifierId.emberAirdrop,
        rt: BlessingRuntime(
          config: const GameBalanceConfig(
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.survival,
            enableRoundModifiers: true,
          ),
          rng: Random(404),
          nextCardId: () => 'sa_${++cid}',
          nextInteractionId: () => 'si_${++iid}',
          activeRoundModifier: RoundModifierId.emberAirdrop,
        ),
      );
      expect(EmberRules.globalEmberCount(twoAlive), 2);
      expect(
        twoAlive[0].drawPile.indexWhere((c) => c.isEmber),
        inInclusiveRange(0, 2),
      );

      // 5. Tier-1 pass under 3-ember board:
      //    - Under 《火种空投》 (cap override = 3): passes Tier-2 to seat 3 & grants +2+2=4 gold, +0+4=4 extra!
      //    - Under normal round (cap = 2): blocked by normal cap 2 & extinguishes safely (global count stays 2)!
      const t1Card = PlayingCard(
        id: 'pass_t1',
        suit: CardSuit.heart,
        rank: CardRank.three,
        enchantment: CardEnchantment.ember,
        emberTier: 1,
      );
      final threeEmberBoard = [
        makeSeat(seatIndex: 0, name: '甲', deck: const [t1Card]),
        makeSeat(
          seatIndex: 1,
          name: '乙',
          deck: const [
            PlayingCard(
              id: 'b_e1',
              suit: CardSuit.club,
              rank: CardRank.four,
              enchantment: CardEnchantment.ember,
              emberTier: 2,
            ),
          ],
        ),
        makeSeat(
          seatIndex: 2,
          name: '丙',
          deck: const [
            PlayingCard(
              id: 'b_e2',
              suit: CardSuit.spade,
              rank: CardRank.five,
              enchantment: CardEnchantment.ember,
              emberTier: 2,
            ),
          ],
        ),
        makeSeat(seatIndex: 3, name: '丁', deck: makePlainDeck('b3', 3)),
      ];

      final rtAirdropPass = makePointsAirdropRt(505);
      final passedInAirdrop = BlessingEffects.onCardEnteredHand(
        players: threeEmberBoard,
        playerIndex: 0,
        drawnCard: t1Card,
        rt: rtAirdropPass,
        activeRoundModifier: RoundModifierId.emberAirdrop,
      );
      rtAirdropPass.drainEvents();
      expect(passedInAirdrop[0].gold, 4); // 2 base + 2 airdrop
      expect(passedInAirdrop[0].roundExtraPoints, 4); // 0 base + 4 airdrop
      expect(EmberRules.playerHasEmber(passedInAirdrop[3]), isTrue);
      expect(EmberRules.globalEmberCount(passedInAirdrop), 3);

      final rtNormalPass = BlessingRuntime(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        rng: Random(505),
        nextCardId: () => 'np_${++cid}',
        nextInteractionId: () => 'ni_${++iid}',
      );
      final blockedInNormal = BlessingEffects.onCardEnteredHand(
        players: threeEmberBoard,
        playerIndex: 0,
        drawnCard: t1Card,
        rt: rtNormalPass,
      );
      rtNormalPass.drainEvents();
      expect(blockedInNormal[0].gold, 2);
      expect(blockedInNormal[0].roundExtraPoints, 0);
      expect(EmberRules.playerHasEmber(blockedInNormal[3]), isFalse);
      expect(EmberRules.globalEmberCount(blockedInNormal), 2);
    });
  });

  group('Reverie P3 T3: 5 New Extra Blessings, Retrospect, Preview & AI', () {
    BlessingRuntime makeP3Rt({
      int seed = 7,
      RoundModifierId? activeRoundModifier,
    }) {
      int cid = 0;
      int iid = 0;
      return BlessingRuntime(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        rng: Random(seed),
        nextCardId: () => 'p3c_${++cid}',
        nextInteractionId: () => 'p3i_${++iid}',
        activeRoundModifier: activeRoundModifier,
      );
    }

    PlayingCard card(
      String id,
      CardRank rank, {
      CardSuit suit = CardSuit.heart,
      CardEnchantment? enchantment,
      int? numberValueOverride,
    }) => PlayingCard(
      id: id,
      suit: suit,
      rank: rank,
      enchantment: enchantment,
      numberValueOverride: numberValueOverride,
    );

    PlayerState seat({
      String id = 'p0',
      String name = '甲',
      SeatType seatType = SeatType.human,
      int gold = 0,
      int permanentLimitBonus = 0,
      int roundLimitBonus = 0,
      bool busted = false,
      List<PlayingCard> permanentDeck = const [],
      List<PlayingCard> drawPile = const [],
      List<PlayingCard> hand = const [],
      List<OwnedBlessing> blessings = const [],
      bool guiYiUsedThisRound = false,
      bool ceFengUsedThisRound = false,
      int faceCardsDrawnThisRound = 0,
      int xieTongTriggersThisRound = 0,
      ShopState? shopState,
      List<PendingInteraction> pendingInteractions = const [],
    }) => PlayerState(
      id: id,
      name: name,
      seatIndex: 0,
      seatType: seatType,
      hp: 10,
      gold: gold,
      permanentLimitBonus: permanentLimitBonus,
      roundLimitBonus: roundLimitBonus,
      busted: busted,
      permanentDeck: permanentDeck,
      drawPile: drawPile,
      hand: hand,
      blessings: blessings,
      guiYiUsedThisRound: guiYiUsedThisRound,
      ceFengUsedThisRound: ceFengUsedThisRound,
      faceCardsDrawnThisRound: faceCardsDrawnThisRound,
      xieTongTriggersThisRound: xieTongTriggersThisRound,
      shopState: shopState,
      pendingInteractions: pendingInteractions,
    );

    test('《“归一”》: multicolor/same-suit skip, first off-suit permanent mutate, spadeAssassin ±2 scoreDelta, settlement +8/cleared suit', () {
      final rt = makeP3Rt();
      final multi = card(
        'm1',
        CardRank.three,
        suit: CardSuit.club,
        enchantment: CardEnchantment.multicolor,
      );
      final sameSpade = card('s1', CardRank.four, suit: CardSuit.spade);
      final offHeart1 = card('h1', CardRank.five, suit: CardSuit.heart);
      final offDiamond2 = card('d1', CardRank.two, suit: CardSuit.diamond);

      var p = seat(
        permanentDeck: [multi, sameSpade, offHeart1, offDiamond2],
        drawPile: [multi, sameSpade, offHeart1, offDiamond2],
        blessings: const [
          OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.spade),
        ],
      );

      // 1. Multicolor & same-suit cards do NOT trigger or consume guiYiUsedThisRound
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: multi,
        rt: rt,
      ).first;
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: sameSpade,
        rt: rt,
      ).first;
      expect(p.guiYiUsedThisRound, isFalse);
      expect(
        rt.drainEvents().where((e) => e.blessingId == BlessingId.guiYi),
        isEmpty,
      );

      // 2. First off-suit draw under 《黑桃刺客》 mutates ♥5 -> ♠5 across hand/permanentDeck/drawPile with scoreDelta == +2
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: offHeart1,
        rt: rt,
        activeRoundModifier: RoundModifierId.spadeAssassin,
      ).first;
      final events = rt.drainEvents();
      expect(p.guiYiUsedThisRound, isTrue);
      expect(p.hand.last.suit, CardSuit.spade);
      expect(
        p.permanentDeck.singleWhere((c) => c.id == 'h1').suit,
        CardSuit.spade,
      );
      expect(p.drawPile.singleWhere((c) => c.id == 'h1').suit, CardSuit.spade);
      final guiYiEv = events.singleWhere(
        (e) => e.blessingId == BlessingId.guiYi,
      );
      expect(guiYiEv.cardMutations.length, 1);
      expect(guiYiEv.cardMutations.single.before.suit, CardSuit.heart);
      expect(guiYiEv.cardMutations.single.after.suit, CardSuit.spade);
      expect(guiYiEv.seatDeltas.single.scoreDelta, 2);

      // 3. Second off-suit draw in the same round does NOT trigger
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: offDiamond2,
        rt: rt,
      ).first;
      expect(p.hand.last.suit, CardSuit.diamond);
      expect(
        rt.drainEvents().where((e) => e.blessingId == BlessingId.guiYi),
        isEmpty,
      );

      // 4. Reverse 《黑桃刺客》: ♠5 -> ♥5 emits scoreDelta == -2
      final pReverse = seat(
        permanentDeck: [card('sp5', CardRank.five, suit: CardSuit.spade)],
        blessings: const [
          OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.heart),
        ],
      );
      BlessingEffects.onCardEnteredHand(
        players: [pReverse],
        playerIndex: 0,
        drawnCard: pReverse.permanentDeck.first,
        rt: rt,
        activeRoundModifier: RoundModifierId.spadeAssassin,
      );
      final revEv = rt.drainEvents().singleWhere(
        (e) => e.blessingId == BlessingId.guiYi,
      );
      expect(revEv.seatDeltas.single.scoreDelta, -2);
      expect(revEv.seatDeltas.single.snapshot?.currentPoints, 5);

      // 5. Settlement: cleared other suits × 8 (multicolor does not block clearing)
      // Deck has [m1 (club multicolor), s1 (spade), h1 (now spade), d1 (diamond)] -> heart & club cleared => +16
      final settled2 = BlessingEffects.onSettlePlayer(
        p.copyWith(permanentLimitBonus: 20),
        rt,
      );
      expect(settled2.extraPoints, 16);

      // All 3 other suits cleared (spade + multicolor only) => +24
      final pAllCleared = seat(
        permanentDeck: [
          card('a', CardRank.five, suit: CardSuit.spade),
          card(
            'b',
            CardRank.six,
            suit: CardSuit.diamond,
            enchantment: CardEnchantment.multicolor,
          ),
        ],
        hand: [card('a', CardRank.five, suit: CardSuit.spade)],
        blessings: const [
          OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.spade),
        ],
      );
      expect(BlessingEffects.onSettlePlayer(pAllCleared, rt).extraPoints, 24);

      // Empty permanentDeck or busted => +0
      expect(
        BlessingEffects.onSettlePlayer(
          pAllCleared.copyWith(permanentDeck: const []),
          rt,
        ).extraPoints,
        0,
      );
      expect(
        BlessingEffects.onSettlePlayer(
          pAllCleared.copyWith(busted: true),
          rt,
        ).extraPoints,
        0,
      );
    });

    test('《册封》: first non-face becomes J/Q/K clearing override & keeping suit/enchantment, counts faceCardsDrawnThisRound (incl. 裁军), capped at +24', () {
      final rt = makeP3Rt(seed: 13);
      final faceFirst = card('f0', CardRank.queen, suit: CardSuit.spade);
      final shiftedTwo = card(
        'n1',
        CardRank.two,
        suit: CardSuit.diamond,
        enchantment: CardEnchantment.multicolor,
        numberValueOverride: 1,
      );
      final secondNonFace = card('n2', CardRank.six, suit: CardSuit.club);

      var p = seat(
        permanentLimitBonus: 20,
        permanentDeck: [faceFirst, shiftedTwo, secondNonFace],
        drawPile: [faceFirst, shiftedTwo, secondNonFace],
        blessings: const [OwnedBlessing(id: BlessingId.ceFeng)],
      );

      // Drawing a face card first increments faceCardsDrawnThisRound without consuming ceFeng
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: faceFirst,
        rt: rt,
      ).first;
      expect(p.ceFengUsedThisRound, isFalse);
      expect(p.faceCardsDrawnThisRound, 1);
      rt.drainEvents();

      // First non-face card (overridden 2->1 with multicolor) mutates to J/Q/K,
      // clears numberValueOverride, preserves suit & enchantment, scoreDelta == +9 (1->10),
      // and increments faceCardsDrawnThisRound to 2!
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: shiftedTwo,
        rt: rt,
      ).first;
      final cfEv = rt.drainEvents().singleWhere(
        (e) => e.blessingId == BlessingId.ceFeng,
      );
      expect(p.ceFengUsedThisRound, isTrue);
      expect(p.faceCardsDrawnThisRound, 2);
      final mutated = p.hand.last;
      expect(mutated.isFaceCard, isTrue);
      expect(mutated.suit, CardSuit.diamond);
      expect(mutated.enchantment, CardEnchantment.multicolor);
      expect(mutated.numberValueOverride, isNull);
      expect(mutated.effectiveValue, 10);
      expect(
        p.permanentDeck.singleWhere((c) => c.id == 'n1').rank,
        mutated.rank,
      );
      expect(
        p.permanentDeck.singleWhere((c) => c.id == 'n1').numberValueOverride,
        isNull,
      );
      expect(cfEv.cardMutations.single.before.effectiveValue, 1);
      expect(cfEv.cardMutations.single.after.rank, mutated.rank);
      expect(cfEv.seatDeltas.single.scoreDelta, 9);

      // Pure face settlement: 2 face cards drawn -> +4
      expect(BlessingEffects.onSettlePlayer(p, rt).extraPoints, 4);

      // Second non-face in same round does NOT transform -> mixed hand settles +0
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: secondNonFace,
        rt: rt,
      ).first;
      expect(p.hand.last.rank, CardRank.six);
      expect(p.faceCardsDrawnThisRound, 2);
      expect(BlessingEffects.onSettlePlayer(p, rt).extraPoints, 0);

      // With 裁军 dropping older face cards: faceCardsDrawnThisRound tracks all kept draws & caps at +24
      final pCapped = seat(
        permanentLimitBonus: 20,
        hand: [
          card('j1', CardRank.jack),
          card('q1', CardRank.queen),
          card('k1', CardRank.king),
        ],
        faceCardsDrawnThisRound: 15,
        blessings: const [
          OwnedBlessing(id: BlessingId.ceFeng),
          OwnedBlessing(id: BlessingId.caiJun),
        ],
      );
      expect(BlessingEffects.onSettlePlayer(pCapped, rt).extraPoints, 24);
      expect(
        BlessingEffects.onSettlePlayer(
          pCapped.copyWith(busted: true),
          rt,
        ).extraPoints,
        0,
      );
    });

    test('Chain order 《“归一”》→《册封》→《换血》→《列王》/《“壮大”》/《黑桃刺客》 & Retrospect reveal/discard/keep', () {
      final rt = makeP3Rt(seed: 21);
      final rawCard = card('c6', CardRank.six, suit: CardSuit.heart);
      final p = seat(
        permanentLimitBonus: 10,
        permanentDeck: [rawCard],
        drawPile: [rawCard],
        blessings: const [
          OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.spade),
          OwnedBlessing(id: BlessingId.ceFeng),
          OwnedBlessing(id: BlessingId.huanXue),
          OwnedBlessing(id: BlessingId.lieWang),
          OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.spade),
        ],
      );

      final after = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: rawCard,
        rt: rt,
        activeRoundModifier: RoundModifierId.spadeAssassin,
      ).first;
      final evs = rt.drainEvents();

      // Exact event order: cardDraw -> “归一” -> 册封 -> 列王 -> “壮大” (换血 MUST NOT fire!)
      expect(evs.map((e) => e.sourceName).toList(), [
        '抽牌 ♥6',
        '“归一”',
        '册封',
        '列王',
        '“壮大”',
      ]);
      expect(evs.any((e) => e.blessingId == BlessingId.huanXue), isFalse);
      // ♥6 (6) -> ♠6 (8, +2) -> ♠J/Q/K (12, +4)
      expect(evs[0].seatDeltas.single.scoreDelta, 6);
      expect(evs[1].seatDeltas.single.scoreDelta, 2);
      expect(evs[1].cardMutations.single.after.suit, CardSuit.spade);
      expect(evs[2].seatDeltas.single.scoreDelta, 4);
      expect(evs[2].cardMutations.single.after.isFaceCard, isTrue);
      expect(after.hand.single.suit, CardSuit.spade);
      expect(after.hand.single.isFaceCard, isTrue);
      expect(after.faceCardsDrawnThisRound, 1);
      expect(after.roundLimitBonus, 4); // 列王 +3, 壮大 +1

      // Retrospect reveal (cardInHand: false) -> scoreDelta == 0, manual cardMutations, permanent deck keeps mutations even on discard!
      final retroCard = card(
        'r6',
        CardRank.six,
        suit: CardSuit.heart,
        enchantment: CardEnchantment.retrospect,
      );
      final pRetro = seat(
        permanentDeck: [retroCard],
        drawPile: [retroCard],
        blessings: const [
          OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.spade),
          OwnedBlessing(id: BlessingId.ceFeng),
          OwnedBlessing(id: BlessingId.huanXue),
        ],
      );
      final revealed = BlessingEffects.onCardRevealed(
        players: [pRetro],
        playerIndex: 0,
        drawnCard: retroCard,
        rt: rt,
        activeRoundModifier: RoundModifierId.spadeAssassin,
      );
      final revealEvs = rt.drainEvents();
      expect(revealed.intercepted, isTrue);
      expect(revealed.card.suit, CardSuit.spade);
      expect(revealed.card.isFaceCard, isTrue);
      expect(revealed.card.enchantment, CardEnchantment.retrospect);
      expect(revealed.players.first.faceCardsDrawnThisRound, 0);

      final rGuiYi = revealEvs.singleWhere(
        (e) => e.blessingId == BlessingId.guiYi,
      );
      final rCeFeng = revealEvs.singleWhere(
        (e) => e.blessingId == BlessingId.ceFeng,
      );
      expect(rGuiYi.seatDeltas.single.scoreDelta, 0);
      expect(rGuiYi.cardMutations.single.before.suit, CardSuit.heart);
      expect(rGuiYi.cardMutations.single.after.suit, CardSuit.spade);
      expect(rCeFeng.seatDeltas.single.scoreDelta, 0);
      expect(rCeFeng.cardMutations.single.before.rank, CardRank.six);
      expect(rCeFeng.cardMutations.single.after.isFaceCard, isTrue);

      // Discard: faceCardsDrawnThisRound stays 0, permanentDeck STILL retains mutated ♠Face [retrospect]
      final afterDiscard = BlessingEffects.completeRetrospectDiscard(
        players: revealed.players,
        playerIndex: 0,
        discardedCard: revealed.card,
        rt: rt,
      ).first;
      rt.drainEvents();
      expect(afterDiscard.faceCardsDrawnThisRound, 0);
      expect(afterDiscard.permanentDeck.single.suit, CardSuit.spade);
      expect(afterDiscard.permanentDeck.single.isFaceCard, isTrue);
      expect(
        afterDiscard.permanentDeck.single.enchantment,
        CardEnchantment.retrospect,
      );

      // Keep: faceCardsDrawnThisRound increments to 1
      final afterKeep = BlessingEffects.completeRetrospectKeep(
        players: revealed.players,
        playerIndex: 0,
        drawnCard: revealed.card,
        rt: rt,
      ).first;
      rt.drainEvents();
      expect(afterKeep.faceCardsDrawnThisRound, 1);
    });

    test('《协同作战》: exact match & multicolor shareSuit, 4-trigger cap, 裁军 eviction exclusion, retrospect discard skip & keep bust rescue', () {
      final rt = makeP3Rt();
      var p = seat(
        permanentLimitBonus: 30,
        hand: [card('h0', CardRank.five, suit: CardSuit.heart)],
        blessings: const [OwnedBlessing(id: BlessingId.xieTongZuoZhan)],
      );

      // Different suit does NOT trigger
      p = BlessingEffects.onCardEnteredHand(
        players: [p],
        playerIndex: 0,
        drawnCard: card('c_diff', CardRank.five, suit: CardSuit.spade),
        rt: rt,
      ).first;
      expect(p.xieTongTriggersThisRound, 0);

      // 4 matching draws (including a multicolor 5) trigger 4 times -> +16 limit, +24 extra; 5th does NOT trigger
      for (int i = 1; i <= 5; i++) {
        p = BlessingEffects.onCardEnteredHand(
          players: [p],
          playerIndex: 0,
          drawnCard: card(
            'm_$i',
            CardRank.five,
            suit: i == 2 ? CardSuit.club : CardSuit.heart,
            enchantment: i == 2 ? CardEnchantment.multicolor : null,
          ),
          rt: rt,
        ).first;
      }
      rt.drainEvents();
      expect(p.xieTongTriggersThisRound, 4);
      expect(p.roundLimitBonus, 16);
      expect(p.roundExtraPoints, 24);

      // With 裁军: matching card is hand[0] which gets dropped on entry -> MUST NOT trigger
      final pCaiJun = seat(
        hand: [
          card('c0', CardRank.seven, suit: CardSuit.heart),
          card('c1', CardRank.two, suit: CardSuit.spade),
          card('c2', CardRank.three, suit: CardSuit.club),
        ],
        blessings: const [
          OwnedBlessing(id: BlessingId.caiJun),
          OwnedBlessing(id: BlessingId.xieTongZuoZhan),
        ],
      );
      final afterCaiJun = BlessingEffects.onCardEnteredHand(
        players: [pCaiJun],
        playerIndex: 0,
        drawnCard: card('c3', CardRank.seven, suit: CardSuit.heart),
        rt: rt,
      ).first;
      rt.drainEvents();
      expect(afterCaiJun.xieTongTriggersThisRound, 0);

      // Retrospect: reveal & discard MUST NOT trigger; keep triggers BEFORE bust check and rescues 24/25!
      final retroMatch = card(
        'rm',
        CardRank.eight,
        suit: CardSuit.heart,
        enchantment: CardEnchantment.retrospect,
      );
      final pNearBust = seat(
        hand: [
          card('a1', CardRank.eight, suit: CardSuit.heart),
          card('a2', CardRank.eight, suit: CardSuit.spade),
        ], // 16 / 21; keeping ♥8 -> 24, rescued by 协同作战 (+4 limit -> 25)!
        blessings: const [OwnedBlessing(id: BlessingId.xieTongZuoZhan)],
      );
      final rev = BlessingEffects.onCardRevealed(
        players: [pNearBust],
        playerIndex: 0,
        drawnCard: retroMatch,
        rt: rt,
      );
      expect(rev.players.first.xieTongTriggersThisRound, 0);
      expect(rev.players.first.roundLimitBonus, 0);

      final disc = BlessingEffects.completeRetrospectDiscard(
        players: rev.players,
        playerIndex: 0,
        discardedCard: rev.card,
        rt: rt,
      ).first;
      expect(disc.xieTongTriggersThisRound, 0);
      expect(disc.roundLimitBonus, 0);

      final kept = BlessingEffects.completeRetrospectKeep(
        players: rev.players,
        playerIndex: 0,
        drawnCard: rev.card,
        rt: rt,
      ).first;
      rt.drainEvents();
      expect(kept.xieTongTriggersThisRound, 1);
      expect(kept.roundLimitBonus, 4);
      expect(kept.roundExtraPoints, 6);
      expect(kept.busted, isFalse);
    });

    test('《聚沙成塔》: previousHand>=5 guard (no 5th-card misfire), 换血 5->4 trigger, retrospect rescue, settlement 8/11/14 tiers', () {
      final rt = makeP3Rt();
      List<PlayingCard> nTwos(int count, [String prefix = 't']) => [
        for (int i = 0; i < count; i++)
          card('${prefix}_$i', CardRank.two, suit: CardSuit.values[i % 4]),
      ];

      // 4 cards in hand -> drawing 5th card (A) MUST NOT trigger
      final p4 = seat(
        hand: nTwos(4),
        blessings: const [OwnedBlessing(id: BlessingId.juShaChengTa)],
      );
      final after5th = BlessingEffects.onCardEnteredHand(
        players: [p4],
        playerIndex: 0,
        drawnCard: card('a5', CardRank.ace),
        rt: rt,
      ).first;
      expect(after5th.roundLimitBonus, 0);

      // 5 cards in hand -> drawing A (+1), 4 (+1), 5 with 换血 shifted to 4 (+1), J (+0)
      var p5 = seat(
        permanentLimitBonus: 20,
        hand: nTwos(5),
        blessings: const [
          OwnedBlessing(id: BlessingId.juShaChengTa),
          OwnedBlessing(id: BlessingId.huanXue),
        ],
      );
      p5 = BlessingEffects.onCardEnteredHand(
        players: [p5],
        playerIndex: 0,
        drawnCard: card('d_ace', CardRank.ace),
        rt: rt,
      ).first;
      expect(p5.roundLimitBonus, 1);

      p5 = BlessingEffects.onCardEnteredHand(
        players: [p5],
        playerIndex: 0,
        drawnCard: card('d_five', CardRank.five),
        rt: rt,
      ).first; // 换血 shifts 5 -> 4, then 聚沙成塔 triggers!
      expect(p5.roundLimitBonus, 2);

      p5 = BlessingEffects.onCardEnteredHand(
        players: [p5],
        playerIndex: 0,
        drawnCard: card('d_jack', CardRank.jack),
        rt: rt,
      ).first; // Face card does NOT trigger
      expect(p5.roundLimitBonus, 2);
      rt.drainEvents();

      // Retrospect: reveal & discard do NOT trigger; keep triggers before bust check & rescues 22/22!
      final retro4 = card(
        'r4',
        CardRank.four,
        enchantment: CardEnchantment.retrospect,
      );
      final pRetro = seat(
        hand: [
          card('x1', CardRank.four),
          card('x2', CardRank.four),
          card('x3', CardRank.four),
          card('x4', CardRank.three),
          card('x5', CardRank.three),
        ], // 5 cards, 18 / 21; keeping 4 -> 22, rescued by 聚沙成塔 (+1 -> 22)!
        blessings: const [OwnedBlessing(id: BlessingId.juShaChengTa)],
      );
      final rev = BlessingEffects.onCardRevealed(
        players: [pRetro],
        playerIndex: 0,
        drawnCard: retro4,
        rt: rt,
      );
      expect(rev.players.first.roundLimitBonus, 0);
      final disc = BlessingEffects.completeRetrospectDiscard(
        players: rev.players,
        playerIndex: 0,
        discardedCard: rev.card,
        rt: rt,
      ).first;
      expect(disc.roundLimitBonus, 0);
      final kept = BlessingEffects.completeRetrospectKeep(
        players: rev.players,
        playerIndex: 0,
        drawnCard: rev.card,
        rt: rt,
      ).first;
      rt.drainEvents();
      expect(kept.roundLimitBonus, 1);
      expect(kept.busted, isFalse);

      // Settlement tiers: 7 -> 0, 8 -> +10, 11 -> +22, 14 -> +36, busted -> 0
      for (final entry in {
        7: 0,
        8: 10,
        10: 10,
        11: 22,
        13: 22,
        14: 36,
        15: 36,
      }.entries) {
        final pSettle = seat(
          permanentLimitBonus: 40,
          hand: nTwos(entry.key, 's_${entry.key}'),
          blessings: const [OwnedBlessing(id: BlessingId.juShaChengTa)],
        );
        expect(
          BlessingEffects.onSettlePlayer(pSettle, rt).extraPoints,
          entry.value,
          reason: 'hand size ${entry.key}',
        );
      }
      expect(
        BlessingEffects.onSettlePlayer(
          seat(
            hand: nTwos(14, 'bust'),
            busted: true,
            blessings: const [OwnedBlessing(id: BlessingId.juShaChengTa)],
          ),
          rt,
        ).extraPoints,
        0,
      );
    });

    test('《金本位》: freezes initialGold before same-settlement gold (踩线狂欢/高压牌桌/7的解放/金块增殖), caps at +25, skips busted', () {
      final rt = makeP3Rt();
      final hand21 = [
        card('s1', CardRank.seven, suit: CardSuit.spade),
        card('s2', CardRank.seven, suit: CardSuit.heart),
        card('s3', CardRank.seven, suit: CardSuit.club),
      ];

      // Start settlement with 10 gold; 踩线狂欢 (+4 gold, +10 extra), 7的解放 (+3 gold), 金块增殖 (+3 gold) all fire
      // -> 金本位 MUST still award exactly +10 (frozen initialGold), NOT +17 or +20!
      final p = seat(
        gold: 10,
        hand: hand21,
        blessings: const [
          OwnedBlessing(id: BlessingId.jinBenWei),
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.jinKuaiZengZhi),
        ],
      );
      final res = BlessingEffects.onSettlePlayer(
        p,
        rt,
        activeRoundModifier: RoundModifierId.onTheLine,
      );
      final evs = rt.drainEvents();
      final jbwEv = evs.singleWhere(
        (e) => e.blessingId == BlessingId.jinBenWei,
      );
      expect(jbwEv.seatDeltas.single.extraDelta, 10);
      expect(res.extraPoints, 20); // 踩线狂欢 +10 + 金本位 +10
      expect(res.player.gold, 20); // 10 + 4 + 3 + 3

      // High pressure table (+4 gold) also does not pollute 金本位
      final resHp = BlessingEffects.onSettlePlayer(
        seat(
          gold: 6,
          hand: [
            card('hp1', CardRank.ten),
            card('hp2', CardRank.nine),
          ], // 19 >= 21 - 3
          blessings: const [OwnedBlessing(id: BlessingId.jinBenWei)],
        ),
        rt,
        activeRoundModifier: RoundModifierId.highPressureTable,
      );
      expect(resHp.extraPoints, 6);
      expect(resHp.player.gold, 10);

      // Cap at +25 when initialGold > 25; 0 gold -> +0; busted -> +0
      expect(
        BlessingEffects.onSettlePlayer(
          seat(
            gold: 40,
            hand: [card('c1', CardRank.ten)],
            blessings: const [OwnedBlessing(id: BlessingId.jinBenWei)],
          ),
          rt,
        ).extraPoints,
        25,
      );
      expect(
        BlessingEffects.onSettlePlayer(
          seat(
            gold: 0,
            hand: [card('c1', CardRank.ten)],
            blessings: const [OwnedBlessing(id: BlessingId.jinBenWei)],
          ),
          rt,
        ).extraPoints,
        0,
      );
      expect(
        BlessingEffects.onSettlePlayer(
          seat(
            gold: 25,
            hand: [card('c1', CardRank.ten)],
            busted: true,
            blessings: const [OwnedBlessing(id: BlessingId.jinBenWei)],
          ),
          rt,
        ).extraPoints,
        0,
      );
    });

    test('previewDrawOutcome: simulates “归一”/册封 when !cardAlreadyRevealed and 协同作战/聚沙成塔 on both normal & retrospect keep', () {
      // 1. “归一” (spade) + 壮大 (spade) + 黑桃刺客: drawing ♥10 at 10/21 -> ♠10 (+2 pts => 22) and 壮大 (+1 limit => 22) -> safe!
      final pGuiYi = seat(
        hand: [card('h1', CardRank.ten, suit: CardSuit.heart)],
        blessings: const [
          OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.spade),
          OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.spade),
        ],
      );
      final gyPreview = BlessingEffects.previewDrawOutcome(
        player: pGuiYi,
        card: card('h2', CardRank.ten, suit: CardSuit.heart),
        defaultPointLimit: 21,
        spadeBonusPerCard: 2,
        cardAlreadyRevealed: false,
      );
      expect(gyPreview.points, 22);
      expect(gyPreview.pointLimit, 22);
      expect(gyPreview.outcome, BustPreviewKind.safe);

      // 2. 册封 + 换血 + 列王: drawing ♥5 with [♥Q] in hand -> 册封 turns ♥5 into ♥J (10pt), 换血 skipped, 列王 +3 limit -> 20/24 safe!
      final pCeFeng = seat(
        hand: [card('q1', CardRank.queen, suit: CardSuit.heart)],
        blessings: const [
          OwnedBlessing(id: BlessingId.ceFeng),
          OwnedBlessing(id: BlessingId.huanXue),
          OwnedBlessing(id: BlessingId.lieWang),
        ],
      );
      final cfPreview = BlessingEffects.previewDrawOutcome(
        player: pCeFeng,
        card: card('n5', CardRank.five, suit: CardSuit.heart),
        defaultPointLimit: 21,
        cardAlreadyRevealed: false,
      );
      expect(cfPreview.points, 20);
      expect(cfPreview.pointLimit, 24);
      expect(cfPreview.outcome, BustPreviewKind.safe);

      // 3. 协同作战 on cardAlreadyRevealed: true (retrospect keep) adds +4 limit and rescues 24/25
      final pXieTong = seat(
        hand: [
          card('x1', CardRank.eight, suit: CardSuit.heart),
          card('x2', CardRank.eight, suit: CardSuit.spade),
        ],
        blessings: const [OwnedBlessing(id: BlessingId.xieTongZuoZhan)],
      );
      final xtPreview = BlessingEffects.previewDrawOutcome(
        player: pXieTong,
        card: card(
          'xr',
          CardRank.eight,
          suit: CardSuit.heart,
          enchantment: CardEnchantment.retrospect,
        ),
        defaultPointLimit: 21,
        cardAlreadyRevealed: true,
      );
      expect(xtPreview.points, 24);
      expect(xtPreview.pointLimit, 25);
      expect(xtPreview.outcome, BustPreviewKind.safe);

      // 4. 聚沙成塔 preview: previousHand.length == 4 -> no +1; == 5 (even with cardAlreadyRevealed: true) -> +1 rescues 22/22
      final pJuSha4 = seat(
        hand: [
          card('j1', CardRank.five),
          card('j2', CardRank.five),
          card('j3', CardRank.five),
          card('j4', CardRank.three),
        ], // 18 / 21, 4 cards
        blessings: const [OwnedBlessing(id: BlessingId.juShaChengTa)],
      );
      final js4 = BlessingEffects.previewDrawOutcome(
        player: pJuSha4,
        card: card('j5', CardRank.four),
        defaultPointLimit: 21,
        cardAlreadyRevealed: true,
      );
      expect(js4.pointLimit, 21);
      expect(js4.outcome, BustPreviewKind.busted);

      final pJuSha5 = seat(
        hand: [
          card('j1', CardRank.four),
          card('j2', CardRank.four),
          card('j3', CardRank.four),
          card('j4', CardRank.three),
          card('j5', CardRank.three),
        ], // 18 / 21, 5 cards
        blessings: const [OwnedBlessing(id: BlessingId.juShaChengTa)],
      );
      final js5 = BlessingEffects.previewDrawOutcome(
        player: pJuSha5,
        card: card(
          'j6',
          CardRank.four,
          enchantment: CardEnchantment.retrospect,
        ),
        defaultPointLimit: 21,
        cardAlreadyRevealed: true,
      );
      expect(js5.points, 22);
      expect(js5.pointLimit, 22);
      expect(js5.outcome, BustPreviewKind.safe);
    });

    test('AiStrategy: chooseBlessingSuit reuses _preferredSuit(ai) and shop valuation scores all 5 new extra blessings', () {
      GameState makeAiState(PlayerState ai, GamePhase phase) => GameState(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        aiDifficulty: AiDifficulty.hard,
        roundNumber: 3,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: phase,
        players: [ai],
      );

      // 1. chooseBlessingSuit reuses existing chosenSuit (diamond) even though deck has mostly spades
      final aiReuseSuit = seat(
        id: 'ai_1',
        seatType: SeatType.ai,
        permanentDeck: [
          card('s1', CardRank.five, suit: CardSuit.spade),
          card('s2', CardRank.six, suit: CardSuit.spade),
          card('s3', CardRank.seven, suit: CardSuit.spade),
          card('d1', CardRank.five, suit: CardSuit.diamond),
        ],
        blessings: const [
          OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.diamond),
          OwnedBlessing(id: BlessingId.guiYi),
        ],
        pendingInteractions: const [
          PendingInteraction(
            id: 'suit_1',
            kind: PendingInteractionKind.chooseBlessingSuit,
            title: '选择花色',
            subtitle: '',
            blessingId: BlessingId.guiYi,
          ),
        ],
      );
      final suitAct = AiStrategy.resolvePendingInteraction(
        state: makeAiState(aiReuseSuit, GamePhase.shop),
        ai: aiReuseSuit,
        rng: Random(1),
      ) as ResolveBlessingSuitAction;
      expect(suitAct.suit, CardSuit.diamond);

      // Without existing suit blessing, falls back to deck majority suit (spade)
      final aiDeckSuit = aiReuseSuit.copyWith(
        blessings: const [OwnedBlessing(id: BlessingId.guiYi)],
      );
      final fallbackAct = AiStrategy.resolvePendingInteraction(
        state: makeAiState(aiDeckSuit, GamePhase.shop),
        ai: aiDeckSuit,
        rng: Random(1),
      ) as ResolveBlessingSuitAction;
      expect(fallbackAct.suit, CardSuit.spade);

      // 2. Shop AI buys each of the 5 new extra blessings in matching builds over a generic card pack
      ShopState extraShop(BlessingId id) => ShopState(
        slots: [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: id,
            isExtraBlessing: true,
          ),
          const ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.cardPack,
            basePrice: 1,
            purchased: false,
            cardPackType: CardPackType.small,
          ),
        ],
        blessingDiscountActive: true,
        refreshesDone: 0,
        ready: false,
      );

      final cases = <(BlessingId, List<OwnedBlessing>, int)>[
        (
          BlessingId.guiYi,
          const [
            OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.heart),
            OwnedBlessing(id: BlessingId.fenZhi, chosenSuit: CardSuit.heart),
          ],
          12,
        ),
        (
          BlessingId.ceFeng,
          const [
            OwnedBlessing(id: BlessingId.lieWang),
            OwnedBlessing(id: BlessingId.chuanCheng),
          ],
          12,
        ),
        (
          BlessingId.xieTongZuoZhan,
          const [
            OwnedBlessing(id: BlessingId.kuoJun),
            OwnedBlessing(id: BlessingId.bingYuanWanBei),
          ],
          12,
        ),
        (
          BlessingId.juShaChengTa,
          const [
            OwnedBlessing(id: BlessingId.yiJiWeiSan),
            OwnedBlessing(id: BlessingId.huanXue),
          ],
          12,
        ),
        (
          BlessingId.jinBenWei,
          const [
            OwnedBlessing(id: BlessingId.jinKuaiZengZhi),
            OwnedBlessing(id: BlessingId.yongXuZhiPiao),
          ],
          22,
        ),
      ];

      for (final (id, blessings, gold) in cases) {
        final aiShop = seat(
          id: 'ai_shop',
          seatType: SeatType.ai,
          gold: gold,
          blessings: blessings,
          shopState: extraShop(id),
        );
        final act = AiStrategy.decideShopAction(
          state: makeAiState(aiShop, GamePhase.shop),
          ai: aiShop,
          rng: Random(5),
        );
        expect(
          act,
          isA<ShopBuySlotAction>().having((a) => a.slotIndex, 'slotIndex', 0),
          reason: 'AI should prioritize buying $id in its synergy build',
        );
      }

      // Broke AI with no economy engines avoids overpaying 10g for 金本位 when a cheaper 1g pack is available
      final brokeAi = seat(
        id: 'ai_broke',
        seatType: SeatType.ai,
        gold: 10,
        blessings: const [OwnedBlessing(id: BlessingId.duoCheng)],
        shopState: const ShopState(
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 10,
              purchased: false,
              blessingId: BlessingId.jinBenWei,
              isExtraBlessing: true,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.enchanted,
            ),
          ],
          blessingDiscountActive: false,
          refreshesDone: 0,
          ready: false,
        ),
      );
      final brokeAct = AiStrategy.decideShopAction(
        state: makeAiState(brokeAi, GamePhase.shop),
        ai: brokeAi,
        rng: Random(5),
      ) as ShopBuySlotAction;
      expect(brokeAct.slotIndex, 1);
    });
  });
}
