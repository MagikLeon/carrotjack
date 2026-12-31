import '../config/game_balance_config.dart';
import '../game_actions.dart';
import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/game_state.dart';
import '../models/player_model.dart';
import '../models/round_modifier_model.dart';
import '../models/shop_model.dart';
import '../models/trigger_event.dart';

/// Hand-written pure Dart JSON codecs for all engine models and [GameAction]s.
/// Zero Flutter / codegen dependencies — shared by local client & Dart server.
abstract final class EngineJson {
  static T _enumByName<T extends Enum>(
    List<T> values,
    Object? raw,
    String field,
  ) {
    if (raw is String) {
      for (final v in values) {
        if (v.name == raw) return v;
      }
    }
    throw FormatException('Invalid enum value "$raw" for field "$field"');
  }

  static T? _nullableEnumByName<T extends Enum>(
    List<T> values,
    Object? raw,
    String field,
  ) {
    if (raw == null) return null;
    return _enumByName(values, raw, field);
  }

  static List<int> _intList(Object? raw) {
    if (raw is! List) return const [];
    return List<int>.unmodifiable(raw.map((e) => (e as num).toInt()));
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const [];
    return List<String>.unmodifiable(raw.map((e) => e as String));
  }

  static Map<String, dynamic> _map(Object? raw) {
    return Map<String, dynamic>.from(raw! as Map);
  }

  static Map<BlessingId, int> _blessingCountMap(Object? raw) {
    if (raw is! Map || raw.isEmpty) return const {};
    return Map<BlessingId, int>.unmodifiable({
      for (final entry in raw.entries)
        _enumByName(BlessingId.values, entry.key, 'shopSeenBlessingCounts'):
            (entry.value as num).toInt(),
    });
  }

  // ===========================================================================
  // GameBalanceConfig
  // ===========================================================================

  static Map<String, dynamic> configToJson(GameBalanceConfig c) => {
    'playerCount': c.playerCount,
    'initialDeckSize': c.initialDeckSize,
    'initialHp': c.initialHp,
    'maxHp': c.maxHp,
    'initialGold': c.initialGold,
    'defaultPointLimit': c.defaultPointLimit,
    'defaultHandLimit': c.defaultHandLimit,
    'maxStepsPerRound': c.maxStepsPerRound,
    'quanYuanZhengZhaoFreePacksPerShop': c.quanYuanZhengZhaoFreePacksPerShop,
    'maxNormalBlessings': c.maxNormalBlessings,
    'shopSlotCount': c.shopSlotCount,
    'normalBlessingPrice': c.normalBlessingPrice,
    'normalBlessingDiscountPrice': c.normalBlessingDiscountPrice,
    'extraBlessingPrice': c.extraBlessingPrice,
    'extraBlessingDiscountPrice': c.extraBlessingDiscountPrice,
    'cardPackPrice': c.cardPackPrice,
    'changePackPrice': c.changePackPrice,
    'refreshCosts': c.refreshCosts,
    'guaranteedDiscountRounds': c.guaranteedDiscountRounds,
    'laterRoundDiscountChance': c.laterRoundDiscountChance,
    'ownedArchetypeWeightMultiplier': c.ownedArchetypeWeightMultiplier,
    'ownedArchetypeStackBonus': c.ownedArchetypeStackBonus,
    'archetypeBoostExclusions': c.archetypeBoostExclusions
        .map((e) => e.name)
        .toList(growable: false),
    'cardPoolMode': c.cardPoolMode.name,
    'matchFormat': c.matchFormat.name,
    'enableRoundModifiers': c.enableRoundModifiers,
    'maxGlobalEmbers': c.maxGlobalEmbers,
    'maxPlayerEmbers': c.maxPlayerEmbers,
    'emberShuffleTopWindow': c.emberShuffleTopWindow,
    if (c.emberAirdropMaxGlobalEmbers != 3)
      'emberAirdropMaxGlobalEmbers': c.emberAirdropMaxGlobalEmbers,
    if (c.emberAirdropLeaderTopWindow != 3)
      'emberAirdropLeaderTopWindow': c.emberAirdropLeaderTopWindow,
    if (c.emberAirdropExtraPointsBonus != 4)
      'emberAirdropExtraPointsBonus': c.emberAirdropExtraPointsBonus,
    'goldTideMaxGoldPerRound': c.goldTideMaxGoldPerRound,
    'nightMarketFreeRefreshes': c.nightMarketFreeRefreshes,
    'nightMarketChangePackPrice': c.nightMarketChangePackPrice,
    'pointsMatchTotalRounds': c.pointsMatchTotalRounds,
    'pointsByRank': c.pointsByRank,
    'pointsDoubleStartRound': c.pointsDoubleStartRound,
    'pointsHealMaxCarrotPerTrigger': c.pointsHealMaxCarrotPerTrigger,
    'pointsHealOverflowGoldPerUnit': c.pointsHealOverflowGoldPerUnit,
    'awakeningExtraWeightMultiplier': c.awakeningExtraWeightMultiplier,
    'goldByRank': c.goldByRank,
    'bustedGold': c.bustedGold,
    'packChoiceCount': c.packChoiceCount,
    'changeInspectCount': c.changeInspectCount,
    'randomChangeEffectChoices': c.randomChangeEffectChoices,
    'turnTimerSeconds': c.turnTimerSeconds,
    'timerPreset': c.timerPreset.name,
  };

