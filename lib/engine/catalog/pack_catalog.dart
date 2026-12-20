import '../models/card_model.dart';
import '../models/shop_model.dart';

class PackCatalog {
  PackCatalog._();

  static const List<CardPackType> allCardPacks = CardPackType.values;
  static const List<ChangePackType> allChangePacks = ChangePackType.values;
  static const List<CardEnchantment> allEnchantments = CardEnchantment.values;
}
