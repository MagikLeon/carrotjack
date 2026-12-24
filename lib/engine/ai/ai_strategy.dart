import 'dart:math';

import '../catalog/blessing_catalog.dart';
import '../game_actions.dart';
import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/game_state.dart';
import '../models/player_model.dart';
import '../models/shop_model.dart';
import '../rules/score_calculator.dart';
import '../rules/shop_generator.dart';

/// Archetype-aware strategic AI supporting Easy / Normal / Hard difficulties.
/// Produces standard [GameAction]s — identical protocol to human & future network seats.
class AiStrategy {
  AiStrategy._();

  static GameAction decideStepAction({
    required GameState state,
    required PlayerState ai,
    required Random rng,
  }) {
    // Cannot draw if drawPile is empty
    if (ai.drawPile.isEmpty) {
      return StandAction(playerId: ai.id);
    }

    // Always draw on empty hand.
    if (ai.hand.isEmpty) {
      return DrawCardAction(playerId: ai.id);
    }

    final limit = ai.pointLimit(state.config.defaultPointLimit);
    final score = ScoreCalculator.evaluate(
      hand: ai.hand,
      pointLimit: limit,
      pointAdjustment: ai.roundPointAdjustment,
    );

    // Hard stop: exact 三位魔王 already achieved!
    if (ai.hasBlessing(BlessingId.sanWeiMoWang) &&
        ScoreCalculator.isExactThreeDemonKings(ai.hand)) {
      return StandAction(playerId: ai.id);
    }

    // Hard stop: exact 21 with 7的解放!
    if (ai.hasBlessing(BlessingId.qiDeJieFang) && score.currentPoints == 21) {
      return StandAction(playerId: ai.id);
    }

    // Hard stop: reached hand limit or cycled enough cards with 裁军
    if (!ai.hasBlessing(BlessingId.caiJun) &&
        ai.hand.length >= state.config.defaultHandLimit) {
      return StandAction(playerId: ai.id);
    }
    if (ai.hasBlessing(BlessingId.caiJun) &&
        ai.discardedThisRound.length >= 4 &&
        score.currentPoints >= (limit * 0.68).round()) {
      return StandAction(playerId: ai.id);
    }
    if (state.stepNumber >= 15) {
      return StandAction(playerId: ai.id);
    }

    // Calculate bust probability from remaining draw pile (or standard deck if empty)
    final bustProb = _estimateBustProbability(ai, limit, score.currentPoints);

    // If holding an unused bust-prevention shield, AI can push much more aggressively!
    final hasBustShield = (ai.hasBlessing(BlessingId.mingJie) &&
            !ai.mingJieUsedThisRound) ||
        (ai.hasBlessing(BlessingId.qiDeWanGe) &&
            !ai.qiDeWanGeUsedThisRound &&
            score.currentPoints <= 17);

    final margin = limit - score.currentPoints;
    final wantsMoreCardsForSynergy =
        (ai.hasBlessing(BlessingId.zhongHun) && ai.hand.length == 3) ||
            (ai.hasBlessing(BlessingId.sanWeiMoWang) && ai.hand.length < 3);

    double maxAcceptableBustProb = switch (state.aiDifficulty) {
      AiDifficulty.easy => 0.34,
      AiDifficulty.normal => 0.45,
      AiDifficulty.hard => 0.50,
    };

    if (hasBustShield) maxAcceptableBustProb += 0.25;
    if (wantsMoreCardsForSynergy && state.aiDifficulty != AiDifficulty.easy) {
      maxAcceptableBustProb += 0.10;
    }
    // If very low score relative to limit, be willing to risk slightly more
    if (score.currentPoints < limit - 7) {
      maxAcceptableBustProb += 0.12;
    }
    // If very close to limit (margin <= 2), almost always stand unless shield
    if (margin <= 2 && !hasBustShield) {
      maxAcceptableBustProb = 0.08;
    }

    // Easy AI adds slight randomness
    if (state.aiDifficulty == AiDifficulty.easy) {
      maxAcceptableBustProb += (rng.nextDouble() - 0.5) * 0.16;
    }

    if (bustProb <= maxAcceptableBustProb) {
      return DrawCardAction(playerId: ai.id);
    }
    return StandAction(playerId: ai.id);
  }

