import 'blessing_model.dart';

/// Unique identifier for each round modifier ("牌局异变") introduced in Reverie.
enum RoundModifierId {
  /// 火种空投
  emberAirdrop,

  /// 盲盒牌桌
  blindBoxTable,

  /// 黄金潮汐
  goldTide,

  /// 薄牌竞速
  thinDeckSprint,

  /// 踩线狂欢
  onTheLine,

  /// 高压牌桌
  highPressureTable,

  /// 黑桃刺客
  spadeAssassin,

  /// 附术狂欢
  enchantmentCarnival,

  /// 狂欢夜市
  nightMarket,
}

/// Immutable catalog metadata for one round modifier.
class RoundModifierDef {
  const RoundModifierDef({
    required this.id,
    required this.name,
    required this.shortSummary,
    required this.description,
    this.conditionTag,
    this.source = BlessingSource.expanded,
  });

  final RoundModifierId id;
  final String name;
  final String shortSummary;
  final String description;
  final String? conditionTag;
  final BlessingSource source;

  bool get isExpanded => source == BlessingSource.expanded;
}
