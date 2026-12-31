import '../engine/config/game_balance_config.dart';
import '../engine/models/blessing_model.dart';
import '../engine/models/card_model.dart';
import '../engine/models/round_modifier_model.dart';
import '../engine/models/trigger_event.dart';

export '../engine/config/game_balance_config.dart' show AnimationSpeed;

/// Shared base durations (at 1x speed) and scaled duration helpers for
/// `MatchController`, `TabletopBoard`, and `MatchScreen`.
///
/// Safety margin invariant: every controller wait that awaits a UI animation
/// is `scaleMs(uiAnimBaseMs, speed) + fixedMarginMs` where `fixedMarginMs`
/// (20-30ms) is never divided by the multiplier, preventing cutoffs at 2x.
abstract final class MatchAnimationTimings {
  // Fixed safety margins (ms) — never scaled by AnimationSpeed.
  static const int flightWaitMarginMs = 30;
  static const int consumeFlipWaitMarginMs = 30;
  static const int cardMorphWaitMarginMs = 30;
  static const int discardWaitMarginMs = 30;
  static const int destroyWaitMarginMs = 30;
  static const int pointerTurnWaitMarginMs = 20;
  static const int winnerSweepWaitMarginMs = 30;
  static const int ultimateWaitMarginMs = 30;
  static const int roundStartBannerWaitMarginMs = 30;
  static const int blindSeatRevealWaitMarginMs = 30;
  static const int emberCoolingWaitMarginMs = 30;

  // Core UI animation base durations at 1x (ms).
  static const int roundStartBannerBaseMs = 1300;
  static const int blindSeatRevealBaseMs = 520;
  static const int emberCoolingBaseMs = 480;
  static const int dealFlightBaseMs = 270;
  static const int consumeFlipBaseMs = 960;
  static const int cardMorphBaseMs = 600;
  static const int discardCardBaseMs = 520;
  static const int destroyCardBaseMs = 440;
  static const int destroyStepBaseMs = 170;
  static const int pointerTurnBaseMs = 280;
  static const int bustFeedbackBaseMs = 260;
  static const int winnerSweepBaseMs = 560;
  static const int ultimateBannerBaseMs = 1180;
  static const int ultimateQuickBannerBaseMs = 960;
  static const int ultimateBreakerBannerBaseMs = 860;

  // Post-animation dial apply/settle hold base durations at 1x (ms).
  static const int ultimateApplyHoldBaseMs = 420;
  static const int ultimateBreakerApplyHoldBaseMs = 360;
  static const int actionApplyHoldBaseMs = 300;
  static const int destroyApplyHoldBaseMs = 320;
  static const int blindSeatRevealApplyHoldBaseMs = 320;
  static const int emberCoolingApplyHoldBaseMs = 260;

  /// Returns whether [blessingId] has a dedicated signature ultimate banner.
  static bool isUltimateBlessing(BlessingId? blessingId) =>
      blessingId == BlessingId.sanWeiMoWang ||
      blessingId == BlessingId.qiDeJieFang ||
      blessingId == BlessingId.moWeiZhiJin ||
      blessingId == BlessingId.jiQun ||
      blessingId == BlessingId.tongHua ||
      blessingId == BlessingId.baoJun ||
      blessingId == BlessingId.qiDeWanGe ||
      blessingId == BlessingId.mingJie;

  /// Returns whether [blessingId] is one of the 3 bust-prevention breaker ultimates.
  static bool isBreakerUltimateBlessing(BlessingId? blessingId) =>
      blessingId == BlessingId.baoJun ||
      blessingId == BlessingId.qiDeWanGe ||
      blessingId == BlessingId.mingJie;

  /// Returns the 1x base duration (ms) for an ultimate [event], or `null` when
  /// [event] should play as a standard trigger card (e.g. busted 集群 gold-only).
  static int? ultimateBannerBaseMsForEvent(TriggerEvent? event) {
    if (event == null) return null;
    return switch (event.blessingId) {
      BlessingId.sanWeiMoWang ||
      BlessingId.qiDeJieFang ||
      BlessingId.moWeiZhiJin => ultimateBannerBaseMs,
      BlessingId.tongHua => ultimateQuickBannerBaseMs,
      BlessingId.jiQun =>
        event.effects.any((e) => e.icon == TriggerEffectIcon.extraUp)
            ? ultimateQuickBannerBaseMs
            : null,
      BlessingId.baoJun ||
      BlessingId.qiDeWanGe ||
      BlessingId.mingJie => ultimateBreakerBannerBaseMs,
      _ => null,
    };
  }

