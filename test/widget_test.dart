import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wushu_brawl/engine/config/game_balance_config.dart';
import 'package:wushu_brawl/engine/models/card_model.dart';
import 'package:wushu_brawl/engine/models/game_state.dart';
import 'package:wushu_brawl/engine/models/player_model.dart';
import 'package:wushu_brawl/engine/models/trigger_event.dart';
import 'package:wushu_brawl/main.dart';
import 'package:wushu_brawl/state/animation_timings.dart';
import 'package:wushu_brawl/state/match_controller.dart';
import 'package:wushu_brawl/ui/screens/match_screen.dart';
import 'package:wushu_brawl/ui/screens/rules_settings_screen.dart';
import 'package:wushu_brawl/ui/theme/endfield_theme.dart';
import 'package:wushu_brawl/ui/widgets/tabletop_board.dart';

class _FixedMatchController extends MatchController {
  _FixedMatchController(this._fixedState);
  final GameState _fixedState;

  @override
  GameState? build() => _fixedState;
}

void main() {
  testWidgets(
      'Step 1 auto-deals clockwise, transitions to Step 2 with bust %, and opens PlayerInfoDialog',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WushuBrawlApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('巫术乱斗'), findsOneWidget);

    // Start a 4-player match -> Step 1 automatically begins clockwise dealing!
    await tester.tap(find.text('开始 4 人对局'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('首轮自动发牌中...'), findsOneWidget);

    // Pump through all 4 clockwise sequential deals (~4 x 780ms)
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 450));
    }

    expect(find.text('1轮  第2回合'), findsOneWidget);
    expect(find.text('抽牌  HIT'), findsOneWidget);
    expect(find.text('停牌 STAND'), findsOneWidget);
    expect(find.text('爆牌概率'), findsOneWidget);
    expect(find.text('不含祝福影响'), findsOneWidget);
    expect(find.text('牌桌成员 // ROSTER'), findsOneWidget);

    // Tap Draw on Step 2 and let clockwise reveal animate
    await tester.tap(find.text('抽牌  HIT'));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 450));
    }

    // Tap an AI row directly in the right roster to open unified PlayerInfoDialog!
    await tester.tap(find.text('塞什卡信使'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('玩家信息 // PLAYER DOSSIER'), findsOneWidget);
    expect(find.text('巫术祝福'), findsOneWidget);
    expect(find.text('牌库'), findsOneWidget);

    await tester.tap(find.text('牌库'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('本轮已抽出'), findsOneWidget);
    expect(find.text('本轮已弃置'), findsOneWidget);

    // Cleanly stop match timers before tearing down widget test
    container.read(matchControllerProvider.notifier).quitMatch();
    await tester.pump(const Duration(milliseconds: 600));
  });

  group('TabletopBoard seat status badge rules', () {
    GameState buildState({
      required GamePhase phase,
      required int stepNumber,
      List<int> revealDrawQueue = const [],
      List<TriggerEvent> lastDispatchEvents = const [],
      TriggerEvent? activePlaybackEvent,
      Map<String, VisualSeatSnapshot> playbackSeatSnapshots = const {},
      List<PlayerState>? players,
    }) {
      return GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: stepNumber,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: phase,
        revealDrawQueue: revealDrawQueue,
        lastDispatchEvents: lastDispatchEvents,
        activePlaybackEvent: activePlaybackEvent,
        playbackSeatSnapshots: playbackSeatSnapshots,
        players: players ??
            [
              const PlayerState(
                id: 'human',
                name: '管理员',
                seatIndex: 0,
                seatType: SeatType.human,
                hp: 10,
                gold: 0,
                permanentDeck: [],
                blessings: [],
              ),
              const PlayerState(
                id: 'ai_1',
                name: '塞什卡信使',
                seatIndex: 1,
                seatType: SeatType.ai,
                hp: 10,
                gold: 0,
                permanentDeck: [],
                blessings: [],
              ),
              const PlayerState(
                id: 'ai_2',
                name: '卡兹戴尔巫师',
                seatIndex: 2,
                seatType: SeatType.ai,
                hp: 10,
                gold: 0,
                permanentDeck: [],
                blessings: [],
              ),
              const PlayerState(
                id: 'ai_3',
                name: '佩丽卡助手',
                seatIndex: 3,
                seatType: SeatType.ai,
                hp: 10,
                gold: 0,
                permanentDeck: [],
                blessings: [],
              ),
            ],
      );
    }

    Future<void> pumpBoard(WidgetTester tester, GameState state) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildEndfieldTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 720,
              height: 360,
              child: TabletopBoard(gameState: state),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('Suppresses stood badge during pending bust snapshot',
        (tester) async {
      final base = buildState(phase: GamePhase.resolvingStep, stepNumber: 2);
      final players = [...base.players];
      players[0] = players[0].copyWith(busted: true, stood: true);
      final state = base.copyWith(
        players: players,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 18,
            pointLimit: 21,
            extraPoints: 0,
            busted: false,
          ),
        },
      );
      await pumpBoard(tester, state);
      expect(find.text('爆牌'), findsNothing);
      expect(find.text('停牌'), findsNothing);
    });

    testWidgets(
        'Suppresses 15-card auto-stand during self draw batch, keeps already-stood reaction badge visible',
        (tester) async {
      final base = buildState(phase: GamePhase.resolvingStep, stepNumber: 3);
      final players = [...base.players];
      // Seat 0 drew its 15th card and auto-stood
      players[0] = players[0].copyWith(stood: true);
      // Seat 1 was already stood and emits a reaction event during Seat 0's draw
      players[1] = players[1].copyWith(stood: true);

      const drawEvent = TriggerEvent(
        id: 'ev_draw_0',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.cardDraw,
        sourceName: '抽牌',
        sourceSubtitle: '',
        effects: [],
      );
      const reactionEvent = TriggerEvent(
        id: 'ev_react_1',
        seatIndex: 1,
        playerId: 'ai_1',
        playerName: '塞什卡信使',
        timing: TriggerTiming.drawEffect,
        sourceName: '反应效果',
        sourceSubtitle: '',
        effects: [],
      );

      final state = base.copyWith(
        players: players,
        lastDispatchEvents: const [drawEvent, reactionEvent],
        activePlaybackEvent: reactionEvent,
      );
      await pumpBoard(tester, state);
      // Only seat 1 (already stood) shows 停牌; seat 0 (self draw batch) is suppressed
      expect(find.text('停牌'), findsOneWidget);
    });

    testWidgets('Step 1 auto-deal hides 抽牌; Step 2+ shows 抽牌 and 已决策',
        (tester) async {
      // Step 1 auto-deal -> no 抽牌
      await pumpBoard(
        tester,
        buildState(
          phase: GamePhase.resolvingStep,
          stepNumber: 1,
          revealDrawQueue: const [0, 1],
        ),
      );
      expect(find.text('抽牌'), findsNothing);

      // Step 2 resolvingStep -> 抽牌 for queued seats
      await pumpBoard(
        tester,
        buildState(
          phase: GamePhase.resolvingStep,
          stepNumber: 2,
          revealDrawQueue: const [0, 2],
        ),
      );
      expect(find.text('抽牌'), findsNWidgets(2));

      // Step 2 stepDecision -> 已决策 for decided players, none for eliminated
      final base = buildState(phase: GamePhase.stepDecision, stepNumber: 2);
      final players = [...base.players];
      players[0] = players[0].copyWith(stepDecision: StepDecision.draw);
      players[1] = players[1].copyWith(stepDecision: StepDecision.stand);
      players[2] = players[2].copyWith(hp: 0, stood: true, busted: true);
      await pumpBoard(tester, base.copyWith(players: players));
      expect(find.text('已决策'), findsNWidgets(2));
      expect(find.text('停牌'), findsNothing);
      expect(find.text('爆牌'), findsNothing);
      expect(find.text('已淘汰'), findsOneWidget); // shown inside center dial

      // Verify shared status style labels for roster & tabletop sync
      expect(seatStatusStyle(SeatStatusKind.bust).label, '爆牌');
      expect(seatStatusStyle(SeatStatusKind.stand).label, '停牌');
      expect(seatStatusStyle(SeatStatusKind.draw).label, '抽牌');
      expect(seatStatusStyle(SeatStatusKind.decided).label, '已决策');
      expect(seatStatusStyle(SeatStatusKind.eliminated).label, '已淘汰');
      expect(seatStatusStyle(SeatStatusKind.none).label, '决策中');
    });
  });

  group('MatchAnimationTimings & AppSettings', () {
    test('enforces unscaled >=20ms safety margin across 0.5x / 1x / 2x', () {
      for (final speed in AnimationSpeed.values) {
        expect(
          MatchAnimationTimings.dealFlightWaitMs(speed),
          greaterThanOrEqualTo(
            MatchAnimationTimings.dealFlightAnimMs(speed) + 20,
          ),
        );
        expect(
          MatchAnimationTimings.consumeFlipWaitMs(speed),
          greaterThanOrEqualTo(
            MatchAnimationTimings.consumeFlipAnimMs(speed) + 20,
          ),
        );
        expect(
          MatchAnimationTimings.pointerTurnWaitMs(speed),
          greaterThanOrEqualTo(
            MatchAnimationTimings.pointerTurnAnimMs(speed) + 20,
          ),
        );
        for (final count in [1, 2, 4]) {
          expect(
            MatchAnimationTimings.destroyTotalWaitMs(count, speed),
            greaterThanOrEqualTo(
              MatchAnimationTimings.destroyTotalAnimMs(count, speed) + 20,
            ),
          );
        }
      }

      // Exact spec contract values (0.5x / 1x / 2x)
      expect(
        MatchAnimationTimings.dealFlightWaitMs(AnimationSpeed.slow),
        570,
      );
      expect(
        MatchAnimationTimings.dealFlightWaitMs(AnimationSpeed.normal),
        300,
      );
      expect(
        MatchAnimationTimings.dealFlightWaitMs(AnimationSpeed.fast),
        165,
      );

      expect(
        MatchAnimationTimings.consumeFlipWaitMs(AnimationSpeed.slow),
        1950,
      );
      expect(
        MatchAnimationTimings.consumeFlipWaitMs(AnimationSpeed.normal),
        990,
      );
      expect(
        MatchAnimationTimings.consumeFlipWaitMs(AnimationSpeed.fast),
        510,
      );

      expect(
        MatchAnimationTimings.pointerTurnWaitMs(AnimationSpeed.slow),
        580,
      );
      expect(
        MatchAnimationTimings.pointerTurnWaitMs(AnimationSpeed.normal),
        300,
      );
      expect(
        MatchAnimationTimings.pointerTurnWaitMs(AnimationSpeed.fast),
        160,
      );

      // Destroy timings for n=2 (card 440 + step 170 = 610 at 1x)
      expect(
        MatchAnimationTimings.destroyTotalAnimMs(2, AnimationSpeed.normal),
        610,
      );
      expect(
        MatchAnimationTimings.destroyTotalWaitMs(2, AnimationSpeed.fast),
        335,
      );
      expect(
        MatchAnimationTimings.destroyTotalWaitMs(2, AnimationSpeed.slow),
        1250,
      );

      // Uniform event holds & settlement beats at 1x
      expect(
        MatchAnimationTimings.settlementEmptyBeatMs(AnimationSpeed.normal),
        240,
      );
      expect(
        MatchAnimationTimings.settlementFinalBeatMs(AnimationSpeed.normal),
        380,
      );
      expect(
        MatchAnimationTimings.bustPreventionHoldMs(AnimationSpeed.normal),
        820,
      );
      expect(
        MatchAnimationTimings.bustHoldMs(AnimationSpeed.normal),
        640,
      );
      expect(
        MatchAnimationTimings.eventHoldMs(AnimationSpeed.normal),
        660,
      );
    });

    test('AppSettings defaults to normal speed and decouples from fastAi', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initial = container.read(appSettingsProvider);
      expect(initial.animationSpeed, AnimationSpeed.normal);
      expect(initial.fastAi, isFalse);

      final notifier = container.read(appSettingsProvider.notifier);
      notifier.setAnimationSpeed(AnimationSpeed.fast);
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.fast,
      );
      expect(container.read(appSettingsProvider).fastAi, isFalse);

      notifier.setFastAi(true);
      expect(container.read(appSettingsProvider).fastAi, isTrue);
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.fast,
      );

      notifier.setAnimationSpeed(AnimationSpeed.slow);
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.slow,
      );
      expect(container.read(appSettingsProvider).fastAi, isTrue);
    });

    testWidgets('RulesSettingsScreen switches animation speed and shows copy',
        (tester) async {
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildEndfieldTheme(),
            home: const RulesSettingsScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('动画速率'), findsOneWidget);
      expect(find.text('0.5x'), findsOneWidget);
      expect(find.text('1x'), findsOneWidget);
      expect(find.text('2x'), findsOneWidget);
      expect(
        find.text('仅缩短 AI 决策与商店思考停顿，不影响动画速率'),
        findsOneWidget,
      );
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.normal,
      );

      await tester.tap(find.text('2x'));
      await tester.pump();
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.fast,
      );

      await tester.tap(find.text('0.5x'));
      await tester.pump();
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.slow,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'MatchScreen propagates animationSpeed to TabletopBoard and trigger card switcher',
        (tester) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const triggerEvent = TriggerEvent(
        id: 'ev_speed_test',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.drawEffect,
        sourceName: '“壮大”',
        sourceSubtitle: '巫术祝福效果触发',
        effects: [],
      );

      final hand = [
        const PlayingCard(
          id: 'h0',
          suit: CardSuit.spade,
          rank: CardRank.seven,
        ),
        const PlayingCard(
          id: 'h1',
          suit: CardSuit.heart,
          rank: CardRank.three,
        ),
      ];

      final fixedState = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 2,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.resolvingStep,
        activePlaybackEvent: triggerEvent,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: hand,
            hand: hand,
            blessings: const [],
          ),
          const PlayerState(
            id: 'ai_1',
            name: '塞什卡信使',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_2',
            name: '卡兹戴尔巫师',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_3',
            name: '佩丽卡助手',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          matchControllerProvider
              .overrideWith(() => _FixedMatchController(fixedState)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildEndfieldTheme(),
            home: const MatchScreen(),
          ),
        ),
      );
      await tester.pump();

      void expectSpeedSynced(AnimationSpeed speed) {
        final board = tester.widget<TabletopBoard>(find.byType(TabletopBoard));
        expect(board.animationSpeed, speed);

        final switcher = tester.widget<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );
        expect(
          switcher.duration,
          MatchAnimationTimings.triggerCardSwitchDuration(speed),
        );

        final positioned = tester.widget<AnimatedPositioned>(
          find.byKey(const ValueKey('pos_human_h0')),
        );
        expect(
          positioned.duration,
          MatchAnimationTimings.handReorderDuration(speed),
        );
      }

      // Default 1x (even if fastAi is toggled on, animationSpeed stays independent)
      expectSpeedSynced(AnimationSpeed.normal);
      container.read(appSettingsProvider.notifier).setFastAi(true);
      await tester.pump();
      expectSpeedSynced(AnimationSpeed.normal);

      // Dynamic switch to 2x
      container
          .read(appSettingsProvider.notifier)
          .setAnimationSpeed(AnimationSpeed.fast);
      await tester.pump();
      expectSpeedSynced(AnimationSpeed.fast);

      // Dynamic switch to 0.5x
      container
          .read(appSettingsProvider.notifier)
          .setAnimationSpeed(AnimationSpeed.slow);
      await tester.pump();
      expectSpeedSynced(AnimationSpeed.slow);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'TabletopBoard didUpdateWidget syncs active destroy timing across 0.5x / 2x',
        (tester) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final hand = [
        const PlayingCard(
          id: 'd0',
          suit: CardSuit.spade,
          rank: CardRank.seven,
        ),
        const PlayingCard(
          id: 'd1',
          suit: CardSuit.heart,
          rank: CardRank.two,
        ),
        const PlayingCard(
          id: 'd2',
          suit: CardSuit.club,
          rank: CardRank.three,
        ),
      ];

      final destroyEvent = TriggerEvent(
        id: 'ev_destroy_sync',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.settlement,
        sourceName: '7的膨胀',
        sourceSubtitle: '结算祝福效果触发',
        removedCardIds: const ['d1', 'd2'],
        effects: const [],
      );

      final state = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.settlingEffects,
        activePlaybackEvent: destroyEvent,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: hand,
            hand: hand,
            blessings: const [],
          ),
          const PlayerState(
            id: 'ai_1',
            name: '塞什卡信使',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_2',
            name: '卡兹戴尔巫师',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_3',
            name: '佩丽卡助手',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 0,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );

      Widget wrapBoard(AnimationSpeed speed) => MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 720,
                height: 360,
                child: TabletopBoard(
                  gameState: state,
                  animationSpeed: speed,
                ),
              ),
            ),
          );

      // Start at 2x (total destroy duration for 2 cards = 220 + 85 = 305ms)
      await tester.pumpWidget(wrapBoard(AnimationSpeed.fast));
      // At 120ms into 2x destroy, first card (0..220ms) is in slashPhase (>=0.36) -> '删' visible
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('删'), findsOneWidget);

      // Dynamically switch active TabletopBoard to 0.5x (total = 880 + 340 = 1220ms)
      await tester.pumpWidget(wrapBoard(AnimationSpeed.slow));
      await tester.pump();
      // Verify widget property updated and key secondary widgets reflect 0.5x duration
      final board = tester.widget<TabletopBoard>(find.byType(TabletopBoard));
      expect(board.animationSpeed, AnimationSpeed.slow);
      final pointerTween = tester.widget<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>).first,
      );
      expect(
        pointerTween.duration,
        MatchAnimationTimings.pointerTurnAnimDuration(AnimationSpeed.slow),
      );
      expect(tester.takeException(), isNull);

      // Fresh mount at 0.5x: at 120ms, first card (0..880ms) has progress ~0.136 < 0.36 -> no '删' yet!
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(wrapBoard(AnimationSpeed.slow));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('删'), findsNothing);
      // Advance to 400ms (progress ~0.45 >= 0.36) -> '删' appears!
      await tester.pump(const Duration(milliseconds: 280));
      expect(find.text('删'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
