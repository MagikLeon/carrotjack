enum CardSuit {
  spade('黑桃', '♠', isRed: false),
  heart('红桃', '♥', isRed: true),
  diamond('方片', '♦', isRed: true),
  club('梅花', '♣', isRed: false);

  const CardSuit(this.label, this.symbol, {required this.isRed});

  final String label;
  final String symbol;
  final bool isRed;
}

enum CardRank {
  ace('A', 11, isAce: true),
  two('2', 2, isNumber: true),
  three('3', 3, isNumber: true),
  four('4', 4, isNumber: true),
  five('5', 5, isNumber: true),
  six('6', 6, isNumber: true),
  seven('7', 7, isNumber: true),
  eight('8', 8, isNumber: true),
  nine('9', 9, isNumber: true),
  ten('10', 10, isNumber: true),
  jack('J', 10, isFace: true),
  queen('Q', 10, isFace: true),
  king('K', 10, isFace: true);

  const CardRank(
    this.label,
    this.baseValue, {
    this.isAce = false,
    this.isNumber = false,
    this.isFace = false,
  });

  final String label;
  final int baseValue;
  final bool isAce;
  final bool isNumber;
  final bool isFace;

  static List<CardRank> get numberRanks => const [
    CardRank.two,
    CardRank.three,
    CardRank.four,
    CardRank.five,
    CardRank.six,
    CardRank.seven,
    CardRank.eight,
    CardRank.nine,
    CardRank.ten,
  ];

  static List<CardRank> get smallNumberRanks => const [
    CardRank.two,
    CardRank.three,
    CardRank.four,
    CardRank.five,
    CardRank.six,
  ];

  static List<CardRank> get largeNumberRanks => const [
    CardRank.seven,
    CardRank.eight,
    CardRank.nine,
    CardRank.ten,
  ];

  static List<CardRank> get faceRanks => const [
    CardRank.jack,
    CardRank.queen,
    CardRank.king,
  ];

  static CardRank? fromNumberValue(int value) {
    return switch (value) {
      2 => CardRank.two,
      3 => CardRank.three,
      4 => CardRank.four,
      5 => CardRank.five,
      6 => CardRank.six,
      7 => CardRank.seven,
      8 => CardRank.eight,
      9 => CardRank.nine,
      10 => CardRank.ten,
      _ => null,
    };
  }
}

enum CardEnchantment {
  multicolor('多彩', '这张牌可以被视为任意花色。', isPermanent: true),
  retrospect('回溯', '抽到这张牌时，可以选择丢弃这张牌。', isPermanent: true),
  gold('黄金', '抽到这张牌时，获得 5 巫术金块，该牌失去附术·黄金。', isPermanent: false),
  kingdom('王国', '抽到这张牌时，该牌失去附术·王国，本轮点数上限 +3。', isPermanent: false),
  ember(
    '火种',
    '抽到时消耗：扣本轮上限；未爆获赏并升阶传出（3 阶拆弹），爆牌炸膛；整轮未触发轮末降 1 阶漂移（1 阶熄灭）。',
    isPermanent: false,
    isExpanded: true,
  );

  const CardEnchantment(
    this.label,
    this.description, {
    required this.isPermanent,
    this.isExpanded = false,
  });

  final String label;
  final String description;
  final bool isPermanent;
  final bool isExpanded;

  /// The 4 original official enchantments (excluding expanded [ember]).
  static const List<CardEnchantment> basicValues = [
    multicolor,
    retrospect,
    gold,
    kingdom,
  ];
}

class PlayingCard {
  const PlayingCard({
    required this.id,
    required this.suit,
    required this.rank,
    this.enchantment,
    this.emberTier,
    this.isTemporary = false,
    this.numberValueOverride,
    this.isBlindHidden = false,
  });

  final String id;
  final CardSuit suit;
  final CardRank rank;
  final CardEnchantment? enchantment;

  /// Heat tier (`1..3`) when [enchantment] is [CardEnchantment.ember]; null otherwise.
  final int? emberTier;

  /// Temporary cards (e.g. from 一即为三 or auto-added when deck empties)
  /// exist only for the current round and are cleared after settlement.
  final bool isTemporary;

