import '../models/blessing_model.dart';
import '../models/player_model.dart';

/// Playback speed multiplier for match-table animations and event pacing.
///
/// Ambient effects (e.g. `EnchantmentClockScope`), home screen carousel, and
/// button press feedback intentionally ignore this setting.
enum AnimationSpeed {
  slow(0.5, '0.5x', '慢速细看演出'),
  normal(1.0, '1x', '标准节奏'),
  fast(2.0, '2x', '双倍速快节奏');

  const AnimationSpeed(this.multiplier, this.label, this.description);

  final double multiplier;
  final String label;
  final String description;
}

/// Per-phase soft countdown presets for multiplayer rooms (unlimited in single-player).
enum TurnTimerPreset {
  standard(
    label: '标准节奏',
    description: '决策 20s · 交互 15s · 结算 5s · 商店 60s',
    decisionSeconds: 20,
    interactionSeconds: 15,
    settlementSeconds: 5,
    shopSeconds: 60,
    disconnectGraceSeconds: 15,
  ),
  relaxed(
    label: '宽松开黑',
    description: '决策 35s · 交互 25s · 结算 8s · 商店 90s',
    decisionSeconds: 35,
    interactionSeconds: 25,
    settlementSeconds: 8,
    shopSeconds: 90,
    disconnectGraceSeconds: 20,
  ),
  unlimited(
    label: '无限时间',
    description: '在线不限时（仅断线阻塞时启用 20s 兜底）',
    decisionSeconds: null,
    interactionSeconds: null,
    settlementSeconds: null,
    shopSeconds: null,
    disconnectGraceSeconds: 20,
  );

  const TurnTimerPreset({
    required this.label,
    required this.description,
    required this.decisionSeconds,
    required this.interactionSeconds,
    required this.settlementSeconds,
    required this.shopSeconds,
    required this.disconnectGraceSeconds,
  });

  final String label;
  final String description;
  final int? decisionSeconds;
  final int? interactionSeconds;
  final int? settlementSeconds;
  final int? shopSeconds;
  final int disconnectGraceSeconds;
}

/// Shop owned-archetype preference intensity for normal blessing rolls.
enum ArchetypeBoostPreset {
  off(1.0, 0.0, '关闭', '纯均匀随机，不向已有体系倾斜'),
  standard(2.5, 0.5, '标准', '适度提高已有体系出现率（2.5x）'),
  strong(4.0, 1.0, '强定向', '大幅提高已有体系出现率（4.0x），更易凑齐套装');

  const ArchetypeBoostPreset(
    this.weightMultiplier,
    this.stackBonus,
    this.label,
    this.description,
  );

  final double weightMultiplier;
  final double stackBonus;
  final String label;
  final String description;
}

/// Active blessing card pool mode for a match.
enum CardPoolMode {
  classic('经典', '仅原版 55 张官方祝福'),
  reverie('狂想', '启用狂想扩展祝福与流派觉醒附加池');

  const CardPoolMode(this.label, this.description);

  final String label;
  final String description;
}

/// Shared match-level ruleset used by both single-player settings and
/// multiplayer rooms (`RoomConfig` is a direct alias of this class).
///
/// Adding a new match-wide rule here automatically flows through JSON sync,
/// host-override display in `RulesSettingsScreen`, and `toGameBalanceConfig()`.
class MatchRulesConfig {
  const MatchRulesConfig({
    this.aiDifficulty = AiDifficulty.normal,
    this.timerPreset = TurnTimerPreset.standard,
    this.animationSpeed = AnimationSpeed.normal,
    this.archetypeBoostPreset = ArchetypeBoostPreset.standard,
    this.cardPoolMode = CardPoolMode.classic,
  });

  /// Default ruleset for offline single-player matches (unlimited turn timers).
  static const MatchRulesConfig singlePlayerDefault = MatchRulesConfig(
    timerPreset: TurnTimerPreset.unlimited,
  );

  final AiDifficulty aiDifficulty;
  final TurnTimerPreset timerPreset;
  final AnimationSpeed animationSpeed;
  final ArchetypeBoostPreset archetypeBoostPreset;
  final CardPoolMode cardPoolMode;

  MatchRulesConfig copyWith({
    AiDifficulty? aiDifficulty,
    TurnTimerPreset? timerPreset,
    AnimationSpeed? animationSpeed,
    ArchetypeBoostPreset? archetypeBoostPreset,
    CardPoolMode? cardPoolMode,
  }) {
    return MatchRulesConfig(
      aiDifficulty: aiDifficulty ?? this.aiDifficulty,
      timerPreset: timerPreset ?? this.timerPreset,
      animationSpeed: animationSpeed ?? this.animationSpeed,
      archetypeBoostPreset: archetypeBoostPreset ?? this.archetypeBoostPreset,
      cardPoolMode: cardPoolMode ?? this.cardPoolMode,
    );
  }

  /// Derives the authoritative [GameBalanceConfig] for starting a [GameEngine].
  GameBalanceConfig toGameBalanceConfig() {
    return GameBalanceConfig(
      timerPreset: timerPreset,
      ownedArchetypeWeightMultiplier: archetypeBoostPreset.weightMultiplier,
      ownedArchetypeStackBonus: archetypeBoostPreset.stackBonus,
      cardPoolMode: cardPoolMode,
    );
  }

  Map<String, dynamic> toJson() => {
    'aiDifficulty': aiDifficulty.name,
    'timerPreset': timerPreset.name,
    'animationSpeed': animationSpeed.name,
    'archetypeBoostPreset': archetypeBoostPreset.name,
    'cardPoolMode': cardPoolMode.name,
  };

