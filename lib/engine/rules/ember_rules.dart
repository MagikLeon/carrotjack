import 'dart:math';

import '../config/game_balance_config.dart';
import '../models/card_model.dart';
import '../models/player_model.dart';
import '../models/trigger_event.dart';
import 'blessing_effects.dart';
import 'score_calculator.dart';

/// Pure Dart rules for the Reverie-exclusive 「附术·火种」 (`CardEnchantment.ember`).
///
/// Covers:
/// - Tier-to-limit-penalty bidirectional mapping (`-1 / -3 / -5`)
/// - Global (<= 2) & per-player (<= 1) deduplicated ember counting across alive seats
/// - Round-start anti-bury shuffle placing ember cards within the top 6 of drawPile
/// - Post-bust resolution: non-bust reward + 3-tier fallback pass (skipping top
///   draw card of opponents still pending in `revealDrawQueue` this step) / tier-3
///   defuse, and bust explosion destruction + opponent gold compensation
class EmberRules {
  EmberRules._();

  /// Returns the round point-limit penalty magnitude for an ember of [tier] (`1..3`):
  /// Tier 1 -> `1` (`-1`), Tier 2 -> `3` (`-3`), Tier 3 -> `5` (`-5`).
  static int limitPenaltyForTier(int tier) {
    return switch (tier.clamp(1, 3)) {
      1 => 1,
      2 => 3,
      _ => 5,
    };
  }

  /// Maps a negative ember consume event [limitDelta] back to its tier (`1..3`):
  /// `-1` -> `1`, `-3` -> `2`, `-5` -> `3`.
  static int tierFromLimitDelta(int limitDelta) {
    final penalty = -limitDelta;
    if (penalty >= 5) return 3;
    if (penalty >= 3) return 2;
    return 1;
  }

  /// Collects unique card IDs carrying [CardEnchantment.ember] held by [player]
  /// across permanentDeck, hand, drawPile, and discardedThisRound.
  static Set<String> playerEmberIds(PlayerState player) {
    final ids = <String>{};
    for (final c in player.permanentDeck) {
      if (c.isEmber) ids.add(c.id);
    }
    for (final c in player.hand) {
      if (c.isEmber) ids.add(c.id);
    }
    for (final c in player.drawPile) {
      if (c.isEmber) ids.add(c.id);
    }
    for (final c in player.discardedThisRound) {
      if (c.isEmber) ids.add(c.id);
    }
    return ids;
  }

  /// Number of unique ember cards currently held by [player].
  static int playerEmberCount(PlayerState player) =>
      playerEmberIds(player).length;

  /// Whether [player] currently holds at least one ember card.
  static bool playerHasEmber(PlayerState player) =>
      playerEmberIds(player).isNotEmpty;

  /// Total unique ember cards currently held across all alive players.
  static int globalEmberCount(List<PlayerState> players) {
    final ids = <String>{};
    for (final p in players) {
      if (!p.isAlive) continue;
      ids.addAll(playerEmberIds(p));
    }
    return ids.length;
  }

  /// Whether [player] is allowed to acquire a new ember card from shop sources.
  static bool canPlayerGainEmber({
    required PlayerState player,
    required List<PlayerState> allPlayers,
    required GameBalanceConfig config,
  }) {
    if (!config.isEmberEnabled || !player.isAlive) return false;
    if (playerEmberCount(player) >= config.maxPlayerEmbers) return false;
    if (globalEmberCount(allPlayers) >= config.maxGlobalEmbers) return false;
    return true;
  }

  /// Returns the localized disabled reason for 「赋予附术·火种」 in 《附术变化》,
  /// or `null` when [player] can legally acquire an ember (or when ember is not enabled).
  static String? shopEmberDisabledReason({
    required PlayerState player,
    required List<PlayerState> allPlayers,
    required GameBalanceConfig config,
  }) {
    if (!config.isEmberEnabled) return null;
    if (playerEmberCount(player) >= config.maxPlayerEmbers) {
      return '已持有火种';
    }
    if (globalEmberCount(allPlayers) >= config.maxGlobalEmbers) {
      return '全桌已满 ${config.maxGlobalEmbers} 颗';
    }
    return null;
  }

