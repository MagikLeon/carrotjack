import '../config/game_balance_config.dart';
import 'card_model.dart';
import 'player_model.dart';
import 'round_modifier_model.dart';
import 'trigger_event.dart';

enum GamePhase {
  /// Players choose Draw or Stand for the current step.
  stepDecision,

  /// Clockwise dealing & mid-step interactions (入伍检查 / 回溯).
  resolvingStep,

  /// All alive players stood/busted; clockwise playback of "结算时" blessings before ranking modal.
  settlingEffects,

  /// Ranking, HP deduction, and gold summary modal.
  roundSettlement,

  /// Witch Shop between rounds.
  shop,

  /// Match ended (<= 1 player alive).
  matchOver,
}

class SettledScoreSnapshot {
  const SettledScoreSnapshot({
    required this.basePoints,
    required this.extraPoints,
    required this.finalPoints,
    required this.triggeredNotes,
    this.handSnapshot,
  });

  final int basePoints;
  final int extraPoints;
  final int finalPoints;
  final List<String> triggeredNotes;
  final List<PlayingCard>? handSnapshot;
}

class PlayerRoundResult {
  const PlayerRoundResult({
    required this.playerId,
    required this.playerName,
    required this.rank,
    required this.busted,
    required this.basePoints,
    required this.extraPoints,
    required this.finalPoints,
    required this.pointLimit,
    required this.hpDelta,
    required this.goldDelta,
    required this.hpAfter,
    this.pointsDelta = 0,
    this.rankPointsDelta = 0,
    this.bonusPointsDelta = 0,
    this.pointsAfter = 0,
    required this.handSnapshot,
    required this.notes,
  });

  final String playerId;
  final String playerName;
  final int rank;
  final bool busted;
  final int basePoints;
  final int extraPoints;
  final int finalPoints;
  final int pointLimit;
  final int hpDelta;
  final int goldDelta;
  final int hpAfter;

  /// Total carrot points gained this round (`rankPointsDelta + bonusPointsDelta`).
  final int pointsDelta;

  /// Carrot points awarded from round ranking (`+4/+2/+1/0` or `×2` in final rounds).
  final int rankPointsDelta;

  /// Carrot points converted from healing blessings during this round.
  final int bonusPointsDelta;

  /// Cumulative carrot points after settling this round.
  final int pointsAfter;

  final List<PlayingCard> handSnapshot;
  final List<String> notes;
}

class RoundSettlementRecord {
  const RoundSettlementRecord({
    required this.roundNumber,
    required this.results,
  });

  final int roundNumber;
  final List<PlayerRoundResult> results;
}

class GameState {
  const GameState({
    required this.config,
    required this.aiDifficulty,
    required this.roundNumber,
    required this.stepNumber,
    required this.startingPlayerIndex,
    required this.activePointerSeatIndex,
    required this.phase,
    required this.players,
    this.activeRoundModifier,
    this.scheduledModifierRounds = const [],
    this.usedRoundModifiers = const [],
    this.normalRoundsSinceModifier = 0,
    this.revealDrawQueue = const [],
    this.settleQueue = const [],
    this.emberCoolingResolvedThisRound = false,
    this.blindRevealedPlayerIds = const [],
    this.settledScores = const {},
    this.activeSettlementBanner,
    this.lastDispatchEvents = const [],
    this.activePlaybackEvent,
    this.playbackEffectApplied = true,
    this.playbackSeatSnapshots = const {},
    this.lastSettlement,
    this.settlementReadyPlayerIds = const [],
    this.winnerId,
    this.battleLog = const [],
  });

  final GameBalanceConfig config;
  final AiDifficulty aiDifficulty;
  final int roundNumber;
  final int stepNumber;

  /// Seat index with 起始标识 (settles blessings & extra points first).
  final int startingPlayerIndex;

  /// Seat index the central yellow needle currently points at (rotates clockwise during dealing & settling).
  final int activePointerSeatIndex;

  final GamePhase phase;
  final List<PlayerState> players;