  static GameBalanceConfig configFromJson(
    Map<String, dynamic> m,
  ) => GameBalanceConfig(
    playerCount: (m['playerCount'] as num?)?.toInt() ?? 4,
    initialDeckSize: (m['initialDeckSize'] as num?)?.toInt() ?? 10,
    initialHp: (m['initialHp'] as num?)?.toInt() ?? 10,
    maxHp: (m['maxHp'] as num?)?.toInt() ?? 10,
    initialGold: (m['initialGold'] as num?)?.toInt() ?? 3,
    defaultPointLimit: (m['defaultPointLimit'] as num?)?.toInt() ?? 21,
    defaultHandLimit: (m['defaultHandLimit'] as num?)?.toInt() ?? 15,
    maxStepsPerRound: (m['maxStepsPerRound'] as num?)?.toInt() ?? 21,
    quanYuanZhengZhaoFreePacksPerShop:
        (m['quanYuanZhengZhaoFreePacksPerShop'] as num?)?.toInt() ?? 2,
    maxNormalBlessings: (m['maxNormalBlessings'] as num?)?.toInt() ?? 4,
    shopSlotCount: (m['shopSlotCount'] as num?)?.toInt() ?? 5,
    normalBlessingPrice: (m['normalBlessingPrice'] as num?)?.toInt() ?? 6,
    normalBlessingDiscountPrice:
        (m['normalBlessingDiscountPrice'] as num?)?.toInt() ?? 3,
    extraBlessingPrice: (m['extraBlessingPrice'] as num?)?.toInt() ?? 10,
    extraBlessingDiscountPrice:
        (m['extraBlessingDiscountPrice'] as num?)?.toInt() ?? 6,
    cardPackPrice: (m['cardPackPrice'] as num?)?.toInt() ?? 1,
    changePackPrice: (m['changePackPrice'] as num?)?.toInt() ?? 2,
    refreshCosts: m['refreshCosts'] != null
        ? _intList(m['refreshCosts'])
        : const [0, 1, 2, 3],
    guaranteedDiscountRounds:
        (m['guaranteedDiscountRounds'] as num?)?.toInt() ?? 3,
    laterRoundDiscountChance:
        (m['laterRoundDiscountChance'] as num?)?.toDouble() ?? 0.40,
    ownedArchetypeWeightMultiplier:
        (m['ownedArchetypeWeightMultiplier'] as num?)?.toDouble() ?? 2.5,
    ownedArchetypeStackBonus:
        (m['ownedArchetypeStackBonus'] as num?)?.toDouble() ?? 0.5,
    archetypeBoostExclusions: m['archetypeBoostExclusions'] is List
        ? Set<BlessingArchetype>.unmodifiable(
            (m['archetypeBoostExclusions'] as List).map(
              (e) => _enumByName(
                BlessingArchetype.values,
                e,
                'archetypeBoostExclusions',
              ),
            ),
          )
        : const {BlessingArchetype.utility},
    cardPoolMode: m['cardPoolMode'] != null
        ? _enumByName(CardPoolMode.values, m['cardPoolMode'], 'cardPoolMode')
        : CardPoolMode.classic,
    matchFormat: m['matchFormat'] != null
        ? _enumByName(MatchFormat.values, m['matchFormat'], 'matchFormat')
        : MatchFormat.survival,
    enableRoundModifiers: (m['enableRoundModifiers'] as bool?) ?? false,
    maxGlobalEmbers: (m['maxGlobalEmbers'] as num?)?.toInt() ?? 2,
    maxPlayerEmbers: (m['maxPlayerEmbers'] as num?)?.toInt() ?? 1,
    emberShuffleTopWindow: (m['emberShuffleTopWindow'] as num?)?.toInt() ?? 6,
    emberAirdropMaxGlobalEmbers:
        (m['emberAirdropMaxGlobalEmbers'] as num?)?.toInt() ?? 3,
    emberAirdropLeaderTopWindow:
        (m['emberAirdropLeaderTopWindow'] as num?)?.toInt() ?? 3,
    emberAirdropExtraPointsBonus:
        (m['emberAirdropExtraPointsBonus'] as num?)?.toInt() ?? 4,
    goldTideMaxGoldPerRound:
        (m['goldTideMaxGoldPerRound'] as num?)?.toInt() ?? 6,
    nightMarketFreeRefreshes:
        (m['nightMarketFreeRefreshes'] as num?)?.toInt() ?? 3,
    nightMarketChangePackPrice:
        (m['nightMarketChangePackPrice'] as num?)?.toInt() ?? 1,
    pointsMatchTotalRounds: (m['pointsMatchTotalRounds'] as num?)?.toInt() ?? 8,
    pointsByRank: m['pointsByRank'] != null
        ? _intList(m['pointsByRank'])
        : const [4, 2, 1, 0],
    pointsDoubleStartRound: (m['pointsDoubleStartRound'] as num?)?.toInt() ?? 7,
    pointsHealMaxCarrotPerTrigger:
        (m['pointsHealMaxCarrotPerTrigger'] as num?)?.toInt() ?? 1,
    pointsHealOverflowGoldPerUnit:
        (m['pointsHealOverflowGoldPerUnit'] as num?)?.toInt() ?? 3,
    awakeningExtraWeightMultiplier:
        (m['awakeningExtraWeightMultiplier'] as num?)?.toDouble() ?? 2.0,
    goldByRank: m['goldByRank'] != null
        ? _intList(m['goldByRank'])
        : const [6, 5, 4, 4],
    bustedGold: (m['bustedGold'] as num?)?.toInt() ?? 3,
    packChoiceCount: (m['packChoiceCount'] as num?)?.toInt() ?? 3,
    changeInspectCount: (m['changeInspectCount'] as num?)?.toInt() ?? 7,
    randomChangeEffectChoices:
        (m['randomChangeEffectChoices'] as num?)?.toInt() ?? 4,
    turnTimerSeconds: (m['turnTimerSeconds'] as num?)?.toInt(),
    timerPreset: m['timerPreset'] != null
        ? _enumByName(TurnTimerPreset.values, m['timerPreset'], 'timerPreset')
        : TurnTimerPreset.unlimited,
  );

  // ===========================================================================
  // PlayingCard & OwnedBlessing
  // ===========================================================================

  static Map<String, dynamic> cardToJson(PlayingCard c) => {
    'id': c.id,
    'suit': c.suit.name,
    'rank': c.rank.name,
    if (c.enchantment != null) 'enchantment': c.enchantment!.name,
    if (c.isEmber && c.emberTier != null) 'emberTier': c.emberTier,
    if (c.isTemporary) 'isTemporary': true,
    if (c.numberValueOverride != null)
      'numberValueOverride': c.numberValueOverride,
    if (c.isBlindHidden) 'isBlindHidden': true,
  };

