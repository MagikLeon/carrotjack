import 'dart:math';

import '../catalog/blessing_catalog.dart';
import '../game_actions.dart';
import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/game_state.dart';
import '../models/player_model.dart';
import '../models/shop_model.dart';
import '../rules/blessing_effects.dart';
import '../rules/ember_rules.dart';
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
    final spadeBonus = ScoreCalculator.spadeBonusForModifier(
      state.activeRoundModifier,
    );
    final score = ScoreCalculator.evaluate(
      hand: ai.hand,
      pointLimit: limit,
      pointAdjustment: ai.roundPointAdjustment,
      sevenTransgressionCount: ai.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonus,
    );

    // Hard stop: exact 三位魔王 already achieved!
    if (ai.hasBlessing(BlessingId.sanWeiMoWang) &&
        ScoreCalculator.isExactThreeDemonKings(ai.hand)) {
      return StandAction(playerId: ai.id);
    }

    // Greedy draw with 「7的僭越」: push for 4th/5th 7 while locked at 21
    // when remaining drawPile has >= 75% 7s or <= 1 non-7 (and at least one 7).
    if (ai.hasBlessing(BlessingId.qiDeJianYue) &&
        ai.sevenTransgressionCount < 2 &&
        ai.hand.length >= 3 &&
        ai.hand.every((c) => c.isSeven) &&
        score.currentPoints == 21 &&
        ai.drawPile.isNotEmpty) {
      final sevenCount = ai.drawPile.where((c) => c.isSeven).length;
      final nonSevenCount = ai.drawPile.length - sevenCount;
      if (sevenCount > 0 &&
          (sevenCount * 4 >= ai.drawPile.length * 3 || nonSevenCount <= 1)) {
        return DrawCardAction(playerId: ai.id);
      }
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
    if (ai.hasBlessing(BlessingId.caiJun) && ai.hand.length >= 3) {
      final chasingDemonKings = ai.hasBlessing(BlessingId.sanWeiMoWang);
      final chasingSevenLiberation = ai.hasBlessing(BlessingId.qiDeJieFang);
      final discards = ai.discardedThisRound.length;

      // Strong 3-card hand already reached: stop immediately unless chasing exact combo
      if (!chasingDemonKings &&
          !chasingSevenLiberation &&
          (score.currentPoints >= limit - 2 ||
              score.currentPoints >= (limit * 0.82).round())) {
        return StandAction(playerId: ai.id);
      }
      // Cycled a couple cards and landed on a solid hand
      if (discards >= 2 &&
          (score.currentPoints >= (limit * 0.72).round() ||
              (!chasingDemonKings && score.currentPoints >= 19))) {
        return StandAction(playerId: ai.id);
      }
      // Prevent endless cycling when hand limit is locked to 3
      if (discards >= 4 && score.currentPoints >= (limit * 0.55).round()) {
        return StandAction(playerId: ai.id);
      }
      if (discards >= 6) {
        return StandAction(playerId: ai.id);
      }
    }
    if (state.stepNumber >= 15) {
      return StandAction(playerId: ai.id);
    }

    // Calculate bust risk from remaining draw pile (or standard deck if empty).
    // Normal & Hard evaluate Tier 1 (暴君 -> 复生) and Tier 2 (7的挽歌 -> 巨像越界 -> 命结)
    // bust-prevention hooks; Easy stays conservative without hook lookahead.
    final includeBustHooks = state.aiDifficulty != AiDifficulty.easy;
    final risk = _estimateDrawRisk(
      ai: ai,
      defaultPointLimit: state.config.defaultPointLimit,
      spadeBonusPerCard: spadeBonus,
      includeBustHooks: includeBustHooks,
    );

    final margin = limit - score.currentPoints;
    final wantsMoreCardsForSynergy =
        (ai.hasBlessing(BlessingId.zhongHun) && ai.hand.length == 3) ||
        (ai.hasBlessing(BlessingId.sanWeiMoWang) && ai.hand.length < 3);

    // 命结 prevents busting, but resets points to overflow: avoid throwing away
    // a near-limit hand (especially when drawPile is too thin to rebuild).
    double effectiveBustProb = risk.bustProb;
    if (risk.mingJieSaveProb > 0) {
      if (margin <= 2 && ai.drawPile.length <= 2) {
        effectiveBustProb += risk.mingJieSaveProb * 0.90;
      } else if (margin <= 2) {
        effectiveBustProb += risk.mingJieSaveProb * 0.35;
      } else if (margin <= 3 && ai.drawPile.length <= 3) {
        effectiveBustProb += risk.mingJieSaveProb * 0.45;
      }
    }

    double maxAcceptableBustProb = switch (state.aiDifficulty) {
      AiDifficulty.easy => 0.34,
      AiDifficulty.normal => 0.45,
      AiDifficulty.hard => 0.50,
    };

    if (wantsMoreCardsForSynergy && state.aiDifficulty != AiDifficulty.easy) {
      maxAcceptableBustProb += 0.10;
    }

    // Hard AI proactively pushes when Tier 1/2 rescues yield strong upside:
    // - 复生 1~2pt overflow grants +1 HP, +2 permanent limit, +3 gold without busting
    // - 7的挽歌 locks exact 21 (doubled to 42 with 7的解放)
    // - 巨像越界 locks high overstep points + heavy/overstep settlement bonus
    // - 暴君 opens a huge +10 limit ceiling
    if (state.aiDifficulty == AiDifficulty.hard) {
      if (risk.fuShengSaveProb >= 0.25) {
        maxAcceptableBustProb += 0.10;
      }
      if (risk.qiDeWanGeSaveProb >= 0.25 && score.currentPoints < 21) {
        maxAcceptableBustProb += ai.hasBlessing(BlessingId.qiDeJieFang)
            ? 0.14
            : 0.08;
      }
      if (risk.colossusSaveProb >= 0.20) {
        maxAcceptableBustProb += 0.10;
      }
      if (risk.baoJunSaveProb >= 0.25) {
        maxAcceptableBustProb += 0.08;
      }
    }

    // If very low score relative to limit, be willing to risk slightly more
    if (score.currentPoints < limit - 7) {
      maxAcceptableBustProb += 0.12;
    }
    // If very close to limit (margin <= 2), almost always stand unless a
    // positive Tier 1/2 rescue (暴君 / 复生 / 7的挽歌 / 巨像越界) is meaningfully reachable.
    if (margin <= 2) {
      if (includeBustHooks && risk.positiveRescueProb >= 0.25) {
        if (state.aiDifficulty == AiDifficulty.normal) {
          maxAcceptableBustProb = min(maxAcceptableBustProb, 0.35);
        }
      } else {
        maxAcceptableBustProb = 0.08;
      }
    }

    // Easy AI adds slight randomness
    if (state.aiDifficulty == AiDifficulty.easy) {
      maxAcceptableBustProb += (rng.nextDouble() - 0.5) * 0.16;
    }

    if (effectiveBustProb <= maxAcceptableBustProb) {
      return DrawCardAction(playerId: ai.id);
    }
    return StandAction(playerId: ai.id);
  }

  static _DrawRiskSummary _estimateDrawRisk({
    required PlayerState ai,
    required int defaultPointLimit,
    required int spadeBonusPerCard,
    required bool includeBustHooks,
  }) {
    final pool = ai.drawPile.isNotEmpty
        ? ai.drawPile
        : [
            for (final rank in CardRank.values)
              PlayingCard(
                id: 'sim_${rank.name}',
                suit: CardSuit.spade,
                rank: rank,
              ),
          ];

    int bustCount = 0;
    int baoJunSaveCount = 0;
    int fuShengSaveCount = 0;
    int qiDeWanGeSaveCount = 0;
    int colossusSaveCount = 0;
    int mingJieSaveCount = 0;

    for (final card in pool) {
      // 回溯 lets AI safely discard bad draws!
      if (card.enchantment == CardEnchantment.retrospect) continue;

      final preview = BlessingEffects.previewDrawOutcome(
        player: ai,
        card: card,
        defaultPointLimit: defaultPointLimit,
        spadeBonusPerCard: spadeBonusPerCard,
        includeBustHooks: includeBustHooks,
      );
      switch (preview.outcome) {
        case BustPreviewKind.safe:
          break;
        case BustPreviewKind.savedByBaoJun:
          baoJunSaveCount++;
        case BustPreviewKind.savedByFuSheng:
          fuShengSaveCount++;
        case BustPreviewKind.savedByQiDeWanGe:
          qiDeWanGeSaveCount++;
        case BustPreviewKind.savedByColossusOverstep:
          colossusSaveCount++;
        case BustPreviewKind.savedByMingJie:
          mingJieSaveCount++;
        case BustPreviewKind.busted:
          bustCount++;
      }
    }

    final total = pool.length;
    return _DrawRiskSummary(
      bustProb: bustCount / total,
      baoJunSaveProb: baoJunSaveCount / total,
      fuShengSaveProb: fuShengSaveCount / total,
      qiDeWanGeSaveProb: qiDeWanGeSaveCount / total,
      colossusSaveProb: colossusSaveCount / total,
      mingJieSaveProb: mingJieSaveCount / total,
    );
  }

  /// Resolves any pending interaction for an AI player.
  static GameAction resolvePendingInteraction({
    required GameState state,
    required PlayerState ai,
    required Random rng,
  }) {
    final interaction = ai.currentInteraction!;
    final limit = ai.pointLimit(state.config.defaultPointLimit);
    final spadeBonus = ScoreCalculator.spadeBonusForModifier(
      state.activeRoundModifier,
    );
    final includeBustHooks = state.aiDifficulty != AiDifficulty.easy;

    switch (interaction.kind) {
      case PendingInteractionKind.retrospectDiscard:
        final card = interaction.cardCandidates.first;
        var nextHand = [...ai.hand, card];
        if (ai.hasBlessing(BlessingId.caiJun) && nextHand.length > 3) {
          nextHand = nextHand.sublist(1);
        }
        final currentScore = ScoreCalculator.evaluate(
          hand: ai.hand,
          pointLimit: limit,
          pointAdjustment: ai.roundPointAdjustment,
          sevenTransgressionCount: ai.sevenTransgressionCount,
          spadeBonusPerCard: spadeBonus,
        );
        final keepPreview = BlessingEffects.previewDrawOutcome(
          player: ai,
          card: card,
          defaultPointLimit: state.config.defaultPointLimit,
          spadeBonusPerCard: spadeBonus,
          includeBustHooks: includeBustHooks,
          cardAlreadyRevealed: true,
        );
        final discardPreview = BlessingEffects.previewBustOutcome(
          player: ai,
          hand: ai.hand,
          defaultPointLimit: state.config.defaultPointLimit,
          pointAdjustment: ai.roundPointAdjustment,
          sevenTransgressionCount: ai.sevenTransgressionCount,
          spadeBonusPerCard: spadeBonus,
          includeBustHooks: includeBustHooks,
        );

        // If discarding already busts (e.g. after 虚张声势 / 歌利亚) while keeping
        // survives (e.g. via 暴君 / 裁军), keep the card.
        if (discardPreview.isBusted && !keepPreview.isBusted) {
          return ResolveRetrospectAction(playerId: ai.id, discard: false);
        }

        final ruinsSeven =
            ai.hasBlessing(BlessingId.qiDeJieFang) &&
            currentScore.currentPoints == 21 &&
            keepPreview.points != 21;
        final ruinsDemonKings =
            ai.hasBlessing(BlessingId.sanWeiMoWang) &&
            ScoreCalculator.isExactThreeDemonKings(ai.hand) &&
            !ScoreCalculator.isExactThreeDemonKings(nextHand);
        // Don't waste 命结 on a free retrospect discard if it lowers points.
        final wastesMingJie =
            keepPreview.outcome == BustPreviewKind.savedByMingJie &&
            keepPreview.points < currentScore.currentPoints;
        final discard =
            keepPreview.isBusted ||
            ruinsSeven ||
            ruinsDemonKings ||
            wastesMingJie;
        return ResolveRetrospectAction(playerId: ai.id, discard: discard);

      case PendingInteractionKind.enlistmentInspect:
        PlayingCard best = interaction.cardCandidates.first;
        int bestScore = -999;
        for (final c in interaction.cardCandidates) {
          final sim = BlessingEffects.previewDrawOutcome(
            player: ai,
            card: c,
            defaultPointLimit: state.config.defaultPointLimit,
            spadeBonusPerCard: spadeBonus,
            includeBustHooks: includeBustHooks,
          );
          int val = switch (sim.outcome) {
            BustPreviewKind.busted => -100,
            BustPreviewKind.savedByMingJie => sim.points - 12,
            BustPreviewKind.savedByFuSheng => sim.points + 25,
            BustPreviewKind.savedByBaoJun => sim.points + 10,
            BustPreviewKind.savedByQiDeWanGe => sim.points + 15,
            BustPreviewKind.savedByColossusOverstep => sim.points + 16,
            BustPreviewKind.safe => sim.points,
          };
          if (sim.sevenTransgressionTriggered) {
            val += 42;
          }
          if (!sim.isBusted &&
              ai.hasBlessing(BlessingId.qiDeJieFang) &&
              sim.points == 21) {
            val += 100;
          }
          if (c.enchantment == CardEnchantment.gold) val += 15;
          if (c.isEmber) {
            val += sim.isBusted
                ? -(c.resolvedEmberTier * 8)
                : (c.resolvedEmberTier * 4 + 4);
          }
          if (val > bestScore) {
            bestScore = val;
            best = c;
          }
        }
        return ResolveEnlistmentAction(playerId: ai.id, chosenCardId: best.id);

      case PendingInteractionKind.chooseBlessingSuit:
        // Reuse already-chosen suit from existing suit blessings before falling back to deck count.
        final existingSuit = _preferredSuit(ai);
        if (existingSuit != null) {
          return ResolveBlessingSuitAction(playerId: ai.id, suit: existingSuit);
        }
        // Pick the suit with the highest count in AI's permanent deck.
        CardSuit bestSuit = CardSuit.heart;
        int bestCount = -1;
        for (final suit in CardSuit.values) {
          final count = ai.permanentDeck
              .where((c) => c.matchesSuit(suit))
              .length;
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
        final emberSafeBuild =
            ai.permanentLimitBonus >= 4 ||
            ai.hasBlessing(BlessingId.mingJie) ||
            ai.hasBlessing(BlessingId.baoJun);

        // Pick best enabled option first, then pair it with the most appropriate card
        ChangeOption? bestOpt;
        double bestOptScore = -999;
        for (final opt in interaction.changeOptions) {
          if (opt.isDisabled) continue;
          double s = 0;
          switch (opt.kind) {
            case ChangeEffectKind.toSeven:
              s = prefArch == BlessingArchetype.seven ? 10 : 2;
            case ChangeEffectKind.toAce:
              s = 6;
            case ChangeEffectKind.deleteCard:
              s = ai.permanentDeck.length > 9 ? 7 : 1;
            case ChangeEffectKind.toEnchantment:
              s = switch (opt.enchantment) {
                CardEnchantment.retrospect => 9,
                CardEnchantment.gold => 8,
                CardEnchantment.ember => emberSafeBuild ? 2.5 : 0.5,
                _ => 6,
              };
            case ChangeEffectKind.toSuit:
              s = (prefSuit != null && opt.suit == prefSuit) ? 10 : 3;
          }
          if (s > bestOptScore) {
            bestOptScore = s;
            bestOpt = opt;
          }
        }
        if (bestOpt == null || interaction.cardCandidates.isEmpty) {
          return ResolveChangeAction(playerId: ai.id, skip: true);
        }

        // For non-ember enchantments -> prefer defusing a held ember or upgrading best card;
        // for ember/delete/transform -> pick lowest-value card.
        final isNonEmberEnchant =
            bestOpt.kind == ChangeEffectKind.toEnchantment &&
            bestOpt.enchantment != CardEnchantment.ember;
        PlayingCard chosenCard = interaction.cardCandidates.first;
        double targetScore = isNonEmberEnchant ? -9999 : 9999;
        for (final c in interaction.cardCandidates) {
          var s = _scoreCardForAi(ai, c, prefArch);
          if (isNonEmberEnchant && c.isEmber) {
            // Overwriting an ember card is a paid defuse + upgrade.
            s +=
                8.0 + EmberRules.limitPenaltyForTier(c.resolvedEmberTier) * 2.0;
          }
          if (isNonEmberEnchant ? (s > targetScore) : (s < targetScore)) {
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
        ShopGenerator.normalBlessingCount(ai) >=
        state.config.maxNormalBlessings;
    final prefArch = _preferredArchetype(ai);
    final freeCardPackActive = ai.remainingFreeAllPacks(state.config) > 0;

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
      if (slot.kind == ShopItemKind.blessing &&
          slot.blessingId != null &&
          ShopGenerator.hasMutualExclusion(
            slot.blessingId!,
            ai.blessings.map((b) => b.id),
          )) {
        continue;
      }

      final basePrice = slot.effectivePrice(
        blessingDiscountActive: shop.blessingDiscountActive,
        normalDiscount: state.config.normalBlessingDiscountPrice,
        extraDiscount: state.config.extraBlessingDiscountPrice,
        freeCardPackActive: freeCardPackActive,
      );
      final price =
          slot.kind == ShopItemKind.changePack &&
              shop.changePackPriceOverride != null
          ? shop.changePackPriceOverride!
          : basePrice;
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

    // Use free refresh (normal 1st refresh or 《狂欢夜市》 free refreshes) if still has gold
    final refreshCost = shop.freeRefreshesRemaining > 0
        ? 0
        : state.config.refreshCostForCount(shop.refreshesDone);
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
      if (arch == BlessingArchetype.utility ||
          arch == BlessingArchetype.extra) {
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
      final emberSafeBuild =
          ai.permanentLimitBonus >= 4 ||
          ai.hasBlessing(BlessingId.mingJie) ||
          ai.hasBlessing(BlessingId.baoJun);
      score += switch (card.enchantment!) {
        CardEnchantment.gold => 4.0,
        CardEnchantment.retrospect => 3.5,
        CardEnchantment.multicolor || CardEnchantment.kingdom => 3.0,
        CardEnchantment.ember =>
          emberSafeBuild
              ? 0.5
              : (-2.0 -
                    EmberRules.limitPenaltyForTier(card.resolvedEmberTier) *
                        0.8),
      };
    }
    if (card.isAce) score += 2.5;
    if (ai.hasBlessing(BlessingId.juXiangYueJie) &&
        card.isNumberCard &&
        card.effectiveValue >= 8) {
      score += 4.5;
    }
    if (ai.hasBlessing(BlessingId.wanHuaDieYing) && card.isMulticolor) {
      score += 5.0;
    }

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

      // Avoid 7的膨胀 outside a supported 7-deck (otherwise AI deletes its own deck)
      if (def.id == BlessingId.qiDePengZhang) {
        final sevenCount = ai.permanentDeck.where((c) => c.isSeven).length;
        final hasSevenGenerator =
            ai.hasBlessing(BlessingId.qiDeYinLi) ||
            ai.hasBlessing(BlessingId.qiDeZhiZhuo) ||
            ai.hasBlessing(BlessingId.qiDeWanGe);
        final canSupportSevenExpansion =
            sevenCount >= 3 ||
            (prefArch == BlessingArchetype.seven &&
                (hasSevenGenerator || sevenCount >= 2));
        if (!canSupportSevenExpansion) {
          base -= 12.0;
        }
      }

      // 7的共鸣：7 体系高额结算放大器
      if (def.id == BlessingId.qiDeGongMing) {
        final sevenCount = ai.permanentDeck.where((c) => c.isSeven).length;
        if (prefArch == BlessingArchetype.seven) {
          base += 3.5;
        } else if (sevenCount >= 3) {
          base += 2.5;
        }
      }

      // 7的僭越：三七二十一流派觉醒附加终结技
      if (def.id == BlessingId.qiDeJianYue) {
        final sevenCount = ai.permanentDeck.where((c) => c.isSeven).length;
        final sevenBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.seven,
            )
            .length;
        if (prefArch == BlessingArchetype.seven || sevenBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          if (sevenCount >= 4) {
            base += 2.0;
          }
        }
      }

      // 巨像越界：大牌流派觉醒附加终结技
      if (def.id == BlessingId.juXiangYueJie) {
        final heavyCount = ai.permanentDeck
            .where((c) => c.isNumberCard && c.effectiveValue >= 8)
            .length;
        final heavyBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.heavyRisk,
            )
            .length;
        if (prefArch == BlessingArchetype.heavyRisk || heavyBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          if (heavyCount >= 4) {
            base += 2.0;
          }
        } else if (heavyCount >= 5) {
          base += 3.0;
        }
      }

      // 万花叠影：彩花多色流派觉醒附加终结技
      if (def.id == BlessingId.wanHuaDieYing) {
        final multiCount = ai.permanentDeck.where((c) => c.isMulticolor).length;
        final chromaticBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.chromatic,
            )
            .length;
        if (prefArch == BlessingArchetype.chromatic ||
            chromaticBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          if (multiCount >= 3) {
            base += 2.0;
          }
        } else if (multiCount >= 4) {
          base += 3.0;
        }
      }

      // “归一”：同花纯色流派觉醒附加终结技
      if (def.id == BlessingId.guiYi) {
        final suitBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.suit,
            )
            .length;
        if (prefArch == BlessingArchetype.suit || suitBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          final targetSuit = _preferredSuit(ai);
          if (targetSuit != null && ai.permanentDeck.isNotEmpty) {
            final matchingCount = ai.permanentDeck
                .where((c) => c.matchesSuit(targetSuit))
                .length;
            if (matchingCount * 2 >= ai.permanentDeck.length) {
              base += 2.0;
            }
          }
        }
      }

      // 册封：王庭肖像流派觉醒附加终结技
      if (def.id == BlessingId.ceFeng) {
        final faceCount = ai.permanentDeck.where((c) => c.isFaceCard).length;
        final royalBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.royal,
            )
            .length;
        if (prefArch == BlessingArchetype.royal || royalBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          if (faceCount >= 4) {
            base += 2.0;
          }
        } else if (faceCount >= 5) {
          base += 3.0;
        }
      }

      // 协同作战：扩军流派觉醒附加终结技（依赖同牌复制，避坑裁军）
      if (def.id == BlessingId.xieTongZuoZhan) {
        final armyBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.army,
            )
            .length;
        if (ai.hasBlessing(BlessingId.caiJun)) {
          base -= 6.0;
        } else if (prefArch == BlessingArchetype.army || armyBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          if (ai.hasBlessing(BlessingId.kuoJun) ||
              ai.hasBlessing(BlessingId.quanYuanZhengZhao)) {
            base += 2.0;
          }
        }
      }

      // 聚沙成塔：手牌与泛用小牌多抽流派觉醒附加终结技
      if (def.id == BlessingId.juShaChengTa) {
        final smallCount = ai.permanentDeck
            .where((c) => c.isAce || (c.isNumberCard && c.effectiveValue <= 4))
            .length;
        final generalBlessings = ai.blessings
            .where(
              (b) =>
                  BlessingCatalog.byId(b.id).archetype ==
                  BlessingArchetype.general,
            )
            .length;
        if (prefArch == BlessingArchetype.general || generalBlessings >= 2) {
          base += difficulty == AiDifficulty.hard ? 7.5 : 5.5;
          if (smallCount >= 4 ||
              ai.hasBlessing(BlessingId.yiJiWeiSan) ||
              ai.hasBlessing(BlessingId.huanXue)) {
            base += 2.0;
          }
        } else if (smallCount >= 5) {
          base += 3.0;
        }
      }

      // 金本位：通用经济终结附加祝福（随持金与产金引擎加分，避免无经济支撑过早错配）
      if (def.id == BlessingId.jinBenWei) {
        const economyEngines = {
          BlessingId.jinKuaiZengZhi,
          BlessingId.yongXuZhiPiao,
          BlessingId.buYiZhiCai,
          BlessingId.zhongWangZhiLi,
          BlessingId.zhuangDa,
          BlessingId.jiLei,
          BlessingId.huiJu,
        };
        final economyCount = ai.blessings
            .where((b) => economyEngines.contains(b.id))
            .length;
        final remainingGoldAfterBuy = ai.gold - price;
        if (remainingGoldAfterBuy >= 15) {
          base += difficulty == AiDifficulty.hard ? 6.5 : 5.0;
        } else if (remainingGoldAfterBuy >= 8) {
          base += 3.5;
        } else if (economyCount == 0 && remainingGoldAfterBuy < 5) {
          base -= 5.0;
        }
        if (economyCount > 0) {
          base += min(4.5, economyCount * 2.0);
        }
      }

      // 全员征召：扩军体系核心加速引擎（与扩军/新兵训练/消耗战/兵源完备强协同）
      const armyQuanYuanSynergies = {
        BlessingId.kuoJun,
        BlessingId.xinBingXunLian,
        BlessingId.xiaoHaoZhan,
        BlessingId.bingYuanWanBei,
      };
      if (def.id == BlessingId.quanYuanZhengZhao) {
        final synergyCount = ai.blessings
            .where((b) => armyQuanYuanSynergies.contains(b.id))
            .length;
        if (prefArch == BlessingArchetype.army) {
          base += difficulty == AiDifficulty.hard ? 4.0 : 2.5;
        }
        if (synergyCount > 0) {
          base += synergyCount * 2.5;
        }
        if (ai.hasBlessing(BlessingId.huiJu)) {
          base += 1.5;
        }
      } else if (ai.hasBlessing(BlessingId.quanYuanZhengZhao) &&
          armyQuanYuanSynergies.contains(def.id)) {
        base += difficulty == AiDifficulty.hard ? 3.0 : 2.0;
      }

      // 裁军 locks hand size to 3: avoid when holding multi-card engines or
      // outside 3-card precision builds (王庭 / 7点).
      if (def.id == BlessingId.caiJun) {
        const caiJunConflicts = {
          BlessingId.zhongHun,
          BlessingId.cuYong,
          BlessingId.moWeiZhiJin,
          BlessingId.yiJiWeiSan,
          BlessingId.jiDan,
          BlessingId.xieTongZuoZhan,
        };
        final hasConflict = ai.blessings.any(
          (b) => caiJunConflicts.contains(b.id),
        );
        final hasComboTarget =
            ai.hasBlessing(BlessingId.sanWeiMoWang) ||
            ai.hasBlessing(BlessingId.qiDeJieFang);
        if (hasConflict) {
          base -= 12.0;
        } else if (hasComboTarget) {
          base += 2.0;
        } else if (prefArch != BlessingArchetype.royal &&
            prefArch != BlessingArchetype.seven) {
          base -= 10.0;
        }
      }

      if (difficulty == AiDifficulty.easy) {
        base += (rng.nextDouble() - 0.5) * 4.0;
      }
      return base;
    }

    if (slot.kind == ShopItemKind.cardPack) {
      double score = 3.5;
      if (price == 0) {
        // 《全员征召》0 金全拿 3 张牌无成本且不消耗祝福首购折扣，优先直接购买
        score += 20.0;
      }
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

class _DrawRiskSummary {
  const _DrawRiskSummary({
    required this.bustProb,
    required this.baoJunSaveProb,
    required this.fuShengSaveProb,
    required this.qiDeWanGeSaveProb,
    required this.colossusSaveProb,
    required this.mingJieSaveProb,
  });

  final double bustProb;
  final double baoJunSaveProb;
  final double fuShengSaveProb;
  final double qiDeWanGeSaveProb;
  final double colossusSaveProb;
  final double mingJieSaveProb;

  double get positiveRescueProb =>
      baoJunSaveProb + fuShengSaveProb + qiDeWanGeSaveProb + colossusSaveProb;
}
