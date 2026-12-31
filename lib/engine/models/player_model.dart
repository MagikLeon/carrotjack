import '../config/game_balance_config.dart';
import 'blessing_model.dart';
import 'card_model.dart';
import 'shop_model.dart';

enum SeatType { human, ai }

enum AiDifficulty {
  easy('简单', '偏向保守出牌，商店购买偏随机'),
  normal('普通', '具备流派构筑倾向，按牌库估算爆牌风险'),
  hard('困难', '精确计算剩余牌库爆牌率，深度围绕核心祝福构筑');

  const AiDifficulty(this.label, this.description);
  final String label;
  final String description;
}

enum StepDecision {
  none,
  draw,
  stand,

  /// Projected opponent state during stepDecision: choice is locked in,
  /// while whether it is draw or stand stays hidden until reveal.
  lockedHidden,
}

enum PendingInteractionKind {
  /// Drawn a card with 回溯 -> keep or discard
  retrospectDiscard,

  /// 入伍检查 -> view 3 cards from draw pile, pick 1 to draw
  enlistmentInspect,

  /// 变形 / 汇聚 / 壮大 / 分支 / 归一 -> pick 1 suit on obtain
  chooseBlessingSuit,

  /// Opening a CardPack -> pick 1 of 3 cards (or skip)
  choosePackCard,

  /// Opening a ChangePack -> simultaneously choose 1 of 4 effects & 1 of up to 7 deck cards (or skip)
  chooseChangeCardAndEffect,
}

class PendingInteraction {
  const PendingInteraction({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    this.cardCandidates = const [],
    this.blessingId,
    this.changePackType,
    this.targetCardId,
    this.changeOptions = const [],
  });

  final String id;
  final PendingInteractionKind kind;
  final String title;
  final String subtitle;
  final List<PlayingCard> cardCandidates;
  final BlessingId? blessingId;
  final ChangePackType? changePackType;
  final String? targetCardId;
  final List<ChangeOption> changeOptions;
}

class PlayerState {
  const PlayerState({
    required this.id,
    required this.name,
    required this.seatIndex,
    required this.seatType,
    required this.hp,
    required this.gold,
    required this.permanentDeck,
    required this.blessings,
    this.drawPile = const [],
    this.topDrawEnchantment,
    this.drawPileProjected = false,
    this.hand = const [],
    this.discardedThisRound = const [],
    this.permanentLimitBonus = 0,
    this.roundLimitBonus = 0,
    this.permanentExtraPoints = 0,
    this.roundExtraPoints = 0,
    this.roundPointAdjustment = 0,
    this.stood = false,
    this.busted = false,
    this.stepDecision = StepDecision.none,
    this.lieWangTriggersThisRound = 0,
    this.fuShengUsedThisRound = false,
    this.baoJunUsedThisRound = false,
    this.qiDeWanGeUsedThisRound = false,
    this.mingJieUsedThisRound = false,
    this.sevenTransgressionCount = 0,
    this.colossusOverstepTriggeredThisRound = false,
    this.freeAllPacksUsedThisShop = 0,
    this.goldTideGoldThisRound = 0,
    this.roundStartEmberIds = const [],
    this.guiYiUsedThisRound = false,
    this.ceFengUsedThisRound = false,
    this.faceCardsDrawnThisRound = 0,
    this.xieTongTriggersThisRound = 0,
    this.eliminated = false,
    this.eliminatedRound,
    this.bestRoundPoints,
    this.carrotPoints = 0,
    this.roundWinCount = 0,
    this.bustCount = 0,
    this.roundBonusCarrotPoints = 0,
    this.shopState,
    this.lockedShopSlots = const [],
    this.shopSeenBlessingCounts = const {},
    this.pendingInteractions = const [],
    this.roundLogs = const [],
  });

  final String id;
  final String name;
  final int seatIndex;
  final SeatType seatType;
  final int hp;
  final int gold;

  /// Permanent deck carried across rounds (modified by packs, changes, blessings).
  final List<PlayingCard> permanentDeck;
  final List<OwnedBlessing> blessings;

  // Per-round runtime state
  final List<PlayingCard> drawPile;

  /// Optional explicit top-of-deck enchantment cue (populated by StateProjector
  /// before sorting [drawPile] so clients see enchanted card backs without learning deck order).
  final CardEnchantment? topDrawEnchantment;

  /// Whether [drawPile] has been sanitized/reordered by [StateProjector].
  /// When true, [topDrawEnchantment] is authoritative (even when null) and
  /// [visibleTopDrawEnchantment] must not fall back to `drawPile.first`.
  final bool drawPileProjected;

  final List<PlayingCard> hand;
  final List<PlayingCard> discardedThisRound;

  final int permanentLimitBonus;
  final int roundLimitBonus;
  final int permanentExtraPoints;
  final int roundExtraPoints;

  /// Direct modification to live hand points (e.g. 歌利亚 +10, 7的挽歌 ->21, 命结 ->overflow).
  final int roundPointAdjustment;

