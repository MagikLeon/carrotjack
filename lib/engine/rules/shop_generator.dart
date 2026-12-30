import 'dart:math';

import '../catalog/blessing_catalog.dart';
import '../config/game_balance_config.dart';
import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/player_model.dart';
import '../models/shop_model.dart';

/// Per-seen-count soft weight decay applied within an archetype (and across
/// extra-blessing candidates) so previously skipped shop blessings give way to
/// unseen ones without altering macro archetype appearance probabilities.
const double kIntraArchetypeSeenWeightDecay = 0.15;

class ShopGenerator {
  ShopGenerator._();

  static int normalBlessingCount(PlayerState player) {
    return player.blessings
        .where((b) => !BlessingCatalog.byId(b.id).isSlotlessExtra)
        .length;
  }

  /// Returns whether [candidate] is bidirectionally mutually exclusive with any
  /// blessing in [existing].
  static bool hasMutualExclusion(
    BlessingId candidate,
    Iterable<BlessingId> existing,
  ) {
    final candidateDef = BlessingCatalog.byId(candidate);
    for (final other in existing) {
      if (candidateDef.mutuallyExclusiveWith.contains(other) ||
          BlessingCatalog.byId(other).mutuallyExclusiveWith
              .contains(candidate)) {
        return true;
      }
    }
    return false;
  }

  static bool _meetsAwakeningRequirement(
    BlessingDef def,
    Map<BlessingArchetype, int> ownedNormalArchetypeCounts,
  ) {
    final requiredArchetype = def.unlockArchetype;
    if (requiredArchetype == null) return true;
    return (ownedNormalArchetypeCounts[requiredArchetype] ?? 0) >=
        def.unlockMinCount;
  }