  /// Returns whether [event] should play a signature ultimate banner.
  static bool isUltimateEvent(TriggerEvent? event) =>
      ultimateBannerBaseMsForEvent(event) != null;

  /// Returns whether [event] is a 《盲盒牌桌》 per-seat settlement reveal event.
  static bool isBlindSeatRevealEvent(TriggerEvent? event) =>
      event != null &&
      event.timing == TriggerTiming.settlement &&
      event.modifierId == RoundModifierId.blindBoxTable;

  /// Returns whether [event] is a Scheme A round-end ember cooling event.
  static bool isEmberCoolingEvent(TriggerEvent? event) =>
      event != null &&
      event.timing == TriggerTiming.settlement &&
      event.enchantment == CardEnchantment.ember &&
      event.emberCoolingFromPlayerId != null;

  /// Returns whether [event] is a draw-time ember upgrade pass event
  /// (fired after limit penalty, bust/prevention, and survival rewards settle).
  static bool isEmberPassEvent(TriggerEvent? event) =>
      event != null &&
      event.timing == TriggerTiming.drawEffect &&
      event.enchantment == CardEnchantment.ember &&
      event.emberCoolingFromPlayerId != null &&
      event.emberCoolingToPlayerId != null;

  /// Returns whether [event] plays the Scheme 1 ember transfer/extinguish VFX
  /// (either draw-time upgrade pass or round-end Scheme A cooling).
  static bool isEmberTransferEvent(TriggerEvent? event) =>
      isEmberCoolingEvent(event) || isEmberPassEvent(event);

  // Controller pacing / event hold base durations at 1x (ms).
  static const int settlementEmptyBeatBaseMs = 240;
  static const int bustPreventionHoldBaseMs = 820;
  static const int bustHoldBaseMs = 640;
  static const int eventHoldBaseMs = 660;

  // Secondary tabletop & trigger-card micro-animation base durations at 1x (ms).
  static const int deckRecoilBaseMs = 210;
  static const int handReorderBaseMs = 220;
  static const int dialLiquidBaseMs = 280;
  static const int highlightScaleBaseMs = 180;
  static const int limitBoxBaseMs = 200;
  static const int deltaPopupBaseMs = 220;
  static const int triggerCardSwitchBaseMs = 180;
  static const int shopRefreshBaseMs = 480;
  static const int shopPurchaseBaseMs = 460;

  /// Scales a 1x duration in milliseconds by [speed].
  static int scaleMs(int baseMs, AnimationSpeed speed) =>
      (baseMs / speed.multiplier).round();

  // --- Core UI animation durations ---
  static int roundStartBannerAnimMs(AnimationSpeed speed) =>
      scaleMs(roundStartBannerBaseMs, speed);

