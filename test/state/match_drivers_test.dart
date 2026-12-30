import 'dart:async';

import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/game_engine.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/round_modifier_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/state/animation_timings.dart';
import 'package:carrotjack/state/local_match_driver.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_driver.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/state/remote_match_driver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeMatchDriverHost implements MatchDriverHost {
  _FakeMatchDriverHost();

  GameState? _state;
  MatchUiMeta _uiMeta = const MatchUiMeta();
  final List<GameState?> emittedStates = [];
  final List<(TriggerEvent, String, bool)> eventFeedbacks = [];
  final List<(TriggerEvent, String)> eventApplyFeedbacks = [];
  int dealFeedbackCalls = 0;
  int uiClickFeedbackCalls = 0;
  int restartLocalMatchCalls = 0;
  int resetUiMetaCalls = 0;

  @override
  AnimationSpeed localAnimationSpeed = AnimationSpeed.normal;

  @override
  bool fastAi = false;

  @override
  GameState? get currentState => _state;

  @override
  void emitState(GameState? state) {
    _state = state;
    emittedStates.add(state);
  }

  @override
  MatchUiMeta get uiMeta => _uiMeta;

  @override
  void updateUiMeta(MatchUiMeta meta) {
    _uiMeta = meta;
  }

  @override
  void resetUiMeta() {
    resetUiMetaCalls++;
    _uiMeta = const MatchUiMeta();
  }

  @override
  void playEventFeedback(
    TriggerEvent event, {
    required String localPlayerId,
    bool playCardDrawSfx = true,
  }) {
    eventFeedbacks.add((event, localPlayerId, playCardDrawSfx));
  }

  @override
  void playEventApplyFeedback(
    TriggerEvent event, {
    required String localPlayerId,
  }) {
    eventApplyFeedbacks.add((event, localPlayerId));
  }

  @override
  void playDealFeedback() {
    dealFeedbackCalls++;
  }

  @override
  void playUiClickFeedback() {
    uiClickFeedbackCalls++;
  }

  @override
  void restartLocalMatch() {
    restartLocalMatchCalls++;
  }
}

TriggerEvent _sampleEvent({
  required String id,
  String playerId = 'p0',
  int seatIndex = 0,
  TriggerTiming timing = TriggerTiming.drawEffect,
  BlessingId? blessingId,
  CardEnchantment? enchantment,
  RoundModifierId? modifierId,
  String? subjectCardId,
  PlayingCard? discardedCard,
  List<String> removedCardIds = const [],
  List<TriggerSeatDelta> seatDeltas = const [],
}) {
  return TriggerEvent(
    id: id,
    playerId: playerId,
    playerName: 'Tester',
    seatIndex: seatIndex,
    timing: timing,
    sourceName: 'Test',
    sourceSubtitle: 'TEST',
    effects: const [],
    blessingId: blessingId,
    enchantment: enchantment,
    modifierId: modifierId,
    subjectCardId: subjectCardId,
    discardedCard: discardedCard,
    removedCardIds: removedCardIds,
    seatDeltas: seatDeltas,
  );
}