  /// Active round modifier ("牌局异变") for the current round, or null on normal rounds.
  final RoundModifierId? activeRoundModifier;

  /// Pre-scheduled 1-based round numbers for modifiers in fixed-round points matches.
  final List<int> scheduledModifierRounds;

  /// Modifiers already used earlier in this match (prevents repeats).
  final List<RoundModifierId> usedRoundModifiers;

  /// Survival-mode counter of consecutive normal rounds since the last modifier.
  final int normalRoundsSinceModifier;

  /// Ordered clockwise queue of seat indices waiting to be dealt 1 card in the current step.
  final List<int> revealDrawQueue;

  /// Ordered clockwise queue of seat indices waiting to trigger "结算时" blessings.
  final List<int> settleQueue;

  /// Whether Scheme A round-end ember cooling has already been resolved during
  /// the current round's [GamePhase.settlingEffects] finale.
  final bool emberCoolingResolvedThisRound;

  /// Player IDs already revealed during [GamePhase.settlingEffects] under 《盲盒牌桌》.
  final List<String> blindRevealedPlayerIds;

  /// Settled scores accumulated per player during [GamePhase.settlingEffects].
  final Map<String, SettledScoreSnapshot> settledScores;

  /// Live banner message describing the latest triggered settlement blessings.
  final String? activeSettlementBanner;

  /// Ordered atomic trigger events produced by the most recent engine dispatch.
  final List<TriggerEvent> lastDispatchEvents;

  /// Currently playing single trigger event (set by UI playback controller).
  final TriggerEvent? activePlaybackEvent;

  /// Whether [activePlaybackEvent]'s numeric effect & dial delta badges have
  /// landed on the tabletop. For two-phase events (ultimates, consume flips,
  /// card morphs, card destroys), this stays `false` while the foreground
  /// animation plays, then switches to `true` when the dial updates.
  final bool playbackEffectApplied;

  /// Step-by-step visual dial overrides during sequential event playback.
  final Map<String, VisualSeatSnapshot> playbackSeatSnapshots;

  final RoundSettlementRecord? lastSettlement;

  /// Human player IDs that have acknowledged [GamePhase.roundSettlement] to proceed.
  final List<String> settlementReadyPlayerIds;

  final String? winnerId;
  final List<String> battleLog;

  /// Whether 《盲盒牌桌》 mid-round hidden-card phase is currently active.
  /// For per-seat redaction (including [GamePhase.settlingEffects]), prefer
  /// [isPlayerBlindHiddenFor] / [hasAnyBlindHiddenOpponentFor].
  bool get isBlindBoxActive =>
      activeRoundModifier == RoundModifierId.blindBoxTable &&
      (phase == GamePhase.stepDecision || phase == GamePhase.resolvingStep);

  /// Single source of truth for whether [playerId]'s cards, score, and
  /// round-private info are currently blind-hidden from [viewerId].
  bool isPlayerBlindHiddenFor(String playerId, String viewerId) {
    if (activeRoundModifier != RoundModifierId.blindBoxTable) return false;
    if (playerId == viewerId) return false;
    return switch (phase) {
      GamePhase.stepDecision || GamePhase.resolvingStep => true,
      GamePhase.settlingEffects => !blindRevealedPlayerIds.contains(playerId),
      GamePhase.roundSettlement ||
      GamePhase.shop ||
      GamePhase.matchOver => false,
    };
  }

  /// Whether any opponent (`p.id != viewerId`) is still blind-hidden for
  /// [viewerId] (including unrevealed opponents during [GamePhase.settlingEffects]).
  bool hasAnyBlindHiddenOpponentFor(String viewerId) {
    if (activeRoundModifier != RoundModifierId.blindBoxTable) return false;
    if (phase != GamePhase.stepDecision &&
        phase != GamePhase.resolvingStep &&
        phase != GamePhase.settlingEffects) {
      return false;
    }
    return players.any((p) => isPlayerBlindHiddenFor(p.id, viewerId));
  }

  PlayerState get humanPlayer => players.firstWhere(
    (p) => p.seatType == SeatType.human,
    orElse: () => players.first,
  );

