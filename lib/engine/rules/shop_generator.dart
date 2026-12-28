import 'dart:math';

import '../catalog/blessing_catalog.dart';
import '../config/game_balance_config.dart';
import '../models/blessing_model.dart';
import '../models/card_model.dart';
import '../models/player_model.dart';
import '../models/shop_model.dart';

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
  /// - Unowned normal blessings use weighted sampling without replacement so archetypes
  ///   already owned by [player] receive configurable weight boosts from [config].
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
    List<ShopSlot> lockedSlots = const [],
  }) {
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
      lockedByIndex[slot.slotIndex] = slot.copyWith(
        locked: true,
        purchased: false,
      );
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
            basePrice: config.changePackPrice,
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
    );
  }

  /// Draws and removes one extra blessing from [pool] using weighted sampling
  /// without replacement (`config.awakeningExtraWeightMultiplier` for awakening
  /// extras vs baseline `1.0` for generic extras).
  static BlessingDef _takeWeightedExtraBlessing({
    required List<BlessingDef> pool,
    required GameBalanceConfig config,
    required Random rng,
  }) {
    double totalWeight = 0.0;
    final weights = List<double>.filled(pool.length, 1.0);
    for (int i = 0; i < pool.length; i++) {
      final rawWeight = pool[i].isAwakeningExtra
          ? config.awakeningExtraWeightMultiplier
          : 1.0;
      final w = rawWeight > 0 ? rawWeight : 1.0;
      weights[i] = w;
      totalWeight += w;
    }

    if (totalWeight <= 0) {
      return pool.removeAt(rng.nextInt(pool.length));
    }

    var roll = rng.nextDouble() * totalWeight;
    for (int i = 0; i < pool.length; i++) {
      roll -= weights[i];
      if (roll < 0) {
        return pool.removeAt(i);
      }
    }
    return pool.removeLast();
  }

  /// Draws and removes one normal blessing from [pool] using weighted sampling
  /// without replacement based on [ownedArchetypeCounts] and [config].
  static BlessingDef _takeWeightedNormalBlessing({
    required List<BlessingDef> pool,
    required Map<BlessingArchetype, int> ownedArchetypeCounts,
    required GameBalanceConfig config,
    required Random rng,
  }) {
    double totalWeight = 0.0;
    final weights = List<double>.filled(pool.length, 1.0);
    for (int i = 0; i < pool.length; i++) {
      final arch = pool[i].archetype;
      final w = config.normalBlessingWeightForOwnedCount(
        arch,
        ownedArchetypeCounts[arch] ?? 0,
      );
      weights[i] = w;
      totalWeight += w;
    }

    if (totalWeight <= 0) {
      return pool.removeAt(rng.nextInt(pool.length));
    }

    var roll = rng.nextDouble() * totalWeight;
    for (int i = 0; i < pool.length; i++) {
      roll -= weights[i];
      if (roll < 0) {
        return pool.removeAt(i);
      }
    }
    return pool.removeLast();
  }

  /// Generates 3 candidate cards for opening a [CardPackType].
  static List<PlayingCard> generatePackCandidates({
    required CardPackType packType,
    required int count,
    required Random rng,
    required String Function() nextId,
  }) {
    final result = <PlayingCard>[];
    for (int i = 0; i < count; i++) {
      CardSuit suit = CardSuit.values[rng.nextInt(CardSuit.values.length)];
      CardRank rank = CardRank.values[rng.nextInt(CardRank.values.length)];
      CardEnchantment? enchantment;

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
          enchantment = CardEnchantment
              .values[rng.nextInt(CardEnchantment.values.length)];
          break;
      }

      result.add(
        PlayingCard(
          id: nextId(),
          suit: suit,
          rank: rank,
          enchantment: enchantment,
        ),
      );
    }
    return result;
  }

  /// Builds options for a ChangePack once the target card is selected.
  static List<ChangeOption> generateChangeOptions({
    required ChangePackType changePackType,
    required int randomChoiceCount,
    required Random rng,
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
        return [
          for (final ench in CardEnchantment.values)
            ChangeOption(
              id: 'ench_${ench.name}',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·${ench.label}',
              enchantment: ench,
            ),
        ];
      case ChangePackType.random:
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
          for (final ench in CardEnchantment.values)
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