  static double _estimateBustProbability(
    PlayerState ai,
    int currentLimit,
    int currentPoints,
  ) {
    final pool = ai.drawPile.isNotEmpty
        ? ai.drawPile
        : [
            for (final rank in CardRank.values)
              PlayingCard(id: 'sim_${rank.name}', suit: CardSuit.spade, rank: rank),
          ];

    int bustCount = 0;
    for (final card in pool) {
      // 回溯 lets AI safely discard bad draws!
      if (card.enchantment == CardEnchantment.retrospect) continue;

      int nextLimit = currentLimit;
      int extraAdj = 0;

      if (card.enchantment == CardEnchantment.kingdom) nextLimit += 3;
      if (ai.hasBlessing(BlessingId.jiDan)) nextLimit += 2;
      if (ai.hasBlessing(BlessingId.xuZhangShengShi)) nextLimit -= 5;
      if (ai.hasBlessing(BlessingId.duoCheng) &&
          card.isNumberCard &&
          card.effectiveValue >= 8) {
        nextLimit += 4;
      }
      if (ai.hasBlessing(BlessingId.lieWang) &&
          ai.lieWangTriggersThisRound < 3 &&
          card.isFaceCard &&
          ai.hand.every((c) => c.isFaceCard)) {
        nextLimit += 3;
      }
      if (ai.hasBlessing(BlessingId.geLiYa) && card.isNumberCard) {
        extraAdj += 10;
      }

      var simHand = [...ai.hand, card];
      if (ai.hasBlessing(BlessingId.caiJun) && simHand.length > 3) {
        simHand = simHand.sublist(1);
      }

      final res = ScoreCalculator.evaluate(
        hand: simHand,
        pointLimit: nextLimit,
        pointAdjustment: ai.roundPointAdjustment + extraAdj,
      );
      if (res.isBusted) bustCount++;
    }

    return bustCount / pool.length;
  }

  /// Resolves any pending interaction for an AI player.
  static GameAction resolvePendingInteraction({
    required GameState state,
    required PlayerState ai,
    required Random rng,
  }) {
    final interaction = ai.currentInteraction!;
    final limit = ai.pointLimit(state.config.defaultPointLimit);

    switch (interaction.kind) {
      case PendingInteractionKind.retrospectDiscard:
        final card = interaction.cardCandidates.first;
        final nextHand = [...ai.hand, card];
        final res = ScoreCalculator.evaluate(
          hand: nextHand,
          pointLimit: limit,
          pointAdjustment: ai.roundPointAdjustment,
        );
        // Discard if it busts, or if holding 7的解放 and already at 21, or ruins 三位魔王
        final ruinsSeven =
            ai.hasBlessing(BlessingId.qiDeJieFang) && res.currentPoints != 21 &&
                ScoreCalculator.evaluate(
                      hand: ai.hand,
                      pointLimit: limit,
                      pointAdjustment: ai.roundPointAdjustment,
                    ).currentPoints ==
                    21;
        final discard = res.isBusted || ruinsSeven;
        return ResolveRetrospectAction(playerId: ai.id, discard: discard);

      case PendingInteractionKind.enlistmentInspect:
        PlayingCard best = interaction.cardCandidates.first;
        int bestScore = -999;
        for (final c in interaction.cardCandidates) {
          final sim = ScoreCalculator.evaluate(
            hand: [...ai.hand, c],
            pointLimit: limit,
            pointAdjustment: ai.roundPointAdjustment,
          );
          int val = sim.isBusted ? -100 : sim.currentPoints;
          if (!sim.isBusted &&
              ai.hasBlessing(BlessingId.qiDeJieFang) &&
              sim.currentPoints == 21) {
            val += 100;
          }
          if (c.enchantment == CardEnchantment.gold) val += 15;
          if (val > bestScore) {
            bestScore = val;
            best = c;
          }
        }
        return ResolveEnlistmentAction(playerId: ai.id, chosenCardId: best.id);

      case PendingInteractionKind.chooseBlessingSuit:
        // Pick the suit with the highest count in AI's permanent deck.
        CardSuit bestSuit = CardSuit.heart;
        int bestCount = -1;
        for (final suit in CardSuit.values) {
          final count = ai.permanentDeck.where((c) => c.matchesSuit(suit)).length;
          if (count > bestCount) {
            bestCount = count;
            bestSuit = suit;
          }
        }
        return ResolveBlessingSuitAction(playerId: ai.id, suit: bestSuit);

      case PendingInteractionKind.choosePackCard:
        PlayingCard best = interaction.cardCandidates.first;
        double bestScore = -999;
        final prefArch = _preferredArchetype(ai);
        for (final c in interaction.cardCandidates) {
          double s = _scoreCardForAi(ai, c, prefArch);
          if (s > bestScore) {
            bestScore = s;
            best = c;
          }
        }
        return ResolvePackCardAction(playerId: ai.id, chosenCardId: best.id);

      case PendingInteractionKind.chooseChangeCardAndEffect:
        final prefArch = _preferredArchetype(ai);
        final prefSuit = _preferredSuit(ai);

        // Pick best option first, then pair it with the most appropriate card
        ChangeOption bestOpt = interaction.changeOptions.first;
        double bestOptScore = -999;
        for (final opt in interaction.changeOptions) {
          double s = 0;
          switch (opt.kind) {
            case ChangeEffectKind.toSeven:
              s = prefArch == BlessingArchetype.seven ? 10 : 2;
            case ChangeEffectKind.toAce:
              s = 6;
            case ChangeEffectKind.deleteCard:
              s = ai.permanentDeck.length > 9 ? 7 : 1;
            case ChangeEffectKind.toEnchantment:
              s = opt.enchantment == CardEnchantment.retrospect
                  ? 9
                  : (opt.enchantment == CardEnchantment.gold ? 8 : 6);
            case ChangeEffectKind.toSuit:
              s = (prefSuit != null && opt.suit == prefSuit) ? 10 : 3;
          }
          if (s > bestOptScore) {
            bestOptScore = s;
            bestOpt = opt;
          }
        }

        // For enchantments -> pick best synergistic card; for delete/transform -> pick worst card
        final wantBestCard = bestOpt.kind == ChangeEffectKind.toEnchantment;
        PlayingCard chosenCard = interaction.cardCandidates.first;
        double targetScore = wantBestCard ? -9999 : 9999;
        for (final c in interaction.cardCandidates) {
          final s = _scoreCardForAi(ai, c, prefArch);
          if (wantBestCard ? (s > targetScore) : (s < targetScore)) {
            targetScore = s;
            chosenCard = c;
          }
        }

        return ResolveChangeAction(
          playerId: ai.id,
          targetCardId: chosenCard.id,
          optionId: bestOpt.id,
        );
    }
  }

