import 'dart:math';

import '../config/game_balance_config.dart';
import '../models/round_modifier_model.dart';

/// Pure Dart scheduler & eligibility rules for 牌局异变 ([RoundModifierId]).
///
/// Guarantees:
/// - Never activates when `!config.isRoundModifiersEnabled` (consumes zero RNG).
/// - Never activates on Round 1 (`roundNumber <= 1`).
/// - Fixed-round points matches pre-schedule 3 non-adjacent modifier rounds in
///   `[R2~R3]`, `[R4~R5]`, and `[R6~R8]` (no back-to-back, 3 unique modifiers).
/// - Survival matches enforce a 1..2 normal-round gap between modifiers
///   (never back-to-back; first modifier guaranteed on R2 or R3).
class RoundModifierScheduler {
  RoundModifierScheduler._();

  /// Pre-schedules the 1-based round numbers that will trigger a round modifier
  /// in a fixed-round points match (`[R2~R3]`, `[R4~R5]`, `[R6~R8]` without
  /// back-to-back rounds). Returns an empty list for survival matches or when
  /// round modifiers are disabled (without consuming [rng]).
  static List<int> schedulePointsModifierRounds({
    required GameBalanceConfig config,
    required Random rng,
  }) {
    if (!config.isRoundModifiersEnabled || !config.isPointsFormat) {
      return const [];
    }
    final total = config.pointsMatchTotalRounds;
    if (total < 2) return const [];

    final scheduled = <int>[];

    // Band 1: [2, 3]
    final band1 = [
      for (final r in const [2, 3])
        if (r <= total) r,
    ];
    if (band1.isNotEmpty) {
      scheduled.add(band1[rng.nextInt(band1.length)]);
    }

    // Band 2: [4, 5], excluding back-to-back if band1 picked 3 -> [5]
    final r1 = scheduled.isEmpty ? 0 : scheduled.last;
    final band2 = [
      for (final r in const [4, 5])
        if (r <= total && r - r1 >= 2) r,
    ];
    if (band2.isNotEmpty) {
      scheduled.add(band2[rng.nextInt(band2.length)]);
    }

    // Band 3 (A2): [6, 7, 8], excluding back-to-back if band2 picked 5 -> [7, 8]
    final r2 = scheduled.isEmpty ? 0 : scheduled.last;
    final band3 = [
      for (final r in const [6, 7, 8])
        if (r <= total && r - r2 >= 2) r,
    ];
    if (band3.isNotEmpty) {
      scheduled.add(band3[rng.nextInt(band3.length)]);
    }

    return List<int>.unmodifiable(scheduled);
  }

  /// Returns all [RoundModifierId] values eligible to appear on [roundNumber]
  /// under [config].
  static List<RoundModifierId> eligibleModifiers({
    required GameBalanceConfig config,
    required int roundNumber,
  }) {
    if (!config.isRoundModifiersEnabled || roundNumber <= 1) {
      return const [];
    }

    final isFinalPointsRound =
        config.isPointsFormat && roundNumber >= config.pointsMatchTotalRounds;

    return [
      for (final id in RoundModifierId.values)
        if (_isEligible(
          id: id,
          config: config,
          roundNumber: roundNumber,
          isFinalPointsRound: isFinalPointsRound,
        ))
          id,
    ];
  }

  static bool _isEligible({
    required RoundModifierId id,
    required GameBalanceConfig config,
    required int roundNumber,
    required bool isFinalPointsRound,
  }) {
    switch (id) {
      case RoundModifierId.emberAirdrop:
        return config.isEmberEnabled;
      case RoundModifierId.thinDeckSprint:
        return roundNumber >= 2 && roundNumber <= 5;
      case RoundModifierId.nightMarket:
        return !isFinalPointsRound;
      case RoundModifierId.blindBoxTable:
      case RoundModifierId.goldTide:
      case RoundModifierId.onTheLine:
      case RoundModifierId.highPressureTable:
      case RoundModifierId.spadeAssassin:
      case RoundModifierId.enchantmentCarnival:
        return true;
    }
  }

  /// Resolves the round modifier for [nextRound] (1-based) and returns updated
  /// tracking fields for [GameState].
  ///
  /// Consumes zero [rng] calls when `!config.isRoundModifiersEnabled` or on
  /// non-modifier rounds.
  static ({
    RoundModifierId? activeModifier,
    List<RoundModifierId> usedModifiers,
    int normalRoundsSinceModifier,
  })
  rollForRound({
    required GameBalanceConfig config,
    required int nextRound,
    required List<int> scheduledModifierRounds,
    required List<RoundModifierId> usedRoundModifiers,
    required int normalRoundsSinceModifier,
    required Random rng,
  }) {
    if (!config.isRoundModifiersEnabled) {
      return (
        activeModifier: null,
        usedModifiers: usedRoundModifiers,
        normalRoundsSinceModifier: 0,
      );
    }

    // Round 1 is always a normal round (seeds survival counter to 1 so R2 can roll).
    if (nextRound <= 1) {
      return (
        activeModifier: null,
        usedModifiers: usedRoundModifiers,
        normalRoundsSinceModifier: 1,
      );
    }

    bool shouldTrigger;
    if (config.isPointsFormat) {
      shouldTrigger = scheduledModifierRounds.contains(nextRound);
    } else {
      // Survival pacing:
      // 0 normal rounds since last modifier -> forced normal (no back-to-back)
      // 1 normal round -> 50% chance
      // >= 2 normal rounds -> 100% guaranteed
      if (normalRoundsSinceModifier <= 0) {
        shouldTrigger = false;
      } else if (normalRoundsSinceModifier >= 2) {
        shouldTrigger = true;
      } else {
        shouldTrigger = rng.nextBool();
      }
    }

    if (!shouldTrigger) {
      return (
        activeModifier: null,
        usedModifiers: usedRoundModifiers,
        normalRoundsSinceModifier: normalRoundsSinceModifier + 1,
      );
    }

    final eligible = eligibleModifiers(config: config, roundNumber: nextRound);
    if (eligible.isEmpty) {
      return (
        activeModifier: null,
        usedModifiers: usedRoundModifiers,
        normalRoundsSinceModifier: normalRoundsSinceModifier + 1,
      );
    }

    final unused = eligible
        .where((id) => !usedRoundModifiers.contains(id))
        .toList(growable: false);
    if (unused.isNotEmpty) {
      final picked = unused[rng.nextInt(unused.length)];
      return (
        activeModifier: picked,
        usedModifiers: List<RoundModifierId>.unmodifiable([
          ...usedRoundModifiers,
          picked,
        ]),
        normalRoundsSinceModifier: 0,
      );
    }

    // Exhausted all eligible modifiers in a very long survival match:
    // reset cycle while avoiding repeating the immediately preceding modifier.
    final lastUsed = usedRoundModifiers.isEmpty
        ? null
        : usedRoundModifiers.last;
    final resetPool = eligible.where((id) => id != lastUsed).toList();
    final pool = resetPool.isNotEmpty ? resetPool : eligible;
    final picked = pool[rng.nextInt(pool.length)];
    return (
      activeModifier: picked,
      usedModifiers: List<RoundModifierId>.unmodifiable([picked]),
      normalRoundsSinceModifier: 0,
    );
  }
}