  /// Generates the Witch Shop following exact official & reverie pool rules:
  /// - Uses [BlessingCatalog.normalBlessingsFor] and [BlessingCatalog.extraBlessingsFor]
  ///   scoped to [config.cardPoolMode].
  /// - Round 1: 3 slots, all normal blessings (no packs/changes, no extra blessings).
  /// - Round 2+ with normal blessings < 4: 5 slots, NEVER rolls slotless extra blessings;
  ///   slots 0..1/2 normal blessings (left) and remaining slots card packs / change packs (right).
  /// - Normal blessings == 4 (cap reached): NEVER rolls normal blessings; rolls AT MOST
  ///   1 unowned slotless extra blessing (slot 0) via weighted sampling without replacement
  ///   (`config.awakeningExtraWeightMultiplier` for eligible archetype-awakening extras vs 1.0),
  ///   and fills remaining slots with packs/changes.
  /// - Unowned normal blessings use two-step weighted sampling without
  ///   replacement: Step 1 picks an archetype preserving total configured
  ///   archetype weights across the base pool (preferring archetypes with cards
  ///   outside [excludeOnRefresh]); Step 2 picks within the archetype while
  ///   excluding [excludeOnRefresh] when possible and decaying previously seen
  ///   blessings by `pow(kIntraArchetypeSeenWeightDecay, seen - minSeen)`.
  /// - Any valid [lockedSlots] stay in place at their `slotIndex`, are excluded from
  ///   rerolled blessing pools (zero duplicates), do NOT count as owned archetypes, and
  ///   count toward the extra blessing limit. Locked blessing slots outside the active
  ///   `cardPoolMode`, already owned, or mutually exclusive with owned/accepted locked
  ///   blessings are automatically discarded.
  static ShopState generateShop({
    required PlayerState player,
    required int roundNumber,
    required GameBalanceConfig config,
    required Random rng,
    bool? preserveDiscountActive,
    int refreshesDone = 0,
    int freeRefreshesRemaining = 0,
    int? changePackPriceOverride,
    List<ShopSlot> lockedSlots = const [],
    Set<BlessingId> excludeOnRefresh = const {},
  }) {
    final effectiveChangePackPrice =
        changePackPriceOverride ?? config.changePackPrice;
    final discountActive =
        preserveDiscountActive ??
        (roundNumber <= config.guaranteedDiscountRounds ||
            rng.nextDouble() < config.laterRoundDiscountChance);

    final isFirstShop = roundNumber == 1;
    final effectiveSlotCount = isFirstShop
        ? min(3, config.shopSlotCount)
        : config.shopSlotCount;

    final modeNormalPool = BlessingCatalog.normalBlessingsFor(
      config.cardPoolMode,
    );
    final modeExtraPool = BlessingCatalog.extraBlessingsFor(
      config.cardPoolMode,
    );
    final allowedPoolIds = <BlessingId>{
      for (final b in modeNormalPool) b.id,
      for (final b in modeExtraPool) b.id,
    };

    final ownedIds = player.blessings.map((b) => b.id).toSet();
    final ownedNormalArchetypeCounts = <BlessingArchetype, int>{};
    for (final b in player.blessings) {
      final def = BlessingCatalog.byId(b.id);
      if (def.isSlotlessExtra) continue;
      ownedNormalArchetypeCounts[def.archetype] =
          (ownedNormalArchetypeCounts[def.archetype] ?? 0) + 1;
    }
    final normalFull = normalBlessingCount(player) >= config.maxNormalBlessings;

    // Keep valid unpurchased locked slots anchored at their slotIndex.
    final lockedByIndex = <int, ShopSlot>{};
    final lockedBlessingIds = <BlessingId>{};
    int lockedNormalCount = 0;
    int lockedExtraCount = 0;
    for (final slot in lockedSlots) {
      if (!slot.locked || slot.purchased) continue;
      if (slot.slotIndex < 0 || slot.slotIndex >= effectiveSlotCount) continue;
      if (lockedByIndex.containsKey(slot.slotIndex)) continue;
      if (slot.kind == ShopItemKind.blessing) {
        final bId = slot.blessingId;
        if (bId == null ||
            !allowedPoolIds.contains(bId) ||
            ownedIds.contains(bId) ||
            lockedBlessingIds.contains(bId) ||
            hasMutualExclusion(bId, ownedIds) ||
            hasMutualExclusion(bId, lockedBlessingIds)) {
          continue;
        }
        lockedBlessingIds.add(bId);
        if (slot.isExtraBlessing) {
          lockedExtraCount++;
        } else {
          lockedNormalCount++;
        }
      }
      if (slot.kind == ShopItemKind.changePack &&
          slot.basePrice != effectiveChangePackPrice) {
        lockedByIndex[slot.slotIndex] = ShopSlot(
          slotIndex: slot.slotIndex,
          kind: slot.kind,
          basePrice: effectiveChangePackPrice,
          purchased: false,
          locked: true,
          changePackType: slot.changePackType,
        );
      } else {
        lockedByIndex[slot.slotIndex] = slot.copyWith(
          locked: true,
          purchased: false,
        );
      }
    }

    final excludedIds = <BlessingId>{...ownedIds, ...lockedBlessingIds};

    final availableNormals = normalFull
        ? <BlessingDef>[]
        : modeNormalPool
              .where(
                (b) =>
                    !excludedIds.contains(b.id) &&
                    !hasMutualExclusion(b.id, excludedIds),
              )
              .toList();

    final availableExtras = (!normalFull || lockedExtraCount > 0)
        ? <BlessingDef>[]
        : modeExtraPool
              .where(
                (b) =>
                    !excludedIds.contains(b.id) &&
                    !hasMutualExclusion(b.id, excludedIds) &&
                    _meetsAwakeningRequirement(b, ownedNormalArchetypeCounts),
              )
              .toList();

    final slots = <ShopSlot>[];

    // Target total blessings shown (counting already-locked blessings).
    int desiredNewNormalSlots = 0;
    int desiredNewExtraSlots = 0;
    if (normalFull) {
      // Strictly ONLY when normal blessings are full (4/4), and AT MOST 1 extra blessing per shop!
      if (lockedExtraCount == 0 && availableExtras.isNotEmpty) {
        desiredNewExtraSlots = 1;
      }
    } else if (isFirstShop) {
      desiredNewNormalSlots = effectiveSlotCount - lockedByIndex.length;
    } else {
      final targetBlessings = rng.nextBool() ? 3 : 2;
      desiredNewNormalSlots = (targetBlessings - lockedNormalCount).clamp(
        0,
        effectiveSlotCount,
      );
    }

    int addedNormals = 0;
    int addedExtras = 0;

    for (int i = 0; i < effectiveSlotCount; i++) {
      final locked = lockedByIndex[i];
      if (locked != null) {
        slots.add(locked);
        continue;
      }

      if (normalFull &&
          addedExtras < desiredNewExtraSlots &&
          availableExtras.isNotEmpty) {
        final def = _takeWeightedExtraBlessing(
          pool: availableExtras,
          config: config,
          seenCounts: player.shopSeenBlessingCounts,
          excludeOnRefresh: excludeOnRefresh,
          rng: rng,
        );
        addedExtras++;
        slots.add(
          ShopSlot(
            slotIndex: i,
            kind: ShopItemKind.blessing,
            basePrice: config.extraBlessingPrice,
            purchased: false,
            blessingId: def.id,
            isExtraBlessing: true,
          ),
        );
        continue;
      }

      if (!normalFull &&
          addedNormals < desiredNewNormalSlots &&
          availableNormals.isNotEmpty) {
        final def = _takeWeightedNormalBlessing(
          pool: availableNormals,
          ownedArchetypeCounts: ownedNormalArchetypeCounts,
          config: config,
          seenCounts: player.shopSeenBlessingCounts,
          excludeOnRefresh: excludeOnRefresh,
          rng: rng,
        );
        availableNormals.removeWhere((b) => hasMutualExclusion(b.id, [def.id]));
        addedNormals++;
        slots.add(
          ShopSlot(
            slotIndex: i,
            kind: ShopItemKind.blessing,
            basePrice: config.normalBlessingPrice,
            purchased: false,
            blessingId: def.id,
            isExtraBlessing: false,
          ),
        );
        continue;
      }

      // Pack / Change slot (~68% CardPack, ~32% ChangePack)
      if (rng.nextDouble() < 0.68) {
        final pack =
            CardPackType.values[rng.nextInt(CardPackType.values.length)];
        slots.add(
          ShopSlot(
            slotIndex: i,
            kind: ShopItemKind.cardPack,
            basePrice: config.cardPackPrice,
            purchased: false,
            cardPackType: pack,
          ),
        );
      } else {
        final change =
            ChangePackType.values[rng.nextInt(ChangePackType.values.length)];
        slots.add(
          ShopSlot(
            slotIndex: i,
            kind: ShopItemKind.changePack,
            basePrice: effectiveChangePackPrice,
            purchased: false,
            changePackType: change,
          ),
        );
      }
    }

    return ShopState(
      slots: slots,
      blessingDiscountActive: discountActive,
      refreshesDone: refreshesDone,
      ready: false,
      freeRefreshesRemaining: freeRefreshesRemaining,
      changePackPriceOverride: changePackPriceOverride,
    );
  }

