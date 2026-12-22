/// Playback speed multiplier for match-table animations and event pacing.
///
/// Ambient effects (e.g. `EnchantmentClockScope`), home screen carousel, and
/// button press feedback intentionally ignore this setting.
enum AnimationSpeed {
  slow(0.5, '0.5x', '慢速细看演出'),
  normal(1.0, '1x', '标准节奏'),
  fast(2.0, '2x', '双倍速快节奏');

  const AnimationSpeed(this.multiplier, this.label, this.description);

  final double multiplier;
  final String label;
  final String description;
}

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
  static const int discardWaitMarginMs = 30;
  static const int destroyWaitMarginMs = 30;
  static const int pointerTurnWaitMarginMs = 20;
  static const int winnerSweepWaitMarginMs = 30;

  // Core UI animation base durations at 1x (ms).
  static const int dealFlightBaseMs = 270;
  static const int consumeFlipBaseMs = 960;
  static const int discardCardBaseMs = 520;
  static const int destroyCardBaseMs = 440;
  static const int destroyStepBaseMs = 170;
  static const int pointerTurnBaseMs = 280;
  static const int bustFeedbackBaseMs = 260;
  static const int winnerSweepBaseMs = 560;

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

  /// Scales a 1x duration in milliseconds by [speed].
  static int scaleMs(int baseMs, AnimationSpeed speed) =>
      (baseMs / speed.multiplier).round();

  // --- Core UI animation durations ---
  static int dealFlightAnimMs(AnimationSpeed speed) =>
      scaleMs(dealFlightBaseMs, speed);

  static Duration dealFlightAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: dealFlightAnimMs(speed));

  static int consumeFlipAnimMs(AnimationSpeed speed) =>
      scaleMs(consumeFlipBaseMs, speed);

  static Duration consumeFlipAnimDuration(AnimationSpeed speed) =>
      Duration(milliseconds: consumeFlipAnimMs(speed));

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

  // --- Controller wait durations (UI anim + unscaled safety margin) ---
  static int dealFlightWaitMs(AnimationSpeed speed) =>
      dealFlightAnimMs(speed) + flightWaitMarginMs;

  static Duration dealFlightWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: dealFlightWaitMs(speed));

  static int consumeFlipWaitMs(AnimationSpeed speed) =>
      consumeFlipAnimMs(speed) + consumeFlipWaitMarginMs;

  static Duration consumeFlipWaitDuration(AnimationSpeed speed) =>
      Duration(milliseconds: consumeFlipWaitMs(speed));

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
}