  static Duration roundStartBannerAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: roundStartBannerAnimMs(speed));

  static int blindSeatRevealAnimMs(AnimationSpeed speed) =>
      scaleMs(blindSeatRevealBaseMs, speed);

  static Duration blindSeatRevealAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: blindSeatRevealAnimMs(speed));

  static int emberCoolingAnimMs(AnimationSpeed speed) =>
      scaleMs(emberCoolingBaseMs, speed);

  static Duration emberCoolingAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: emberCoolingAnimMs(speed));

  static int emberCoolingApplyHoldMs(AnimationSpeed speed) =>
      scaleMs(emberCoolingApplyHoldBaseMs, speed);

  static Duration emberCoolingApplyHoldDuration(AnimationSpeed speed) =>
      Duration(milliseconds: emberCoolingApplyHoldMs(speed));

  static int dealFlightAnimMs(AnimationSpeed speed) =>
      scaleMs(dealFlightBaseMs, speed);

  static Duration dealFlightAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: dealFlightAnimMs(speed));

  static int consumeFlipAnimMs(AnimationSpeed speed) =>
      scaleMs(consumeFlipBaseMs, speed);

  static Duration consumeFlipAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: consumeFlipAnimMs(speed));

  static int cardMorphAnimMs(AnimationSpeed speed) =>
      scaleMs(cardMorphBaseMs, speed);

  static Duration cardMorphAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: cardMorphAnimMs(speed));

  static int discardAnimMs(AnimationSpeed speed) =>
      scaleMs(discardCardBaseMs, speed);

  static Duration discardAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: discardAnimMs(speed));

  static int destroyCardMs(AnimationSpeed speed) =>
      scaleMs(destroyCardBaseMs, speed);

  static int destroyStepMs(AnimationSpeed speed) =>
      scaleMs(destroyStepBaseMs, speed);

  static int destroyTotalAnimMs(int count, AnimationSpeed speed) {
    final n = count < 1 ? 1 : count;
    return destroyCardMs(speed) + (n - 1) * destroyStepMs(speed);
  }

  static Duration destroyTotalAnimDuration(int count, AnimationSpeed speed) =>
      Duration(milliseconds: destroyTotalAnimMs(count, speed));

  static int pointerTurnAnimMs(AnimationSpeed speed) =>
      scaleMs(pointerTurnBaseMs, speed);

  static Duration pointerTurnAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: pointerTurnAnimMs(speed));

  static int bustFeedbackAnimMs(AnimationSpeed speed) =>
      scaleMs(bustFeedbackBaseMs, speed);

  static Duration bustFeedbackAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: bustFeedbackAnimMs(speed));

  static int winnerSweepAnimMs(AnimationSpeed speed) =>
      scaleMs(winnerSweepBaseMs, speed);

  static Duration winnerSweepAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: winnerSweepAnimMs(speed));

  static int ultimateBannerAnimMs(AnimationSpeed speed) =>
      scaleMs(ultimateBannerBaseMs, speed);

  static Duration ultimateBannerAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: ultimateBannerAnimMs(speed));

  static int ultimateBannerAnimMsForEvent(
    TriggerEvent event,
    AnimationSpeed speed,
  ) => scaleMs(
    ultimateBannerBaseMsForEvent(event) ?? ultimateBannerBaseMs,
    speed,
  );

  static Duration ultimateBannerAnimDurationForEvent(
    TriggerEvent event,
    AnimationSpeed speed,
  ) => Duration(milliseconds: ultimateBannerAnimMsForEvent(event, speed));

  // --- Controller wait durations (UI anim + unscaled safety margin) ---
  static int roundStartBannerWaitMs(AnimationSpeed speed) =>
      roundStartBannerAnimMs(speed) + roundStartBannerWaitMarginMs;

  static Duration roundStartBannerWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: roundStartBannerWaitMs(speed));

  static int blindSeatRevealWaitMs(AnimationSpeed speed) =>
      blindSeatRevealAnimMs(speed) + blindSeatRevealWaitMarginMs;

  static Duration blindSeatRevealWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: blindSeatRevealWaitMs(speed));

  static int emberCoolingWaitMs(AnimationSpeed speed) =>
      emberCoolingAnimMs(speed) + emberCoolingWaitMarginMs;

  static Duration emberCoolingWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: emberCoolingWaitMs(speed));

  static int dealFlightWaitMs(AnimationSpeed speed) =>
      dealFlightAnimMs(speed) + flightWaitMarginMs;

  static Duration dealFlightWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: dealFlightWaitMs(speed));

  static int consumeFlipWaitMs(AnimationSpeed speed) =>
      consumeFlipAnimMs(speed) + consumeFlipWaitMarginMs;

  static Duration consumeFlipWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: consumeFlipWaitMs(speed));

  static int cardMorphWaitMs(AnimationSpeed speed) =>
      cardMorphAnimMs(speed) + cardMorphWaitMarginMs;

  static int discardWaitMs(AnimationSpeed speed) =>
      discardAnimMs(speed) + discardWaitMarginMs;

  static Duration discardWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: discardWaitMs(speed));

  static int destroyTotalWaitMs(int count, AnimationSpeed speed) =>
      destroyTotalAnimMs(count, speed) + destroyWaitMarginMs;

  static Duration destroyTotalWaitDuration(int count, AnimationSpeed speed) =>
      Duration(milliseconds: destroyTotalWaitMs(count, speed));

  static int pointerTurnWaitMs(AnimationSpeed speed) =>
      pointerTurnAnimMs(speed) + pointerTurnWaitMarginMs;

  static Duration pointerTurnWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: pointerTurnWaitMs(speed));

  static int ultimateBannerWaitMs(AnimationSpeed speed) =>
      ultimateBannerAnimMs(speed) + ultimateWaitMarginMs;

  static Duration ultimateBannerWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: ultimateBannerWaitMs(speed));

  static int ultimateBannerWaitMsForEvent(
    TriggerEvent event,
    AnimationSpeed speed,
  ) => ultimateBannerAnimMsForEvent(event, speed) + ultimateWaitMarginMs;

  // --- Controller pacing / event hold durations (uniform across all seats) ---
  static int settlementEmptyBeatMs(AnimationSpeed speed) =>
      scaleMs(settlementEmptyBeatBaseMs, speed);

  static Duration settlementEmptyBeatDuration(AnimationSpeed speed) =>
      Duration(milliseconds: settlementEmptyBeatMs(speed));

  static int settlementFinalBeatMs(AnimationSpeed speed) =>
      winnerSweepAnimMs(speed) + winnerSweepWaitMarginMs;

  static Duration settlementFinalBeatDuration(AnimationSpeed speed) =>
      Duration(milliseconds: settlementFinalBeatMs(speed));

  static int bustPreventionHoldMs(AnimationSpeed speed) =>
      scaleMs(bustPreventionHoldBaseMs, speed);

  static int bustHoldMs(AnimationSpeed speed) => scaleMs(bustHoldBaseMs, speed);

  static int eventHoldMs(AnimationSpeed speed) =>
      scaleMs(eventHoldBaseMs, speed);

  static bool _hasDialDelta(TriggerEvent ev) => ev.seatDeltas.any(
    (d) =>
        d.resolvedScoreBadge != null ||
        d.resolvedLimitBadge != null ||
        d.resolvedExtraBadge != null,
  );

  /// Whether [ev] plays in two distinct phases (play foreground/card animation
  /// while holding pre-event dial values, then apply new snapshots & badges).
  static bool isTwoPhaseEvent(TriggerEvent ev) {
    if (isUltimateEvent(ev)) return true;
    if (isBlindSeatRevealEvent(ev)) return true;
    if (isEmberTransferEvent(ev)) return true;
    if (ev.subjectCardId != null &&
        (ev.enchantment == CardEnchantment.gold ||
            ev.enchantment == CardEnchantment.kingdom ||
            ev.enchantment == CardEnchantment.ember)) {
      return _hasDialDelta(ev);
    }
    if (ev.removedCardIds.isNotEmpty) return _hasDialDelta(ev);
    if (ev.cardMutations.isNotEmpty) return _hasDialDelta(ev);
    return false;
  }

  /// Splits [ev] playback into `(animMs, applyHoldMs)`:
  /// - `animMs > 0`: Phase 1 foreground/card animation duration (dial holds pre-event snapshot, hides badges).
  /// - `applyHoldMs`: Phase 2 post-effect dial settle duration (or total duration when `animMs == 0`).
  static ({int animMs, int applyHoldMs}) eventPhaseTimings(
    TriggerEvent ev, {
    required AnimationSpeed speed,
  }) {
    // Signature archetype ultimates (终结技 / 同花快档 / 防爆逆转三巨头)
    if (isUltimateEvent(ev)) {
      final applyBase = isBreakerUltimateBlessing(ev.blessingId)
          ? ultimateBreakerApplyHoldBaseMs
          : ultimateApplyHoldBaseMs;
      return (
        animMs: ultimateBannerWaitMsForEvent(ev, speed),
        applyHoldMs: scaleMs(applyBase, speed),
      );
    }
    // 《盲盒牌桌》 per-seat settlement reveal wave (uniform across all seats)
    if (isBlindSeatRevealEvent(ev)) {
      return (
        animMs: blindSeatRevealWaitMs(speed),
        applyHoldMs: scaleMs(blindSeatRevealApplyHoldBaseMs, speed),
      );
    }
    // Scheme 1 ember transfer/cooling (draw-time upgrade pass or round-end cooling)
    if (isEmberTransferEvent(ev)) {
      return (
        animMs: emberCoolingWaitMs(speed),
        applyHoldMs: emberCoolingApplyHoldMs(speed),
      );
    }
    // One-shot enchantment consume flip (黄金 / 王国 / 火种): lift -> flip -> return plain
    if (ev.subjectCardId != null &&
        (ev.enchantment == CardEnchantment.gold ||
            ev.enchantment == CardEnchantment.kingdom ||
            ev.enchantment == CardEnchantment.ember)) {
      final flipWait = consumeFlipWaitMs(speed);
      return _hasDialDelta(ev)
          ? (
              animMs: flipWait,
              applyHoldMs: scaleMs(actionApplyHoldBaseMs, speed),
            )
          : (animMs: 0, applyHoldMs: flipWait);
    }
    // Single-card round discard (附术·回溯 / 裁军)
    if (ev.discardedCard != null) {
      return (animMs: 0, applyHoldMs: discardWaitMs(speed));
    }
    // Sequential card destruction (e.g. 7的膨胀 deleting multiple non-7 cards)
    if (ev.removedCardIds.isNotEmpty) {
      final destroyWait = destroyTotalWaitMs(ev.removedCardIds.length, speed);
      return _hasDialDelta(ev)
          ? (
              animMs: destroyWait,
              applyHoldMs: scaleMs(destroyApplyHoldBaseMs, speed),
            )
          : (animMs: 0, applyHoldMs: destroyWait);
    }
    // In-hand card morph (e.g. 换血 -1, 传承, 众魂, 7的赠物)
    if (ev.cardMutations.isNotEmpty) {
      final morphWait = cardMorphWaitMs(speed);
      return _hasDialDelta(ev)
          ? (
              animMs: morphWait,
              applyHoldMs: scaleMs(actionApplyHoldBaseMs, speed),
            )
          : (animMs: 0, applyHoldMs: eventHoldMs(speed));
    }
    return switch (ev.timing) {
      TriggerTiming.cardDraw => (
        animMs: 0,
        applyHoldMs: dealFlightWaitMs(speed),
      ),
      TriggerTiming.bustPrevention => (
        animMs: 0,
        applyHoldMs: bustPreventionHoldMs(speed),
      ),
      TriggerTiming.bust => (animMs: 0, applyHoldMs: bustHoldMs(speed)),
      TriggerTiming.roundStart ||
      TriggerTiming.drawEffect ||
      TriggerTiming.settlement ||
      TriggerTiming.shop => (animMs: 0, applyHoldMs: eventHoldMs(speed)),
    };
  }

  /// Total controller wait duration (ms) for playing one [TriggerEvent] at
  /// [speed]. Mirrored by `RoomActor._clientEventDurationMs` on the server.
  static int eventDurationMs(TriggerEvent ev, {required AnimationSpeed speed}) {
    final phases = eventPhaseTimings(ev, speed: speed);
    return phases.animMs + phases.applyHoldMs;
  }

  // --- Secondary UI micro-animation durations ---
  static int deckRecoilMs(AnimationSpeed speed) =>
      scaleMs(deckRecoilBaseMs, speed);

  static Duration deckRecoilDuration(AnimationSpeed speed) =>
      Duration(milliseconds: deckRecoilMs(speed));

  static int handReorderMs(AnimationSpeed speed) =>
      scaleMs(handReorderBaseMs, speed);

  static Duration handReorderDuration(AnimationSpeed speed) =>
      Duration(milliseconds: handReorderMs(speed));

  static int dialLiquidMs(AnimationSpeed speed) =>
      scaleMs(dialLiquidBaseMs, speed);

  static Duration dialLiquidDuration(AnimationSpeed speed) =>
      Duration(milliseconds: dialLiquidMs(speed));

  static int highlightScaleMs(AnimationSpeed speed) =>
      scaleMs(highlightScaleBaseMs, speed);

  static Duration highlightScaleDuration(AnimationSpeed speed) =>
      Duration(milliseconds: highlightScaleMs(speed));

  static int limitBoxMs(AnimationSpeed speed) => scaleMs(limitBoxBaseMs, speed);

  static Duration limitBoxDuration(AnimationSpeed speed) =>
      Duration(milliseconds: limitBoxMs(speed));

  static int deltaPopupMs(AnimationSpeed speed) =>
      scaleMs(deltaPopupBaseMs, speed);

  static Duration deltaPopupDuration(AnimationSpeed speed) =>
      Duration(milliseconds: deltaPopupMs(speed));

  static int triggerCardSwitchMs(AnimationSpeed speed) =>
      scaleMs(triggerCardSwitchBaseMs, speed);

  static Duration triggerCardSwitchDuration(AnimationSpeed speed) =>
      Duration(milliseconds: triggerCardSwitchMs(speed));

  static int shopRefreshMs(AnimationSpeed speed) =>
      scaleMs(shopRefreshBaseMs, speed);

  static Duration shopRefreshDuration(AnimationSpeed speed) =>
      Duration(milliseconds: shopRefreshMs(speed));

  static int shopPurchaseMs(AnimationSpeed speed) =>
      scaleMs(shopPurchaseBaseMs, speed);

  static Duration shopPurchaseDuration(AnimationSpeed speed) =>
      Duration(milliseconds: shopPurchaseMs(speed));
}
