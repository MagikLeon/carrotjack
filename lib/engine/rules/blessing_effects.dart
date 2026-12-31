import 'dart:math';

import '../catalog/blessing_catalog.dart';
import '../config/game_balance_config.dart';
import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/player_model.dart';
import '../models/round_modifier_model.dart';
import '../models/trigger_event.dart';
import 'ember_rules.dart';
import 'score_calculator.dart';

/// Mutable working context passed into blessing hooks during engine transitions.
class BlessingRuntime {
  BlessingRuntime({
    required this.config,
    required this.rng,
    required this.nextCardId,
    required this.nextInteractionId,
    this.activeRoundModifier,
  });

  final GameBalanceConfig config;
  final Random rng;
  final String Function() nextCardId;
  final String Function() nextInteractionId;

  /// Currently active round modifier synced by [GameEngine] (nullable on normal rounds).
  RoundModifierId? activeRoundModifier;

  final List<TriggerEvent> _events = [];
  int _eventSeq = 0;

  String nextEventId() => 'ev_${++_eventSeq}';

  void emit(TriggerEvent event) {
    _events.add(event);
  }

  List<TriggerEvent> drainEvents() {
    if (_events.isEmpty) return const [];
    final copy = List<TriggerEvent>.unmodifiable(_events);
    _events.clear();
    return copy;
  }

  CardSuit randomSuit() => CardSuit.values[rng.nextInt(CardSuit.values.length)];

  CardRank randomFaceRank() =>
      CardRank.faceRanks[rng.nextInt(CardRank.faceRanks.length)];

  CardEnchantment randomEnchantment() =>
      CardEnchantment.basicValues[rng.nextInt(
        CardEnchantment.basicValues.length,
      )];

  PlayingCard createRandomCard({
    CardSuit? suit,
    CardRank? rank,
    CardEnchantment? enchantment,
    bool isTemporary = false,
  }) {
    return PlayingCard(
      id: nextCardId(),
      suit: suit ?? randomSuit(),
      rank: rank ?? CardRank.values[rng.nextInt(CardRank.values.length)],
      enchantment: enchantment,
      isTemporary: isTemporary,
    );
  }
}

/// Read-only classification of the 3-tier bust outcome after a simulated draw.
enum BustPreviewKind {
  /// Did not exceed the post-draw point limit at all.
  safe,

  /// Exceeded limit, rescued by Tier 1.1 「暴君」 (+10 round limit).
  savedByBaoJun,

  /// Exceeded limit, rescued by Tier 1.2 「复生」 (+2 permanent limit, +1 HP, +3 gold).
  savedByFuSheng,

  /// Exceeded limit, prevented by Tier 2.1 「7的挽歌」 (points set to 21).
  savedByQiDeWanGe,

  /// Exceeded limit, prevented by Tier 2.2 「巨像越界」 (keep all points, force stand).
  savedByColossusOverstep,

  /// Exceeded limit, prevented by Tier 2.3 「命结」 (points reset to overflow).
  savedByMingJie,

  /// Confirmed bust (Tier 3).
  busted,
}

/// Pure, side-effect-free preview of drawing a card or evaluating bust hooks.
class DrawPreviewResult {
  const DrawPreviewResult({
    required this.points,
    required this.pointLimit,
    required this.outcome,
    this.fuShengTriggered = false,
    this.sevenTransgressionTriggered = false,
  });

  /// Resulting hand points after draw modifiers and any Tier 1/2 rescue.
  final int points;

  /// Resulting point limit after draw modifiers and any Tier 1 limit buff.
  final int pointLimit;

  /// Final 3-tier bust classification.
  final BustPreviewKind outcome;

  /// Whether 「复生」 triggered during evaluation (even if still busted or
  /// rescued later by Tier 2).
  final bool fuShengTriggered;

  /// Whether 「7的僭越」 triggered on this draw to lock points at 21.
  final bool sevenTransgressionTriggered;

  bool get isBusted => outcome == BustPreviewKind.busted;
}

/// Complete hook implementation for 巫术祝福 + 4 附术, emitting ordered [TriggerEvent]s.
class BlessingEffects {
  BlessingEffects._();

  /// Whether [card] qualifies as a ≥ 8 number card for 「夺城」 / 「巨像越界」
  /// (strictly post-「换血」 effective value, excluding J/Q/K/A).
  static bool _isHeavyNumberCard(PlayingCard card) =>
      card.isNumberCard && card.effectiveValue >= 8;

  static int _spadeBonus(BlessingRuntime rt, [RoundModifierId? modifier]) =>
      ScoreCalculator.spadeBonusForModifier(modifier ?? rt.activeRoundModifier);

  static VisualSeatSnapshot _snapshot(
    PlayerState p,
    BlessingRuntime rt, {
    int? overrideScore,
    bool? overrideBusted,
  }) {
    final limit = p.pointLimit(rt.config.defaultPointLimit);
    final score = ScoreCalculator.evaluate(
      hand: p.hand,
      pointLimit: limit,
      pointAdjustment: p.roundPointAdjustment,
      sevenTransgressionCount: p.sevenTransgressionCount,
      spadeBonusPerCard: _spadeBonus(rt),
    );
    return VisualSeatSnapshot(
      currentPoints: overrideScore ?? score.currentPoints,
      pointLimit: limit,
      extraPoints: p.totalExtraPoints,
      busted: overrideBusted ?? p.busted,
    );
  }

