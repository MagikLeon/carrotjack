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

  /// Generates the 5-slot Witch Shop following exact official rules:
  /// - Round 1: all 5 slots are normal blessings (no packs/changes, no extra blessings).
  /// - Normal blessings < 4: NEVER rolls slotless extra blessings; slots 0..1/2 normal
  ///   blessings (left) and remaining slots card packs / change packs (right).
  /// - Normal blessings == 4 (cap reached): NEVER rolls normal blessings; rolls AT MOST
  ///   1 unowned slotless extra blessing (slot 0), and fills remaining slots with packs/changes.
  /// - Any valid [lockedSlots] stay in place at their `slotIndex`, are excluded from
  ///   rerolled blessing pools (zero duplicates), and count toward the extra blessing limit.
  static ShopState generateShop({
    required PlayerState player,
    required int roundNumber,
    required GameBalanceConfig config,
    required Random rng,
    bool? preserveDiscountActive,
    int refreshesDone = 0,
    List<ShopSlot> lockedSlots = const [],
  }) {
    final discountActive = preserveDiscountActive ??
        (roundNumber <= config.guaranteedDiscountRounds ||
            rng.nextDouble() < config.laterRoundDiscountChance);

    final ownedIds = player.blessings.map((b) => b.id).toSet();
    final normalFull = normalBlessingCount(player) >= config.maxNormalBlessings;

    // Keep valid unpurchased locked slots anchored at their slotIndex.
    final lockedByIndex = <int, ShopSlot>{};
    final lockedBlessingIds = <BlessingId>{};
    int lockedNormalCount = 0;
    int lockedExtraCount = 0;
    for (final slot in lockedSlots) {
      if (!slot.locked || slot.purchased) continue;
      if (slot.slotIndex < 0 || slot.slotIndex >= config.shopSlotCount) continue;
      if (slot.kind == ShopItemKind.blessing) {
        final bId = slot.blessingId;
        if (bId == null || ownedIds.contains(bId)) continue;
        lockedBlessingIds.add(bId);
        if (slot.isExtraBlessing) {
          lockedExtraCount++;
        } else {
          lockedNormalCount++;
        }
      }
      lockedByIndex[slot.slotIndex] = slot.copyWith(locked: true, purchased: false);
    }

    final excludedIds = <BlessingId>{...ownedIds, ...lockedBlessingIds};

    final availableNormals = normalFull
        ? <BlessingDef>[]
        : (BlessingCatalog.normalBlessings
            .where((b) => !excludedIds.contains(b.id))
            .toList()
          ..shuffle(rng));

    final availableExtras = !normalFull
        ? <BlessingDef>[]
        : (BlessingCatalog.extraBlessings
            .where((b) => !excludedIds.contains(b.id))
            .toList()
          ..shuffle(rng));

    final slots = <ShopSlot>[];
    final isFirstShop = roundNumber == 1;

    // Target total blessings shown (counting already-locked blessings).
    int desiredNewNormalSlots = 0;
    int desiredNewExtraSlots = 0;
    if (normalFull) {
      // Strictly ONLY when normal blessings are full (4/4), and AT MOST 1 extra blessing per shop!
      if (lockedExtraCount == 0 && availableExtras.isNotEmpty) {
        desiredNewExtraSlots = 1;
      }
    } else if (isFirstShop) {
      desiredNewNormalSlots = config.shopSlotCount - lockedByIndex.length;
    } else {
      final targetBlessings = rng.nextBool() ? 3 : 2;
      desiredNewNormalSlots = (targetBlessings - lockedNormalCount).clamp(0, config.shopSlotCount);
    }

    int addedNormals = 0;
    int addedExtras = 0;

    for (int i = 0; i < config.shopSlotCount; i++) {
      final locked = lockedByIndex[i];
      if (locked != null) {
        slots.add(locked);
        continue;
      }

      if (normalFull && addedExtras < desiredNewExtraSlots && availableExtras.isNotEmpty) {
        final def = availableExtras.removeLast();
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

      if (!normalFull && addedNormals < desiredNewNormalSlots && availableNormals.isNotEmpty) {
        final def = availableNormals.removeLast();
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
        final pack = CardPackType.values[rng.nextInt(CardPackType.values.length)];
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
          rank = CardRank.smallNumberRanks[
              rng.nextInt(CardRank.smallNumberRanks.length)];
          break;
        case CardPackType.large:
          rank = CardRank.largeNumberRanks[
              rng.nextInt(CardRank.largeNumberRanks.length)];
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