  /// Decides the next single shop action for an AI player (Buy, Refresh, or Ready).
  static GameAction decideShopAction({
    required GameState state,
    required PlayerState ai,
    required Random rng,
  }) {
    if (ai.hasPendingInteraction) {
      return resolvePendingInteraction(state: state, ai: ai, rng: rng);
    }

    final shop = ai.shopState;
    if (shop == null || shop.ready) {
      return ShopReadyAction(playerId: ai.id);
    }

    final normalFull =
        ShopGenerator.normalBlessingCount(ai) >= state.config.maxNormalBlessings;
    final prefArch = _preferredArchetype(ai);

    // Evaluate all buyable slots
    int? bestSlotIdx;
    double bestValue = 0;

    for (final slot in shop.slots) {
      if (slot.purchased) continue;
      if (slot.kind == ShopItemKind.blessing &&
          !slot.isExtraBlessing &&
          normalFull) {
        continue;
      }

      final price = slot.effectivePrice(
        blessingDiscountActive: shop.blessingDiscountActive,
        normalDiscount: state.config.normalBlessingDiscountPrice,
        extraDiscount: state.config.extraBlessingDiscountPrice,
      );
      if (ai.gold < price) continue;

      final score = _scoreShopSlot(
        slot: slot,
        price: price,
        ai: ai,
        prefArch: prefArch,
        difficulty: state.aiDifficulty,
        rng: rng,
      );
      if (score > bestValue) {
        bestValue = score;
        bestSlotIdx = slot.slotIndex;
      }
    }

    // Buy if attractive enough
    final buyThreshold = state.aiDifficulty == AiDifficulty.hard ? 4.5 : 3.0;
    if (bestSlotIdx != null && bestValue >= buyThreshold) {
      return ShopBuySlotAction(playerId: ai.id, slotIndex: bestSlotIdx);
    }

    // Use free 1st refresh if still has gold and nothing great bought
    final refreshCost = state.config.refreshCostForCount(shop.refreshesDone);
    if (refreshCost == 0 && ai.gold >= 1) {
      return ShopRefreshAction(playerId: ai.id);
    }

    // Paid refresh on Normal/Hard if plenty of gold and hunting blessings
    if (state.aiDifficulty != AiDifficulty.easy &&
        !normalFull &&
        refreshCost <= 2 &&
        ai.gold >= refreshCost + state.config.normalBlessingPrice &&
        shop.refreshesDone < 2) {
      return ShopRefreshAction(playerId: ai.id);
    }

    // Spend spare 1-2 gold on any cheap pack/change if affordable
    if (bestSlotIdx != null) {
      return ShopBuySlotAction(playerId: ai.id, slotIndex: bestSlotIdx);
    }

    return ShopReadyAction(playerId: ai.id);
  }

