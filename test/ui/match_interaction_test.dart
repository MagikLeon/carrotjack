import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:carrotjack/engine/catalog/round_modifier_catalog.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/game_actions.dart';
import 'package:carrotjack/engine/game_engine.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/round_modifier_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/engine/projection/state_projector.dart';
import 'package:carrotjack/main.dart';
import 'package:carrotjack/state/animation_timings.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/ui/screens/codex_screen.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/screens/home_screen.dart';
import 'package:carrotjack/ui/screens/rules_settings_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/enchantment_clock.dart';
import 'package:carrotjack/ui/widgets/interaction_overlay.dart';
import 'package:carrotjack/ui/widgets/pack_loot_overlay.dart';
import 'package:carrotjack/ui/widgets/playing_card_widget.dart';
import 'package:carrotjack/ui/widgets/round_start_banner.dart';
import 'package:carrotjack/ui/widgets/settlement_overlay.dart';
import 'package:carrotjack/ui/widgets/tabletop_board.dart';
import 'package:carrotjack/ui/widgets/ultimate_vfx_overlay.dart';
import 'package:carrotjack/ui/widgets/wushu_icon.dart';

class _FixedMatchController extends MatchController {
  _FixedMatchController(this._fixedState);
  final GameState _fixedState;

  @override
  GameState? build() => _fixedState;
}

class _DecisionSpyController extends MatchController {
  _DecisionSpyController(this._fixedState);
  final GameState _fixedState;
  int drawCalls = 0;
  int standCalls = 0;

  @override
  GameState? build() => _fixedState;

  @override
  void draw() {
    drawCalls++;
  }

  @override
  void stand() {
    standCalls++;
  }
}

class _ShopAnimTestController extends MatchController {
  _ShopAnimTestController(this._initial);
  final GameState _initial;

  @override
  GameState? build() => _initial;

  void pushState(GameState next) => state = next;
}

class _BannerSpyController extends MatchController {
  _BannerSpyController(this._initial);
  final GameState _initial;
  int skipBannerCalls = 0;

  @override
  GameState? build() => _initial;

  void pushState(GameState next) => state = next;

  @override
  void skipRoundStartBanner() {
    skipBannerCalls++;
  }
}

class _EngineBackedShopController extends MatchController {
  _EngineBackedShopController(this._engine);
  final GameEngine _engine;

  @override
  GameState? build() => _engine.state;

  @override
  void buyShopSlot(int slotIndex) {
    state = _engine.dispatch(
      ShopBuySlotAction(playerId: 'human', slotIndex: slotIndex),
    );
  }

  @override
  void refreshShop() {
    state = _engine.dispatch(const ShopRefreshAction(playerId: 'human'));
  }

  @override
  void toggleShopSlotLock(int slotIndex) {
    state = _engine.dispatch(
      ShopToggleLockAction(playerId: 'human', slotIndex: slotIndex),
    );
  }

