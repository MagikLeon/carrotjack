import '../models/card_model.dart';
import '../models/game_state.dart';
import '../models/player_model.dart';
import '../models/shop_model.dart';

/// Projects an authoritative [GameState] into a viewer-safe snapshot for [viewerId].
///
/// Security invariants:
/// 1. Every seat's [PlayerState.drawPile] (including [viewerId]'s own) is sorted
///    deterministically by `(suit, rank, id)` so clients can inspect remaining deck
///    composition without ever learning real draw order.
/// 2. Non-viewer seats never receive hidden [StepDecision] values (`draw`/`stand`
///    are mapped to [StepDecision.lockedHidden] during [GamePhase.stepDecision]).
/// 3. Non-viewer seats never receive shop slot contents, locked slots,
///    [ShopState.lastPackLoot], [PlayerState.freeAllPackUsedThisShop], or
///    [PendingInteraction] candidates (e.g. 入伍检查 top-3, 回溯, pack choices).
/// 4. Public round & standings state — including
///    [PlayerState.sevenTransgressionCount],
///    [PlayerState.colossusOverstepTriggeredThisRound],
///    [PlayerState.carrotPoints],
///    [PlayerState.roundWinCount], [PlayerState.bustCount],
///    [PlayerState.bestRoundPoints], and [PlayerState.roundBonusCarrotPoints] —
///    is preserved verbatim for all viewers so opponent clients evaluate visible
///    hands (e.g. 4–5 sevens locked at 21, or colossus overstep forced stand)
///    and points leaderboards consistently with the server.
/// 5. [PlayerState.shopSeenBlessingCounts] is internal anti-repeat sampling
///    state and is always cleared on projected snapshots for every seat.
abstract final class StateProjector {
  static int _compareCardsDeterministically(PlayingCard a, PlayingCard b) {
    final suitCmp = a.suit.index.compareTo(b.suit.index);
    if (suitCmp != 0) return suitCmp;
    final rankCmp = a.rank.index.compareTo(b.rank.index);
    if (rankCmp != 0) return rankCmp;
    final enchA = a.enchantment?.index ?? -1;
    final enchB = b.enchantment?.index ?? -1;
    if (enchA != enchB) return enchA.compareTo(enchB);
    final tierA = a.resolvedEmberTier;
    final tierB = b.resolvedEmberTier;
    if (tierA != tierB) return tierA.compareTo(tierB);
    return a.id.compareTo(b.id);
  }

  static List<PlayingCard> _sanitizedDrawPile(List<PlayingCard> pile) {
    if (pile.length <= 1) return List<PlayingCard>.unmodifiable(pile);
    final sorted = [...pile]..sort(_compareCardsDeterministically);
    return List<PlayingCard>.unmodifiable(sorted);
  }

  static GameState projectForViewer(GameState raw, String viewerId) {
    final projectedPlayers = <PlayerState>[
      for (final p in raw.players) _projectPlayer(p, raw.phase, viewerId),
    ];

    return raw.copyWith(
      players: List<PlayerState>.unmodifiable(projectedPlayers),
    );
  }

  static PlayerState _projectPlayer(
    PlayerState p,
    GamePhase phase,
    String viewerId,
  ) {
    final rawTopEnch = p.drawPile.isEmpty ? null : p.drawPile.first.enchantment;
    // Ember cards always disguise their card back as normal (never leak top-deck ember).
    final topEnch = rawTopEnch == CardEnchantment.ember ? null : rawTopEnch;
    final sanitizedPile = _sanitizedDrawPile(p.drawPile);
    if (p.id == viewerId) {
      return p.copyWith(
        drawPile: sanitizedPile,
        topDrawEnchantment: topEnch,
        clearTopDrawEnchantment: topEnch == null,
        drawPileProjected: true,
        shopSeenBlessingCounts: const {},
      );
    }

    // Hide draw vs stand choice during simultaneous decision phase while
    // preserving whether the opponent has locked in a decision.
    final projectedDecision =
        phase == GamePhase.stepDecision && p.stepDecision != StepDecision.none
        ? StepDecision.lockedHidden
        : p.stepDecision;

    // Preserve only opponent shop readiness so the UI can show who is still shopping.
    final projectedShop = p.shopState == null
        ? null
        : ShopState(
            slots: const [],
            blessingDiscountActive: false,
            refreshesDone: 0,
            ready: p.shopState!.ready,
          );

    return p.copyWith(
      drawPile: sanitizedPile,
      topDrawEnchantment: topEnch,
      clearTopDrawEnchantment: topEnch == null,
      drawPileProjected: true,
      stepDecision: projectedDecision,
      freeAllPackUsedThisShop: false,
      shopState: projectedShop,
      clearShopState: projectedShop == null,
      lockedShopSlots: const [],
      shopSeenBlessingCounts: const {},
      pendingInteractions: const [],
    );
  }
}