  static PlayingCard cardFromJson(Map<String, dynamic> m) => PlayingCard(
    id: m['id'] as String,
    suit: _enumByName(CardSuit.values, m['suit'], 'suit'),
    rank: _enumByName(CardRank.values, m['rank'], 'rank'),
    enchantment: _nullableEnumByName(
      CardEnchantment.values,
      m['enchantment'],
      'enchantment',
    ),
    emberTier: (m['emberTier'] as num?)?.toInt(),
    isTemporary: (m['isTemporary'] as bool?) ?? false,
    numberValueOverride: (m['numberValueOverride'] as num?)?.toInt(),
    isBlindHidden: (m['isBlindHidden'] as bool?) ?? false,
  );

  static Map<String, dynamic> blessingToJson(OwnedBlessing b) => {
    'id': b.id.name,
    if (b.chosenSuit != null) 'chosenSuit': b.chosenSuit!.name,
  };

  static OwnedBlessing blessingFromJson(Map<String, dynamic> m) =>
      OwnedBlessing(
        id: _enumByName(BlessingId.values, m['id'], 'blessingId'),
        chosenSuit: _nullableEnumByName(
          CardSuit.values,
          m['chosenSuit'],
          'chosenSuit',
        ),
      );

  // ===========================================================================
  // Shop & PendingInteraction
  // ===========================================================================

  static Map<String, dynamic> shopSlotToJson(ShopSlot s) => {
    'slotIndex': s.slotIndex,
    'kind': s.kind.name,
    'basePrice': s.basePrice,
    'purchased': s.purchased,
    if (s.locked) 'locked': true,
    if (s.blessingId != null) 'blessingId': s.blessingId!.name,
    if (s.isExtraBlessing) 'isExtraBlessing': true,
    if (s.cardPackType != null) 'cardPackType': s.cardPackType!.name,
    if (s.changePackType != null) 'changePackType': s.changePackType!.name,
  };

  static ShopSlot shopSlotFromJson(Map<String, dynamic> m) => ShopSlot(
    slotIndex: (m['slotIndex'] as num).toInt(),
    kind: _enumByName(ShopItemKind.values, m['kind'], 'kind'),
    basePrice: (m['basePrice'] as num).toInt(),
    purchased: (m['purchased'] as bool?) ?? false,
    locked: (m['locked'] as bool?) ?? false,
    blessingId: _nullableEnumByName(
      BlessingId.values,
      m['blessingId'],
      'blessingId',
    ),
    isExtraBlessing: (m['isExtraBlessing'] as bool?) ?? false,
    cardPackType: _nullableEnumByName(
      CardPackType.values,
      m['cardPackType'],
      'cardPackType',
    ),
    changePackType: _nullableEnumByName(
      ChangePackType.values,
      m['changePackType'],
      'changePackType',
    ),
  );

  static Map<String, dynamic> shopPackLootToJson(ShopPackLoot loot) => {
    'id': loot.id,
    'packType': loot.packType.name,
    'cards': [for (final c in loot.cards) cardToJson(c)],
    'doubledByKuoJun': loot.doubledByKuoJun,
  };

  static ShopPackLoot shopPackLootFromJson(Map<String, dynamic> m) =>
      ShopPackLoot(
        id: m['id'] as String,
        packType: _enumByName(CardPackType.values, m['packType'], 'packType'),
        cards: List<PlayingCard>.unmodifiable(
          (m['cards'] as List? ?? const []).map((e) => cardFromJson(_map(e))),
        ),
        doubledByKuoJun: (m['doubledByKuoJun'] as bool?) ?? false,
      );

  static Map<String, dynamic> shopStateToJson(ShopState s) => {
    'slots': [for (final slot in s.slots) shopSlotToJson(slot)],
    'blessingDiscountActive': s.blessingDiscountActive,
    'refreshesDone': s.refreshesDone,
    'ready': s.ready,
    'freeRefreshesRemaining': s.freeRefreshesRemaining,
    if (s.changePackPriceOverride != null)
      'changePackPriceOverride': s.changePackPriceOverride,
    if (s.lastPackLoot != null)
      'lastPackLoot': shopPackLootToJson(s.lastPackLoot!),
  };

  static ShopState shopStateFromJson(Map<String, dynamic> m) => ShopState(
    slots: List<ShopSlot>.unmodifiable(
      (m['slots'] as List? ?? const []).map((e) => shopSlotFromJson(_map(e))),
    ),
    blessingDiscountActive: (m['blessingDiscountActive'] as bool?) ?? false,
    refreshesDone: (m['refreshesDone'] as num?)?.toInt() ?? 0,
    ready: (m['ready'] as bool?) ?? false,
    freeRefreshesRemaining: (m['freeRefreshesRemaining'] as num?)?.toInt() ?? 0,
    changePackPriceOverride: (m['changePackPriceOverride'] as num?)?.toInt(),
    lastPackLoot: m['lastPackLoot'] != null
        ? shopPackLootFromJson(_map(m['lastPackLoot']))
        : null,
  );

  static Map<String, dynamic> changeOptionToJson(ChangeOption o) => {
    'id': o.id,
    'kind': o.kind.name,
    'label': o.label,
    if (o.suit != null) 'suit': o.suit!.name,
    if (o.enchantment != null) 'enchantment': o.enchantment!.name,
    if (o.disabledReason != null) 'disabledReason': o.disabledReason,
  };

  static ChangeOption changeOptionFromJson(Map<String, dynamic> m) =>
      ChangeOption(
        id: m['id'] as String,
        kind: _enumByName(ChangeEffectKind.values, m['kind'], 'kind'),
        label: m['label'] as String,
        suit: _nullableEnumByName(CardSuit.values, m['suit'], 'suit'),
        enchantment: _nullableEnumByName(
          CardEnchantment.values,
          m['enchantment'],
          'enchantment',
        ),
        disabledReason: m['disabledReason'] as String?,
      );

  static Map<String, dynamic> pendingInteractionToJson(
    PendingInteraction p,
  ) => {
    'id': p.id,
    'kind': p.kind.name,
    'title': p.title,
    'subtitle': p.subtitle,
    'cardCandidates': [for (final c in p.cardCandidates) cardToJson(c)],
    if (p.blessingId != null) 'blessingId': p.blessingId!.name,
    if (p.changePackType != null) 'changePackType': p.changePackType!.name,
    if (p.targetCardId != null) 'targetCardId': p.targetCardId,
    'changeOptions': [for (final o in p.changeOptions) changeOptionToJson(o)],
  };