  /// Ensures any ember card in a shuffled [drawPile] longer than [topWindow]
  /// is randomly swapped into indices `0 .. topWindow - 1` so it is never buried.
  /// Returns [drawPile] without consuming [rng] when no ember is buried.
  static List<PlayingCard> applyAntiBuryShuffle(
    List<PlayingCard> drawPile,
    Random rng, {
    int topWindow = 6,
  }) {
    if (topWindow <= 0 || drawPile.length <= topWindow) {
      return drawPile;
    }

    final buriedIndices = <int>[];
    for (int i = topWindow; i < drawPile.length; i++) {
      if (drawPile[i].isEmber) {
        buriedIndices.add(i);
      }
    }
    if (buriedIndices.isEmpty) {
      return drawPile;
    }

    final pile = [...drawPile];
    final topNonEmberSlots = <int>[
      for (int i = 0; i < topWindow; i++)
        if (!pile[i].isEmber) i,
    ]..shuffle(rng);

    for (
      int k = 0;
      k < buriedIndices.length && k < topNonEmberSlots.length;
      k++
    ) {
      final from = buriedIndices[k];
      final to = topNonEmberSlots[k];
      final tmp = pile[to];
      pile[to] = pile[from];
      pile[from] = tmp;
    }
    return pile;
  }

  /// Resolves the post-bust outcome of a consumed ember card immediately after
  /// 3-tier bust hooks (`_evaluateBustHooks`) finish.
  ///
  /// - Non-bust (`!carrier.busted`, including saves by bust-prevention blessings):
  ///   - Tier 1: +2 gold (+2 extra under 《火种空投》), pass as Tier 2
  ///   - Tier 2: +3 gold (+2 extra under 《火种空投》), +3 extra points, pass as Tier 3
  ///   - Tier 3: +4 gold (+2 extra under 《火种空投》), +8 extra points, defuse & destroy
  /// - Bust (`carrier.busted`):
  ///   - No reward, ember destroyed
  ///   - Tier 2: other alive opponents each gain +1 gold
  ///   - Tier 3: other alive opponents each gain +2 gold
  static List<PlayerState> resolveAfterBustCheck({
    required List<PlayerState> players,
    required int carrierIndex,
    required int emberTier,
    required BlessingRuntime rt,
    bool emberAirdropActive = false,
    Set<int> pendingRevealDrawSeats = const {},
  }) {
    final tier = emberTier.clamp(1, 3);
    final all = [...players];
    var carrier = all[carrierIndex];

    if (carrier.busted) {
      return _resolveBustExplosion(
        all: all,
        carrierIndex: carrierIndex,
        tier: tier,
        rt: rt,
      );
    }

    // Non-bust survival reward
    final baseGold = switch (tier) {
      1 => 2,
      2 => 3,
      _ => 4,
    };
    final goldReward = baseGold + (emberAirdropActive ? 2 : 0);
    final extraPointsReward = switch (tier) {
      1 => 0,
      2 => 3,
      _ => 8,
    };

    final prevGold = carrier.gold;
    carrier = BlessingEffects.addGold(
      carrier,
      goldReward,
      reason: tier >= 3 ? '火种（3 阶）极限拆弹' : '火种（$tier 阶）未爆传递',
    );
    final gainedGold = carrier.gold - prevGold;

    if (extraPointsReward > 0) {
      carrier = carrier.copyWith(
        roundExtraPoints: carrier.roundExtraPoints + extraPointsReward,
      );
      carrier = _appendLog(carrier, '火种（$tier 阶）奖励：本轮额外点数 +$extraPointsReward');
    }

    final effects = <TriggerEffectItem>[
      if (gainedGold > 0)
        TriggerEffectItem(
          icon: TriggerEffectIcon.gold,
          label: '巫术金块 +$gainedGold',
        )
      else
        const TriggerEffectItem(
          icon: TriggerEffectIcon.gold,
          label: '孤注一掷生效：无法获得金块',
        ),
      if (extraPointsReward > 0)
        TriggerEffectItem(
          icon: TriggerEffectIcon.extraUp,
          label: '本轮额外点数 +$extraPointsReward',
        ),
    ];

    if (tier >= 3) {
      // Tier 3 extreme defuse: destroy & release global cap
      carrier = _appendLog(carrier, '3 阶火种极限拆弹成功，原地销毁释放名额');
      effects.add(
        const TriggerEffectItem(
          icon: TriggerEffectIcon.enchant,
          label: '3 阶火种极限拆弹并销毁',
        ),
      );
      all[carrierIndex] = carrier;
      _emitEmberOutcomeEvent(
        rt: rt,
        carrier: carrier,
        sourceSubtitle: '3 阶火种极限拆弹',
        effects: effects,
        extraDelta: extraPointsReward > 0 ? extraPointsReward : null,
      );
      return all;
    }

    // Tier 1 -> 2, Tier 2 -> 3: soft-random pass to an eligible opponent
    final nextTier = tier + 1;
    all[carrierIndex] = carrier;
    final passRes = _passEmberToOpponent(
      players: all,
      carrierIndex: carrierIndex,
      nextTier: nextTier,
      rt: rt,
      pendingRevealDrawSeats: pendingRevealDrawSeats,
    );

    if (passRes.targetIndex == null) {
      carrier = _appendLog(all[carrierIndex], '无合适目标，火种安全熄灭');
      all[carrierIndex] = carrier;
      effects.add(
        const TriggerEffectItem(
          icon: TriggerEffectIcon.enchant,
          label: '无合适目标，火种安全熄灭',
        ),
      );
      _emitEmberOutcomeEvent(
        rt: rt,
        carrier: carrier,
        sourceSubtitle: '$tier 阶火种安全熄灭',
        effects: effects,
        extraDelta: extraPointsReward > 0 ? extraPointsReward : null,
      );
      return all;
    }

    final targetIdx = passRes.targetIndex!;
    final targetName = passRes.players[targetIdx].name;
    final nextAll = [...passRes.players];
    nextAll[carrierIndex] = _appendLog(
      nextAll[carrierIndex],
      '火种升至 $nextTier 阶传向 $targetName',
    );
    effects.add(
      TriggerEffectItem(
        icon: TriggerEffectIcon.enchant,
        label: '升至 $nextTier 阶传向 $targetName',
      ),
    );
    _emitEmberOutcomeEvent(
      rt: rt,
      carrier: nextAll[carrierIndex],
      sourceSubtitle: '火种升至 $nextTier 阶传出',
      effects: effects,
      extraDelta: extraPointsReward > 0 ? extraPointsReward : null,
    );
    return nextAll;
  }

