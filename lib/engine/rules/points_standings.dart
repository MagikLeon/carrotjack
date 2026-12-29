import '../models/game_state.dart';
import '../models/player_model.dart';

/// Final standing row for a single seat in [MatchFormat.points] mode.
class PointsStandingEntry {
  const PointsStandingEntry({
    required this.player,
    required this.rank,
    required this.isTiedWinner,
    required this.lastRoundPoints,
    required this.isTopSingleRound,
    required this.isZeroBust,
  });

  final PlayerState player;

  /// 1-based standard competition rank (`1, 1, 3, 4` on ties).
  final int rank;

  /// True when `rank == 1` and at least two seats share the championship.
  final bool isTiedWinner;

  /// Settled final points from the latest round (`0` if busted or missing).
  final int lastRoundPoints;

  /// True when this seat holds (or ties for) the highest `bestRoundPoints > 0`.
  final bool isTopSingleRound;

  /// True when this seat finished the match with zero busts (`bustCount == 0`).
  final bool isZeroBust;

  bool get isWinner => rank == 1;
}

/// Live in-match standing row for a single seat in [MatchFormat.points] mode.
class LivePointsStandingEntry {
  const LivePointsStandingEntry({
    required this.player,
    required this.rank,
    required this.isLeader,
  });

  final PlayerState player;

  /// 1-based standard competition rank by current [PlayerState.carrotPoints].
  final int rank;

  /// True only when `leaderScore > 0` and this seat matches `leaderScore`.
  final bool isLeader;
}

/// Aggregated live standings snapshot for tabletop, roster, and dialogs.
class LivePointsStandings {
  const LivePointsStandings({
    required this.entries,
    required this.leaderScore,
    required this.byPlayerId,
  });

  final List<LivePointsStandingEntry> entries;
  final int leaderScore;
  final Map<String, LivePointsStandingEntry> byPlayerId;

  bool get hasLeader => leaderScore > 0;

  int rankOf(String playerId) => byPlayerId[playerId]?.rank ?? 1;

  bool isLeader(String playerId) => byPlayerId[playerId]?.isLeader ?? false;
}

/// Pure Dart standings & 4-level tie-breaker calculator for [MatchFormat.points].
class PointsStandingsCalculator {
  PointsStandingsCalculator._();

  /// Computes final match standings with 4-level tie-breaking:
  /// 1. `carrotPoints` desc
  /// 2. `roundWinCount` desc
  /// 3. `(bestRoundPoints ?? 0)` desc
  /// 4. `lastRoundPoints` desc (non-busted `finalPoints` from `lastSettlement`, else `0`)
  ///
  /// Seats identical on all 4 criteria share the same competition rank
  /// (`1, 1, 3, 4`) and share championship when tied at rank `1`.
  static List<PointsStandingEntry> rankFinalStandings(GameState state) {
    if (state.players.isEmpty) return const [];

    final lastRoundById = <String, int>{};
    final settlement = state.lastSettlement;
    if (settlement != null) {
      for (final r in settlement.results) {
        lastRoundById[r.playerId] = r.busted ? 0 : r.finalPoints;
      }
    }

    int maxBestRound = 0;
    for (final p in state.players) {
      final best = p.bestRoundPoints ?? 0;
      if (best > maxBestRound) {
        maxBestRound = best;
      }
    }

    final candidates = [
      for (final p in state.players)
        (player: p, lastRoundPoints: lastRoundById[p.id] ?? 0),
    ];

    candidates.sort((a, b) {
      final metricCmp = _compareFinalMetrics(a, b);
      if (metricCmp != 0) return metricCmp;
      return a.player.seatIndex.compareTo(b.player.seatIndex);
    });

    final ranks = <int>[];
    int currentRank = 1;
    for (int i = 0; i < candidates.length; i++) {
      if (i > 0 &&
          _compareFinalMetrics(candidates[i - 1], candidates[i]) != 0) {
        currentRank = i + 1;
      }
      ranks.add(currentRank);
    }

    final winnerCount = ranks.where((r) => r == 1).length;
    final hasTiedWinners = winnerCount > 1;

    return List<PointsStandingEntry>.unmodifiable([
      for (int i = 0; i < candidates.length; i++)
        PointsStandingEntry(
          player: candidates[i].player,
          rank: ranks[i],
          isTiedWinner: ranks[i] == 1 && hasTiedWinners,
          lastRoundPoints: candidates[i].lastRoundPoints,
          isTopSingleRound:
              maxBestRound > 0 &&
              (candidates[i].player.bestRoundPoints ?? 0) == maxBestRound,
          isZeroBust: candidates[i].player.bustCount == 0,
        ),
    ]);
  }

  /// Computes live in-match standings by `carrotPoints` descending (standard
  /// competition skip ranking). Leader highlight is active only when
  /// `leaderScore > 0`.
  static LivePointsStandings rankLiveStandings(GameState state) {
    if (state.players.isEmpty) {
      return const LivePointsStandings(
        entries: [],
        leaderScore: 0,
        byPlayerId: {},
      );
    }

    final sorted = [...state.players]
      ..sort((a, b) {
        final ptsCmp = b.carrotPoints.compareTo(a.carrotPoints);
        if (ptsCmp != 0) return ptsCmp;
        return a.seatIndex.compareTo(b.seatIndex);
      });

    final leaderScore = sorted.first.carrotPoints;
    final entries = <LivePointsStandingEntry>[];
    final byId = <String, LivePointsStandingEntry>{};

    int currentRank = 1;
    for (int i = 0; i < sorted.length; i++) {
      if (i > 0 && sorted[i].carrotPoints < sorted[i - 1].carrotPoints) {
        currentRank = i + 1;
      }
      final p = sorted[i];
      final entry = LivePointsStandingEntry(
        player: p,
        rank: currentRank,
        isLeader: leaderScore > 0 && p.carrotPoints == leaderScore,
      );
      entries.add(entry);
      byId[p.id] = entry;
    }

    return LivePointsStandings(
      entries: List<LivePointsStandingEntry>.unmodifiable(entries),
      leaderScore: leaderScore,
      byPlayerId: Map<String, LivePointsStandingEntry>.unmodifiable(byId),
    );
  }

  static int _compareFinalMetrics(
    ({PlayerState player, int lastRoundPoints}) a,
    ({PlayerState player, int lastRoundPoints}) b,
  ) {
    final ptsCmp = b.player.carrotPoints.compareTo(a.player.carrotPoints);
    if (ptsCmp != 0) return ptsCmp;

    final winsCmp = b.player.roundWinCount.compareTo(a.player.roundWinCount);
    if (winsCmp != 0) return winsCmp;

    final bestCmp = (b.player.bestRoundPoints ?? 0).compareTo(
      a.player.bestRoundPoints ?? 0,
    );
    if (bestCmp != 0) return bestCmp;

    return b.lastRoundPoints.compareTo(a.lastRoundPoints);
  }
}