  static PendingInteraction pendingInteractionFromJson(
    Map<String, dynamic> m,
  ) => PendingInteraction(
    id: m['id'] as String,
    kind: _enumByName(PendingInteractionKind.values, m['kind'], 'kind'),
    title: m['title'] as String,
    subtitle: m['subtitle'] as String,
    cardCandidates: List<PlayingCard>.unmodifiable(
      (m['cardCandidates'] as List? ?? const []).map(
        (e) => cardFromJson(_map(e)),
      ),
    ),
    blessingId: _nullableEnumByName(
      BlessingId.values,
      m['blessingId'],
      'blessingId',
    ),
    changePackType: _nullableEnumByName(
      ChangePackType.values,
      m['changePackType'],
      'changePackType',
    ),
    targetCardId: m['targetCardId'] as String?,
    changeOptions: List<ChangeOption>.unmodifiable(
      (m['changeOptions'] as List? ?? const []).map(
        (e) => changeOptionFromJson(_map(e)),
      ),
    ),
  );

  // ===========================================================================
  // PlayerState
  // ===========================================================================

  static Map<String, dynamic> playerToJson(PlayerState p) => {
    'id': p.id,
    'name': p.name,
    'seatIndex': p.seatIndex,
    'seatType': p.seatType.name,
    'hp': p.hp,
    'gold': p.gold,
    'permanentDeck': [for (final c in p.permanentDeck) cardToJson(c)],
    'blessings': [for (final b in p.blessings) blessingToJson(b)],
    'drawPile': [for (final c in p.drawPile) cardToJson(c)],
    if (p.topDrawEnchantment != null)
      'topDrawEnchantment': p.topDrawEnchantment!.name,
    if (p.drawPileProjected) 'drawPileProjected': true,
    'hand': [for (final c in p.hand) cardToJson(c)],
    'discardedThisRound': [for (final c in p.discardedThisRound) cardToJson(c)],
    'permanentLimitBonus': p.permanentLimitBonus,
    'roundLimitBonus': p.roundLimitBonus,
    'permanentExtraPoints': p.permanentExtraPoints,
    'roundExtraPoints': p.roundExtraPoints,
    'roundPointAdjustment': p.roundPointAdjustment,
    'stood': p.stood,
    'busted': p.busted,
    'stepDecision': p.stepDecision.name,
    'lieWangTriggersThisRound': p.lieWangTriggersThisRound,
    'fuShengUsedThisRound': p.fuShengUsedThisRound,
    'baoJunUsedThisRound': p.baoJunUsedThisRound,
    'qiDeWanGeUsedThisRound': p.qiDeWanGeUsedThisRound,
    'mingJieUsedThisRound': p.mingJieUsedThisRound,
    'sevenTransgressionCount': p.sevenTransgressionCount,
    'colossusOverstepTriggeredThisRound': p.colossusOverstepTriggeredThisRound,
    'freeAllPacksUsedThisShop': p.freeAllPacksUsedThisShop,
    'goldTideGoldThisRound': p.goldTideGoldThisRound,
    if (p.roundStartEmberIds.isNotEmpty)
      'roundStartEmberIds': p.roundStartEmberIds,
    if (p.guiYiUsedThisRound) 'guiYiUsedThisRound': true,
    if (p.ceFengUsedThisRound) 'ceFengUsedThisRound': true,
    if (p.faceCardsDrawnThisRound != 0)
      'faceCardsDrawnThisRound': p.faceCardsDrawnThisRound,
    if (p.xieTongTriggersThisRound != 0)
      'xieTongTriggersThisRound': p.xieTongTriggersThisRound,
    'eliminated': p.eliminated,
    if (p.eliminatedRound != null) 'eliminatedRound': p.eliminatedRound,
    if (p.bestRoundPoints != null) 'bestRoundPoints': p.bestRoundPoints,
    'carrotPoints': p.carrotPoints,
    'roundWinCount': p.roundWinCount,
    'bustCount': p.bustCount,
    'roundBonusCarrotPoints': p.roundBonusCarrotPoints,
    if (p.shopState != null) 'shopState': shopStateToJson(p.shopState!),
    'lockedShopSlots': [for (final s in p.lockedShopSlots) shopSlotToJson(s)],
    if (p.shopSeenBlessingCounts.isNotEmpty)
      'shopSeenBlessingCounts': {
        for (final entry in p.shopSeenBlessingCounts.entries)
          entry.key.name: entry.value,
      },
    'pendingInteractions': [
      for (final i in p.pendingInteractions) pendingInteractionToJson(i),
    ],
    'roundLogs': p.roundLogs,
  };

