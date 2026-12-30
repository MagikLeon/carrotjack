import 'blessing_model.dart';
import 'card_model.dart';

enum CardPackType {
  small('小牌牌包', '随机查看 3 张点数为 2-6 的牌，可以选择 1 张加入牌库。'),
  large('大牌牌包', '随机查看 3 张点数为 7-10 的牌，可以选择 1 张加入牌库。'),
  face('肖像牌牌包', '随机查看 3 张肖像牌，可以选择 1 张加入牌库。'),
  heart('红桃牌牌包', '随机查看 3 张红桃牌，可以选择 1 张加入牌库。'),
  diamond('方片牌牌包', '随机查看 3 张方片牌，可以选择 1 张加入牌库。'),
  spade('黑桃牌牌包', '随机查看 3 张黑桃牌，可以选择 1 张加入牌库。'),
  club('梅花牌牌包', '随机查看 3 张梅花牌，可以选择 1 张加入牌库。'),
  enchanted('附术牌包', '随机查看 3 张带有附术的牌，可以选择 1 张加入牌库。');

  const CardPackType(this.label, this.description);
  final String label;
  final String description;
}

enum ChangePackType {
  random(
    '随机变化',
    '随机查看牌库中的 7 张牌，选择 1 张牌，并从 4 项随机变化效果中选择 1 项赋予该卡牌。（含变 7、变 A、4 种花色、基础附术及删牌；狂想模式下含火种，受全桌 2 颗/个人 1 颗上限约束）',
  ),
  suit('花色变化', '随机查看牌库中的 7 张牌，选择 1 张牌，将其变化为任意花色。'),
  enchantment('附术变化', '随机查看牌库中的 7 张牌，选择 1 张牌，将其变化为任意附术。');

  const ChangePackType(this.label, this.description);
  final String label;
  final String description;
}

enum ShopItemKind { blessing, cardPack, changePack }

class ShopSlot {
  const ShopSlot({
    required this.slotIndex,
    required this.kind,
    required this.basePrice,
    required this.purchased,
    this.locked = false,
    this.blessingId,
    this.isExtraBlessing = false,
    this.cardPackType,
    this.changePackType,
  });

  final int slotIndex;
  final ShopItemKind kind;
  final int basePrice;
  final bool purchased;
  final bool locked;
  final BlessingId? blessingId;
  final bool isExtraBlessing;
  final CardPackType? cardPackType;
  final ChangePackType? changePackType;

  int effectivePrice({
    required bool blessingDiscountActive,
    required int normalDiscount,
    required int extraDiscount,
    bool freeCardPackActive = false,
  }) {
    if (kind == ShopItemKind.cardPack && freeCardPackActive) {
      return 0;
    }
    if (kind == ShopItemKind.blessing && blessingDiscountActive) {
      return isExtraBlessing ? extraDiscount : normalDiscount;
    }
    return basePrice;
  }

  ShopSlot copyWith({int? slotIndex, bool? purchased, bool? locked}) {
    return ShopSlot(
      slotIndex: slotIndex ?? this.slotIndex,
      kind: kind,
      basePrice: basePrice,
      purchased: purchased ?? this.purchased,
      locked: locked ?? this.locked,
      blessingId: blessingId,
      isExtraBlessing: isExtraBlessing,
      cardPackType: cardPackType,
      changePackType: changePackType,
    );
  }
}

class ShopPackLoot {
  const ShopPackLoot({
    required this.id,
    required this.packType,
    required this.cards,
    required this.doubledByKuoJun,
  });

  final String id;
  final CardPackType packType;
  final List<PlayingCard> cards;
  final bool doubledByKuoJun;
}

class ShopState {
  const ShopState({
    required this.slots,
    required this.blessingDiscountActive,
    required this.refreshesDone,
    required this.ready,
    this.freeRefreshesRemaining = 0,
    this.changePackPriceOverride,
    this.lastPackLoot,
  });

  final List<ShopSlot> slots;

  /// When true, ALL blessing slots show discounted prices until 1 blessing is bought.
  final bool blessingDiscountActive;
  final int refreshesDone;
  final bool ready;

  /// Remaining free refreshes granted by 《狂欢夜市》.
  final int freeRefreshesRemaining;

  /// Discounted price override for change packs granted by 《狂欢夜市》 (null = standard).
  final int? changePackPriceOverride;

  /// Latest free 3-card pack haul granted by 《全员征召》 (viewer-only, cleared on next shop action).
  final ShopPackLoot? lastPackLoot;

  ShopState copyWith({
    List<ShopSlot>? slots,
    bool? blessingDiscountActive,
    int? refreshesDone,
    bool? ready,
    int? freeRefreshesRemaining,
    int? changePackPriceOverride,
    bool clearChangePackPriceOverride = false,
    ShopPackLoot? lastPackLoot,
    bool clearLastPackLoot = false,
  }) {
    return ShopState(
      slots: slots ?? this.slots,
      blessingDiscountActive:
          blessingDiscountActive ?? this.blessingDiscountActive,
      refreshesDone: refreshesDone ?? this.refreshesDone,
      ready: ready ?? this.ready,
      freeRefreshesRemaining:
          freeRefreshesRemaining ?? this.freeRefreshesRemaining,
      changePackPriceOverride: clearChangePackPriceOverride
          ? null
          : (changePackPriceOverride ?? this.changePackPriceOverride),
      lastPackLoot: clearLastPackLoot
          ? null
          : (lastPackLoot ?? this.lastPackLoot),
    );
  }
}

enum ChangeEffectKind { toSeven, toAce, toSuit, toEnchantment, deleteCard }

class ChangeOption {
  const ChangeOption({
    required this.id,
    required this.kind,
    required this.label,
    this.suit,
    this.enchantment,
    this.disabledReason,
  });

  final String id;
  final ChangeEffectKind kind;
  final String label;
  final CardSuit? suit;
  final CardEnchantment? enchantment;

  /// Non-null when this option is currently unavailable (e.g. ember global/player cap reached).
  final String? disabledReason;

  bool get isDisabled => disabledReason != null;
}