  final bool stood;
  final bool busted;
  final StepDecision stepDecision;

  // Once/N-times-per-round trackers
  final int lieWangTriggersThisRound;
  final bool fuShengUsedThisRound;
  final bool baoJunUsedThisRound;
  final bool qiDeWanGeUsedThisRound;
  final bool mingJieUsedThisRound;

  /// Number of 《7的僭越》 triggers this round (resets each round, max 2).
  final int sevenTransgressionCount;

  /// Whether 《巨像越界》 prevented a bust and forced stand this round (resets each round).
  final bool colossusOverstepTriggeredThisRound;

  /// Number of free 3-card-take packs consumed by 《全员征召》 in the current shop (resets on shop entry & new round).
  final int freeAllPacksUsedThisShop;

  /// Gold already gained this round from 《黄金潮汐》 (capped per round, resets each round).
  final int goldTideGoldThisRound;

  /// Ember card IDs held by this player at round start (after round-start modifiers).
  /// Server-internal state used for round-end ember cooling; stripped in projections.
  final List<String> roundStartEmberIds;

  /// Whether 《“归一”》 has already converted a non-chosen-suit card this round.
  final bool guiYiUsedThisRound;

  /// Whether 《册封》 has already converted a non-face card this round.
  final bool ceFengUsedThisRound;

  /// Number of kept face cards drawn this round (for 《册封》 settlement bonus).
  final int faceCardsDrawnThisRound;

  /// Number of 《协同作战》 triggers this round (max 4 per round).
  final int xieTongTriggersThisRound;

  final bool eliminated;
  final int? eliminatedRound;

  /// Highest non-busted settled final points achieved by this player during the match.
  final int? bestRoundPoints;

  /// Cumulative carrot points in [MatchFormat.points] mode (starts at 0, uncapped).
  final int carrotPoints;

  /// Number of rounds where this player finished rank 1 (including ties, non-busted).
  final int roundWinCount;

  /// Number of rounds where this player ended settled as busted.
  final int bustCount;

  /// Carrot points gained via healing blessings during the current round (reset each round).
  final int roundBonusCarrotPoints;

  final ShopState? shopState;
  final List<ShopSlot> lockedShopSlots;

  /// Cumulative per-match count of how many times each blessing was newly
  /// generated into an unlocked shop slot for this player (excludes kept locks).
  final Map<BlessingId, int> shopSeenBlessingCounts;
  final List<PendingInteraction> pendingInteractions;
  final List<String> roundLogs;

  /// Visible enchantment on the top card back of [drawPile] (if any).
  /// [CardEnchantment.ember] is always disguised as a normal card back (`null`).
  CardEnchantment? get visibleTopDrawEnchantment {
    if (drawPile.isEmpty) return null;
    final raw = drawPileProjected
        ? topDrawEnchantment
        : (topDrawEnchantment ?? drawPile.first.enchantment);
    return raw == CardEnchantment.ember ? null : raw;
  }

  bool get isAlive => !eliminated && hp > 0;
  bool get hasPendingInteraction => pendingInteractions.isNotEmpty;
  PendingInteraction? get currentInteraction =>
      pendingInteractions.isEmpty ? null : pendingInteractions.first;

  bool hasBlessing(BlessingId id) => blessings.any((b) => b.id == id);

  OwnedBlessing? getBlessing(BlessingId id) {
    for (final b in blessings) {
      if (b.id == id) return b;
    }
    return null;
  }

  bool get cannotGainGold => hasBlessing(BlessingId.guZhuYiZhi);

  int pointLimit(int baseLimit) =>
      (baseLimit + permanentLimitBonus + roundLimitBonus).clamp(1, 999);

  int handLimit(int baseHandLimit) =>
      hasBlessing(BlessingId.caiJun) ? 3 : baseHandLimit;

  int get totalExtraPoints => permanentExtraPoints + roundExtraPoints;

  /// Remaining free all-3 card pack purchases granted by 《全员征召》 in the current shop.
  int remainingFreeAllPacks(GameBalanceConfig config) {
    if (!hasBlessing(BlessingId.quanYuanZhengZhao)) return 0;
    final limit = config.quanYuanZhengZhaoFreePacksPerShop;
    if (limit <= 0) return 0;
    return (limit - freeAllPacksUsedThisShop).clamp(0, limit);
  }