  static List<PlayerState> _resolveBustExplosion({
    required List<PlayerState> all,
    required int carrierIndex,
    required int tier,
    required BlessingRuntime rt,
  }) {
    final opponentGold = switch (tier) {
      1 => 0,
      2 => 1,
      _ => 2,
    };

    var carrier = all[carrierIndex];
    int rewardedOpponents = 0;
    if (opponentGold > 0) {
      for (int i = 0; i < all.length; i++) {
        if (i == carrierIndex || !all[i].isAlive) continue;
        all[i] = BlessingEffects.addGold(
          all[i],
          opponentGold,
          reason: '${carrier.name}的 $tier 阶火种炸膛',
        );
        rewardedOpponents++;
      }
    }

    final logText = opponentGold > 0 && rewardedOpponents > 0
        ? '$tier 阶火种炸膛销毁，其余存活对手各 +$opponentGold 金块'
        : '$tier 阶火种炸膛销毁';
    carrier = _appendLog(carrier, logText);
    all[carrierIndex] = carrier;

    final effects = <TriggerEffectItem>[
      TriggerEffectItem(
        icon: TriggerEffectIcon.bust,
        label: '$tier 阶火种炸膛销毁（无奖励）',
      ),
      if (opponentGold > 0 && rewardedOpponents > 0)
        TriggerEffectItem(
          icon: TriggerEffectIcon.gold,
          label: '其余存活对手各得 +$opponentGold 金块',
        ),
    ];

    _emitEmberOutcomeEvent(
      rt: rt,
      carrier: carrier,
      sourceSubtitle: '$tier 阶火种炸膛',
      effects: effects,
    );
    return all;
  }