  static PlayerState playerFromJson(Map<String, dynamic> m) => PlayerState(
    id: m['id'] as String,
    name: m['name'] as String,
    seatIndex: (m['seatIndex'] as num).toInt(),
    seatType: _enumByName(SeatType.values, m['seatType'], 'seatType'),
    hp: (m['hp'] as num).toInt(),
    gold: (m['gold'] as num).toInt(),
    permanentDeck: List<PlayingCard>.unmodifiable(
      (m['permanentDeck'] as List? ?? const []).map(
        (e) => cardFromJson(_map(e)),
      ),
    ),
    blessings: List<OwnedBlessing>.unmodifiable(
      (m['blessings'] as List? ?? const []).map(
        (e) => blessingFromJson(_map(e)),
      ),
    ),
    drawPile: List<PlayingCard>.unmodifiable(
      (m['drawPile'] as List? ?? const []).map((e) => cardFromJson(_map(e))),
    ),
    topDrawEnchantment: _nullableEnumByName(
      CardEnchantment.values,
      m['topDrawEnchantment'],
      'topDrawEnchantment',
    ),
    drawPileProjected: (m['drawPileProjected'] as bool?) ?? false,
    hand: List<PlayingCard>.unmodifiable(
      (m['hand'] as List? ?? const []).map((e) => cardFromJson(_map(e))),
    ),
    discardedThisRound: List<PlayingCard>.unmodifiable(
      (m['discardedThisRound'] as List? ?? const []).map(
        (e) => cardFromJson(_map(e)),
      ),
    ),
    permanentLimitBonus: (m['permanentLimitBonus'] as num?)?.toInt() ?? 0,
    roundLimitBonus: (m['roundLimitBonus'] as num?)?.toInt() ?? 0,
    permanentExtraPoints: (m['permanentExtraPoints'] as num?)?.toInt() ?? 0,
    roundExtraPoints: (m['roundExtraPoints'] as num?)?.toInt() ?? 0,
    roundPointAdjustment: (m['roundPointAdjustment'] as num?)?.toInt() ?? 0,
    stood: (m['stood'] as bool?) ?? false,
    busted: (m['busted'] as bool?) ?? false,
    stepDecision: _enumByName(
      StepDecision.values,
      m['stepDecision'] ?? StepDecision.none.name,
      'stepDecision',
    ),
    lieWangTriggersThisRound:
        (m['lieWangTriggersThisRound'] as num?)?.toInt() ?? 0,
    fuShengUsedThisRound: (m['fuShengUsedThisRound'] as bool?) ?? false,
    baoJunUsedThisRound: (m['baoJunUsedThisRound'] as bool?) ?? false,
    qiDeWanGeUsedThisRound: (m['qiDeWanGeUsedThisRound'] as bool?) ?? false,
    mingJieUsedThisRound: (m['mingJieUsedThisRound'] as bool?) ?? false,
    sevenTransgressionCount:
        (m['sevenTransgressionCount'] as num?)?.toInt() ?? 0,
    colossusOverstepTriggeredThisRound:
        (m['colossusOverstepTriggeredThisRound'] as bool?) ?? false,
    freeAllPacksUsedThisShop:
        (m['freeAllPacksUsedThisShop'] as num?)?.toInt() ??
        (((m['freeAllPackUsedThisShop'] as bool?) ?? false) ? 1 : 0),
    goldTideGoldThisRound: (m['goldTideGoldThisRound'] as num?)?.toInt() ?? 0,
    roundStartEmberIds: _stringList(m['roundStartEmberIds']),
    guiYiUsedThisRound: (m['guiYiUsedThisRound'] as bool?) ?? false,
    ceFengUsedThisRound: (m['ceFengUsedThisRound'] as bool?) ?? false,
    faceCardsDrawnThisRound:
        (m['faceCardsDrawnThisRound'] as num?)?.toInt() ?? 0,
    xieTongTriggersThisRound:
        (m['xieTongTriggersThisRound'] as num?)?.toInt() ?? 0,
    eliminated: (m['eliminated'] as bool?) ?? false,
    eliminatedRound: (m['eliminatedRound'] as num?)?.toInt(),
    bestRoundPoints: (m['bestRoundPoints'] as num?)?.toInt(),
    carrotPoints: (m['carrotPoints'] as num?)?.toInt() ?? 0,
    roundWinCount: (m['roundWinCount'] as num?)?.toInt() ?? 0,
    bustCount: (m['bustCount'] as num?)?.toInt() ?? 0,
    roundBonusCarrotPoints: (m['roundBonusCarrotPoints'] as num?)?.toInt() ?? 0,
    shopState: m['shopState'] != null
        ? shopStateFromJson(_map(m['shopState']))
        : null,
    lockedShopSlots: List<ShopSlot>.unmodifiable(
      (m['lockedShopSlots'] as List? ?? const []).map(
        (e) => shopSlotFromJson(_map(e)),
      ),
    ),
    shopSeenBlessingCounts: _blessingCountMap(m['shopSeenBlessingCounts']),
    pendingInteractions: List<PendingInteraction>.unmodifiable(
      (m['pendingInteractions'] as List? ?? const []).map(
        (e) => pendingInteractionFromJson(_map(e)),
      ),
    ),
    roundLogs: _stringList(m['roundLogs']),
  );

  // ===========================================================================
  // TriggerEvent & VisualSeatSnapshot
  // ===========================================================================

  static Map<String, dynamic> triggerEffectItemToJson(TriggerEffectItem item) =>
      {'icon': item.icon.name, 'label': item.label};

  static TriggerEffectItem triggerEffectItemFromJson(Map<String, dynamic> m) =>
      TriggerEffectItem(
        icon: _enumByName(TriggerEffectIcon.values, m['icon'], 'icon'),
        label: m['label'] as String,
      );

  static Map<String, dynamic> visualSeatSnapshotToJson(VisualSeatSnapshot s) =>
      {
        'currentPoints': s.currentPoints,
        'pointLimit': s.pointLimit,
        'extraPoints': s.extraPoints,
        'busted': s.busted,
      };

  static VisualSeatSnapshot visualSeatSnapshotFromJson(
    Map<String, dynamic> m,
  ) => VisualSeatSnapshot(
    currentPoints: (m['currentPoints'] as num).toInt(),
    pointLimit: (m['pointLimit'] as num).toInt(),
    extraPoints: (m['extraPoints'] as num).toInt(),
    busted: (m['busted'] as bool?) ?? false,
  );

  static Map<String, dynamic> triggerSeatDeltaToJson(TriggerSeatDelta d) => {
    'seatIndex': d.seatIndex,
    'playerId': d.playerId,
    if (d.scoreDelta != null) 'scoreDelta': d.scoreDelta,
    if (d.scoreBadgeText != null) 'scoreBadgeText': d.scoreBadgeText,
    if (d.limitDelta != null) 'limitDelta': d.limitDelta,
    if (d.extraDelta != null) 'extraDelta': d.extraDelta,
    if (d.snapshot != null) 'snapshot': visualSeatSnapshotToJson(d.snapshot!),
  };

  static TriggerSeatDelta triggerSeatDeltaFromJson(Map<String, dynamic> m) =>
      TriggerSeatDelta(
        seatIndex: (m['seatIndex'] as num).toInt(),
        playerId: m['playerId'] as String,
        scoreDelta: (m['scoreDelta'] as num?)?.toInt(),
        scoreBadgeText: m['scoreBadgeText'] as String?,
        limitDelta: (m['limitDelta'] as num?)?.toInt(),
        extraDelta: (m['extraDelta'] as num?)?.toInt(),
        snapshot: m['snapshot'] != null
            ? visualSeatSnapshotFromJson(_map(m['snapshot']))
            : null,
      );