  /// Draws and removes one extra blessing from [pool] using weighted sampling
  /// without replacement (`config.awakeningExtraWeightMultiplier` for awakening
  /// extras vs baseline `1.0` for generic extras), preferring cards outside
  /// [excludeOnRefresh] and scaling weights by
  /// `pow(kIntraArchetypeSeenWeightDecay, seen - minSeen)`.
  static BlessingDef _takeWeightedExtraBlessing({
    required List<BlessingDef> pool,
    required GameBalanceConfig config,
    required Map<BlessingId, int> seenCounts,
    required Set<BlessingId> excludeOnRefresh,
    required Random rng,
  }) {
    final nonExcluded = excludeOnRefresh.isEmpty
        ? pool
        : pool
              .where((b) => !excludeOnRefresh.contains(b.id))
              .toList(growable: false);
    final candidates = nonExcluded.isNotEmpty ? nonExcluded : pool;

    final picked = _pickWithSeenDecay(
      candidates: candidates,
      seenCounts: seenCounts,
      baseWeightFor: (b) =>
          b.isAwakeningExtra ? config.awakeningExtraWeightMultiplier : 1.0,
      rng: rng,
    );
    pool.removeWhere((b) => b.id == picked.id);
    return picked;
  }

  /// Draws and removes one normal blessing from [pool] using two-step
  /// anti-repeat weighted sampling without replacement:
  /// 1. Group [pool] by archetype. If any archetype has at least one card
  ///    outside [excludeOnRefresh], sample only among those archetypes;
  ///    otherwise fall back to all archetypes present in [pool]. Each eligible
  ///    archetype's weight is the sum of configured archetype preference weights
  ///    across ALL of its cards in [pool] (base-pool conservation).
  /// 2. Inside the chosen archetype, prefer cards outside [excludeOnRefresh]
  ///    (falling back to all cards of that archetype in [pool]) and weight each
  ///    by `pow(kIntraArchetypeSeenWeightDecay, seen - minSeen)`.
  static BlessingDef _takeWeightedNormalBlessing({
    required List<BlessingDef> pool,
    required Map<BlessingArchetype, int> ownedArchetypeCounts,
    required GameBalanceConfig config,
    required Map<BlessingId, int> seenCounts,
    required Set<BlessingId> excludeOnRefresh,
    required Random rng,
  }) {
    final byArchetype = <BlessingArchetype, List<BlessingDef>>{};
    for (final b in pool) {
      (byArchetype[b.archetype] ??= <BlessingDef>[]).add(b);
    }

    final preferredEntries = <MapEntry<BlessingArchetype, List<BlessingDef>>>[];
    for (final entry in byArchetype.entries) {
      if (excludeOnRefresh.isEmpty ||
          entry.value.any((b) => !excludeOnRefresh.contains(b.id))) {
        preferredEntries.add(entry);
      }
    }
    final step1Entries = preferredEntries.isNotEmpty
        ? preferredEntries
        : byArchetype.entries.toList(growable: false);

    double totalArchWeight = 0.0;
    final archWeights = List<double>.filled(step1Entries.length, 1.0);
    for (int i = 0; i < step1Entries.length; i++) {
      final arch = step1Entries[i].key;
      final baseCards = step1Entries[i].value;
      final perCardWeight = config.normalBlessingWeightForOwnedCount(
        arch,
        ownedArchetypeCounts[arch] ?? 0,
      );
      final w = perCardWeight * baseCards.length;
      archWeights[i] = w;
      totalArchWeight += w;
    }

    late final List<BlessingDef> chosenBaseCards;
    if (totalArchWeight <= 0) {
      chosenBaseCards = step1Entries[rng.nextInt(step1Entries.length)].value;
    } else {
      var roll = rng.nextDouble() * totalArchWeight;
      int chosenIdx = step1Entries.length - 1;
      for (int i = 0; i < step1Entries.length; i++) {
        roll -= archWeights[i];
        if (roll < 0) {
          chosenIdx = i;
          break;
        }
      }
      chosenBaseCards = step1Entries[chosenIdx].value;
    }

    final nonExcluded = excludeOnRefresh.isEmpty
        ? chosenBaseCards
        : chosenBaseCards
              .where((b) => !excludeOnRefresh.contains(b.id))
              .toList(growable: false);
    final candidates = nonExcluded.isNotEmpty ? nonExcluded : chosenBaseCards;

    final picked = _pickWithSeenDecay(
      candidates: candidates,
      seenCounts: seenCounts,
      baseWeightFor: (_) => 1.0,
      rng: rng,
    );
    pool.removeWhere((b) => b.id == picked.id);
    return picked;
  }