Future<void> _pumpMicrotasks([int cycles = 40]) async {
  for (int i = 0; i < cycles; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('MatchAnimationTimings.eventDurationMs', () {
    test('maps every event category to its expected scaled wait duration', () {
      const speed = AnimationSpeed.normal;
      final ultimate = _sampleEvent(
        id: 'u1',
        blessingId: BlessingId.sanWeiMoWang,
      );
      expect(
        MatchAnimationTimings.eventDurationMs(ultimate, speed: speed),
        MatchAnimationTimings.ultimateBannerWaitMsForEvent(ultimate, speed) +
            MatchAnimationTimings.scaleMs(
              MatchAnimationTimings.ultimateApplyHoldBaseMs,
              speed,
            ),
      );

      final breaker = _sampleEvent(
        id: 'u_breaker',
        timing: TriggerTiming.bustPrevention,
        blessingId: BlessingId.baoJun,
      );
      expect(
        MatchAnimationTimings.eventDurationMs(breaker, speed: speed),
        MatchAnimationTimings.ultimateBannerWaitMsForEvent(breaker, speed) +
            MatchAnimationTimings.scaleMs(
              MatchAnimationTimings.ultimateBreakerApplyHoldBaseMs,
              speed,
            ),
      );

      final consumeGold = _sampleEvent(
        id: 'g1',
        subjectCardId: 'c1',
        enchantment: CardEnchantment.gold,
      );
      expect(
        MatchAnimationTimings.eventDurationMs(consumeGold, speed: speed),
        MatchAnimationTimings.consumeFlipWaitMs(speed),
      );

      final consumeKingdom = _sampleEvent(
        id: 'k1',
        subjectCardId: 'c1',
        enchantment: CardEnchantment.kingdom,
        seatDeltas: const [
          TriggerSeatDelta(seatIndex: 0, playerId: 'p0', limitDelta: 3),
        ],
      );
      expect(
        MatchAnimationTimings.eventDurationMs(consumeKingdom, speed: speed),
        MatchAnimationTimings.consumeFlipWaitMs(speed) +
            MatchAnimationTimings.scaleMs(
              MatchAnimationTimings.actionApplyHoldBaseMs,
              speed,
            ),
      );

      final consumeEmber = _sampleEvent(
        id: 'em1',
        subjectCardId: 'c1',
        enchantment: CardEnchantment.ember,
        seatDeltas: const [
          TriggerSeatDelta(seatIndex: 0, playerId: 'p0', limitDelta: -3),
        ],
      );
      expect(MatchAnimationTimings.isTwoPhaseEvent(consumeEmber), isTrue);
      expect(
        MatchAnimationTimings.eventDurationMs(consumeEmber, speed: speed),
        MatchAnimationTimings.consumeFlipWaitMs(speed) +
            MatchAnimationTimings.scaleMs(
              MatchAnimationTimings.actionApplyHoldBaseMs,
              speed,
            ),
      );

      // Post-bust ember outcome event has no subjectCardId -> plays as standard eventHoldMs
      final emberOutcome = _sampleEvent(
        id: 'em_out',
        enchantment: CardEnchantment.ember,
      );
      expect(MatchAnimationTimings.isTwoPhaseEvent(emberOutcome), isFalse);
      expect(
        MatchAnimationTimings.eventDurationMs(emberOutcome, speed: speed),
        MatchAnimationTimings.eventHoldMs(speed),
      );

      final discard = _sampleEvent(
        id: 'd1',
        discardedCard: const PlayingCard(
          id: 'c2',
          suit: CardSuit.heart,
          rank: CardRank.five,
        ),
      );
      expect(
        MatchAnimationTimings.eventDurationMs(discard, speed: speed),
        MatchAnimationTimings.discardWaitMs(speed),
      );

      final destroy = _sampleEvent(
        id: 'rm1',
        removedCardIds: const ['c1', 'c2', 'c3'],
      );
      expect(
        MatchAnimationTimings.eventDurationMs(destroy, speed: speed),
        MatchAnimationTimings.destroyTotalWaitMs(3, speed),
      );

      expect(
        MatchAnimationTimings.eventDurationMs(
          _sampleEvent(id: 'draw', timing: TriggerTiming.cardDraw),
          speed: speed,
        ),
        MatchAnimationTimings.dealFlightWaitMs(speed),
      );
      expect(
        MatchAnimationTimings.eventDurationMs(
          _sampleEvent(id: 'bp', timing: TriggerTiming.bustPrevention),
          speed: speed,
        ),
        MatchAnimationTimings.bustPreventionHoldMs(speed),
      );
      expect(
        MatchAnimationTimings.eventDurationMs(
          _sampleEvent(id: 'b', timing: TriggerTiming.bust),
          speed: speed,
        ),
        MatchAnimationTimings.bustHoldMs(speed),
      );
      expect(
        MatchAnimationTimings.eventDurationMs(
          _sampleEvent(id: 'fx', timing: TriggerTiming.settlement),
          speed: speed,
        ),
        MatchAnimationTimings.eventHoldMs(speed),
      );
    });

    test('roundStartBannerWaitMs scales 1300ms base and keeps +30ms safety margin unscaled', () {
      expect(MatchAnimationTimings.roundStartBannerBaseMs, 1300);
      expect(MatchAnimationTimings.roundStartBannerWaitMarginMs, 30);
      for (final speed in AnimationSpeed.values) {
        expect(
          MatchAnimationTimings.roundStartBannerWaitMs(speed),
          MatchAnimationTimings.scaleMs(1300, speed) + 30,
        );
      }
      expect(
        MatchAnimationTimings.roundStartBannerWaitMs(AnimationSpeed.slow),
        2630,
      );
      expect(
        MatchAnimationTimings.roundStartBannerWaitMs(AnimationSpeed.normal),
        1330,
      );
      expect(
        MatchAnimationTimings.roundStartBannerWaitMs(AnimationSpeed.fast),
        680,
      );
    });

    test('blindSeatReveal two-phase timings match across 0.5x / 1x / 2x with unscaled +30ms margin', () {
      final revealEvent = _sampleEvent(
        id: 'blind_rev',
        playerId: 'ai_1',
        seatIndex: 1,
        timing: TriggerTiming.settlement,
        modifierId: RoundModifierId.blindBoxTable,
      );
      final selfRevealEvent = _sampleEvent(
        id: 'blind_rev_self',
        playerId: 'human',
        seatIndex: 0,
        timing: TriggerTiming.settlement,
        modifierId: RoundModifierId.blindBoxTable,
      );
      final roundStartBlindEvent = _sampleEvent(
        id: 'blind_start',
        timing: TriggerTiming.roundStart,
        modifierId: RoundModifierId.blindBoxTable,
      );

      expect(MatchAnimationTimings.isBlindSeatRevealEvent(revealEvent), isTrue);
      expect(
        MatchAnimationTimings.isBlindSeatRevealEvent(selfRevealEvent),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isBlindSeatRevealEvent(roundStartBlindEvent),
        isFalse,
      );
      expect(MatchAnimationTimings.isBlindSeatRevealEvent(null), isFalse);
      expect(MatchAnimationTimings.isTwoPhaseEvent(revealEvent), isTrue);
      expect(MatchAnimationTimings.isTwoPhaseEvent(selfRevealEvent), isTrue);

      final expected = {
        AnimationSpeed.slow: (animMs: 1070, applyHoldMs: 640, totalMs: 1710),
        AnimationSpeed.normal: (animMs: 550, applyHoldMs: 320, totalMs: 870),
        AnimationSpeed.fast: (animMs: 290, applyHoldMs: 160, totalMs: 450),
      };
      for (final entry in expected.entries) {
        final speed = entry.key;
        final exp = entry.value;
        expect(
          MatchAnimationTimings.blindSeatRevealAnimMs(speed),
          MatchAnimationTimings.scaleMs(520, speed),
        );
        expect(
          MatchAnimationTimings.blindSeatRevealAnimDuration(speed),
          Duration(milliseconds: MatchAnimationTimings.scaleMs(520, speed)),
        );
        expect(MatchAnimationTimings.blindSeatRevealWaitMs(speed), exp.animMs);

        for (final ev in [revealEvent, selfRevealEvent]) {
          final phases = MatchAnimationTimings.eventPhaseTimings(
            ev,
            speed: speed,
          );
          expect(phases.animMs, exp.animMs);
          expect(phases.applyHoldMs, exp.applyHoldMs);
          expect(
            MatchAnimationTimings.eventDurationMs(ev, speed: speed),
            exp.totalMs,
          );
        }
      }
    });
  });

  group('LocalMatchDriver', () {
    test('auto-deals step 1 clockwise, plays deal feedback, and suppresses duplicate draw SFX', () async {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 7);
      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        delay: (_) async {},
      );

      driver.start();
      await _pumpMicrotasks();

      expect(driver.isRemote, isFalse);
      expect(host.uiMeta.localPlayerId, engine.state.humanPlayer.id);
      expect(host.dealFeedbackCalls, greaterThanOrEqualTo(4));
      expect(
        host.eventFeedbacks.every((entry) => entry.$3 == false),
        isTrue,
        reason: 'Local driver already plays deal SFX before AdvanceStepRevealAction',
      );
      expect(engine.state.phase, GamePhase.stepDecision);
      expect(engine.state.stepNumber, 2);
      expect(host.currentState?.activePlaybackEvent, isNull);

      driver.dispose();
    });

    test('ShopReadyAction flushes unfinished AI shops before advancing to next round', () async {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 13);

      // Drive engine directly into Round 1 shop with all AIs still unready.
      while (engine.state.phase == GamePhase.resolvingStep &&
          engine.state.revealDrawQueue.isNotEmpty) {
        engine.dispatch(const AdvanceStepRevealAction());
      }
      for (final p in engine.state.alivePlayers) {
        if (p.stepDecision == StepDecision.none) {
          engine.dispatch(StandAction(playerId: p.id));
        }
      }
      while (engine.state.phase == GamePhase.settlingEffects) {
        engine.dispatch(const AdvanceSettlementStepAction());
      }
      expect(engine.state.phase, GamePhase.roundSettlement);
      engine.dispatch(
        ProceedFromSettlementAction(playerId: engine.state.humanPlayer.id),
      );
      expect(engine.state.phase, GamePhase.shop);
      expect(
        engine.state.alivePlayers.any(
          (p) => p.seatType == SeatType.ai && !(p.shopState?.ready ?? true),
        ),
        isTrue,
      );

      // Hold async delays so background AI shop pump does not run ahead.
      final pendingDelays = <Completer<void>>[];
      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        delay: (_) {
          final c = Completer<void>();
          pendingDelays.add(c);
          return c.future;
        },
      );

      driver.start();
      driver.dispatchAction(
        ShopReadyAction(playerId: engine.state.humanPlayer.id),
      );

      expect(engine.state.roundNumber, 2);
      expect(engine.state.phase, GamePhase.resolvingStep);

      driver.dispose();
      for (final c in pendingDelays) {
        if (!c.isCompleted) c.complete();
      }
    });

    test('dispose stops in-flight pump and quit resets state & meta', () async {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 21);
      final gate = Completer<void>();
      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        delay: (_) => gate.future,
      );

      driver.start();
      await Future<void>.delayed(Duration.zero);
      final emittedBeforeQuit = host.emittedStates.length;

      driver.quit();
      expect(host.currentState, isNull);
      expect(host.resetUiMetaCalls, 1);

      // Resuming the previously suspended delay must NOT emit any further state.
      gate.complete();
      await _pumpMicrotasks(10);
      expect(host.emittedStates.length, emittedBeforeQuit + 1);
      expect(host.currentState, isNull);
    });

    test('requestRematch delegates to host.restartLocalMatch', () {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 5);
      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        delay: (_) async {},
      );

      driver.requestRematch();
      expect(host.restartLocalMatchCalls, 1);
      driver.dispose();
    });

    test('holds before first card deal for round-start banner and skips immediately on tap', () async {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 31);
      final recordedDelays = <Duration>[];
      final bannerGate = Completer<void>();
      var round1BannerBlocked = true;

      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        sessionNonce: 7,
        delay: (d) {
          recordedDelays.add(d);
          if (round1BannerBlocked &&
              d ==
                  MatchAnimationTimings.roundStartBannerWaitDuration(
                    AnimationSpeed.normal,
                  )) {
            round1BannerBlocked = false;
            return bannerGate.future;
          }
          return Future<void>.value();
        },
      );

      driver.start();
      await _pumpMicrotasks(10);

      // Session nonce propagates and first delay is the round-start banner wait;
      // no card has been dealt yet while waiting.
      expect(host.uiMeta.sessionNonce, 7);
      expect(
        recordedDelays.single,
        MatchAnimationTimings.roundStartBannerWaitDuration(
          AnimationSpeed.normal,
        ),
      );
      expect(host.dealFeedbackCalls, 0);
      expect(engine.state.players.every((p) => p.hand.isEmpty), isTrue);

      // User taps banner -> skips wait immediately even while bannerGate is uncompleted!
      driver.skipRoundStartBanner();
      await _pumpMicrotasks();

      expect(bannerGate.isCompleted, isFalse);
      expect(host.dealFeedbackCalls, greaterThanOrEqualTo(4));
      expect(engine.state.phase, GamePhase.stepDecision);
      expect(engine.state.stepNumber, 2);

      // Advance into Round 2 -> banner wait triggers again before Round 2 deal!
      for (final p in engine.state.alivePlayers) {
        if (p.seatType == SeatType.human &&
            p.stepDecision == StepDecision.none) {
          driver.dispatchAction(StandAction(playerId: p.id));
        }
      }
      await _pumpMicrotasks(80);
      expect(engine.state.phase, GamePhase.roundSettlement);

      driver.dispatchAction(
        ProceedFromSettlementAction(playerId: engine.state.humanPlayer.id),
      );
      await _pumpMicrotasks();
      expect(engine.state.phase, GamePhase.shop);

      recordedDelays.clear();
      final round2Gate = Completer<void>();
      var holdRound2 = true;
      // Reuse a second driver starting at shop -> round 2 to verify new-round skip.
      driver.dispose();

      final r2Delays = <Duration>[];
      final driver2 = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        delay: (d) {
          r2Delays.add(d);
          if (holdRound2 &&
              d ==
                  MatchAnimationTimings.roundStartBannerWaitDuration(
                    AnimationSpeed.normal,
                  )) {
            holdRound2 = false;
            return round2Gate.future;
          }
          return Future<void>.value();
        },
      );
      driver2.start();
      driver2.dispatchAction(
        ShopReadyAction(playerId: engine.state.humanPlayer.id),
      );
      await _pumpMicrotasks(10);

      expect(engine.state.roundNumber, 2);
      expect(engine.state.phase, GamePhase.resolvingStep);
      expect(
        r2Delays,
        contains(
          MatchAnimationTimings.roundStartBannerWaitDuration(
            AnimationSpeed.normal,
          ),
        ),
      );
      expect(engine.state.players.every((p) => p.hand.isEmpty), isTrue);

      driver2.skipRoundStartBanner();
      await _pumpMicrotasks();
      expect(engine.state.phase, GamePhase.stepDecision);
      expect(engine.state.roundNumber, 2);

      driver2.dispose();
    });

    test('projects opponent hands, drawPiles, events, and logs through StateProjector during 《盲盒牌桌》 and reveals on settlement', () async {
      final host = _FakeMatchDriverHost();
      final baseEngine = GameEngine(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        seed: 77,
      );
      // Force activeRoundModifier = blindBoxTable right at Round 2 Step 1 deal
      final blindStartState = baseEngine.state.copyWith(
        roundNumber: 2,
        activeRoundModifier: RoundModifierId.blindBoxTable,
      );
      final engine = GameEngine.fromState(blindStartState, seed: 77);
      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: engine.state.humanPlayer.id,
        delay: (_) async {},
      );

      driver.start();
      await _pumpMicrotasks();

      // Now in stepDecision under 《盲盒牌桌》:
      expect(engine.state.phase, GamePhase.stepDecision);
      expect(host.currentState!.isBlindBoxActive, isTrue);

      // Human sees own real hand, while all AI opponents are redacted in UI state!
      final uiHuman = host.currentState!.playerById('human');
      expect(uiHuman.hand.single.isBlindHidden, isFalse);
      for (final ai in host.currentState!.players.where(
        (p) => p.id != 'human',
      )) {
        expect(ai.hand.isNotEmpty, isTrue);
        expect(ai.hand.every((c) => c.isBlindHidden), isTrue);
        expect(ai.drawPile.every((c) => c.isBlindHidden), isTrue);
      }

      // Opponent draw events played during step 1 were redacted!
      final oppDrawFeedbacks = host.eventFeedbacks.where(
        (e) =>
            e.$1.playerId != 'human' && e.$1.timing == TriggerTiming.cardDraw,
      );
      expect(oppDrawFeedbacks, isNotEmpty);
      expect(
        oppDrawFeedbacks.every(
          (e) => e.$1.isBlindCardReveal && e.$1.sourceName == '抽牌（暗牌）',
        ),
        isTrue,
      );

      // Meanwhile authoritative engine still holds real AI hands for AI decisions!
      final authAi1 = engine.state.playerById('ai_1');
      expect(authAi1.hand.single.isBlindHidden, isFalse);

      // Human stands -> round finishes -> enters roundSettlement -> real hands revealed!
      driver.dispatchAction(const StandAction(playerId: 'human'));
      await _pumpMicrotasks(120);

      expect(engine.state.phase, GamePhase.roundSettlement);
      expect(host.currentState!.isBlindBoxActive, isFalse);
      for (final ai in host.currentState!.players.where(
        (p) => p.id != 'human',
      )) {
        expect(ai.hand.every((c) => !c.isBlindHidden), isTrue);
      }

      driver.dispose();
    });

    test('LocalMatchDriver keeps unrevealed opponents masked during settlingEffects and plays two-phase blind reveal per seat', () async {
      final host = _FakeMatchDriverHost();
      const opp1Card = PlayingCard(
        id: 'o1',
        suit: CardSuit.heart,
        rank: CardRank.nine,
      );
      const opp2Card = PlayingCard(
        id: 'o2',
        suit: CardSuit.club,
        rank: CardRank.eight,
      );
      const humanCard = PlayingCard(
        id: 'h1',
        suit: CardSuit.spade,
        rank: CardRank.ten,
      );
      final settlingBlind = GameState(
        config: const GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 1,
        activePointerSeatIndex: 1,
        phase: GamePhase.settlingEffects,
        activeRoundModifier: RoundModifierId.blindBoxTable,
        settleQueue: const [1, 2, 0],
        blindRevealedPlayerIds: const [],
        players: const [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 3,
            permanentDeck: [humanCard],
            hand: [humanCard],
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_1',
            name: '对手一',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [opp1Card],
            hand: [opp1Card],
            stood: true,
            blessings: [],
          ),
          PlayerState(
            id: 'ai_2',
            name: '对手二',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 3,
            permanentDeck: [opp2Card],
            hand: [opp2Card],
            stood: true,
            blessings: [],
          ),
        ],
      );

      final engine = GameEngine.fromState(settlingBlind, seed: 88);
      final gates = <Completer<void>>[];
      final recordedDelays = <Duration>[];
      final driver = LocalMatchDriver(
        host: host,
        engine: engine,
        localPlayerId: 'human',
        delay: (d) {
          recordedDelays.add(d);
          final c = Completer<void>();
          gates.add(c);
          return c.future;
        },
      );

      driver.start();
      await _pumpMicrotasks(5);

      // Before first AdvanceSettlementStepAction fires (waiting pointer turn):
      // BOTH opponents remain hidden in UI state!
      expect(host.currentState!.phase, GamePhase.settlingEffects);
      expect(
        host.currentState!.playerById('ai_1').hand.single.isBlindHidden,
        isTrue,
      );
      expect(
        host.currentState!.playerById('ai_2').hand.single.isBlindHidden,
        isTrue,
      );

      // Finish pointer turn -> ai_1 reveal starts Phase 1 (playbackEffectApplied == false).
      gates.removeAt(0).complete();
      await _pumpMicrotasks(5);

      expect(
        MatchAnimationTimings.isBlindSeatRevealEvent(
          host.currentState!.activePlaybackEvent,
        ),
        isTrue,
      );
      expect(host.currentState!.activePlaybackEvent!.playerId, 'ai_1');
      expect(host.currentState!.playbackEffectApplied, isFalse);
      expect(
        host.currentState!.playerById('ai_1').hand.single.isBlindHidden,
        isFalse,
      );
      expect(
        host.currentState!.playerById('ai_2').hand.single.isBlindHidden,
        isTrue,
      );
      expect(recordedDelays.last, const Duration(milliseconds: 550));

      // Finish Phase 1 (550ms) -> Phase 2 applies real snapshot (9) and holds 320ms.
      gates.removeAt(0).complete();
      await _pumpMicrotasks(5);

      expect(host.currentState!.playbackEffectApplied, isTrue);
      expect(
        host.currentState!.playbackSeatSnapshots['ai_1']?.currentPoints,
        9,
      );
      expect(
        host.currentState!.playerById('ai_2').hand.single.isBlindHidden,
        isTrue,
      );
      expect(recordedDelays.last, const Duration(milliseconds: 320));

      // Drain remaining gates cleanly.
      while (gates.isNotEmpty) {
        gates.removeAt(0).complete();
        await _pumpMicrotasks(5);
      }
      expect(engine.state.phase, GamePhase.roundSettlement);
      driver.dispose();
    });
  });

  group('RemoteMatchDriver', () {
    test(
      'ignores stale seq, plays events with cardDraw SFX, and updates metadata',
      () async {
        final host = _FakeMatchDriverHost();
        final engine = GameEngine(seed: 3);
        final baseState = engine.state.copyWith(phase: GamePhase.stepDecision);
        final dispatched = <GameAction>[];
        final recordedDelays = <Duration>[];
        var rematchCalls = 0;

        final driver = RemoteMatchDriver(
          host: host,
          localPlayerId: 'p1',
          rematchLabel: '返回房间',
          hostRules: const MatchRulesConfig(
            animationSpeed: AnimationSpeed.slow,
          ),
          onDispatchAction: dispatched.add,
          onRematch: () => rematchCalls++,
          onLeave: () {},
          delay: (d) async {
            recordedDelays.add(d);
          },
        );

        driver.start();
        expect(driver.isRemote, isTrue);
        expect(host.uiMeta.localPlayerId, 'p1');
        expect(host.uiMeta.rematchLabel, '返回房间');
        expect(host.uiMeta.animationSpeedOverride, AnimationSpeed.slow);

        final deadline = DateTime(2026, 12, 27, 17, 0, 0);
        const snap = VisualSeatSnapshot(
          currentPoints: 10,
          extraPoints: 2,
          pointLimit: 21,
          busted: false,
        );
        final ev1 = _sampleEvent(
          id: 'e1',
          playerId: 'p1',
          seatIndex: 1,
          timing: TriggerTiming.cardDraw,
          seatDeltas: const [
            TriggerSeatDelta(playerId: 'p1', seatIndex: 1, snapshot: snap),
          ],
        );
        final ev2 = _sampleEvent(
          id: 'e2',
          playerId: 'p1',
          seatIndex: 1,
          timing: TriggerTiming.drawEffect,
        );

        driver.applyMatchUpdate(
          seq: 5,
          authoritativeState: baseState,
          events: [ev1, ev2],
          seatPresence: const {'p1': SeatPresence.online},
          phaseDeadline: deadline,
        );

        // Stale seq < 5 must be dropped completely.
        driver.applyMatchUpdate(
          seq: 4,
          authoritativeState: baseState.copyWith(roundNumber: 99),
          events: const [],
          seatPresence: const {'p1': SeatPresence.offline},
        );

        await _pumpMicrotasks();

        expect(host.uiMeta.phaseDeadline, deadline);
        expect(host.uiMeta.seatPresence['p1'], SeatPresence.online);
        expect(host.eventFeedbacks.length, 2);
        expect(host.eventFeedbacks[0].$1.id, 'e1');
        expect(host.eventFeedbacks[0].$3, isTrue);
        expect(host.eventFeedbacks[1].$1.id, 'e2');
        expect(recordedDelays, [
          Duration(
            milliseconds: MatchAnimationTimings.eventDurationMs(
              ev1,
              speed: AnimationSpeed.slow,
            ),
          ),
          Duration(
            milliseconds: MatchAnimationTimings.eventDurationMs(
              ev2,
              speed: AnimationSpeed.slow,
            ),
          ),
        ]);
        expect(host.currentState?.roundNumber, baseState.roundNumber);
        expect(host.currentState?.activePlaybackEvent, isNull);

        driver.dispatchAction(const DrawCardAction(playerId: 'p1'));
        expect(dispatched.single, isA<DrawCardAction>());

        driver.requestRematch();
        expect(rematchCalls, 1);
        expect(host.uiClickFeedbackCalls, 1);

        driver.dispose();
      },
    );

    test('accelerates to 2x only on >= 10 queued backlog or settlement/shop/matchOver', () async {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 9);
      final stepState = engine.state.copyWith(phase: GamePhase.stepDecision);
      final shopState = engine.state.copyWith(phase: GamePhase.shop);
      final recordedDelays = <Duration>[];

      final driver = RemoteMatchDriver(
        host: host,
        localPlayerId: 'p0',
        hostRules: const MatchRulesConfig(
          animationSpeed: AnimationSpeed.normal,
        ),
        onDispatchAction: (_) {},
        onRematch: () {},
        onLeave: () {},
        delay: (d) async {
          recordedDelays.add(d);
        },
      );
      driver.start();

      // 12 events in stepDecision: first 2 see remainingAfterPop >= 10 (11, 10)
      // -> fast (2x), remaining 10 see remainingAfterPop <= 9 -> normal (1x).
      final burst = List.generate(
        12,
        (i) => _sampleEvent(id: 'b$i', timing: TriggerTiming.drawEffect),
      );
      driver.applyMatchUpdate(
        seq: 1,
        authoritativeState: stepState,
        events: burst,
        seatPresence: const {},
      );
      await _pumpMicrotasks();

      final fastHold = Duration(
        milliseconds: MatchAnimationTimings.eventHoldMs(AnimationSpeed.fast),
      );
      final normalHold = Duration(
        milliseconds: MatchAnimationTimings.eventHoldMs(AnimationSpeed.normal),
      );
      expect(recordedDelays.length, 12);
      expect(recordedDelays[0], fastHold);
      expect(recordedDelays[1], fastHold);
      expect(recordedDelays[2], normalHold);
      expect(recordedDelays.last, normalHold);

      // Phase crossed into shop: even 1 event accelerates to 2x.
      recordedDelays.clear();
      driver.applyMatchUpdate(
        seq: 2,
        authoritativeState: shopState,
        events: [_sampleEvent(id: 's1', timing: TriggerTiming.drawEffect)],
        seatPresence: const {},
      );
      await _pumpMicrotasks();

      expect(recordedDelays, [fastHold]);
      driver.dispose();
    });

    test('quit / detach clears state before calling onLeave and resists re-entrancy', () {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 17);
      var leaveCalls = 0;
      late final RemoteMatchDriver driver;
      driver = RemoteMatchDriver(
        host: host,
        localPlayerId: 'p0',
        onDispatchAction: (_) {},
        onRematch: () {},
        onLeave: () {
          leaveCalls++;
          // State & meta must already be cleared before onLeave runs.
          expect(host.currentState, isNull);
          expect(host.uiMeta.localPlayerId, isNull);
          // Re-entering detach inside onLeave must not recurse.
          driver.detach(invokeLeaveCallback: true);
        },
      );

      driver.start();
      driver.applyMatchUpdate(
        seq: 1,
        authoritativeState: engine.state,
        events: const [],
        seatPresence: const {},
      );
      expect(host.currentState, isNotNull);

      driver.quit();
      expect(leaveCalls, 1);
      expect(host.currentState, isNull);
    });

    test('two-phase playback holds pre-event dial snapshot during animation and applies after animMs', () async {
      final host = _FakeMatchDriverHost();
      final engine = GameEngine(seed: 23);
      final prevState = engine.state.copyWith(
        players: [
          engine.state.players[0].copyWith(
            hand: const [
              PlayingCard(id: 's1', suit: CardSuit.heart, rank: CardRank.seven),
              PlayingCard(id: 's2', suit: CardSuit.spade, rank: CardRank.seven),
              PlayingCard(id: 's3', suit: CardSuit.club, rank: CardRank.seven),
            ],
          ),
          ...engine.state.players.skip(1),
        ],
      );

      final completers = <Completer<void>>[];
      final delays = <Duration>[];
      final driver = RemoteMatchDriver(
        host: host,
        localPlayerId: prevState.players[0].id,
        onDispatchAction: (_) {},
        onRematch: () {},
        onLeave: () {},
        delay: (d) {
          delays.add(d);
          final c = Completer<void>();
          completers.add(c);
          return c.future;
        },
      );
      driver.start();
      driver.applyMatchUpdate(
        seq: 1,
        authoritativeState: prevState,
        events: const [],
        seatPresence: const {},
      );
      host.emittedStates.clear();

      final ultEvent = TriggerEvent(
        id: 'ev_ult_7',
        seatIndex: 0,
        playerId: prevState.players[0].id,
        playerName: prevState.players[0].name,
        timing: TriggerTiming.settlement,
        sourceName: '7的解放',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.qiDeJieFang,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '点数翻倍（21 → 42）',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: prevState.players[0].id,
            scoreBadgeText: '×2',
            snapshot: const VisualSeatSnapshot(
              currentPoints: 42,
              pointLimit: 21,
              extraPoints: 0,
              busted: false,
            ),
          ),
        ],
      );

      driver.applyMatchUpdate(
        seq: 2,
        authoritativeState: prevState.copyWith(
          phase: GamePhase.settlingEffects,
        ),
        events: [ultEvent],
        seatPresence: const {},
      );
      await _pumpMicrotasks(5);

      // Phase 1: animation playing -> pre-event points (21) held, badges suppressed, apply cue not yet fired.
      expect(host.currentState!.activePlaybackEvent?.id, 'ev_ult_7');
      expect(host.currentState!.playbackEffectApplied, isFalse);
      expect(
        host
            .currentState!
            .playbackSeatSnapshots[prevState.players[0].id]
            ?.currentPoints,
        21,
      );
      expect(host.eventFeedbacks.length, 1);
      expect(host.eventApplyFeedbacks, isEmpty);
      expect(
        delays.single.inMilliseconds,
        MatchAnimationTimings.ultimateBannerWaitMsForEvent(
          ultEvent,
          AnimationSpeed.normal,
        ),
      );

      // Complete Phase 1 -> Phase 2 applies post-event snapshot (42), enables badges, fires apply cue!
      completers[0].complete();
      await _pumpMicrotasks(5);

      expect(host.currentState!.activePlaybackEvent?.id, 'ev_ult_7');
      expect(host.currentState!.playbackEffectApplied, isTrue);
      expect(
        host
            .currentState!
            .playbackSeatSnapshots[prevState.players[0].id]
            ?.currentPoints,
        42,
      );
      expect(host.eventApplyFeedbacks.length, 1);
      expect(
        delays[1].inMilliseconds,
        MatchAnimationTimings.scaleMs(
          MatchAnimationTimings.ultimateApplyHoldBaseMs,
          AnimationSpeed.normal,
        ),
      );

      // Complete Phase 2 -> clears playback cleanly.
      completers[1].complete();
      await _pumpMicrotasks(5);
      expect(host.currentState!.activePlaybackEvent, isNull);
      expect(host.currentState!.playbackEffectApplied, isTrue);
      driver.dispose();
    });

    test('RemoteMatchDriver plays blindSeatReveal in two phases (false -> true) with exact scaled delays across speeds', () async {
      for (final speed in AnimationSpeed.values) {
        final host = _FakeMatchDriverHost();
        final engine = GameEngine(seed: 29);
        final prevState = engine.state.copyWith(
          phase: GamePhase.settlingEffects,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          blindRevealedPlayerIds: const [],
        );
        final completers = <Completer<void>>[];
        final delays = <Duration>[];
        final driver = RemoteMatchDriver(
          host: host,
          localPlayerId: prevState.players[0].id,
          hostRules: MatchRulesConfig(animationSpeed: speed),
          onDispatchAction: (_) {},
          onRematch: () {},
          onLeave: () {},
          delay: (d) {
            delays.add(d);
            final c = Completer<void>();
            completers.add(c);
            return c.future;
          },
        );
        driver.start();
        driver.applyMatchUpdate(
          seq: 1,
          authoritativeState: prevState,
          events: const [],
          seatPresence: const {},
        );

        final revealEv = TriggerEvent(
          id: 'ev_blind_${speed.name}',
          seatIndex: 1,
          playerId: prevState.players[1].id,
          playerName: prevState.players[1].name,
          timing: TriggerTiming.settlement,
          sourceName: '盲盒揭晓',
          sourceSubtitle: '异变 · 逐席亮牌',
          modifierId: RoundModifierId.blindBoxTable,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '亮牌基础点数 18 / 上限 21',
            ),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 1,
              playerId: prevState.players[1].id,
              snapshot: const VisualSeatSnapshot(
                currentPoints: 18,
                pointLimit: 21,
                extraPoints: 2,
                busted: false,
              ),
            ),
          ],
        );

        driver.applyMatchUpdate(
          seq: 2,
          authoritativeState: prevState.copyWith(
            blindRevealedPlayerIds: [prevState.players[1].id],
          ),
          events: [revealEv],
          seatPresence: const {},
        );
        await _pumpMicrotasks(5);

        final expectedPhases = MatchAnimationTimings.eventPhaseTimings(
          revealEv,
          speed: speed,
        );
        expect(host.currentState!.activePlaybackEvent?.id, revealEv.id);
        expect(host.currentState!.playbackEffectApplied, isFalse);
        expect(delays.single.inMilliseconds, expectedPhases.animMs);

        completers[0].complete();
        await _pumpMicrotasks(5);

        expect(host.currentState!.playbackEffectApplied, isTrue);
        expect(
          host
              .currentState!
              .playbackSeatSnapshots[prevState.players[1].id]
              ?.currentPoints,
          18,
        );
        expect(
          host
              .currentState!
              .playbackSeatSnapshots[prevState.players[1].id]
              ?.extraPoints,
          2,
        );
        expect(delays[1].inMilliseconds, expectedPhases.applyHoldMs);

        completers[1].complete();
        await _pumpMicrotasks(5);
        expect(host.currentState!.activePlaybackEvent, isNull);
        expect(host.currentState!.playbackEffectApplied, isTrue);
        driver.dispose();
      }
    });
  });

  group('MatchController driver delegation', () {
    test('switches cleanly between local and remote drivers and disposes with ProviderContainer', () {
      final container = ProviderContainer();
      final ctrl = container.read(matchControllerProvider.notifier);

      // Disable sfx & haptics in headless unit test (no Flutter binding needed).
      container.read(appSettingsProvider.notifier).setSfx(false);
      container.read(appSettingsProvider.notifier).setHaptics(false);

      ctrl.startNewMatch();
      expect(ctrl.hasRemoteSession, isFalse);
      expect(container.read(matchControllerProvider), isNotNull);
      final nonce1 = container.read(matchUiMetaProvider).sessionNonce;
      expect(nonce1, 1);
      expect(container.read(matchViewStateProvider)?.sessionNonce, 1);
      ctrl.skipRoundStartBanner();

      // Switching format to points and starting a new match increments sessionNonce
      // and passes MatchFormat.points through to GameEngine.
      container
          .read(appSettingsProvider.notifier)
          .setMatchFormat(MatchFormat.points);
      ctrl.startNewMatch();
      expect(container.read(matchUiMetaProvider).sessionNonce, 2);
      expect(container.read(matchViewStateProvider)?.sessionNonce, 2);
      expect(
        container.read(matchControllerProvider)?.config.matchFormat,
        MatchFormat.points,
      );

      final remoteActions = <GameAction>[];
      var leaveCount = 0;
      ctrl.attachRemoteSession(
        localPlayerId: 'p2',
        onDispatchAction: remoteActions.add,
        onRematch: () {},
        onLeave: () {
          leaveCount++;
          // Mirrors MultiplayerController.leaveAndDisconnect calling detachRemoteSession.
          ctrl.detachRemoteSession();
        },
      );
      expect(ctrl.hasRemoteSession, isTrue);
      expect(ctrl.localPlayerId, 'p2');
      expect(container.read(matchUiMetaProvider).sessionNonce, 3);
      // Remote skipRoundStartBanner is a safe no-op.
      ctrl.skipRoundStartBanner();

      ctrl.draw();
      expect(remoteActions.single, isA<DrawCardAction>());
      expect((remoteActions.single as DrawCardAction).playerId, 'p2');

      ctrl.quitMatch();
      expect(leaveCount, 1);
      expect(ctrl.hasRemoteSession, isFalse);
      expect(container.read(matchControllerProvider), isNull);

      container.dispose();
    });
  });
}