  static Map<String, dynamic> cardMutationToJson(CardMutationRecord r) => {
    'before': cardToJson(r.before),
    'after': cardToJson(r.after),
  };

  static CardMutationRecord cardMutationFromJson(Map<String, dynamic> m) =>
      CardMutationRecord(
        before: cardFromJson(_map(m['before'])),
        after: cardFromJson(_map(m['after'])),
      );

  static Map<String, dynamic> triggerEventToJson(TriggerEvent ev) => {
    'id': ev.id,
    'seatIndex': ev.seatIndex,
    'playerId': ev.playerId,
    'playerName': ev.playerName,
    'timing': ev.timing.name,
    'sourceName': ev.sourceName,
    'sourceSubtitle': ev.sourceSubtitle,
    'effects': [for (final item in ev.effects) triggerEffectItemToJson(item)],
    if (ev.blessingId != null) 'blessingId': ev.blessingId!.name,
    if (ev.enchantment != null) 'enchantment': ev.enchantment!.name,
    if (ev.modifierId != null) 'modifierId': ev.modifierId!.name,
    if (ev.isBlindCardReveal) 'isBlindCardReveal': true,
    if (ev.subjectCardId != null) 'subjectCardId': ev.subjectCardId,
    if (ev.cardMutations.isNotEmpty)
      'cardMutations': [
        for (final r in ev.cardMutations) cardMutationToJson(r),
      ],
    if (ev.removedCardIds.isNotEmpty) 'removedCardIds': ev.removedCardIds,
    if (ev.discardedCard != null)
      'discardedCard': cardToJson(ev.discardedCard!),
    if (ev.discardedHandIndex != null)
      'discardedHandIndex': ev.discardedHandIndex,
    if (ev.emberCoolingFromPlayerId != null)
      'emberCoolingFromPlayerId': ev.emberCoolingFromPlayerId,
    if (ev.emberCoolingToPlayerId != null)
      'emberCoolingToPlayerId': ev.emberCoolingToPlayerId,
    if (ev.emberCoolingFromTier != null)
      'emberCoolingFromTier': ev.emberCoolingFromTier,
    if (ev.emberCoolingToTier != null)
      'emberCoolingToTier': ev.emberCoolingToTier,
    if (ev.seatDeltas.isNotEmpty)
      'seatDeltas': [for (final d in ev.seatDeltas) triggerSeatDeltaToJson(d)],
  };

  static TriggerEvent triggerEventFromJson(Map<String, dynamic> m) =>
      TriggerEvent(
        id: m['id'] as String,
        seatIndex: (m['seatIndex'] as num).toInt(),
        playerId: m['playerId'] as String,
        playerName: m['playerName'] as String,
        timing: _enumByName(TriggerTiming.values, m['timing'], 'timing'),
        sourceName: m['sourceName'] as String,
        sourceSubtitle: m['sourceSubtitle'] as String,
        effects: List<TriggerEffectItem>.unmodifiable(
          (m['effects'] as List? ?? const []).map(
            (e) => triggerEffectItemFromJson(_map(e)),
          ),
        ),
        blessingId: _nullableEnumByName(
          BlessingId.values,
          m['blessingId'],
          'blessingId',
        ),
        enchantment: _nullableEnumByName(
          CardEnchantment.values,
          m['enchantment'],
          'enchantment',
        ),
        modifierId: _nullableEnumByName(
          RoundModifierId.values,
          m['modifierId'],
          'modifierId',
        ),
        isBlindCardReveal: (m['isBlindCardReveal'] as bool?) ?? false,
        subjectCardId: m['subjectCardId'] as String?,
        cardMutations: List<CardMutationRecord>.unmodifiable(
          (m['cardMutations'] as List? ?? const []).map(
            (e) => cardMutationFromJson(_map(e)),
          ),
        ),
        removedCardIds: _stringList(m['removedCardIds']),
        discardedCard: m['discardedCard'] != null
            ? cardFromJson(_map(m['discardedCard']))
            : null,
        discardedHandIndex: (m['discardedHandIndex'] as num?)?.toInt(),
        emberCoolingFromPlayerId: m['emberCoolingFromPlayerId'] as String?,
        emberCoolingToPlayerId: m['emberCoolingToPlayerId'] as String?,
        emberCoolingFromTier: (m['emberCoolingFromTier'] as num?)?.toInt(),
        emberCoolingToTier: (m['emberCoolingToTier'] as num?)?.toInt(),
        seatDeltas: List<TriggerSeatDelta>.unmodifiable(
          (m['seatDeltas'] as List? ?? const []).map(
            (e) => triggerSeatDeltaFromJson(_map(e)),
          ),
        ),
      );

  // ===========================================================================
  // Settlement & GameState
  // ===========================================================================

  static Map<String, dynamic> settledScoreToJson(SettledScoreSnapshot s) => {
    'basePoints': s.basePoints,
    'extraPoints': s.extraPoints,
    'finalPoints': s.finalPoints,
    'triggeredNotes': s.triggeredNotes,
    if (s.handSnapshot != null)
      'handSnapshot': [for (final c in s.handSnapshot!) cardToJson(c)],
  };

  static SettledScoreSnapshot settledScoreFromJson(Map<String, dynamic> m) =>
      SettledScoreSnapshot(
        basePoints: (m['basePoints'] as num).toInt(),
        extraPoints: (m['extraPoints'] as num).toInt(),
        finalPoints: (m['finalPoints'] as num).toInt(),
        triggeredNotes: _stringList(m['triggeredNotes']),
        handSnapshot: m['handSnapshot'] != null
            ? List<PlayingCard>.unmodifiable(
                (m['handSnapshot'] as List).map((e) => cardFromJson(_map(e))),
              )
            : null,
      );

  static Map<String, dynamic> playerRoundResultToJson(PlayerRoundResult r) => {
    'playerId': r.playerId,
    'playerName': r.playerName,
    'rank': r.rank,
    'busted': r.busted,
    'basePoints': r.basePoints,
    'extraPoints': r.extraPoints,
    'finalPoints': r.finalPoints,
    'pointLimit': r.pointLimit,
    'hpDelta': r.hpDelta,
    'goldDelta': r.goldDelta,
    'hpAfter': r.hpAfter,
    'pointsDelta': r.pointsDelta,
    'rankPointsDelta': r.rankPointsDelta,
    'bonusPointsDelta': r.bonusPointsDelta,
    'pointsAfter': r.pointsAfter,
    'handSnapshot': [for (final c in r.handSnapshot) cardToJson(c)],
    'notes': r.notes,
  };