  static BlessingDef _pickWithSeenDecay({
    required List<BlessingDef> candidates,
    required Map<BlessingId, int> seenCounts,
    required double Function(BlessingDef) baseWeightFor,
    required Random rng,
  }) {
    if (candidates.length == 1) {
      return candidates.first;
    }

    int minSeen = seenCounts[candidates.first.id] ?? 0;
    for (int i = 1; i < candidates.length; i++) {
      final seen = seenCounts[candidates[i].id] ?? 0;
      if (seen < minSeen) minSeen = seen;
    }

    double totalWeight = 0.0;
    final weights = List<double>.filled(candidates.length, 1.0);
    for (int i = 0; i < candidates.length; i++) {
      final b = candidates[i];
      final rawBase = baseWeightFor(b);
      final baseWeight = rawBase > 0 ? rawBase : 1.0;
      final seen = seenCounts[b.id] ?? 0;
      final delta = seen - minSeen;
      final decay = delta <= 0
          ? 1.0
          : pow(kIntraArchetypeSeenWeightDecay, delta).toDouble();
      final w = baseWeight * decay;
      weights[i] = w;
      totalWeight += w;
    }

    if (totalWeight <= 0) {
      return candidates[rng.nextInt(candidates.length)];
    }

    var roll = rng.nextDouble() * totalWeight;
    for (int i = 0; i < candidates.length; i++) {
      roll -= weights[i];
      if (roll < 0) {
        return candidates[i];
      }
    }
    return candidates.last;
  }

