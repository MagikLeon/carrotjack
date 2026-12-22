import 'models/card_model.dart';

/// Unified command interface for both local human/AI seats and future online multiplayer rooms.
sealed class GameAction {
  const GameAction({required this.playerId});
  final String playerId;
}

class DrawCardAction extends GameAction {
  const DrawCardAction({required super.playerId});
}

class StandAction extends GameAction {
  const StandAction({required super.playerId});
}

class ResolveRetrospectAction extends GameAction {
  const ResolveRetrospectAction({
    required super.playerId,
    required this.discard,
  });
  final bool discard;
}

class ResolveEnlistmentAction extends GameAction {
  const ResolveEnlistmentAction({
    required super.playerId,
    required this.chosenCardId,
  });
  final String chosenCardId;
}

class ResolveBlessingSuitAction extends GameAction {
  const ResolveBlessingSuitAction({
    required super.playerId,
    required this.suit,
  });
  final CardSuit suit;
}

class ResolvePackCardAction extends GameAction {
  const ResolvePackCardAction({
    required super.playerId,
    this.chosenCardId,
  });

  /// Null means skip adding any card.
  final String? chosenCardId;
}

class ResolveChangeAction extends GameAction {
  const ResolveChangeAction({
    required super.playerId,
    this.targetCardId,
    this.optionId,
    this.skip = false,
  });

  final String? targetCardId;
  final String? optionId;
  final bool skip;
}

class ShopBuySlotAction extends GameAction {
  const ShopBuySlotAction({
    required super.playerId,
    required this.slotIndex,
  });
  final int slotIndex;
}

class ShopToggleLockAction extends GameAction {
  const ShopToggleLockAction({
    required super.playerId,
    required this.slotIndex,
  });
  final int slotIndex;
}

class ShopRefreshAction extends GameAction {
  const ShopRefreshAction({required super.playerId});
}

class ShopReadyAction extends GameAction {
  const ShopReadyAction({required super.playerId});
}

/// UI acknowledgment to advance from round settlement into shop (or match over).
/// In multi-human rooms, transitions once all required human seats acknowledge,
/// or immediately when [force] is true (e.g. server settlement timer expired).
class ProceedFromSettlementAction extends GameAction {
  const ProceedFromSettlementAction({
    required super.playerId,
    this.force = false,
  });

  final bool force;
}

/// Deals the next single seat in the clockwise [GameState.revealDrawQueue],
/// rotating [GameState.activePointerSeatIndex] smoothly seat-by-seat.
class AdvanceStepRevealAction extends GameAction {
  const AdvanceStepRevealAction({super.playerId = 'system'});
}

/// Triggers settlement blessings for the next seat in clockwise [GameState.settleQueue]
/// (or finalizes round ranking when queue is empty).
class AdvanceSettlementStepAction extends GameAction {
  const AdvanceSettlementStepAction({super.playerId = 'system'});
}

/// Server-only system action permanently handing a voluntarily-leaving human
/// player's seat over to AI control so remaining players never wait on timeouts.
class ConvertSeatToAiAction extends GameAction {
  const ConvertSeatToAiAction({
    required super.playerId,
    this.aiName,
  });

  final String? aiName;
}