  static BlessingArchetype? _preferredArchetype(PlayerState ai) {
    final counts = <BlessingArchetype, int>{};
    for (final b in ai.blessings) {
      final arch = BlessingCatalog.byId(b.id).archetype;
      if (arch == BlessingArchetype.utility || arch == BlessingArchetype.extra) {
        continue;
      }
      counts[arch] = (counts[arch] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.first.key;
  }

  static CardSuit? _preferredSuit(PlayerState ai) {
    for (final b in ai.blessings) {
      if (b.chosenSuit != null) return b.chosenSuit;
    }
    return null;
  }

  static double _scoreCardForAi(
    PlayerState ai,
    PlayingCard card,
    BlessingArchetype? arch,
  ) {
    double score = 3.0;
    if (card.enchantment != null) {
      score += card.enchantment == CardEnchantment.gold
          ? 4.0
          : (card.enchantment == CardEnchantment.retrospect ? 3.5 : 3.0);
    }
    if (card.isAce) score += 2.5;

    switch (arch) {
      case BlessingArchetype.royal:
        if (card.isFaceCard) score += 6.0;
      case BlessingArchetype.seven:
        if (card.isSeven) score += 8.0;
        if (card.isNumberCard && (card.effectiveValue - 7).abs() <= 2) {
          score += 2.0;
        }
      case BlessingArchetype.heavyRisk:
        if (card.isNumberCard && card.effectiveValue >= 8) score += 5.0;
      case BlessingArchetype.suit:
        final suit = _preferredSuit(ai);
        if (suit != null && card.matchesSuit(suit)) score += 6.0;
      case BlessingArchetype.chromatic:
        if (card.enchantment == CardEnchantment.multicolor) {
          score += 5.0;
        }
        if ((ai.hasBlessing(BlessingId.zhaoShiChiCheng) ||
                ai.hasBlessing(BlessingId.feiSeZhiXing)) &&
            card.matchesSuit(CardSuit.heart)) {
          score += 3.5;
        }
        if ((ai.hasBlessing(BlessingId.zhaoShiGuiZe) ||
                ai.hasBlessing(BlessingId.feiSeZhiXing)) &&
            card.matchesSuit(CardSuit.diamond)) {
          score += 3.5;
        }
        if ((ai.hasBlessing(BlessingId.zhaoShiAiDao) ||
                ai.hasBlessing(BlessingId.heiSeYouMo)) &&
            card.matchesSuit(CardSuit.spade)) {
          score += 3.5;
        }
        if ((ai.hasBlessing(BlessingId.zhaoShiBenFang) ||
                ai.hasBlessing(BlessingId.heiSeYouMo)) &&
            card.matchesSuit(CardSuit.club)) {
          score += 3.5;
        }
      default:
        break;
    }
    return score;
  }

  static double _scoreShopSlot({
    required ShopSlot slot,
    required int price,
    required PlayerState ai,
    required BlessingArchetype? prefArch,
    required AiDifficulty difficulty,
    required Random rng,
  }) {
    if (slot.kind == ShopItemKind.blessing) {
      final def = BlessingCatalog.byId(slot.blessingId!);
      double base = 6.0;

      // Strong universal staples
      const staples = {
        BlessingId.zhongHun,
        BlessingId.shiFuZhe,
        BlessingId.mingJie,
        BlessingId.rongQiKuoZhang,
        BlessingId.jinKuaiZengZhi,
        BlessingId.yongXuZhiPiao,
        BlessingId.fuSheng,
        BlessingId.zhuangDa,
      };
      if (staples.contains(def.id)) base += 2.5;

      // Synergy bonus with chosen archetype
      if (prefArch != null && def.archetype == prefArch) {
        base += difficulty == AiDifficulty.hard ? 5.0 : 3.0;
      }

      // Discount makes blessings huge value
      if (price <= 3) base += 3.5;
      if (slot.isExtraBlessing && price <= 6) base += 2.5;

      // Avoid 孤注一掷 too early
      if (def.id == BlessingId.guZhuYiZhi && ai.blessings.length < 3) {
        base -= 6.0;
      }

      if (difficulty == AiDifficulty.easy) {
        base += (rng.nextDouble() - 0.5) * 4.0;
      }
      return base;
    }

    if (slot.kind == ShopItemKind.cardPack) {
      double score = 3.5;
      if (prefArch == BlessingArchetype.royal &&
          slot.cardPackType == CardPackType.face) {
        score += 3.5;
      }
      if (prefArch == BlessingArchetype.seven &&
          slot.cardPackType == CardPackType.large) {
        score += 3.0;
      }
      if (slot.cardPackType == CardPackType.enchanted) {
        score += prefArch == BlessingArchetype.chromatic ? 4.0 : 2.5;
      }
      return score;
    }

    // Change pack
    return 4.0;
  }
}