  List<PlayerState> get alivePlayers =>
      players.where((p) => p.isAlive).toList(growable: false);

  PlayerState playerById(String id) => players.firstWhere((p) => p.id == id);

  PlayerState playerByIdOrFallback(String id) =>
      players.firstWhere((p) => p.id == id, orElse: () => humanPlayer);

  GameState copyWith({
    int? roundNumber,
    int? stepNumber,
    int? startingPlayerIndex,
    int? activePointerSeatIndex,
    GamePhase? phase,
    List<PlayerState>? players,
    RoundModifierId? activeRoundModifier,
    bool clearActiveRoundModifier = false,
    List<int>? scheduledModifierRounds,
    List<RoundModifierId>? usedRoundModifiers,
    int? normalRoundsSinceModifier,
    List<int>? revealDrawQueue,
    List<int>? settleQueue,
    bool? emberCoolingResolvedThisRound,
    List<String>? blindRevealedPlayerIds,
    Map<String, SettledScoreSnapshot>? settledScores,
    String? activeSettlementBanner,
    bool clearActiveSettlementBanner = false,
    List<TriggerEvent>? lastDispatchEvents,
    TriggerEvent? activePlaybackEvent,
    bool clearActivePlaybackEvent = false,
    bool? playbackEffectApplied,
    Map<String, VisualSeatSnapshot>? playbackSeatSnapshots,
    RoundSettlementRecord? lastSettlement,
    bool clearLastSettlement = false,
    List<String>? settlementReadyPlayerIds,
    String? winnerId,
    List<String>? battleLog,
  }) {
    return GameState(
      config: config,
      aiDifficulty: aiDifficulty,
      roundNumber: roundNumber ?? this.roundNumber,
      stepNumber: stepNumber ?? this.stepNumber,
      startingPlayerIndex: startingPlayerIndex ?? this.startingPlayerIndex,
      activePointerSeatIndex:
          activePointerSeatIndex ?? this.activePointerSeatIndex,
      phase: phase ?? this.phase,
      players: players ?? this.players,
      activeRoundModifier: clearActiveRoundModifier
          ? null
          : (activeRoundModifier ?? this.activeRoundModifier),
      scheduledModifierRounds:
          scheduledModifierRounds ?? this.scheduledModifierRounds,
      usedRoundModifiers: usedRoundModifiers ?? this.usedRoundModifiers,
      normalRoundsSinceModifier:
          normalRoundsSinceModifier ?? this.normalRoundsSinceModifier,
      revealDrawQueue: revealDrawQueue ?? this.revealDrawQueue,
      settleQueue: settleQueue ?? this.settleQueue,
      emberCoolingResolvedThisRound:
          emberCoolingResolvedThisRound ?? this.emberCoolingResolvedThisRound,
      blindRevealedPlayerIds:
          blindRevealedPlayerIds ?? this.blindRevealedPlayerIds,
      settledScores: settledScores ?? this.settledScores,
      activeSettlementBanner: clearActiveSettlementBanner
          ? null
          : (activeSettlementBanner ?? this.activeSettlementBanner),
      lastDispatchEvents: lastDispatchEvents ?? this.lastDispatchEvents,
      activePlaybackEvent: clearActivePlaybackEvent
          ? null
          : (activePlaybackEvent ?? this.activePlaybackEvent),
      playbackEffectApplied: clearActivePlaybackEvent
          ? (playbackEffectApplied ?? true)
          : (playbackEffectApplied ?? this.playbackEffectApplied),
      playbackSeatSnapshots:
          playbackSeatSnapshots ?? this.playbackSeatSnapshots,
      lastSettlement: clearLastSettlement
          ? null
          : (lastSettlement ?? this.lastSettlement),
      settlementReadyPlayerIds:
          settlementReadyPlayerIds ?? this.settlementReadyPlayerIds,
      winnerId: winnerId ?? this.winnerId,
      battleLog: battleLog ?? this.battleLog,
    );
  }
}
