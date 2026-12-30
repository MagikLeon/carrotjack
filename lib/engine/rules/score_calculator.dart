import '../models/card_model.dart';
import '../models/round_modifier_model.dart';

/// Pure poker-21 score calculator with Ace 11/1 optimization and direct point adjustments.
class ScoreCalculator {
  ScoreCalculator._();

  /// Returns per-spade-card live point bonus for [modifier] (`+2` under 《黑桃刺客》, else `0`).
  static int spadeBonusForModifier(RoundModifierId? modifier) =>
      modifier == RoundModifierId.spadeAssassin ? 2 : 0;

  /// Calculates optimal hand points for [hand] under [pointLimit],
  /// including [pointAdjustment] (from 歌利亚 +10, 7的挽歌 ->21, 命结 ->overflow),
  /// [sevenTransgressionCount] (from 7的僭越, subtracting 7 per trigger),
  /// and [spadeBonusPerCard] (from 《黑桃刺客》, adding +2 per card matching spade).
  static HandScoreResult evaluate({
    required List<PlayingCard> hand,
    required int pointLimit,
    int pointAdjustment = 0,
    int sevenTransgressionCount = 0,
    int spadeBonusPerCard = 0,
  }) {
    int nonAceSum = 0;
    int aceCount = 0;
    int spadeCount = 0;

    for (final card in hand) {
      if (card.isAce) {
        aceCount++;
      } else {
        nonAceSum += card.effectiveValue;
      }
      if (spadeBonusPerCard != 0 && card.matchesSuit(CardSuit.spade)) {
        spadeCount++;
      }
    }

    // Start with all Aces as 11, then downgrade to 1 one-by-one while > pointLimit.
    int acesAsEleven = aceCount;
    int rawCardsSum = nonAceSum + aceCount * 11;
    int currentPoints =
        rawCardsSum +
        spadeCount * spadeBonusPerCard +
        pointAdjustment -
        sevenTransgressionCount * 7;

    while (currentPoints > pointLimit && acesAsEleven > 0) {
      acesAsEleven--;
      rawCardsSum -= 10;
      currentPoints -= 10;
    }

    return HandScoreResult(
      rawCardsSum: rawCardsSum,
      currentPoints: currentPoints,
      acesAsEleven: acesAsEleven,
      isBusted: currentPoints > pointLimit,
    );
  }

  /// Checks whether all cards in [cards] share at least one common suit (respecting 多彩).
  static bool isAllSameSuit(List<PlayingCard> cards) {
    if (cards.isEmpty) return false;
    for (final suit in CardSuit.values) {
      if (cards.every((c) => c.matchesSuit(suit))) {
        return true;
      }
    }
    return false;
  }

  /// Checks whether two cards can share a suit (respecting 多彩).
  static bool shareSuit(PlayingCard a, PlayingCard b) {
    if (a.isMulticolor || b.isMulticolor) return true;
    return a.suit == b.suit;
  }

  /// Maximum number of distinct suits represented by [cards] (多彩 greedily fills missing suits).
  static int maxDistinctSuitCount(List<PlayingCard> cards) {
    final fixedSuits = <CardSuit>{};
    int wildcards = 0;
    for (final c in cards) {
      if (c.isMulticolor) {
        wildcards++;
      } else {
        fixedSuits.add(c.suit);
      }
    }
    return (fixedSuits.length + wildcards).clamp(0, 4);
  }

  /// Exact J + Q + K check for 「三位魔王」.
  static bool isExactThreeDemonKings(List<PlayingCard> hand) {
    if (hand.length != 3) return false;
    final ranks = hand.map((c) => c.rank).toSet();
    return ranks.contains(CardRank.jack) &&
        ranks.contains(CardRank.queen) &&
        ranks.contains(CardRank.king);
  }

  /// Raw bust probability of drawing 1 card from [drawPile], strictly WITHOUT
  /// simulating future on-draw / on-bust blessings or enchantments.
  /// Returns 0% if [drawPile] is empty (empty drawPile auto-stands).
  static ({int bustCount, int totalCount, int percent})
  calculateRawBustProbability({
    required List<PlayingCard> hand,
    required List<PlayingCard> drawPile,
    required int pointLimit,
    int pointAdjustment = 0,
    int sevenTransgressionCount = 0,
    int spadeBonusPerCard = 0,
  }) {
    if (drawPile.isEmpty) {
      return (bustCount: 0, totalCount: 0, percent: 0);
    }

    int bustCount = 0;
    for (final c in drawPile) {
      final res = evaluate(
        hand: [...hand, c],
        pointLimit: pointLimit,
        pointAdjustment: pointAdjustment,
        sevenTransgressionCount: sevenTransgressionCount,
        spadeBonusPerCard: spadeBonusPerCard,
      );
      if (res.isBusted) bustCount++;
    }

    final total = drawPile.length;
    final percent = ((bustCount * 100) / total).round();
    return (bustCount: bustCount, totalCount: total, percent: percent);
  }
}