  @override
  void shopReady() {
    state = _engine.dispatch(const ShopReadyAction(playerId: 'human'));
  }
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
          child: const CarrotJackApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('巫数乱斗：改'), findsOneWidget);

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
    },
  );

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
        players:
            players ??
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

    testWidgets('Suppresses stood badge during pending bust snapshot', (
      tester,
    ) async {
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
      },
    );

    testWidgets('Step 1 auto-deal hides 抽牌; Step 2+ shows 抽牌 and 已决策', (
      tester,
    ) async {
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

      // Verify tabletop status badge uses translucent fill so cards underneath remain legible
      final badgeContainer = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('已决策').first,
              matching: find.byType(Container),
            )
            .first,
      );
      final badgeDecoration = badgeContainer.decoration! as BoxDecoration;
      expect(badgeDecoration.color!.a, closeTo(0.58, 0.01));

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
      expect(MatchAnimationTimings.dealFlightWaitMs(AnimationSpeed.slow), 570);
      expect(
        MatchAnimationTimings.dealFlightWaitMs(AnimationSpeed.normal),
        300,
      );
      expect(MatchAnimationTimings.dealFlightWaitMs(AnimationSpeed.fast), 165);

      expect(
        MatchAnimationTimings.consumeFlipWaitMs(AnimationSpeed.slow),
        1950,
      );
      expect(
        MatchAnimationTimings.consumeFlipWaitMs(AnimationSpeed.normal),
        990,
      );
      expect(MatchAnimationTimings.consumeFlipWaitMs(AnimationSpeed.fast), 510);

      expect(MatchAnimationTimings.pointerTurnWaitMs(AnimationSpeed.slow), 580);
      expect(
        MatchAnimationTimings.pointerTurnWaitMs(AnimationSpeed.normal),
        300,
      );
      expect(MatchAnimationTimings.pointerTurnWaitMs(AnimationSpeed.fast), 160);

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

      // Uniform event holds & settlement beats at 1x (plus bust/sweep timings & 2x safety margin)
      expect(
        MatchAnimationTimings.settlementEmptyBeatMs(AnimationSpeed.normal),
        240,
      );
      expect(
        MatchAnimationTimings.bustFeedbackAnimMs(AnimationSpeed.normal),
        260,
      );
      expect(
        MatchAnimationTimings.winnerSweepAnimMs(AnimationSpeed.normal),
        560,
      );
      expect(
        MatchAnimationTimings.settlementFinalBeatMs(AnimationSpeed.normal),
        590,
      );
      expect(
        MatchAnimationTimings.settlementFinalBeatMs(AnimationSpeed.fast),
        310,
      );
      expect(
        MatchAnimationTimings.bustPreventionHoldMs(AnimationSpeed.normal),
        820,
      );
      expect(MatchAnimationTimings.bustHoldMs(AnimationSpeed.normal), 640);
      expect(MatchAnimationTimings.eventHoldMs(AnimationSpeed.normal), 660);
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

    testWidgets('RulesSettingsScreen switches animation speed and shows copy', (
      tester,
    ) async {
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
      expect(find.text('仅缩短 AI 决策与商店思考停顿，不影响动画速率'), findsOneWidget);
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.normal,
      );

      await tester.ensureVisible(find.text('2x'));
      await tester.pump();
      await tester.tap(find.text('2x'));
      await tester.pump();
      expect(
        container.read(appSettingsProvider).animationSpeed,
        AnimationSpeed.fast,
      );

      await tester.ensureVisible(find.text('0.5x'));
      await tester.pump();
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
            matchControllerProvider.overrideWith(
              () => _FixedMatchController(fixedState),
            ),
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
          final board = tester.widget<TabletopBoard>(
            find.byType(TabletopBoard),
          );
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
      },
    );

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
          const PlayingCard(id: 'd1', suit: CardSuit.heart, rank: CardRank.two),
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
              child: TabletopBoard(gameState: state, animationSpeed: speed),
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
      },
    );

    testWidgets(
      '黄金/王国 drawn cards keep enchanted face during deal flight and turn plain after consume flip',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        for (final enchantment in const [
          CardEnchantment.gold,
          CardEnchantment.kingdom,
        ]) {
          final cardId = 'ench_${enchantment.name}';
          final deckCard = PlayingCard(
            id: cardId,
            suit: CardSuit.heart,
            rank: CardRank.king,
            enchantment: enchantment,
          );
          final strippedHandCard = deckCard.copyWith(clearEnchantment: true);
          // For 王国, place a plain card on top of drawPile to also verify non-top draws (入伍检查).
          final initialDrawPile = enchantment == CardEnchantment.kingdom
              ? [
                  const PlayingCard(
                    id: 'plain_top',
                    suit: CardSuit.club,
                    rank: CardRank.two,
                  ),
                  deckCard,
                ]
              : [deckCard];
          final afterDrawPile = enchantment == CardEnchantment.kingdom
              ? [
                  const PlayingCard(
                    id: 'plain_top',
                    suit: CardSuit.club,
                    rank: CardRank.two,
                  ),
                ]
              : const <PlayingCard>[];

          List<PlayerState> buildPlayers({
            required List<PlayingCard> hand,
            required List<PlayingCard> drawPile,
          }) => [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 0,
              permanentDeck: initialDrawPile,
              drawPile: drawPile,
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
          ];

          final drawEvent = TriggerEvent(
            id: 'ev_draw_${enchantment.name}',
            seatIndex: 0,
            playerId: 'human',
            playerName: '管理员',
            timing: TriggerTiming.cardDraw,
            sourceName: '抽牌 ♥K',
            sourceSubtitle: '新抽手牌',
            effects: const [
              TriggerEffectItem(
                icon: TriggerEffectIcon.scoreUp,
                label: '当前点数 +10',
              ),
            ],
          );
          final consumeEvent = TriggerEvent(
            id: 'ev_consume_${enchantment.name}',
            seatIndex: 0,
            playerId: 'human',
            playerName: '管理员',
            timing: TriggerTiming.drawEffect,
            sourceName: enchantment == CardEnchantment.gold ? '附术·黄金' : '附术·王国',
            sourceSubtitle: '附术效果触发',
            enchantment: enchantment,
            subjectCardId: cardId,
            effects: const [],
          );

          final beforeDraw = GameState(
            config: GameBalanceConfig.standard,
            aiDifficulty: AiDifficulty.normal,
            roundNumber: 1,
            stepNumber: 1,
            startingPlayerIndex: 0,
            activePointerSeatIndex: 0,
            phase: GamePhase.resolvingStep,
            players: buildPlayers(hand: const [], drawPile: initialDrawPile),
          );
          final afterDraw = beforeDraw.copyWith(
            players: buildPlayers(
              hand: [strippedHandCard],
              drawPile: afterDrawPile,
            ),
            lastDispatchEvents: [drawEvent, consumeEvent],
            activePlaybackEvent: drawEvent,
          );
          final duringConsume = afterDraw.copyWith(
            activePlaybackEvent: consumeEvent,
          );

          Widget wrapBoard(GameState s) => MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.25,
              child: Scaffold(
                body: SizedBox(
                  width: 720,
                  height: 360,
                  child: TabletopBoard(gameState: s),
                ),
              ),
            ),
          );

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(wrapBoard(beforeDraw));
          await tester.pump();

          // Dispatch card draw (engine already cleared enchantment on hand card)
          await tester.pumpWidget(wrapBoard(afterDraw));
          // Early flight (rawT < 0.26): card back must show the enchantment back
          await tester.pump(const Duration(milliseconds: 50));
          final earlyFlightCard = tester
              .widgetList<PlayingCardWidget>(find.byType(PlayingCardWidget))
              .firstWhere((w) => w.key == null);
          expect(earlyFlightCard.faceUp, isFalse);
          expect(earlyFlightCard.backEnchantment, enchantment);
          expect(earlyFlightCard.card?.enchantment, enchantment);

          // Mid-flight after flip (rawT >= 0.26): card face must stay enchanted!
          await tester.pump(const Duration(milliseconds: 180));
          final faceUpFlightCard = tester
              .widgetList<PlayingCardWidget>(find.byType(PlayingCardWidget))
              .firstWhere((w) => w.key == null);
          expect(faceUpFlightCard.faceUp, isTrue);
          expect(faceUpFlightCard.card?.enchantment, enchantment);

          // Flight finishes before consume playback starts: hand card stays enchanted
          await tester.pump(const Duration(milliseconds: 300));
          final landedHandCard = tester.widget<PlayingCardWidget>(
            find.byKey(ValueKey('human_$cardId')),
          );
          expect(landedHandCard.card?.enchantment, enchantment);

          // Advance to consume event & complete flip: card turns plain!
          await tester.pumpWidget(wrapBoard(duringConsume));
          await tester.pump(
            Duration(
              milliseconds:
                  MatchAnimationTimings.consumeFlipAnimMs(
                    AnimationSpeed.normal,
                  ) +
                  50,
            ),
          );
          final consumedHandCard = tester.widget<PlayingCardWidget>(
            find.byKey(ValueKey('human_$cardId')),
          );
          expect(consumedHandCard.card?.enchantment, isNull);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      '换血 + 黄金 preserves pre-mutation 8 through draw & consume flip, then morphs 8->7 with -1 badge; multi-card 众魂 morphs with official change glyphs',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const cardId = 'hx_gold_8';
        const originalGold8 = PlayingCard(
          id: cardId,
          suit: CardSuit.heart,
          rank: CardRank.eight,
          enchantment: CardEnchantment.gold,
        );
        const plain8 = PlayingCard(
          id: cardId,
          suit: CardSuit.heart,
          rank: CardRank.eight,
        );
        const mutatedPlain7 = PlayingCard(
          id: cardId,
          suit: CardSuit.heart,
          rank: CardRank.seven,
        );
        const filler = PlayingCard(
          id: 'filler_2',
          suit: CardSuit.club,
          rank: CardRank.two,
        );

        List<PlayerState> makePlayers({
          required List<PlayingCard> hand,
          required List<PlayingCard> drawPile,
        }) => [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [...hand, ...drawPile],
            drawPile: drawPile,
            hand: hand,
            blessings: const [OwnedBlessing(id: BlessingId.huanXue)],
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
        ];

        const drawEvent = TriggerEvent(
          id: 'ev_draw_hx',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.cardDraw,
          sourceName: '抽牌 ♥8',
          sourceSubtitle: '新抽手牌',
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreUp,
              label: '当前点数 +8',
            ),
          ],
        );
        const consumeEvent = TriggerEvent(
          id: 'ev_consume_gold_hx',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '附术·黄金',
          sourceSubtitle: '附术效果触发',
          enchantment: CardEnchantment.gold,
          subjectCardId: cardId,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +5'),
          ],
        );
        const huanXueEvent = TriggerEvent(
          id: 'ev_huanxue_shift',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '换血',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.huanXue,
          cardMutations: [
            CardMutationRecord(before: plain8, after: mutatedPlain7),
          ],
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreDown,
              label: '该牌点数 -1（变为 7）',
            ),
          ],
        );

        final beforeDraw = GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 1,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.resolvingStep,
          players: makePlayers(
            hand: const [],
            drawPile: const [originalGold8, filler],
          ),
        );
        final afterDraw = beforeDraw.copyWith(
          players: makePlayers(
            hand: const [mutatedPlain7],
            drawPile: const [filler],
          ),
          lastDispatchEvents: const [drawEvent, consumeEvent, huanXueEvent],
          activePlaybackEvent: drawEvent,
        );
        final duringConsume = afterDraw.copyWith(
          activePlaybackEvent: consumeEvent,
        );
        final duringHuanXue = afterDraw.copyWith(
          activePlaybackEvent: huanXueEvent,
        );

        Widget wrapBoard(GameState s) => MaterialApp(
          theme: buildEndfieldTheme(),
          home: EnchantmentClockScope(
            pinnedPhase: 0.25,
            child: Scaffold(
              body: SizedBox(
                width: 720,
                height: 360,
                child: TabletopBoard(gameState: s),
              ),
            ),
          ),
        );

        await tester.pumpWidget(wrapBoard(beforeDraw));
        await tester.pump();

        // 1. Deal flight: card flies & lands as original ♥8[黄金] despite engine hand already holding ♥7!
        await tester.pumpWidget(wrapBoard(afterDraw));
        await tester.pump(const Duration(milliseconds: 180));
        final flyingCard = tester
            .widgetList<PlayingCardWidget>(find.byType(PlayingCardWidget))
            .firstWhere((w) => w.key == null);
        expect(flyingCard.card?.rank, CardRank.eight);
        expect(flyingCard.card?.enchantment, CardEnchantment.gold);

        await tester.pump(const Duration(milliseconds: 220));
        final landedBeforeConsume = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('human_$cardId')),
        );
        expect(landedBeforeConsume.card?.rank, CardRank.eight);
        expect(landedBeforeConsume.card?.enchantment, CardEnchantment.gold);

        // 2. 黄金 consume flip: finishes as plain ♥8 (still NOT ♥7 yet!)
        await tester.pumpWidget(wrapBoard(duringConsume));
        await tester.pump(
          Duration(
            milliseconds:
                MatchAnimationTimings.consumeFlipAnimMs(AnimationSpeed.normal) +
                40,
          ),
        );
        final afterConsumeBeforeHx = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('human_$cardId')),
        );
        expect(afterConsumeBeforeHx.card?.rank, CardRank.eight);
        expect(afterConsumeBeforeHx.card?.enchantment, isNull);

        // 3. 换血 morph: mid-morph displays '-1' badge and flips from 8 -> 7, then settles as 7!
        await tester.pumpWidget(wrapBoard(duringHuanXue));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('-1'), findsOneWidget);
        await tester.pump(
          Duration(
            milliseconds: MatchAnimationTimings.cardMorphAnimMs(
              AnimationSpeed.normal,
            ),
          ),
        );
        final afterHuanXue = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('human_$cardId')),
        );
        expect(afterHuanXue.card?.rank, CardRank.seven);
        expect(tester.takeException(), isNull);

        // 4. Multi-card enchantment morph (众魂) uses official ChangeGlyphIcon without overflow
        const cA = PlayingCard(
          id: 'zh_1',
          suit: CardSuit.spade,
          rank: CardRank.five,
        );
        const cB = PlayingCard(
          id: 'zh_2',
          suit: CardSuit.diamond,
          rank: CardRank.six,
        );
        const cAGold = PlayingCard(
          id: 'zh_1',
          suit: CardSuit.spade,
          rank: CardRank.five,
          enchantment: CardEnchantment.gold,
        );
        const cBMulti = PlayingCard(
          id: 'zh_2',
          suit: CardSuit.diamond,
          rank: CardRank.six,
          enchantment: CardEnchantment.multicolor,
        );
        const zhongHunEvent = TriggerEvent(
          id: 'ev_zhonghun_morph',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.settlement,
          sourceName: '众魂',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.zhongHun,
          cardMutations: [
            CardMutationRecord(before: cA, after: cAGold),
            CardMutationRecord(before: cB, after: cBMulti),
          ],
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '为手牌随机赋予附术',
            ),
          ],
        );
        final settleState = beforeDraw.copyWith(
          phase: GamePhase.settlingEffects,
          players: makePlayers(
            hand: const [cAGold, cBMulti],
            drawPile: const [],
          ),
          lastDispatchEvents: const [zhongHunEvent],
          activePlaybackEvent: zhongHunEvent,
        );
        await tester.pumpWidget(wrapBoard(settleState));
        await tester.pump(const Duration(milliseconds: 320));
        expect(find.byType(ChangeGlyphIcon), findsNWidgets(2));
        expect(find.text('黄金'), findsOneWidget);
        expect(find.text('多彩'), findsOneWidget);

        await tester.pump(
          Duration(
            milliseconds: MatchAnimationTimings.cardMorphAnimMs(
              AnimationSpeed.normal,
            ),
          ),
        );
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('human_zh_1')),
              )
              .card
              ?.enchantment,
          CardEnchantment.gold,
        );
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('human_zh_2')),
              )
              .card
              ?.enchantment,
          CardEnchantment.multicolor,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '回溯 card flies into staged hand slot, discards with 回溯 flip animation, and 裁军 plays generic 弃 discard animation',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const baseCard = PlayingCard(
          id: 'h0',
          suit: CardSuit.spade,
          rank: CardRank.five,
        );
        const retroCard = PlayingCard(
          id: 'r1',
          suit: CardSuit.heart,
          rank: CardRank.ten,
          enchantment: CardEnchantment.retrospect,
        );

        List<PlayerState> makePlayers({
          required List<PlayingCard> hand,
          List<PendingInteraction> interactions = const [],
          List<PlayingCard> discarded = const [],
        }) => [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 0,
            permanentDeck: [baseCard, retroCard],
            hand: hand,
            discardedThisRound: discarded,
            pendingInteractions: interactions,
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
        ];

        final beforeRetro = GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 1,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.resolvingStep,
          players: makePlayers(hand: const [baseCard]),
        );

        const retroPreviewEv = TriggerEvent(
          id: 'ev_retro_preview',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.cardDraw,
          sourceName: '抽牌 ♥10',
          sourceSubtitle: '附术·回溯待决',
          enchantment: CardEnchantment.retrospect,
          effects: [],
        );
        final retroInteraction = const PendingInteraction(
          id: 'int_retro',
          kind: PendingInteractionKind.retrospectDiscard,
          title: '附术·回溯',
          subtitle: '是否丢弃？',
          cardCandidates: [retroCard],
        );
        final afterRetroDraw = beforeRetro.copyWith(
          players: makePlayers(
            hand: const [baseCard],
            interactions: [retroInteraction],
          ),
          lastDispatchEvents: const [retroPreviewEv],
          activePlaybackEvent: retroPreviewEv,
        );

        const retroDiscardEv = TriggerEvent(
          id: 'ev_retro_discard',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '附术·回溯',
          sourceSubtitle: '附术效果触发',
          enchantment: CardEnchantment.retrospect,
          discardedCard: retroCard,
          effects: [],
        );
        final duringRetroDiscard = beforeRetro.copyWith(
          players: makePlayers(
            hand: const [baseCard],
            discarded: const [retroCard],
          ),
          lastDispatchEvents: const [retroDiscardEv],
          activePlaybackEvent: retroDiscardEv,
        );

        Widget wrapBoard(GameState s) => MaterialApp(
          theme: buildEndfieldTheme(),
          home: EnchantmentClockScope(
            pinnedPhase: 0.25,
            child: Scaffold(
              body: SizedBox(
                width: 720,
                height: 360,
                child: TabletopBoard(gameState: s),
              ),
            ),
          ),
        );

        await tester.pumpWidget(wrapBoard(beforeRetro));
        await tester.pump();

        // 1. Draw 回溯 card: flies onto tabletop hand slot before decision
        await tester.pumpWidget(wrapBoard(afterRetroDraw));
        await tester.pump(const Duration(milliseconds: 160));
        final flyingRetro = tester
            .widgetList<PlayingCardWidget>(find.byType(PlayingCardWidget))
            .firstWhere((w) => w.key == null);
        expect(flyingRetro.card?.id, 'r1');
        expect(flyingRetro.card?.enchantment, CardEnchantment.retrospect);

        // Flight lands in staged hand slot
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.byKey(const ValueKey('human_r1')), findsOneWidget);

        // 2. Choose discard: 回溯 discard overlay shows '回溯' badge & flips to retrospect back
        await tester.pumpWidget(wrapBoard(duringRetroDiscard));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.text('回溯'), findsOneWidget);
        final discardingRetro = tester
            .widgetList<PlayingCardWidget>(find.byType(PlayingCardWidget))
            .firstWhere((w) => w.key == null);
        expect(discardingRetro.faceUp, isFalse);
        expect(discardingRetro.backEnchantment, CardEnchantment.retrospect);

        // After discard completes, r1 leaves the hand cleanly
        await tester.pump(
          Duration(
            milliseconds:
                MatchAnimationTimings.discardAnimMs(AnimationSpeed.normal) + 50,
          ),
        );
        expect(find.byKey(const ValueKey('human_r1')), findsNothing);
        expect(find.byKey(const ValueKey('human_h0')), findsOneWidget);

        // 3. 裁军 generic discard animation keeps 1st card during draw, then plays '弃' overlay
        const cj1 = PlayingCard(
          id: 'c1',
          suit: CardSuit.spade,
          rank: CardRank.nine,
        );
        const cj2 = PlayingCard(
          id: 'c2',
          suit: CardSuit.heart,
          rank: CardRank.five,
        );
        const cj3 = PlayingCard(
          id: 'c3',
          suit: CardSuit.club,
          rank: CardRank.six,
        );
        const cj4 = PlayingCard(
          id: 'c4',
          suit: CardSuit.diamond,
          rank: CardRank.ten,
        );
        const cjDrawEv = TriggerEvent(
          id: 'ev_cj_draw',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.cardDraw,
          sourceName: '抽牌 ♦10',
          sourceSubtitle: '新抽手牌',
          effects: [],
        );
        const cjDiscardEv = TriggerEvent(
          id: 'ev_cj_discard',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '裁军',
          sourceSubtitle: '附加祝福效果触发',
          discardedCard: cj1,
          discardedHandIndex: 0,
          effects: [],
        );
        final beforeCaiJun = beforeRetro.copyWith(
          roundNumber: 2,
          players: makePlayers(hand: const [cj1, cj2, cj3]),
        );
        final duringCaiJunDraw = beforeCaiJun.copyWith(
          players: makePlayers(
            hand: const [cj2, cj3, cj4],
            discarded: const [cj1],
          ),
          lastDispatchEvents: const [cjDrawEv, cjDiscardEv],
          activePlaybackEvent: cjDrawEv,
        );
        final duringCaiJunDiscard = duringCaiJunDraw.copyWith(
          activePlaybackEvent: cjDiscardEv,
        );

        await tester.pumpWidget(wrapBoard(beforeCaiJun));
        await tester.pump();
        await tester.pumpWidget(wrapBoard(duringCaiJunDraw));
        await tester.pump(const Duration(milliseconds: 160));
        // c1 stays visible while c4 flies in
        expect(find.byKey(const ValueKey('human_c1')), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpWidget(wrapBoard(duringCaiJunDiscard));
        await tester.pump(const Duration(milliseconds: 140));
        expect(find.text('弃'), findsOneWidget);
        expect(find.text('删'), findsNothing);

        await tester.pump(
          Duration(
            milliseconds:
                MatchAnimationTimings.discardAnimMs(AnimationSpeed.normal) + 50,
          ),
        );
        expect(find.byKey(const ValueKey('human_c1')), findsNothing);
        expect(find.byKey(const ValueKey('human_c4')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets(
    'Right rail hides action buttons when !canAct so multi-effect trigger cards are never clipped on 800x360',
    (tester) async {
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const cuYongEvent = TriggerEvent(
        id: 'ev_cuyong_compact',
        seatIndex: 2,
        playerId: 'ai_2',
        playerName: '卡兹戴尔巫师',
        timing: TriggerTiming.settlement,
        sourceName: '簇拥',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.cuYong,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +2',
          ),
          TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +2'),
        ],
      );

      const players = [
        PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 7,
          gold: 5,
          permanentDeck: [],
          blessings: [],
          stood: true,
        ),
        PlayerState(
          id: 'ai_1',
          name: '塞什卡信使',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 5,
          gold: 0,
          permanentDeck: [],
          blessings: [],
          stood: true,
        ),
        PlayerState(
          id: 'ai_2',
          name: '卡兹戴尔巫师',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 8,
          gold: 5,
          permanentDeck: [],
          blessings: [],
          stood: true,
        ),
        PlayerState(
          id: 'ai_3',
          name: '佩丽卡助手',
          seatIndex: 3,
          seatType: SeatType.ai,
          hp: 5,
          gold: 0,
          permanentDeck: [],
          blessings: [],
          busted: true,
        ),
      ];

      const fixedState = GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 4,
        stepNumber: 7,
        startingPlayerIndex: 2,
        activePointerSeatIndex: 2,
        phase: GamePhase.settlingEffects,
        activePlaybackEvent: cuYongEvent,
        players: players,
      );

      final container = ProviderContainer(
        overrides: [
          matchControllerProvider.overrideWith(
            () => _FixedMatchController(fixedState),
          ),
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

      expect(find.text('抽牌  HIT'), findsNothing);
      expect(find.text('停牌 STAND'), findsNothing);
      expect(find.text('爆牌概率'), findsNothing);

      final effect1 = find.text('本轮额外点数 +2');
      final effect2 = find.text('巫术金块 +2');
      expect(effect1, findsOneWidget);
      expect(effect2, findsOneWidget);

      final scrollRect = tester.getRect(find.byType(SingleChildScrollView));
      final effect2Rect = tester.getRect(effect2);
      expect(effect2Rect.bottom, lessThanOrEqualTo(scrollRect.bottom));
      expect(tester.takeException(), isNull);
    },
  );

  group('Bust feedback, winner sector sweep, and MatchOver recap', () {
    testWidgets(
      'TabletopBoard animates bust shake/pulse and winner sector sweep cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const bustEvent = TriggerEvent(
          id: 'ev_bust_human_1',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.bust,
          sourceName: '爆牌',
          sourceSubtitle: '点数超出上限',
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.bust, label: '超出上限 21'),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'human',
              snapshot: VisualSeatSnapshot(
                currentPoints: 25,
                pointLimit: 21,
                extraPoints: 0,
                busted: true,
              ),
            ),
          ],
        );

        final bustState = GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 4,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.resolvingStep,
          activePlaybackEvent: bustEvent,
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 8,
              gold: 5,
              permanentDeck: [],
              blessings: [],
              busted: true,
              stood: true,
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 8,
              gold: 4,
              permanentDeck: [],
              blessings: [],
              stood: true,
            ),
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 8,
              gold: 4,
              permanentDeck: [],
              blessings: [],
              stood: true,
            ),
            PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 8,
              gold: 4,
              permanentDeck: [],
              blessings: [],
              stood: true,
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(body: TabletopBoard(gameState: bustState)),
          ),
        );
        // Advance into mid-shake/pulse frame and then completion
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 260));
        expect(tester.takeException(), isNull);

        // Transition into final settlement beat -> triggers golden sector sweep for seat 1 (best non-busted)
        final sweepState = bustState.copyWith(
          phase: GamePhase.settlingEffects,
          settleQueue: const [],
          clearActivePlaybackEvent: true,
          settledScores: const {
            'human': SettledScoreSnapshot(
              basePoints: 25,
              extraPoints: 0,
              finalPoints: 25,
              triggeredNotes: [],
            ),
            'ai_1': SettledScoreSnapshot(
              basePoints: 21,
              extraPoints: 2,
              finalPoints: 23,
              triggeredNotes: [],
            ),
            'ai_2': SettledScoreSnapshot(
              basePoints: 19,
              extraPoints: 0,
              finalPoints: 19,
              triggeredNotes: [],
            ),
            'ai_3': SettledScoreSnapshot(
              basePoints: 20,
              extraPoints: 0,
              finalPoints: 20,
              triggeredNotes: [],
            ),
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(body: TabletopBoard(gameState: sweepState)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 220));
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 420));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MatchOverOverlay displays recap summary (rounds, best points, blessings, final deck)',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const deck = [
          PlayingCard(
            id: 'd1',
            suit: CardSuit.spade,
            rank: CardRank.ace,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(
            id: 'd2',
            suit: CardSuit.heart,
            rank: CardRank.king,
            enchantment: CardEnchantment.multicolor,
          ),
          PlayingCard(id: 'd3', suit: CardSuit.club, rank: CardRank.seven),
          PlayingCard(id: 'd4', suit: CardSuit.diamond, rank: CardRank.ten),
        ];

        final matchOverState = GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.hard,
          roundNumber: 7,
          stepNumber: 4,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.matchOver,
          winnerId: 'human',
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 4,
              gold: 12,
              bestRoundPoints: 29,
              permanentDeck: deck,
              blessings: [
                OwnedBlessing(id: BlessingId.sanWeiMoWang),
                OwnedBlessing(id: BlessingId.lieWang),
              ],
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 0,
              eliminated: true,
              eliminatedRound: 7,
              gold: 0,
              permanentDeck: [],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 0,
              eliminated: true,
              eliminatedRound: 6,
              gold: 0,
              permanentDeck: [],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 0,
              eliminated: true,
              eliminatedRound: 5,
              gold: 0,
              permanentDeck: [],
              blessings: [],
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(
              () => _FixedMatchController(matchOverState),
            ),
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
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('恭喜吃鸡！'), findsOneWidget);
        expect(find.text('7 轮'), findsOneWidget);
        expect(find.text('29 点'), findsOneWidget);
        expect(find.text('核心祝福 2'), findsOneWidget);
        expect(find.text('三位魔王'), findsOneWidget);
        expect(find.text('列王'), findsOneWidget);
        expect(find.text('最终牌库 · 4 张'), findsOneWidget);
        expect(find.text('附术牌 2 张'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('HomeScreen & RulesSettingsScreen interactions', () {
    testWidgets(
      'HomeScreen rotary hero carousel flips golden card, auto-resets on rotate, and opens card back',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.08,
                child: HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);

        expect(find.text('附术·黄金'), findsOneWidget);
        await tester.tap(find.byKey(const Key('hero_tap_k_gold')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('附术卡背'), findsOneWidget);

        await tester.tap(find.byKey(const Key('hero_next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 460));
        expect(find.text('附术·多彩'), findsOneWidget);

        await tester.tap(find.byKey(const Key('hero_next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byKey(const Key('hero_next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('ENDFIELD 卡背'), findsOneWidget);

        await tester.tap(find.byKey(const Key('hero_tap_back')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 520));
        expect(find.text('点击翻开，随机抽出一张牌。'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RulesSettingsScreen scrolls cleanly on 800x360 and copies GitHub release link to clipboard',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const RulesSettingsScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        final scrollable = find.byType(SingleChildScrollView);
        expect(scrollable, findsOneWidget);
        await tester.drag(scrollable, const Offset(0, -520));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);

        expect(
          find.byKey(const Key('copy_github_repo_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('copy_github_release_button')),
          findsOneWidget,
        );

        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>?;
                copiedText = args?['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.tap(find.byKey(const Key('copy_github_release_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          copiedText,
          'https://github.com/MagikLeon/carrotjack/releases/latest',
        );
        expect(find.textContaining('已复制最新版下载页链接'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('UltimateVfxOverlay & signature ultimate timings', () {
    test('MatchAnimationTimings registers all 8 ultimates with 3-tier durations & busted 集群 guard', () {
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.sanWeiMoWang),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.qiDeJieFang),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.moWeiZhiJin),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.jiQun),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.tongHua),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.baoJun),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.qiDeWanGe),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.mingJie),
        isTrue,
      );
      expect(
        MatchAnimationTimings.isUltimateBlessing(BlessingId.lieWang),
        isFalse,
      );
      expect(MatchAnimationTimings.isUltimateBlessing(null), isFalse);

      final goldCapEv = UltimateVfxOverlay.previewEventFor(
        BlessingId.moWeiZhiJin,
      )!;
      final clusterEv = UltimateVfxOverlay.previewEventFor(BlessingId.jiQun)!;
      final assimilationEv = UltimateVfxOverlay.previewEventFor(
        BlessingId.tongHua,
      )!;
      final tyrantEv = UltimateVfxOverlay.previewEventFor(BlessingId.baoJun)!;
      final elegyEv = UltimateVfxOverlay.previewEventFor(BlessingId.qiDeWanGe)!;
      final knotEv = UltimateVfxOverlay.previewEventFor(BlessingId.mingJie)!;
      const bustedClusterEv = TriggerEvent(
        id: 'ev_busted_cluster',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.settlement,
        sourceName: '“集群”',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.jiQun,
        effects: [
          TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +4'),
        ],
      );

      expect(
        MatchAnimationTimings.ultimateBannerBaseMsForEvent(goldCapEv),
        MatchAnimationTimings.ultimateBannerBaseMs,
      );
      expect(
        MatchAnimationTimings.ultimateBannerBaseMsForEvent(clusterEv),
        MatchAnimationTimings.ultimateQuickBannerBaseMs,
      );
      expect(
        MatchAnimationTimings.ultimateBannerBaseMsForEvent(assimilationEv),
        MatchAnimationTimings.ultimateQuickBannerBaseMs,
      );
      expect(
        MatchAnimationTimings.ultimateBannerBaseMsForEvent(tyrantEv),
        MatchAnimationTimings.ultimateBreakerBannerBaseMs,
      );
      expect(
        MatchAnimationTimings.ultimateBannerBaseMsForEvent(elegyEv),
        MatchAnimationTimings.ultimateBreakerBannerBaseMs,
      );
      expect(
        MatchAnimationTimings.ultimateBannerBaseMsForEvent(knotEv),
        MatchAnimationTimings.ultimateBreakerBannerBaseMs,
      );
      expect(MatchAnimationTimings.isUltimateEvent(bustedClusterEv), isFalse);

      expect(
        MatchAnimationTimings.ultimateBannerWaitMsForEvent(
          clusterEv,
          AnimationSpeed.fast,
        ),
        MatchAnimationTimings.ultimateBannerAnimMsForEvent(
              clusterEv,
              AnimationSpeed.fast,
            ) +
            MatchAnimationTimings.ultimateWaitMarginMs,
      );
    });

    testWidgets(
      'renders 末位之金, 集群, and 同化 banners cleanly and skips busted gold-only 集群',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: UltimateVfxOverlay.previewEventFor(
                    BlessingId.moWeiZhiJin,
                  ),
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('末位之金'), findsOneWidget);
        expect(find.text('LIMIT 15/15 // GOLD'), findsOneWidget);
        expect(find.text('15/15'), findsOneWidget);
        expect(find.text('+10'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: UltimateVfxOverlay.previewEventFor(BlessingId.jiQun),
                  resolvedSuit: CardSuit.heart,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('“集群”'), findsOneWidget);
        expect(find.text('CLUSTER // HEART'), findsOneWidget);
        expect(find.byType(ChangeGlyphIcon), findsNWidgets(3));
        expect(find.text('+6'), findsOneWidget);
        expect(find.text('+4'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: UltimateVfxOverlay.previewEventFor(BlessingId.tongHua),
                  resolvedSuit: CardSuit.spade,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('“同化”'), findsOneWidget);
        expect(find.text('ASSIMILATE // SPADE'), findsOneWidget);
        expect(find.byType(ChangeGlyphIcon), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(find.text('+8'), findsOneWidget);
        expect(tester.takeException(), isNull);

        const bustedCluster = TriggerEvent(
          id: 'ev_busted_cluster_ui',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.settlement,
          sourceName: '“集群”',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.jiQun,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +4'),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: bustedCluster,
                  resolvedSuit: CardSuit.heart,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('“集群”'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders 三位魔王 & 7的解放 banners cleanly on compact 800x360 and ignores non-ultimate events',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const crownEvent = TriggerEvent(
          id: 'ev_ult_crown',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.settlement,
          sourceName: '三位魔王',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.sanWeiMoWang,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '当前点数变为 66',
            ),
            TriggerEffectItem(icon: TriggerEffectIcon.hp, label: '恢复 2 萝卜点'),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: crownEvent,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('三位魔王'), findsOneWidget);
        expect(find.text('OVERRIDE // 066'), findsOneWidget);
        expect(find.text('66'), findsOneWidget);
        expect(find.text('+2'), findsOneWidget);
        expect(tester.takeException(), isNull);

        const liberationEvent = TriggerEvent(
          id: 'ev_ult_liberation',
          seatIndex: 2,
          playerId: 'ai_2',
          playerName: '卡兹戴尔巫师',
          timing: TriggerTiming.settlement,
          sourceName: '7的解放',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.qiDeJieFang,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '点数翻倍（21 → 42）',
            ),
            TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +3'),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: liberationEvent,
                  animationSpeed: AnimationSpeed.fast,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('7的解放'), findsOneWidget);
        expect(find.text('SYNC 21 // ×2'), findsOneWidget);
        expect(find.text('42'), findsOneWidget);
        expect(find.text('+3'), findsOneWidget);
        expect(find.text('卡兹戴尔巫师'), findsOneWidget);
        expect(tester.takeException(), isNull);

        const regularEvent = TriggerEvent(
          id: 'ev_regular_liewang',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '列王',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.lieWang,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '本轮点数上限 +3',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: regularEvent,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('三位魔王'), findsNothing);
        expect(find.text('7的解放'), findsNothing);
        expect(find.text('列王'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders 暴君, 7的挽歌, and 命结 breaker banners cleanly with dynamic overflow readout',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: UltimateVfxOverlay.previewEventFor(BlessingId.baoJun),
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('暴君'), findsOneWidget);
        expect(find.text('BREAKER // +10'), findsOneWidget);
        expect(find.text('超限 ≥9'), findsOneWidget);
        expect(find.text('+10'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: UltimateVfxOverlay.previewEventFor(
                    BlessingId.qiDeWanGe,
                  ),
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('7的挽歌'), findsOneWidget);
        expect(find.text('BREAKER // 21'), findsOneWidget);
        expect(find.text('21'), findsOneWidget);
        expect(find.text('牌库变7'), findsOneWidget);
        expect(find.byType(ChangeGlyphIcon), findsOneWidget);
        expect(tester.takeException(), isNull);

        const knotCustomOverflow = TriggerEvent(
          id: 'ev_knot_custom_7',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.bustPrevention,
          sourceName: '命结',
          sourceSubtitle: '附加祝福效果触发',
          blessingId: BlessingId.mingJie,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '阻止爆牌，当前点数转为 7',
            ),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'human',
              scoreBadgeText: '→7',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: SizedBox(
                width: 600,
                height: 320,
                child: UltimateVfxOverlay(
                  event: knotCustomOverflow,
                  pinnedProgress: 0.65,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('命结'), findsOneWidget);
        expect(find.text('BREAKER // KNOT'), findsOneWidget);
        expect(find.text('→7'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CodexScreen shows 动效 badge and previews 三位魔王 & 7的解放 ultimate banners cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const CodexScreen(),
            ),
          ),
        );
        await tester.pump();

        // Non-ultimate blessing (众魂) should not show the ultimate preview button
        await tester.tap(find.text('众魂'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsNothing,
        );
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // Search for 三位魔王, verify 动效 badge & preview playback
        await tester.enterText(find.byType(TextField), '三位魔王');
        await tester.pump();
        expect(find.text('动效'), findsOneWidget);

        await tester.tap(find.text('三位魔王').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('codex_preview_ultimate_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 850));
        expect(find.text('OVERRIDE // 066'), findsOneWidget);
        expect(find.text('图鉴预览'), findsOneWidget);

        // Finishes and clears cleanly after 1x duration (~1380ms)
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        expect(find.text('OVERRIDE // 066'), findsNothing);

        // Search for 7的解放 and verify its preview plays and clears
        await tester.enterText(find.byType(TextField), '7的解放');
        await tester.pump();
        await tester.tap(find.text('7的解放').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(
          find.byKey(const Key('codex_preview_ultimate_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('SYNC 21 // ×2'), findsOneWidget);
        expect(find.text('42'), findsOneWidget);

        // Tapping another card during preview dismisses the preview instead of opening a dialog on top
        await tester.tap(
          find.byKey(const Key('codex_preview_dismiss_barrier')),
        );
        await tester.pump();
        expect(find.text('SYNC 21 // ×2'), findsNothing);
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TabletopBoard hides dial delta badges while playbackEffectApplied is false and reveals them once applied',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const ev = TriggerEvent(
          id: 'ev_two_phase_dial',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.settlement,
          sourceName: '7的解放',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.qiDeJieFang,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '点数翻倍（21 → 42）',
            ),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'human',
              scoreBadgeText: '×2',
              snapshot: VisualSeatSnapshot(
                currentPoints: 42,
                pointLimit: 27,
                extraPoints: 0,
                busted: false,
              ),
            ),
          ],
        );

        GameState buildBoardState({required bool applied}) => GameState(
          config: GameBalanceConfig.standard,
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 4,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          activePlaybackEvent: ev,
          playbackEffectApplied: applied,
          playbackSeatSnapshots: {
            'human': VisualSeatSnapshot(
              currentPoints: applied ? 42 : 21,
              pointLimit: 27,
              extraPoints: 0,
              busted: false,
            ),
          },
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 8,
              gold: 10,
              hand: [
                PlayingCard(
                  id: 'c1',
                  suit: CardSuit.heart,
                  rank: CardRank.seven,
                ),
                PlayingCard(
                  id: 'c2',
                  suit: CardSuit.spade,
                  rank: CardRank.seven,
                ),
                PlayingCard(
                  id: 'c3',
                  suit: CardSuit.club,
                  rank: CardRank.seven,
                ),
              ],
              permanentDeck: [],
              drawPile: [],
              blessings: [OwnedBlessing(id: BlessingId.qiDeJieFang)],
            ),
            PlayerState(
              id: 'ai_1',
              name: 'AI 1',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 8,
              gold: 10,
              hand: [],
              permanentDeck: [],
              drawPile: [],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_2',
              name: 'AI 2',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 8,
              gold: 10,
              hand: [],
              permanentDeck: [],
              drawPile: [],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_3',
              name: 'AI 3',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 8,
              gold: 10,
              hand: [],
              permanentDeck: [],
              drawPile: [],
              blessings: [],
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: TabletopBoard(gameState: buildBoardState(applied: false)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('21'), findsWidgets);
        expect(find.text('42'), findsNothing);
        expect(find.text('×2'), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: TabletopBoard(gameState: buildBoardState(applied: true)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 260));
        expect(find.text('42'), findsWidgets);
        expect(find.text('21'), findsNothing);
        expect(find.text('×2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Witch Shop animations & enlarged pack cards', () {
    GameState buildShopState({
      required List<ShopSlot> slots,
      int refreshesDone = 0,
      int gold = 14,
      List<OwnedBlessing> blessings = const [],
      bool discountActive = true,
    }) {
      const dummyDeck = [
        PlayingCard(id: 'c1', suit: CardSuit.heart, rank: CardRank.seven),
        PlayingCard(id: 'c2', suit: CardSuit.spade, rank: CardRank.ace),
      ];
      return GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 1,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.shop,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: gold,
            permanentDeck: dummyDeck,
            blessings: blessings,
            shopState: ShopState(
              slots: slots,
              blessingDiscountActive: discountActive,
              refreshesDone: refreshesDone,
              ready: false,
            ),
          ),
          for (int i = 1; i < 4; i++)
            PlayerState(
              id: 'ai_$i',
              name: 'AI $i',
              seatIndex: i,
              seatType: SeatType.ai,
              hp: 10,
              gold: 3,
              permanentDeck: dummyDeck,
              blessings: const [],
            ),
        ],
      );
    }

    testWidgets(
      'enlarges pack & change artwork without overflow on 800x360 and plays refresh & purchase transitions cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const initialSlots = [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            locked: true,
            blessingId: BlessingId.baoJun,
          ),
          ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            blessingId: BlessingId.jiDan,
          ),
          ShopSlot(
            slotIndex: 2,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.mingJie,
            isExtraBlessing: true,
          ),
          ShopSlot(
            slotIndex: 3,
            kind: ShopItemKind.cardPack,
            basePrice: 1,
            purchased: false,
            cardPackType: CardPackType.face,
          ),
          ShopSlot(
            slotIndex: 4,
            kind: ShopItemKind.changePack,
            basePrice: 2,
            purchased: false,
            changePackType: ChangePackType.random,
          ),
        ];

        final ctrl = _ShopAnimTestController(
          buildShopState(slots: initialSlots),
        );
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Verify both pack & change artworks render cleanly alongside single-line titles.
        final packIcons = tester.widgetList<PackIconWidget>(
          find.byType(PackIconWidget),
        );
        expect(packIcons.length, 2);
        for (final icon in packIcons) {
          expect(icon.size, greaterThanOrEqualTo(38));
        }

        // 1. Trigger 1st refresh (slot 0 stays locked; slots 1..4 refresh with shutter sweep).
        const refreshedSlots = [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            locked: true,
            blessingId: BlessingId.baoJun,
          ),
          ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            blessingId: BlessingId.heiSeYouMo,
          ),
          ShopSlot(
            slotIndex: 2,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.shuZhiPengZhang,
            isExtraBlessing: true,
          ),
          ShopSlot(
            slotIndex: 3,
            kind: ShopItemKind.cardPack,
            basePrice: 1,
            purchased: false,
            cardPackType: CardPackType.small,
          ),
          ShopSlot(
            slotIndex: 4,
            kind: ShopItemKind.changePack,
            basePrice: 2,
            purchased: false,
            changePackType: ChangePackType.suit,
          ),
        ];
        ctrl.pushState(buildShopState(slots: refreshedSlots, refreshesDone: 1));
        await tester.pump();
        // Mid-sweep: old item still visible before swap threshold on unlocked slot 1.
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.text('忌惮'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // After refresh finishes: new items visible, locked slot 0 preserved.
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('暴君'), findsOneWidget);
        expect(find.text('黑色幽默'), findsOneWidget);
        expect(find.text('小牌牌包'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2. Trigger 2nd consecutive refresh and verify shutter animation STILL triggers!
        const refreshedSlots2 = [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            locked: true,
            blessingId: BlessingId.baoJun,
          ),
          ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            blessingId: BlessingId.zhongHun,
          ),
          ShopSlot(
            slotIndex: 2,
            kind: ShopItemKind.blessing,
            basePrice: 10,
            purchased: false,
            blessingId: BlessingId.mingJie,
            isExtraBlessing: true,
          ),
          ShopSlot(
            slotIndex: 3,
            kind: ShopItemKind.cardPack,
            basePrice: 1,
            purchased: false,
            cardPackType: CardPackType.large,
          ),
          ShopSlot(
            slotIndex: 4,
            kind: ShopItemKind.changePack,
            basePrice: 2,
            purchased: false,
            changePackType: ChangePackType.enchantment,
          ),
        ];
        ctrl.pushState(
          buildShopState(slots: refreshedSlots2, refreshesDone: 2),
        );
        await tester.pump();
        // Must still show previous item ('黑色幽默') early in the 2nd refresh sweep!
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.text('黑色幽默'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('众魂'), findsOneWidget);
        expect(find.text('大牌牌包'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. Trigger purchase of slot 1 (blessing): fades cleanly into recessed sold-out tray.
        final afterBuySlots = [
          refreshedSlots2[0],
          refreshedSlots2[1].copyWith(purchased: true),
          refreshedSlots2[2],
          refreshedSlots2[3],
          refreshedSlots2[4],
        ];
        ctrl.pushState(
          buildShopState(
            slots: afterBuySlots,
            refreshesDone: 2,
            gold: 11,
            discountActive: false,
            blessings: const [OwnedBlessing(id: BlessingId.zhongHun)],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('已购买'), findsOneWidget);
        expect(find.text('SOLD'), findsOneWidget);
        // Grayscaled underlay keeps original purchased card visible behind the stamp.
        expect(find.text('众魂'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Decision rail separation & high-risk visual cues', () {
    GameState buildDecisionState({
      required List<PlayingCard> hand,
      required List<PlayingCard> drawPile,
    }) {
      return GameState(
        config: GameBalanceConfig.standard,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 6,
        stepNumber: 4,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 9,
            gold: 1,
            permanentDeck: [...hand, ...drawPile],
            drawPile: drawPile,
            hand: hand,
            blessings: const [],
          ),
          const PlayerState(
            id: 'ai_1',
            name: '塞什卡信使',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 5,
            gold: 2,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_2',
            name: '卡兹戴尔巫师',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 5,
            gold: 2,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_3',
            name: '佩丽卡助手',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 5,
            gold: 2,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );
    }

    testWidgets(
      'Places STAND above coupled [Bust% + HIT] with clear separation and keeps 100% HIT single-tap',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const hand21 = [
          PlayingCard(id: 'h1', suit: CardSuit.spade, rank: CardRank.seven),
          PlayingCard(id: 'h2', suit: CardSuit.club, rank: CardRank.seven),
          PlayingCard(id: 'h3', suit: CardSuit.diamond, rank: CardRank.seven),
        ];
        const drawPile = [
          PlayingCard(id: 'd1', suit: CardSuit.heart, rank: CardRank.seven),
          PlayingCard(id: 'd2', suit: CardSuit.spade, rank: CardRank.five),
        ];

        final spy = _DecisionSpyController(
          buildDecisionState(hand: hand21, drawPile: drawPile),
        );
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => spy)],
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
        expect(tester.takeException(), isNull);

        final standFinder = find.byKey(const ValueKey('match_stand_button'));
        final bustFinder = find.byKey(const ValueKey('match_bust_banner'));
        final hitFinder = find.byKey(const ValueKey('match_hit_button'));
        expect(standFinder, findsOneWidget);
        expect(bustFinder, findsOneWidget);
        expect(hitFinder, findsOneWidget);
        expect(find.text('100%'), findsOneWidget);

        final standRect = tester.getRect(standFinder);
        final bustRect = tester.getRect(bustFinder);
        final hitRect = tester.getRect(hitFinder);

        // STAND sits cleanly above bust banner; bust banner couples directly onto HIT.
        expect(standRect.bottom, lessThan(bustRect.top));
        expect((hitRect.top - bustRect.bottom).abs(), lessThanOrEqualTo(0.5));
        // Physical distance between STAND and HIT is separated by gap + bust banner.
        expect(hitRect.top - standRect.bottom, greaterThanOrEqualTo(40.0));
        // Primary HIT button has taller body weight than compact STAND lock.
        expect(hitRect.height, greaterThan(standRect.height));

        // 100% bust risk renders flanking hazard stripes inside HIT button without overlap.
        expect(
          find.descendant(
            of: hitFinder,
            matching: find.byType(YhDiagonalStripes),
          ),
          findsNWidgets(2),
        );

        // Option A: single tap triggers draw/stand immediately even at 100% bust risk.
        await tester.tap(hitFinder);
        await tester.pump();
        expect(spy.drawCalls, 1);

        await tester.tap(standFinder);
        await tester.pump();
        expect(spy.standCalls, 1);
      },
    );
  });

  group('Points format UI & RoundStartBanner', () {
    const pointsConfig = GameBalanceConfig(matchFormat: MatchFormat.points);
    const dummyDeck = [
      PlayingCard(id: 'pd1', suit: CardSuit.heart, rank: CardRank.seven),
      PlayingCard(id: 'pd2', suit: CardSuit.spade, rank: CardRank.ace),
    ];

    GameState buildPointsState({
      int roundNumber = 1,
      int stepNumber = 1,
      GamePhase phase = GamePhase.resolvingStep,
      List<int> carrotPoints = const [0, 0, 0, 0],
      List<PlayingCard> humanHand = const [],
      ShopState? humanShop,
      RoundSettlementRecord? lastSettlement,
    }) {
      return GameState(
        config: pointsConfig,
        aiDifficulty: AiDifficulty.normal,
        roundNumber: roundNumber,
        stepNumber: stepNumber,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: phase,
        lastSettlement: lastSettlement,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            carrotPoints: carrotPoints[0],
            gold: 6,
            permanentDeck: dummyDeck,
            drawPile: dummyDeck,
            hand: humanHand,
            blessings: const [],
            shopState: humanShop,
          ),
          PlayerState(
            id: 'ai_1',
            name: '塞什卡信使',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            carrotPoints: carrotPoints[1],
            gold: 4,
            permanentDeck: dummyDeck,
            drawPile: dummyDeck,
            blessings: const [],
          ),
          PlayerState(
            id: 'ai_2',
            name: '卡兹戴尔巫师',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            carrotPoints: carrotPoints[2],
            gold: 3,
            permanentDeck: dummyDeck,
            drawPile: dummyDeck,
            blessings: const [],
          ),
          PlayerState(
            id: 'ai_3',
            name: '佩丽卡助手',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            carrotPoints: carrotPoints[3],
            gold: 2,
            permanentDeck: dummyDeck,
            drawPile: dummyDeck,
            blessings: const [],
          ),
        ],
      );
    }

    testWidgets(
      'RoundStartBanner renders survival, points R1-R6, points R7-R8 copy and triggers tap dismiss',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        int dismissed = 0;

        // 1. Survival mode R2
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: Center(
                child: RoundStartBanner(
                  roundNumber: 2,
                  config: GameBalanceConfig.standard,
                  pinnedProgress: 0.5,
                  onTapDismiss: () => dismissed++,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('第 2 轮'), findsOneWidget);
        expect(find.text('本轮失败惩罚 -2'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('round_start_banner_tap')));
        await tester.pump();
        expect(dismissed, 1);

        // 2. Points mode R3 (regular)
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: Center(
                child: RoundStartBanner(
                  roundNumber: 3,
                  config: pointsConfig,
                  pinnedProgress: 0.5,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('第 3 / 8 轮'), findsOneWidget);
        expect(find.text('名次积分 +4 / +2 / +1 / 0'), findsOneWidget);
        expect(find.byType(CarrotPointIcon), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. Points mode R7 (final double sprint)
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: Center(
                child: RoundStartBanner(
                  roundNumber: 7,
                  config: pointsConfig,
                  pinnedProgress: 0.5,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('第 7 / 8 轮'), findsOneWidget);
        expect(find.text('决胜轮 · 名次积分 ×2'), findsOneWidget);
        expect(find.text('+8 / +4 / +2 / 0'), findsOneWidget);
        expect(find.byType(YhDiagonalStripes), findsAtLeastNWidgets(2));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MatchScreen banner tap-skip, anti-reentry from settings, new round & rematch nonce, and no pop on reconnect',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final ctrl = _BannerSpyController(
          buildPointsState(
            roundNumber: 1,
            stepNumber: 1,
            phase: GamePhase.resolvingStep,
          ),
        );
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // Fresh R1 shows RoundStartBanner strictly centered over TabletopBoard (not full screen)
        expect(find.byType(RoundStartBanner), findsOneWidget);
        expect(
          find.byKey(const ValueKey('round_start_banner_shell_regular')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(RoundStartBanner),
            matching: find.text('第 1 / 8 轮'),
          ),
          findsOneWidget,
        );
        final tabletopRect = tester.getRect(find.byType(TabletopBoard));
        final bannerRect = tester.getRect(find.byType(RoundStartBanner));
        expect(
          (bannerRect.center.dx - tabletopRect.center.dx).abs(),
          lessThan(1.0),
        );
        expect(bannerRect.left, greaterThanOrEqualTo(tabletopRect.left));
        expect(bannerRect.right, lessThanOrEqualTo(tabletopRect.right));

        // R1 all-zero scores: Roster displays muted #- across all 4 seats (never 4x #1)
        expect(find.text('#-'), findsNWidgets(4));
        expect(find.text('#1'), findsNothing);

        // Tap banner -> closes immediately & notifies controller.skipRoundStartBanner()
        await tester.tap(find.byKey(const ValueKey('round_start_banner_tap')));
        await tester.pump();
        expect(find.byType(RoundStartBanner), findsNothing);
        expect(ctrl.skipBannerCalls, 1);

        // Open RulesSettingsScreen from points match -> dial HP badge toggle is disabled
        await tester.tap(find.byIcon(Icons.help_outline));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(RulesSettingsScreen), findsOneWidget);
        await tester.ensureVisible(find.text('表盘数字血量徽章'));
        await tester.pump();
        expect(find.text('仅生存淘汰生效'), findsOneWidget);
        expect(container.read(appSettingsProvider).showDialHpBadge, isFalse);
        await tester.tap(find.text('表盘数字血量徽章'));
        await tester.pump();
        expect(container.read(appSettingsProvider).showDialHpBadge, isFalse);

        // Return to MatchScreen -> banner MUST NOT reappear
        Navigator.of(tester.element(find.byType(RulesSettingsScreen))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(RoundStartBanner), findsNothing);

        // Advance to R2 resolvingStep step 1 -> banner appears once for R2
        ctrl.pushState(
          buildPointsState(
            roundNumber: 2,
            stepNumber: 1,
            phase: GamePhase.resolvingStep,
            carrotPoints: const [4, 2, 1, 0],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(RoundStartBanner), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(RoundStartBanner),
            matching: find.text('第 2 / 8 轮'),
          ),
          findsOneWidget,
        );

        // Let banner finish naturally -> auto-dismisses cleanly
        await tester.pump(
          Duration(
            milliseconds:
                MatchAnimationTimings.roundStartBannerAnimMs(
                  AnimationSpeed.normal,
                ) +
                60,
          ),
        );
        await tester.pump();
        expect(find.byType(RoundStartBanner), findsNothing);

        // Simulate rematch via new sessionNonce returning to R1 -> banner shows once
        container
            .read(matchUiMetaProvider.notifier)
            .update(const MatchUiMeta(sessionNonce: 2));
        ctrl.pushState(
          buildPointsState(
            roundNumber: 1,
            stepNumber: 1,
            phase: GamePhase.resolvingStep,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(RoundStartBanner), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('round_start_banner_tap')));
        await tester.pump();
        expect(find.byType(RoundStartBanner), findsNothing);

        // Mid-match reconnect mount (non-empty hand in stepDecision) MUST NOT pop banner
        final reconnectCtrl = _BannerSpyController(
          buildPointsState(
            roundNumber: 4,
            stepNumber: 2,
            phase: GamePhase.stepDecision,
            carrotPoints: const [8, 6, 4, 2],
            humanHand: const [
              PlayingCard(id: 'rh1', suit: CardSuit.heart, rank: CardRank.nine),
            ],
          ),
        );
        final reconnectContainer = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(() => reconnectCtrl),
          ],
        );
        addTearDown(reconnectContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: reconnectContainer,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(RoundStartBanner), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TabletopBoard points format always shows CarrotPointIcon badges and highlights leaders only when score > 0',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        Widget wrapBoard(GameState s) => MaterialApp(
          theme: buildEndfieldTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 720,
              height: 360,
              child: TabletopBoard(gameState: s, showDialHpBadge: false),
            ),
          ),
        );

        // 1. R1 all-zero points: 4 badges shown despite showDialHpBadge=false, NO yellow highlight
        await tester.pumpWidget(
          wrapBoard(
            buildPointsState(
              roundNumber: 1,
              stepNumber: 2,
              phase: GamePhase.stepDecision,
              carrotPoints: const [0, 0, 0, 0],
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(CarrotPointIcon), findsNWidgets(4));
        expect(find.byIcon(Icons.favorite), findsNothing);

        for (final id in const ['human', 'ai_1', 'ai_2', 'ai_3']) {
          final container = tester.widget<Container>(
            find.byKey(ValueKey('dial_points_badge_$id')),
          );
          final dec = container.decoration! as BoxDecoration;
          expect(dec.color, isNot(EndfieldColors.yellow));
          final borderColor = (dec.border! as Border).top.color;
          expect(borderColor, EndfieldColors.dialMuted.withValues(alpha: 0.48));
        }

        // 2. R4 tied leaders (human=12, ai_1=12): both highlighted yellow with ink icon; others dark
        await tester.pumpWidget(
          wrapBoard(
            buildPointsState(
              roundNumber: 4,
              stepNumber: 2,
              phase: GamePhase.stepDecision,
              carrotPoints: const [12, 12, 6, 4],
            ),
          ),
        );
        await tester.pump();

        for (final leaderId in const ['human', 'ai_1']) {
          final badgeFinder = find.byKey(
            ValueKey('dial_points_badge_$leaderId'),
          );
          final dec =
              tester.widget<Container>(badgeFinder).decoration!
                  as BoxDecoration;
          expect(dec.color, EndfieldColors.yellow);
          final icon = tester.widget<CarrotPointIcon>(
            find.descendant(
              of: badgeFinder,
              matching: find.byType(CarrotPointIcon),
            ),
          );
          expect(icon.color, EndfieldColors.ink);
        }
        for (final trailingId in const ['ai_2', 'ai_3']) {
          final badgeFinder = find.byKey(
            ValueKey('dial_points_badge_$trailingId'),
          );
          final dec =
              tester.widget<Container>(badgeFinder).decoration!
                  as BoxDecoration;
          expect(dec.color, isNot(EndfieldColors.yellow));
          expect(
            (dec.border! as Border).top.color,
            EndfieldColors.dialMuted.withValues(alpha: 0.48),
          );
          final icon = tester.widget<CarrotPointIcon>(
            find.descendant(
              of: badgeFinder,
              matching: find.byType(CarrotPointIcon),
            ),
          );
          expect(icon.color, isNull);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Points format MatchScreen top bar, R7 决胜 ×2, Roster +Δ, shop bar, and PlayerInfoDialog fit 800x360 cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final ctrl = _BannerSpyController(
          buildPointsState(
            roundNumber: 3,
            stepNumber: 2,
            phase: GamePhase.stepDecision,
            carrotPoints: const [8, 5, 3, 1],
            humanHand: const [
              PlayingCard(id: 'ph1', suit: CardSuit.spade, rank: CardRank.six),
            ],
          ),
        );
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // R3 top bar & roster checks (compact 800x360 shortens points rule badge to '积分')
        expect(find.text('第 3 / 8 轮'), findsOneWidget);
        expect(find.text('积分'), findsOneWidget);
        expect(find.textContaining('本轮失败惩罚'), findsNothing);
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('#2'), findsOneWidget);
        expect(find.text('#3'), findsOneWidget);
        expect(find.text('#4'), findsOneWidget);
        expect(find.byIcon(Icons.favorite), findsNothing);

        // Push R7 shop with lastSettlement -> top bar shows 决胜 ×2, Roster shows +Δ, shop bar shows points card
        const shopSlots = [
          ShopSlot(
            slotIndex: 0,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            blessingId: BlessingId.baoJun,
          ),
          ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.cardPack,
            basePrice: 1,
            purchased: false,
            cardPackType: CardPackType.small,
          ),
        ];
        const r7Settlement = RoundSettlementRecord(
          roundNumber: 7,
          results: [
            PlayerRoundResult(
              playerId: 'human',
              playerName: '管理员',
              rank: 1,
              busted: false,
              basePoints: 21,
              extraPoints: 0,
              finalPoints: 21,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 9,
              hpAfter: 10,
              pointsDelta: 8,
              rankPointsDelta: 8,
              bonusPointsDelta: 0,
              pointsAfter: 20,
              handSnapshot: [],
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_1',
              playerName: '塞什卡信使',
              rank: 2,
              busted: false,
              basePoints: 19,
              extraPoints: 0,
              finalPoints: 19,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 8,
              hpAfter: 10,
              pointsDelta: 4,
              rankPointsDelta: 4,
              bonusPointsDelta: 0,
              pointsAfter: 14,
              handSnapshot: [],
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_2',
              playerName: '卡兹戴尔巫师',
              rank: 3,
              busted: false,
              basePoints: 18,
              extraPoints: 0,
              finalPoints: 18,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 7,
              hpAfter: 10,
              pointsDelta: 2,
              rankPointsDelta: 2,
              bonusPointsDelta: 0,
              pointsAfter: 10,
              handSnapshot: [],
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_3',
              playerName: '佩丽卡助手',
              rank: 4,
              busted: true,
              basePoints: 0,
              extraPoints: 0,
              finalPoints: 0,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 6,
              hpAfter: 10,
              pointsDelta: 0,
              rankPointsDelta: 0,
              bonusPointsDelta: 0,
              pointsAfter: 5,
              handSnapshot: [],
              notes: [],
            ),
          ],
        );

        ctrl.pushState(
          buildPointsState(
            roundNumber: 7,
            stepNumber: 3,
            phase: GamePhase.shop,
            carrotPoints: const [20, 14, 10, 5],
            humanShop: const ShopState(
              slots: shopSlots,
              blessingDiscountActive: false,
              refreshesDone: 0,
              ready: false,
            ),
            lastSettlement: r7Settlement,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        expect(find.text('第 7 / 8 轮'), findsOneWidget);
        final finalBadge = find.byKey(
          const ValueKey('top_bar_final_double_badge'),
        );
        expect(finalBadge, findsOneWidget);
        expect(
          find.descendant(of: finalBadge, matching: find.text('决胜 ×2')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: finalBadge,
            matching: find.byType(YhDiagonalStripes),
          ),
          findsOneWidget,
        );
        // Roster shows +Δ only for seats with pointsDelta > 0
        final rosterPanel = find
            .ancestor(
              of: find.text('牌桌成员 // ROSTER'),
              matching: find.byType(Column),
            )
            .first;
        expect(
          find.descendant(of: rosterPanel, matching: find.text('+8')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: rosterPanel, matching: find.text('+4')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: rosterPanel, matching: find.text('+2')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: rosterPanel, matching: find.text('+0')),
          findsNothing,
        );

        // Shop bottom bar shows CarrotPointIcon + total points + rank, without /10
        final shopPointsCard = find.byKey(
          const ValueKey('shop_bar_points_card'),
        );
        expect(shopPointsCard, findsOneWidget);
        expect(
          find.descendant(of: shopPointsCard, matching: find.text('萝卜积分')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: shopPointsCard, matching: find.text('20')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: shopPointsCard, matching: find.text('#1')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: shopPointsCard,
            matching: find.byType(CarrotPointIcon),
          ),
          findsOneWidget,
        );
        expect(find.text('10/10'), findsNothing);

        // Open PlayerInfoDialog from shop blessing area -> shows 萝卜积分 + CarrotPointIcon + #1 领先
        await tester.tap(find.text('巫术祝福'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('玩家信息 // PLAYER DOSSIER'), findsOneWidget);
        expect(find.text('#1 领先'), findsOneWidget);
        expect(find.text('10/10'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // Transition to R8 resolvingStep -> Roster +Δ automatically disappears
        ctrl.pushState(
          buildPointsState(
            roundNumber: 8,
            stepNumber: 1,
            phase: GamePhase.resolvingStep,
            carrotPoints: const [20, 14, 10, 5],
            lastSettlement: r7Settlement,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('+8'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(RoundStartBanner),
            matching: find.text('第 8 / 8 轮'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Points format SettlementOverlay renders regular round, R7/R8 决胜轮 ×2, blessing breakdown, +0 grey bust, and R8 查看最终战果 on 800x360',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const pointsConfig = GameBalanceConfig(matchFormat: MatchFormat.points);
        const sampleCards = [
          PlayingCard(id: 'sc1', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(id: 'sc2', suit: CardSuit.spade, rank: CardRank.ace),
        ];

        // 1. Regular round (R3): no 决胜轮 ×2 badge, enters Witch Shop, shows +Δ(total), bonus breakdown, and grey +0
        const r3Settlement = RoundSettlementRecord(
          roundNumber: 3,
          results: [
            PlayerRoundResult(
              playerId: 'human',
              playerName: '管理员',
              rank: 1,
              busted: false,
              basePoints: 21,
              extraPoints: 2,
              finalPoints: 23,
              pointLimit: 24,
              hpDelta: 0,
              goldDelta: 9,
              hpAfter: 10,
              pointsDelta: 5,
              rankPointsDelta: 4,
              bonusPointsDelta: 1,
              pointsAfter: 13,
              handSnapshot: sampleCards,
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_1',
              playerName: '塞什卡信使',
              rank: 2,
              busted: false,
              basePoints: 19,
              extraPoints: 0,
              finalPoints: 19,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 8,
              hpAfter: 10,
              pointsDelta: 2,
              rankPointsDelta: 2,
              bonusPointsDelta: 0,
              pointsAfter: 8,
              handSnapshot: sampleCards,
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_2',
              playerName: '卡兹戴尔巫师',
              rank: 3,
              busted: false,
              basePoints: 18,
              extraPoints: 0,
              finalPoints: 18,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 7,
              hpAfter: 10,
              pointsDelta: 1,
              rankPointsDelta: 1,
              bonusPointsDelta: 0,
              pointsAfter: 5,
              handSnapshot: sampleCards,
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_3',
              playerName: '佩丽卡助手',
              rank: 4,
              busted: true,
              basePoints: 0,
              extraPoints: 0,
              finalPoints: 0,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 6,
              hpAfter: 10,
              pointsDelta: 0,
              rankPointsDelta: 0,
              bonusPointsDelta: 0,
              pointsAfter: 2,
              handSnapshot: sampleCards,
              notes: [],
            ),
          ],
        );

        int proceedCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: SettlementOverlay(
                settlement: r3Settlement,
                config: pointsConfig,
                isMatchOver: false,
                onProceed: () => proceedCount++,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        expect(find.text('第 3 / 8 轮决算 // SETTLEMENT'), findsOneWidget);
        expect(find.text('名次积分 +4 / +2 / +1 / 0（爆牌 +0）'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settlement_final_double_badge')),
          findsNothing,
        );
        expect(find.text('决胜轮 ×2'), findsNothing);
        expect(find.text('进入巫术商店'), findsOneWidget);
        expect(find.text('♥保住'), findsNothing);
        expect(find.byType(CarrotPointIcon), findsNWidgets(4));
        expect(find.text('+5'), findsOneWidget);
        expect(find.text('(13)'), findsOneWidget);
        expect(find.text('名次+4 祝福+1'), findsOneWidget);
        expect(find.text('+0'), findsOneWidget);
        expect(find.text('(2)'), findsOneWidget);
        final zeroDeltaText = tester.widget<Text>(find.text('+0'));
        expect(zeroDeltaText.style?.color, EndfieldColors.textMuted);

        await tester.tap(find.text('进入巫术商店'));
        await tester.pump();
        expect(proceedCount, 1);

        // 2. Round 8 via MatchScreen: shows 决胜轮 ×2 badge, doubled scores + bonus breakdown, and 查看最终战果
        const r8Settlement = RoundSettlementRecord(
          roundNumber: 8,
          results: [
            PlayerRoundResult(
              playerId: 'human',
              playerName: '管理员',
              rank: 1,
              busted: false,
              basePoints: 66,
              extraPoints: 4,
              finalPoints: 70,
              pointLimit: 30,
              hpDelta: 0,
              goldDelta: 9,
              hpAfter: 10,
              pointsDelta: 9,
              rankPointsDelta: 8,
              bonusPointsDelta: 1,
              pointsAfter: 29,
              handSnapshot: sampleCards,
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_1',
              playerName: '塞什卡信使',
              rank: 2,
              busted: false,
              basePoints: 21,
              extraPoints: 0,
              finalPoints: 21,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 8,
              hpAfter: 10,
              pointsDelta: 4,
              rankPointsDelta: 4,
              bonusPointsDelta: 0,
              pointsAfter: 22,
              handSnapshot: sampleCards,
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_2',
              playerName: '卡兹戴尔巫师',
              rank: 3,
              busted: false,
              basePoints: 19,
              extraPoints: 0,
              finalPoints: 19,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 7,
              hpAfter: 10,
              pointsDelta: 2,
              rankPointsDelta: 2,
              bonusPointsDelta: 0,
              pointsAfter: 15,
              handSnapshot: sampleCards,
              notes: [],
            ),
            PlayerRoundResult(
              playerId: 'ai_3',
              playerName: '佩丽卡助手',
              rank: 4,
              busted: true,
              basePoints: 0,
              extraPoints: 0,
              finalPoints: 0,
              pointLimit: 21,
              hpDelta: 0,
              goldDelta: 6,
              hpAfter: 10,
              pointsDelta: 0,
              rankPointsDelta: 0,
              bonusPointsDelta: 0,
              pointsAfter: 9,
              handSnapshot: sampleCards,
              notes: [],
            ),
          ],
        );

        final r8State = buildPointsState(
          roundNumber: 8,
          stepNumber: 3,
          phase: GamePhase.roundSettlement,
          carrotPoints: const [29, 22, 15, 9],
          lastSettlement: r8Settlement,
        ).copyWith(winnerId: 'human');

        final container = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(
              () => _FixedMatchController(r8State),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        expect(find.text('第 8 / 8 轮决算 // SETTLEMENT'), findsOneWidget);
        expect(find.text('名次积分 +8 / +4 / +2 / 0（爆牌 +0）'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settlement_final_double_badge')),
          findsOneWidget,
        );
        expect(find.text('决胜轮 ×2'), findsOneWidget);
        expect(find.text('名次+8 祝福+1'), findsOneWidget);
        expect(find.text('查看最终战果'), findsOneWidget);
        expect(find.text('进入巫术商店'), findsNothing);
      },
    );

    testWidgets(
      'Points format MatchOverOverlay renders sole & tied champions, 6-column standings with 最高/零爆 badges, switches to 我的复盘, and fits 800x360 with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const deck = [
          PlayingCard(
            id: 'pd1',
            suit: CardSuit.spade,
            rank: CardRank.ace,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(
            id: 'pd2',
            suit: CardSuit.heart,
            rank: CardRank.seven,
            enchantment: CardEnchantment.multicolor,
          ),
          PlayingCard(id: 'pd3', suit: CardSuit.diamond, rank: CardRank.king),
          PlayingCard(id: 'pd4', suit: CardSuit.club, rank: CardRank.ten),
        ];

        // 1. Sole local champion with 最高 & 零爆 highlights
        final soleChampionState = GameState(
          config: const GameBalanceConfig(matchFormat: MatchFormat.points),
          aiDifficulty: AiDifficulty.hard,
          roundNumber: 8,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.matchOver,
          winnerId: 'human',
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 14,
              carrotPoints: 26,
              roundWinCount: 4,
              bestRoundPoints: 42,
              bustCount: 0,
              permanentDeck: deck,
              blessings: [
                OwnedBlessing(id: BlessingId.sanWeiMoWang),
                OwnedBlessing(id: BlessingId.qiDeJieFang),
              ],
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 8,
              carrotPoints: 19,
              roundWinCount: 2,
              bestRoundPoints: 28,
              bustCount: 1,
              permanentDeck: deck,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 6,
              carrotPoints: 14,
              roundWinCount: 1,
              bestRoundPoints: 24,
              bustCount: 0,
              permanentDeck: deck,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              carrotPoints: 9,
              roundWinCount: 1,
              bestRoundPoints: 21,
              bustCount: 3,
              permanentDeck: deck,
              blessings: [],
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: MatchOverOverlay(
                gameState: soleChampionState,
                onPlayAgain: () {},
                onBackHome: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Default tab is 总榜战绩
        expect(find.text('总榜战绩'), findsOneWidget);
        expect(find.text('我的复盘'), findsOneWidget);
        expect(find.text('恭喜夺冠！'), findsOneWidget);
        for (final col in const ['排名', '玩家', '总积分', '胜场', '单轮最高', '爆牌']) {
          expect(find.text(col), findsOneWidget);
        }
        // Highlight badges: human has 最高 & 零爆, ai_2 also has 零爆
        expect(
          find.byKey(const ValueKey('standing_top_single_human')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('standing_zero_bust_human')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('standing_zero_bust_ai_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('standing_zero_bust_ai_1')),
          findsNothing,
        );
        expect(find.text('最高'), findsOneWidget);
        expect(find.text('零爆'), findsNWidgets(2));

        // Local row has light yellow highlight background and keeps default carrot icon palette
        final localRowFinder = find.byKey(const ValueKey('standing_row_human'));
        final localRow = tester.widget<Container>(localRowFinder);
        expect(
          (localRow.decoration! as BoxDecoration).color,
          const Color(0xFFFFFCE0),
        );
        final localRowIcon = tester.widget<CarrotPointIcon>(
          find.descendant(
            of: localRowFinder,
            matching: find.byType(CarrotPointIcon),
          ),
        );
        expect(localRowIcon.color, isNull);

        // Switch to 我的复盘 tab
        await tester.tap(find.byKey(const ValueKey('match_over_tab_recap')));
        await tester.pump();
        expect(tester.takeException(), isNull);

        expect(find.text('26 分'), findsOneWidget);
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('42 点'), findsOneWidget);
        expect(find.text('核心祝福 2'), findsOneWidget);
        expect(find.text('三位魔王'), findsOneWidget);
        expect(find.text('7的解放'), findsOneWidget);
        expect(find.text('最终牌库 · 4 张'), findsOneWidget);
        expect(find.text('附术牌 2 张'), findsOneWidget);

        // 2. Tied champions (local human tied with ai_1 across all 4 tie-breakers)
        final tiedChampionState = soleChampionState.copyWith(
          players: [
            soleChampionState.players[0].copyWith(
              carrotPoints: 22,
              roundWinCount: 3,
              bestRoundPoints: 30,
              bustCount: 1,
            ),
            soleChampionState.players[1].copyWith(
              carrotPoints: 22,
              roundWinCount: 3,
              bestRoundPoints: 30,
              bustCount: 1,
            ),
            soleChampionState.players[2].copyWith(
              carrotPoints: 14,
              roundWinCount: 1,
              bestRoundPoints: 24,
              bustCount: 0,
            ),
            soleChampionState.players[3].copyWith(
              carrotPoints: 9,
              roundWinCount: 1,
              bestRoundPoints: 21,
              bustCount: 2,
            ),
          ],
          lastSettlement: const RoundSettlementRecord(
            roundNumber: 8,
            results: [
              PlayerRoundResult(
                playerId: 'human',
                playerName: '管理员',
                rank: 1,
                busted: false,
                basePoints: 21,
                extraPoints: 0,
                finalPoints: 21,
                pointLimit: 21,
                hpDelta: 0,
                goldDelta: 9,
                hpAfter: 10,
                handSnapshot: [],
                notes: [],
              ),
              PlayerRoundResult(
                playerId: 'ai_1',
                playerName: '塞什卡信使',
                rank: 1,
                busted: false,
                basePoints: 21,
                extraPoints: 0,
                finalPoints: 21,
                pointLimit: 21,
                hpDelta: 0,
                goldDelta: 9,
                hpAfter: 10,
                handSnapshot: [],
                notes: [],
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: MatchOverOverlay(
                key: const ValueKey('tied_local_overlay'),
                gameState: tiedChampionState,
                localPlayerId: 'human',
                onPlayAgain: () {},
                onBackHome: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('并列夺冠！'), findsOneWidget);
        expect(find.text('并列冠军：管理员 · 塞什卡信使'), findsOneWidget);
        expect(find.text('#1'), findsNWidgets(2));
        expect(find.text('#3'), findsOneWidget);

        // 3. Tied champions where local player (ai_2) did NOT win -> shows 并列冠军：A · B
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: MatchOverOverlay(
                key: const ValueKey('tied_nonwinner_overlay'),
                gameState: tiedChampionState,
                localPlayerId: 'ai_2',
                onPlayAgain: () {},
                onBackHome: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('并列冠军：管理员 · 塞什卡信使'), findsOneWidget);

        // 4. Sole AI champion where local player did NOT win -> shows ${winner.name} 赢得积分赛
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: MatchOverOverlay(
                key: const ValueKey('sole_nonwinner_overlay'),
                gameState: soleChampionState,
                localPlayerId: 'ai_1',
                onPlayAgain: () {},
                onBackHome: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('管理员 赢得积分赛'), findsOneWidget);
      },
    );
  });

  group('Reverie P2 UI: Colossus Overstep Retrospect & QuanYuanZhengZhao Shop', () {
    GameState buildRetrospectState({
      required PlayingCard revealedCard,
      required List<OwnedBlessing> blessings,
      bool colossusUsed = false,
      bool pendingRetrospect = true,
    }) {
      const hand = [
        PlayingCard(id: 'rh1', suit: CardSuit.spade, rank: CardRank.ten),
        PlayingCard(id: 'rh2', suit: CardSuit.heart, rank: CardRank.eight),
      ];
      final drawPile = [
        const PlayingCard(id: 'rd1', suit: CardSuit.club, rank: CardRank.nine),
        const PlayingCard(
          id: 'rd2',
          suit: CardSuit.diamond,
          rank: CardRank.ten,
        ),
      ];
      final interaction = PendingInteraction(
        id: 'int_retro_1',
        kind: PendingInteractionKind.retrospectDiscard,
        title: '附术·回溯',
        subtitle: '是否将刚抽到的牌放回牌库并弃置？',
        cardCandidates: [revealedCard],
      );
      return GameState(
        config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: 2,
        stepNumber: 3,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 4,
            permanentDeck: [...hand, ...drawPile, revealedCard],
            drawPile: drawPile,
            hand: hand,
            blessings: blessings,
            colossusOverstepTriggeredThisRound: colossusUsed,
            pendingInteractions: pendingRetrospect ? [interaction] : const [],
          ),
          const PlayerState(
            id: 'ai_1',
            name: '塞什卡信使',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_2',
            name: '卡兹戴尔巫师',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_3',
            name: '佩丽卡助手',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 4,
            permanentDeck: [],
            blessings: [],
          ),
        ],
      );
    }

    testWidgets(
      'Retrospect modal shows cyan Colossus Overstep hint for >=8 number card, keeps magenta bust warning for non-heavy card, and leaves raw bust banner unchanged',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // 1. Heavy number card (9) + 《巨像越界》 -> cyan forced-stand hint (NOT red bust warning)
        final heavyState = buildRetrospectState(
          revealedCard: const PlayingCard(
            id: 'retro_nine',
            suit: CardSuit.diamond,
            rank: CardRank.nine,
            enchantment: CardEnchantment.retrospect,
          ),
          blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
        );
        final heavyContainer = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(
              () => _FixedMatchController(heavyState),
            ),
          ],
        );
        addTearDown(heavyContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: heavyContainer,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        expect(find.byType(InteractionOverlay), findsOneWidget);

        final colossusHintFinder = find.text('若保留：点数变为 27 / 21（触发巨像越界 · 强制停牌）');
        expect(colossusHintFinder, findsOneWidget);
        expect(find.textContaining('将触发爆牌！'), findsNothing);
        final colossusText = tester.widget<Text>(colossusHintFinder);
        expect(colossusText.style?.color, EndfieldColors.cyanInk);

        // 2. Non-heavy number card (5) + 《巨像越界》 -> keeps original magenta bust warning
        final smallBustState = buildRetrospectState(
          revealedCard: const PlayingCard(
            id: 'retro_five',
            suit: CardSuit.club,
            rank: CardRank.five,
            enchantment: CardEnchantment.retrospect,
          ),
          blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
        );
        final smallContainer = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(
              () => _FixedMatchController(smallBustState),
            ),
          ],
        );
        addTearDown(smallContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            key: const ValueKey('retro_small_scope'),
            container: smallContainer,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        final bustWarnFinder = find.text('若保留：点数变为 23 / 21（将触发爆牌！）');
        expect(bustWarnFinder, findsOneWidget);
        expect(find.textContaining('触发巨像越界'), findsNothing);
        final bustWarnText = tester.widget<Text>(bustWarnFinder);
        expect(bustWarnText.style?.color, EndfieldColors.magenta);

        // 3. Tabletop raw bust probability banner stays pure raw (100% 不含祝福影响) even with 《巨像越界》
        final decisionState = buildRetrospectState(
          revealedCard: const PlayingCard(
            id: 'retro_unused',
            suit: CardSuit.diamond,
            rank: CardRank.nine,
          ),
          blessings: const [OwnedBlessing(id: BlessingId.juXiangYueJie)],
          pendingRetrospect: false,
        );
        final decisionContainer = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(
              () => _FixedMatchController(decisionState),
            ),
          ],
        );
        addTearDown(decisionContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            key: const ValueKey('colossus_raw_bust_scope'),
            container: decisionContainer,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        final bustBanner = find.byKey(const ValueKey('match_bust_banner'));
        expect(bustBanner, findsOneWidget);
        expect(
          find.descendant(of: bustBanner, matching: find.text('100%')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: bustBanner, matching: find.text('不含祝福影响')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'QuanYuanZhengZhao shop keeps static 牌包·3选1 & original copy while showing remaining 2/2 -> 1/2 callout & 0 金 · 全拿 (change pack stays 2 金块), buys 2 packs at 0 gold with consecutive PackLootOverlay open/dismiss, and reverts 3rd pack to 1 金块 · 开启',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        GameEngine buildShopEngine({
          required int gold,
          required List<OwnedBlessing> blessings,
        }) {
          final base = GameEngine(
            seed: 42,
            config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
          ).state;
          const shopSlots = [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.large,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.enchanted,
            ),
            ShopSlot(
              slotIndex: 2,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.small,
            ),
            ShopSlot(
              slotIndex: 3,
              kind: ShopItemKind.changePack,
              basePrice: 2,
              purchased: false,
              changePackType: ChangePackType.random,
            ),
            ShopSlot(
              slotIndex: 4,
              kind: ShopItemKind.blessing,
              basePrice: 2,
              purchased: false,
              blessingId: BlessingId.kuoJun,
            ),
          ];
          final players = [...base.players];
          players[0] = players[0].copyWith(
            gold: gold,
            blessings: blessings,
            freeAllPacksUsedThisShop: 0,
            shopState: const ShopState(
              slots: shopSlots,
              blessingDiscountActive: false,
              refreshesDone: 0,
              ready: false,
            ),
          );
          final shopState = base.copyWith(
            roundNumber: 2,
            stepNumber: 3,
            phase: GamePhase.shop,
            players: players,
          );
          return GameEngine.fromState(shopState, seed: 42);
        }

        // --- Scenario A: Without 《扩军》, 0 gold, buy 2 free packs consecutively and dismiss via 「全部收下」 ---
        final engineNoKuoJun = buildShopEngine(
          gold: 0,
          blessings: const [OwnedBlessing(id: BlessingId.quanYuanZhengZhao)],
        );
        final ctrlA = _EngineBackedShopController(engineNoKuoJun);
        final containerA = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrlA)],
        );
        addTearDown(containerA.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: containerA,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        // 3 card packs keep static 牌包·3选1 & original description, plus 剩 2/2 callout & 0 金 · 全拿; change pack stays 变化·7选1 & 2 金块 · 开启
        expect(find.text('牌包·3选1'), findsNWidgets(3));
        expect(find.textContaining('可以选择 1 张加入牌库'), findsNWidgets(3));
        expect(find.text('全员征召（剩 2/2）\n展示的 3 张牌全部入库'), findsNWidgets(3));
        expect(find.text('0 金 · 全拿'), findsNWidgets(3));
        expect(find.text('变化·7选1'), findsOneWidget);
        expect(find.text('2 金块 · 开启'), findsOneWidget);

        // 1. Tap 1st card pack at 0 gold -> opens PackLootOverlay (1/2)
        await tester.tap(find.text('0 金 · 全拿').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        expect(find.byType(PackLootOverlay), findsOneWidget);
        expect(find.text('全员征召 · 3 牌全收'), findsOneWidget);
        expect(find.text('大牌牌包 · 3 张牌已全部加入牌库'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('pack_loot_kuojun_badge')),
          findsNothing,
        );
        expect(find.text('×2 扩军翻倍（共入库 6 张）'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(PackLootOverlay),
            matching: find.byType(PlayingCardWidget),
          ),
          findsNWidgets(3),
        );

        // Tap 「全部收下」 -> dismisses locally; remaining 2 card packs transition cleanly from 2/2 to 1/2!
        await tester.tap(
          find.byKey(const ValueKey('pack_loot_confirm_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsNothing);
        expect(find.text('全员征召（剩 2/2）\n展示的 3 张牌全部入库'), findsNothing);
        expect(find.text('全员征召（剩 1/2）\n展示的 3 张牌全部入库'), findsNWidgets(2));
        expect(find.text('0 金 · 全拿'), findsNWidgets(2));
        expect(find.text('已拆封'), findsOneWidget);

        // 2. Tap 2nd card pack at 0 gold -> opens 2nd PackLootOverlay (2/2)
        await tester.tap(find.text('0 金 · 全拿').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsOneWidget);
        expect(find.text('附术牌包 · 3 张牌已全部加入牌库'), findsOneWidget);

        // Dismiss 2nd loot -> 3rd remaining card pack reverts to 1 金块 · 开启
        await tester.tap(
          find.byKey(const ValueKey('pack_loot_confirm_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsNothing);
        expect(find.text('全员征召（剩 1/2）\n展示的 3 张牌全部入库'), findsNothing);
        expect(find.text('0 金 · 全拿'), findsNothing);
        expect(find.text('牌包·3选1'), findsNWidgets(3));
        expect(find.text('已拆封'), findsNWidgets(2));
        expect(find.text('1 金块 · 开启'), findsOneWidget);

        // Refresh shop (free first refresh) -> does not re-open dismissed loot
        await tester.tap(find.text('刷新（免费）'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsNothing);

        // --- Scenario B: With 《扩军》 + 5 gold, 2 free packs via backdrop dismiss, 3rd paid pack opens InteractionOverlay ---
        final engineWithKuoJun = buildShopEngine(
          gold: 5,
          blessings: const [
            OwnedBlessing(id: BlessingId.quanYuanZhengZhao),
            OwnedBlessing(id: BlessingId.kuoJun),
          ],
        );
        final ctrlB = _EngineBackedShopController(engineWithKuoJun);
        final containerB = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrlB)],
        );
        addTearDown(containerB.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            key: const ValueKey('pack_loot_kuojun_scope'),
            container: containerB,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        // 1st free pack (附术牌包)
        await tester.tap(find.text('0 金 · 全拿').at(1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        expect(find.byType(PackLootOverlay), findsOneWidget);
        expect(find.text('附术牌包 · 3 张牌已翻倍加入牌库'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('pack_loot_kuojun_badge')),
          findsOneWidget,
        );
        expect(find.text('×2 扩军翻倍（共入库 6 张）'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(PackLootOverlay),
            matching: find.byType(PlayingCardWidget),
          ),
          findsNWidgets(3),
        );

        // Tap outside dark backdrop -> closes overlay cleanly, remaining 2 packs show 剩 1/2
        await tester.tapAt(const Offset(8, 8));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsNothing);
        expect(find.text('全员征召（剩 1/2）\n展示的 3 张牌全部入库'), findsNWidgets(2));

        // 2nd free pack (大牌牌包) -> opens 2nd PackLootOverlay with ×2 badge, dismiss via backdrop
        await tester.tap(find.text('0 金 · 全拿').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsOneWidget);
        expect(find.text('大牌牌包 · 3 张牌已翻倍加入牌库'), findsOneWidget);

        await tester.tapAt(const Offset(8, 8));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsNothing);

        // 3rd pack (小牌牌包) reverts to 1 金块 · 开启 -> opens regular 3-pick-1, NOT PackLootOverlay
        await tester.tap(find.text('1 金块 · 开启'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
        expect(find.byType(PackLootOverlay), findsNothing);
        expect(find.byType(InteractionOverlay), findsOneWidget);
      },
    );
  });

  group('T4 Reverie Ember, Blind Box & Round Modifiers UI', () {
    testWidgets(
      'PlayingCardWidget renders 1-3 tier Ember faces (incl. Ace/Court/Temporary) and Ember back cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: const Scaffold(
              body: EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    PlayingCardWidget(
                      card: PlayingCard(
                        id: 'em_t1',
                        suit: CardSuit.heart,
                        rank: CardRank.seven,
                        enchantment: CardEnchantment.ember,
                        emberTier: 1,
                      ),
                      width: 68,
                      height: 96,
                    ),
                    PlayingCardWidget(
                      card: PlayingCard(
                        id: 'em_t2',
                        suit: CardSuit.diamond,
                        rank: CardRank.ace,
                        enchantment: CardEnchantment.ember,
                        emberTier: 2,
                      ),
                      width: 68,
                      height: 96,
                    ),
                    PlayingCardWidget(
                      card: PlayingCard(
                        id: 'em_t3',
                        suit: CardSuit.spade,
                        rank: CardRank.king,
                        enchantment: CardEnchantment.ember,
                        emberTier: 3,
                        isTemporary: true,
                      ),
                      width: 44,
                      height: 58,
                    ),
                    PlayingCardWidget(
                      card: PlayingCard(
                        id: 'em_back',
                        suit: CardSuit.club,
                        rank: CardRank.five,
                        enchantment: CardEnchantment.ember,
                        emberTier: 2,
                      ),
                      faceUp: false,
                      width: 44,
                      height: 58,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 260));
        expect(tester.takeException(), isNull);
        expect(find.byType(ChangeGlyphIcon), findsNWidgets(3));
        expect(find.text('临'), findsOneWidget);
      },
    );

    testWidgets(
      'InteractionOverlay disables capped Ember change option and applies Spade Assassin in retrospect preview',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        String? chosenOption;
        final deck = const [
          PlayingCard(id: 'c1', suit: CardSuit.spade, rank: CardRank.eight),
          PlayingCard(id: 'c2', suit: CardSuit.heart, rank: CardRank.seven),
        ];

        final changeInteraction = PendingInteraction(
          id: 'inter_ench_cap',
          kind: PendingInteractionKind.chooseChangeCardAndEffect,
          title: '附术变化：同时选择变化效果与卡牌',
          subtitle: '左侧选择 1 项附术效果，右侧选择 1 张牌库卡牌。',
          cardCandidates: deck,
          changePackType: ChangePackType.enchantment,
          changeOptions: const [
            ChangeOption(
              id: 'opt_ember',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·火种',
              enchantment: CardEnchantment.ember,
              disabledReason: '全桌已满 2 颗',
            ),
            ChangeOption(
              id: 'opt_gold',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·黄金',
              enchantment: CardEnchantment.gold,
            ),
            ChangeOption(
              id: 'opt_kingdom',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·王国',
              enchantment: CardEnchantment.kingdom,
            ),
            ChangeOption(
              id: 'opt_multicolor',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·多彩',
              enchantment: CardEnchantment.multicolor,
            ),
            ChangeOption(
              id: 'opt_retro',
              kind: ChangeEffectKind.toEnchantment,
              label: '赋予附术·回溯',
              enchantment: CardEnchantment.retrospect,
            ),
          ],
        );

        final baseState = GameState(
          config: const GameBalanceConfig(
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.shop,
          players: [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 6,
              permanentDeck: deck,
              blessings: const [],
              pendingInteractions: [changeInteraction],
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

        final spyCtrl = _ChangeSpyController(
          baseState,
          onResolveChange: (_, optId) => chosenOption = optId,
        );
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => spyCtrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: Scaffold(
                body: InteractionOverlay(
                  interaction: changeInteraction,
                  player: baseState.players[0],
                  gameState: baseState,
                  controller: spyCtrl,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('01 · 选择变化效果（5选1）'), findsOneWidget);
        expect(find.text('全桌已满 2 颗'), findsOneWidget);

        // Initial selection skips disabled first option (opt_ember) and picks opt_gold.
        await tester.tap(find.byKey(const ValueKey('change_option_opt_ember')));
        await tester.pump();
        await tester.tap(find.text('确认选择'));
        await tester.pump();
        expect(chosenOption, 'opt_gold');

        // Retrospect preview under 《黑桃刺客》: ♠8 (10) + ♠10 (12) = 22 > 21 -> bust warning!
        const retroCard = PlayingCard(
          id: 'retro_spade10',
          suit: CardSuit.spade,
          rank: CardRank.ten,
          enchantment: CardEnchantment.retrospect,
        );
        const retroInter = PendingInteraction(
          id: 'inter_retro_spade',
          kind: PendingInteractionKind.retrospectDiscard,
          title: '附术·回溯',
          subtitle: '选择保留或丢弃这张牌',
          cardCandidates: [retroCard],
        );
        final retroPlayer = baseState.players[0].copyWith(
          hand: const [
            PlayingCard(id: 'h_s8', suit: CardSuit.spade, rank: CardRank.eight),
          ],
          pendingInteractions: const [retroInter],
        );
        final spadeState = baseState.copyWith(
          phase: GamePhase.resolvingStep,
          activeRoundModifier: RoundModifierId.spadeAssassin,
          players: [retroPlayer, ...baseState.players.skip(1)],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: Scaffold(
                body: EnchantmentClockScope(
                  pinnedPhase: 0.2,
                  child: InteractionOverlay(
                    interaction: retroInter,
                    player: retroPlayer,
                    gameState: spadeState,
                    controller: spyCtrl,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('若保留：点数变为 22 / 21（将触发爆牌！）'), findsOneWidget);
      },
    );

    testWidgets(
      'Blind Box table hides opponent cards/scores on tabletop and PlayerInfoDialog until settlingEffects',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const oppDeck = [
          PlayingCard(
            id: 'opp_c1',
            suit: CardSuit.heart,
            rank: CardRank.nine,
            enchantment: CardEnchantment.ember,
            emberTier: 2,
          ),
          PlayingCard(
            id: 'opp_c2',
            suit: CardSuit.spade,
            rank: CardRank.king,
            enchantment: CardEnchantment.gold,
          ),
        ];

        final blindState = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.stepDecision,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          players: [
            const PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 8,
              permanentDeck: [
                PlayingCard(
                  id: 'h_c1',
                  suit: CardSuit.club,
                  rank: CardRank.ten,
                ),
              ],
              hand: [
                PlayingCard(
                  id: 'h_c1',
                  suit: CardSuit.club,
                  rank: CardRank.ten,
                ),
              ],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 4,
              permanentDeck: oppDeck,
              drawPile: const [
                PlayingCard(
                  id: 'blind_draw_ai_1_0',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  isBlindHidden: true,
                ),
              ],
              hand: const [
                PlayingCard(
                  id: 'opp_c2',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  enchantment: CardEnchantment.gold,
                  isBlindHidden: true,
                ),
              ],
              permanentExtraPoints: 5,
              blessings: const [],
            ),
            const PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 4,
              permanentDeck: [],
              hand: [
                PlayingCard(
                  id: 'opp2_c1',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  isBlindHidden: true,
                ),
              ],
              busted: true,
              blessings: [],
            ),
            const PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 4,
              permanentDeck: [],
              hand: [],
              blessings: [],
            ),
          ],
        );

        final ctrl = _ShopAnimTestController(blindState);
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        // Dial displays ?? and +?? for non-busted opponents, 爆 for busted opponent, and real score 10 for human
        expect(find.text('??'), findsNWidgets(2));
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_1')),
          findsOneWidget,
        );
        expect(find.text('爆'), findsWidgets);

        // Opponent cards on tabletop are forced face-down (even ai_2 who busted!)
        final oppCardWidget = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_opp_c2')),
        );
        expect(oppCardWidget.faceUp, isFalse);
        expect(oppCardWidget.backEnchantment, CardEnchantment.gold);
        final bustedOppCard = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_2_opp2_c1')),
        );
        expect(bustedOppCard.faceUp, isFalse);

        // Tap ai_1 in right roster -> opens PlayerInfoDialog with hidden scores/hand/deck tracking
        await tester.tap(find.text('塞什卡信使'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
        expect(find.text('玩家信息 // PLAYER DOSSIER'), findsOneWidget);
        expect(find.text('盲盒隐藏'), findsOneWidget);

        // Switch to 手牌 tab -> card stays face-down & hides enchantment text spoiler
        await tester.tap(find.text('手牌 (1)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text('当前手牌附术说明'), findsNothing);
        expect(find.textContaining('结算前保持暗置'), findsOneWidget);

        // Switch to 牌库 tab -> hides 未抽 X and 本轮已抽出/已弃置 legends, keeps permanentDeck visible
        await tester.tap(find.text('牌库'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.textContaining('未抽'), findsNothing);
        expect(find.text('本轮已抽出'), findsNothing);
        expect(find.text('总计 2 张'), findsOneWidget);

        // Close dialog & move to settlingEffects -> unrevealed opponents stay hidden until their seat reveals!
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        ctrl.pushState(
          blindState.copyWith(
            phase: GamePhase.settlingEffects,
            blindRevealedPlayerIds: const [],
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_opp_c2')),
              )
              .faceUp,
          isFalse,
        );

        // Once ai_1 enters blindRevealedPlayerIds, ai_1 flips face-up while unrevealed ai_2 stays face-down
        final revealedPlayers = [...blindState.players];
        revealedPlayers[1] = revealedPlayers[1].copyWith(
          hand: const [
            PlayingCard(
              id: 'opp_c2',
              suit: CardSuit.spade,
              rank: CardRank.king,
              enchantment: CardEnchantment.gold,
            ),
          ],
        );
        ctrl.pushState(
          blindState.copyWith(
            phase: GamePhase.settlingEffects,
            blindRevealedPlayerIds: const ['ai_1'],
            players: revealedPlayers,
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        final revealedCard = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_opp_c2')),
        );
        expect(revealedCard.faceUp, isTrue);
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_2_opp2_c1')),
              )
              .faceUp,
          isFalse,
        );
      },
    );

    testWidgets(
      'Top bar modifier badge (800x360 compact points + detail dialog), RoundStartBanner mutator, Spade Assassin bust%, modifier trigger icon, and Night Market shop',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final baseState = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.stepDecision,
          activeRoundModifier: RoundModifierId.spadeAssassin,
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 0,
              permanentDeck: [
                PlayingCard(
                  id: 's9_a',
                  suit: CardSuit.spade,
                  rank: CardRank.nine,
                ),
                PlayingCard(
                  id: 's9_b',
                  suit: CardSuit.spade,
                  rank: CardRank.nine,
                ),
              ],
              hand: [
                PlayingCard(
                  id: 's9_a',
                  suit: CardSuit.spade,
                  rank: CardRank.nine,
                ),
              ],
              drawPile: [
                PlayingCard(
                  id: 's9_b',
                  suit: CardSuit.spade,
                  rank: CardRank.nine,
                ),
              ],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 0,
              permanentDeck: [],
              blessings: [],
            ),
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 0,
              permanentDeck: [],
              blessings: [],
            ),
            PlayerState(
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

        final ctrl = _ShopAnimTestController(baseState);
        final container = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(() => ctrl),
            matchUiMetaProvider.overrideWith(
              () => _FixedUiMetaTestNotifier(
                MatchUiMeta(
                  localPlayerId: 'human',
                  phaseDeadline: DateTime.now().add(
                    const Duration(seconds: 20),
                  ),
                ),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.2,
                child: MatchScreen(pinnedRoundStartBannerProgress: 0.5),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        // Compact 800x360 top bar shortens points badge to '积分' and shows modifier badge cleanly
        expect(find.text('积分'), findsOneWidget);
        expect(find.text('积分 +4/+2/+1/0'), findsNothing);
        expect(
          find.byKey(const ValueKey('top_bar_round_modifier_badge')),
          findsOneWidget,
        );
        expect(find.text('黑桃刺客'), findsOneWidget);

        // RoundStartBanner mutator slot lit up with icon + badge + shortSummary
        expect(
          find.byKey(const ValueKey('round_start_banner_mutator')),
          findsOneWidget,
        );
        expect(find.text('异变 · 黑桃刺客'), findsOneWidget);
        expect(
          find.text(
            RoundModifierCatalog.byId(RoundModifierId.spadeAssassin)
                .shortSummary,
          ),
          findsOneWidget,
        );

        // Bust probability under 《黑桃刺客》: ♠9 (11) + ♠9 (11) = 22 > 21 -> 100%!
        expect(find.text('100%'), findsOneWidget);

        // Tap top bar modifier badge -> opens detail dialog
        await tester.tap(
          find.byKey(const ValueKey('top_bar_round_modifier_badge')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        expect(find.text('牌局异变 // ROUND MODIFIER'), findsOneWidget);
        expect(find.text('本轮生效中'), findsOneWidget);
        expect(
          find.text(
            RoundModifierCatalog.byId(RoundModifierId.spadeAssassin)
                .description,
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('知道了'));
        await tester.pump();

        // Trigger playback card with modifierId displays ModifierIconWidget
        const modEvent = TriggerEvent(
          id: 'ev_mod_goldtide',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '异变 · 黄金潮汐',
          sourceSubtitle: '牌局异变触发',
          modifierId: RoundModifierId.goldTide,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +1'),
          ],
        );
        ctrl.pushState(
          baseState.copyWith(
            activeRoundModifier: RoundModifierId.goldTide,
            activePlaybackEvent: modEvent,
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('异变 · 黄金潮汐'), findsWidgets);

        // Switch to Night Market shop overlay (0 gold, 3 free refreshes, 1g change pack)
        final nightMarketPlayers = [...baseState.players];
        nightMarketPlayers[0] = nightMarketPlayers[0].copyWith(
          gold: 1,
          shopState: const ShopState(
            blessingDiscountActive: false,
            refreshesDone: 0,
            ready: false,
            freeRefreshesRemaining: 3,
            changePackPriceOverride: 1,
            slots: [
              ShopSlot(
                slotIndex: 0,
                kind: ShopItemKind.blessing,
                basePrice: 6,
                purchased: false,
                blessingId: BlessingId.baoJun,
              ),
              ShopSlot(
                slotIndex: 1,
                kind: ShopItemKind.changePack,
                basePrice: 1,
                purchased: false,
                changePackType: ChangePackType.enchantment,
              ),
            ],
          ),
        );
        ctrl.pushState(
          baseState.copyWith(
            phase: GamePhase.shop,
            activeRoundModifier: RoundModifierId.nightMarket,
            clearActivePlaybackEvent: true,
            players: nightMarketPlayers,
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('shop_night_market_badge')),
          findsOneWidget,
        );
        expect(find.text('刷新（免费×3）'), findsOneWidget);
        expect(find.text('1 金块 · 夜市特价'), findsOneWidget);
      },
    );

    testWidgets(
      'T6 CodexScreen supports 4 tabs, global source toggle, inline search, horizontal 192px enchantments with unclipped Ember specimen, and 9 modifiers on 800x360 and 915x412',
      (tester) async {
        for (final size in const [Size(800, 360), Size(915, 412)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;

          try {
            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  theme: buildEndfieldTheme(),
                  home: CodexScreen(
                    key: ValueKey(
                      'codex_${size.width.toInt()}x${size.height.toInt()}',
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            // 1. Header has 4 tabs with dynamic counts & fixed-width 3-segment source toggle
            expect(find.text('巫术祝福 (65)'), findsOneWidget);
            expect(find.text('卡包与变化 (11)'), findsOneWidget);
            expect(find.text('附术 (5)'), findsOneWidget);
            expect(find.text('异变 (9)'), findsOneWidget);

            // Search box is docked on the same row as the archetype filter strip
            final archRect = tester.getRect(
              find.byKey(const Key('codex_archetype_list')),
            );
            final searchRect = tester.getRect(
              find.byKey(const Key('codex_blessing_search_field')),
            );
            expect(
              (archRect.center.dy - searchRect.center.dy).abs(),
              lessThanOrEqualTo(4.0),
              reason:
                  'Search box should align inline with archetype filter row on ${size.width.toInt()}x${size.height.toInt()}',
            );

            // Search + clear works cleanly
            await tester.enterText(
              find.byKey(const Key('codex_blessing_search_field')),
              '巨像越界',
            );
            await tester.pump();
            expect(
              find.byKey(
                const ValueKey('codex_blessing_reverie_juXiangYueJie'),
              ),
              findsOneWidget,
            );
            expect(find.text('众魂'), findsNothing);
            await tester.tap(
              find.byKey(const Key('codex_blessing_search_clear')),
            );
            await tester.pump();
            expect(find.text('众魂'), findsOneWidget);

            // 2. Tab 1: 卡包与变化 shows updated 随机变化 description; 狂想 shows empty state + 查看全部
            await tester.tap(find.byKey(const Key('codex_tab_packs')));
            await tester.pump();
            expect(find.textContaining('狂想模式下含火种'), findsOneWidget);

            await tester.tap(
              find.byKey(const Key('codex_source_filter_expanded')),
            );
            await tester.pump();
            expect(find.text('卡包与变化 (0)'), findsOneWidget);
            expect(find.text('狂想扩展暂未新增独立卡牌包与变化包'), findsOneWidget);
            await tester.tap(
              find.byKey(const Key('codex_empty_view_all_button')),
            );
            await tester.pump();
            expect(find.text('卡包与变化 (11)'), findsOneWidget);
            expect(find.text('小牌牌包'), findsOneWidget);
            expect(find.text('随机变化'), findsOneWidget);

            // 3. Tab 2: 附术 horizontal 192px cards, global source filter, Ember inline badge & unclipped specimen
            await tester.tap(find.byKey(const Key('codex_tab_enchantments')));
            await tester.pump();
            expect(
              tester
                  .getSize(
                    find.byKey(const ValueKey('codex_ench_card_multicolor')),
                  )
                  .width,
              closeTo(192.0, 0.5),
            );

            // Scroll to Ember wide archive card alongside official cards
            await tester.drag(
              find.byKey(const Key('codex_enchantment_list')),
              const Offset(-520, 0),
            );
            await tester.pump();
            final emberWideSize = tester.getSize(
              find.byKey(const ValueKey('codex_ench_card_ember')),
            );
            expect(
              emberWideSize.width,
              greaterThanOrEqualTo(325.0),
              reason:
                  'Ember archive card should be wide (~1.6x+ official card) on ${size.width.toInt()}x${size.height.toInt()}',
            );

            // Switch to 原版 -> 4 basic enchantments, no Ember
            await tester.tap(
              find.byKey(const Key('codex_source_filter_official')),
            );
            await tester.pump();
            expect(find.text('附术 (4)'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('codex_ench_card_ember')),
              findsNothing,
            );

            // Switch to 狂想 -> 1 wide Ember archive card with inline 一次性附术 + 狂想,
            // 1-line subtitle, lightweight 3-tier toggle, 4-row param table, and large right specimen
            await tester.tap(
              find.byKey(const Key('codex_source_filter_expanded')),
            );
            await tester.pump();
            expect(find.text('附术 (1)'), findsOneWidget);
            final emberCardFinder = find.byKey(
              const ValueKey('codex_ench_card_ember'),
            );
            expect(emberCardFinder, findsOneWidget);
            expect(
              find.text('抽到这张牌时，该牌失去附术·火种，按当前阶数生效并流转；在牌堆顶伪装为普通卡背。'),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('codex_ember_tier_toggle')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('codex_ember_tier_stats')),
              findsOneWidget,
            );
            final emberTagRect = tester.getRect(find.text('一次性附术'));
            final emberReverieRect = tester.getRect(
              find.byKey(const ValueKey('codex_ench_reverie_ember')),
            );
            expect(
              (emberTagRect.center.dy - emberReverieRect.center.dy).abs(),
              lessThanOrEqualTo(3.0),
              reason: '狂想 badge must sit on the same row as 一次性附术',
            );
            expect(emberTagRect.overlaps(emberReverieRect), isFalse);

            final emberCardRect = tester.getRect(emberCardFinder);
            final emberSpecimenFinder = find.byKey(
              const ValueKey('codex_ench_specimen_ember'),
            );
            final emberSpecimenRect = tester.getRect(emberSpecimenFinder);
            expect(
              emberSpecimenRect.top,
              greaterThanOrEqualTo(emberCardRect.top),
            );
            expect(
              emberSpecimenRect.bottom,
              lessThanOrEqualTo(emberCardRect.bottom - 4),
              reason:
                  'Ember specimen card must be 100% unclipped inside card bottom edge on ${size.width.toInt()}x${size.height.toInt()}',
            );
            expect(emberSpecimenRect.height, greaterThanOrEqualTo(100.0));

            // Tier selector buttons update BOTH 3-sentence prose box and live specimen emberTier (2 -> 3 -> 1)
            expect(
              tester
                  .widget<PlayingCardWidget>(emberSpecimenFinder)
                  .card
                  ?.emberTier,
              2,
            );
            expect(find.text('本轮点数上限 -3。'), findsOneWidget);
            expect(
              find.text(
                '未爆牌时获得 3 巫术金块与 3 额外点数，并升为 3 阶随机传给其他玩家；爆牌则其余存活玩家各获得 1 巫术金块。',
              ),
              findsOneWidget,
            );
            expect(find.text('整轮未触发时，轮末降为 1 阶随机漂移给其他玩家。'), findsOneWidget);

            await tester.tap(find.byKey(const ValueKey('codex_ember_tier_3')));
            await tester.pump();
            expect(
              tester
                  .widget<PlayingCardWidget>(emberSpecimenFinder)
                  .card
                  ?.emberTier,
              3,
            );
            expect(find.text('本轮点数上限 -5。'), findsOneWidget);
            expect(
              find.text('未爆牌时完成拆弹，获得 4 巫术金块与 8 额外点数并销毁；爆牌则其余存活玩家各获得 2 巫术金块。'),
              findsOneWidget,
            );
            expect(find.text('整轮未触发时，轮末降为 2 阶随机漂移给其他玩家。'), findsOneWidget);

            await tester.tap(find.byKey(const ValueKey('codex_ember_tier_1')));
            await tester.pump();
            expect(
              tester
                  .widget<PlayingCardWidget>(emberSpecimenFinder)
                  .card
                  ?.emberTier,
              1,
            );
            expect(find.text('本轮点数上限 -1。'), findsOneWidget);
            expect(
              find.text('未爆牌时获得 2 巫术金块，并升为 2 阶随机传给其他玩家；爆牌则原地销毁。'),
              findsOneWidget,
            );
            expect(find.text('整轮未触发时，轮末原地熄灭。'), findsOneWidget);

            // 4. Tab 3: 异变 -> 9 modifiers in 狂想, empty state + 查看全部 in 原版
            await tester.tap(find.byKey(const Key('codex_tab_modifiers')));
            await tester.pump();
            expect(find.text('异变 (9)'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('codex_modifier_card_emberAirdrop')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('codex_modifier_reverie_emberAirdrop')),
              findsOneWidget,
            );

            // Tap modifier card -> detail dialog opens cleanly
            await tester.tap(
              find.byKey(const ValueKey('codex_modifier_card_emberAirdrop')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 150));
            expect(find.text('牌局异变 // ROUND MODIFIER'), findsOneWidget);
            await tester.tap(find.byIcon(Icons.close));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 150));

            // Switch to 原版 -> empty state + 查看全部 restores 全部 (9 modifiers)
            await tester.tap(
              find.byKey(const Key('codex_source_filter_official')),
            );
            await tester.pump();
            expect(find.text('异变 (0)'), findsOneWidget);
            expect(find.text('原版模式不包含牌局异变条目'), findsOneWidget);
            await tester.tap(
              find.byKey(const Key('codex_empty_view_all_button')),
            );
            await tester.pump();
            expect(find.text('异变 (9)'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('codex_modifier_card_emberAirdrop')),
              findsOneWidget,
            );

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on T6 CodexScreen ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );

    testWidgets(
      'TabletopBoard renders Ember tier badges on corner draw decks without leaking top-deck card back (standard & Blind Box)',
      (tester) async {
        const emberT1 = PlayingCard(
          id: 'emb_t1',
          suit: CardSuit.heart,
          rank: CardRank.seven,
          enchantment: CardEnchantment.ember,
          emberTier: 1,
        );
        const emberT2 = PlayingCard(
          id: 'emb_t2',
          suit: CardSuit.spade,
          rank: CardRank.nine,
          enchantment: CardEnchantment.ember,
          emberTier: 2,
        );
        const emberT3 = PlayingCard(
          id: 'emb_t3',
          suit: CardSuit.diamond,
          rank: CardRank.five,
          enchantment: CardEnchantment.ember,
          emberTier: 3,
        );
        const plainCard = PlayingCard(
          id: 'plain_1',
          suit: CardSuit.club,
          rank: CardRank.four,
        );

        final pHuman = const PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 6,
          permanentDeck: [emberT1, plainCard],
          drawPile: [emberT1, plainCard],
          hand: [plainCard],
          blessings: [],
        );
        final pLeft = const PlayerState(
          id: 'ai_1',
          name: '左席',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 6,
          // Ember only in permanentDeck while drawPile is empty (deferred pass)
          permanentDeck: [emberT2],
          drawPile: [],
          hand: [plainCard],
          blessings: [],
        );
        final pTop = const PlayerState(
          id: 'ai_2',
          name: '上席',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 10,
          gold: 6,
          permanentDeck: [emberT3, plainCard],
          drawPile: [emberT3, plainCard],
          hand: [plainCard],
          blessings: [],
        );
        final pRightElim = const PlayerState(
          id: 'ai_3',
          name: '右席',
          seatIndex: 3,
          seatType: SeatType.ai,
          hp: 0,
          gold: 0,
          eliminated: true,
          permanentDeck: [emberT1],
          drawPile: [emberT1],
          hand: [],
          blessings: [],
        );

        expect(TabletopBoard.heldEmberTierFor(pHuman), 1);
        expect(TabletopBoard.heldEmberTierFor(pLeft), 2);
        expect(TabletopBoard.heldEmberTierFor(pTop), 3);
        expect(TabletopBoard.heldEmberTierFor(pRightElim), isNull);
        expect(
          TabletopBoard.heldEmberTierFor(
            pHuman.copyWith(
              permanentDeck: const [plainCard],
              drawPile: const [plainCard],
            ),
          ),
          isNull,
        );

        final standardRaw = GameState(
          config: const GameBalanceConfig(
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 2,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.stepDecision,
          players: [pHuman, pLeft, pTop, pRightElim],
        );

        final blindProjected = StateProjector.projectForViewer(
          standardRaw.copyWith(
            activeRoundModifier: RoundModifierId.blindBoxTable,
          ),
          'human',
        );

        for (final (label, state) in [
          ('standard', standardRaw),
          ('blind_box_projected', blindProjected),
        ]) {
          for (final size in const [Size(800, 360), Size(915, 412)]) {
            final errors = <FlutterErrorDetails>[];
            final prevHandler = FlutterError.onError;
            FlutterError.onError = errors.add;
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            try {
              final container = ProviderContainer(
                overrides: [
                  matchControllerProvider.overrideWith(
                    () => _FixedMatchController(state),
                  ),
                ],
              );
              addTearDown(container.dispose);

              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: container,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const MatchScreen(),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 250));

              for (final (id, tier) in const [
                ('human', 1),
                ('ai_1', 2),
                ('ai_2', 3),
              ]) {
                final badgeFinder = find.byKey(
                  ValueKey('deck_ember_badge_$id'),
                );
                expect(
                  badgeFinder,
                  findsOneWidget,
                  reason:
                      '$label ${size.width.toInt()}x${size.height.toInt()} missing badge for $id',
                );
                expect(
                  find.descendant(
                    of: badgeFinder,
                    matching: find.text('$tier'),
                  ),
                  findsOneWidget,
                );
                expect(
                  find.descendant(
                    of: badgeFinder,
                    matching: find.byType(ChangeGlyphIcon),
                  ),
                  findsOneWidget,
                );
                final containerWidget = tester.widget<Container>(
                  find
                      .descendant(
                        of: badgeFinder,
                        matching: find.byType(Container),
                      )
                      .first,
                );
                final deco = containerWidget.decoration! as BoxDecoration;
                expect(deco.color, EndfieldColors.emberTierColor(tier));
              }

              // Eliminated seat renders no badge at all
              expect(
                find.byKey(const ValueKey('deck_ember_badge_ai_3')),
                findsNothing,
              );

              // Top-of-deck Ember cards must NEVER leak ember.webp card back on any corner deck
              final deckImages = tester.widgetList<Image>(
                find.descendant(
                  of: find.byType(TabletopBoard),
                  matching: find.byType(Image),
                ),
              );
              for (final img in deckImages) {
                final provider = img.image;
                if (provider is AssetImage) {
                  expect(
                    provider.assetName,
                    isNot(contains('enchantments/ember.webp')),
                    reason:
                        'Corner draw deck must keep normal_back.jpg and never leak ember.webp ($label)',
                  );
                }
              }

              expect(
                errors,
                isEmpty,
                reason:
                    'Unexpected FlutterError on $label ${size.width.toInt()}x${size.height.toInt()}: '
                    '${errors.map((e) => e.exceptionAsString()).join('\n')}',
              );
            } finally {
              FlutterError.onError = prevHandler;
              tester.view.resetPhysicalSize();
            }
          }
        }
      },
    );
  });

  group('T1 Round Step Cap Top Bar & Status Indicators', () {
    GameState buildStepCapUiState({
      required MatchFormat format,
      required int roundNumber,
      required int stepNumber,
      bool humanStood = false,
      RoundModifierId? modifier,
    }) {
      const sampleHand = [
        PlayingCard(id: 'sc_h1', suit: CardSuit.heart, rank: CardRank.seven),
        PlayingCard(id: 'sc_h2', suit: CardSuit.spade, rank: CardRank.five),
      ];
      const sampleDeck = [
        PlayingCard(id: 'sc_d1', suit: CardSuit.club, rank: CardRank.four),
        PlayingCard(id: 'sc_d2', suit: CardSuit.diamond, rank: CardRank.six),
      ];
      return GameState(
        config: GameBalanceConfig(
          matchFormat: format,
          enableRoundModifiers: modifier != null,
        ),
        aiDifficulty: AiDifficulty.normal,
        roundNumber: roundNumber,
        stepNumber: stepNumber,
        startingPlayerIndex: 0,
        activePointerSeatIndex: 0,
        phase: GamePhase.stepDecision,
        activeRoundModifier: modifier,
        players: [
          PlayerState(
            id: 'human',
            name: '管理员',
            seatIndex: 0,
            seatType: SeatType.human,
            hp: 10,
            gold: 6,
            permanentDeck: const [...sampleHand, ...sampleDeck],
            drawPile: sampleDeck,
            hand: sampleHand,
            stood: humanStood,
            blessings: const [],
          ),
          const PlayerState(
            id: 'ai_1',
            name: '塞什卡信使',
            seatIndex: 1,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: sampleDeck,
            drawPile: sampleDeck,
            hand: sampleHand,
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_2',
            name: '卡兹戴尔巫师',
            seatIndex: 2,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: sampleDeck,
            drawPile: sampleDeck,
            hand: sampleHand,
            blessings: [],
          ),
          const PlayerState(
            id: 'ai_3',
            name: '佩丽卡助手',
            seatIndex: 3,
            seatType: SeatType.ai,
            hp: 10,
            gold: 5,
            permanentDeck: sampleDeck,
            drawPile: sampleDeck,
            hand: sampleHand,
            blessings: [],
          ),
        ],
      );
    }

    testWidgets(
      'Top bar switches cleanly across step 17, 18, and 21 in both survival and points formats with zero overflow at 800x360',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        Future<void> pumpState(GameState s, String scopeKey) async {
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          final container = ProviderContainer(
            overrides: [
              matchControllerProvider.overrideWith(
                () => _FixedMatchController(s),
              ),
            ],
          );
          addTearDown(container.dispose);

          try {
            await tester.pumpWidget(
              UncontrolledProviderScope(
                key: ValueKey(scopeKey),
                container: container,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildEndfieldTheme(),
                  home: const EnchantmentClockScope(
                    pinnedPhase: 0.25,
                    child: MatchScreen(),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 220));
            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError for $scopeKey at 800x360: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
          } finally {
            FlutterError.onError = prevHandler;
          }
        }

        // 1. Survival mode: step 17 -> concise label, normal border, standard status
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.survival,
            roundNumber: 2,
            stepNumber: 17,
          ),
          'surv_17',
        );
        expect(find.text('2轮  第17回合'), findsOneWidget);
        expect(find.text('决策阶段'), findsOneWidget);
        expect(find.text('终局回合（本回合后全员强制停牌）'), findsNothing);
        final surv17Box = tester.widget<Container>(
          find.byKey(const ValueKey('top_bar_round_step_badge')),
        );
        expect(
          ((surv17Box.decoration! as BoxDecoration).border! as Border)
              .top
              .color,
          EndfieldColors.borderBright,
        );

        // 2. Survival mode: step 18 -> warning fraction + yellowDark border
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.survival,
            roundNumber: 2,
            stepNumber: 18,
          ),
          'surv_18',
        );
        expect(find.text('2轮  第18/21回合'), findsOneWidget);
        expect(find.text('决策阶段'), findsOneWidget);
        expect(find.text('终局回合（本回合后全员强制停牌）'), findsNothing);
        final surv18Box = tester.widget<Container>(
          find.byKey(const ValueKey('top_bar_round_step_badge')),
        );
        expect(
          ((surv18Box.decoration! as BoxDecoration).border! as Border)
              .top
              .color,
          EndfieldColors.yellowDark,
        );

        // 3. Survival mode: step 21 (actionable) -> magenta highlight + final step status text
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.survival,
            roundNumber: 2,
            stepNumber: 21,
            modifier: RoundModifierId.goldTide,
          ),
          'surv_21',
        );
        final surv21Text = tester.widget<Text>(find.text('2轮  末回合 21/21'));
        expect(surv21Text.style?.color, EndfieldColors.magenta);
        expect(find.text('终局回合（本回合后全员强制停牌）'), findsOneWidget);
        final surv21Box = tester.widget<Container>(
          find.byKey(const ValueKey('top_bar_round_step_badge')),
        );
        expect(
          ((surv21Box.decoration! as BoxDecoration).border! as Border)
              .top
              .color,
          EndfieldColors.magenta,
        );

        // 4. Survival mode: step 21 when local player already stood -> shows waiting status instead
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.survival,
            roundNumber: 2,
            stepNumber: 21,
            humanStood: true,
          ),
          'surv_21_stood',
        );
        expect(find.text('2轮  末回合 21/21'), findsOneWidget);
        expect(find.text('等待对手完成本轮...'), findsOneWidget);
        expect(find.text('终局回合（本回合后全员强制停牌）'), findsNothing);

        // 5. Points mode (final double round 7/8 + active modifier stress test at 800x360):
        // step 17 -> 第17回合
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.points,
            roundNumber: 7,
            stepNumber: 17,
            modifier: RoundModifierId.spadeAssassin,
          ),
          'pts_17',
        );
        expect(find.text('第 7 / 8 轮'), findsOneWidget);
        expect(find.text('第17回合'), findsOneWidget);
        expect(find.text('决策阶段'), findsOneWidget);

        // step 18 -> 第18/21回合 + yellowDark border
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.points,
            roundNumber: 7,
            stepNumber: 18,
            modifier: RoundModifierId.spadeAssassin,
          ),
          'pts_18',
        );
        expect(find.text('第 7 / 8 轮'), findsOneWidget);
        expect(find.text('第18/21回合'), findsOneWidget);
        expect(find.text('决策阶段'), findsOneWidget);
        final pts18Box = tester.widget<Container>(
          find.byKey(const ValueKey('top_bar_round_step_badge')),
        );
        expect(
          ((pts18Box.decoration! as BoxDecoration).border! as Border).top.color,
          EndfieldColors.yellowDark,
        );

        // step 21 -> 末回合 21/21 + magenta border + final step status text
        await pumpState(
          buildStepCapUiState(
            format: MatchFormat.points,
            roundNumber: 7,
            stepNumber: 21,
            modifier: RoundModifierId.spadeAssassin,
          ),
          'pts_21',
        );
        expect(find.text('第 7 / 8 轮'), findsOneWidget);
        final pts21Text = tester.widget<Text>(find.text('末回合 21/21'));
        expect(pts21Text.style?.color, EndfieldColors.magenta);
        expect(find.text('终局回合（本回合后全员强制停牌）'), findsOneWidget);
        final pts21Box = tester.widget<Container>(
          find.byKey(const ValueKey('top_bar_round_step_badge')),
        );
        expect(
          ((pts21Box.decoration! as BoxDecoration).border! as Border).top.color,
          EndfieldColors.magenta,
        );
      },
    );
  });

  group('T3b Blind Box Per-Seat Wave Reveal & UI Coexistence', () {
    TriggerEvent makeBlindRevealEvent({
      required String id,
      required PlayerState player,
      required int basePoints,
      required int limit,
      int extraPoints = 0,
    }) {
      return TriggerEvent(
        id: id,
        seatIndex: player.seatIndex,
        playerId: player.id,
        playerName: player.name,
        timing: TriggerTiming.settlement,
        sourceName: '盲盒揭晓',
        sourceSubtitle: '异变 · 逐席亮牌',
        modifierId: RoundModifierId.blindBoxTable,
        effects: player.busted
            ? [
                TriggerEffectItem(
                  icon: TriggerEffectIcon.bust,
                  label: '本轮已爆牌 · 翻开 ${player.hand.length} 张手牌',
                ),
              ]
            : [
                TriggerEffectItem(
                  icon: TriggerEffectIcon.scoreSet,
                  label: '亮牌基础点数 $basePoints / 上限 $limit',
                ),
                if (extraPoints > 0)
                  TriggerEffectItem(
                    icon: TriggerEffectIcon.extraUp,
                    label: '已有额外点数 +$extraPoints',
                  ),
              ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: player.seatIndex,
            playerId: player.id,
            snapshot: VisualSeatSnapshot(
              currentPoints: player.busted ? 0 : basePoints,
              pointLimit: limit,
              extraPoints: player.busted ? 0 : extraPoints,
              busted: player.busted,
            ),
          ),
        ],
      );
    }

    testWidgets(
      'Opponent blind reveal plays Phase 1 staggered wave (ember disguised back, anti-spoiler dial/feed) then Phase 2 real points while next seat stays hidden',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const ai1Hand = [
          PlayingCard(id: 'r1_c0', suit: CardSuit.heart, rank: CardRank.four),
          PlayingCard(
            id: 'r1_c1',
            suit: CardSuit.spade,
            rank: CardRank.five,
            enchantment: CardEnchantment.ember,
            emberTier: 2,
          ),
          PlayingCard(
            id: 'r1_c2',
            suit: CardSuit.diamond,
            rank: CardRank.seven,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(
            id: 'r1_c3',
            suit: CardSuit.club,
            rank: CardRank.three,
            enchantment: CardEnchantment.multicolor,
          ),
        ];
        const ai2MaskedHand = [
          PlayingCard(
            id: 'r2_c0',
            suit: CardSuit.spade,
            rank: CardRank.two,
            enchantment: CardEnchantment.kingdom,
            isBlindHidden: true,
          ),
        ];
        const humanHand = [
          PlayingCard(id: 'rh_c0', suit: CardSuit.club, rank: CardRank.ten),
          PlayingCard(id: 'rh_c1', suit: CardSuit.heart, rank: CardRank.eight),
        ];

        final ai1 = PlayerState(
          id: 'ai_1',
          name: '塞什卡信使',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: ai1Hand,
          hand: ai1Hand,
          stood: true,
          permanentExtraPoints: 3,
          blessings: const [],
        );
        final ai2 = const PlayerState(
          id: 'ai_2',
          name: '卡兹戴尔巫师',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 10,
          gold: 4,
          permanentDeck: [
            PlayingCard(
              id: 'r2_c0',
              suit: CardSuit.heart,
              rank: CardRank.king,
              enchantment: CardEnchantment.kingdom,
            ),
          ],
          hand: ai2MaskedHand,
          stood: true,
          blessings: [],
        );
        final human = const PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 6,
          permanentDeck: humanHand,
          hand: humanHand,
          stood: true,
          blessings: [],
        );
        final ai3 = const PlayerState(
          id: 'ai_3',
          name: '佩丽卡助手',
          seatIndex: 3,
          seatType: SeatType.ai,
          hp: 10,
          gold: 4,
          permanentDeck: [],
          hand: [],
          stood: true,
          blessings: [],
        );

        final revealEv = makeBlindRevealEvent(
          id: 'ev_blind_ai1',
          player: ai1,
          basePoints: 19,
          limit: 21,
          extraPoints: 3,
        );

        final phase1State = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 4,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 1,
          phase: GamePhase.settlingEffects,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          blindRevealedPlayerIds: const ['human', 'ai_1'],
          settleQueue: const [2, 3],
          settledScores: const {
            'human': SettledScoreSnapshot(
              basePoints: 18,
              extraPoints: 0,
              finalPoints: 18,
              triggeredNotes: [],
            ),
          },
          lastDispatchEvents: [revealEv],
          activePlaybackEvent: revealEv,
          playbackEffectApplied: false,
          playbackSeatSnapshots: const {
            'human': VisualSeatSnapshot(
              currentPoints: 18,
              pointLimit: 21,
              extraPoints: 0,
              busted: false,
            ),
            'ai_1': VisualSeatSnapshot(
              currentPoints: 0,
              pointLimit: 21,
              extraPoints: 0,
              busted: false,
            ),
          },
          players: [human, ai1, ai2, ai3],
        );

        final ctrl = _ShopAnimTestController(phase1State);
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );

        // Frame 0 (Phase 1 start): all 4 cards start face-down with proper blind backs (ember disguised as normal!)
        final c0Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_r1_c0')),
        );
        final c1Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_r1_c1')),
        );
        final c2Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_r1_c2')),
        );
        final c3Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_r1_c3')),
        );
        expect(c0Start.faceUp, isFalse);
        expect(c0Start.backEnchantment, isNull);
        expect(c1Start.faceUp, isFalse);
        expect(
          c1Start.backEnchantment,
          isNull,
          reason: 'Ember card must disguise as normal card back before flip',
        );
        // Verify the rendered Image inside Ember's disguised back is normal_back.jpg (never ember.webp!)
        final c1BackImage = tester.widget<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('ai_1_r1_c1')),
            matching: find.byType(Image),
          ),
        );
        expect(
          (c1BackImage.image as AssetImage).assetName,
          'assets/cards/normal_back.jpg',
        );
        expect(c2Start.faceUp, isFalse);
        expect(c2Start.backEnchantment, CardEnchantment.gold);
        expect(c3Start.faceUp, isFalse);
        expect(c3Start.backEnchantment, CardEnchantment.multicolor);

        // Phase 1 dial & right-rail anti-spoiler checks
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_2')),
          findsOneWidget,
        );
        expect(find.text('盲盒揭晓'), findsOneWidget);
        expect(find.text('翻开暗置手牌，揭晓真实点数...'), findsOneWidget);
        expect(find.text('亮牌基础点数 19 / 上限 21'), findsNothing);

        // Mid-wave (260ms at 1x = 50% of 520ms): staggered left-to-right split!
        await tester.pump(const Duration(milliseconds: 260));
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_r1_c0')),
              )
              .faceUp,
          isTrue,
        );
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_r1_c1')),
              )
              .faceUp,
          isTrue,
        );
        final c2Mid = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_r1_c2')),
        );
        final c3Mid = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_r1_c3')),
        );
        expect(c2Mid.faceUp, isFalse);
        expect(c2Mid.backEnchantment, CardEnchantment.gold);
        expect(c3Mid.faceUp, isFalse);
        expect(c3Mid.backEnchantment, CardEnchantment.multicolor);
        // Dial & feed remain unspoiled mid-wave
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_1')),
          findsOneWidget,
        );
        expect(find.text('翻开暗置手牌，揭晓真实点数...'), findsOneWidget);

        // End of Phase 1 animation (550ms): all 4 cards face-up, dial still holds ?? until Phase 2
        await tester.pump(const Duration(milliseconds: 290));
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_r1_c3')),
              )
              .faceUp,
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_1')),
          findsOneWidget,
        );

        // Phase 2 applied: dial lifts ??/+?? to real 19/+3, feed shows real score, ai_2 stays hidden!
        ctrl.pushState(
          phase1State.copyWith(
            playbackEffectApplied: true,
            playbackSeatSnapshots: const {
              'human': VisualSeatSnapshot(
                currentPoints: 18,
                pointLimit: 21,
                extraPoints: 0,
                busted: false,
              ),
              'ai_1': VisualSeatSnapshot(
                currentPoints: 19,
                pointLimit: 21,
                extraPoints: 3,
                busted: false,
              ),
            },
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_1')),
          findsNothing,
        );
        expect(find.text('19'), findsWidgets);
        expect(find.text('+3'), findsOneWidget);
        expect(find.text('亮牌基础点数 19 / 上限 21'), findsOneWidget);
        expect(find.text('已有额外点数 +3'), findsOneWidget);

        // Next unrevealed seat ai_2 remains face-down & ??
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_2_r2_c0')),
              )
              .faceUp,
          isFalse,
        );
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_2')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Busted opponent keeps red 爆 without flashing digits, self seat stays face-up, and 0-card/1-card seats flip safely',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const human = PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 5,
          permanentDeck: [
            PlayingCard(id: 'sh_0', suit: CardSuit.heart, rank: CardRank.ten),
            PlayingCard(id: 'sh_1', suit: CardSuit.spade, rank: CardRank.nine),
          ],
          hand: [
            PlayingCard(id: 'sh_0', suit: CardSuit.heart, rank: CardRank.ten),
            PlayingCard(id: 'sh_1', suit: CardSuit.spade, rank: CardRank.nine),
          ],
          stood: true,
          blessings: [],
        );
        const ai1Single = PlayerState(
          id: 'ai_1',
          name: '塞什卡信使',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: [
            PlayingCard(id: 's1_0', suit: CardSuit.club, rank: CardRank.king),
          ],
          hand: [
            PlayingCard(id: 's1_0', suit: CardSuit.club, rank: CardRank.king),
          ],
          stood: true,
          blessings: [],
        );
        const ai2Busted = PlayerState(
          id: 'ai_2',
          name: '卡兹戴尔巫师',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: [
            PlayingCard(id: 's2_0', suit: CardSuit.heart, rank: CardRank.king),
            PlayingCard(
              id: 's2_1',
              suit: CardSuit.diamond,
              rank: CardRank.queen,
            ),
            PlayingCard(id: 's2_2', suit: CardSuit.spade, rank: CardRank.five),
          ],
          hand: [
            PlayingCard(id: 's2_0', suit: CardSuit.heart, rank: CardRank.king),
            PlayingCard(
              id: 's2_1',
              suit: CardSuit.diamond,
              rank: CardRank.queen,
            ),
            PlayingCard(id: 's2_2', suit: CardSuit.spade, rank: CardRank.five),
          ],
          busted: true,
          blessings: [],
        );
        const ai3Empty = PlayerState(
          id: 'ai_3',
          name: '佩丽卡助手',
          seatIndex: 3,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: [],
          hand: [],
          stood: true,
          blessings: [],
        );

        final selfRevealEv = makeBlindRevealEvent(
          id: 'ev_self_reveal',
          player: human,
          basePoints: 19,
          limit: 21,
        );

        final baseState = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 2,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          blindRevealedPlayerIds: const ['human'],
          lastDispatchEvents: [selfRevealEv],
          activePlaybackEvent: selfRevealEv,
          playbackEffectApplied: false,
          players: const [human, ai1Single, ai2Busted, ai3Empty],
        );

        final ctrl = _ShopAnimTestController(baseState);
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );

        // 1. Self reveal wave: cards stay face-up throughout and feed shows self copy in Phase 1
        expect(find.text('向全桌公开本轮手牌'), findsOneWidget);
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('human_sh_0')),
              )
              .faceUp,
          isTrue,
        );
        await tester.pump(const Duration(milliseconds: 260));
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('human_sh_1')),
              )
              .faceUp,
          isTrue,
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);

        // 2. Single-card opponent seat: flips cleanly from back -> front without division by zero
        final singleEv = makeBlindRevealEvent(
          id: 'ev_single_ai1',
          player: ai1Single,
          basePoints: 10,
          limit: 21,
        );
        ctrl.pushState(
          baseState.copyWith(
            activePointerSeatIndex: 1,
            blindRevealedPlayerIds: const ['human', 'ai_1'],
            lastDispatchEvents: [singleEv],
            activePlaybackEvent: singleEv,
            playbackEffectApplied: false,
          ),
        );
        await tester.pump();
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_s1_0')),
              )
              .faceUp,
          isFalse,
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_s1_0')),
              )
              .faceUp,
          isTrue,
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);

        // 3. Busted opponent seat: dial stays red 爆 throughout Phase 1 & Phase 2 (never flashes ?? or 25)
        final bustedEv = makeBlindRevealEvent(
          id: 'ev_busted_ai2',
          player: ai2Busted,
          basePoints: 0,
          limit: 21,
        );
        ctrl.pushState(
          baseState.copyWith(
            activePointerSeatIndex: 2,
            blindRevealedPlayerIds: const ['human', 'ai_1', 'ai_2'],
            lastDispatchEvents: [bustedEv],
            activePlaybackEvent: bustedEv,
            playbackEffectApplied: false,
            playbackSeatSnapshots: const {
              'ai_2': VisualSeatSnapshot(
                currentPoints: 0,
                pointLimit: 21,
                extraPoints: 0,
                busted: true,
              ),
            },
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('dial_blind_extra_ai_2')),
          findsNothing,
        );
        expect(find.text('爆'), findsWidgets);
        expect(find.text('25'), findsNothing);
        await tester.pump(const Duration(milliseconds: 260));
        expect(find.text('爆'), findsWidgets);
        expect(find.text('25'), findsNothing);

        ctrl.pushState(
          baseState.copyWith(
            activePointerSeatIndex: 2,
            blindRevealedPlayerIds: const ['human', 'ai_1', 'ai_2'],
            lastDispatchEvents: [bustedEv],
            activePlaybackEvent: bustedEv,
            playbackEffectApplied: true,
            playbackSeatSnapshots: const {
              'ai_2': VisualSeatSnapshot(
                currentPoints: 0,
                pointLimit: 21,
                extraPoints: 0,
                busted: true,
              ),
            },
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('爆'), findsWidgets);
        expect(find.text('本轮已爆牌 · 翻开 3 张手牌'), findsOneWidget);
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_2_s2_2')),
              )
              .faceUp,
          isTrue,
        );

        // 4. Empty 0-card opponent seat: runs cleanly with zero bounds/divide-by-zero errors
        final emptyEv = makeBlindRevealEvent(
          id: 'ev_empty_ai3',
          player: ai3Empty,
          basePoints: 0,
          limit: 21,
        );
        ctrl.pushState(
          baseState.copyWith(
            activePointerSeatIndex: 3,
            blindRevealedPlayerIds: const ['human', 'ai_1', 'ai_2', 'ai_3'],
            lastDispatchEvents: [emptyEv],
            activePlaybackEvent: emptyEv,
            playbackEffectApplied: false,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Blind reveal preserves pre-delete/pre-mutation original hand when coexisting with 7的膨胀 and 众魂',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // Original cards before 7的膨胀 & 众魂
        const cSevenOrig = PlayingCard(
          id: 'co_c0',
          suit: CardSuit.spade,
          rank: CardRank.seven,
        );
        const cNonSeven1 = PlayingCard(
          id: 'co_c1',
          suit: CardSuit.heart,
          rank: CardRank.five,
        );
        const cNonSeven2 = PlayingCard(
          id: 'co_c2',
          suit: CardSuit.diamond,
          rank: CardRank.four,
        );
        const cSevenMutated = PlayingCard(
          id: 'co_c0',
          suit: CardSuit.spade,
          rank: CardRank.seven,
          enchantment: CardEnchantment.gold,
        );
        const cNonSeven2Mutated = PlayingCard(
          id: 'co_c2',
          suit: CardSuit.diamond,
          rank: CardRank.four,
          enchantment: CardEnchantment.multicolor,
        );

        // Authoritative player.hand post-onSettlePlayer still carries non-7 cards
        // (until 7的膨胀 destroy event plays) and post-众魂 mutations (masked by cardMutations.before!)
        const ai1 = PlayerState(
          id: 'ai_1',
          name: '塞什卡信使',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: [cSevenMutated],
          hand: [cSevenMutated, cNonSeven1, cNonSeven2Mutated],
          stood: true,
          blessings: [
            OwnedBlessing(id: BlessingId.qiDePengZhang),
            OwnedBlessing(id: BlessingId.zhongHun),
          ],
        );

        final evReveal = makeBlindRevealEvent(
          id: 'ev_co_reveal',
          player: ai1,
          basePoints: 16,
          limit: 21,
        );
        final evExpand = TriggerEvent(
          id: 'ev_co_expand',
          seatIndex: 1,
          playerId: 'ai_1',
          playerName: '塞什卡信使',
          timing: TriggerTiming.settlement,
          sourceName: '7的膨胀',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.qiDePengZhang,
          removedCardIds: const ['co_c1', 'co_c2'],
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.card,
              label: '删除 2 张非 7 手牌',
            ),
          ],
        );
        final evZhongHun = TriggerEvent(
          id: 'ev_co_zhonghun',
          seatIndex: 1,
          playerId: 'ai_1',
          playerName: '塞什卡信使',
          timing: TriggerTiming.settlement,
          sourceName: '众魂',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.zhongHun,
          cardMutations: const [
            CardMutationRecord(before: cSevenOrig, after: cSevenMutated),
            CardMutationRecord(before: cNonSeven2, after: cNonSeven2Mutated),
          ],
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '为手牌随机赋予附术',
            ),
          ],
        );

        final state = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 4,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 1,
          phase: GamePhase.settlingEffects,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          blindRevealedPlayerIds: const ['human', 'ai_1'],
          lastDispatchEvents: [evReveal, evExpand, evZhongHun],
          activePlaybackEvent: evReveal,
          playbackEffectApplied: false,
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 5,
              permanentDeck: [],
              hand: [],
              stood: true,
              blessings: [],
            ),
            ai1,
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: [],
              hand: [],
              stood: true,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: [],
              hand: [],
              stood: true,
              blessings: [],
            ),
          ],
        );

        final ctrl = _ShopAnimTestController(state);
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );

        // During blind reveal Phase 1 start: all 3 original cards present & pre-mutation plain backs (no premature gold/multicolor!)
        final c0Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_co_c0')),
        );
        final c1Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_co_c1')),
        );
        final c2Start = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_co_c2')),
        );
        expect(c0Start.faceUp, isFalse);
        expect(c0Start.backEnchantment, isNull);
        expect(c0Start.card?.enchantment, isNull);
        expect(c1Start.faceUp, isFalse);
        expect(c2Start.faceUp, isFalse);
        expect(c2Start.backEnchantment, isNull);
        expect(c2Start.card?.enchantment, isNull);

        // After blind reveal flip finishes: all 3 cards face-up and STILL pre-mutation & undeleted!
        await tester.pump(const Duration(milliseconds: 560));
        final c0Revealed = tester.widget<PlayingCardWidget>(
          find.byKey(const ValueKey('ai_1_co_c0')),
        );
        expect(c0Revealed.faceUp, isTrue);
        expect(c0Revealed.card?.enchantment, isNull);
        expect(find.byKey(const ValueKey('ai_1_co_c1')), findsOneWidget);
        expect(find.byKey(const ValueKey('ai_1_co_c2')), findsOneWidget);

        // Next: 7的膨胀 plays -> deletes non-7 cards while c0 still stays pre-mutation plain
        ctrl.pushState(
          state.copyWith(
            activePlaybackEvent: evExpand,
            playbackEffectApplied: true,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        expect(find.byKey(const ValueKey('ai_1_co_c1')), findsNothing);
        expect(find.byKey(const ValueKey('ai_1_co_c2')), findsNothing);
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_co_c0')),
              )
              .card
              ?.enchantment,
          isNull,
        );

        // Finally: 众魂 morph plays and finishes -> c0 reveals its gold enchantment!
        ctrl.pushState(
          state.copyWith(
            activePlaybackEvent: evZhongHun,
            playbackEffectApplied: true,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_co_c0')),
              )
              .card
              ?.enchantment,
          CardEnchantment.gold,
        );
      },
    );

    testWidgets(
      'Switching animationSpeed updates _blindRevealController duration and PlayerInfoDialog distinguishes revealed vs unrevealed seats during settlingEffects',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const ai1Hand = [
          PlayingCard(id: 'sp_0', suit: CardSuit.heart, rank: CardRank.four),
          PlayingCard(id: 'sp_1', suit: CardSuit.club, rank: CardRank.five),
          PlayingCard(id: 'sp_2', suit: CardSuit.diamond, rank: CardRank.six),
          PlayingCard(id: 'sp_3', suit: CardSuit.spade, rank: CardRank.three),
        ];
        const ai2Deck = [
          PlayingCard(id: 'sp2_0', suit: CardSuit.spade, rank: CardRank.king),
          PlayingCard(id: 'sp2_1', suit: CardSuit.heart, rank: CardRank.nine),
        ];

        final ai1 = const PlayerState(
          id: 'ai_1',
          name: '塞什卡信使',
          seatIndex: 1,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: ai1Hand,
          drawPile: [
            PlayingCard(id: 'sp_d0', suit: CardSuit.club, rank: CardRank.two),
          ],
          hand: ai1Hand,
          stood: true,
          blessings: [],
        );
        final ai2Unrevealed = const PlayerState(
          id: 'ai_2',
          name: '卡兹戴尔巫师',
          seatIndex: 2,
          seatType: SeatType.ai,
          hp: 10,
          gold: 5,
          permanentDeck: ai2Deck,
          drawPile: [
            PlayingCard(
              id: 'blind_draw_ai_2_0',
              suit: CardSuit.spade,
              rank: CardRank.two,
              isBlindHidden: true,
            ),
          ],
          hand: [
            PlayingCard(
              id: 'sp2_0',
              suit: CardSuit.spade,
              rank: CardRank.two,
              isBlindHidden: true,
            ),
          ],
          stood: true,
          blessings: [],
        );

        final settlingIdle = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 1,
          phase: GamePhase.settlingEffects,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          blindRevealedPlayerIds: const ['human', 'ai_1'],
          players: [
            const PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 5,
              permanentDeck: [],
              hand: [],
              stood: true,
              blessings: [],
            ),
            ai1,
            ai2Unrevealed,
            const PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: [],
              hand: [],
              stood: true,
              blessings: [],
            ),
          ],
        );

        // 1. Test TabletopBoard animationSpeed hot-switch (normal -> fast) updates _blindRevealController.duration
        final revealEvFast = makeBlindRevealEvent(
          id: 'ev_speed_fast',
          player: ai1,
          basePoints: 18,
          limit: 21,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: TabletopBoard(
                gameState: settlingIdle,
                animationSpeed: AnimationSpeed.normal,
                localPlayerId: 'human',
              ),
            ),
          ),
        );
        await tester.pump();

        // Switch to fast (2x -> 260ms total) and start reveal wave
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: TabletopBoard(
                gameState: settlingIdle.copyWith(
                  lastDispatchEvents: [revealEvFast],
                  activePlaybackEvent: revealEvFast,
                  playbackEffectApplied: false,
                ),
                animationSpeed: AnimationSpeed.fast,
                localPlayerId: 'human',
              ),
            ),
          ),
        );
        // At 280ms under 2x (260ms total), ALL 4 cards must have finished flipping (at 1x 520ms, sp_3 would still be face-down!)
        await tester.pump(const Duration(milliseconds: 280));
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_sp_3')),
              )
              .faceUp,
          isTrue,
        );

        // Switch to slow (0.5x -> 1040ms total) and trigger a fresh reveal event
        final revealEvSlow = makeBlindRevealEvent(
          id: 'ev_speed_slow',
          player: ai1,
          basePoints: 18,
          limit: 21,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: TabletopBoard(
                gameState: settlingIdle.copyWith(
                  lastDispatchEvents: [revealEvSlow],
                  activePlaybackEvent: revealEvSlow,
                  playbackEffectApplied: false,
                ),
                animationSpeed: AnimationSpeed.slow,
                localPlayerId: 'human',
              ),
            ),
          ),
        );
        // At 300ms under 0.5x (1040ms total, progress ≈ 0.288), card 3 hasn't even started flipping yet!
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          tester
              .widget<PlayingCardWidget>(
                find.byKey(const ValueKey('ai_1_sp_3')),
              )
              .faceUp,
          isFalse,
        );

        // 2. Test PlayerInfoDialog distinguishes revealed (ai_1) vs unrevealed (ai_2) during settlingEffects
        final ctrl = _ShopAnimTestController(settlingIdle);
        final container = ProviderContainer(
          overrides: [matchControllerProvider.overrideWith(() => ctrl)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: MatchScreen(),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));

        // Tap revealed ai_1 -> real score 18, no 盲盒隐藏, deck tab shows 未抽 1
        await tester.tap(find.text('塞什卡信使'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.text('盲盒隐藏'), findsNothing);
        expect(find.text('18'), findsWidgets);
        await tester.tap(find.text('牌库'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.textContaining('未抽 1'), findsOneWidget);

        // Close & tap unrevealed ai_2 -> still redacted (盲盒隐藏, hand face-down, deck hides 未抽)
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.text('卡兹戴尔巫师'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(find.text('盲盒隐藏'), findsOneWidget);
        await tester.tap(find.text('手牌 (1)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.textContaining('结算前保持暗置'), findsOneWidget);
        await tester.tap(find.text('牌库'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.textContaining('未抽'), findsNothing);
        expect(find.text('总计 2 张'), findsOneWidget);
      },
    );
  });

  group('Reverie P3 UI: Shop suit badges, retrospect new limit, settlement ember cooling & rules copy', () {
    testWidgets(
      'Shop bottom bar shows chosen suit badges & tooltips for both classic suit blessings and 《“归一”》 on 800x360 and 915x412',
      (tester) async {
        for (final size in const [Size(800, 360), Size(915, 412)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;

          try {
            const sampleDeck = [
              PlayingCard(id: 'sd1', suit: CardSuit.heart, rank: CardRank.six),
              PlayingCard(id: 'sd2', suit: CardSuit.spade, rank: CardRank.five),
            ];
            final state = GameState(
              config: const GameBalanceConfig(
                cardPoolMode: CardPoolMode.reverie,
                enableRoundModifiers: true,
              ),
              aiDifficulty: AiDifficulty.normal,
              roundNumber: 3,
              stepNumber: 1,
              startingPlayerIndex: 0,
              activePointerSeatIndex: 0,
              phase: GamePhase.shop,
              players: [
                PlayerState(
                  id: 'human',
                  name: '管理员',
                  seatIndex: 0,
                  seatType: SeatType.human,
                  hp: 10,
                  gold: 15,
                  permanentDeck: sampleDeck,
                  drawPile: sampleDeck,
                  blessings: const [
                    OwnedBlessing(
                      id: BlessingId.bianXing,
                      chosenSuit: CardSuit.heart,
                    ),
                    OwnedBlessing(
                      id: BlessingId.zhuangDa,
                      chosenSuit: CardSuit.spade,
                    ),
                    OwnedBlessing(id: BlessingId.jiQun),
                    OwnedBlessing(
                      id: BlessingId.guiYi,
                      chosenSuit: CardSuit.club,
                    ),
                    OwnedBlessing(id: BlessingId.jinBenWei),
                  ],
                  shopState: const ShopState(
                    blessingDiscountActive: false,
                    refreshesDone: 0,
                    ready: false,
                    slots: [
                      ShopSlot(
                        slotIndex: 0,
                        kind: ShopItemKind.blessing,
                        blessingId: BlessingId.fenZhi,
                        basePrice: 6,
                        purchased: false,
                      ),
                      ShopSlot(
                        slotIndex: 1,
                        kind: ShopItemKind.cardPack,
                        cardPackType: CardPackType.heart,
                        basePrice: 1,
                        purchased: false,
                      ),
                    ],
                  ),
                ),
                const PlayerState(
                  id: 'ai_1',
                  name: '塞什卡信使',
                  seatIndex: 1,
                  seatType: SeatType.ai,
                  hp: 10,
                  gold: 5,
                  permanentDeck: sampleDeck,
                  drawPile: sampleDeck,
                  blessings: [],
                ),
                const PlayerState(
                  id: 'ai_2',
                  name: '卡兹戴尔巫师',
                  seatIndex: 2,
                  seatType: SeatType.ai,
                  hp: 10,
                  gold: 5,
                  permanentDeck: sampleDeck,
                  drawPile: sampleDeck,
                  blessings: [],
                ),
                const PlayerState(
                  id: 'ai_3',
                  name: '佩丽卡助手',
                  seatIndex: 3,
                  seatType: SeatType.ai,
                  hp: 10,
                  gold: 5,
                  permanentDeck: sampleDeck,
                  drawPile: sampleDeck,
                  blessings: [],
                ),
              ],
            );
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(state),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  theme: buildEndfieldTheme(),
                  home: const EnchantmentClockScope(
                    pinnedPhase: 0.2,
                    child: MatchScreen(),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 250));

            // Pure icon slots: no corner suit badge overlay, Tooltip preserves chosen suit info
            expect(
              find.byKey(const ValueKey('shop_blessing_slot_bianXing')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_slot_zhuangDa')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_slot_guiYi')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_suit_badge_bianXing')),
              findsNothing,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_suit_badge_zhuangDa')),
              findsNothing,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_suit_badge_guiYi')),
              findsNothing,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_suit_badge_jiQun')),
              findsNothing,
            );
            expect(
              find.byKey(const ValueKey('shop_blessing_suit_badge_jinBenWei')),
              findsNothing,
            );

            final bianXingTooltip = tester.widget<Tooltip>(
              find.ancestor(
                of: find.byKey(const ValueKey('shop_blessing_slot_bianXing')),
                matching: find.byType(Tooltip),
              ),
            );
            expect(bianXingTooltip.message, contains('（已选：红桃♥）'));

            final guiYiTooltip = tester.widget<Tooltip>(
              find.ancestor(
                of: find.byKey(const ValueKey('shop_blessing_slot_guiYi')),
                matching: find.byType(Tooltip),
              ),
            );
            expect(guiYiTooltip.message, contains('（已选：梅花♣）'));

            final jiQunTooltip = tester.widget<Tooltip>(
              find.ancestor(
                of: find.byKey(const ValueKey('shop_blessing_slot_jiQun')),
                matching: find.byType(Tooltip),
              ),
            );
            expect(jiQunTooltip.message, isNot(contains('已选：')));

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on shop suit badges ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );

    testWidgets(
      'InteractionOverlay retrospect keep preview reflects boosted keepPreview.pointLimit for 《协同作战》 (+4) and 《聚沙成塔》 (+1)',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const hand = [
          PlayingCard(id: 'h1', suit: CardSuit.spade, rank: CardRank.three),
          PlayingCard(id: 'h2', suit: CardSuit.heart, rank: CardRank.four),
          PlayingCard(id: 'h3', suit: CardSuit.club, rank: CardRank.five),
          PlayingCard(id: 'h4', suit: CardSuit.diamond, rank: CardRank.five),
          PlayingCard(id: 'h5', suit: CardSuit.heart, rank: CardRank.three),
        ]; // total = 20 / 21
        const revealed = PlayingCard(
          id: 'rev_s3',
          suit: CardSuit.spade,
          rank: CardRank.three,
          enchantment: CardEnchantment.retrospect,
        ); // keeping triggers 协同作战 (+4) + 聚沙成塔 (+1) -> 23 / 26 (not busted!)

        const interaction = PendingInteraction(
          id: 'retro_boosted_limit',
          kind: PendingInteractionKind.retrospectDiscard,
          title: '附术·回溯',
          subtitle: '抽到了 ♠3，是否丢弃这张牌？',
          cardCandidates: [revealed],
        );

        final human = PlayerState(
          id: 'human',
          name: '管理员',
          seatIndex: 0,
          seatType: SeatType.human,
          hp: 10,
          gold: 5,
          permanentDeck: const [...hand, revealed],
          drawPile: const [],
          hand: hand,
          blessings: const [
            OwnedBlessing(id: BlessingId.xieTongZuoZhan),
            OwnedBlessing(id: BlessingId.juShaChengTa),
          ],
          pendingInteractions: const [interaction],
        );
        final state = GameState(
          config: const GameBalanceConfig(
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 4,
          stepNumber: 5,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.resolvingStep,
          players: [
            human,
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
        final controller = _FixedMatchController(state);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.25,
              child: Scaffold(
                body: InteractionOverlay(
                  interaction: interaction,
                  player: human,
                  gameState: state,
                  controller: controller,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('若保留：点数变为 23 / 26（上限 +5）'), findsOneWidget);
        expect(find.textContaining('将触发爆牌'), findsNothing);
        expect(find.textContaining('协同作战'), findsNothing);
        expect(find.textContaining('聚沙成塔'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SettlementOverlay renders clean 4-row modal without ember cooling bar on 800x360 and 915x412',
      (tester) async {
        const sampleHand = [
          PlayingCard(id: 'sh1', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(id: 'sh2', suit: CardSuit.spade, rank: CardRank.nine),
        ];
        const results = [
          PlayerRoundResult(
            playerId: 'human',
            playerName: '管理员',
            rank: 1,
            busted: false,
            basePoints: 19,
            extraPoints: 6,
            finalPoints: 25,
            pointLimit: 21,
            hpDelta: 0,
            hpAfter: 10,
            goldDelta: 6,
            pointsDelta: 5,
            pointsAfter: 13,
            rankPointsDelta: 4,
            bonusPointsDelta: 1,
            handSnapshot: sampleHand,
            notes: [],
          ),
          PlayerRoundResult(
            playerId: 'ai_1',
            playerName: '塞什卡信使',
            rank: 2,
            busted: false,
            basePoints: 19,
            extraPoints: 2,
            finalPoints: 21,
            pointLimit: 21,
            hpDelta: 0,
            hpAfter: 10,
            goldDelta: 5,
            pointsDelta: 2,
            pointsAfter: 8,
            rankPointsDelta: 2,
            handSnapshot: sampleHand,
            notes: [],
          ),
          PlayerRoundResult(
            playerId: 'ai_2',
            playerName: '卡兹戴尔巫师',
            rank: 3,
            busted: false,
            basePoints: 18,
            extraPoints: 0,
            finalPoints: 18,
            pointLimit: 21,
            hpDelta: 0,
            hpAfter: 10,
            goldDelta: 4,
            pointsDelta: 1,
            pointsAfter: 5,
            rankPointsDelta: 1,
            handSnapshot: sampleHand,
            notes: [],
          ),
          PlayerRoundResult(
            playerId: 'ai_3',
            playerName: '佩丽卡助手',
            rank: 4,
            busted: true,
            basePoints: 25,
            extraPoints: 0,
            finalPoints: 25,
            pointLimit: 21,
            hpDelta: 0,
            hpAfter: 10,
            goldDelta: 3,
            pointsDelta: 0,
            pointsAfter: 3,
            rankPointsDelta: 0,
            handSnapshot: sampleHand,
            notes: [],
          ),
        ];

        for (final size in const [Size(800, 360), Size(915, 412)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;

          try {
            await tester.pumpWidget(
              MaterialApp(
                theme: buildEndfieldTheme(),
                home: Scaffold(
                  body: SettlementOverlay(
                    config: const GameBalanceConfig(
                      matchFormat: MatchFormat.points,
                      cardPoolMode: CardPoolMode.reverie,
                      enableRoundModifiers: true,
                    ),
                    settlement: const RoundSettlementRecord(
                      roundNumber: 4,
                      results: results,
                    ),
                    isMatchOver: false,
                    onProceed: () {},
                  ),
                ),
              ),
            );
            await tester.pump();
            expect(
              find.byKey(const Key('settlement_ember_cooling_bar')),
              findsNothing,
            );
            expect(find.text('余烬冷却'), findsNothing);
            expect(find.text('管理员'), findsOneWidget);
            expect(find.text('佩丽卡助手'), findsOneWidget);

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on SettlementOverlay ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );

    testWidgets(
      'TabletopBoard ember cooling holds origin badge & hides target badge in Phase 1, then switches cleanly in Phase 2',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const plainDeck = [
          PlayingCard(id: 'c1', suit: CardSuit.heart, rank: CardRank.seven),
          PlayingCard(id: 'c2', suit: CardSuit.spade, rank: CardRank.eight),
        ];
        const landedTier1Deck = [
          PlayingCard(
            id: 'c3',
            suit: CardSuit.club,
            rank: CardRank.six,
            enchantment: CardEnchantment.ember,
            emberTier: 1,
          ),
          PlayingCard(id: 'c4', suit: CardSuit.diamond, rank: CardRank.nine),
        ];
        const driftEvent = TriggerEvent(
          id: 'ev_cool_ui_1',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.settlement,
          sourceName: '附术·火种',
          sourceSubtitle: '余烬冷却 · 降阶漂移',
          enchantment: CardEnchantment.ember,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '2阶 → 1阶 漂移至 卡兹戴尔巫师',
            ),
          ],
          emberCoolingFromPlayerId: 'human',
          emberCoolingToPlayerId: 'ai_2',
          emberCoolingFromTier: 2,
          emberCoolingToTier: 1,
        );

        // Post-cooling engine state: human already lost Tier-2, ai_2 already gained Tier-1
        final basePostCoolingState = GameState(
          config: const GameBalanceConfig(
            cardPoolMode: CardPoolMode.reverie,
            matchFormat: MatchFormat.points,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 3,
          stepNumber: 3,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 0,
          phase: GamePhase.settlingEffects,
          emberCoolingResolvedThisRound: true,
          lastDispatchEvents: const [driftEvent],
          activePlaybackEvent: driftEvent,
          playbackEffectApplied: false,
          players: const [
            PlayerState(
              id: 'human',
              name: '管理员',
              seatIndex: 0,
              seatType: SeatType.human,
              hp: 10,
              gold: 5,
              permanentDeck: plainDeck,
              drawPile: plainDeck,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: plainDeck,
              drawPile: plainDeck,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: landedTier1Deck,
              drawPile: landedTier1Deck,
              blessings: [],
            ),
            PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 5,
              permanentDeck: plainDeck,
              drawPile: plainDeck,
              blessings: [],
            ),
          ],
        );

        // Verify pure static tier resolver before landing vs after landing
        final phase1Tiers = TabletopBoard.visualEmberTiersFor(
          basePostCoolingState,
        );
        expect(phase1Tiers['human'], 2);
        expect(phase1Tiers['ai_2'], isNull);

        final phase2State = basePostCoolingState.copyWith(
          playbackEffectApplied: true,
        );
        final phase2Tiers = TabletopBoard.visualEmberTiersFor(phase2State);
        expect(phase2Tiers['human'], isNull);
        expect(phase2Tiers['ai_2'], 1);

        // Phase 1 render: human keeps origin badge, ai_2 hides target badge, VFX arc paints
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.2,
              child: Scaffold(
                body: TabletopBoard(gameState: basePostCoolingState),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 240));
        expect(
          find.byKey(const ValueKey('deck_ember_badge_human')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('deck_ember_badge_ai_2')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('ember_cooling_vfx_layer')),
          findsOneWidget,
        );

        // Phase 2 render: origin badge disappears, destination badge lights up with ripple
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.2,
              child: Scaffold(body: TabletopBoard(gameState: phase2State)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.byKey(const ValueKey('deck_ember_badge_human')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('deck_ember_badge_ai_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('ember_cooling_vfx_layer')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Draw-time upgrade pass: holds destination badge hidden during reward & Phase 1
        // WITHOUT resurrecting carrier's already-consumed deck badge, then lights target in Phase 2
        const rewardEv = TriggerEvent(
          id: 'ev_draw_reward',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '附术·火种',
          sourceSubtitle: '1 阶火种拆解奖励',
          enchantment: CardEnchantment.ember,
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +2'),
          ],
        );
        const passEv = TriggerEvent(
          id: 'ev_draw_pass',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.drawEffect,
          sourceName: '附术·火种',
          sourceSubtitle: '火种升至 2 阶传出',
          enchantment: CardEnchantment.ember,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.enchant,
              label: '1阶 → 2阶 传向 卡兹戴尔巫师',
            ),
          ],
          emberCoolingFromPlayerId: 'human',
          emberCoolingToPlayerId: 'ai_2',
          emberCoolingFromTier: 1,
          emberCoolingToTier: 2,
        );
        final drawRewardState = basePostCoolingState.copyWith(
          phase: GamePhase.resolvingStep,
          lastDispatchEvents: const [rewardEv, passEv],
          activePlaybackEvent: rewardEv,
          playbackEffectApplied: true,
        );
        final rewardTiers = TabletopBoard.visualEmberTiersFor(drawRewardState);
        expect(rewardTiers['human'], isNull);
        expect(rewardTiers['ai_2'], isNull);

        final drawPassPhase1 = drawRewardState.copyWith(
          activePlaybackEvent: passEv,
          playbackEffectApplied: false,
        );
        final passPhase1Tiers = TabletopBoard.visualEmberTiersFor(
          drawPassPhase1,
        );
        expect(passPhase1Tiers['human'], isNull);
        expect(passPhase1Tiers['ai_2'], isNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.2,
              child: Scaffold(body: TabletopBoard(gameState: drawPassPhase1)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 240));
        expect(
          find.byKey(const ValueKey('deck_ember_badge_human')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('deck_ember_badge_ai_2')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('ember_cooling_vfx_layer')),
          findsOneWidget,
        );

        final drawPassPhase2 = drawPassPhase1.copyWith(
          playbackEffectApplied: true,
        );
        expect(TabletopBoard.visualEmberTiersFor(drawPassPhase2)['ai_2'], 1);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: EnchantmentClockScope(
              pinnedPhase: 0.2,
              child: Scaffold(body: TabletopBoard(gameState: drawPassPhase2)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.byKey(const ValueKey('deck_ember_badge_ai_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('ember_cooling_vfx_layer')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RulesSettingsScreen left rules sheet reflects Ember round-end cooling, 3-ember Airdrop overload, and Gold Tide final-round ban on 800x360',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const RulesSettingsScreen(),
            ),
          ),
        );
        await tester.pump();

        final rulesList = find.byType(ListView).first;
        await tester.drag(rulesList, const Offset(0, -600));
        await tester.pump();
        await tester.drag(rulesList, const Offset(0, -600));
        await tester.pump();

        expect(find.textContaining('轮末冷却：'), findsOneWidget);
        expect(find.textContaining('全桌临时超载至 3 颗'), findsOneWidget);
        expect(find.textContaining('+2 金、+4 额外点数'), findsOneWidget);
        expect(find.textContaining('「黄金潮汐」与「狂欢夜市」在定轮积分末轮不出现'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _ChangeSpyController extends MatchController {
  _ChangeSpyController(this._initial, {required this.onResolveChange});
  final GameState _initial;
  final void Function(String? cardId, String? optionId) onResolveChange;

  @override
  GameState? build() => _initial;

  @override
  void resolveChange({
    String? targetCardId,
    String? optionId,
    bool skip = false,
  }) {
    onResolveChange(targetCardId, optionId);
  }
}

class _FixedUiMetaTestNotifier extends MatchUiMetaNotifier {
  _FixedUiMetaTestNotifier(this._meta);
  final MatchUiMeta _meta;

  @override
  MatchUiMeta build() => _meta;
}
