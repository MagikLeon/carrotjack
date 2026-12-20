/// Centralized tunable balance & economy configuration for 巫术乱斗.
/// All prices, HP, round damages, and discount rules live here for 1-second tweaking.
class GameBalanceConfig {
  const GameBalanceConfig({
    this.playerCount = 4,
    this.initialDeckSize = 10,
    this.initialHp = 10,
    this.maxHp = 10,
    this.defaultPointLimit = 21,
    this.defaultHandLimit = 15,
    this.maxNormalBlessings = 4,
    this.shopSlotCount = 5,
    this.normalBlessingPrice = 6,
    this.normalBlessingDiscountPrice = 3,
    this.extraBlessingPrice = 10,
    this.extraBlessingDiscountPrice = 6,
    this.cardPackPrice = 1,
    this.changePackPrice = 2,
    this.refreshCosts = const [0, 1, 2, 3],
    this.guaranteedDiscountRounds = 3,
    this.laterRoundDiscountChance = 0.40,
    this.extraBlessingAppearChance = 0.14,
    this.goldByRank = const [6, 5, 4, 4],
    this.bustedGold = 3,
    this.packChoiceCount = 3,
    this.changeInspectCount = 7,
    this.randomChangeEffectChoices = 4,
    this.turnTimerSeconds,
  });

  static const GameBalanceConfig standard = GameBalanceConfig();

  final int playerCount;
  final int initialDeckSize;
  final int initialHp;
  final int maxHp;
  final int defaultPointLimit;
  final int defaultHandLimit;
  final int maxNormalBlessings;

  // Shop slots & pricing
  final int shopSlotCount;
  final int normalBlessingPrice;
  final int normalBlessingDiscountPrice;
  final int extraBlessingPrice;
  final int extraBlessingDiscountPrice;
  final int cardPackPrice;
  final int changePackPrice;

  /// Refresh cost by 0-based refresh index within a single shop phase.
  /// Index 0 => 0g (free), 1 => 1g, 2 => 2g, 3+ => 3g.
  final List<int> refreshCosts;

  /// Rounds 1..guaranteedDiscountRounds always start shop with 1st-blessing discount active.
  final int guaranteedDiscountRounds;

  /// Chance on later rounds for shop to start with 1st-blessing discount active.
  final double laterRoundDiscountChance;

  /// Probability that a blessing slot rolls one of the 4 slotless extra blessings.
  final double extraBlessingAppearChance;

  /// Gold awarded by rank (0-based: 1st=6, 2nd=5, 3rd=4, 4th=4).
  final List<int> goldByRank;
  final int bustedGold;

  // Pack / Change interaction sizes
  final int packChoiceCount;
  final int changeInspectCount;
  final int randomChangeEffectChoices;

  /// Optional turn timer (null in single-player; enabled for future multiplayer).
  final int? turnTimerSeconds;

  /// Official round HP deduction for non-1st-place players:
  /// Round 1: -1, Round 2-3: -2, Round 4+: -3.
  int damageForRound(int roundNumber) {
    if (roundNumber <= 1) return 1;
    if (roundNumber <= 3) return 2;
    return 3;
  }

  /// Gold reward for given 1-based rank (or busted).
  int goldForRank(int rank, {required bool busted}) {
    if (busted) return bustedGold;
    final idx = (rank - 1).clamp(0, goldByRank.length - 1);
    return goldByRank[idx];
  }

  /// Refresh cost for the Nth refresh (0-based) in the current shop phase.
  int refreshCostForCount(int refreshesDone) {
    if (refreshCosts.isEmpty) return 0;
    final idx = refreshesDone.clamp(0, refreshCosts.length - 1);
    return refreshCosts[idx];
  }
}