  static MatchRulesConfig fromJson(Map<String, dynamic> m) {
    final diffName = m['aiDifficulty'] as String?;
    final timerName = m['timerPreset'] as String?;
    final speedName = m['animationSpeed'] as String?;
    final boostName = m['archetypeBoostPreset'] as String?;
    final poolName = m['cardPoolMode'] as String?;
    return MatchRulesConfig(
      aiDifficulty: AiDifficulty.values.firstWhere(
        (v) => v.name == diffName,
        orElse: () => AiDifficulty.normal,
      ),
      timerPreset: TurnTimerPreset.values.firstWhere(
        (v) => v.name == timerName,
        orElse: () => TurnTimerPreset.standard,
      ),
      animationSpeed: AnimationSpeed.values.firstWhere(
        (v) => v.name == speedName,
        orElse: () => AnimationSpeed.normal,
      ),
      archetypeBoostPreset: ArchetypeBoostPreset.values.firstWhere(
        (v) => v.name == boostName,
        orElse: () => ArchetypeBoostPreset.standard,
      ),
      cardPoolMode: CardPoolMode.values.firstWhere(
        (v) => v.name == poolName,
        orElse: () => CardPoolMode.classic,
      ),
    );
  }
}

/// Centralized tunable balance & economy configuration for 巫数乱斗：改 (carrotjack).
/// All prices, HP, round damages, and discount rules live here for 1-second tweaking.
class GameBalanceConfig {
  const GameBalanceConfig({
    this.playerCount = 4,
    this.initialDeckSize = 10,
    this.initialHp = 10,
    this.maxHp = 10,
    this.initialGold = 3,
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
    this.ownedArchetypeWeightMultiplier = 2.5,
    this.ownedArchetypeStackBonus = 0.5,
    this.archetypeBoostExclusions = const {BlessingArchetype.utility},
    this.cardPoolMode = CardPoolMode.classic,
    this.awakeningExtraWeightMultiplier = 2.0,
    this.goldByRank = const [6, 5, 4, 4],
    this.bustedGold = 3,
    this.packChoiceCount = 3,
    this.changeInspectCount = 7,
    this.randomChangeEffectChoices = 4,
    this.turnTimerSeconds,
    this.timerPreset = TurnTimerPreset.unlimited,
  });

  static const GameBalanceConfig standard = GameBalanceConfig();

  final int playerCount;
  final int initialDeckSize;
  final int initialHp;
  final int maxHp;
  final int initialGold;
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

  /// Weight multiplier for unowned normal blessings whose archetype is already
  /// owned by the player (baseline weight for non-owned archetypes is 1.0).
  /// Set to 1.0 (with [ownedArchetypeStackBonus] == 0.0) for pure uniform rolls.
  final double ownedArchetypeWeightMultiplier;

  /// Optional extra weight added per additional owned normal blessing of the
  /// same archetype beyond the first (0.0 = no stacking).
  final double ownedArchetypeStackBonus;

  /// Archetypes excluded from owned-archetype shop weight boosts.
  final Set<BlessingArchetype> archetypeBoostExclusions;

  /// Active blessing card pool mode (classic 55 official vs reverie expanded).
  final CardPoolMode cardPoolMode;

  /// Relative sampling weight for archetype-awakening extra blessings when
  /// eligible (generic extra blessings have baseline weight 1.0).
  final double awakeningExtraWeightMultiplier;

  /// Base gold awarded by rank in rounds 1..5 (0-based: 1st=6, 2nd=5, 3rd=4, 4th=4).
  /// Later rounds add [goldBonusForRound].
  final List<int> goldByRank;
  final int bustedGold;

  // Pack / Change interaction sizes
  final int packChoiceCount;
  final int changeInspectCount;
  final int randomChangeEffectChoices;

  /// Optional turn timer (null in single-player; enabled for future multiplayer).
  final int? turnTimerSeconds;

  /// Per-phase soft countdown preset used in multiplayer rooms.
  final TurnTimerPreset timerPreset;

  /// Official round HP deduction for non-1st-place players:
  /// Round 1: -1, Round 2-3: -2, Round 4+: -3.
  int damageForRound(int roundNumber) {
    if (roundNumber <= 1) return 1;
    if (roundNumber <= 3) return 2;
    return 3;
  }

  /// Additional gold added to every rank & busted tier by 1-based round number:
  /// Round 1-5: +0, Round 6: +2, Round 7: +3, Round 8+: +4.
  int goldBonusForRound(int roundNumber) {
    if (roundNumber <= 5) return 0;
    if (roundNumber == 6) return 2;
    if (roundNumber == 7) return 3;
    return 4;
  }

  /// Gold reward for given 1-based rank (or busted) and 1-based round number.
  int goldForRank(int rank, {required bool busted, int roundNumber = 1}) {
    final base = busted
        ? bustedGold
        : goldByRank[(rank - 1).clamp(0, goldByRank.length - 1)];
    return base + goldBonusForRound(roundNumber);
  }

  /// Refresh cost for the Nth refresh (0-based) in the current shop phase.
  int refreshCostForCount(int refreshesDone) {
    if (refreshCosts.isEmpty) return 0;
    final idx = refreshesDone.clamp(0, refreshCosts.length - 1);
    return refreshCosts[idx];
  }

  /// Sampling weight for an unowned normal blessing candidate of [archetype]
  /// given how many normal blessings of that archetype the player already owns.
  double normalBlessingWeightForOwnedCount(
    BlessingArchetype archetype,
    int ownedInArchetype,
  ) {
    if (ownedInArchetype <= 0 ||
        archetype == BlessingArchetype.extra ||
        archetypeBoostExclusions.contains(archetype)) {
      return 1.0;
    }
    final weight =
        ownedArchetypeWeightMultiplier +
        (ownedInArchetype - 1) * ownedArchetypeStackBonus;
    return weight > 0 ? weight : 1.0;
  }
}