  static PlayerRoundResult playerRoundResultFromJson(Map<String, dynamic> m) =>
      PlayerRoundResult(
        playerId: m['playerId'] as String,
        playerName: m['playerName'] as String,
        rank: (m['rank'] as num).toInt(),
        busted: (m['busted'] as bool?) ?? false,
        basePoints: (m['basePoints'] as num).toInt(),
        extraPoints: (m['extraPoints'] as num).toInt(),
        finalPoints: (m['finalPoints'] as num).toInt(),
        pointLimit: (m['pointLimit'] as num).toInt(),
        hpDelta: (m['hpDelta'] as num).toInt(),
        goldDelta: (m['goldDelta'] as num).toInt(),
        hpAfter: (m['hpAfter'] as num).toInt(),
        pointsDelta: (m['pointsDelta'] as num?)?.toInt() ?? 0,
        rankPointsDelta: (m['rankPointsDelta'] as num?)?.toInt() ?? 0,
        bonusPointsDelta: (m['bonusPointsDelta'] as num?)?.toInt() ?? 0,
        pointsAfter: (m['pointsAfter'] as num?)?.toInt() ?? 0,
        handSnapshot: List<PlayingCard>.unmodifiable(
          (m['handSnapshot'] as List? ?? const []).map(
            (e) => cardFromJson(_map(e)),
          ),
        ),
        notes: _stringList(m['notes']),
      );

  static Map<String, dynamic> settlementRecordToJson(RoundSettlementRecord r) =>
      {
        'roundNumber': r.roundNumber,
        'results': [for (final res in r.results) playerRoundResultToJson(res)],
      };

  static RoundSettlementRecord settlementRecordFromJson(
    Map<String, dynamic> m,
  ) => RoundSettlementRecord(
    roundNumber: (m['roundNumber'] as num).toInt(),
    results: List<PlayerRoundResult>.unmodifiable(
      (m['results'] as List? ?? const []).map(
        (e) => playerRoundResultFromJson(_map(e)),
      ),
    ),
  );

  static Map<String, dynamic> gameStateToJson(GameState s) => {
    'config': configToJson(s.config),
    'aiDifficulty': s.aiDifficulty.name,
    'roundNumber': s.roundNumber,
    'stepNumber': s.stepNumber,
    'startingPlayerIndex': s.startingPlayerIndex,
    'activePointerSeatIndex': s.activePointerSeatIndex,
    'phase': s.phase.name,
    'players': [for (final p in s.players) playerToJson(p)],
    if (s.activeRoundModifier != null)
      'activeRoundModifier': s.activeRoundModifier!.name,
    if (s.scheduledModifierRounds.isNotEmpty)
      'scheduledModifierRounds': s.scheduledModifierRounds,
    if (s.usedRoundModifiers.isNotEmpty)
      'usedRoundModifiers': [for (final id in s.usedRoundModifiers) id.name],
    'normalRoundsSinceModifier': s.normalRoundsSinceModifier,
    'revealDrawQueue': s.revealDrawQueue,
    'settleQueue': s.settleQueue,
    if (s.emberCoolingResolvedThisRound) 'emberCoolingResolvedThisRound': true,
    if (s.blindRevealedPlayerIds.isNotEmpty)
      'blindRevealedPlayerIds': s.blindRevealedPlayerIds,
    'settledScores': {
      for (final entry in s.settledScores.entries)
        entry.key: settledScoreToJson(entry.value),
    },
    if (s.activeSettlementBanner != null)
      'activeSettlementBanner': s.activeSettlementBanner,
    'lastDispatchEvents': [
      for (final ev in s.lastDispatchEvents) triggerEventToJson(ev),
    ],
    if (s.activePlaybackEvent != null)
      'activePlaybackEvent': triggerEventToJson(s.activePlaybackEvent!),
    'playbackSeatSnapshots': {
      for (final entry in s.playbackSeatSnapshots.entries)
        entry.key: visualSeatSnapshotToJson(entry.value),
    },
    if (s.lastSettlement != null)
      'lastSettlement': settlementRecordToJson(s.lastSettlement!),
    'settlementReadyPlayerIds': s.settlementReadyPlayerIds,
    if (s.winnerId != null) 'winnerId': s.winnerId,
    'battleLog': s.battleLog,
  };