  static void _emitPlayerEvent({
    required BlessingRuntime rt,
    required PlayerState player,
    required TriggerTiming timing,
    required String sourceName,
    required String sourceSubtitle,
    required List<TriggerEffectItem> effects,
    BlessingId? blessingId,
    CardEnchantment? enchantment,
    RoundModifierId? modifierId,
    String? subjectCardId,
    List<CardMutationRecord> cardMutations = const [],
    List<String> removedCardIds = const [],
    PlayingCard? discardedCard,
    int? discardedHandIndex,
    int? scoreDelta,
    String? scoreBadgeText,
    int? limitDelta,
    int? extraDelta,
    int? overrideScore,
    bool? overrideBusted,
  }) {
    rt.emit(
      TriggerEvent(
        id: rt.nextEventId(),
        seatIndex: player.seatIndex,
        playerId: player.id,
        playerName: player.name,
        timing: timing,
        sourceName: sourceName,
        sourceSubtitle: sourceSubtitle,
        effects: effects,
        blessingId: blessingId,
        enchantment: enchantment,
        modifierId: modifierId,
        subjectCardId: subjectCardId,
        cardMutations: cardMutations,
        removedCardIds: removedCardIds,
        discardedCard: discardedCard,
        discardedHandIndex: discardedHandIndex,
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: player.seatIndex,
            playerId: player.id,
            scoreDelta: scoreDelta,
            scoreBadgeText: scoreBadgeText,
            limitDelta: limitDelta,
            extraDelta: extraDelta,
            snapshot: _snapshot(
              player,
              rt,
              overrideScore: overrideScore,
              overrideBusted: overrideBusted,
            ),
          ),
        ],
      ),
    );
  }

  static PlayerState addGold(PlayerState p, int delta, {String? reason}) {
    if (delta == 0) return p;
    if (delta > 0 && p.cannotGainGold) {
      return _appendLog(p, '孤注一掷生效：无法获得金块');
    }
    final nextGold = (p.gold + delta).clamp(0, 9999);
    var updated = p.copyWith(gold: nextGold);
    if (reason != null) {
      final sign = delta > 0 ? '+' : '';
      updated = _appendLog(updated, '$reason（金块 $sign$delta）');
    }
    return updated;
  }

  static ({
    PlayerState player,
    int hpRecovered,
    int pointsGained,
    int overflowGoldRequested,
    int overflowGoldGained,
    bool goldBlockedByGuZhu,
  })
  healHpDetailed(
    PlayerState p,
    int amount,
    GameBalanceConfig config, {
    String? reason,
  }) {
    if (amount <= 0) {
      return (
        player: p,
        hpRecovered: 0,
        pointsGained: 0,
        overflowGoldRequested: 0,
        overflowGoldGained: 0,
        goldBlockedByGuZhu: false,
      );
    }

    if (!config.isPointsFormat) {
      final nextHp = (p.hp + amount).clamp(0, config.maxHp);
      final hpRecovered = nextHp - p.hp;
      var updated = p.copyWith(hp: nextHp);
      if (reason != null) {
        updated = _appendLog(updated, '$reason（恢复 $amount 萝卜点）');
      }
      return (
        player: updated,
        hpRecovered: hpRecovered,
        pointsGained: 0,
        overflowGoldRequested: 0,
        overflowGoldGained: 0,
        goldBlockedByGuZhu: false,
      );
    }

    final int maxPoints = max<int>(0, config.pointsHealMaxCarrotPerTrigger);
    final int pointsGained = min<int>(amount, maxPoints);
    final int overflowUnits = max<int>(0, amount - pointsGained);
    final int overflowGoldRequested =
        overflowUnits * max<int>(0, config.pointsHealOverflowGoldPerUnit);

    var updated = p.copyWith(
      carrotPoints: p.carrotPoints + pointsGained,
      roundBonusCarrotPoints: p.roundBonusCarrotPoints + pointsGained,
    );
    if (reason != null && pointsGained > 0) {
      updated = _appendLog(updated, '$reason（萝卜积分 +$pointsGained）');
    }

    int overflowGoldGained = 0;
    bool goldBlockedByGuZhu = false;
    if (overflowGoldRequested > 0) {
      final goldBefore = updated.gold;
      goldBlockedByGuZhu = updated.cannotGainGold;
      final goldReason = reason != null ? '$reason·溢出折算' : '回血溢出折算';
      updated = addGold(updated, overflowGoldRequested, reason: goldReason);
      overflowGoldGained = updated.gold - goldBefore;
    }

    return (
      player: updated,
      hpRecovered: 0,
      pointsGained: pointsGained,
      overflowGoldRequested: overflowGoldRequested,
      overflowGoldGained: overflowGoldGained,
      goldBlockedByGuZhu: goldBlockedByGuZhu,
    );
  }

  static PlayerState healHp(
    PlayerState p,
    int amount,
    GameBalanceConfig config, {
    String? reason,
  }) {
    return healHpDetailed(p, amount, config, reason: reason).player;
  }

  static PlayerState _appendLog(PlayerState p, String entry) {
    return p.copyWith(roundLogs: [...p.roundLogs, entry]);
  }

  /// Replaces a card by id across permanentDeck, drawPile, and optionally hand.
  static PlayerState _mutateCardById(
    PlayerState p,
    String cardId,
    PlayingCard Function(PlayingCard) transform, {
    bool mutateHand = true,
  }) {
    final nextDeck = [
      for (final c in p.permanentDeck) c.id == cardId ? transform(c) : c,
    ];
    final nextHand = mutateHand
        ? [for (final c in p.hand) c.id == cardId ? transform(c) : c]
        : p.hand;
    final nextDrawPile = [
      for (final c in p.drawPile) c.id == cardId ? transform(c) : c,
    ];
    return p.copyWith(
      permanentDeck: nextDeck,
      hand: nextHand,
      drawPile: nextDrawPile,
    );
  }

  static List<CardMutationRecord> _diffHandMutations(
    List<PlayingCard> before,
    List<PlayingCard> after,
  ) {
    final beforeById = {for (final c in before) c.id: c};
    final out = <CardMutationRecord>[];
    for (final a in after) {
      final b = beforeById[a.id];
      if (b != null &&
          (b.suit != a.suit ||
              b.rank != a.rank ||
              b.numberValueOverride != a.numberValueOverride ||
              b.enchantment != a.enchantment ||
              b.emberTier != a.emberTier)) {
        out.add(CardMutationRecord(before: b, after: a));
      }
    }
    return out;
  }

  /// Grants a card to [p] (permanent or temporary into drawPile) and triggers
  /// onCardGained blessings: 扩军, 新兵训练, 汇聚.
  static PlayerState gainCard(
    PlayerState p,
    PlayingCard card,
    BlessingRuntime rt, {
    bool intoDrawPileOnly = false,
    bool isCopyFromKuoJun = false,
    TriggerTiming eventTiming = TriggerTiming.drawEffect,
    bool emitEvents = false,
    int? overrideScore,
  }) {
    var cur = p;

    if (intoDrawPileOnly) {
      final nextPile = [...cur.drawPile, card]..shuffle(rt.rng);
      cur = cur.copyWith(drawPile: nextPile);
    } else {
      cur = cur.copyWith(permanentDeck: [...cur.permanentDeck, card]);
    }

    // 新兵训练：每当你获得 1 张牌，有 50% 概率使点数上限 +1
    if (cur.hasBlessing(BlessingId.xinBingXunLian)) {
      if (rt.rng.nextBool()) {
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 1);
        cur = _appendLog(cur, '新兵训练触发：永久点数上限 +1');
        if (emitEvents) {
          _emitPlayerEvent(
            rt: rt,
            player: cur,
            timing: eventTiming,
            sourceName: '新兵训练',
            sourceSubtitle: '巫术祝福效果触发',
            blessingId: BlessingId.xinBingXunLian,
            effects: const [
              TriggerEffectItem(
                icon: TriggerEffectIcon.limitUp,
                label: '永久点数上限 +1',
              ),
            ],
            limitDelta: 1,
            overrideScore: overrideScore,
          );
        }
      }
    }

    // 汇聚：每当你获得该花色的牌，点数上限 +1，巫术金块 +1
    final huiJu = cur.getBlessing(BlessingId.huiJu);
    if (huiJu?.chosenSuit != null && card.matchesSuit(huiJu!.chosenSuit!)) {
      final prevGold = cur.gold;
      cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 1);
      cur = addGold(cur, 1, reason: '汇聚触发：永久上限 +1');
      if (emitEvents) {
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: eventTiming,
          sourceName: '“汇聚”',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.huiJu,
          effects: [
            const TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '永久点数上限 +1',
            ),
            if (cur.gold > prevGold)
              const TriggerEffectItem(
                icon: TriggerEffectIcon.gold,
                label: '巫术金块 +1',
              ),
          ],
          limitDelta: 1,
          overrideScore: overrideScore,
        );
      }
    }

    // 扩军：每当你获得 1 张卡牌，额外获得 1 张它的复制品（不递归复制自己生成的复制品）
    // 若原牌带有附术·火种，复制品剥离火种变为白板。
    if (!isCopyFromKuoJun && cur.hasBlessing(BlessingId.kuoJun)) {
      final strippedEmber = card.isEmber;
      final duplicate = strippedEmber
          ? card.copyWith(id: rt.nextCardId(), clearEnchantment: true)
          : card.copyWith(id: rt.nextCardId());
      cur = _appendLog(
        cur,
        strippedEmber
            ? '扩军触发：复制 ${card.displayLabel}（已剥离附术·火种）'
            : '扩军触发：复制 ${card.displayLabel}',
      );
      if (emitEvents) {
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: eventTiming,
          sourceName: '扩军',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.kuoJun,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.card,
              label: strippedEmber
                  ? '复制 ${card.suit.symbol}${card.displayLabel}（剥离火种）'
                  : '复制 ${card.suit.symbol}${card.displayLabel}',
            ),
          ],
          overrideScore: overrideScore,
        );
      }
      cur = gainCard(
        cur,
        duplicate,
        rt,
        intoDrawPileOnly: intoDrawPileOnly,
        isCopyFromKuoJun: true,
        eventTiming: eventTiming,
        emitEvents: emitEvents,
        overrideScore: overrideScore,
      );
    }

    return cur;
  }

  // =========================================================================
  // HOOK 1: ON OBTAIN BLESSING
  // =========================================================================
  static PlayerState onObtainBlessing(
    PlayerState p,
    BlessingId id,
    BlessingRuntime rt, {
    CardSuit? chosenSuit,
  }) {
    var cur = p;
    final def = BlessingCatalog.byId(id);

    if (def.requiresSuitChoice && chosenSuit == null) {
      final owned = OwnedBlessing(id: id);
      final interaction = PendingInteraction(
        id: rt.nextInteractionId(),
        kind: PendingInteractionKind.chooseBlessingSuit,
        title: '为「${def.name}」选择花色',
        subtitle: def.description,
        blessingId: id,
      );
      return cur.copyWith(
        blessings: [...cur.blessings, owned],
        pendingInteractions: [...cur.pendingInteractions, interaction],
      );
    }

    final alreadyAdded = cur.hasBlessing(id);
    final nextBlessings = alreadyAdded
        ? [
            for (final b in cur.blessings)
              b.id == id ? b.copyWith(chosenSuit: chosenSuit) : b,
          ]
        : [...cur.blessings, OwnedBlessing(id: id, chosenSuit: chosenSuit)];
    cur = cur.copyWith(blessings: nextBlessings);

    switch (id) {
      case BlessingId.jiDan:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus - 5);
        break;
      case BlessingId.cuYong:
        cur = cur.copyWith(permanentExtraPoints: cur.permanentExtraPoints + 2);
        break;
      case BlessingId.shiFuZhe:
        cur = _triggerShiFuZhe(cur, rt);
        break;
      case BlessingId.geLiYa:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 5);
        break;
      case BlessingId.meiGuiHuiYing:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 3);
        break;
      case BlessingId.xuZhangShengShi:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 25);
        break;
      case BlessingId.shouXun:
        final nonFaces = cur.permanentDeck.where((c) => !c.isFaceCard).toList()
          ..shuffle(rt.rng);
        final toRemove = nonFaces.take(2).map((c) => c.id).toSet();
        cur = cur.copyWith(
          permanentDeck: cur.permanentDeck
              .where((c) => !toRemove.contains(c.id))
              .toList(),
        );
        cur = _appendLog(cur, '授勋：删除了 ${toRemove.length} 张非肖像牌');
        break;
      case BlessingId.zhongWangZhiLi:
        for (int i = 0; i < 2; i++) {
          final card = rt.createRandomCard(
            rank: rt.randomFaceRank(),
            enchantment: rt.randomEnchantment(),
          );
          cur = gainCard(cur, card, rt);
        }
        cur = _appendLog(cur, '众王之礼：获得 2 张随机附术肖像牌');
        break;
      case BlessingId.qiDeYinLi:
        cur = _triggerQiDeYinLi(cur);
        break;
      case BlessingId.kuoJun:
        final ace = rt.createRandomCard(
          rank: CardRank.ace,
          enchantment: CardEnchantment.retrospect,
        );
        cur = gainCard(cur, ace, rt, isCopyFromKuoJun: true);
        cur = _appendLog(cur, '扩军：获得 1 张带回溯的 A');
        break;
      case BlessingId.xinBingXunLian:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus - 4);
        break;
      case BlessingId.jingYingHua:
        if (cur.permanentDeck.length >= 12) {
          final shuffled = [...cur.permanentDeck]..shuffle(rt.rng);
          final toRemove = shuffled.take(3).map((c) => c.id).toSet();
          cur = cur.copyWith(
            permanentDeck: cur.permanentDeck
                .where((c) => !toRemove.contains(c.id))
                .toList(),
          );
          for (int i = 0; i < 3; i++) {
            cur = gainCard(
              cur,
              rt.createRandomCard(
                rank: CardRank.ace,
                enchantment: rt.randomEnchantment(),
              ),
              rt,
            );
          }
          cur = _appendLog(cur, '精英化：删除 3 张牌并获得 3 张附术 A');
        }
        break;
      case BlessingId.bianXing:
        if (chosenSuit != null) {
          cur = _triggerBianXing(cur, chosenSuit, rt);
        }
        break;
      case BlessingId.rongQiKuoZhang:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 4);
        break;
      case BlessingId.shuZhiPengZhang:
        cur = cur.copyWith(permanentExtraPoints: cur.permanentExtraPoints + 3);
        break;
      case BlessingId.yongXuZhiPiao:
        cur = _triggerYongXuZhiPiao(cur, rt);
        break;
      case BlessingId.mingJie:
        cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 3);
        break;
      case BlessingId.guZhuYiZhi:
        cur = cur.copyWith(
          permanentLimitBonus: cur.permanentLimitBonus + 6,
          permanentExtraPoints: cur.permanentExtraPoints + 6,
        );
        break;
      default:
        break;
    }

    return cur;
  }

  // =========================================================================
  // HOOK 2: ON ROUND START (runs across all players so 玫瑰回应 can affect opponents)
  // =========================================================================
  static List<PlayerState> onRoundStartAll(
    List<PlayerState> players,
    BlessingRuntime rt,
  ) {
    final result = [...players];

    // Pass 1: 玫瑰回应 copies owner's largest number card into every OTHER alive player's deck & drawPile.
    for (int i = 0; i < result.length; i++) {
      final owner = result[i];
      if (!owner.isAlive || !owner.hasBlessing(BlessingId.meiGuiHuiYing)) {
        continue;
      }
      final numberCards = owner.permanentDeck
          .where((c) => c.isNumberCard)
          .toList();
      if (numberCards.isEmpty) continue;
      numberCards.sort((a, b) => b.effectiveValue.compareTo(a.effectiveValue));
      final largest = numberCards.first;

      for (int j = 0; j < result.length; j++) {
        if (j == i || !result[j].isAlive) continue;
        final copy = largest.isEmber
            ? largest.copyWith(
                id: rt.nextCardId(),
                isTemporary: false,
                clearEnchantment: true,
              )
            : largest.copyWith(id: rt.nextCardId(), isTemporary: false);
        var target = gainCard(result[j], copy, rt);
        final nextPile = [...target.drawPile, copy]..shuffle(rt.rng);
        target = target.copyWith(drawPile: nextPile);
        target = _appendLog(
          target,
          '${owner.name}的玫瑰回应塞入了一张 ${copy.displayLabel}',
        );
        result[j] = target;
      }

      _emitPlayerEvent(
        rt: rt,
        player: owner,
        timing: TriggerTiming.roundStart,
        sourceName: '玫瑰回应',
        sourceSubtitle: '轮次开始祝福触发',
        blessingId: BlessingId.meiGuiHuiYing,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '向所有对手牌库塞入 ${largest.suit.symbol}${largest.displayLabel}',
          ),
        ],
      );
    }

    // Pass 2: Individual round-start blessings.
    for (int i = 0; i < result.length; i++) {
      var p = result[i];
      if (!p.isAlive) continue;

      // 不义之财：每轮开始获得 9 巫术金块
      if (p.hasBlessing(BlessingId.buYiZhiCai)) {
        final prevGold = p.gold;
        p = addGold(p, 9, reason: '不义之财');
        final gained = p.gold - prevGold;
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.roundStart,
          sourceName: '不义之财',
          sourceSubtitle: '轮次开始祝福触发',
          blessingId: BlessingId.buYiZhiCai,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: gained > 0 ? '巫术金块 +$gained' : '孤注一掷生效：无法获得金块',
            ),
          ],
        );
      }

      // 授勋：若牌库只有肖像牌，每有 1 张本轮额外点数 +1
      if (p.hasBlessing(BlessingId.shouXun) &&
          p.permanentDeck.isNotEmpty &&
          p.permanentDeck.every((c) => c.isFaceCard)) {
        final bonus = p.permanentDeck.length;
        p = p.copyWith(roundExtraPoints: p.roundExtraPoints + bonus);
        p = _appendLog(p, '授勋触发：本轮额外点数 +$bonus');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.roundStart,
          sourceName: '授勋',
          sourceSubtitle: '轮次开始祝福触发',
          blessingId: BlessingId.shouXun,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +$bonus',
            ),
          ],
          extraDelta: bonus,
        );
      }

      // 兵源完备：牌库每有 5 张牌，本轮点数上限 +2
      if (p.hasBlessing(BlessingId.bingYuanWanBei)) {
        final stacks = p.permanentDeck.length ~/ 5;
        if (stacks > 0) {
          final bonus = stacks * 2;
          p = p.copyWith(roundLimitBonus: p.roundLimitBonus + bonus);
          p = _appendLog(p, '兵源完备：本轮上限 +$bonus');
          _emitPlayerEvent(
            rt: rt,
            player: p,
            timing: TriggerTiming.roundStart,
            sourceName: '兵源完备',
            sourceSubtitle: '轮次开始祝福触发',
            blessingId: BlessingId.bingYuanWanBei,
            effects: [
              TriggerEffectItem(
                icon: TriggerEffectIcon.limitUp,
                label: '本轮点数上限 +$bonus',
              ),
            ],
            limitDelta: bonus,
          );
        }
      }

      // “同化”：若牌库所有牌花色相同，本轮额外点数 +8
      if (p.hasBlessing(BlessingId.tongHua) &&
          ScoreCalculator.isAllSameSuit(p.permanentDeck)) {
        p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 8);
        p = _appendLog(p, '同化触发：本轮额外点数 +8');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.roundStart,
          sourceName: '“同化”',
          sourceSubtitle: '轮次开始祝福触发',
          blessingId: BlessingId.tongHua,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +8',
            ),
          ],
          extraDelta: 8,
        );
      }

      // “分支”：牌库中每有 2 张该花色的牌，本轮上限 +1、本轮额外点数 +1
      final fenZhi = p.getBlessing(BlessingId.fenZhi);
      if (fenZhi?.chosenSuit != null) {
        final count = p.permanentDeck
            .where((c) => c.matchesSuit(fenZhi!.chosenSuit!))
            .length;
        final stacks = count ~/ 2;
        if (stacks > 0) {
          p = p.copyWith(
            roundLimitBonus: p.roundLimitBonus + stacks,
            roundExtraPoints: p.roundExtraPoints + stacks,
          );
          p = _appendLog(p, '分支触发：上限 +$stacks、额外点数 +$stacks');
          _emitPlayerEvent(
            rt: rt,
            player: p,
            timing: TriggerTiming.roundStart,
            sourceName: '“分支”',
            sourceSubtitle: '轮次开始祝福触发',
            blessingId: BlessingId.fenZhi,
            effects: [
              TriggerEffectItem(
                icon: TriggerEffectIcon.limitUp,
                label: '本轮点数上限 +$stacks',
              ),
              TriggerEffectItem(
                icon: TriggerEffectIcon.extraUp,
                label: '本轮额外点数 +$stacks',
              ),
            ],
            limitDelta: stacks,
            extraDelta: stacks,
          );
        }
      }

      result[i] = p;
    }

    return result;
  }

  /// Applies round-start effects for the active [RoundModifierId] (after
  /// [onRoundStartAll] and before anti-bury ember shuffling):
  /// - [RoundModifierId.emberAirdrop]: locks current leader (top-3 tier-2 drop
  ///   or promote to tier-3 + top-3), upgrades other existing embers (+1 tier,
  ///   max 3), and fills alive non-carriers with tier-2 embers up to
  ///   `min(emberAirdropMaxGlobalEmbers, aliveCount)`.
  /// - [RoundModifierId.highPressureTable]: reduces all alive players' round limit by -3.
  /// - [RoundModifierId.enchantmentCarnival]: grants 1 random basic enchantment
  ///   (excluding ember) to an unenchanted card for each alive player.
  static List<PlayerState> onRoundStartModifier({
    required List<PlayerState> players,
    required int startingPlayerIndex,
    required RoundModifierId? modifier,
    required BlessingRuntime rt,
  }) {
    if (modifier == null) return players;

    final result = [...players];
    final anchor = result[startingPlayerIndex.clamp(0, result.length - 1)];

    switch (modifier) {
      case RoundModifierId.emberAirdrop:
        final aliveCount = result.where((p) => p.isAlive).length;
        final tempCap = min(rt.config.emberAirdropMaxGlobalEmbers, aliveCount);
        final leaderTopWindow = rt.config.emberAirdropLeaderTopWindow;
        final leaderIdx = EmberRules.pickLeaderSeatIndex(
          players: result,
          config: rt.config,
          rng: rt.rng,
        );

        String? leaderActionLabel;
        // Step 1: Blue-shell lock on the current leader.
        if (leaderIdx != null) {
          var leader = result[leaderIdx];
          final leaderEmberIds = EmberRules.playerEmberIds(leader);
          if (leaderEmberIds.isNotEmpty) {
            bool upgradedToThree = false;
            for (final cardId in leaderEmberIds) {
              PlayingCard? currentCard;
              for (final c in leader.permanentDeck) {
                if (c.id == cardId) {
                  currentCard = c;
                  break;
                }
              }
              currentCard ??= leader.drawPile
                  .where((c) => c.id == cardId)
                  .cast<PlayingCard?>()
                  .firstOrNull;
              final curTier = currentCard?.resolvedEmberTier ?? 1;
              if (curTier < 3) {
                leader = EmberRules.applyEmberToCard(leader, cardId, 3);
                upgradedToThree = true;
              }
            }
            final promotedPile = EmberRules.applyAntiBuryShuffle(
              leader.drawPile,
              rt.rng,
              topWindow: leaderTopWindow,
            );
            if (!identical(promotedPile, leader.drawPile)) {
              leader = leader.copyWith(drawPile: promotedPile);
            }
            leader = _appendLog(
              leader,
              upgradedToThree
                  ? '异变·火种空投（领跑者锁定）：已有火种升至 3 阶并提至前 $leaderTopWindow 张'
                  : '异变·火种空投（领跑者锁定）：3 阶火种提至前 $leaderTopWindow 张',
            );
            result[leaderIdx] = leader;
            leaderActionLabel = upgradedToThree
                ? '锁定领跑者 ${leader.name}：火种升至 3 阶并提至前 $leaderTopWindow 张'
                : '锁定领跑者 ${leader.name}：3 阶火种提至前 $leaderTopWindow 张';
          } else if (EmberRules.globalEmberCount(result) < tempCap &&
              leader.permanentDeck.any((c) => c.enchantment == null)) {
            final cardId = _pickEmberAirdropCardId(
              leader,
              rt.rng,
              topWindow: leaderTopWindow,
            );
            if (cardId != null) {
              leader = EmberRules.applyEmberToCard(leader, cardId, 2);
              final promotedPile = EmberRules.applyAntiBuryShuffle(
                leader.drawPile,
                rt.rng,
                topWindow: leaderTopWindow,
              );
              if (!identical(promotedPile, leader.drawPile)) {
                leader = leader.copyWith(drawPile: promotedPile);
              }
              leader = _appendLog(
                leader,
                '异变·火种空投（领跑者锁定）：前 $leaderTopWindow 张空投 2 阶附术·火种',
              );
              result[leaderIdx] = leader;
              leaderActionLabel =
                  '锁定领跑者 ${leader.name}：前 $leaderTopWindow 张空投 2 阶火种';
            }
          }
        }

        // Step 2: Upgrade existing embers on remaining alive seats (+1 tier, max 3).
        final upgradedNames = <String>[];
        for (int i = 0; i < result.length; i++) {
          if (i == leaderIdx) continue;
          var p = result[i];
          if (!p.isAlive) continue;
          final emberIds = EmberRules.playerEmberIds(p);
          if (emberIds.isEmpty) continue;
          bool upgradedAny = false;
          for (final cardId in emberIds) {
            PlayingCard? currentCard;
            for (final c in p.permanentDeck) {
              if (c.id == cardId) {
                currentCard = c;
                break;
              }
            }
            currentCard ??= p.drawPile
                .where((c) => c.id == cardId)
                .cast<PlayingCard?>()
                .firstOrNull;
            final curTier = currentCard?.resolvedEmberTier ?? 1;
            final nextTier = min(3, curTier + 1);
            if (nextTier > curTier) {
              p = EmberRules.applyEmberToCard(p, cardId, nextTier);
              p = _appendLog(p, '异变·火种空投：已有火种升至 $nextTier 阶');
              upgradedAny = true;
            }
          }
          if (upgradedAny) {
            upgradedNames.add(p.name);
          }
          result[i] = p;
        }

        // Step 3: Fill remaining alive non-carriers up to tempCap with tier-2 embers (top 6).
        final airdroppedNames = <String>[];
        while (EmberRules.globalEmberCount(result) < tempCap) {
          final eligibleIndices = <int>[];
          for (int i = 0; i < result.length; i++) {
            final p = result[i];
            if (!p.isAlive) continue;
            if (EmberRules.playerEmberCount(p) >= rt.config.maxPlayerEmbers) {
              continue;
            }
            if (!p.permanentDeck.any((c) => c.enchantment == null)) continue;
            eligibleIndices.add(i);
          }
          if (eligibleIndices.isEmpty) break;

          final targetIdx =
              eligibleIndices[rt.rng.nextInt(eligibleIndices.length)];
          final target = result[targetIdx];
          final cardId = _pickEmberAirdropCardId(
            target,
            rt.rng,
            topWindow: rt.config.emberShuffleTopWindow,
          );
          if (cardId == null) break;

          result[targetIdx] = _appendLog(
            EmberRules.applyEmberToCard(target, cardId, 2),
            '异变·火种空投：牌库空投 2 阶附术·火种',
          );
          airdroppedNames.add(target.name);
        }

        final effects = <TriggerEffectItem>[
          if (leaderActionLabel != null)
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: leaderActionLabel,
            ),
          if (upgradedNames.isNotEmpty)
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '已有火种升阶（${upgradedNames.join('、')}）',
            ),
          if (airdroppedNames.isNotEmpty)
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '空投 2 阶火种至 ${airdroppedNames.join('、')}',
            ),
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label:
                '本轮传/拆火种额外 +2 金、+${rt.config.emberAirdropExtraPointsBonus} 额外点数',
          ),
        ];
        rt.emit(
          TriggerEvent(
            id: rt.nextEventId(),
            seatIndex: anchor.seatIndex,
            playerId: anchor.id,
            playerName: anchor.name,
            timing: TriggerTiming.roundStart,
            sourceName: '火种空投',
            sourceSubtitle: '牌局异变生效',
            enchantment: CardEnchantment.ember,
            modifierId: RoundModifierId.emberAirdrop,
            effects: effects,
          ),
        );
        return result;

      case RoundModifierId.highPressureTable:
        final multiDeltas = <TriggerSeatDelta>[];
        for (int i = 0; i < result.length; i++) {
          var p = result[i];
          if (!p.isAlive) continue;
          p = p.copyWith(roundLimitBonus: p.roundLimitBonus - 3);
          p = _appendLog(p, '异变·高压牌桌：本轮点数上限 -3');
          result[i] = p;
          multiDeltas.add(
            TriggerSeatDelta(
              seatIndex: p.seatIndex,
              playerId: p.id,
              limitDelta: -3,
              snapshot: _snapshot(p, rt),
            ),
          );
        }
        rt.emit(
          TriggerEvent(
            id: rt.nextEventId(),
            seatIndex: anchor.seatIndex,
            playerId: anchor.id,
            playerName: anchor.name,
            timing: TriggerTiming.roundStart,
            sourceName: '高压牌桌',
            sourceSubtitle: '牌局异变生效',
            modifierId: RoundModifierId.highPressureTable,
            effects: const [
              TriggerEffectItem(
                icon: TriggerEffectIcon.limitDown,
                label: '全员本轮点数上限 -3',
              ),
              TriggerEffectItem(
                icon: TriggerEffectIcon.gold,
                label: '未爆且基础点数 ≥ 上限 -3 得 +4 金',
              ),
            ],
            seatDeltas: multiDeltas,
          ),
        );
        return result;

      case RoundModifierId.enchantmentCarnival:
        int grantedCount = 0;
        for (int i = 0; i < result.length; i++) {
          var p = result[i];
          if (!p.isAlive) continue;
          final permIds = p.permanentDeck.map((c) => c.id).toSet();
          final drawCandidates = p.drawPile
              .where(
                (c) =>
                    c.enchantment == null &&
                    !c.isTemporary &&
                    permIds.contains(c.id),
              )
              .toList(growable: false);
          final pool = drawCandidates.isNotEmpty
              ? drawCandidates
              : p.permanentDeck
                    .where((c) => c.enchantment == null)
                    .toList(growable: false);
          if (pool.isEmpty) continue;
          final picked = pool[rt.rng.nextInt(pool.length)];
          final ench = rt.randomEnchantment();
          p = _mutateCardById(
            p,
            picked.id,
            (c) => c.copyWith(enchantment: ench),
            mutateHand: false,
          );
          p = _appendLog(
            p,
            '异变·附术狂欢：${picked.suit.symbol}${picked.displayLabel} 获得附术·${ench.label}',
          );
          result[i] = p;
          grantedCount++;
        }
        rt.emit(
          TriggerEvent(
            id: rt.nextEventId(),
            seatIndex: anchor.seatIndex,
            playerId: anchor.id,
            playerName: anchor.name,
            timing: TriggerTiming.roundStart,
            sourceName: '附术狂欢',
            sourceSubtitle: '牌局异变生效',
            modifierId: RoundModifierId.enchantmentCarnival,
            effects: [
              if (grantedCount > 0)
                TriggerEffectItem(
                  icon: TriggerEffectIcon.enchant,
                  label: '为 $grantedCount 名玩家各赋予 1 张随机基础附术牌',
                ),
              const TriggerEffectItem(
                icon: TriggerEffectIcon.extraUp,
                label: '本轮每抽到并保留附术牌额外 +3',
              ),
            ],
          ),
        );
        return result;

      case RoundModifierId.blindBoxTable:
      case RoundModifierId.goldTide:
      case RoundModifierId.thinDeckSprint:
      case RoundModifierId.onTheLine:
      case RoundModifierId.spadeAssassin:
      case RoundModifierId.nightMarket:
        return result;
    }
  }

  /// Picks an unenchanted card ID for 《火种空投》:
  /// 1) Random unenchanted card within `drawPile[0..topWindow-1]`
  /// 2) Random unenchanted card within `drawPile[topWindow..]`
  /// 3) Random unenchanted card within `permanentDeck`
  static String? _pickEmberAirdropCardId(
    PlayerState target,
    Random rng, {
    required int topWindow,
  }) {
    final permIds = target.permanentDeck.map((c) => c.id).toSet();
    final windowEnd = min(topWindow, target.drawPile.length);
    final tier1 = <PlayingCard>[
      for (int i = 0; i < windowEnd; i++)
        if (target.drawPile[i].enchantment == null &&
            !target.drawPile[i].isTemporary &&
            permIds.contains(target.drawPile[i].id))
          target.drawPile[i],
    ];
    if (tier1.isNotEmpty) {
      return tier1[rng.nextInt(tier1.length)].id;
    }

    final tier2 = <PlayingCard>[
      for (int i = windowEnd; i < target.drawPile.length; i++)
        if (target.drawPile[i].enchantment == null &&
            !target.drawPile[i].isTemporary &&
            permIds.contains(target.drawPile[i].id))
          target.drawPile[i],
    ];
    if (tier2.isNotEmpty) {
      return tier2[rng.nextInt(tier2.length)].id;
    }

    final tier3 = target.permanentDeck
        .where((c) => c.enchantment == null)
        .toList(growable: false);
    if (tier3.isNotEmpty) {
      return tier3[rng.nextInt(tier3.length)].id;
    }
    return null;
  }

  static PlayerState _applyGoldTideIfEligible(
    PlayerState p,
    BlessingRuntime rt, {
    required bool isActiveDraw,
  }) {
    if (rt.activeRoundModifier != RoundModifierId.goldTide || !isActiveDraw) {
      return p;
    }
    final cap = rt.config.goldTideMaxGoldPerRound;
    if (p.goldTideGoldThisRound >= cap) return p;

    final prevGold = p.gold;
    var cur = addGold(p, 1, reason: '异变·黄金潮汐');
    final gained = cur.gold - prevGold;
    cur = cur.copyWith(goldTideGoldThisRound: cur.goldTideGoldThisRound + 1);
    _emitPlayerEvent(
      rt: rt,
      player: cur,
      timing: TriggerTiming.drawEffect,
      sourceName: '黄金潮汐',
      sourceSubtitle: '牌局异变效果触发',
      modifierId: RoundModifierId.goldTide,
      effects: [
        TriggerEffectItem(
          icon: TriggerEffectIcon.gold,
          label: gained > 0
              ? '巫术金块 +$gained（${cur.goldTideGoldThisRound}/$cap）'
              : '孤注一掷生效：无法获得金块',
        ),
      ],
      overrideBusted: false,
    );
    return cur;
  }

  static PlayerState _applyEnchantmentCarnivalKeepIfEligible(
    PlayerState p,
    BlessingRuntime rt, {
    required CardEnchantment? rawEnchantment,
  }) {
    if (rt.activeRoundModifier != RoundModifierId.enchantmentCarnival ||
        rawEnchantment == null) {
      return p;
    }
    var cur = p.copyWith(roundExtraPoints: p.roundExtraPoints + 3);
    cur = _appendLog(cur, '异变·附术狂欢：保留附术牌，本轮额外点数 +3');
    _emitPlayerEvent(
      rt: rt,
      player: cur,
      timing: TriggerTiming.drawEffect,
      sourceName: '附术狂欢',
      sourceSubtitle: '牌局异变效果触发',
      modifierId: RoundModifierId.enchantmentCarnival,
      effects: const [
        TriggerEffectItem(
          icon: TriggerEffectIcon.extraUp,
          label: '保留附术牌：本轮额外点数 +3',
        ),
      ],
      extraDelta: 3,
      overrideBusted: false,
    );
    return cur;
  }

  /// Emits the initial draw-flight preview event when a 回溯 card is drawn
  /// before the player decides whether to keep or discard it.
  static void emitRetrospectDrawPreview(
    PlayerState player,
    PlayingCard card,
    BlessingRuntime rt,
  ) {
    _emitPlayerEvent(
      rt: rt,
      player: player,
      timing: TriggerTiming.cardDraw,
      sourceName: '抽牌 ${card.suit.symbol}${card.displayLabel}',
      sourceSubtitle: '附术·回溯待决',
      enchantment: CardEnchantment.retrospect,
      effects: const [
        TriggerEffectItem(
          icon: TriggerEffectIcon.enchant,
          label: '可选择保留入手或本轮丢弃',
        ),
      ],
      overrideBusted: false,
    );
  }

  /// Emits the round-discard event when a player chooses to discard a 回溯 card.
  static void emitRetrospectDiscard(
    PlayerState player,
    PlayingCard card,
    BlessingRuntime rt,
  ) {
    _emitPlayerEvent(
      rt: rt,
      player: player,
      timing: TriggerTiming.drawEffect,
      sourceName: '附术·回溯',
      sourceSubtitle: '附术效果触发',
      enchantment: CardEnchantment.retrospect,
      discardedCard: card,
      effects: [
        TriggerEffectItem(
          icon: TriggerEffectIcon.card,
          label: '本轮丢弃 ${card.suit.symbol}${card.displayLabel}',
        ),
      ],
      overrideBusted: false,
    );
  }

  // =========================================================================
  // HOOK 3A: ON BEFORE DRAW (before removing any card from drawPile)
  // Place pre-draw interceptors / deck-selection effects here (e.g. 入伍检查).
  // =========================================================================
  static ({List<PlayerState> players, bool intercepted}) onBeforeDraw({
    required List<PlayerState> players,
    required int playerIndex,
    required BlessingRuntime rt,
  }) {
    final all = [...players];
    final p = all[playerIndex];

    // 入伍检查：若牌库有 ≥ 12 张牌（且当前剩余可抽 ≥ 3 张），查看 3 张选 1 张抽
    if (p.hasBlessing(BlessingId.ruWuJianCha) &&
        p.permanentDeck.length >= 12 &&
        p.drawPile.length >= 3) {
      final candidates = p.drawPile.take(3).toList();
      final interaction = PendingInteraction(
        id: rt.nextInteractionId(),
        kind: PendingInteractionKind.enlistmentInspect,
        title: '入伍检查：选择 1 张抽入手牌',
        subtitle: '从牌库顶 3 张中选择 1 张作为本回合抽到的牌，其余返回牌库。',
        cardCandidates: candidates,
      );
      all[playerIndex] = p.copyWith(
        pendingInteractions: [...p.pendingInteractions, interaction],
      );
      return (players: all, intercepted: true);
    }

    return (players: all, intercepted: false);
  }

  // =========================================================================
  // HOOK 3B: ON CARD REVEALED (drawn from drawPile, before entering hand/scoring)
  // Place reveal-time interceptors / pre-hand modifiers here (e.g. 附术·回溯).
  // =========================================================================
  static ({List<PlayerState> players, PlayingCard card, bool intercepted})
  onCardRevealed({
    required List<PlayerState> players,
    required int playerIndex,
    required PlayingCard drawnCard,
    required BlessingRuntime rt,
    bool isActiveDraw = false,
    RoundModifierId? activeRoundModifier,
  }) {
    final prevMod = rt.activeRoundModifier;
    if (activeRoundModifier != null) {
      rt.activeRoundModifier = activeRoundModifier;
    }
    try {
      final all = [...players];
      final p = all[playerIndex];

      // 回溯：抽出后暂不落座计分/不触发裁军，先发未落座抽牌预览并依次触发所有抽牌祝福，
      // 待全部动画播完后再由玩家确认保留落座或本轮丢弃。
      if (drawnCard.enchantment == CardEnchantment.retrospect) {
        final previousHand = p.hand;
        final previousLastCard = previousHand.isEmpty
            ? null
            : previousHand.last;
        emitRetrospectDrawPreview(p, drawnCard, rt);

        final blessingRes = _applyOnDrawBlessings(
          players: all,
          playerIndex: playerIndex,
          drawnCard: drawnCard,
          previousHand: previousHand,
          previousLastCard: previousLastCard,
          rt: rt,
          cardInHand: false,
        );
        final afterBlessings = blessingRes.players;
        final resolvedCard = blessingRes.card;
        // 《黄金潮汐》：回溯抽牌在揭示时结算 1 次（后续保留/丢弃不再重复计次）
        afterBlessings[playerIndex] = _applyGoldTideIfEligible(
          afterBlessings[playerIndex],
          rt,
          isActiveDraw: isActiveDraw,
        );
        final interaction = PendingInteraction(
          id: rt.nextInteractionId(),
          kind: PendingInteractionKind.retrospectDiscard,
          title: '附术·回溯',
          subtitle:
              '抽到了 ${resolvedCard.suit.symbol}${resolvedCard.displayLabel}，是否丢弃这张牌？',
          cardCandidates: [resolvedCard],
        );
        afterBlessings[playerIndex] = afterBlessings[playerIndex].copyWith(
          pendingInteractions: [
            ...afterBlessings[playerIndex].pendingInteractions,
            interaction,
          ],
        );
        return (players: afterBlessings, card: resolvedCard, intercepted: true);
      }

      return (players: all, card: drawnCard, intercepted: false);
    } finally {
      rt.activeRoundModifier = prevMod;
    }
  }

  /// Seats a previously revealed 「附术·回溯」 card into [playerIndex]'s hand
  /// after the player chooses to keep it. On-draw blessings already ran during
  /// [onCardRevealed], so only hand entry (scoring + 裁军), 《附术狂欢》保留加分,
  /// 「7的僭越」, 3-tier bust hooks, and 15-card hand-limit auto-stand run here.
  static List<PlayerState> completeRetrospectKeep({
    required List<PlayerState> players,
    required int playerIndex,
    required PlayingCard drawnCard,
    required BlessingRuntime rt,
    RoundModifierId? activeRoundModifier,
  }) {
    final prevMod = rt.activeRoundModifier;
    if (activeRoundModifier != null) {
      rt.activeRoundModifier = activeRoundModifier;
    }
    try {
      final all = [...players];
      var p = all[playerIndex];
      final previousHand = p.hand;
      final preDrawPoints = ScoreCalculator.evaluate(
        hand: previousHand,
        pointLimit: p.pointLimit(rt.config.defaultPointLimit),
        pointAdjustment: p.roundPointAdjustment,
        sevenTransgressionCount: p.sevenTransgressionCount,
        spadeBonusPerCard: _spadeBonus(rt),
      ).currentPoints;
      p = _enterHandAndEmitDraw(p, drawnCard, rt, drawSourceSubtitle: '回溯保留落座');
      p = _applyEnchantmentCarnivalKeepIfEligible(
        p,
        rt,
        rawEnchantment: drawnCard.enchantment,
      );
      p = _applyOnCardKeptBlessings(
        player: p,
        card: drawnCard,
        previousHand: previousHand,
        rt: rt,
      );
      p = _applySevenTransgressionIfEligible(
        player: p,
        drawnCard: drawnCard,
        previousHand: previousHand,
        preDrawPoints: preDrawPoints,
        rt: rt,
      );
      p = _evaluateBustHooks(p, rt, triggerCard: drawnCard);
      if (!p.busted &&
          !p.stood &&
          !p.hasBlessing(BlessingId.caiJun) &&
          p.hand.length >= rt.config.defaultHandLimit) {
        p = p.copyWith(stood: true);
        p = _appendLog(p, '达到手牌上限，自动停牌');
      }
      all[playerIndex] = p;
      return all;
    } finally {
      rt.activeRoundModifier = prevMod;
    }
  }

  /// Finalizes discarding a 「附术·回溯」 card: moves it to round discards,
  /// emits the retrospect discard event, and runs 3-tier bust hooks on the
  /// remaining hand (in case on-draw blessings such as 虚张声势 / 歌利亚 pushed
  /// the existing hand above the point limit).
  static List<PlayerState> completeRetrospectDiscard({
    required List<PlayerState> players,
    required int playerIndex,
    required PlayingCard discardedCard,
    required BlessingRuntime rt,
    RoundModifierId? activeRoundModifier,
  }) {
    final prevMod = rt.activeRoundModifier;
    if (activeRoundModifier != null) {
      rt.activeRoundModifier = activeRoundModifier;
    }
    try {
      final all = [...players];
      var p = all[playerIndex].copyWith(
        discardedThisRound: [
          ...all[playerIndex].discardedThisRound,
          discardedCard,
        ],
        roundLogs: [
          ...all[playerIndex].roundLogs,
          '回溯：丢弃了 ${discardedCard.suit.symbol}${discardedCard.displayLabel}',
        ],
      );
      emitRetrospectDiscard(p, discardedCard, rt);
      p = _evaluateBustHooks(p, rt);
      all[playerIndex] = p;
      return all;
    } finally {
      rt.activeRoundModifier = prevMod;
    }
  }

  // =========================================================================
  // HOOK 3C: ON CARD ENTERED HAND (after card enters hand & scores, before bust)
  // Returns updated players list because 「忌惮」 raises ALL players' round limit.
  // Sub-stages:
  //   1. _enterHandAndEmitDraw: add card to hand, apply 裁军, emit cardDraw delta
  //   2. _applyDrawEnchantments: one-shot draw enchantments (黄金 / 王国 / 火种)
  //   3. _applyOnDrawBlessings: all on-draw blessings
  //   3.2. Round modifier draw hooks (黄金潮汐 / 附术狂欢)
  //   3.5. _applySevenTransgressionIfEligible: 7的僭越
  //   4. _evaluateBustHooks: 3-tier bust evaluation (数值修正 -> 强制防爆 -> 爆牌落锁)
  //   4.5. EmberRules.resolveAfterBustCheck: post-bust ember reward/pass/defuse/explosion
  //   5. Hand-limit auto-stand (15 cards)
  // =========================================================================
  static List<PlayerState> onCardEnteredHand({
    required List<PlayerState> players,
    required int playerIndex,
    required PlayingCard drawnCard,
    required BlessingRuntime rt,
    bool isActiveDraw = false,
    RoundModifierId? activeRoundModifier,
    Set<int> pendingRevealDrawSeats = const {},
  }) {
    final prevMod = rt.activeRoundModifier;
    if (activeRoundModifier != null) {
      rt.activeRoundModifier = activeRoundModifier;
    }
    try {
      final all = [...players];
      var p = all[playerIndex];
      final previousHand = p.hand;
      final previousLastCard = previousHand.isEmpty ? null : previousHand.last;
      final preDrawPoints = ScoreCalculator.evaluate(
        hand: previousHand,
        pointLimit: p.pointLimit(rt.config.defaultPointLimit),
        pointAdjustment: p.roundPointAdjustment,
        sevenTransgressionCount: p.sevenTransgressionCount,
        spadeBonusPerCard: _spadeBonus(rt),
      ).currentPoints;
      final rawEnchantment = drawnCard.enchantment;
      final rawEmberTier = drawnCard.resolvedEmberTier;

      // Sub-stage 1: Enter hand, apply 裁军, emit cardDraw point delta
      p = _enterHandAndEmitDraw(p, drawnCard, rt);

      // Sub-stage 2: One-shot draw enchantments (黄金 / 王国 / 火种)
      final enchRes = _applyDrawEnchantments(p, drawnCard, rawEnchantment, rt);
      p = enchRes.player;
      final card = enchRes.card;

      // Sub-stage 3: On-draw blessings (may modify all players via 忌惮)
      all[playerIndex] = p;
      final blessingRes = _applyOnDrawBlessings(
        players: all,
        playerIndex: playerIndex,
        drawnCard: card,
        previousHand: previousHand,
        previousLastCard: previousLastCard,
        rt: rt,
      );
      var afterBlessings = blessingRes.players;
      final resolvedCard = blessingRes.card;
      p = afterBlessings[playerIndex];

      // Sub-stage 3.2: Round modifier draw hooks (黄金潮汐 / 附术狂欢) & shared kept-card blessings
      p = _applyGoldTideIfEligible(p, rt, isActiveDraw: isActiveDraw);
      p = _applyEnchantmentCarnivalKeepIfEligible(
        p,
        rt,
        rawEnchantment: rawEnchantment,
      );
      p = _applyOnCardKeptBlessings(
        player: p,
        card: resolvedCard,
        previousHand: previousHand,
        rt: rt,
      );

      // Sub-stage 3.5: 「7的僭越」 draw-time transgression (post-换血, pre-bust)
      p = _applySevenTransgressionIfEligible(
        player: p,
        drawnCard: resolvedCard,
        previousHand: previousHand,
        preDrawPoints: preDrawPoints,
        rt: rt,
      );

      // Sub-stage 4: 3-tier bust evaluation & irreversible bust lock
      p = _evaluateBustHooks(p, rt, triggerCard: resolvedCard);
      afterBlessings[playerIndex] = p;

      // Sub-stage 4.5: 「附术·火种」 post-bust resolution (non-bust reward+pass/defuse vs bust explosion)
      if (rawEnchantment == CardEnchantment.ember) {
        afterBlessings = EmberRules.resolveAfterBustCheck(
          players: afterBlessings,
          carrierIndex: playerIndex,
          emberTier: rawEmberTier,
          rt: rt,
          emberAirdropActive:
              rt.activeRoundModifier == RoundModifierId.emberAirdrop,
          pendingRevealDrawSeats: pendingRevealDrawSeats,
        );
        p = afterBlessings[playerIndex];
      }

      // Sub-stage 5: Hand limit cap (if reached 15 cards & not 裁军, auto-stand)
      if (!p.busted &&
          !p.stood &&
          !p.hasBlessing(BlessingId.caiJun) &&
          p.hand.length >= rt.config.defaultHandLimit) {
        p = p.copyWith(stood: true);
        p = _appendLog(p, '达到手牌上限，自动停牌');
      }

      afterBlessings[playerIndex] = p;
      return afterBlessings;
    } finally {
      rt.activeRoundModifier = prevMod;
    }
  }

  /// Sub-stage 1 of [onCardEnteredHand]: adds [drawnCard] to hand, enforces 「裁军」,
  /// and emits the initial `cardDraw` score delta event before draw blessings run.
  static PlayerState _enterHandAndEmitDraw(
    PlayerState player,
    PlayingCard drawnCard,
    BlessingRuntime rt, {
    String drawSourceSubtitle = '新抽手牌',
  }) {
    var p = player;
    final prevLimit = p.pointLimit(rt.config.defaultPointLimit);
    final spadeBonus = _spadeBonus(rt);
    final prevScore = ScoreCalculator.evaluate(
      hand: p.hand,
      pointLimit: prevLimit,
      pointAdjustment: p.roundPointAdjustment,
      sevenTransgressionCount: p.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonus,
    ).currentPoints;

    var nextHand = [...p.hand, drawnCard];
    var nextDiscarded = [...p.discardedThisRound];
    PlayingCard? caiJunDropped;
    if (p.hasBlessing(BlessingId.caiJun) && nextHand.length > 3) {
      caiJunDropped = nextHand.removeAt(0);
      nextDiscarded.add(caiJunDropped);
    }
    p = p.copyWith(hand: nextHand, discardedThisRound: nextDiscarded);

    final afterDrawScore = ScoreCalculator.evaluate(
      hand: p.hand,
      pointLimit: prevLimit,
      pointAdjustment: p.roundPointAdjustment,
      sevenTransgressionCount: p.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonus,
    ).currentPoints;
    final rawDrawDelta = afterDrawScore - prevScore;

    _emitPlayerEvent(
      rt: rt,
      player: p,
      timing: TriggerTiming.cardDraw,
      sourceName: '抽牌 ${drawnCard.suit.symbol}${drawnCard.displayLabel}',
      sourceSubtitle: drawSourceSubtitle,
      effects: [
        TriggerEffectItem(
          icon: rawDrawDelta >= 0
              ? TriggerEffectIcon.scoreUp
              : TriggerEffectIcon.scoreDown,
          label: rawDrawDelta >= 0
              ? '当前点数 +$rawDrawDelta'
              : '当前点数 $rawDrawDelta',
        ),
      ],
      scoreDelta: rawDrawDelta,
      overrideScore: afterDrawScore,
      overrideBusted: false,
    );

    if (caiJunDropped != null) {
      p = _appendLog(p, '裁军：丢弃第 1 张手牌 ${caiJunDropped.displayLabel}');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '裁军',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.caiJun,
        discardedCard: caiJunDropped,
        discardedHandIndex: 0,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label:
                '丢弃第 1 张手牌 ${caiJunDropped.suit.symbol}${caiJunDropped.displayLabel}',
          ),
        ],
        overrideBusted: false,
      );
    }

    return p;
  }

  /// Sub-stage 2 of [onCardEnteredHand]: resolves one-shot draw enchantments (黄金 / 王国).
  static ({PlayerState player, PlayingCard card}) _applyDrawEnchantments(
    PlayerState player,
    PlayingCard drawnCard,
    CardEnchantment? rawEnchantment,
    BlessingRuntime rt,
  ) {
    var p = player;
    var card = drawnCard;

    if (rawEnchantment == CardEnchantment.gold) {
      final prevGold = p.gold;
      p = addGold(p, 5, reason: '附术·黄金');
      card = card.copyWith(clearEnchantment: true);
      p = _mutateCardById(
        p,
        card.id,
        (c) => c.copyWith(clearEnchantment: true),
      );
      final gained = p.gold - prevGold;
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '附术·黄金',
        sourceSubtitle: '附术效果触发',
        enchantment: CardEnchantment.gold,
        subjectCardId: card.id,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: gained > 0 ? '巫术金块 +$gained' : '孤注一掷生效：无法获得金块',
          ),
        ],
        overrideBusted: false,
      );
    } else if (rawEnchantment == CardEnchantment.kingdom) {
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 3);
      p = _appendLog(p, '附术·王国：本轮上限 +3');
      card = card.copyWith(clearEnchantment: true);
      p = _mutateCardById(
        p,
        card.id,
        (c) => c.copyWith(clearEnchantment: true),
      );
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '附术·王国',
        sourceSubtitle: '附术效果触发',
        enchantment: CardEnchantment.kingdom,
        subjectCardId: card.id,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +3',
          ),
        ],
        limitDelta: 3,
        overrideBusted: false,
      );
    } else if (rawEnchantment == CardEnchantment.ember) {
      final tier = drawnCard.resolvedEmberTier;
      final penalty = EmberRules.limitPenaltyForTier(tier);
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus - penalty);
      p = _appendLog(p, '附术·火种（$tier 阶）：本轮上限 -$penalty');
      card = card.copyWith(clearEnchantment: true);
      p = _mutateCardById(
        p,
        card.id,
        (c) => c.copyWith(clearEnchantment: true),
      );
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '附术·火种',
        sourceSubtitle: '$tier 阶附术引燃',
        enchantment: CardEnchantment.ember,
        subjectCardId: card.id,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitDown,
            label: '$tier 阶火种消耗：本轮点数上限 -$penalty',
          ),
        ],
        limitDelta: -penalty,
        overrideBusted: false,
      );
    }

    return (player: p, card: card);
  }

  /// Sub-stage 3 of [onCardEnteredHand] (also reused by [onCardRevealed] for
  /// unseated 「附术·回溯」 draws): resolves all on-draw blessings in order.
  static ({List<PlayerState> players, PlayingCard card}) _applyOnDrawBlessings({
    required List<PlayerState> players,
    required int playerIndex,
    required PlayingCard drawnCard,
    required List<PlayingCard> previousHand,
    required PlayingCard? previousLastCard,
    required BlessingRuntime rt,
    bool cardInHand = true,
  }) {
    final all = [...players];
    var p = all[playerIndex];
    var card = drawnCard;

    // 1. “归一”：每轮首次抽到非选定花色的牌 -> 永久变为该花色（多彩牌与同色牌不消耗次数）
    final guiYi = p.getBlessing(BlessingId.guiYi);
    if (guiYi?.chosenSuit != null &&
        !p.guiYiUsedThisRound &&
        !card.matchesSuit(guiYi!.chosenSuit!)) {
      final chosenSuit = guiYi.chosenSuit!;
      final beforeCard = card;
      final handBefore = p.hand;
      final spadeBonus = _spadeBonus(rt);
      final limit = p.pointLimit(rt.config.defaultPointLimit);
      final beforeScore = cardInHand
          ? ScoreCalculator.evaluate(
              hand: p.hand,
              pointLimit: limit,
              pointAdjustment: p.roundPointAdjustment,
              sevenTransgressionCount: p.sevenTransgressionCount,
              spadeBonusPerCard: spadeBonus,
            ).currentPoints
          : 0;
      card = card.copyWith(suit: chosenSuit);
      p = _mutateCardById(
        p,
        card.id,
        (c) => c.copyWith(suit: chosenSuit),
        mutateHand: cardInHand,
      );
      p = p.copyWith(guiYiUsedThisRound: true);
      final afterScore = cardInHand
          ? ScoreCalculator.evaluate(
              hand: p.hand,
              pointLimit: limit,
              pointAdjustment: p.roundPointAdjustment,
              sevenTransgressionCount: p.sevenTransgressionCount,
              spadeBonusPerCard: spadeBonus,
            ).currentPoints
          : 0;
      final scoreDelta = cardInHand ? (afterScore - beforeScore) : 0;
      p = _appendLog(
        p,
        '“归一”：${beforeCard.suit.symbol}${beforeCard.displayLabel} 变为 ${card.suit.symbol}${card.displayLabel}',
      );
      final mutations = cardInHand
          ? _diffHandMutations(handBefore, p.hand)
          : [CardMutationRecord(before: beforeCard, after: card)];
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '“归一”',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.guiYi,
        cardMutations: mutations,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label:
                '${beforeCard.suit.symbol}${beforeCard.displayLabel} 变为 ${card.suit.symbol}${card.displayLabel}',
          ),
          if (scoreDelta != 0)
            TriggerEffectItem(
              icon: scoreDelta > 0
                  ? TriggerEffectIcon.scoreUp
                  : TriggerEffectIcon.scoreDown,
              label: scoreDelta > 0 ? '当前点数 +$scoreDelta' : '当前点数 $scoreDelta',
            ),
        ],
        scoreDelta: scoreDelta,
        overrideBusted: false,
      );
    }

    // 2. 册封：每轮首次抽到非肖像牌 -> 永久变为随机 J/Q/K（保留原花色与原附术，不额外贴附术）
    if (p.hasBlessing(BlessingId.ceFeng) &&
        !p.ceFengUsedThisRound &&
        !card.isFaceCard) {
      final beforeCard = card;
      final handBefore = p.hand;
      final spadeBonus = _spadeBonus(rt);
      final limit = p.pointLimit(rt.config.defaultPointLimit);
      final beforeScore = cardInHand
          ? ScoreCalculator.evaluate(
              hand: p.hand,
              pointLimit: limit,
              pointAdjustment: p.roundPointAdjustment,
              sevenTransgressionCount: p.sevenTransgressionCount,
              spadeBonusPerCard: spadeBonus,
            ).currentPoints
          : 0;
      final newFace = rt.randomFaceRank();
      card = card.copyWith(rank: newFace, clearNumberValueOverride: true);
      p = _mutateCardById(
        p,
        card.id,
        (c) => c.copyWith(rank: newFace, clearNumberValueOverride: true),
        mutateHand: cardInHand,
      );
      p = p.copyWith(ceFengUsedThisRound: true);
      final afterScore = cardInHand
          ? ScoreCalculator.evaluate(
              hand: p.hand,
              pointLimit: limit,
              pointAdjustment: p.roundPointAdjustment,
              sevenTransgressionCount: p.sevenTransgressionCount,
              spadeBonusPerCard: spadeBonus,
            ).currentPoints
          : 0;
      final scoreDelta = cardInHand ? (afterScore - beforeScore) : 0;
      p = _appendLog(
        p,
        '册封：${beforeCard.suit.symbol}${beforeCard.displayLabel} 转化为 ${card.suit.symbol}${card.displayLabel}',
      );
      final mutations = cardInHand
          ? _diffHandMutations(handBefore, p.hand)
          : [CardMutationRecord(before: beforeCard, after: card)];
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '册封',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.ceFeng,
        cardMutations: mutations,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label:
                '${beforeCard.suit.symbol}${beforeCard.displayLabel} 转化为 ${card.suit.symbol}${card.displayLabel}',
          ),
          if (scoreDelta != 0)
            TriggerEffectItem(
              icon: scoreDelta > 0
                  ? TriggerEffectIcon.scoreUp
                  : TriggerEffectIcon.scoreDown,
              label: scoreDelta > 0 ? '当前点数 +$scoreDelta' : '当前点数 $scoreDelta',
            ),
        ],
        scoreDelta: scoreDelta,
        overrideBusted: false,
      );
    }

    // 3. 换血：数字牌 <5 得 1 金；≥5 使该牌点数 -1
    if (p.hasBlessing(BlessingId.huanXue) && card.isNumberCard) {
      if (card.effectiveValue < 5) {
        final prevGold = p.gold;
        p = addGold(p, 1, reason: '换血');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '换血',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.huanXue,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: p.gold > prevGold ? '巫术金块 +1' : '无法获得金块',
            ),
          ],
          overrideBusted: false,
        );
      } else {
        final beforeCard = card;
        final handBefore = p.hand;
        card = card.shiftNumberValue(-1);
        p = _mutateCardById(
          p,
          card.id,
          (c) => c.shiftNumberValue(-1),
          mutateHand: cardInHand,
        );
        p = _appendLog(p, '换血：牌面点数 -1（变为 ${card.displayLabel}）');
        final mutations = cardInHand
            ? _diffHandMutations(handBefore, p.hand)
            : [CardMutationRecord(before: beforeCard, after: card)];
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '换血',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.huanXue,
          cardMutations: mutations,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreDown,
              label: '该牌点数 -1（变为 ${card.displayLabel}）',
            ),
          ],
          scoreDelta: cardInHand ? -1 : 0,
          overrideBusted: false,
        );
      }
    }

    // 4. 忌惮：抽牌时，所有玩家本轮点数上限 +2
    if (p.hasBlessing(BlessingId.jiDan)) {
      final multiDeltas = <TriggerSeatDelta>[];
      for (int i = 0; i < all.length; i++) {
        if (i == playerIndex) {
          p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 2);
          multiDeltas.add(
            TriggerSeatDelta(
              seatIndex: p.seatIndex,
              playerId: p.id,
              limitDelta: 2,
              snapshot: _snapshot(p, rt, overrideBusted: false),
            ),
          );
        } else if (all[i].isAlive) {
          all[i] = all[i].copyWith(roundLimitBonus: all[i].roundLimitBonus + 2);
          multiDeltas.add(
            TriggerSeatDelta(
              seatIndex: all[i].seatIndex,
              playerId: all[i].id,
              limitDelta: 2,
              snapshot: _snapshot(all[i], rt),
            ),
          );
        }
      }
      p = _appendLog(p, '忌惮：全体本轮上限 +2');
      rt.emit(
        TriggerEvent(
          id: rt.nextEventId(),
          seatIndex: p.seatIndex,
          playerId: p.id,
          playerName: p.name,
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
          seatDeltas: multiDeltas,
        ),
      );
    }

    // 5. 一即为三：抽牌时洗入 1 张点数 3 带随机附术的临时牌
    if (p.hasBlessing(BlessingId.yiJiWeiSan)) {
      final tempThree = rt.createRandomCard(
        rank: CardRank.three,
        enchantment: rt.randomEnchantment(),
        isTemporary: true,
      );
      p = _appendLog(p, '一即为三：洗入临时牌 ${tempThree.toString()}');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '一即为三',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.yiJiWeiSan,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '洗入附术临时牌 ${tempThree.suit.symbol}3',
          ),
        ],
        overrideBusted: false,
      );
      p = gainCard(p, tempThree, rt, intoDrawPileOnly: true, emitEvents: true);
    }

    // 6. 双生子：抽到手牌已有相同点数 -> 额外点数 +1；否则本轮上限 +1
    if (p.hasBlessing(BlessingId.shuangShengZi)) {
      final hadSameValue = previousHand.any((c) => c.rank == card.rank);
      if (hadSameValue) {
        p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 1);
        p = _appendLog(p, '双生子：重复点数，额外点数 +1');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '双生子',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.shuangShengZi,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +1',
            ),
          ],
          extraDelta: 1,
          overrideBusted: false,
        );
      } else {
        p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 1);
        p = _appendLog(p, '双生子：新点数，本轮上限 +1');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '双生子',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.shuangShengZi,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '本轮点数上限 +1',
            ),
          ],
          limitDelta: 1,
          overrideBusted: false,
        );
      }
    }

    // 7. 歌利亚：若这张牌是数字牌，你的点数 +10
    if (p.hasBlessing(BlessingId.geLiYa) && card.isNumberCard) {
      p = p.copyWith(roundPointAdjustment: p.roundPointAdjustment + 10);
      p = _appendLog(p, '歌利亚：数字牌点数 +10');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '歌利亚',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.geLiYa,
        effects: const [
          TriggerEffectItem(icon: TriggerEffectIcon.scoreUp, label: '当前点数 +10'),
        ],
        scoreDelta: 10,
        overrideBusted: false,
      );
    }

    // 8. 不义之财：抽牌时失去 2 巫术金块
    if (p.hasBlessing(BlessingId.buYiZhiCai)) {
      final prevGold = p.gold;
      p = addGold(p, -2, reason: '不义之财抽牌消耗');
      final lost = prevGold - p.gold;
      if (lost > 0) {
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '不义之财',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.buYiZhiCai,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 -$lost',
            ),
          ],
          overrideBusted: false,
        );
      }
    }

    // 9. 虚张声势：抽牌时本轮点数上限 -5
    if (p.hasBlessing(BlessingId.xuZhangShengShi)) {
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus - 5);
      p = _appendLog(p, '虚张声势：本轮上限 -5');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '虚张声势',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.xuZhangShengShi,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitDown,
            label: '本轮点数上限 -5',
          ),
        ],
        limitDelta: -5,
        overrideBusted: false,
      );
    }

    // 10. 夺城：数字牌且点数 ≥8 -> 本轮上限 +4
    if (p.hasBlessing(BlessingId.duoCheng) && _isHeavyNumberCard(card)) {
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 4);
      p = _appendLog(p, '夺城：本轮上限 +4');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '夺城',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.duoCheng,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +4',
          ),
        ],
        limitDelta: 4,
        overrideBusted: false,
      );
    }

    // 11. 传承：连续抽到肖像牌 -> 额外点数 +3；若无附术，赋予黄金
    if (p.hasBlessing(BlessingId.chuanCheng) &&
        card.isFaceCard &&
        previousLastCard != null &&
        previousLastCard.isFaceCard) {
      p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 3);
      final effects = <TriggerEffectItem>[
        const TriggerEffectItem(
          icon: TriggerEffectIcon.extraUp,
          label: '本轮额外点数 +3',
        ),
      ];
      final handBefore = p.hand;
      if (card.enchantment == null) {
        p = _mutateCardById(
          p,
          card.id,
          (c) => c.copyWith(enchantment: CardEnchantment.gold),
        );
        p = _appendLog(p, '传承：连续肖像额外 +3 点，并赋予附术·黄金');
        effects.add(
          const TriggerEffectItem(
            icon: TriggerEffectIcon.enchant,
            label: '赋予该牌「附术·黄金」',
          ),
        );
      } else {
        p = _appendLog(p, '传承：连续肖像额外 +3 点');
      }
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '传承',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.chuanCheng,
        cardMutations: _diffHandMutations(handBefore, p.hand),
        effects: effects,
        extraDelta: 3,
        overrideBusted: false,
      );
    }

    // 12. 列王：抽牌时手牌只有肖像牌 -> 本轮上限 +3、+1 金块（每轮限 3 次）
    final allFaceCards = cardInHand
        ? (p.hand.isNotEmpty && p.hand.every((c) => c.isFaceCard))
        : (card.isFaceCard && previousHand.every((c) => c.isFaceCard));
    if (p.hasBlessing(BlessingId.lieWang) &&
        p.lieWangTriggersThisRound < 3 &&
        allFaceCards) {
      final prevGold = p.gold;
      p = p.copyWith(
        roundLimitBonus: p.roundLimitBonus + 3,
        lieWangTriggersThisRound: p.lieWangTriggersThisRound + 1,
      );
      p = addGold(p, 1, reason: '列王：本轮上限 +3');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '列王',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.lieWang,
        effects: [
          const TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +3',
          ),
          if (p.gold > prevGold)
            const TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +1',
            ),
        ],
        limitDelta: 3,
        overrideBusted: false,
      );
    }

    // 13. “壮大”：抽到选定花色 -> 本轮上限 +1、+1 金块
    final zhuangDa = p.getBlessing(BlessingId.zhuangDa);
    if (zhuangDa?.chosenSuit != null &&
        card.matchesSuit(zhuangDa!.chosenSuit!)) {
      final prevGold = p.gold;
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 1);
      p = addGold(p, 1, reason: '壮大：本轮上限 +1');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '“壮大”',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.zhuangDa,
        effects: [
          const TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +1',
          ),
          if (p.gold > prevGold)
            const TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +1',
            ),
        ],
        limitDelta: 1,
        overrideBusted: false,
      );
    }

    // 14. “积累”：连续抽到相同花色 -> 额外点数 +1、+1 金块
    if (p.hasBlessing(BlessingId.jiLei) &&
        previousLastCard != null &&
        ScoreCalculator.shareSuit(previousLastCard, card)) {
      final prevGold = p.gold;
      p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 1);
      p = addGold(p, 1, reason: '积累：额外 +1 点');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '“积累”',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.jiLei,
        effects: [
          const TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +1',
          ),
          if (p.gold > prevGold)
            const TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +1',
            ),
        ],
        extraDelta: 1,
        overrideBusted: false,
      );
    }

    // 15. 绯色之形：红桃 -> 本轮上限 +1；方片 -> 本轮上限 +1（多彩牌两项同时触发 -> +2）
    if (p.hasBlessing(BlessingId.feiSeZhiXing)) {
      final delta =
          (card.matchesSuit(CardSuit.heart) ? 1 : 0) +
          (card.matchesSuit(CardSuit.diamond) ? 1 : 0);
      if (delta > 0) {
        p = p.copyWith(roundLimitBonus: p.roundLimitBonus + delta);
        p = _appendLog(p, '绯色之形：本轮上限 +$delta');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '绯色之形',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.feiSeZhiXing,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '本轮点数上限 +$delta',
            ),
          ],
          limitDelta: delta,
          overrideBusted: false,
        );
      }
    }

    // 16. 黑色幽默：黑桃 -> 本轮上限 +1；梅花 -> 本轮上限 +1（多彩牌两项同时触发 -> +2）
    if (p.hasBlessing(BlessingId.heiSeYouMo)) {
      final delta =
          (card.matchesSuit(CardSuit.spade) ? 1 : 0) +
          (card.matchesSuit(CardSuit.club) ? 1 : 0);
      if (delta > 0) {
        p = p.copyWith(roundLimitBonus: p.roundLimitBonus + delta);
        p = _appendLog(p, '黑色幽默：本轮上限 +$delta');
        _emitPlayerEvent(
          rt: rt,
          player: p,
          timing: TriggerTiming.drawEffect,
          sourceName: '黑色幽默',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.heiSeYouMo,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '本轮点数上限 +$delta',
            ),
          ],
          limitDelta: delta,
          overrideBusted: false,
        );
      }
    }

    // 17. 四大昭示抽牌加分
    if (p.hasBlessing(BlessingId.zhaoShiChiCheng) &&
        card.matchesSuit(CardSuit.heart)) {
      p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 1);
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '昭示赤诚',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.zhaoShiChiCheng,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +1',
          ),
        ],
        extraDelta: 1,
        overrideBusted: false,
      );
    }
    if (p.hasBlessing(BlessingId.zhaoShiAiDao) &&
        card.matchesSuit(CardSuit.spade)) {
      p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 1);
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '昭示哀悼',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.zhaoShiAiDao,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +1',
          ),
        ],
        extraDelta: 1,
        overrideBusted: false,
      );
    }
    if (p.hasBlessing(BlessingId.zhaoShiGuiZe) &&
        card.matchesSuit(CardSuit.diamond)) {
      p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 1);
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '昭示规则',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.zhaoShiGuiZe,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +1',
          ),
        ],
        extraDelta: 1,
        overrideBusted: false,
      );
    }
    if (p.hasBlessing(BlessingId.zhaoShiBenFang) &&
        card.matchesSuit(CardSuit.club)) {
      p = p.copyWith(roundExtraPoints: p.roundExtraPoints + 1);
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '昭示奔放',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.zhaoShiBenFang,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +1',
          ),
        ],
        extraDelta: 1,
        overrideBusted: false,
      );
    }

    // 18. 万花叠影：抽到带有「附术·多彩」的牌 -> 本轮点数上限 +1
    if (p.hasBlessing(BlessingId.wanHuaDieYing) && card.isMulticolor) {
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 1);
      p = _appendLog(p, '万花叠影：多彩牌本轮上限 +1');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '万花叠影',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.wanHuaDieYing,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +1',
          ),
        ],
        limitDelta: 1,
        overrideBusted: false,
      );
    }

    all[playerIndex] = p;
    return (players: all, card: card);
  }

  /// Shared kept-card hook invoked ONLY when a drawn card is seated and kept in
  /// hand ([onCardEnteredHand] Sub-stage 3.2 and [completeRetrospectKeep]), never
  /// on unseated reveal or retrospect discard.
  ///
  /// Receives the post-mutation [card] (post 「“归一”」 / 「册封」 / 「换血」):
  /// - Increments [PlayerState.faceCardsDrawnThisRound] when [card.isFaceCard].
  /// - Evaluates 「协同作战」 against remaining cards currently in [player.hand].
  /// - Evaluates 「聚沙成塔」 against pre-draw [previousHand.length >= 5].
  static PlayerState _applyOnCardKeptBlessings({
    required PlayerState player,
    required PlayingCard card,
    required List<PlayingCard> previousHand,
    required BlessingRuntime rt,
  }) {
    var p = player;

    // 本轮肖像抽牌数统计（涵盖《册封》当场转化与《裁军》顶弃，严格排除回溯丢弃）
    if (card.isFaceCard) {
      p = p.copyWith(faceCardsDrawnThisRound: p.faceCardsDrawnThisRound + 1);
    }

    // 协同作战：抽牌并保留时，若与当前留在手牌中的其余已有牌点数和花色均相同，
    // 本轮点数上限 +4，本轮额外点数 +6（每轮限 4 次）
    if (p.hasBlessing(BlessingId.xieTongZuoZhan) &&
        p.xieTongTriggersThisRound < 4 &&
        p.hand.any(
          (c) =>
              c.id != card.id &&
              c.rank == card.rank &&
              ScoreCalculator.shareSuit(c, card),
        )) {
      p = p.copyWith(
        roundLimitBonus: p.roundLimitBonus + 4,
        roundExtraPoints: p.roundExtraPoints + 6,
        xieTongTriggersThisRound: p.xieTongTriggersThisRound + 1,
      );
      p = _appendLog(
        p,
        '协同作战：${card.suit.symbol}${card.displayLabel} 与手牌同点同色，本轮上限 +4、额外点数 +6（${p.xieTongTriggersThisRound}/4）',
      );
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '协同作战',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.xieTongZuoZhan,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +4',
          ),
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +6',
          ),
        ],
        limitDelta: 4,
        extraDelta: 6,
        overrideBusted: false,
      );
    }

    // 聚沙成塔：入牌前手牌 ≥ 5 张时，抽到 A 或点数 ≤ 4 的牌使本轮点数上限 +1
    if (p.hasBlessing(BlessingId.juShaChengTa) &&
        previousHand.length >= 5 &&
        (card.isAce || (card.isNumberCard && card.effectiveValue <= 4))) {
      p = p.copyWith(roundLimitBonus: p.roundLimitBonus + 1);
      p = _appendLog(p, '聚沙成塔：小牌/A 入牌，本轮上限 +1');
      _emitPlayerEvent(
        rt: rt,
        player: p,
        timing: TriggerTiming.drawEffect,
        sourceName: '聚沙成塔',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.juShaChengTa,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +1',
          ),
        ],
        limitDelta: 1,
        overrideBusted: false,
      );
    }

    return p;
  }

  /// Shared eligibility predicate for 「7的僭越」 draw-time transgression.
  /// Unaffected by point-limit changes (e.g. 「忌惮」).
  static bool canTriggerSevenTransgression({
    required PlayerState player,
    required PlayingCard card,
    required List<PlayingCard> previousHand,
    required int preDrawPoints,
  }) {
    return player.hasBlessing(BlessingId.qiDeJianYue) &&
        player.sevenTransgressionCount < 2 &&
        card.isSeven &&
        previousHand.length >= 3 &&
        previousHand.every((c) => c.isSeven) &&
        preDrawPoints == 21;
  }

  /// Applies 「7的僭越」 after card entry & 「换血」, before [_evaluateBustHooks].
  static PlayerState _applySevenTransgressionIfEligible({
    required PlayerState player,
    required PlayingCard drawnCard,
    required List<PlayingCard> previousHand,
    required int preDrawPoints,
    required BlessingRuntime rt,
  }) {
    if (!canTriggerSevenTransgression(
      player: player,
      card: drawnCard,
      previousHand: previousHand,
      preDrawPoints: preDrawPoints,
    )) {
      return player;
    }

    final nextCount = player.sevenTransgressionCount + 1;
    final label = nextCount == 1 ? '四七也是二十一！点数锁定 21' : '五七还是二十一！点数锁定 21';
    var cur = player.copyWith(sevenTransgressionCount: nextCount);
    cur = _appendLog(cur, '7的僭越：$label');
    _emitPlayerEvent(
      rt: rt,
      player: cur,
      timing: TriggerTiming.drawEffect,
      sourceName: '7的僭越',
      sourceSubtitle: '附加祝福效果触发',
      blessingId: BlessingId.qiDeJianYue,
      effects: [
        TriggerEffectItem(icon: TriggerEffectIcon.scoreSet, label: label),
      ],
      scoreBadgeText: '→21',
      overrideScore: 21,
      overrideBusted: false,
    );
    return cur;
  }

  /// Sub-stage 4 of [onCardEnteredHand]: 3-tier bust evaluation with an irreversible
  /// bust lock at Tier 3 (so later limit buffs like 「忌惮」 never un-bust locked seats):
  /// - Tier 1 (数值修正层): adjusts limit/stats and re-evaluates score; specific before general (暴君 -> 复生).
  /// - Tier 2 (强制防爆兜底层): explicitly prevents bust & rewrites score; conditional before unconditional (7的挽歌 -> 巨像越界 -> 命结).
  /// - Tier 3 (确认爆牌落锁 + 爆牌后遗言层): marks `busted = true, stood = true` permanently.
  static PlayerState _evaluateBustHooks(
    PlayerState p,
    BlessingRuntime rt, {
    PlayingCard? triggerCard,
  }) {
    var cur = p;
    int limit = cur.pointLimit(rt.config.defaultPointLimit);
    final spadeBonus = _spadeBonus(rt);
    var score = ScoreCalculator.evaluate(
      hand: cur.hand,
      pointLimit: limit,
      pointAdjustment: cur.roundPointAdjustment,
      sevenTransgressionCount: cur.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonus,
    );

    if (!score.isBusted) return cur;

    // ===== Tier 1: 数值修正层（抬上限后重判；条件专一优先于通用） =====

    // Tier 1.1: 暴君（超出上限 ≥ 9 点，本轮上限 +10，每轮限 1 次）
    if (cur.hasBlessing(BlessingId.baoJun) &&
        !cur.baoJunUsedThisRound &&
        (score.currentPoints - limit) >= 9) {
      cur = cur.copyWith(
        roundLimitBonus: cur.roundLimitBonus + 10,
        baoJunUsedThisRound: true,
      );
      cur = _appendLog(cur, '暴君触发：超出 ≥9 点，本轮上限 +10');
      limit = cur.pointLimit(rt.config.defaultPointLimit);
      score = ScoreCalculator.evaluate(
        hand: cur.hand,
        pointLimit: limit,
        pointAdjustment: cur.roundPointAdjustment,
        sevenTransgressionCount: cur.sevenTransgressionCount,
        spadeBonusPerCard: spadeBonus,
      );
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.bustPrevention,
        sourceName: '暴君',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.baoJun,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +10',
          ),
        ],
        limitDelta: 10,
        overrideScore: score.currentPoints,
        overrideBusted: false,
      );
      if (!score.isBusted) return cur;
    }

    // Tier 1.2: 复生（恢复 1 萝卜点，永久上限 +2，+3 金块，每轮限 1 次；
    // 抬上限后重算点数，若未超上限即救回，否则继续流向后续层级与爆牌落锁）
    if (cur.hasBlessing(BlessingId.fuSheng) && !cur.fuShengUsedThisRound) {
      cur = cur.copyWith(
        permanentLimitBonus: cur.permanentLimitBonus + 2,
        fuShengUsedThisRound: true,
      );
      final healRes = healHpDetailed(cur, 1, rt.config, reason: '复生');
      cur = healRes.player;
      final prevGold = cur.gold;
      cur = addGold(cur, 3, reason: '复生：永久上限 +2');
      final gainedGold = cur.gold - prevGold;
      limit = cur.pointLimit(rt.config.defaultPointLimit);
      score = ScoreCalculator.evaluate(
        hand: cur.hand,
        pointLimit: limit,
        pointAdjustment: cur.roundPointAdjustment,
        sevenTransgressionCount: cur.sevenTransgressionCount,
        spadeBonusPerCard: spadeBonus,
      );
      final effects = <TriggerEffectItem>[
        if (rt.config.isPointsFormat) ...[
          if (healRes.pointsGained > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.hp,
              label: '萝卜积分 +${healRes.pointsGained}',
            ),
          if (healRes.overflowGoldRequested > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: healRes.goldBlockedByGuZhu
                  ? '孤注一掷：无法获得溢出金块'
                  : '溢出折算 +${healRes.overflowGoldGained} 金块',
            ),
        ] else
          const TriggerEffectItem(
            icon: TriggerEffectIcon.hp,
            label: '恢复 1 萝卜点',
          ),
        const TriggerEffectItem(
          icon: TriggerEffectIcon.limitUp,
          label: '永久点数上限 +2',
        ),
        if (gainedGold > 0)
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: '巫术金块 +$gainedGold',
          ),
      ];
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.bustPrevention,
        sourceName: '复生',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.fuSheng,
        effects: effects,
        limitDelta: 2,
        overrideScore: score.currentPoints,
        overrideBusted: false,
      );
      if (!score.isBusted) return cur;
    }

    // ===== Tier 2: 强制防爆兜底层（有条件优先于无条件） =====

    // Tier 2.1: 7的挽歌（爆牌且点数 ≤ 24 -> 阻止爆牌，设为 21，随机 1 张牌库牌变 7，每轮限 1 次）
    if (cur.hasBlessing(BlessingId.qiDeWanGe) &&
        !cur.qiDeWanGeUsedThisRound &&
        score.currentPoints <= 24) {
      final delta = 21 - score.currentPoints;
      cur = cur.copyWith(
        roundPointAdjustment: cur.roundPointAdjustment + delta,
        qiDeWanGeUsedThisRound: true,
      );
      final transformRes = _transformRandomDeckCardToSeven(
        cur,
        rt,
        excludeHandFirst: true,
        mutateHand: false,
      );
      cur = transformRes.player;
      final transformLabel =
          transformRes.before != null && transformRes.after != null
          ? '牌库 ${transformRes.before!.suit.symbol}${transformRes.before!.displayLabel} 变为 ${transformRes.after!.suit.symbol}7'
                '${transformRes.deferredToNextRound ? '（下轮生效）' : ''}'
          : '牌库随机 1 张牌点数变为 7';
      final deltaText = delta >= 0 ? '+$delta' : '$delta';
      cur = _appendLog(
        cur,
        '7的挽歌触发：阻止爆牌，点数设为 21（调整 $deltaText；$transformLabel）',
      );
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.bustPrevention,
        sourceName: '7的挽歌',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.qiDeWanGe,
        effects: [
          const TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '阻止爆牌，点数设为 21',
          ),
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: transformLabel,
          ),
        ],
        scoreBadgeText: '→21',
        overrideScore: 21,
        overrideBusted: false,
      );
      return cur;
    }

    // Tier 2.2: 巨像越界（抽到点数 ≥ 8 的数字牌导致爆牌 -> 阻止爆牌、保留全部点数并强制停牌，每轮限 1 次）
    if (cur.hasBlessing(BlessingId.juXiangYueJie) &&
        !cur.colossusOverstepTriggeredThisRound &&
        triggerCard != null &&
        _isHeavyNumberCard(triggerCard)) {
      cur = cur.copyWith(
        colossusOverstepTriggeredThisRound: true,
        stood: true,
        busted: false,
      );
      cur = _appendLog(cur, '巨像越界触发：阻止爆牌，保留 ${score.currentPoints} 点并强制停牌');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.bustPrevention,
        sourceName: '巨像越界',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.juXiangYueJie,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '阻止爆牌，保留 ${score.currentPoints} 点并强制停牌',
          ),
        ],
        scoreBadgeText: '越界停牌',
        overrideScore: score.currentPoints,
        overrideBusted: false,
      );
      return cur;
    }

    // Tier 2.3: 命结（阻止爆牌，将超出上限的部分变为当前点数，每轮限 1 次）
    if (cur.hasBlessing(BlessingId.mingJie) && !cur.mingJieUsedThisRound) {
      final overflow = score.currentPoints - limit;
      final delta = overflow - score.currentPoints;
      cur = cur.copyWith(
        roundPointAdjustment: cur.roundPointAdjustment + delta,
        mingJieUsedThisRound: true,
      );
      cur = _appendLog(cur, '命结触发：阻止爆牌，当前点数转为 $overflow');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.bustPrevention,
        sourceName: '命结',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.mingJie,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '阻止爆牌，当前点数转为 $overflow',
          ),
        ],
        scoreBadgeText: '→$overflow',
        overrideScore: overflow,
        overrideBusted: false,
      );
      return cur;
    }

    // ===== Tier 3: 确认爆牌落锁（不可逆） + 爆牌后遗言层 =====
    cur = cur.copyWith(busted: true, stood: true);
    cur = _appendLog(cur, '爆牌！（${score.currentPoints} / $limit）');
    _emitPlayerEvent(
      rt: rt,
      player: cur,
      timing: TriggerTiming.bust,
      sourceName: '爆牌',
      sourceSubtitle: '点数超出上限',
      effects: [
        TriggerEffectItem(
          icon: TriggerEffectIcon.bust,
          label: '当前点数 ${score.currentPoints} / 上限 $limit',
        ),
      ],
      overrideScore: score.currentPoints,
      overrideBusted: true,
    );

    // （未来若有“确认爆牌出局后才触发、绝不救牌”的纯遗言祝福，加在此处）

    return cur;
  }

  /// Pure, side-effect-free simulation of Tier 1 (`暴君` -> `复生`) and
  /// Tier 2 (`7的挽歌` -> `巨像越界` -> `命结`) bust hooks matching [_evaluateBustHooks].
  ///
  /// Used by AI risk estimation and mid-turn interaction previews so bust-hook
  /// rules stay single-sourced alongside the authoritative engine hooks.
  static DrawPreviewResult previewBustOutcome({
    required PlayerState player,
    required List<PlayingCard> hand,
    required int defaultPointLimit,
    required int pointAdjustment,
    int extraLimitDelta = 0,
    int sevenTransgressionCount = 0,
    int spadeBonusPerCard = 0,
    bool includeBustHooks = true,
    PlayingCard? triggerCard,
  }) {
    var rawLimit =
        defaultPointLimit +
        player.permanentLimitBonus +
        player.roundLimitBonus +
        extraLimitDelta;
    var limit = rawLimit.clamp(1, 999);
    var score = ScoreCalculator.evaluate(
      hand: hand,
      pointLimit: limit,
      pointAdjustment: pointAdjustment,
      sevenTransgressionCount: sevenTransgressionCount,
      spadeBonusPerCard: spadeBonusPerCard,
    );

    if (!score.isBusted) {
      return DrawPreviewResult(
        points: score.currentPoints,
        pointLimit: limit,
        outcome: BustPreviewKind.safe,
      );
    }

    if (!includeBustHooks) {
      return DrawPreviewResult(
        points: score.currentPoints,
        pointLimit: limit,
        outcome: BustPreviewKind.busted,
      );
    }

    // Tier 1.1: 暴君（超出上限 ≥ 9 点 -> 本轮上限 +10，重判）
    if (player.hasBlessing(BlessingId.baoJun) &&
        !player.baoJunUsedThisRound &&
        (score.currentPoints - limit) >= 9) {
      rawLimit += 10;
      limit = rawLimit.clamp(1, 999);
      score = ScoreCalculator.evaluate(
        hand: hand,
        pointLimit: limit,
        pointAdjustment: pointAdjustment,
        sevenTransgressionCount: sevenTransgressionCount,
        spadeBonusPerCard: spadeBonusPerCard,
      );
      if (!score.isBusted) {
        return DrawPreviewResult(
          points: score.currentPoints,
          pointLimit: limit,
          outcome: BustPreviewKind.savedByBaoJun,
        );
      }
    }

    // Tier 1.2: 复生（永久上限 +2，重判；未爆即救回，否则继续流向第二层）
    bool fuShengTriggered = false;
    if (player.hasBlessing(BlessingId.fuSheng) &&
        !player.fuShengUsedThisRound) {
      fuShengTriggered = true;
      rawLimit += 2;
      limit = rawLimit.clamp(1, 999);
      score = ScoreCalculator.evaluate(
        hand: hand,
        pointLimit: limit,
        pointAdjustment: pointAdjustment,
        sevenTransgressionCount: sevenTransgressionCount,
        spadeBonusPerCard: spadeBonusPerCard,
      );
      if (!score.isBusted) {
        return DrawPreviewResult(
          points: score.currentPoints,
          pointLimit: limit,
          outcome: BustPreviewKind.savedByFuSheng,
          fuShengTriggered: true,
        );
      }
    }

    // Tier 2.1: 7的挽歌（点数 ≤ 24 -> 阻止爆牌，设为 21）
    if (player.hasBlessing(BlessingId.qiDeWanGe) &&
        !player.qiDeWanGeUsedThisRound &&
        score.currentPoints <= 24) {
      return DrawPreviewResult(
        points: 21,
        pointLimit: limit,
        outcome: BustPreviewKind.savedByQiDeWanGe,
        fuShengTriggered: fuShengTriggered,
      );
    }

    // Tier 2.2: 巨像越界（抽到点数 ≥ 8 的数字牌导致爆牌 -> 阻止爆牌、保留全部点数并强制停牌）
    if (player.hasBlessing(BlessingId.juXiangYueJie) &&
        !player.colossusOverstepTriggeredThisRound &&
        triggerCard != null &&
        _isHeavyNumberCard(triggerCard)) {
      return DrawPreviewResult(
        points: score.currentPoints,
        pointLimit: limit,
        outcome: BustPreviewKind.savedByColossusOverstep,
        fuShengTriggered: fuShengTriggered,
      );
    }

    // Tier 2.3: 命结（阻止爆牌，超出上限的部分变为当前点数）
    if (player.hasBlessing(BlessingId.mingJie) &&
        !player.mingJieUsedThisRound) {
      final overflow = score.currentPoints - limit;
      return DrawPreviewResult(
        points: overflow,
        pointLimit: limit,
        outcome: BustPreviewKind.savedByMingJie,
        fuShengTriggered: fuShengTriggered,
      );
    }

    // Tier 3: 确认爆牌
    return DrawPreviewResult(
      points: score.currentPoints,
      pointLimit: limit,
      outcome: BustPreviewKind.busted,
      fuShengTriggered: fuShengTriggered,
    );
  }

  /// Pure, side-effect-free simulation of drawing [card] into [player]'s hand:
  /// applies deterministic draw-time limit/point modifiers (`裁军`, `王国`, `火种`,
  /// `“归一”`, `册封`, `换血`, `忌惮`, `双生子`, `歌利亚`, `虚张声势`, `夺城`,
  /// `列王`, `壮大`, `绯色之形`, `黑色幽默`, `万花叠影`), followed by kept-card
  /// limit modifiers (`协同作战`, `聚沙成塔`), then simulates `7的僭越` and
  /// evaluates [previewBustOutcome].
  ///
  /// Set [cardAlreadyRevealed] to `true` when previewing a 「附术·回溯」 keep
  /// decision whose on-draw blessings (including 「“归一”」 / 「册封」 / 「换血」)
  /// already ran during [onCardRevealed], so those modifiers are not applied twice.
  static DrawPreviewResult previewDrawOutcome({
    required PlayerState player,
    required PlayingCard card,
    required int defaultPointLimit,
    int spadeBonusPerCard = 0,
    bool includeBustHooks = true,
    bool cardAlreadyRevealed = false,
  }) {
    final previousHand = player.hand;
    final preDrawPoints = ScoreCalculator.evaluate(
      hand: previousHand,
      pointLimit: player.pointLimit(defaultPointLimit),
      pointAdjustment: player.roundPointAdjustment,
      sevenTransgressionCount: player.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonusPerCard,
    ).currentPoints;
    var simCard = card;
    int extraLimitDelta = 0;
    int extraPointAdj = 0;

    if (!cardAlreadyRevealed) {
      // 附术·王国：本轮上限 +3
      if (simCard.enchantment == CardEnchantment.kingdom) {
        extraLimitDelta += 3;
      }

      // 附术·火种：本轮上限 -1/-3/-5
      if (simCard.isEmber) {
        extraLimitDelta -= EmberRules.limitPenaltyForTier(
          simCard.resolvedEmberTier,
        );
      }

      // “归一”：每轮首次抽到非选定花色牌 -> 变为选定花色（早于册封、换血与下游同花判定）
      final guiYi = player.getBlessing(BlessingId.guiYi);
      if (guiYi?.chosenSuit != null &&
          !player.guiYiUsedThisRound &&
          !simCard.matchesSuit(guiYi!.chosenSuit!)) {
        simCard = simCard.copyWith(suit: guiYi.chosenSuit!);
      }

      // 册封：每轮首次抽到非肖像牌 -> 变为 10 点肖像牌（以 J 确定性等价，早于换血/歌利亚/列王）
      if (player.hasBlessing(BlessingId.ceFeng) &&
          !player.ceFengUsedThisRound &&
          !simCard.isFaceCard) {
        simCard = simCard.copyWith(
          rank: CardRank.jack,
          clearNumberValueOverride: true,
        );
      }

      // 换血：≥5 的数字牌点数 -1（早于夺城、7的僭越判定与最终点数计算）
      if (player.hasBlessing(BlessingId.huanXue) &&
          simCard.isNumberCard &&
          simCard.effectiveValue >= 5) {
        simCard = simCard.shiftNumberValue(-1);
      }
    }

    // 入牌 + 裁军（手牌上限 3，超 3 丢弃第 1 张）
    var simHand = [...previousHand, simCard];
    if (player.hasBlessing(BlessingId.caiJun) && simHand.length > 3) {
      simHand = simHand.sublist(1);
    }

    if (!cardAlreadyRevealed) {
      // 忌惮：本轮上限 +2
      if (player.hasBlessing(BlessingId.jiDan)) {
        extraLimitDelta += 2;
      }

      // 双生子：未抽到已有相同点数 -> 本轮上限 +1
      if (player.hasBlessing(BlessingId.shuangShengZi) &&
          !previousHand.any((c) => c.rank == simCard.rank)) {
        extraLimitDelta += 1;
      }

      // 歌利亚：数字牌点数 +10
      if (player.hasBlessing(BlessingId.geLiYa) && simCard.isNumberCard) {
        extraPointAdj += 10;
      }

      // 虚张声势：抽牌时本轮上限 -5
      if (player.hasBlessing(BlessingId.xuZhangShengShi)) {
        extraLimitDelta -= 5;
      }

      // 夺城：数字牌且点数 ≥8 -> 本轮上限 +4
      if (player.hasBlessing(BlessingId.duoCheng) &&
          _isHeavyNumberCard(simCard)) {
        extraLimitDelta += 4;
      }

      // 列王：手牌只有肖像牌（每轮限 3 次）-> 本轮上限 +3
      if (player.hasBlessing(BlessingId.lieWang) &&
          player.lieWangTriggersThisRound < 3 &&
          simHand.isNotEmpty &&
          simHand.every((c) => c.isFaceCard)) {
        extraLimitDelta += 3;
      }

      // “壮大”：抽到选定花色 -> 本轮上限 +1
      final zhuangDa = player.getBlessing(BlessingId.zhuangDa);
      if (zhuangDa?.chosenSuit != null &&
          simCard.matchesSuit(zhuangDa!.chosenSuit!)) {
        extraLimitDelta += 1;
      }

      // 绯色之形：红桃 +1；方片 +1（多彩 +2）
      if (player.hasBlessing(BlessingId.feiSeZhiXing)) {
        if (simCard.matchesSuit(CardSuit.heart)) extraLimitDelta += 1;
        if (simCard.matchesSuit(CardSuit.diamond)) extraLimitDelta += 1;
      }

      // 黑色幽默：黑桃 +1；梅花 +1（多彩 +2）
      if (player.hasBlessing(BlessingId.heiSeYouMo)) {
        if (simCard.matchesSuit(CardSuit.spade)) extraLimitDelta += 1;
        if (simCard.matchesSuit(CardSuit.club)) extraLimitDelta += 1;
      }

      // 万花叠影：抽到「附术·多彩」牌 -> 本轮上限 +1
      if (player.hasBlessing(BlessingId.wanHuaDieYing) &&
          simCard.isMulticolor) {
        extraLimitDelta += 1;
      }
    }

    // 协同作战（落座保留触发）：与保留后其余手牌存在同点同色（每轮限 4 次）-> 本轮上限 +4
    if (player.hasBlessing(BlessingId.xieTongZuoZhan) &&
        player.xieTongTriggersThisRound < 4 &&
        simHand.any(
          (c) =>
              c.id != simCard.id &&
              c.rank == simCard.rank &&
              ScoreCalculator.shareSuit(c, simCard),
        )) {
      extraLimitDelta += 4;
    }

    // 聚沙成塔（落座保留触发）：入牌前手牌 ≥ 5 张且 A 或点数 ≤ 4 -> 本轮上限 +1
    if (player.hasBlessing(BlessingId.juShaChengTa) &&
        previousHand.length >= 5 &&
        (simCard.isAce ||
            (simCard.isNumberCard && simCard.effectiveValue <= 4))) {
      extraLimitDelta += 1;
    }

    // 7的僭越（位于换血之后、爆牌判定之前）
    final sevenTransgressionTriggered = canTriggerSevenTransgression(
      player: player,
      card: simCard,
      previousHand: previousHand,
      preDrawPoints: preDrawPoints,
    );
    final nextTransgressionCount =
        player.sevenTransgressionCount + (sevenTransgressionTriggered ? 1 : 0);

    final res = previewBustOutcome(
      player: player,
      hand: simHand,
      defaultPointLimit: defaultPointLimit,
      pointAdjustment: player.roundPointAdjustment + extraPointAdj,
      extraLimitDelta: extraLimitDelta,
      sevenTransgressionCount: nextTransgressionCount,
      spadeBonusPerCard: spadeBonusPerCard,
      includeBustHooks: includeBustHooks,
      triggerCard: simCard,
    );
    if (!sevenTransgressionTriggered) return res;
    return DrawPreviewResult(
      points: res.points,
      pointLimit: res.pointLimit,
      outcome: res.outcome,
      fuShengTriggered: res.fuShengTriggered,
      sevenTransgressionTriggered: true,
    );
  }

  // =========================================================================
  // HOOK 4: ON SETTLEMENT (per alive player, in 起始标识 order)
  // Three explicit sub-stages so hand deletions, scoring, and cross-round
  // economy/deck mutations stay cleanly decoupled:
  //   Sub-stage 1: _applySettlementHandMutations
  //     - Runs effects that directly remove/alter cards in the active hand
  //       (7的膨胀 non-7 deletion), producing a frozen [settledHand] and
  //       recalculated [basePoints] (clamped >= 0; busted stays 0 & locked).
  //     - Keeps [player.hand] intact for tabletop destroy animations while
  //       passing [settledHand] to downstream stages & ranking modal snapshot.
  //   Sub-stage 2: _applySettlementScoring
  //     - Read-only against [settledHand]; rewrites basePoints (三位魔王, 7的解放)
  //       and accumulates extraPoints (簇拥, 末位之金, 联姻[≥2肖像], 消耗战,
  //       “集群”, 花车游行). When busted, skips pure extra-point triggers and
  //       awards only gold on hybrid blessings.
  //   Sub-stage 3: _applySettlementEconomyAndDeck
  //     - Read-only predicates against [settledHand]; runs pure economy,
  //       permanent stats, and deck/card mutations (众王之礼, 金块增殖, 昭示规则,
  //       7的膨胀[纯7加牌], 联姻[<2肖像], 众魂, 7的执着, 7的赠物, 昭示赤诚,
  //       昭示哀悼, 昭示奔放), never alters round score, and runs even if busted.
  // =========================================================================
  static ({
    PlayerState player,
    int basePoints,
    int extraPoints,
    int finalPoints,
    List<PlayingCard> settledHand,
  })
  onSettlePlayer(
    PlayerState p,
    BlessingRuntime rt, {
    RoundModifierId? activeRoundModifier,
  }) {
    final prevMod = rt.activeRoundModifier;
    if (activeRoundModifier != null) {
      rt.activeRoundModifier = activeRoundModifier;
    }
    try {
      final initialGold = p.gold;
      final initialHand = List<PlayingCard>.unmodifiable(p.hand);
      final limit = p.pointLimit(rt.config.defaultPointLimit);
      final score = ScoreCalculator.evaluate(
        hand: initialHand,
        pointLimit: limit,
        pointAdjustment: p.roundPointAdjustment,
        sevenTransgressionCount: p.sevenTransgressionCount,
        spadeBonusPerCard: _spadeBonus(rt),
      );

      final initialBasePoints = p.busted ? 0 : score.currentPoints;

      // Sub-stage 1: Hand-mutating settlement effects (e.g. 7的膨胀 non-7 deletion)
      final handRes = _applySettlementHandMutations(
        player: p,
        initialHand: initialHand,
        limit: limit,
        basePoints: initialBasePoints,
        rt: rt,
      );

      // Sub-stage 2: Round scoring (round modifiers + basePoints rewrites + extraPoints bonuses)
      final scoringRes = _applySettlementScoring(
        player: handRes.player,
        settledHand: handRes.settledHand,
        limit: limit,
        basePoints: handRes.basePoints,
        initialGold: initialGold,
        rt: rt,
      );

      // Sub-stage 3: Economy, permanent buffs & deck/card mutations
      final cur = _applySettlementEconomyAndDeck(
        player: scoringRes.player,
        settledHand: handRes.settledHand,
        basePoints: scoringRes.basePoints,
        qiDePengZhangDeleted: handRes.qiDePengZhangDeleted,
        rt: rt,
      );

      final basePoints = scoringRes.basePoints;
      final extraPoints = cur.busted ? 0 : cur.totalExtraPoints;
      final finalPoints = cur.busted ? 0 : (basePoints + extraPoints);
      final survivingIds = handRes.settledHand.map((c) => c.id).toSet();
      final finalSettledHand = List<PlayingCard>.unmodifiable(
        cur.hand.where((c) => survivingIds.contains(c.id)),
      );

      return (
        player: cur,
        basePoints: basePoints,
        extraPoints: extraPoints,
        finalPoints: finalPoints,
        settledHand: finalSettledHand,
      );
    } finally {
      rt.activeRoundModifier = prevMod;
    }
  }

  /// Sub-stage 1 of [onSettlePlayer]: effects that directly delete/alter cards
  /// in the active hand and recalculate round [basePoints] before scoring runs.
  static ({
    PlayerState player,
    List<PlayingCard> settledHand,
    int basePoints,
    bool qiDePengZhangDeleted,
  })
  _applySettlementHandMutations({
    required PlayerState player,
    required List<PlayingCard> initialHand,
    required int limit,
    required int basePoints,
    required BlessingRuntime rt,
  }) {
    var cur = player;
    var activeHand = initialHand;
    var resolvedBase = basePoints;
    bool qiDePengZhangDeleted = false;

    // 1.1 7的膨胀（非纯 7 分支）：删除手牌中点数不为 7 的牌，并按剩余手牌重算本轮基础点数
    if (cur.hasBlessing(BlessingId.qiDePengZhang) &&
        activeHand.isNotEmpty &&
        !activeHand.every((c) => c.isSeven)) {
      qiDePengZhangDeleted = true;
      final nonSevenList = activeHand
          .where((c) => !c.isSeven)
          .map((c) => c.id)
          .toList();
      final nonSevenIds = nonSevenList.toSet();
      final remainingHand = List<PlayingCard>.unmodifiable(
        activeHand.where((c) => c.isSeven),
      );
      cur = cur.copyWith(
        permanentDeck: cur.permanentDeck
            .where((c) => !nonSevenIds.contains(c.id))
            .toList(),
      );

      int? scoreDelta;
      if (!cur.busted) {
        final prevBase = resolvedBase;
        final nextScore = ScoreCalculator.evaluate(
          hand: remainingHand,
          pointLimit: limit,
          pointAdjustment: cur.roundPointAdjustment,
          sevenTransgressionCount: cur.sevenTransgressionCount,
          spadeBonusPerCard: _spadeBonus(rt),
        );
        resolvedBase = max(0, nextScore.currentPoints);
        final delta = resolvedBase - prevBase;
        if (delta != 0) {
          scoreDelta = delta;
        }
      }

      cur = _appendLog(
        cur,
        scoreDelta != null
            ? '7的膨胀：删除了 ${nonSevenIds.length} 张非 7 牌，当前点数变为 $resolvedBase'
            : '7的膨胀：删除了 ${nonSevenIds.length} 张非 7 牌',
      );
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '7的膨胀',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.qiDePengZhang,
        removedCardIds: nonSevenList,
        scoreDelta: scoreDelta,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '删除 ${nonSevenIds.length} 张非 7 手牌',
          ),
          if (scoreDelta != null)
            TriggerEffectItem(
              icon: scoreDelta < 0
                  ? TriggerEffectIcon.scoreDown
                  : TriggerEffectIcon.scoreUp,
              label: scoreDelta < 0
                  ? '当前点数 $scoreDelta（→$resolvedBase）'
                  : '当前点数 +$scoreDelta（→$resolvedBase）',
            ),
        ],
        overrideScore: resolvedBase,
      );
      activeHand = remainingHand;
    }

    return (
      player: cur,
      settledHand: activeHand,
      basePoints: resolvedBase,
      qiDePengZhangDeleted: qiDePengZhangDeleted,
    );
  }

  /// Sub-stage 2 of [onSettlePlayer]: round scoring blessings (basePoints rewrites
  /// followed by extraPoints bonuses). Never mutates hand or deck; when busted,
  /// skips pure extra-point blessings and emits only gold for hybrid blessings.
  static ({PlayerState player, int basePoints}) _applySettlementScoring({
    required PlayerState player,
    required List<PlayingCard> settledHand,
    required int limit,
    required int basePoints,
    required int initialGold,
    required BlessingRuntime rt,
  }) {
    var cur = player;
    var resolvedBase = basePoints;
    final initialHand = settledHand;
    final activeModifier = rt.activeRoundModifier;

    // 1.0 Round modifier settlement hooks (evaluated on frozen original basePoints
    // strictly BEFORE 三位魔王 and 7的解放 rewrite resolvedBase).
    if (!cur.busted && activeModifier != null) {
      switch (activeModifier) {
        case RoundModifierId.onTheLine:
          if (!cur.colossusOverstepTriggeredThisRound &&
              resolvedBase == limit) {
            cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + 10);
            final prevGold = cur.gold;
            cur = addGold(cur, 4, reason: '异变·踩线狂欢：精准踩线额外 +10 点');
            final gainedGold = cur.gold - prevGold;
            _emitPlayerEvent(
              rt: rt,
              player: cur,
              timing: TriggerTiming.settlement,
              sourceName: '踩线狂欢',
              sourceSubtitle: '牌局异变效果触发',
              modifierId: RoundModifierId.onTheLine,
              effects: [
                const TriggerEffectItem(
                  icon: TriggerEffectIcon.extraUp,
                  label: '精准踩线：本轮额外点数 +10',
                ),
                TriggerEffectItem(
                  icon: TriggerEffectIcon.gold,
                  label: gainedGold > 0 ? '巫术金块 +$gainedGold' : '孤注一掷生效：无法获得金块',
                ),
              ],
              extraDelta: 10,
              overrideScore: resolvedBase,
            );
          }
          break;
        case RoundModifierId.highPressureTable:
          if (resolvedBase >= limit - 3) {
            final prevGold = cur.gold;
            cur = addGold(cur, 4, reason: '异变·高压牌桌：高压达标');
            final gainedGold = cur.gold - prevGold;
            _emitPlayerEvent(
              rt: rt,
              player: cur,
              timing: TriggerTiming.settlement,
              sourceName: '高压牌桌',
              sourceSubtitle: '牌局异变效果触发',
              modifierId: RoundModifierId.highPressureTable,
              effects: [
                TriggerEffectItem(
                  icon: TriggerEffectIcon.gold,
                  label: gainedGold > 0
                      ? '基础点数 ≥ ${limit - 3}：巫术金块 +$gainedGold'
                      : '孤注一掷生效：无法获得金块',
                ),
              ],
              overrideScore: resolvedBase,
            );
          }
          break;
        case RoundModifierId.thinDeckSprint:
          if (initialHand.length <= 2) {
            cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + 8);
            cur = _appendLog(
              cur,
              '异变·薄牌竞速：手牌 ${initialHand.length} 张（≤2），本轮额外点数 +8',
            );
            _emitPlayerEvent(
              rt: rt,
              player: cur,
              timing: TriggerTiming.settlement,
              sourceName: '薄牌竞速',
              sourceSubtitle: '牌局异变效果触发',
              modifierId: RoundModifierId.thinDeckSprint,
              effects: const [
                TriggerEffectItem(
                  icon: TriggerEffectIcon.extraUp,
                  label: '冻结手牌 ≤ 2 张：本轮额外点数 +8',
                ),
              ],
              extraDelta: 8,
              overrideScore: resolvedBase,
            );
          }
          break;
        case RoundModifierId.spadeAssassin:
          final spadeCount = initialHand
              .where((c) => c.matchesSuit(CardSuit.spade))
              .length;
          if (spadeCount > 0) {
            final bonus = spadeCount * 4;
            cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
            cur = _appendLog(cur, '异变·黑桃刺客：$spadeCount 张黑桃牌，本轮额外点数 +$bonus');
            _emitPlayerEvent(
              rt: rt,
              player: cur,
              timing: TriggerTiming.settlement,
              sourceName: '黑桃刺客',
              sourceSubtitle: '牌局异变效果触发',
              modifierId: RoundModifierId.spadeAssassin,
              effects: [
                TriggerEffectItem(
                  icon: TriggerEffectIcon.extraUp,
                  label: '$spadeCount 张黑桃手牌：本轮额外点数 +$bonus',
                ),
              ],
              extraDelta: bonus,
              overrideScore: resolvedBase,
            );
          }
          break;
        case RoundModifierId.emberAirdrop:
        case RoundModifierId.blindBoxTable:
        case RoundModifierId.goldTide:
        case RoundModifierId.enchantmentCarnival:
        case RoundModifierId.nightMarket:
          break;
      }
    }

    // 1.1 三位魔王：手牌恰好 J、Q、K 各 1 张 -> 点数变为 66，恢复 2 萝卜点（仅未爆牌）
    if (!cur.busted &&
        cur.hasBlessing(BlessingId.sanWeiMoWang) &&
        ScoreCalculator.isExactThreeDemonKings(initialHand)) {
      resolvedBase = 66;
      final healRes = healHpDetailed(cur, 2, rt.config, reason: '三位魔王加冕！点数→66');
      cur = healRes.player;
      final effects = <TriggerEffectItem>[
        const TriggerEffectItem(
          icon: TriggerEffectIcon.scoreSet,
          label: '当前点数变为 66',
        ),
        if (rt.config.isPointsFormat) ...[
          if (healRes.pointsGained > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.hp,
              label: '萝卜积分 +${healRes.pointsGained}',
            ),
          if (healRes.overflowGoldRequested > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: healRes.goldBlockedByGuZhu
                  ? '孤注一掷：无法获得溢出金块'
                  : '溢出折算 +${healRes.overflowGoldGained} 金块',
            ),
        ] else
          const TriggerEffectItem(
            icon: TriggerEffectIcon.hp,
            label: '恢复 2 萝卜点',
          ),
      ];
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '三位魔王',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.sanWeiMoWang,
        effects: effects,
        scoreBadgeText: '→66',
        overrideScore: resolvedBase,
      );
    }

    // 1.2 7的解放：未爆牌且点数恰好为 21 -> 翻倍（42）并额外 +3 金块
    if (!cur.busted &&
        cur.hasBlessing(BlessingId.qiDeJieFang) &&
        resolvedBase == 21) {
      resolvedBase *= 2;
      final prevGold = cur.gold;
      cur = addGold(cur, 3, reason: '7的解放：21 翻倍为 $resolvedBase');
      final gainedGold = cur.gold - prevGold;
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '7的解放',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.qiDeJieFang,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '点数翻倍（21 → $resolvedBase）',
          ),
          if (gainedGold > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +$gainedGold',
            ),
        ],
        scoreBadgeText: '×2',
        overrideScore: resolvedBase,
      );
    }

    // 1.2a 7的共鸣：手牌有 ≥ 3 张 7 -> 全部牌（手牌 + 抽牌堆 + 弃牌堆）每有 1 张 7，本轮额外点数 +2（排在 7的解放 后，不翻倍；爆牌跳过）
    if (!cur.busted && cur.hasBlessing(BlessingId.qiDeGongMing)) {
      final handSevens = initialHand.where((c) => c.isSeven).length;
      if (handSevens >= 3) {
        final totalSevens =
            handSevens +
            cur.drawPile.where((c) => c.isSeven).length +
            cur.discardedThisRound.where((c) => c.isSeven).length;
        final bonus = totalSevens * 2;
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        cur = _appendLog(cur, '7的共鸣：全部牌共 $totalSevens 张 7，本轮额外点数 +$bonus');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '7的共鸣',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.qiDeGongMing,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '共 $totalSevens 张 7，本轮额外点数 +$bonus',
            ),
          ],
          extraDelta: bonus,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.2b 7的僭越：未爆牌结算时，每次触发额外使本轮额外点数 +21（+21 / +42）
    if (!cur.busted &&
        cur.hasBlessing(BlessingId.qiDeJianYue) &&
        cur.sevenTransgressionCount > 0) {
      final count = cur.sevenTransgressionCount;
      final bonus = count * 21;
      cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
      cur = _appendLog(cur, '7的僭越：不管三七二十一！本轮触发 $count 次，本轮额外点数 +$bonus');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '7的僭越',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.qiDeJianYue,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '不管三七二十一！本轮额外点数 +$bonus',
          ),
        ],
        extraDelta: bonus,
        overrideScore: resolvedBase,
      );
    }

    // 1.3 簇拥：手牌每有 5 张，额外点数 +2（未爆牌），+2 金块
    if (cur.hasBlessing(BlessingId.cuYong)) {
      final stacks = initialHand.length ~/ 5;
      if (stacks > 0) {
        final bonus = stacks * 2;
        final prevGold = cur.gold;
        if (!cur.busted) {
          cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        }
        cur = addGold(
          cur,
          bonus,
          reason: cur.busted ? '簇拥' : '簇拥：额外 +$bonus 点',
        );
        final gainedGold = cur.gold - prevGold;
        final effects = <TriggerEffectItem>[
          if (!cur.busted)
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +$bonus',
            ),
          if (gainedGold > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +$gainedGold',
            ),
        ];
        if (effects.isNotEmpty) {
          _emitPlayerEvent(
            rt: rt,
            player: cur,
            timing: TriggerTiming.settlement,
            sourceName: '簇拥',
            sourceSubtitle: '结算祝福效果触发',
            blessingId: BlessingId.cuYong,
            effects: effects,
            extraDelta: cur.busted ? null : bonus,
            overrideScore: resolvedBase,
          );
        }
      }
    }

    // 1.4 末位之金：手牌达到上限（15 张），额外点数 +10（爆牌跳过）
    if (!cur.busted &&
        cur.hasBlessing(BlessingId.moWeiZhiJin) &&
        initialHand.length >= rt.config.defaultHandLimit) {
      cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + 10);
      cur = _appendLog(cur, '末位之金：满手牌额外 +10 点');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '末位之金',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.moWeiZhiJin,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +10',
          ),
        ],
        extraDelta: 10,
        overrideScore: resolvedBase,
      );
    }

    // 1.5 联姻（≥2 肖像分支）：额外 +3（未爆牌）、+3 金块
    if (cur.hasBlessing(BlessingId.lianYin) &&
        initialHand.where((c) => c.isFaceCard).length >= 2) {
      final prevGold = cur.gold;
      if (!cur.busted) {
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + 3);
      }
      cur = addGold(cur, 3, reason: cur.busted ? '联姻' : '联姻：额外 +3 点');
      final gainedGold = cur.gold - prevGold;
      final effects = <TriggerEffectItem>[
        if (!cur.busted)
          const TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +3',
          ),
        if (gainedGold > 0)
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: '巫术金块 +$gainedGold',
          ),
      ];
      if (effects.isNotEmpty) {
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '联姻',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.lianYin,
          effects: effects,
          extraDelta: cur.busted ? null : 3,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.6 消耗战：牌库中每有 3 张未抽出的牌，本轮额外点数 +1（爆牌跳过）
    if (!cur.busted && cur.hasBlessing(BlessingId.xiaoHaoZhan)) {
      final remaining = cur.drawPile.length;
      final bonus = remaining ~/ 3;
      if (bonus > 0) {
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        cur = _appendLog(cur, '消耗战：剩余 $remaining 张牌，额外 +$bonus 点');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '消耗战',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.xiaoHaoZhan,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +$bonus',
            ),
          ],
          extraDelta: bonus,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.7 “集群”：手牌所有牌花色相同 -> 额外 +6（未爆牌）、+4 金块
    if (cur.hasBlessing(BlessingId.jiQun) &&
        ScoreCalculator.isAllSameSuit(initialHand)) {
      final prevGold = cur.gold;
      if (!cur.busted) {
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + 6);
      }
      cur = addGold(cur, 4, reason: cur.busted ? '集群' : '集群：同花手牌额外 +6 点');
      final gainedGold = cur.gold - prevGold;
      final effects = <TriggerEffectItem>[
        if (!cur.busted)
          const TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +6',
          ),
        if (gainedGold > 0)
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: '巫术金块 +$gainedGold',
          ),
      ];
      if (effects.isNotEmpty) {
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '“集群”',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.jiQun,
          effects: effects,
          extraDelta: cur.busted ? null : 6,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.8 花车游行：手牌每有 1 种花色，本轮额外点数 +1（爆牌跳过）
    if (!cur.busted && cur.hasBlessing(BlessingId.huaCheYouXing)) {
      final suits = ScoreCalculator.maxDistinctSuitCount(initialHand);
      if (suits > 0) {
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + suits);
        cur = _appendLog(cur, '花车游行：$suits 种花色，额外 +$suits 点');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '花车游行',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.huaCheYouXing,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +$suits',
            ),
          ],
          extraDelta: suits,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.9 巨像越界：未爆牌结算时，手牌每有 1 张点数 ≥ 8 的数字牌 +4，本轮触发过越界停牌再 +12
    if (!cur.busted && cur.hasBlessing(BlessingId.juXiangYueJie)) {
      final heavyCount = initialHand.where(_isHeavyNumberCard).length;
      final overstepBonus = cur.colossusOverstepTriggeredThisRound ? 12 : 0;
      final bonus = heavyCount * 4 + overstepBonus;
      if (bonus > 0) {
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        final detail = cur.colossusOverstepTriggeredThisRound
            ? '$heavyCount 张 ≥8 数字牌 + 越界停牌奖励，本轮额外点数 +$bonus'
            : '$heavyCount 张 ≥8 数字牌，本轮额外点数 +$bonus';
        cur = _appendLog(cur, '巨像越界：$detail');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '巨像越界',
          sourceSubtitle: '附加祝福效果触发',
          blessingId: BlessingId.juXiangYueJie,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.extraUp, label: detail),
          ],
          extraDelta: bonus,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.10 万花叠影：未爆牌结算时，手牌每有 1 张「附术·多彩」牌 +3，≥ 6 张再 +10
    if (!cur.busted && cur.hasBlessing(BlessingId.wanHuaDieYing)) {
      final multiCount = initialHand.where((c) => c.isMulticolor).length;
      if (multiCount > 0) {
        final bonus = multiCount * 3 + (multiCount >= 6 ? 10 : 0);
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        final detail = multiCount >= 6
            ? '$multiCount 张多彩牌（满 6 张额外 +10），本轮额外点数 +$bonus'
            : '$multiCount 张多彩牌，本轮额外点数 +$bonus';
        cur = _appendLog(cur, '万花叠影：$detail');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '万花叠影',
          sourceSubtitle: '附加祝福效果触发',
          blessingId: BlessingId.wanHuaDieYing,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.extraUp, label: detail),
          ],
          extraDelta: bonus,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.11 “归一”：未爆牌结算时，牌库每清空 1 种其他花色（多彩牌不碍清空），本轮额外点数 +8（最多 +24）
    final guiYi = cur.getBlessing(BlessingId.guiYi);
    if (!cur.busted &&
        guiYi?.chosenSuit != null &&
        cur.permanentDeck.isNotEmpty) {
      final chosen = guiYi!.chosenSuit!;
      final clearedOtherSuits = CardSuit.values
          .where(
            (s) =>
                s != chosen &&
                cur.permanentDeck.every((c) => c.isMulticolor || c.suit != s),
          )
          .length;
      if (clearedOtherSuits > 0) {
        final bonus = clearedOtherSuits * 8;
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        cur = _appendLog(
          cur,
          '“归一”：牌库已清空 $clearedOtherSuits 种其他花色，本轮额外点数 +$bonus',
        );
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '“归一”',
          sourceSubtitle: '附加祝福效果触发',
          blessingId: BlessingId.guiYi,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '牌库已清空 $clearedOtherSuits 种其他花色，本轮额外点数 +$bonus',
            ),
          ],
          extraDelta: bonus,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.12 册封：未爆牌结算时，若手牌非空且全为肖像牌，本轮每抽到 1 张肖像牌额外 +2（最多 +24）
    if (!cur.busted &&
        cur.hasBlessing(BlessingId.ceFeng) &&
        initialHand.isNotEmpty &&
        initialHand.every((c) => c.isFaceCard) &&
        cur.faceCardsDrawnThisRound > 0) {
      final bonus = min(24, cur.faceCardsDrawnThisRound * 2);
      cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
      cur = _appendLog(
        cur,
        '册封：纯肖像手牌，本轮抽到 ${cur.faceCardsDrawnThisRound} 张肖像牌，本轮额外点数 +$bonus',
      );
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '册封',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.ceFeng,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label:
                '纯肖像手牌（本轮抽到 ${cur.faceCardsDrawnThisRound} 张肖像），本轮额外点数 +$bonus',
          ),
        ],
        extraDelta: bonus,
        overrideScore: resolvedBase,
      );
    }

    // 1.13 聚沙成塔：未爆牌结算时，按冻结手牌数取最高单档（14/+36、11/+22、8/+10）
    if (!cur.busted && cur.hasBlessing(BlessingId.juShaChengTa)) {
      final handCount = initialHand.length;
      final int bonus;
      if (handCount >= 14) {
        bonus = 36;
      } else if (handCount >= 11) {
        bonus = 22;
      } else if (handCount >= 8) {
        bonus = 10;
      } else {
        bonus = 0;
      }
      if (bonus > 0) {
        cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
        cur = _appendLog(cur, '聚沙成塔：手牌 $handCount 张，本轮额外点数 +$bonus');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '聚沙成塔',
          sourceSubtitle: '附加祝福效果触发',
          blessingId: BlessingId.juShaChengTa,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '手牌达到 $handCount 张，本轮额外点数 +$bonus',
            ),
          ],
          extraDelta: bonus,
          overrideScore: resolvedBase,
        );
      }
    }

    // 1.14 金本位：未爆牌结算时，按进入结算时冻结的金块数，每 1 金块额外 +1（最多 +25）
    if (!cur.busted &&
        cur.hasBlessing(BlessingId.jinBenWei) &&
        initialGold > 0) {
      final bonus = min(25, initialGold);
      cur = cur.copyWith(roundExtraPoints: cur.roundExtraPoints + bonus);
      cur = _appendLog(cur, '金本位：持有 $initialGold 金块，本轮额外点数 +$bonus');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '金本位',
        sourceSubtitle: '附加祝福效果触发',
        blessingId: BlessingId.jinBenWei,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '持有 $initialGold 巫术金块，本轮额外点数 +$bonus',
          ),
        ],
        extraDelta: bonus,
        overrideScore: resolvedBase,
      );
    }

    return (player: cur, basePoints: resolvedBase);
  }

  /// Sub-stage 3 of [onSettlePlayer]: cross-round economy, permanent limit buffs,
  /// and deck/card mutations. All hand predicates read the frozen [settledHand]
  /// snapshot produced by Sub-stage 1.
  static PlayerState _applySettlementEconomyAndDeck({
    required PlayerState player,
    required List<PlayingCard> settledHand,
    required int basePoints,
    required bool qiDePengZhangDeleted,
    required BlessingRuntime rt,
  }) {
    var cur = player;
    final initialHand = settledHand;

    // 2.1 众王之礼：手牌每有 1 张肖像牌，获得 2 巫术金块
    if (cur.hasBlessing(BlessingId.zhongWangZhiLi)) {
      final faces = initialHand.where((c) => c.isFaceCard).length;
      if (faces > 0) {
        final prevGold = cur.gold;
        cur = addGold(cur, faces * 2, reason: '众王之礼');
        final gainedGold = cur.gold - prevGold;
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '众王之礼',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.zhongWangZhiLi,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: gainedGold > 0 ? '巫术金块 +$gainedGold' : '无法获得金块',
            ),
          ],
          overrideScore: basePoints,
        );
      }
    }

    // 2.2 金块增殖：结算时 +3 巫术金块
    if (cur.hasBlessing(BlessingId.jinKuaiZengZhi)) {
      final prevGold = cur.gold;
      cur = addGold(cur, 3, reason: '金块增殖');
      final gainedGold = cur.gold - prevGold;
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '金块增殖',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.jinKuaiZengZhi,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: gainedGold > 0 ? '巫术金块 +$gainedGold' : '无法获得金块',
          ),
        ],
        overrideScore: basePoints,
      );
    }

    // 2.3 昭示规则：手牌 ≥3 方片 -> 永久点数上限 +1
    if (cur.hasBlessing(BlessingId.zhaoShiGuiZe) &&
        initialHand.where((c) => c.matchesSuit(CardSuit.diamond)).length >= 3) {
      cur = cur.copyWith(permanentLimitBonus: cur.permanentLimitBonus + 1);
      cur = _appendLog(cur, '昭示规则：永久点数上限 +1');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '昭示规则',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.zhaoShiGuiZe,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '永久点数上限 +1',
          ),
        ],
        limitDelta: 1,
        overrideScore: basePoints,
      );
    }

    // 3.4 7的膨胀（纯 7 分支）：手牌只有 7（且非空、未在阶段 1 触发删牌）-> 获得 2 张带随机附术的 7
    if (!qiDePengZhangDeleted &&
        cur.hasBlessing(BlessingId.qiDePengZhang) &&
        initialHand.isNotEmpty &&
        initialHand.every((c) => c.isSeven)) {
      cur = _appendLog(cur, '7的膨胀：纯 7 手牌，获得 2 张附术 7');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '7的膨胀',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.qiDePengZhang,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '获得 2 张带随机附术的 7',
          ),
        ],
        overrideScore: basePoints,
      );
      for (int i = 0; i < 2; i++) {
        cur = gainCard(
          cur,
          rt.createRandomCard(
            rank: CardRank.seven,
            enchantment: rt.randomEnchantment(),
          ),
          rt,
          eventTiming: TriggerTiming.settlement,
          emitEvents: true,
          overrideScore: basePoints,
        );
      }
    }

    // 2.5 联姻（<2 肖像分支）：随机将牌库 1 张牌变为随机肖像牌
    if (cur.hasBlessing(BlessingId.lianYin) &&
        initialHand.where((c) => c.isFaceCard).length < 2) {
      final nonFaces = cur.permanentDeck.where((c) => !c.isFaceCard).toList();
      final pool = nonFaces.isNotEmpty ? nonFaces : cur.permanentDeck;
      if (pool.isNotEmpty) {
        final picked = pool[rt.rng.nextInt(pool.length)];
        final newFace = rt.randomFaceRank();
        cur = _mutateCardById(
          cur,
          picked.id,
          (c) => c.copyWith(rank: newFace, clearNumberValueOverride: true),
          mutateHand: false,
        );
        final changeText =
            '牌库 ${picked.suit.symbol}${picked.displayLabel} 转化为 ${picked.suit.symbol}${newFace.label}';
        cur = _appendLog(cur, '联姻：将$changeText');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '联姻',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.lianYin,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.card, label: changeText),
          ],
          overrideScore: basePoints,
        );
      }
    }

    // 2.6 众魂：手牌 ≥4，为每张手牌随机赋予一种附术
    if (cur.hasBlessing(BlessingId.zhongHun) && initialHand.length >= 4) {
      final handBefore = cur.hand;
      for (final card in initialHand) {
        final ench = rt.randomEnchantment();
        cur = _mutateCardById(
          cur,
          card.id,
          (c) => c.copyWith(enchantment: ench),
        );
      }
      cur = _appendLog(cur, '众魂：为 ${initialHand.length} 张手牌随机附术');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '众魂',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.zhongHun,
        cardMutations: _diffHandMutations(handBefore, cur.hand),
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.enchant,
            label: '为 ${initialHand.length} 张手牌随机赋予附术',
          ),
        ],
        overrideScore: basePoints,
      );
    }

    // 2.7 7的执着：手牌有 7 -> 赋予牌库随机 1 张牌附术·回溯
    if (cur.hasBlessing(BlessingId.qiDeZhiZhuo) &&
        initialHand.any((c) => c.isSeven) &&
        cur.permanentDeck.isNotEmpty) {
      final handBefore = cur.hand;
      cur = _enchantRandomDeckCard(cur, CardEnchantment.retrospect, rt, '7的执着');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '7的执着',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.qiDeZhiZhuo,
        cardMutations: _diffHandMutations(handBefore, cur.hand),
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.enchant,
            label: '牌库随机 1 张牌获得「附术·回溯」',
          ),
        ],
        overrideScore: basePoints,
      );
    }

    // 2.8 7的赠物：手牌有 7 -> +2 金；若 ≥2 张 7 -> 赋予手牌所有 7 附术·黄金
    // Runs after 众魂 so targeted 黄金 on 7s is never overwritten by random enchants.
    if (cur.hasBlessing(BlessingId.qiDeZengWu)) {
      final sevens = initialHand.where((c) => c.isSeven).toList();
      if (sevens.isNotEmpty) {
        final handBefore = cur.hand;
        final prevGold = cur.gold;
        cur = addGold(cur, 2, reason: '7的赠物');
        final gainedGold = cur.gold - prevGold;
        final effects = <TriggerEffectItem>[
          if (gainedGold > 0)
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +$gainedGold',
            ),
        ];
        if (sevens.length >= 2) {
          for (final s in sevens) {
            cur = _mutateCardById(
              cur,
              s.id,
              (c) => c.copyWith(enchantment: CardEnchantment.gold),
            );
          }
          cur = _appendLog(cur, '7的赠物：手牌所有 7 获得附术·黄金');
          effects.add(
            const TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '手牌所有 7 获得「附术·黄金」',
            ),
          );
        }
        if (effects.isNotEmpty) {
          _emitPlayerEvent(
            rt: rt,
            player: cur,
            timing: TriggerTiming.settlement,
            sourceName: '7的赠物',
            sourceSubtitle: '结算祝福效果触发',
            blessingId: BlessingId.qiDeZengWu,
            cardMutations: _diffHandMutations(handBefore, cur.hand),
            effects: effects,
            overrideScore: basePoints,
          );
        }
      }
    }

    // 2.9 昭示赤诚：手牌 ≥3 红桃 -> 牌库随机 1 张附术·多彩
    if (cur.hasBlessing(BlessingId.zhaoShiChiCheng) &&
        initialHand.where((c) => c.matchesSuit(CardSuit.heart)).length >= 3 &&
        cur.permanentDeck.isNotEmpty) {
      final handBefore = cur.hand;
      cur = _enchantRandomDeckCard(cur, CardEnchantment.multicolor, rt, '昭示赤诚');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '昭示赤诚',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.zhaoShiChiCheng,
        cardMutations: _diffHandMutations(handBefore, cur.hand),
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.enchant,
            label: '牌库随机 1 张牌获得「附术·多彩」',
          ),
        ],
        overrideScore: basePoints,
      );
    }

    // 2.10 昭示哀悼：手牌 ≥3 黑桃 -> 牌库随机 2 张数字牌点数 -1
    if (cur.hasBlessing(BlessingId.zhaoShiAiDao) &&
        initialHand.where((c) => c.matchesSuit(CardSuit.spade)).length >= 3) {
      final nums = cur.permanentDeck.where((c) => c.isNumberCard).toList()
        ..shuffle(rt.rng);
      final changedLabels = <String>[];
      for (final target in nums.take(2)) {
        final shifted = target.shiftNumberValue(-1);
        changedLabels.add(
          '${target.suit.symbol}${target.displayLabel}→${shifted.suit.symbol}${shifted.displayLabel}',
        );
        cur = _mutateCardById(
          cur,
          target.id,
          (c) => c.shiftNumberValue(-1),
          mutateHand: false,
        );
      }
      if (nums.isNotEmpty) {
        final count = min(2, nums.length);
        final detail = changedLabels.join('、');
        cur = _appendLog(cur, '昭示哀悼：牌库 $count 张数字牌点数 -1（$detail）');
        _emitPlayerEvent(
          rt: rt,
          player: cur,
          timing: TriggerTiming.settlement,
          sourceName: '昭示哀悼',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.zhaoShiAiDao,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreDown,
              label: '牌库 $count 张数字牌点数 -1（$detail）',
            ),
          ],
          overrideScore: basePoints,
        );
      }
    }

    // 2.11 昭示奔放：手牌 ≥3 梅花 -> 获得 1 张带多彩的 A
    if (cur.hasBlessing(BlessingId.zhaoShiBenFang) &&
        initialHand.where((c) => c.matchesSuit(CardSuit.club)).length >= 3) {
      cur = _appendLog(cur, '昭示奔放：获得 1 张多彩 A');
      _emitPlayerEvent(
        rt: rt,
        player: cur,
        timing: TriggerTiming.settlement,
        sourceName: '昭示奔放',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.zhaoShiBenFang,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '获得 1 张带「附术·多彩」的 A',
          ),
        ],
        overrideScore: basePoints,
      );
      cur = gainCard(
        cur,
        rt.createRandomCard(
          rank: CardRank.ace,
          enchantment: CardEnchantment.multicolor,
        ),
        rt,
        eventTiming: TriggerTiming.settlement,
        emitEvents: true,
        overrideScore: basePoints,
      );
    }

    return cur;
  }

  // =========================================================================
  // HOOK 5: ON ENTER SHOP
  // =========================================================================
  static PlayerState onEnterShop(PlayerState p, BlessingRuntime rt) {
    var cur = p;

    if (cur.hasBlessing(BlessingId.shiFuZhe)) {
      cur = _triggerShiFuZhe(cur, rt);
    }
    if (cur.hasBlessing(BlessingId.qiDeZhiZhuo)) {
      final res = _transformRandomDeckCardToSeven(cur, rt, mutateHand: false);
      cur = res.player;
      final detail = res.before != null && res.after != null
          ? '${res.before!.suit.symbol}${res.before!.displayLabel} → ${res.after!.suit.symbol}7'
          : '1 张牌库牌变为 7';
      cur = _appendLog(cur, '7的执着：进店将牌库 $detail');
    }
    if (cur.hasBlessing(BlessingId.qiDeYinLi)) {
      cur = _triggerQiDeYinLi(cur);
    }
    final bianXing = cur.getBlessing(BlessingId.bianXing);
    if (bianXing?.chosenSuit != null) {
      cur = _triggerBianXing(cur, bianXing!.chosenSuit!, rt);
    }
    if (cur.hasBlessing(BlessingId.huaCheYouXing)) {
      cur = _enchantRandomDeckCard(cur, CardEnchantment.multicolor, rt, '花车游行');
    }
    if (cur.hasBlessing(BlessingId.yongXuZhiPiao)) {
      cur = _triggerYongXuZhiPiao(cur, rt);
    }

    return cur;
  }

  // =========================================================================
  // HOOK 6: ON SHOP PURCHASE (消费主义)
  // =========================================================================
  static PlayerState onShopPurchase(PlayerState p, BlessingRuntime rt) {
    if (!p.hasBlessing(BlessingId.xiaoFeiZhuYi)) return p;
    if (rt.rng.nextBool()) {
      final updated = p.copyWith(
        permanentExtraPoints: p.permanentExtraPoints + 1,
      );
      return _appendLog(updated, '消费主义触发：永久额外点数 +1');
    }
    return p;
  }

  // =========================================================================
  // SHARED HELPERS
  // =========================================================================
  static PlayerState _triggerShiFuZhe(PlayerState p, BlessingRuntime rt) {
    var cur = p.copyWith(permanentLimitBonus: p.permanentLimitBonus + 2);
    final ten = rt.createRandomCard(
      rank: CardRank.ten,
      enchantment: rt.randomEnchantment(),
    );
    cur = gainCard(cur, ten, rt);
    return _appendLog(cur, '食腐者：永久上限 +2，获得附术 10');
  }

  static PlayerState _triggerQiDeYinLi(PlayerState p) {
    final nextDeck = [
      for (final c in p.permanentDeck)
        if (c.isNumberCard && c.effectiveValue < 7)
          c.shiftNumberValue(1)
        else if (c.isNumberCard && c.effectiveValue > 7)
          c.shiftNumberValue(-1)
        else
          c,
    ];
    return _appendLog(
      p.copyWith(permanentDeck: nextDeck),
      '7的引力：所有数字牌向 7 靠拢 1 点',
    );
  }

  static PlayerState _triggerBianXing(
    PlayerState p,
    CardSuit suit,
    BlessingRuntime rt,
  ) {
    var cur = p.copyWith(permanentLimitBonus: p.permanentLimitBonus + 1);
    final candidates = cur.permanentDeck
        .where((c) => !c.matchesSuit(suit))
        .toList();
    final pool = candidates.isNotEmpty ? candidates : cur.permanentDeck;
    if (pool.isNotEmpty) {
      final target = pool[rt.rng.nextInt(pool.length)];
      cur = _mutateCardById(cur, target.id, (c) => c.copyWith(suit: suit));
    }
    return _appendLog(cur, '变形：永久上限 +1，1 张牌变为${suit.label}');
  }

  static PlayerState _triggerYongXuZhiPiao(PlayerState p, BlessingRuntime rt) {
    return _enchantRandomDeckCard(p, CardEnchantment.gold, rt, '永续支票');
  }

  static ({
    PlayerState player,
    PlayingCard? before,
    PlayingCard? after,
    bool deferredToNextRound,
  })
  _transformRandomDeckCardToSeven(
    PlayerState p,
    BlessingRuntime rt, {
    bool excludeHandFirst = false,
    bool mutateHand = true,
  }) {
    final handIds = p.hand.map((c) => c.id).toSet();
    final drawIds = p.drawPile.map((c) => c.id).toSet();
    List<PlayingCard> pool;
    if (excludeHandFirst) {
      final drawNonSevens = p.permanentDeck
          .where((c) => !c.isSeven && drawIds.contains(c.id))
          .toList();
      final offHandNonSevens = p.permanentDeck
          .where((c) => !c.isSeven && !handIds.contains(c.id))
          .toList();
      final allNonSevens = p.permanentDeck.where((c) => !c.isSeven).toList();
      final drawAny = p.permanentDeck
          .where((c) => drawIds.contains(c.id))
          .toList();
      final offHandAny = p.permanentDeck
          .where((c) => !handIds.contains(c.id))
          .toList();
      if (drawNonSevens.isNotEmpty) {
        pool = drawNonSevens;
      } else if (offHandNonSevens.isNotEmpty) {
        pool = offHandNonSevens;
      } else if (allNonSevens.isNotEmpty) {
        pool = allNonSevens;
      } else if (drawAny.isNotEmpty) {
        pool = drawAny;
      } else if (offHandAny.isNotEmpty) {
        pool = offHandAny;
      } else {
        pool = p.permanentDeck;
      }
    } else {
      final nonSevens = p.permanentDeck.where((c) => !c.isSeven).toList();
      pool = nonSevens.isNotEmpty ? nonSevens : p.permanentDeck;
    }
    if (pool.isEmpty) {
      return (player: p, before: null, after: null, deferredToNextRound: false);
    }
    final picked = pool[rt.rng.nextInt(pool.length)];
    final transformed = picked.copyWith(
      rank: CardRank.seven,
      clearNumberValueOverride: true,
    );
    final deferred = !mutateHand && handIds.contains(picked.id);
    final updated = _mutateCardById(
      p,
      picked.id,
      (c) => c.copyWith(rank: CardRank.seven, clearNumberValueOverride: true),
      mutateHand: mutateHand,
    );
    return (
      player: updated,
      before: picked,
      after: transformed,
      deferredToNextRound: deferred,
    );
  }

  static PlayerState _enchantRandomDeckCard(
    PlayerState p,
    CardEnchantment ench,
    BlessingRuntime rt,
    String sourceName,
  ) {
    final unenchanted = p.permanentDeck
        .where((c) => c.enchantment != ench)
        .toList();
    final pool = unenchanted.isNotEmpty ? unenchanted : p.permanentDeck;
    if (pool.isEmpty) return p;
    final picked = pool[rt.rng.nextInt(pool.length)];
    final updated = _mutateCardById(
      p,
      picked.id,
      (c) => c.copyWith(enchantment: ench),
    );
    return _appendLog(
      updated,
      '$sourceName：赋予 ${picked.displayLabel} 附术·${ench.label}',
    );
  }
}