  PlayerState copyWith({
    String? name,
    SeatType? seatType,
    int? hp,
    int? gold,
    List<PlayingCard>? permanentDeck,
    List<OwnedBlessing>? blessings,
    List<PlayingCard>? drawPile,
    CardEnchantment? topDrawEnchantment,
    bool clearTopDrawEnchantment = false,
    bool? drawPileProjected,
    List<PlayingCard>? hand,
    List<PlayingCard>? discardedThisRound,
    int? permanentLimitBonus,
    int? roundLimitBonus,
    int? permanentExtraPoints,
    int? roundExtraPoints,
    int? roundPointAdjustment,
    bool? stood,
    bool? busted,
    StepDecision? stepDecision,
    int? lieWangTriggersThisRound,
    bool? fuShengUsedThisRound,
    bool? baoJunUsedThisRound,
    bool? qiDeWanGeUsedThisRound,
    bool? mingJieUsedThisRound,
    int? sevenTransgressionCount,
    bool? colossusOverstepTriggeredThisRound,
    int? freeAllPacksUsedThisShop,
    int? goldTideGoldThisRound,
    List<String>? roundStartEmberIds,
    bool? guiYiUsedThisRound,
    bool? ceFengUsedThisRound,
    int? faceCardsDrawnThisRound,
    int? xieTongTriggersThisRound,
    bool? eliminated,
    int? eliminatedRound,
    int? bestRoundPoints,
    int? carrotPoints,
    int? roundWinCount,
    int? bustCount,
    int? roundBonusCarrotPoints,
    ShopState? shopState,
    bool clearShopState = false,
    List<ShopSlot>? lockedShopSlots,
    Map<BlessingId, int>? shopSeenBlessingCounts,
    List<PendingInteraction>? pendingInteractions,
    List<String>? roundLogs,
  }) {
    return PlayerState(
      id: id,
      name: name ?? this.name,
      seatIndex: seatIndex,
      seatType: seatType ?? this.seatType,
      hp: hp ?? this.hp,
      gold: gold ?? this.gold,
      permanentDeck: permanentDeck ?? this.permanentDeck,
      blessings: blessings ?? this.blessings,
      drawPile: drawPile ?? this.drawPile,
      topDrawEnchantment: clearTopDrawEnchantment
          ? null
          : (topDrawEnchantment ?? this.topDrawEnchantment),
      drawPileProjected: drawPileProjected ?? this.drawPileProjected,
      hand: hand ?? this.hand,
      discardedThisRound: discardedThisRound ?? this.discardedThisRound,
      permanentLimitBonus: permanentLimitBonus ?? this.permanentLimitBonus,
      roundLimitBonus: roundLimitBonus ?? this.roundLimitBonus,
      permanentExtraPoints: permanentExtraPoints ?? this.permanentExtraPoints,
      roundExtraPoints: roundExtraPoints ?? this.roundExtraPoints,
      roundPointAdjustment: roundPointAdjustment ?? this.roundPointAdjustment,
      stood: stood ?? this.stood,
      busted: busted ?? this.busted,
      stepDecision: stepDecision ?? this.stepDecision,
      lieWangTriggersThisRound:
          lieWangTriggersThisRound ?? this.lieWangTriggersThisRound,
      fuShengUsedThisRound: fuShengUsedThisRound ?? this.fuShengUsedThisRound,
      baoJunUsedThisRound: baoJunUsedThisRound ?? this.baoJunUsedThisRound,
      qiDeWanGeUsedThisRound:
          qiDeWanGeUsedThisRound ?? this.qiDeWanGeUsedThisRound,
      mingJieUsedThisRound: mingJieUsedThisRound ?? this.mingJieUsedThisRound,
      sevenTransgressionCount:
          sevenTransgressionCount ?? this.sevenTransgressionCount,
      colossusOverstepTriggeredThisRound:
          colossusOverstepTriggeredThisRound ??
          this.colossusOverstepTriggeredThisRound,
      freeAllPacksUsedThisShop:
          freeAllPacksUsedThisShop ?? this.freeAllPacksUsedThisShop,
      goldTideGoldThisRound:
          goldTideGoldThisRound ?? this.goldTideGoldThisRound,
      roundStartEmberIds: roundStartEmberIds ?? this.roundStartEmberIds,
      guiYiUsedThisRound: guiYiUsedThisRound ?? this.guiYiUsedThisRound,
      ceFengUsedThisRound: ceFengUsedThisRound ?? this.ceFengUsedThisRound,
      faceCardsDrawnThisRound:
          faceCardsDrawnThisRound ?? this.faceCardsDrawnThisRound,
      xieTongTriggersThisRound:
          xieTongTriggersThisRound ?? this.xieTongTriggersThisRound,
      eliminated: eliminated ?? this.eliminated,
      eliminatedRound: eliminatedRound ?? this.eliminatedRound,
      bestRoundPoints: bestRoundPoints ?? this.bestRoundPoints,
      carrotPoints: carrotPoints ?? this.carrotPoints,
      roundWinCount: roundWinCount ?? this.roundWinCount,
      bustCount: bustCount ?? this.bustCount,
      roundBonusCarrotPoints:
          roundBonusCarrotPoints ?? this.roundBonusCarrotPoints,
      shopState: clearShopState ? null : (shopState ?? this.shopState),
      lockedShopSlots: lockedShopSlots ?? this.lockedShopSlots,
      shopSeenBlessingCounts:
          shopSeenBlessingCounts ?? this.shopSeenBlessingCounts,
      pendingInteractions: pendingInteractions ?? this.pendingInteractions,
      roundLogs: roundLogs ?? this.roundLogs,
    );
  }
}