  static GameState gameStateFromJson(Map<String, dynamic> m) {
    final settledRaw = m['settledScores'] as Map? ?? const {};
    final playbackRaw = m['playbackSeatSnapshots'] as Map? ?? const {};
    return GameState(
      config: configFromJson(_map(m['config'])),
      aiDifficulty: _enumByName(
        AiDifficulty.values,
        m['aiDifficulty'],
        'aiDifficulty',
      ),
      roundNumber: (m['roundNumber'] as num).toInt(),
      stepNumber: (m['stepNumber'] as num).toInt(),
      startingPlayerIndex: (m['startingPlayerIndex'] as num).toInt(),
      activePointerSeatIndex: (m['activePointerSeatIndex'] as num).toInt(),
      phase: _enumByName(GamePhase.values, m['phase'], 'phase'),
      players: List<PlayerState>.unmodifiable(
        (m['players'] as List).map((e) => playerFromJson(_map(e))),
      ),
      activeRoundModifier: _nullableEnumByName(
        RoundModifierId.values,
        m['activeRoundModifier'],
        'activeRoundModifier',
      ),
      scheduledModifierRounds: _intList(m['scheduledModifierRounds']),
      usedRoundModifiers: List<RoundModifierId>.unmodifiable(
        (m['usedRoundModifiers'] as List? ?? const []).map(
          (e) => _enumByName(RoundModifierId.values, e, 'usedRoundModifiers'),
        ),
      ),
      normalRoundsSinceModifier:
          (m['normalRoundsSinceModifier'] as num?)?.toInt() ?? 0,
      revealDrawQueue: _intList(m['revealDrawQueue']),
      settleQueue: _intList(m['settleQueue']),
      emberCoolingResolvedThisRound:
          (m['emberCoolingResolvedThisRound'] as bool?) ?? false,
      blindRevealedPlayerIds: _stringList(m['blindRevealedPlayerIds']),
      settledScores: Map<String, SettledScoreSnapshot>.unmodifiable({
        for (final entry in settledRaw.entries)
          entry.key as String: settledScoreFromJson(_map(entry.value)),
      }),
      activeSettlementBanner: m['activeSettlementBanner'] as String?,
      lastDispatchEvents: List<TriggerEvent>.unmodifiable(
        (m['lastDispatchEvents'] as List? ?? const []).map(
          (e) => triggerEventFromJson(_map(e)),
        ),
      ),
      activePlaybackEvent: m['activePlaybackEvent'] != null
          ? triggerEventFromJson(_map(m['activePlaybackEvent']))
          : null,
      playbackSeatSnapshots: Map<String, VisualSeatSnapshot>.unmodifiable({
        for (final entry in playbackRaw.entries)
          entry.key as String: visualSeatSnapshotFromJson(_map(entry.value)),
      }),
      lastSettlement: m['lastSettlement'] != null
          ? settlementRecordFromJson(_map(m['lastSettlement']))
          : null,
      settlementReadyPlayerIds: _stringList(m['settlementReadyPlayerIds']),
      winnerId: m['winnerId'] as String?,
      battleLog: _stringList(m['battleLog']),
    );
  }

  // ===========================================================================
  // GameAction (all 14 sealed subclasses)
  // ===========================================================================

  static Map<String, dynamic> actionToJson(GameAction action) =>
      switch (action) {
        DrawCardAction() => {'type': 'draw_card', 'playerId': action.playerId},
        StandAction() => {'type': 'stand', 'playerId': action.playerId},
        ResolveRetrospectAction() => {
          'type': 'resolve_retrospect',
          'playerId': action.playerId,
          'discard': action.discard,
        },
        ResolveEnlistmentAction() => {
          'type': 'resolve_enlistment',
          'playerId': action.playerId,
          'chosenCardId': action.chosenCardId,
        },
        ResolveBlessingSuitAction() => {
          'type': 'resolve_blessing_suit',
          'playerId': action.playerId,
          'suit': action.suit.name,
        },
        ResolvePackCardAction() => {
          'type': 'resolve_pack_card',
          'playerId': action.playerId,
          if (action.chosenCardId != null) 'chosenCardId': action.chosenCardId,
        },
        ResolveChangeAction() => {
          'type': 'resolve_change',
          'playerId': action.playerId,
          if (action.targetCardId != null) 'targetCardId': action.targetCardId,
          if (action.optionId != null) 'optionId': action.optionId,
          'skip': action.skip,
        },
        ShopBuySlotAction() => {
          'type': 'shop_buy_slot',
          'playerId': action.playerId,
          'slotIndex': action.slotIndex,
        },
        ShopToggleLockAction() => {
          'type': 'shop_toggle_lock',
          'playerId': action.playerId,
          'slotIndex': action.slotIndex,
        },
        ShopRefreshAction() => {
          'type': 'shop_refresh',
          'playerId': action.playerId,
        },
        ShopReadyAction() => {
          'type': 'shop_ready',
          'playerId': action.playerId,
        },
        ProceedFromSettlementAction() => {
          'type': 'proceed_from_settlement',
          'playerId': action.playerId,
          if (action.force) 'force': true,
        },
        AdvanceStepRevealAction() => {
          'type': 'advance_step_reveal',
          'playerId': action.playerId,
        },
        AdvanceSettlementStepAction() => {
          'type': 'advance_settlement_step',
          'playerId': action.playerId,
        },
        ConvertSeatToAiAction() => {
          'type': 'convert_seat_to_ai',
          'playerId': action.playerId,
          if (action.aiName != null) 'aiName': action.aiName,
        },
      };

  static GameAction actionFromJson(Map<String, dynamic> m) {
    final type = m['type'] as String?;
    final playerId = (m['playerId'] as String?) ?? 'system';
    return switch (type) {
      'draw_card' => DrawCardAction(playerId: playerId),
      'stand' => StandAction(playerId: playerId),
      'resolve_retrospect' => ResolveRetrospectAction(
        playerId: playerId,
        discard: m['discard'] as bool,
      ),
      'resolve_enlistment' => ResolveEnlistmentAction(
        playerId: playerId,
        chosenCardId: m['chosenCardId'] as String,
      ),
      'resolve_blessing_suit' => ResolveBlessingSuitAction(
        playerId: playerId,
        suit: _enumByName(CardSuit.values, m['suit'], 'suit'),
      ),
      'resolve_pack_card' => ResolvePackCardAction(
        playerId: playerId,
        chosenCardId: m['chosenCardId'] as String?,
      ),
      'resolve_change' => ResolveChangeAction(
        playerId: playerId,
        targetCardId: m['targetCardId'] as String?,
        optionId: m['optionId'] as String?,
        skip: (m['skip'] as bool?) ?? false,
      ),
      'shop_buy_slot' => ShopBuySlotAction(
        playerId: playerId,
        slotIndex: (m['slotIndex'] as num).toInt(),
      ),
      'shop_toggle_lock' => ShopToggleLockAction(
        playerId: playerId,
        slotIndex: (m['slotIndex'] as num).toInt(),
      ),
      'shop_refresh' => ShopRefreshAction(playerId: playerId),
      'shop_ready' => ShopReadyAction(playerId: playerId),
      'proceed_from_settlement' => ProceedFromSettlementAction(
        playerId: playerId,
        force: (m['force'] as bool?) ?? false,
      ),
      'advance_step_reveal' => AdvanceStepRevealAction(playerId: playerId),
      'advance_settlement_step' => AdvanceSettlementStepAction(
        playerId: playerId,
      ),
      'convert_seat_to_ai' => ConvertSeatToAiAction(
        playerId: playerId,
        aiName: m['aiName'] as String?,
      ),
      _ => throw FormatException('Unknown GameAction type "$type"'),
    };
  }
}
