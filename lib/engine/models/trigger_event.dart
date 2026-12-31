import 'blessing_model.dart';
import 'card_model.dart';
import 'round_modifier_model.dart';

enum TriggerTiming {
  roundStart,
  cardDraw,
  drawEffect,
  bustPrevention,
  bust,
  settlement,
  shop,
}

enum TriggerEffectIcon {
  limitUp,
  limitDown,
  scoreUp,
  scoreDown,
  scoreSet,
  extraUp,
  gold,
  hp,
  card,
  enchant,
  bust,
}

/// One separated effect line shown underneath the blessing/enchantment header.
class TriggerEffectItem {
  const TriggerEffectItem({required this.icon, required this.label});

  final TriggerEffectIcon icon;
  final String label;
}

/// Live visual snapshot of a single seat's dial numbers during sequential playback.
class VisualSeatSnapshot {
  const VisualSeatSnapshot({
    required this.currentPoints,
    required this.pointLimit,
    required this.extraPoints,
    required this.busted,
  });

  final int currentPoints;
  final int pointLimit;
  final int extraPoints;
  final bool busted;
}

/// Numeric delta + post-step snapshot for one seat affected by a [TriggerEvent].
class TriggerSeatDelta {
  const TriggerSeatDelta({
    required this.seatIndex,
    required this.playerId,
    this.scoreDelta,
    this.scoreBadgeText,
    this.limitDelta,
    this.extraDelta,
    this.snapshot,
  });

  final int seatIndex;
  final String playerId;
  final int? scoreDelta;

  /// Explicit badge override (e.g. '→66', '×2', '→21'); otherwise formatted from [scoreDelta].
  final String? scoreBadgeText;
  final int? limitDelta;
  final int? extraDelta;
  final VisualSeatSnapshot? snapshot;

  String? get resolvedScoreBadge {
    if (scoreBadgeText != null) return scoreBadgeText;
    if (scoreDelta == null || scoreDelta == 0) return null;
    return scoreDelta! > 0 ? '+$scoreDelta' : '$scoreDelta';
  }

  String? get resolvedLimitBadge {
    if (limitDelta == null || limitDelta == 0) return null;
    return limitDelta! > 0 ? '+$limitDelta' : '$limitDelta';
  }

  String? get resolvedExtraBadge {
    if (extraDelta == null || extraDelta == 0) return null;
    return extraDelta! > 0 ? '+$extraDelta' : '$extraDelta';
  }
}

/// Records an in-hand card's visual state before and after an on-table mutation
/// (e.g. 换血 rank shift, 传承/众魂/7的赠物 enchantment grant).
class CardMutationRecord {
  const CardMutationRecord({required this.before, required this.after});

  final PlayingCard before;
  final PlayingCard after;

  String get cardId => after.id;
}

/// A single atomic trigger step emitted by the pure Dart engine and played sequentially by the UI.
class TriggerEvent {
  const TriggerEvent({
    required this.id,
    required this.seatIndex,
    required this.playerId,
    required this.playerName,
    required this.timing,
    required this.sourceName,
    required this.sourceSubtitle,
    required this.effects,
    this.blessingId,
    this.enchantment,
    this.modifierId,
    this.isBlindCardReveal = false,
    this.subjectCardId,
    this.cardMutations = const [],
    this.removedCardIds = const [],
    this.discardedCard,
    this.discardedHandIndex,
    this.emberCoolingFromPlayerId,
    this.emberCoolingToPlayerId,
    this.emberCoolingFromTier,
    this.emberCoolingToTier,
    this.seatDeltas = const [],
  });

  final String id;
  final int seatIndex;
  final String playerId;
  final String playerName;
  final TriggerTiming timing;
  final String sourceName;
  final String sourceSubtitle;
  final List<TriggerEffectItem> effects;
  final BlessingId? blessingId;
  final CardEnchantment? enchantment;

  /// Optional round modifier that produced this event (used for modifier icon rendering).
  final RoundModifierId? modifierId;

  /// True for redacted opponent card events under 《盲盒牌桌》 so tabletop plays
  /// card-back animations without revealing card faces.
  final bool isBlindCardReveal;

  /// Optional card id targeted by a card-centric effect (e.g. 黄金/王国 consume flip).
  final String? subjectCardId;

  /// Ordered in-hand card mutations applied by this event (before -> after) so
  /// the tabletop can preserve pre-mutation appearance until this event plays.
  final List<CardMutationRecord> cardMutations;

  /// Optional ordered card ids being destroyed/removed on the tabletop (e.g. 7的膨胀).
  final List<String> removedCardIds;

  /// Optional card being discarded for this round (e.g. 附术·回溯 / 裁军).
  final PlayingCard? discardedCard;

  /// Optional hand slot index where [discardedCard] lived prior to discard
  /// (e.g. `0` for 裁军; `null` places it at the tail of the hand, e.g. 附术·回溯).
  final int? discardedHandIndex;

  /// Optional Scheme A round-end ember cooling metadata (v4 conditional-omission).
  final String? emberCoolingFromPlayerId;
  final String? emberCoolingToPlayerId;
  final int? emberCoolingFromTier;
  final int? emberCoolingToTier;

  final List<TriggerSeatDelta> seatDeltas;

  TriggerSeatDelta? deltaForPlayer(String id) {
    for (final d in seatDeltas) {
      if (d.playerId == id) return d;
    }
    return null;
  }
}