  /// Passes a [nextTier] ember onto a random eligible opponent using 3-tier
  /// fallback card selection without ever overwriting existing enchantments.
  ///
  /// Opponents still pending in [pendingRevealDrawSeats] this step have their
  /// imminent top draw card (`drawPile[0]`) excluded from both eligibility and
  /// card selection to prevent same-step clockwise chain detonations.
  static ({List<PlayerState> players, int? targetIndex, String? cardId})
  _passEmberToOpponent({
    required List<PlayerState> players,
    required int carrierIndex,
    required int nextTier,
    required BlessingRuntime rt,
    Set<int> pendingRevealDrawSeats = const {},
  }) {
    if (globalEmberCount(players) >= rt.config.maxGlobalEmbers) {
      return (players: players, targetIndex: null, cardId: null);
    }

    final carrierId = players[carrierIndex].id;
    final eligibleIndices = <int>[];
    for (int i = 0; i < players.length; i++) {
      final other = players[i];
      if (other.id == carrierId || !other.isAlive) continue;
      if (playerEmberCount(other) >= rt.config.maxPlayerEmbers) continue;
      final skipTop = _shouldSkipPendingTopDraw(other, pendingRevealDrawSeats);
      if (!_hasEligiblePassCard(other, skipTopDrawCard: skipTop)) continue;
      eligibleIndices.add(i);
    }

    if (eligibleIndices.isEmpty) {
      return (players: players, targetIndex: null, cardId: null);
    }

    final targetIndex = eligibleIndices[rt.rng.nextInt(eligibleIndices.length)];
    final target = players[targetIndex];
    final skipTop = _shouldSkipPendingTopDraw(target, pendingRevealDrawSeats);
    final chosenCardId = pickPassTargetCardId(
      target,
      rt.rng,
      skipTopDrawCard: skipTop,
    );
    if (chosenCardId == null) {
      return (players: players, targetIndex: null, cardId: null);
    }

    final updatedTarget = _appendLog(
      applyEmberToCard(target, chosenCardId, nextTier),
      '收到 ${players[carrierIndex].name} 传来的 $nextTier 阶附术·火种',
    );
    final nextPlayers = [...players];
    nextPlayers[targetIndex] = updatedTarget;
    return (
      players: nextPlayers,
      targetIndex: targetIndex,
      cardId: chosenCardId,
    );
  }

  static bool _shouldSkipPendingTopDraw(
    PlayerState target,
    Set<int> pendingRevealDrawSeats,
  ) {
    return !target.stood &&
        !target.busted &&
        pendingRevealDrawSeats.contains(target.seatIndex);
  }

  static bool _hasEligiblePassCard(
    PlayerState target, {
    required bool skipTopDrawCard,
  }) {
    final excludedTopId = skipTopDrawCard && target.drawPile.isNotEmpty
        ? target.drawPile.first.id
        : null;
    return target.permanentDeck.any(
      (c) => c.enchantment == null && c.id != excludedTopId,
    );
  }