  /// Generates 3 candidate cards for opening a [CardPackType].
  ///
  /// When [allowEmber] is `true` (Reverie mode below global & player caps),
  /// [CardPackType.enchanted] includes [CardEnchantment.ember] (initial tier 1)
  /// capped at [maxEmberCards] per pack.
  static List<PlayingCard> generatePackCandidates({
    required CardPackType packType,
    required int count,
    required Random rng,
    required String Function() nextId,
    bool allowEmber = false,
    int maxEmberCards = 1,
  }) {
    final result = <PlayingCard>[];
    int emberGenerated = 0;
    for (int i = 0; i < count; i++) {
      CardSuit suit = CardSuit.values[rng.nextInt(CardSuit.values.length)];
      CardRank rank = CardRank.values[rng.nextInt(CardRank.values.length)];
      CardEnchantment? enchantment;
      int? emberTier;

      switch (packType) {
        case CardPackType.small:
          rank = CardRank
              .smallNumberRanks[rng.nextInt(CardRank.smallNumberRanks.length)];
          break;
        case CardPackType.large:
          rank = CardRank
              .largeNumberRanks[rng.nextInt(CardRank.largeNumberRanks.length)];
          break;
        case CardPackType.face:
          rank = CardRank.faceRanks[rng.nextInt(CardRank.faceRanks.length)];
          break;
        case CardPackType.heart:
          suit = CardSuit.heart;
          break;
        case CardPackType.diamond:
          suit = CardSuit.diamond;
          break;
        case CardPackType.spade:
          suit = CardSuit.spade;
          break;
        case CardPackType.club:
          suit = CardSuit.club;
          break;
        case CardPackType.enchanted:
          final pool = (allowEmber && emberGenerated < maxEmberCards)
              ? CardEnchantment.values
              : CardEnchantment.basicValues;
          enchantment = pool[rng.nextInt(pool.length)];
          if (enchantment == CardEnchantment.ember) {
            emberGenerated++;
            emberTier = 1;
          }
          break;
      }

      result.add(
        PlayingCard(
          id: nextId(),
          suit: suit,
          rank: rank,
          enchantment: enchantment,
          emberTier: emberTier,
        ),
      );
    }
    return result;
  }

  /// Builds options for a ChangePack once the target card is selected.
  ///
  /// - [ChangePackType.enchantment]: shows 4 basic enchantments in Classic mode;
  ///   shows 5 (including [CardEnchantment.ember]) in Reverie mode, attaching
  ///   [emberDisabledReason] when ember caps are reached.
  /// - [ChangePackType.random]: includes [CardEnchantment.ember] in the pool
  ///   only when [enableEmber] is `true` and [emberDisabledReason] is `null`.
  static List<ChangeOption> generateChangeOptions({
    required ChangePackType changePackType,
    required int randomChoiceCount,
    required Random rng,
    bool enableEmber = false,
    String? emberDisabledReason,
  }) {
    switch (changePackType) {
      case ChangePackType.suit:
        return [
          for (final suit in CardSuit.values)
            ChangeOption(
              id: 'suit_${suit.name}',
              kind: ChangeEffectKind.toSuit,
              label: '变为${suit.label}${suit.symbol}',
              suit: suit,
            ),
        ];
      case ChangePackType.enchantment:
        final enchantments = enableEmber
            ? CardEnchantment.values
            : CardEnchantment.basicValues;
        return [
          for (final ench in enchantments)
            ChangeOption(
              id: 'ench_${ench.name}',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·${ench.label}',
              enchantment: ench,
              disabledReason: ench == CardEnchantment.ember
                  ? emberDisabledReason
                  : null,
            ),
        ];
      case ChangePackType.random:
        final enchantments = (enableEmber && emberDisabledReason == null)
            ? CardEnchantment.values
            : CardEnchantment.basicValues;
        final pool = <ChangeOption>[
          const ChangeOption(
            id: 'rand_to_7',
            kind: ChangeEffectKind.toSeven,
            label: '点数变为 7',
          ),
          const ChangeOption(
            id: 'rand_to_A',
            kind: ChangeEffectKind.toAce,
            label: '点数变为 A',
          ),
          const ChangeOption(
            id: 'rand_delete',
            kind: ChangeEffectKind.deleteCard,
            label: '删除该卡牌',
          ),
          for (final suit in CardSuit.values)
            ChangeOption(
              id: 'rand_suit_${suit.name}',
              kind: ChangeEffectKind.toSuit,
              label: '花色变为${suit.label}${suit.symbol}',
              suit: suit,
            ),
          for (final ench in enchantments)
            ChangeOption(
              id: 'rand_ench_${ench.name}',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·${ench.label}',
              enchantment: ench,
            ),
        ]..shuffle(rng);
        return pool.take(randomChoiceCount).toList(growable: false);
    }
  }
}