  /// Used if a number card's point value is pushed below 2 (e.g. 2 -> 1 by 昭示哀悼/换血).
  final int? numberValueOverride;

  /// True only for sanitized opponent placeholder cards produced by [StateProjector]
  /// under 《盲盒牌桌》 so the UI renders face-down card backs without leaking identity.
  final bool isBlindHidden;

  bool get isNumberCard => rank.isNumber;
  bool get isFaceCard => rank.isFace;
  bool get isAce => rank.isAce;
  bool get isMulticolor => enchantment == CardEnchantment.multicolor;
  bool get isEmber => enchantment == CardEnchantment.ember;
  int get resolvedEmberTier => isEmber ? (emberTier ?? 1).clamp(1, 3) : 0;

  /// Effective point value for non-Ace cards (for Ace, ScoreCalculator handles 11/1).
  int get effectiveValue {
    if (rank.isNumber && numberValueOverride != null) {
      return numberValueOverride!;
    }
    return rank.baseValue;
  }

  /// Whether this card matches [targetSuit] (accounting for 多彩).
  bool matchesSuit(CardSuit targetSuit) {
    return isMulticolor || suit == targetSuit;
  }

  /// Whether this card has an effective value of 7 (used by 7-archetype blessings).
  bool get isSeven =>
      rank == CardRank.seven &&
      (numberValueOverride == null || numberValueOverride == 7);

  String get displayLabel {
    if (rank.isNumber &&
        numberValueOverride != null &&
        numberValueOverride != rank.baseValue) {
      return '$numberValueOverride';
    }
    return rank.label;
  }

  PlayingCard copyWith({
    String? id,
    CardSuit? suit,
    CardRank? rank,
    CardEnchantment? enchantment,
    bool clearEnchantment = false,
    int? emberTier,
    bool clearEmberTier = false,
    bool? isTemporary,
    int? numberValueOverride,
    bool clearNumberValueOverride = false,
    bool? isBlindHidden,
  }) {
    final nextEnchantment = clearEnchantment
        ? null
        : (enchantment ?? this.enchantment);
    final int? nextEmberTier;
    if (clearEnchantment ||
        clearEmberTier ||
        nextEnchantment != CardEnchantment.ember) {
      nextEmberTier = null;
    } else {
      nextEmberTier = (emberTier ?? this.emberTier ?? 1).clamp(1, 3);
    }
    return PlayingCard(
      id: id ?? this.id,
      suit: suit ?? this.suit,
      rank: rank ?? this.rank,
      enchantment: nextEnchantment,
      emberTier: nextEmberTier,
      isTemporary: isTemporary ?? this.isTemporary,
      numberValueOverride: clearNumberValueOverride
          ? null
          : (numberValueOverride ?? this.numberValueOverride),
      isBlindHidden: isBlindHidden ?? this.isBlindHidden,
    );
  }

  /// Shifts a number card's value by [delta] (mutating rank within 2..10 so 6+1 becomes 7).
  PlayingCard shiftNumberValue(int delta) {
    if (!isNumberCard) return this;
    final nextVal = (effectiveValue + delta).clamp(1, 10);
    final mappedRank = CardRank.fromNumberValue(nextVal);
    if (mappedRank != null) {
      return copyWith(rank: mappedRank, clearNumberValueOverride: true);
    }
    // Value == 1 (pushed below 2)
    return copyWith(rank: CardRank.two, numberValueOverride: 1);
  }

  @override
  String toString() {
    final ench = enchantment == null
        ? ''
        : (isEmber
              ? '[${enchantment!.label}$resolvedEmberTier]'
              : '[${enchantment!.label}]');
    final temp = isTemporary ? '(临)' : '';
    return '${suit.symbol}$displayLabel$ench$temp';
  }
}

class HandScoreResult {
  const HandScoreResult({
    required this.rawCardsSum,
    required this.currentPoints,
    required this.acesAsEleven,
    required this.isBusted,
  });

  final int rawCardsSum;
  final int currentPoints;
  final int acesAsEleven;
  final bool isBusted;
}