  /// 3-tier fallback card selection on [target] (strictly `enchantment == null`):
  /// - When [skipTopDrawCard] is `false` (already drew / stood this step):
  ///   1. Random unenchanted non-temporary card within `drawPile[0..2]`
  ///   2. Random unenchanted non-temporary card within `drawPile[3..]`
  ///   3. Random unenchanted card within `permanentDeck` (deferred to next round)
  /// - When [skipTopDrawCard] is `true` (still queued in `revealDrawQueue` to
  ///   flip `drawPile[0]` later this same step):
  ///   1. Random unenchanted non-temporary card within `drawPile[1..3]`
  ///   2. Random unenchanted non-temporary card within `drawPile[4..]`
  ///   3. Random unenchanted card within `permanentDeck` excluding `drawPile.first.id`
  static String? pickPassTargetCardId(
    PlayerState target,
    Random rng, {
    bool skipTopDrawCard = false,
  }) {
    final permIds = target.permanentDeck.map((c) => c.id).toSet();
    final excludedTopId = skipTopDrawCard && target.drawPile.isNotEmpty
        ? target.drawPile.first.id
        : null;
    final startIdx = excludedTopId != null ? 1 : 0;

    // Tier 1: top 3 eligible slots (`drawPile[0..2]` or `drawPile[1..3]`)
    final topLimit = min(startIdx + 3, target.drawPile.length);
    final tier1 = <PlayingCard>[
      for (int i = startIdx; i < topLimit; i++)
        if (target.drawPile[i].enchantment == null &&
            !target.drawPile[i].isTemporary &&
            permIds.contains(target.drawPile[i].id) &&
            target.drawPile[i].id != excludedTopId)
          target.drawPile[i],
    ];
    if (tier1.isNotEmpty) {
      return tier1[rng.nextInt(tier1.length)].id;
    }

    // Tier 2: remainder of drawPile (`drawPile[3..]` or `drawPile[4..]`)
    final tier2 = <PlayingCard>[
      for (int i = topLimit; i < target.drawPile.length; i++)
        if (target.drawPile[i].enchantment == null &&
            !target.drawPile[i].isTemporary &&
            permIds.contains(target.drawPile[i].id) &&
            target.drawPile[i].id != excludedTopId)
          target.drawPile[i],
    ];
    if (tier2.isNotEmpty) {
      return tier2[rng.nextInt(tier2.length)].id;
    }

    // Tier 3: remaining unenchanted cards in permanentDeck (takes effect next round,
    // still excluding the pending top draw card so it cannot loop back onto drawPile[0]).
    final tier3 = target.permanentDeck
        .where((c) => c.enchantment == null && c.id != excludedTopId)
        .toList(growable: false);
    if (tier3.isNotEmpty) {
      return tier3[rng.nextInt(tier3.length)].id;
    }

    return null;
  }

  /// Applies [CardEnchantment.ember] with [tier] (`1..3`) onto [cardId] in
  /// [target]'s `permanentDeck` and `drawPile` (never mutating current `hand`).
  static PlayerState applyEmberToCard(
    PlayerState target,
    String cardId,
    int tier,
  ) {
    final clampedTier = tier.clamp(1, 3);
    final nextDeck = [
      for (final c in target.permanentDeck)
        c.id == cardId
            ? c.copyWith(
                enchantment: CardEnchantment.ember,
                emberTier: clampedTier,
              )
            : c,
    ];
    final nextDrawPile = [
      for (final c in target.drawPile)
        c.id == cardId
            ? c.copyWith(
                enchantment: CardEnchantment.ember,
                emberTier: clampedTier,
              )
            : c,
    ];
    return target.copyWith(permanentDeck: nextDeck, drawPile: nextDrawPile);
  }

  static void _emitEmberOutcomeEvent({
    required BlessingRuntime rt,
    required PlayerState carrier,
    required String sourceSubtitle,
    required List<TriggerEffectItem> effects,
    int? extraDelta,
  }) {
    final limit = carrier.pointLimit(rt.config.defaultPointLimit);
    final score = ScoreCalculator.evaluate(
      hand: carrier.hand,
      pointLimit: limit,
      pointAdjustment: carrier.roundPointAdjustment,
      sevenTransgressionCount: carrier.sevenTransgressionCount,
    );
    rt.emit(
      TriggerEvent(
        id: rt.nextEventId(),
        seatIndex: carrier.seatIndex,
        playerId: carrier.id,
        playerName: carrier.name,
        timing: TriggerTiming.drawEffect,
        sourceName: '附术·火种',
        sourceSubtitle: sourceSubtitle,
        enchantment: CardEnchantment.ember,
        effects: effects,
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: carrier.seatIndex,
            playerId: carrier.id,
            extraDelta: extraDelta,
            snapshot: VisualSeatSnapshot(
              currentPoints: score.currentPoints,
              pointLimit: limit,
              extraPoints: carrier.totalExtraPoints,
              busted: carrier.busted,
            ),
          ),
        ],
      ),
    );
  }

  static PlayerState _appendLog(PlayerState p, String entry) {
    return p.copyWith(roundLogs: [...p.roundLogs, entry]);
  }
}
