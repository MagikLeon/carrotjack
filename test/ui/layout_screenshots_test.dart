@Tags(['screenshots'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:carrotjack/engine/catalog/blessing_catalog.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/round_modifier_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/ui/screens/codex_screen.dart';
import 'package:carrotjack/ui/screens/home_screen.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/screens/rules_settings_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/blessing_badge.dart';
import 'package:carrotjack/ui/widgets/enchantment_clock.dart';
import 'package:carrotjack/ui/widgets/playing_card_widget.dart';

import '../helpers/screenshot_helper.dart';

class _FixedMatchController extends MatchController {
  _FixedMatchController(this._fixedState);
  final GameState _fixedState;

  @override
  GameState? build() => _fixedState;
}

class _FixedUiMetaNotifier extends MatchUiMetaNotifier {
  _FixedUiMetaNotifier(this._fixedMeta);
  final MatchUiMeta _fixedMeta;

  @override
  MatchUiMeta build() => _fixedMeta;
}

List<PlayingCard> _makeSampleHand(String prefix, int count) {
  const ranks = [
    CardRank.ace,
    CardRank.two,
    CardRank.three,
    CardRank.four,
    CardRank.five,
    CardRank.six,
    CardRank.seven,
    CardRank.eight,
    CardRank.nine,
    CardRank.ten,
    CardRank.jack,
    CardRank.queen,
    CardRank.king,
    CardRank.seven,
    CardRank.ace,
  ];
  const suits = CardSuit.values;
  return List.generate(count, (i) {
    final CardEnchantment? ench = switch (i) {
      2 => CardEnchantment.multicolor,
      5 => CardEnchantment.gold,
      9 => CardEnchantment.retrospect,
      12 => CardEnchantment.kingdom,
      _ => null,
    };
    return PlayingCard(
      id: '${prefix}_$i',
      suit: suits[i % suits.length],
      rank: ranks[i % ranks.length],
      enchantment: ench,
    );
  });
}

GameState _buildStressState({
  required int handCount,
  GamePhase phase = GamePhase.stepDecision,
  GameBalanceConfig config = GameBalanceConfig.standard,
  List<PendingInteraction> humanInteractions = const [],
}) {
  final hands = List.generate(
    4,
    (seat) => _makeSampleHand('p$seat', handCount),
  );
  final extraPile = _makeSampleHand('deck', 4);

  return GameState(
    config: config,
    aiDifficulty: AiDifficulty.normal,
    roundNumber: 5,
    stepNumber: handCount,
    startingPlayerIndex: 0,
    activePointerSeatIndex: 0,
    phase: phase,
    players: [
      PlayerState(
        id: 'human',
        name: '管理员',
        seatIndex: 0,
        seatType: SeatType.human,
        hp: 8,
        gold: 14,
        permanentDeck: [...hands[0], ...extraPile],
        drawPile: extraPile,
        hand: hands[0],
        permanentLimitBonus: 20,
        roundLimitBonus: 12,
        permanentExtraPoints: 6,
        blessings: const [
          OwnedBlessing(id: BlessingId.sanWeiMoWang),
          OwnedBlessing(id: BlessingId.lieWang),
          OwnedBlessing(id: BlessingId.lianYin),
          OwnedBlessing(id: BlessingId.zhuangDa),
        ],
        pendingInteractions: humanInteractions,
      ),
      PlayerState(
        id: 'ai_1',
        name: '塞什卡信使',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 9,
        gold: 9,
        permanentDeck: [...hands[1], ...extraPile],
        drawPile: extraPile,
        hand: hands[1],
        permanentLimitBonus: 18,
        roundLimitBonus: 10,
        permanentExtraPoints: 4,
        stood: true,
        blessings: const [
          OwnedBlessing(id: BlessingId.qiDeJieFang),
          OwnedBlessing(id: BlessingId.qiDeWanGe),
        ],
      ),
      PlayerState(
        id: 'ai_2',
        name: '卡兹戴尔巫师',
        seatIndex: 2,
        seatType: SeatType.ai,
        hp: 7,
        gold: 11,
        permanentDeck: [...hands[2], ...extraPile],
        drawPile: extraPile,
        hand: hands[2],
        permanentLimitBonus: 22,
        roundLimitBonus: 8,
        permanentExtraPoints: 3,
        stepDecision: StepDecision.draw,
        blessings: const [
          OwnedBlessing(id: BlessingId.zhongHun),
          OwnedBlessing(id: BlessingId.tongHua),
          OwnedBlessing(id: BlessingId.mingJie),
        ],
      ),
      PlayerState(
        id: 'ai_3',
        name: '佩丽卡助手',
        seatIndex: 3,
        seatType: SeatType.ai,
        hp: 6,
        gold: 5,
        permanentDeck: [...hands[3], ...extraPile],
        drawPile: extraPile,
        hand: hands[3],
        permanentLimitBonus: 16,
        roundLimitBonus: 8,
        busted: handCount >= 8,
        blessings: const [
          OwnedBlessing(id: BlessingId.moWeiZhiJin),
          OwnedBlessing(id: BlessingId.xiaoFeiZhuYi),
        ],
      ),
    ],
  );
}

Future<void> _renderAndCapture(
  WidgetTester tester, {
  required Size size,
  required GameState state,
  required String outputFileName,
  MatchUiMeta? uiMeta,
  Duration settleDelay = const Duration(milliseconds: 400),
}) async {
  final boundaryKey = GlobalKey();
  final errors = <FlutterErrorDetails>[];
  final prevHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    errors.add(details);
  };

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;

  try {
    await tester.runAsync(loadPreviewFonts);

    final container = ProviderContainer(
      overrides: [
        matchControllerProvider.overrideWith(
          () => _FixedMatchController(state),
        ),
        if (uiMeta != null)
          matchUiMetaProvider.overrideWith(() => _FixedUiMetaNotifier(uiMeta)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildEndfieldTheme(),
            home: const MatchScreen(),
          ),
        ),
      ),
    );
    await tester.pump(settleDelay);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();

    expect(
      errors,
      isEmpty,
      reason:
          'Found FlutterError(s) on ${size.width.toInt()}x${size.height.toInt()} ($outputFileName): '
          '${errors.map((e) => e.exceptionAsString()).join('\n')}',
    );

    await captureBoundaryPng(
      tester,
      boundaryKey: boundaryKey,
      outputFileName: outputFileName,
    );
  } finally {
    FlutterError.onError = prevHandler;
    tester.view.resetPhysicalSize();
  }
}

void main() {
  group('Core Layout Stress & README Screenshots', () {
    testWidgets('Phone 15-card max stress on 915x412 and compact 800x360', (
      tester,
    ) async {
      final fullHandState = _buildStressState(handCount: 15);
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: fullHandState,
        outputFileName: 'stress_15cards_915x412.png',
      );
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: fullHandState,
        outputFileName: 'stress_15cards_800x360.png',
      );
    });

    testWidgets(
      'Phone 8-card single-row max table on 915x412 (README match_table)',
      (tester) async {
        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: _buildStressState(handCount: 8),
          outputFileName: 'stress_8cards_915x412.png',
        );
      },
    );

    testWidgets(
      'Separated Trigger Card (暴君 +10) & dial delta badges on 915x412 (README trigger_baojun)',
      (tester) async {
        const ev = TriggerEvent(
          id: 'ev_preview_baojun',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.bustPrevention,
          sourceName: '暴君',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.baoJun,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '本轮点数上限 +10',
            ),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'human',
              scoreDelta: 10,
              limitDelta: 10,
              snapshot: VisualSeatSnapshot(
                currentPoints: 30,
                pointLimit: 31,
                extraPoints: 6,
                busted: false,
              ),
            ),
          ],
        );

        final base = _buildStressState(
          handCount: 3,
          phase: GamePhase.resolvingStep,
        );
        final state = base.copyWith(
          activePointerSeatIndex: 0,
          activePlaybackEvent: ev,
          playbackSeatSnapshots: const {
            'human': VisualSeatSnapshot(
              currentPoints: 30,
              pointLimit: 31,
              extraPoints: 6,
              busted: false,
            ),
          },
        );
        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: state,
          outputFileName: 'preview_trigger_baojun_915x412.png',
        );
      },
    );

    testWidgets('Ultimate Cut-in Banner (三位魔王 → 66) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_sanweimowang',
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
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'human',
            scoreBadgeText: '→66',
            snapshot: VisualSeatSnapshot(
              currentPoints: 66,
              pointLimit: 30,
              extraPoints: 6,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 3,
        phase: GamePhase.settlingEffects,
      );
      final jqkHand = const [
        PlayingCard(id: 'ult_j', suit: CardSuit.spade, rank: CardRank.jack),
        PlayingCard(id: 'ult_q', suit: CardSuit.heart, rank: CardRank.queen),
        PlayingCard(id: 'ult_k', suit: CardSuit.diamond, rank: CardRank.king),
      ];
      final players = [...base.players];
      players[0] = players[0].copyWith(hand: jqkHand, hp: 10);
      final state = base.copyWith(
        players: players,
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 66,
            pointLimit: 30,
            extraPoints: 6,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_sanweimowang_915x412.png',
        settleDelay: const Duration(milliseconds: 900),
      );
    });

    testWidgets('Ultimate Cut-in Banner (7的解放 21×2 → 42) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_qidejiefang',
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
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 2,
            playerId: 'ai_2',
            scoreBadgeText: '×2',
            snapshot: VisualSeatSnapshot(
              currentPoints: 42,
              pointLimit: 21,
              extraPoints: 3,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 3,
        phase: GamePhase.settlingEffects,
      );
      final sevensHand = const [
        PlayingCard(id: 'ult_7a', suit: CardSuit.heart, rank: CardRank.seven),
        PlayingCard(
          id: 'ult_7b',
          suit: CardSuit.spade,
          rank: CardRank.seven,
          enchantment: CardEnchantment.gold,
        ),
        PlayingCard(id: 'ult_7c', suit: CardSuit.club, rank: CardRank.seven),
      ];
      final players = [...base.players];
      players[2] = players[2].copyWith(hand: sevensHand);
      final state = base.copyWith(
        players: players,
        activePointerSeatIndex: 2,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'ai_2': VisualSeatSnapshot(
            currentPoints: 42,
            pointLimit: 21,
            extraPoints: 3,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_qidejiefang_915x412.png',
        settleDelay: const Duration(milliseconds: 900),
      );
    });

    testWidgets('Ultimate Cut-in Banner (末位之金 15/15 → +10) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_moweizhijin',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.settlement,
        sourceName: '末位之金',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.moWeiZhiJin,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +10',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'human',
            extraDelta: 10,
            snapshot: VisualSeatSnapshot(
              currentPoints: 34,
              pointLimit: 36,
              extraPoints: 16,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 15,
        phase: GamePhase.settlingEffects,
      );
      final state = base.copyWith(
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 34,
            pointLimit: 36,
            extraPoints: 16,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_moweizhijin_915x412.png',
        settleDelay: const Duration(milliseconds: 900),
      );
    });

    testWidgets('Ultimate Cut-in Banner (“集群” ♥ 同花 → +6/+4金) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_jiqun',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.settlement,
        sourceName: '“集群”',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.jiQun,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +6',
          ),
          TriggerEffectItem(icon: TriggerEffectIcon.gold, label: '巫术金块 +4'),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'human',
            extraDelta: 6,
            snapshot: VisualSeatSnapshot(
              currentPoints: 20,
              pointLimit: 24,
              extraPoints: 12,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 4,
        phase: GamePhase.settlingEffects,
      );
      final heartsHand = const [
        PlayingCard(id: 'ult_h1', suit: CardSuit.heart, rank: CardRank.four),
        PlayingCard(id: 'ult_h2', suit: CardSuit.heart, rank: CardRank.five),
        PlayingCard(id: 'ult_h3', suit: CardSuit.heart, rank: CardRank.five),
        PlayingCard(
          id: 'ult_h4',
          suit: CardSuit.spade,
          rank: CardRank.six,
          enchantment: CardEnchantment.multicolor,
        ),
      ];
      final players = [...base.players];
      players[0] = players[0].copyWith(hand: heartsHand);
      final state = base.copyWith(
        players: players,
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 20,
            pointLimit: 24,
            extraPoints: 12,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_jiqun_915x412.png',
        settleDelay: const Duration(milliseconds: 720),
      );
    });

    testWidgets('Ultimate Cut-in Banner (“同化” ♠ 全牌库纯色 → +8) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_tonghua',
        seatIndex: 1,
        playerId: 'ai_1',
        playerName: '塞什卡信使',
        timing: TriggerTiming.roundStart,
        sourceName: '“同化”',
        sourceSubtitle: '轮次开始祝福触发',
        blessingId: BlessingId.tongHua,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.extraUp,
            label: '本轮额外点数 +8',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'ai_1',
            extraDelta: 8,
            snapshot: VisualSeatSnapshot(
              currentPoints: 0,
              pointLimit: 25,
              extraPoints: 8,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 0,
        phase: GamePhase.resolvingStep,
      );
      final spadesDeck = const [
        PlayingCard(id: 'ult_s1', suit: CardSuit.spade, rank: CardRank.ace),
        PlayingCard(id: 'ult_s2', suit: CardSuit.spade, rank: CardRank.five),
        PlayingCard(id: 'ult_s3', suit: CardSuit.spade, rank: CardRank.seven),
        PlayingCard(id: 'ult_s4', suit: CardSuit.spade, rank: CardRank.ten),
      ];
      final players = [...base.players];
      players[1] = players[1].copyWith(
        permanentDeck: spadesDeck,
        drawPile: spadesDeck,
      );
      final state = base.copyWith(
        players: players,
        activePointerSeatIndex: 1,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'ai_1': VisualSeatSnapshot(
            currentPoints: 0,
            pointLimit: 25,
            extraPoints: 8,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_tonghua_915x412.png',
        settleDelay: const Duration(milliseconds: 720),
      );
    });

    testWidgets('Ultimate Cut-in Banner (暴君 破限反压 +10) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_ult_baojun',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.bustPrevention,
        sourceName: '暴君',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.baoJun,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +10',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'human',
            limitDelta: 10,
            snapshot: VisualSeatSnapshot(
              currentPoints: 30,
              pointLimit: 31,
              extraPoints: 6,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 3,
        phase: GamePhase.resolvingStep,
      );
      final state = base.copyWith(
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
        playbackEffectApplied: false,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 30,
            pointLimit: 21,
            extraPoints: 6,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_baojun_915x412.png',
        settleDelay: const Duration(milliseconds: 560),
      );
    });

    testWidgets('Ultimate Cut-in Banner (7的挽歌 绝境拉回 →21) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_ult_qidewange',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.bustPrevention,
        sourceName: '7的挽歌',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.qiDeWanGe,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.scoreSet,
            label: '阻止爆牌，点数设为 21',
          ),
          TriggerEffectItem(icon: TriggerEffectIcon.card, label: '牌库 ♠9 变为 ♠7'),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'human',
            scoreBadgeText: '→21',
            snapshot: VisualSeatSnapshot(
              currentPoints: 21,
              pointLimit: 21,
              extraPoints: 0,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 3,
        phase: GamePhase.resolvingStep,
      );
      final state = base.copyWith(
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
        playbackEffectApplied: false,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 23,
            pointLimit: 21,
            extraPoints: 0,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_qidewange_915x412.png',
        settleDelay: const Duration(milliseconds: 560),
      );
    });

    testWidgets('Ultimate Cut-in Banner (命结 溢出折返 →4) on 915x412', (
      tester,
    ) async {
      const ev = TriggerEvent(
        id: 'ev_preview_ult_mingjie',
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
            label: '阻止爆牌，当前点数转为 4',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 0,
            playerId: 'human',
            scoreBadgeText: '→4',
            snapshot: VisualSeatSnapshot(
              currentPoints: 4,
              pointLimit: 24,
              extraPoints: 0,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 3,
        phase: GamePhase.resolvingStep,
      );
      final state = base.copyWith(
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
        playbackEffectApplied: false,
        playbackSeatSnapshots: const {
          'human': VisualSeatSnapshot(
            currentPoints: 28,
            pointLimit: 24,
            extraPoints: 0,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_ultimate_mingjie_915x412.png',
        settleDelay: const Duration(milliseconds: 560),
      );
    });

    testWidgets(
      'Witch Shop with bundled blessing & pack icons on 915x412 (README shop_overlay)',
      (tester) async {
        final base = _buildStressState(handCount: 3, phase: GamePhase.shop);
        const shop = ShopState(
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
          slots: [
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
              blessingId: BlessingId.zhuangDa,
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
              locked: true,
              cardPackType: CardPackType.small,
            ),
            ShopSlot(
              slotIndex: 4,
              kind: ShopItemKind.changePack,
              basePrice: 2,
              purchased: false,
              changePackType: ChangePackType.random,
            ),
          ],
        );
        final players = [...base.players];
        players[0] = players[0].copyWith(
          shopState: shop,
          hp: 8,
          permanentLimitBonus: 6,
          permanentExtraPoints: 3,
          blessings: const [
            OwnedBlessing(id: BlessingId.lieWang),
            OwnedBlessing(id: BlessingId.fuSheng),
            OwnedBlessing(id: BlessingId.xiaoFeiZhuYi),
          ],
        );

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: base.copyWith(players: players),
          outputFileName: 'preview_shop_icons_915x412.png',
        );
      },
    );

    testWidgets(
      'Showcase all 4 enchanted card faces on 915x412 (README enchanted_faces)',
      (tester) async {
        final boundaryKey = GlobalKey();
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;

        try {
          await tester.runAsync(loadPreviewFonts);

          final showcaseCards = [
            (
              '黄金 · 金箔切面 + 斜光扫过',
              const PlayingCard(
                id: 'sc_gold_r',
                suit: CardSuit.heart,
                rank: CardRank.ten,
                enchantment: CardEnchantment.gold,
              ),
              const PlayingCard(
                id: 'sc_gold_b',
                suit: CardSuit.spade,
                rank: CardRank.jack,
                enchantment: CardEnchantment.gold,
              ),
              0.14,
            ),
            (
              '回溯 · 外缘波纹慢速内缩',
              const PlayingCard(
                id: 'sc_ret_b',
                suit: CardSuit.spade,
                rank: CardRank.eight,
                enchantment: CardEnchantment.retrospect,
              ),
              const PlayingCard(
                id: 'sc_ret_r',
                suit: CardSuit.diamond,
                rank: CardRank.seven,
                enchantment: CardEnchantment.retrospect,
              ),
              0.28,
            ),
            (
              '多彩 · 丝绸虹彩流动',
              const PlayingCard(
                id: 'sc_mul_r',
                suit: CardSuit.heart,
                rank: CardRank.ten,
                enchantment: CardEnchantment.multicolor,
              ),
              const PlayingCard(
                id: 'sc_mul_b',
                suit: CardSuit.club,
                rank: CardRank.ace,
                enchantment: CardEnchantment.multicolor,
              ),
              0.09,
            ),
            (
              '王国 · 三冠平移缩小50%',
              const PlayingCard(
                id: 'sc_kng_b',
                suit: CardSuit.club,
                rank: CardRank.ace,
                enchantment: CardEnchantment.kingdom,
              ),
              const PlayingCard(
                id: 'sc_kng_r',
                suit: CardSuit.heart,
                rank: CardRank.queen,
                enchantment: CardEnchantment.kingdom,
              ),
              0.05,
            ),
          ];

          await tester.pumpWidget(
            RepaintBoundary(
              key: boundaryKey,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildEndfieldTheme(),
                home: Scaffold(
                  backgroundColor: EndfieldColors.bgCanvas,
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          '附术牌面新版实测对比（黄金 / 回溯 / 多彩 / 王国）',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Expanded(
                          child: Row(
                            children: [
                              for (
                                int i = 0;
                                i < showcaseCards.length;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(width: 12),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: EndfieldColors.borderBright,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          showcaseCards[i].$1,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: EndfieldColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        EnchantmentClockScope(
                                          pinnedPhase: showcaseCards[i].$4,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              PlayingCardWidget(
                                                card: showcaseCards[i].$2,
                                                width: 78,
                                                height: 110,
                                              ),
                                              const SizedBox(width: 10),
                                              PlayingCardWidget(
                                                card: showcaseCards[i].$3,
                                                width: 78,
                                                height: 110,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        EnchantmentClockScope(
                                          pinnedPhase:
                                              (showcaseCards[i].$4 + 0.25) %
                                              1.0,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              PlayingCardWidget(
                                                card: showcaseCards[i].$2,
                                                width: 44,
                                                height: 58,
                                              ),
                                              const SizedBox(width: 6),
                                              PlayingCardWidget(
                                                card: showcaseCards[i].$3,
                                                width: 44,
                                                height: 58,
                                              ),
                                              const SizedBox(width: 6),
                                              PlayingCardWidget(
                                                card: showcaseCards[i].$2,
                                                faceUp: false,
                                                width: 44,
                                                height: 58,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        const Text(
                                          '手牌尺寸 & 对应附术卡背（含相位+0.25）',
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: EndfieldColors.textMuted,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 350));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);

          await captureBoundaryPng(
            tester,
            boundaryKey: boundaryKey,
            outputFileName: 'preview_enchanted_faces_915x412.png',
          );
        } finally {
          tester.view.resetPhysicalSize();
        }
      },
    );

    testWidgets(
      'Upgraded HomeScreen with live Endfield rabbit hero card fan on 915x412 and 800x360 (README home_screen)',
      (tester) async {
        await tester.runAsync(loadPreviewFonts);

        for (final entry in const [
          (Size(915, 412), false, 'preview_home_screen_915x412.png'),
          (Size(800, 360), true, 'preview_home_screen_800x360.png'),
          (Size(915, 412), true, 'preview_home_reverie_915x412.png'),
        ]) {
          final size = entry.$1;
          final selectReverie = entry.$2;
          final outputFileName = entry.$3;
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer();
            addTearDown(container.dispose);
            if (selectReverie) {
              container
                  .read(appSettingsProvider.notifier)
                  .setCardPoolMode(CardPoolMode.reverie);
              container
                  .read(appSettingsProvider.notifier)
                  .setMatchFormat(MatchFormat.points);
            }

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.08,
                      child: HomeScreen(),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 350));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();
            expect(
              errors,
              isEmpty,
              reason:
                  'Found FlutterError(s) on ${size.width.toInt()}x${size.height.toInt()} ($outputFileName): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );

            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: outputFileName,
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // Capture HomeScreen with the card-back easter egg flipped to an Ember card
        // on both 915x412 and 800x360 to verify 2-line dynamic tier summary & zero overflow.
        for (final entry in const [
          (Size(915, 412), 'preview_home_ember_egg_915x412.png'),
          (Size(800, 360), 'preview_home_ember_egg_800x360.png'),
        ]) {
          final size = entry.$1;
          final outputFileName = entry.$2;
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer();
            addTearDown(container.dispose);
            container
                .read(appSettingsProvider.notifier)
                .setCardPoolMode(CardPoolMode.reverie);
            container
                .read(appSettingsProvider.notifier)
                .setMatchFormat(MatchFormat.points);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.14,
                      child: HomeScreen(heroRandomSeed: 42),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 350));
            // Rotate from Golden King (index 2) to ENDFIELD card back (index 0)
            await tester.tap(find.byKey(const Key('hero_prev')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 380));
            await tester.tap(find.byKey(const Key('hero_prev')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 380));

            // Deterministically flip until an Ember card (1-3 tier) is revealed
            var revealedEmber = false;
            for (int i = 0; i < 30; i++) {
              await tester.tap(find.byKey(const Key('hero_tap_back')));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 520));
              if (find.textContaining('附术·火种').evaluate().isNotEmpty) {
                revealedEmber = true;
                break;
              }
              await tester.tap(find.byKey(const Key('hero_tap_back')));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 520));
            }
            expect(revealedEmber, isTrue);

            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();
            expect(
              errors,
              isEmpty,
              reason:
                  'Found FlutterError(s) on ${size.width.toInt()}x${size.height.toInt()} ($outputFileName): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );

            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: outputFileName,
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );

    testWidgets(
      'CodexScreen Reverie source filter & Witch Shop Reverie blessings screenshots',
      (tester) async {
        await tester.runAsync(loadPreviewFonts);

        // 1. CodexScreen filtered to Reverie (狂想) on 915x412 and 800x360
        for (final entry in const [
          (Size(915, 412), 'preview_codex_reverie_915x412.png'),
          (Size(800, 360), 'preview_codex_reverie_800x360.png'),
        ]) {
          final size = entry.$1;
          final outputFileName = entry.$2;
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            await tester.pumpWidget(
              ProviderScope(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const CodexScreen(),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.tap(
              find.byKey(const Key('codex_source_filter_expanded')),
            );
            await tester.pump(const Duration(milliseconds: 200));
            // Allow primary asset miss -> errorBuilder fallback (reverie/default.webp) to decode.
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Found FlutterError(s) on ${size.width.toInt()}x${size.height.toInt()} ($outputFileName): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: outputFileName,
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 2. Witch Shop displaying P2 Reverie blessings + 《全员征召》 0 金 · 全拿 card pack on 915x412 & 800x360
        final base = _buildStressState(
          handCount: 3,
          phase: GamePhase.shop,
          config: const GameBalanceConfig(cardPoolMode: CardPoolMode.reverie),
        );
        const reverieShop = ShopState(
          blessingDiscountActive: true,
          refreshesDone: 0,
          ready: false,
          slots: [
            ShopSlot(
              slotIndex: 0,
              kind: ShopItemKind.blessing,
              basePrice: 6,
              purchased: false,
              locked: true,
              blessingId: BlessingId.qiDeGongMing,
            ),
            ShopSlot(
              slotIndex: 1,
              kind: ShopItemKind.blessing,
              basePrice: 10,
              purchased: false,
              blessingId: BlessingId.juXiangYueJie,
              isExtraBlessing: true,
            ),
            ShopSlot(
              slotIndex: 2,
              kind: ShopItemKind.blessing,
              basePrice: 10,
              purchased: false,
              blessingId: BlessingId.wanHuaDieYing,
              isExtraBlessing: true,
            ),
            ShopSlot(
              slotIndex: 3,
              kind: ShopItemKind.cardPack,
              basePrice: 1,
              purchased: false,
              cardPackType: CardPackType.enchanted,
            ),
            ShopSlot(
              slotIndex: 4,
              kind: ShopItemKind.changePack,
              basePrice: 2,
              purchased: false,
              changePackType: ChangePackType.random,
            ),
          ],
        );
        final players = [...base.players];
        players[0] = players[0].copyWith(
          shopState: reverieShop,
          hp: 9,
          gold: 16,
          freeAllPacksUsedThisShop: 0,
          blessings: const [
            OwnedBlessing(id: BlessingId.quanYuanZhengZhao),
            OwnedBlessing(id: BlessingId.kuoJun),
            OwnedBlessing(id: BlessingId.shiFuZhe),
            OwnedBlessing(id: BlessingId.duoCheng),
          ],
        );
        final reverieShopState = base.copyWith(players: players);

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: reverieShopState,
          outputFileName: 'preview_shop_reverie_915x412.png',
        );
        await _renderAndCapture(
          tester,
          size: const Size(800, 360),
          state: reverieShopState,
          outputFileName: 'preview_shop_reverie_800x360.png',
        );

        // 3. 《全员征召》 3-card PackLootOverlay (with ×2 扩军翻倍 badge & enchanted cards) on 915x412 & 800x360
        const packLoot = ShopPackLoot(
          id: 'loot_r5_s0_1',
          packType: CardPackType.enchanted,
          doubledByKuoJun: true,
          cards: [
            PlayingCard(
              id: 'loot_c1',
              suit: CardSuit.heart,
              rank: CardRank.ten,
              enchantment: CardEnchantment.multicolor,
            ),
            PlayingCard(
              id: 'loot_c2',
              suit: CardSuit.spade,
              rank: CardRank.queen,
              enchantment: CardEnchantment.gold,
            ),
            PlayingCard(
              id: 'loot_c3',
              suit: CardSuit.diamond,
              rank: CardRank.ace,
              enchantment: CardEnchantment.retrospect,
            ),
          ],
        );
        final lootSlots = [
          for (final slot in reverieShop.slots)
            if (slot.slotIndex == 3) slot.copyWith(purchased: true) else slot,
        ];
        final lootPlayers = [...players];
        lootPlayers[0] = lootPlayers[0].copyWith(
          freeAllPacksUsedThisShop: 1,
          shopState: reverieShop.copyWith(
            slots: lootSlots,
            lastPackLoot: packLoot,
          ),
        );
        final packLootState = base.copyWith(players: lootPlayers);

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: packLootState,
          outputFileName: 'preview_pack_loot_915x412.png',
        );
        await _renderAndCapture(
          tester,
          size: const Size(800, 360),
          state: packLootState,
          outputFileName: 'preview_pack_loot_800x360.png',
        );
      },
    );

    testWidgets('RulesSettingsScreen layout screenshots on 915x412 and 800x360', (
      tester,
    ) async {
      await tester.runAsync(loadPreviewFonts);

      for (final size in const [Size(915, 412), Size(800, 360)]) {
        final boundaryKey = GlobalKey();
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        try {
          await tester.pumpWidget(
            ProviderScope(
              child: RepaintBoundary(
                key: boundaryKey,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildEndfieldTheme(),
                  home: const RulesSettingsScreen(),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);

          await captureBoundaryPng(
            tester,
            boundaryKey: boundaryKey,
            outputFileName:
                'preview_settings_${size.width.toInt()}x${size.height.toInt()}.png',
          );
        } finally {
          tester.view.resetPhysicalSize();
        }
      }
    });

    testWidgets('MatchOver recap modal screenshots on 915x412 and 800x360', (
      tester,
    ) async {
      final base = _buildStressState(handCount: 4);
      final overPlayers = [...base.players];
      overPlayers[0] = overPlayers[0].copyWith(
        hp: 6,
        bestRoundPoints: 34,
        blessings: const [
          OwnedBlessing(id: BlessingId.sanWeiMoWang),
          OwnedBlessing(id: BlessingId.lieWang),
          OwnedBlessing(id: BlessingId.lianYin),
          OwnedBlessing(id: BlessingId.zhuangDa, chosenSuit: CardSuit.heart),
          OwnedBlessing(id: BlessingId.guZhuYiZhi),
        ],
      );
      for (int i = 1; i < overPlayers.length; i++) {
        overPlayers[i] = overPlayers[i].copyWith(
          hp: 0,
          eliminated: true,
          eliminatedRound: 5 + i,
        );
      }
      final matchOverState = base.copyWith(
        roundNumber: 8,
        phase: GamePhase.matchOver,
        winnerId: 'human',
        players: overPlayers,
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: matchOverState,
        outputFileName: 'preview_match_over_915x412.png',
      );
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: matchOverState,
        outputFileName: 'preview_match_over_800x360.png',
      );
    });

    testWidgets(
      'Tablet landscape adaptation (1280x800 16:10 & 1024x768 4:3, 1-card / 15-card / shop)',
      (tester) async {
        final earlyBase = _buildStressState(handCount: 1);
        final earlyPlayers = [...earlyBase.players];
        earlyPlayers[1] = earlyPlayers[1].copyWith(
          stood: false,
          stepDecision: StepDecision.draw,
        );
        earlyPlayers[2] = earlyPlayers[2].copyWith(
          stepDecision: StepDecision.stand,
        );
        earlyPlayers[3] = earlyPlayers[3].copyWith(
          busted: false,
          stepDecision: StepDecision.draw,
        );
        final earlyState = earlyBase.copyWith(
          roundNumber: 1,
          stepNumber: 2,
          startingPlayerIndex: 3,
          players: earlyPlayers,
        );
        await _renderAndCapture(
          tester,
          size: const Size(1280, 800),
          state: earlyState,
          outputFileName: 'tablet_1card_1280x800.png',
        );

        await _renderAndCapture(
          tester,
          size: const Size(1280, 800),
          state: _buildStressState(handCount: 15),
          outputFileName: 'tablet_15cards_1280x800.png',
        );

        await _renderAndCapture(
          tester,
          size: const Size(1024, 768),
          state: _buildStressState(handCount: 15),
          outputFileName: 'tablet_15cards_1024x768.png',
        );

        final shopBase = _buildStressState(handCount: 4, phase: GamePhase.shop);
        final shopPlayers = [...shopBase.players];
        shopPlayers[0] = shopPlayers[0].copyWith(
          shopState: const ShopState(
            blessingDiscountActive: true,
            refreshesDone: 0,
            ready: false,
            slots: [
              ShopSlot(
                slotIndex: 0,
                kind: ShopItemKind.blessing,
                blessingId: BlessingId.sanWeiMoWang,
                basePrice: 8,
                purchased: false,
                locked: true,
              ),
              ShopSlot(
                slotIndex: 1,
                kind: ShopItemKind.blessing,
                blessingId: BlessingId.guZhuYiZhi,
                basePrice: 12,
                purchased: false,
                isExtraBlessing: true,
              ),
              ShopSlot(
                slotIndex: 2,
                kind: ShopItemKind.cardPack,
                cardPackType: CardPackType.enchanted,
                basePrice: 6,
                purchased: false,
              ),
              ShopSlot(
                slotIndex: 3,
                kind: ShopItemKind.changePack,
                changePackType: ChangePackType.random,
                basePrice: 5,
                purchased: false,
              ),
            ],
          ),
        );
        await _renderAndCapture(
          tester,
          size: const Size(1280, 800),
          state: shopBase.copyWith(players: shopPlayers),
          outputFileName: 'tablet_shop_1280x800.png',
        );
      },
    );

    testWidgets(
      'Rotated non-0 local perspective & simultaneous change pack modal on 915x412',
      (tester) async {
        final base = _buildStressState(
          handCount: 4,
          phase: GamePhase.stepDecision,
        );
        final players = [...base.players];
        players[0] = players[0].copyWith(
          stepDecision: StepDecision.lockedHidden,
        );
        players[2] = players[2].copyWith(stepDecision: StepDecision.none);
        final rotatedState = base.copyWith(
          roundNumber: 2,
          stepNumber: 3,
          startingPlayerIndex: 2,
          activePointerSeatIndex: 2,
          players: players,
        );

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: rotatedState,
          outputFileName: 'mp_seat2_perspective_915x412.png',
          uiMeta: MatchUiMeta(
            localPlayerId: players[2].id,
            phaseDeadline: DateTime.now().add(const Duration(seconds: 15)),
            seatPresence: {players[3].id: SeatPresence.offline},
          ),
        );

        final randomChangeState = _buildStressState(
          handCount: 4,
          phase: GamePhase.shop,
          humanInteractions: [
            PendingInteraction(
              id: 'change_preview_random',
              kind: PendingInteractionKind.chooseChangeCardAndEffect,
              title: '随机变化：同时选择变化效果与卡牌',
              subtitle: '左侧选择 1 项变化效果，右侧选择 1 张牌库卡牌并确认（也可放弃）。',
              cardCandidates: _makeSampleHand('chg', 7),
              changePackType: ChangePackType.random,
              changeOptions: const [
                ChangeOption(
                  id: 'rand_to_7',
                  kind: ChangeEffectKind.toSeven,
                  label: '点数变为 7',
                ),
                ChangeOption(
                  id: 'rand_to_A',
                  kind: ChangeEffectKind.toAce,
                  label: '点数变为 A',
                ),
                ChangeOption(
                  id: 'rand_ench_multicolor',
                  kind: ChangeEffectKind.toEnchantment,
                  label: '赋予附术·多彩',
                  enchantment: CardEnchantment.multicolor,
                ),
                ChangeOption(
                  id: 'rand_delete',
                  kind: ChangeEffectKind.deleteCard,
                  label: '删除该卡牌',
                ),
              ],
            ),
          ],
        );

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: randomChangeState,
          outputFileName: 'preview_change_modal_random_915x412.png',
        );
      },
    );

    testWidgets(
      'Blessing detail dialog with recommended builds on 915x412 and 800x360',
      (tester) async {
        for (final entry in const [
          (Size(915, 412), 'preview_blessing_detail_915x412.png'),
          (Size(800, 360), 'preview_blessing_detail_800x360.png'),
        ]) {
          final size = entry.$1;
          final outputFileName = entry.$2;
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;

          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            await tester.runAsync(loadPreviewFonts);

            await tester.pumpWidget(
              RepaintBoundary(
                key: boundaryKey,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildEndfieldTheme(),
                  home: Scaffold(
                    body: EndfieldGridBackground(
                      child: Builder(
                        builder: (ctx) => Center(
                          child: EndfieldButton(
                            label: 'OPEN_DETAIL',
                            onPressed: () => showBlessingDetailDialog(
                              ctx,
                              BlessingCatalog.byId(BlessingId.huaCheYouXing),
                              ownedBlessingIds: const {
                                BlessingId.huaCheYouXing,
                                BlessingId.zhuangDa,
                                BlessingId.jiQun,
                              },
                              ownedLabel: '已拥有',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            await tester.tap(find.text('OPEN_DETAIL'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 260));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Found FlutterError(s) on ${size.width.toInt()}x${size.height.toInt()} ($outputFileName): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );

            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: outputFileName,
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );

    testWidgets(
      'Points format UI screenshots on 915x412 and 800x360 (settings disabled badge, R7 table, R7 banner, R8 settlement, MatchOver dual tabs)',
      (tester) async {
        await tester.runAsync(loadPreviewFonts);

        const pointsConfig = GameBalanceConfig(
          matchFormat: MatchFormat.points,
          cardPoolMode: CardPoolMode.reverie,
        );
        const sampleDeck = [
          PlayingCard(
            id: 'pt_d1',
            suit: CardSuit.spade,
            rank: CardRank.ace,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(
            id: 'pt_d2',
            suit: CardSuit.heart,
            rank: CardRank.seven,
            enchantment: CardEnchantment.multicolor,
          ),
          PlayingCard(
            id: 'pt_d3',
            suit: CardSuit.diamond,
            rank: CardRank.queen,
            enchantment: CardEnchantment.kingdom,
          ),
          PlayingCard(
            id: 'pt_d4',
            suit: CardSuit.club,
            rank: CardRank.seven,
            enchantment: CardEnchantment.retrospect,
          ),
          PlayingCard(id: 'pt_d5', suit: CardSuit.heart, rank: CardRank.king),
          PlayingCard(id: 'pt_d6', suit: CardSuit.spade, rank: CardRank.ten),
        ];

        final basePoints = _buildStressState(
          handCount: 4,
          phase: GamePhase.stepDecision,
          config: pointsConfig,
        );
        final pointsPlayers = [
          basePoints.players[0].copyWith(
            hp: 10,
            gold: 16,
            carrotPoints: 22,
            roundWinCount: 3,
            bestRoundPoints: 42,
            bustCount: 0,
            permanentDeck: sampleDeck,
            blessings: const [
              OwnedBlessing(id: BlessingId.sanWeiMoWang),
              OwnedBlessing(id: BlessingId.qiDeJieFang),
              OwnedBlessing(id: BlessingId.lianYin),
              OwnedBlessing(
                id: BlessingId.zhuangDa,
                chosenSuit: CardSuit.heart,
              ),
            ],
          ),
          basePoints.players[1].copyWith(
            hp: 10,
            gold: 11,
            carrotPoints: 18,
            roundWinCount: 2,
            bestRoundPoints: 29,
            bustCount: 1,
            permanentDeck: sampleDeck,
          ),
          basePoints.players[2].copyWith(
            hp: 10,
            gold: 9,
            carrotPoints: 14,
            roundWinCount: 2,
            bestRoundPoints: 25,
            bustCount: 0,
            permanentDeck: sampleDeck,
          ),
          basePoints.players[3].copyWith(
            hp: 10,
            gold: 6,
            carrotPoints: 8,
            roundWinCount: 1,
            bestRoundPoints: 21,
            bustCount: 3,
            busted: false,
            permanentDeck: sampleDeck,
          ),
        ];

        final r7TableState = basePoints.copyWith(
          roundNumber: 7,
          stepNumber: 3,
          phase: GamePhase.stepDecision,
          players: pointsPlayers,
        );

        // 1. RulesSettingsScreen during active points match (scrolled down to show disabled dial HP badge)
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(r7TableState),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const RulesSettingsScreen(),
                  ),
                ),
              ),
            );
            await tester.pump();
            final rightScroll = find.byType(SingleChildScrollView).first;
            await tester.drag(rightScroll, const Offset(0, -420));
            await tester.pump(const Duration(milliseconds: 120));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 80)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on points settings ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName:
                  'preview_settings_points_active_${size.width.toInt()}x${size.height.toInt()}.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 2. Points format tabletop R7 final double sprint
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          await _renderAndCapture(
            tester,
            size: size,
            state: r7TableState,
            outputFileName:
                'preview_points_table_r7_${size.width.toInt()}x${size.height.toInt()}.png',
          );
        }

        // 3. RoundStartBanner centered over TabletopBoard: R3 regular paper-white chamfer & R7 final double sprint
        final r3TableState = r7TableState.copyWith(roundNumber: 3);
        for (final spec in [
          (state: r3TableState, prefix: 'preview_points_banner_r3'),
          (state: r7TableState, prefix: 'preview_points_banner_r7'),
        ]) {
          for (final size in const [Size(915, 412), Size(800, 360)]) {
            final boundaryKey = GlobalKey();
            final errors = <FlutterErrorDetails>[];
            final prevHandler = FlutterError.onError;
            FlutterError.onError = errors.add;
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            try {
              final container = ProviderContainer(
                overrides: [
                  matchControllerProvider.overrideWith(
                    () => _FixedMatchController(spec.state),
                  ),
                ],
              );
              addTearDown(container.dispose);

              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: container,
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: buildEndfieldTheme(),
                      home: const EnchantmentClockScope(
                        pinnedPhase: 0.25,
                        child: MatchScreen(pinnedRoundStartBannerProgress: 0.5),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 250));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 100)),
              );
              await tester.pump();

              expect(
                errors,
                isEmpty,
                reason:
                    'Errors on ${spec.prefix} ${size.width.toInt()}x${size.height.toInt()}: '
                    '${errors.map((e) => e.exceptionAsString()).join('\n')}',
              );
              await captureBoundaryPng(
                tester,
                boundaryKey: boundaryKey,
                outputFileName:
                    '${spec.prefix}_${size.width.toInt()}x${size.height.toInt()}.png',
              );
            } finally {
              FlutterError.onError = prevHandler;
              tester.view.resetPhysicalSize();
            }
          }
        }

        // 4. Points format R8 round settlement (决胜轮 ×2 + blessing breakdown + grey +0 + 查看最终战果)
        final r8SettlementRecord = RoundSettlementRecord(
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
              pointsAfter: 31,
              handSnapshot: sampleDeck.take(3).toList(),
              notes: const [],
            ),
            PlayerRoundResult(
              playerId: 'ai_1',
              playerName: '塞什卡信使',
              rank: 2,
              busted: false,
              basePoints: 21,
              extraPoints: 2,
              finalPoints: 23,
              pointLimit: 24,
              hpDelta: 0,
              goldDelta: 8,
              hpAfter: 10,
              pointsDelta: 4,
              rankPointsDelta: 4,
              bonusPointsDelta: 0,
              pointsAfter: 22,
              handSnapshot: sampleDeck.skip(1).take(3).toList(),
              notes: const [],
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
              pointsAfter: 16,
              handSnapshot: sampleDeck.skip(2).take(3).toList(),
              notes: const [],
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
              pointsAfter: 8,
              handSnapshot: sampleDeck.take(4).toList(),
              notes: const [],
            ),
          ],
        );

        final r8SettleState = basePoints.copyWith(
          roundNumber: 8,
          stepNumber: 3,
          phase: GamePhase.roundSettlement,
          winnerId: 'human',
          lastSettlement: r8SettlementRecord,
          players: [
            pointsPlayers[0].copyWith(carrotPoints: 31, roundWinCount: 4),
            pointsPlayers[1].copyWith(carrotPoints: 22),
            pointsPlayers[2].copyWith(carrotPoints: 16),
            pointsPlayers[3].copyWith(carrotPoints: 8),
          ],
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          await _renderAndCapture(
            tester,
            size: size,
            state: r8SettleState,
            outputFileName:
                'preview_points_settlement_r8_${size.width.toInt()}x${size.height.toInt()}.png',
          );
        }

        // 5. Points format MatchOverOverlay (总榜战绩 & 我的复盘 dual tabs) on 915x412 and 800x360
        final pointsMatchOverState = r8SettleState.copyWith(
          phase: GamePhase.matchOver,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(pointsMatchOverState),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.25,
                      child: MatchScreen(),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 250));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            await tester.pump();
            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on points match over standings ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName:
                  'preview_points_match_over_standings_${size.width.toInt()}x${size.height.toInt()}.png',
            );

            // Tap 我的复盘 tab and capture
            await tester.tap(
              find.byKey(const ValueKey('match_over_tab_recap')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 150));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 80)),
            );
            await tester.pump();
            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on points match over recap ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName:
                  'preview_points_match_over_recap_${size.width.toInt()}x${size.height.toInt()}.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );

    testWidgets(
      'T4 Reverie Ember 1-3 tier faces, Blind Box table, Modifier banner, Night Market shop & disabled Ember change modal on 915x412 and 800x360',
      (tester) async {
        await tester.runAsync(loadPreviewFonts);

        // 1. Ember 1~3 tier faces & card back showcase on 915x412 and 800x360
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final compact = size.width < 860;
            final bigW = compact ? 66.0 : 76.0;
            final bigH = compact ? 92.0 : 108.0;
            final smW = compact ? 38.0 : 44.0;
            final smH = compact ? 50.0 : 58.0;

            final tierSpecs = [
              (
                '1 阶火种 · 上限-1 / 暖焦橙',
                const PlayingCard(
                  id: 'em1_r',
                  suit: CardSuit.heart,
                  rank: CardRank.seven,
                  enchantment: CardEnchantment.ember,
                  emberTier: 1,
                ),
                const PlayingCard(
                  id: 'em1_k',
                  suit: CardSuit.spade,
                  rank: CardRank.king,
                  enchantment: CardEnchantment.ember,
                  emberTier: 1,
                ),
                0.15,
              ),
              (
                '2 阶火种 · 上限-3 / 炽橙红',
                const PlayingCard(
                  id: 'em2_d',
                  suit: CardSuit.diamond,
                  rank: CardRank.ten,
                  enchantment: CardEnchantment.ember,
                  emberTier: 2,
                ),
                const PlayingCard(
                  id: 'em2_a',
                  suit: CardSuit.heart,
                  rank: CardRank.ace,
                  enchantment: CardEnchantment.ember,
                  emberTier: 2,
                ),
                0.18,
              ),
              (
                '3 阶火种 · 上限-5 / 深焰朱红',
                const PlayingCard(
                  id: 'em3_h',
                  suit: CardSuit.heart,
                  rank: CardRank.nine,
                  enchantment: CardEnchantment.ember,
                  emberTier: 3,
                ),
                const PlayingCard(
                  id: 'em3_q',
                  suit: CardSuit.spade,
                  rank: CardRank.queen,
                  enchantment: CardEnchantment.ember,
                  emberTier: 3,
                ),
                0.12,
              ),
            ];

            await tester.pumpWidget(
              RepaintBoundary(
                key: boundaryKey,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildEndfieldTheme(),
                  home: Scaffold(
                    backgroundColor: EndfieldColors.bgCanvas,
                    body: Padding(
                      padding: EdgeInsets.all(compact ? 14 : 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            '狂想附术·火种（1～3 阶递进卡面 + 消耗翻面卡背）实测',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                          SizedBox(height: compact ? 10 : 12),
                          Expanded(
                            child: Row(
                              children: [
                                for (int i = 0; i < tierSpecs.length; i++) ...[
                                  if (i > 0) SizedBox(width: compact ? 8 : 12),
                                  Expanded(
                                    child: Container(
                                      padding: EdgeInsets.all(compact ? 8 : 12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        border: Border.all(
                                          color: EndfieldColors.borderBright,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            tierSpecs[i].$1,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: compact ? 10.5 : 11.5,
                                              fontWeight: FontWeight.w900,
                                              color: EndfieldColors.ink,
                                            ),
                                          ),
                                          SizedBox(height: compact ? 10 : 14),
                                          EnchantmentClockScope(
                                            pinnedPhase: tierSpecs[i].$4,
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                PlayingCardWidget(
                                                  card: tierSpecs[i].$2,
                                                  width: bigW,
                                                  height: bigH,
                                                ),
                                                SizedBox(
                                                  width: compact ? 8 : 12,
                                                ),
                                                PlayingCardWidget(
                                                  card: tierSpecs[i].$3,
                                                  width: bigW,
                                                  height: bigH,
                                                ),
                                              ],
                                            ),
                                          ),
                                          SizedBox(height: compact ? 10 : 14),
                                          EnchantmentClockScope(
                                            pinnedPhase:
                                                (tierSpecs[i].$4 + 0.25) % 1.0,
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                PlayingCardWidget(
                                                  card: tierSpecs[i].$2,
                                                  width: smW,
                                                  height: smH,
                                                ),
                                                const SizedBox(width: 6),
                                                PlayingCardWidget(
                                                  card: tierSpecs[i].$3,
                                                  width: smW,
                                                  height: smH,
                                                ),
                                                const SizedBox(width: 6),
                                                PlayingCardWidget(
                                                  card: tierSpecs[i].$2,
                                                  faceUp: false,
                                                  width: smW,
                                                  height: smH,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          const Text(
                                            '手牌尺寸 & 消耗翻面卡背（ember.webp）',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 8.5,
                                              color: EndfieldColors.textMuted,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();
            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on ember faces ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName:
                  'preview_ember_faces_${size.width.toInt()}x${size.height.toInt()}.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 2. Blind Box tabletop + top-bar modifier badge + countdown on 915x412 and 800x360
        const reveriePointsConfig = GameBalanceConfig(
          matchFormat: MatchFormat.points,
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        );
        final blindBase = _buildStressState(
          handCount: 3,
          phase: GamePhase.stepDecision,
          config: reveriePointsConfig,
        );
        final blindPlayers = [
          blindBase.players[0].copyWith(
            carrotPoints: 12,
            hand: const [
              PlayingCard(
                id: 'bh_1',
                suit: CardSuit.heart,
                rank: CardRank.seven,
                enchantment: CardEnchantment.ember,
                emberTier: 2,
              ),
              PlayingCard(
                id: 'bh_2',
                suit: CardSuit.spade,
                rank: CardRank.ten,
                enchantment: CardEnchantment.gold,
              ),
              PlayingCard(
                id: 'bh_3',
                suit: CardSuit.diamond,
                rank: CardRank.three,
              ),
            ],
          ),
          blindBase.players[1].copyWith(
            carrotPoints: 10,
            stood: false,
            hand: const [
              PlayingCard(
                id: 'bo1_1',
                suit: CardSuit.spade,
                rank: CardRank.two,
                isBlindHidden: true,
              ),
              PlayingCard(
                id: 'bo1_2',
                suit: CardSuit.spade,
                rank: CardRank.two,
                enchantment: CardEnchantment.gold,
                isBlindHidden: true,
              ),
              PlayingCard(
                id: 'bo1_3',
                suit: CardSuit.spade,
                rank: CardRank.two,
                isBlindHidden: true,
              ),
            ],
          ),
          blindBase.players[2].copyWith(
            carrotPoints: 8,
            stepDecision: StepDecision.lockedHidden,
            hand: const [
              PlayingCard(
                id: 'bo2_1',
                suit: CardSuit.spade,
                rank: CardRank.two,
                enchantment: CardEnchantment.kingdom,
                isBlindHidden: true,
              ),
              PlayingCard(
                id: 'bo2_2',
                suit: CardSuit.spade,
                rank: CardRank.two,
                isBlindHidden: true,
              ),
            ],
          ),
          blindBase.players[3].copyWith(
            carrotPoints: 4,
            busted: true,
            hand: const [
              PlayingCard(
                id: 'bo3_1',
                suit: CardSuit.spade,
                rank: CardRank.two,
                isBlindHidden: true,
              ),
              PlayingCard(
                id: 'bo3_2',
                suit: CardSuit.spade,
                rank: CardRank.two,
                isBlindHidden: true,
              ),
              PlayingCard(
                id: 'bo3_3',
                suit: CardSuit.spade,
                rank: CardRank.two,
                isBlindHidden: true,
              ),
            ],
          ),
        ];
        final blindState = blindBase.copyWith(
          roundNumber: 4,
          stepNumber: 3,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          players: blindPlayers,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          await _renderAndCapture(
            tester,
            size: size,
            state: blindState,
            uiMeta: MatchUiMeta(
              localPlayerId: 'human',
              phaseDeadline: DateTime.now().add(const Duration(seconds: 22)),
            ),
            outputFileName:
                'preview_blind_box_table_${size.width.toInt()}x${size.height.toInt()}.png',
          );
        }

        // 3. RoundStartBanner with active modifier (火种空投) on 915x412 and 800x360
        final modBannerBase = _buildStressState(
          handCount: 3,
          phase: GamePhase.stepDecision,
          config: reveriePointsConfig,
        );
        final modBannerPlayers = [...modBannerBase.players];
        modBannerPlayers[0] = blindPlayers[0];
        final modBannerState = modBannerBase.copyWith(
          roundNumber: 5,
          stepNumber: 1,
          activeRoundModifier: RoundModifierId.emberAirdrop,
          players: modBannerPlayers,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(modBannerState),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.25,
                      child: MatchScreen(pinnedRoundStartBannerProgress: 0.5),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 250));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            await tester.pump();
            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on modifier banner ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName:
                  'preview_modifier_banner_${size.width.toInt()}x${size.height.toInt()}.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 4. Night Market Shop Overlay on 915x412 and 800x360
        final nightMarketBase = _buildStressState(
          handCount: 3,
          phase: GamePhase.shop,
          config: reveriePointsConfig,
        );
        final nmPlayers = [...nightMarketBase.players];
        nmPlayers[0] = nmPlayers[0].copyWith(
          gold: 12,
          carrotPoints: 14,
          shopState: const ShopState(
            blessingDiscountActive: true,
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
                blessingId: BlessingId.qiDeGongMing,
              ),
              ShopSlot(
                slotIndex: 1,
                kind: ShopItemKind.blessing,
                basePrice: 10,
                purchased: false,
                blessingId: BlessingId.juXiangYueJie,
                isExtraBlessing: true,
              ),
              ShopSlot(
                slotIndex: 2,
                kind: ShopItemKind.cardPack,
                basePrice: 1,
                purchased: false,
                cardPackType: CardPackType.enchanted,
              ),
              ShopSlot(
                slotIndex: 3,
                kind: ShopItemKind.changePack,
                basePrice: 1,
                purchased: false,
                changePackType: ChangePackType.enchantment,
              ),
              ShopSlot(
                slotIndex: 4,
                kind: ShopItemKind.changePack,
                basePrice: 1,
                purchased: false,
                changePackType: ChangePackType.random,
              ),
            ],
          ),
        );
        final nightMarketState = nightMarketBase.copyWith(
          roundNumber: 4,
          activeRoundModifier: RoundModifierId.nightMarket,
          players: nmPlayers,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          await _renderAndCapture(
            tester,
            size: size,
            state: nightMarketState,
            outputFileName:
                'preview_night_market_shop_${size.width.toInt()}x${size.height.toInt()}.png',
          );
        }

        // 5. 附术变化 5-option modal with disabled Ember option on 915x412 and 800x360
        final emberDisabledChangeState = _buildStressState(
          handCount: 4,
          phase: GamePhase.shop,
          config: reveriePointsConfig,
          humanInteractions: [
            PendingInteraction(
              id: 'change_preview_ember_disabled',
              kind: PendingInteractionKind.chooseChangeCardAndEffect,
              title: '附术变化：同时选择变化效果与卡牌',
              subtitle: '左侧选择 1 项附术效果，右侧选择 1 张牌库卡牌并确认（也可放弃）。',
              cardCandidates: _makeSampleHand('chgem', 7),
              changePackType: ChangePackType.enchantment,
              changeOptions: const [
                ChangeOption(
                  id: 'ench_multicolor',
                  kind: ChangeEffectKind.toEnchantment,
                  label: '赋予附术·多彩',
                  enchantment: CardEnchantment.multicolor,
                ),
                ChangeOption(
                  id: 'ench_retrospect',
                  kind: ChangeEffectKind.toEnchantment,
                  label: '赋予附术·回溯',
                  enchantment: CardEnchantment.retrospect,
                ),
                ChangeOption(
                  id: 'ench_gold',
                  kind: ChangeEffectKind.toEnchantment,
                  label: '赋予附术·黄金',
                  enchantment: CardEnchantment.gold,
                ),
                ChangeOption(
                  id: 'ench_kingdom',
                  kind: ChangeEffectKind.toEnchantment,
                  label: '赋予附术·王国',
                  enchantment: CardEnchantment.kingdom,
                ),
                ChangeOption(
                  id: 'ench_ember',
                  kind: ChangeEffectKind.toEnchantment,
                  label: '赋予附术·火种',
                  enchantment: CardEnchantment.ember,
                  disabledReason: '全桌已满 2 颗',
                ),
              ],
            ),
          ],
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          await _renderAndCapture(
            tester,
            size: size,
            state: emberDisabledChangeState,
            outputFileName:
                'preview_change_modal_ember_disabled_${size.width.toInt()}x${size.height.toInt()}.png',
          );
        }
      },
    );

    testWidgets(
      'T6 CodexScreen 4 tabs x global sources, inline search, packs/modifiers empty states, and horizontal Ember specimen on 915x412 and 800x360',
      (tester) async {
        await tester.runAsync(loadPreviewFonts);

        Future<void> captureCodexState({
          required Size size,
          required String outputFileName,
          required Future<void> Function() arrange,
        }) async {
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            await tester.pumpWidget(
              ProviderScope(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: EnchantmentClockScope(
                      pinnedPhase: 0.16,
                      child: CodexScreen(key: UniqueKey()),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await arrange();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on $outputFileName (${size.width.toInt()}x${size.height.toInt()}): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: outputFileName,
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';

          // 1. Blessings tab (全部) with 4 tabs, global source toggle & search docked in archetype row
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_blessings_all_$tag.png',
            arrange: () async {},
          );

          // 2. Packs & Changes tab (全部) + 狂想 empty state
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_packs_all_$tag.png',
            arrange: () async {
              await tester.tap(find.byKey(const Key('codex_tab_packs')));
            },
          );
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_packs_reverie_empty_$tag.png',
            arrange: () async {
              await tester.tap(find.byKey(const Key('codex_tab_packs')));
              await tester.pump();
              await tester.tap(
                find.byKey(const Key('codex_source_filter_expanded')),
              );
            },
          );

          // 3. Enchantments tab (全部 scrolled to right showing 火种 + 王国/黄金, and 狂想 showing 火种 solo)
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_enchantments_all_$tag.png',
            arrange: () async {
              await tester.tap(find.byKey(const Key('codex_tab_enchantments')));
              await tester.pump();
              await tester.drag(
                find.byKey(const Key('codex_enchantment_list')),
                const Offset(-520, 0),
              );
            },
          );
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_enchantments_ember_$tag.png',
            arrange: () async {
              await tester.tap(find.byKey(const Key('codex_tab_enchantments')));
              await tester.pump();
              await tester.tap(
                find.byKey(const Key('codex_source_filter_expanded')),
              );
            },
          );

          // 4. Modifiers tab (全部 / 狂想 9 modifiers) + 原版 empty state
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_modifiers_$tag.png',
            arrange: () async {
              await tester.tap(find.byKey(const Key('codex_tab_modifiers')));
            },
          );
          await captureCodexState(
            size: size,
            outputFileName: 'preview_codex_modifiers_official_empty_$tag.png',
            arrange: () async {
              await tester.tap(find.byKey(const Key('codex_tab_modifiers')));
              await tester.pump();
              await tester.tap(
                find.byKey(const Key('codex_source_filter_official')),
              );
            },
          );
        }
      },
    );

    testWidgets(
      'Four-seat corner deck Ember tier badges (standard 15-card & Blind Box) on 915x412 and 800x360',
      (tester) async {
        const emberT1 = PlayingCard(
          id: 'deck_emb_1',
          suit: CardSuit.heart,
          rank: CardRank.seven,
          enchantment: CardEnchantment.ember,
          emberTier: 1,
        );
        const emberT2 = PlayingCard(
          id: 'deck_emb_2',
          suit: CardSuit.spade,
          rank: CardRank.eight,
          enchantment: CardEnchantment.ember,
          emberTier: 2,
        );
        const emberT3 = PlayingCard(
          id: 'deck_emb_3',
          suit: CardSuit.diamond,
          rank: CardRank.six,
          enchantment: CardEnchantment.ember,
          emberTier: 3,
        );
        const emberT2Alt = PlayingCard(
          id: 'deck_emb_4',
          suit: CardSuit.club,
          rank: CardRank.nine,
          enchantment: CardEnchantment.ember,
          emberTier: 2,
        );

        const reverieConfig = GameBalanceConfig(
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        );

        // 1. 15-card stress table with all 4 corner decks carrying Ember badges (T1 / T2 empty pile / T3 / T2)
        final stressBase = _buildStressState(
          handCount: 15,
          config: reverieConfig,
        );
        final stressPlayers = [
          stressBase.players[0].copyWith(
            permanentDeck: [...stressBase.players[0].permanentDeck, emberT1],
            drawPile: [emberT1, ...stressBase.players[0].drawPile],
          ),
          stressBase.players[1].copyWith(
            permanentDeck: [...stressBase.players[1].permanentDeck, emberT2],
            drawPile: const [],
          ),
          stressBase.players[2].copyWith(
            permanentDeck: [...stressBase.players[2].permanentDeck, emberT3],
            drawPile: [emberT3, ...stressBase.players[2].drawPile],
          ),
          stressBase.players[3].copyWith(
            permanentDeck: [...stressBase.players[3].permanentDeck, emberT2Alt],
            drawPile: [emberT2Alt, ...stressBase.players[3].drawPile],
          ),
        ];
        final stressState = stressBase.copyWith(players: stressPlayers);

        // 2. Blind Box table with all 4 corner decks displaying public Ember badges (T1 / T2 / T3 / T1)
        final blindBase = _buildStressState(
          handCount: 4,
          config: reverieConfig,
        );
        final blindState = blindBase.copyWith(
          activeRoundModifier: RoundModifierId.blindBoxTable,
          players: [
            blindBase.players[0].copyWith(
              permanentDeck: [...blindBase.players[0].permanentDeck, emberT1],
              drawPile: [emberT1, ...blindBase.players[0].drawPile],
            ),
            blindBase.players[1].copyWith(
              permanentDeck: [...blindBase.players[1].permanentDeck, emberT2],
              drawPile: [
                const PlayingCard(
                  id: 'blind_d1',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  isBlindHidden: true,
                ),
              ],
            ),
            blindBase.players[2].copyWith(
              permanentDeck: [...blindBase.players[2].permanentDeck, emberT3],
              drawPile: [
                const PlayingCard(
                  id: 'blind_d2',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  isBlindHidden: true,
                ),
              ],
            ),
            blindBase.players[3].copyWith(
              permanentDeck: [...blindBase.players[3].permanentDeck, emberT1],
              drawPile: [
                const PlayingCard(
                  id: 'blind_d3',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  isBlindHidden: true,
                ),
              ],
            ),
          ],
        );

        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          await _renderAndCapture(
            tester,
            size: size,
            state: stressState,
            outputFileName: 'preview_ember_deck_badges_stress_$tag.png',
          );
          await _renderAndCapture(
            tester,
            size: size,
            state: blindState,
            outputFileName: 'preview_ember_deck_badges_blind_$tag.png',
          );
        }
      },
    );

    testWidgets(
      'Blind Box per-seat settlement wave reveal (Phase 1 mid-wave & Phase 2 applied) on 915x412 and 800x360',
      (tester) async {
        const humanHand = [
          PlayingCard(id: 'bb_h0', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(id: 'bb_h1', suit: CardSuit.spade, rank: CardRank.eight),
        ];
        const ai1Hand = [
          PlayingCard(id: 'bb_1_0', suit: CardSuit.club, rank: CardRank.nine),
          PlayingCard(
            id: 'bb_1_1',
            suit: CardSuit.diamond,
            rank: CardRank.ten,
            enchantment: CardEnchantment.multicolor,
          ),
        ];
        // Top seat (ai_2) currently flipping: 4 cards spanning face-up un-mirrored (0, 1) & backs turning (2 ember disguised, 3 multicolor)
        const ai2Hand = [
          PlayingCard(id: 'bb_2_0', suit: CardSuit.heart, rank: CardRank.ten),
          PlayingCard(
            id: 'bb_2_1',
            suit: CardSuit.spade,
            rank: CardRank.king,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(
            id: 'bb_2_2',
            suit: CardSuit.diamond,
            rank: CardRank.seven,
            enchantment: CardEnchantment.ember,
            emberTier: 2,
          ),
          PlayingCard(
            id: 'bb_2_3',
            suit: CardSuit.club,
            rank: CardRank.ace,
            enchantment: CardEnchantment.multicolor,
          ),
        ];
        // Right seat (ai_3) still unrevealed (masked blind cards)
        const ai3MaskedHand = [
          PlayingCard(
            id: 'bb_3_0',
            suit: CardSuit.spade,
            rank: CardRank.two,
            isBlindHidden: true,
          ),
          PlayingCard(
            id: 'bb_3_1',
            suit: CardSuit.spade,
            rank: CardRank.two,
            enchantment: CardEnchantment.kingdom,
            isBlindHidden: true,
          ),
          PlayingCard(
            id: 'bb_3_2',
            suit: CardSuit.spade,
            rank: CardRank.two,
            isBlindHidden: true,
          ),
        ];

        final revealEv = const TriggerEvent(
          id: 'ev_ss_blind_reveal_ai2',
          seatIndex: 2,
          playerId: 'ai_2',
          playerName: '卡兹戴尔巫师',
          timing: TriggerTiming.settlement,
          sourceName: '盲盒揭晓',
          sourceSubtitle: '异变 · 逐席亮牌',
          modifierId: RoundModifierId.blindBoxTable,
          effects: [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '亮牌基础点数 20 / 上限 21',
            ),
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '已有额外点数 +3',
            ),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 2,
              playerId: 'ai_2',
              snapshot: VisualSeatSnapshot(
                currentPoints: 20,
                pointLimit: 21,
                extraPoints: 3,
                busted: false,
              ),
            ),
          ],
        );

        final baseBlindRevealState = GameState(
          config: const GameBalanceConfig(
            matchFormat: MatchFormat.points,
            cardPoolMode: CardPoolMode.reverie,
            enableRoundModifiers: true,
          ),
          aiDifficulty: AiDifficulty.normal,
          roundNumber: 4,
          stepNumber: 5,
          startingPlayerIndex: 0,
          activePointerSeatIndex: 2,
          phase: GamePhase.settlingEffects,
          activeRoundModifier: RoundModifierId.blindBoxTable,
          blindRevealedPlayerIds: const ['human', 'ai_1', 'ai_2'],
          settleQueue: const [3],
          settledScores: const {
            'human': SettledScoreSnapshot(
              basePoints: 18,
              extraPoints: 4,
              finalPoints: 22,
              triggeredNotes: [],
            ),
            'ai_1': SettledScoreSnapshot(
              basePoints: 19,
              extraPoints: 2,
              finalPoints: 21,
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
              extraPoints: 4,
              busted: false,
            ),
            'ai_1': VisualSeatSnapshot(
              currentPoints: 19,
              pointLimit: 21,
              extraPoints: 2,
              busted: false,
            ),
            'ai_2': VisualSeatSnapshot(
              currentPoints: 0,
              pointLimit: 21,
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
              hp: 10,
              gold: 10,
              carrotPoints: 8,
              permanentDeck: humanHand,
              drawPile: [
                PlayingCard(
                  id: 'bb_hd0',
                  suit: CardSuit.diamond,
                  rank: CardRank.four,
                ),
              ],
              hand: humanHand,
              stood: true,
              permanentExtraPoints: 4,
              blessings: [OwnedBlessing(id: BlessingId.sanWeiMoWang)],
            ),
            PlayerState(
              id: 'ai_1',
              name: '塞什卡信使',
              seatIndex: 1,
              seatType: SeatType.ai,
              hp: 10,
              gold: 7,
              carrotPoints: 6,
              permanentDeck: ai1Hand,
              drawPile: [
                PlayingCard(
                  id: 'bb_1d0',
                  suit: CardSuit.spade,
                  rank: CardRank.six,
                ),
              ],
              hand: ai1Hand,
              stood: true,
              permanentExtraPoints: 2,
              blessings: [OwnedBlessing(id: BlessingId.zhongHun)],
            ),
            PlayerState(
              id: 'ai_2',
              name: '卡兹戴尔巫师',
              seatIndex: 2,
              seatType: SeatType.ai,
              hp: 10,
              gold: 9,
              carrotPoints: 8,
              permanentDeck: ai2Hand,
              drawPile: [
                PlayingCard(
                  id: 'bb_2d0',
                  suit: CardSuit.heart,
                  rank: CardRank.five,
                ),
              ],
              hand: ai2Hand,
              stood: true,
              permanentExtraPoints: 3,
              blessings: [OwnedBlessing(id: BlessingId.qiDePengZhang)],
            ),
            PlayerState(
              id: 'ai_3',
              name: '佩丽卡助手',
              seatIndex: 3,
              seatType: SeatType.ai,
              hp: 10,
              gold: 6,
              carrotPoints: 4,
              permanentDeck: [],
              drawPile: [
                PlayingCard(
                  id: 'blind_draw_ai_3_0',
                  suit: CardSuit.spade,
                  rank: CardRank.two,
                  isBlindHidden: true,
                ),
              ],
              hand: ai3MaskedHand,
              stood: true,
              blessings: [OwnedBlessing(id: BlessingId.moWeiZhiJin)],
            ),
          ],
        );

        final appliedBlindRevealState = baseBlindRevealState.copyWith(
          playbackEffectApplied: true,
          playbackSeatSnapshots: const {
            'human': VisualSeatSnapshot(
              currentPoints: 18,
              pointLimit: 21,
              extraPoints: 4,
              busted: false,
            ),
            'ai_1': VisualSeatSnapshot(
              currentPoints: 19,
              pointLimit: 21,
              extraPoints: 2,
              busted: false,
            ),
            'ai_2': VisualSeatSnapshot(
              currentPoints: 20,
              pointLimit: 21,
              extraPoints: 3,
              busted: false,
            ),
          },
        );

        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          // Phase 1 mid-wave (260ms = 50% of 520ms): ai_2 half-flipped, dial ??, anti-spoiler feed, ai_3 dark
          await _renderAndCapture(
            tester,
            size: size,
            state: baseBlindRevealState,
            settleDelay: const Duration(milliseconds: 260),
            outputFileName: 'preview_blind_box_reveal_wave_$tag.png',
          );
          // Phase 2 applied: ai_2 fully face-up un-mirrored, dial 20/+3, feed real points, ai_3 still dark ??
          await _renderAndCapture(
            tester,
            size: size,
            state: appliedBlindRevealState,
            settleDelay: const Duration(milliseconds: 350),
            outputFileName: 'preview_blind_box_reveal_applied_$tag.png',
          );
        }
      },
    );

    testWidgets(
      'Reverie P3 T4 screenshots: Codex 10 expanded, Shop suit badges, Settlement ember cooling bar, and Retrospect new limit on 915x412 and 800x360',
      (tester) async {
        await tester.runAsync(loadPreviewFonts);

        const reveriePointsConfig = GameBalanceConfig(
          matchFormat: MatchFormat.points,
          cardPoolMode: CardPoolMode.reverie,
          enableRoundModifiers: true,
        );

        // 1. CodexScreen filtered to 狂想 (10 expanded blessings, scrolled to show new P3 cards + 金本位)
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            await tester.pumpWidget(
              ProviderScope(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: EnchantmentClockScope(
                      pinnedPhase: 0.18,
                      child: CodexScreen(key: UniqueKey()),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.tap(
              find.byKey(const Key('codex_source_filter_expanded')),
            );
            await tester.pump();
            await tester.drag(find.byType(GridView), const Offset(0, -320));
            await tester.pump(const Duration(milliseconds: 250));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on Codex reverie 10 ($tag): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: 'preview_p3_codex_reverie_10_$tag.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 2. Codex Enchantments tab scrolled to show official cards aligned with redesigned Ember card
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            await tester.pumpWidget(
              ProviderScope(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: EnchantmentClockScope(
                      pinnedPhase: 0.22,
                      child: CodexScreen(key: UniqueKey()),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.tap(find.byKey(const Key('codex_tab_enchantments')));
            await tester.pump();
            await tester.drag(
              find.byKey(const Key('codex_enchantment_list')),
              const Offset(-520, 0),
            );
            await tester.pump(const Duration(milliseconds: 200));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on Codex ember redesign ($tag): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: 'preview_p3_codex_ember_redesign_$tag.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 3. Tabletop Scheme 1 Ember Cooling mid-flight frame (Phase 1: origin badge held,
        //    scorched-orange dashed Bezier arc + diamond spark mid-flight, right cooling card)
        final coolBase = _buildStressState(
          handCount: 3,
          phase: GamePhase.settlingEffects,
          config: reveriePointsConfig,
        );
        const coolDriftEv = TriggerEvent(
          id: 'ev_cool_shot_1',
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
        final coolPlayers = [...coolBase.players];
        final ai2DeckWithLanded = [
          coolPlayers[2].permanentDeck.first.copyWith(
            enchantment: CardEnchantment.ember,
            emberTier: 1,
          ),
          ...coolPlayers[2].permanentDeck.skip(1),
        ];
        coolPlayers[2] = coolPlayers[2].copyWith(
          permanentDeck: ai2DeckWithLanded,
          drawPile: ai2DeckWithLanded,
        );
        final coolState = coolBase.copyWith(
          roundNumber: 5,
          activeRoundModifier: RoundModifierId.emberAirdrop,
          activePointerSeatIndex: 0,
          settleQueue: const [],
          emberCoolingResolvedThisRound: true,
          players: coolPlayers,
          lastDispatchEvents: const [coolDriftEv],
          activePlaybackEvent: coolDriftEv,
          playbackEffectApplied: false,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(coolState),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.25,
                      child: MatchScreen(),
                    ),
                  ),
                ),
              ),
            );
            // Mid-flight Phase 1 frame (~50% of 480ms arc)
            await tester.pump(const Duration(milliseconds: 240));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on Ember cooling drift ($tag): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: 'preview_p3_ember_cooling_drift_$tag.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 3.5. Tabletop draw-time Ember upgrade pass mid-flight frame (Phase 1: launches
        //      from carrier hand center, avoids dial, hides target badge until Phase 2)
        const drawPassEv = TriggerEvent(
          id: 'ev_pass_shot_1',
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
        final drawPassState = coolState.copyWith(
          phase: GamePhase.resolvingStep,
          lastDispatchEvents: const [drawPassEv],
          activePlaybackEvent: drawPassEv,
          playbackEffectApplied: false,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(drawPassState),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.25,
                      child: MatchScreen(),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 240));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on Ember draw pass ($tag): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: 'preview_p3_ember_draw_pass_$tag.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }

        // 4. Clean 4-row Settlement overlay (ember cooling summary bar removed)
        const settlementHand = [
          PlayingCard(id: 'se_h1', suit: CardSuit.heart, rank: CardRank.king),
          PlayingCard(
            id: 'se_h2',
            suit: CardSuit.spade,
            rank: CardRank.queen,
            enchantment: CardEnchantment.gold,
          ),
          PlayingCard(id: 'se_h3', suit: CardSuit.club, rank: CardRank.jack),
        ];
        final settlementBase = _buildStressState(
          handCount: 3,
          phase: GamePhase.roundSettlement,
          config: reveriePointsConfig,
        );
        final settlementState = settlementBase.copyWith(
          roundNumber: 5,
          activeRoundModifier: RoundModifierId.emberAirdrop,
          lastSettlement: const RoundSettlementRecord(
            roundNumber: 5,
            results: [
              PlayerRoundResult(
                playerId: 'human',
                playerName: '管理员',
                rank: 1,
                busted: false,
                basePoints: 30,
                extraPoints: 18,
                finalPoints: 48,
                pointLimit: 30,
                hpDelta: 0,
                hpAfter: 10,
                goldDelta: 6,
                pointsDelta: 5,
                pointsAfter: 19,
                rankPointsDelta: 4,
                bonusPointsDelta: 1,
                handSnapshot: settlementHand,
                notes: [],
              ),
              PlayerRoundResult(
                playerId: 'ai_1',
                playerName: '塞什卡信使',
                rank: 2,
                busted: false,
                basePoints: 21,
                extraPoints: 8,
                finalPoints: 29,
                pointLimit: 24,
                hpDelta: 0,
                hpAfter: 10,
                goldDelta: 5,
                pointsDelta: 2,
                pointsAfter: 14,
                rankPointsDelta: 2,
                handSnapshot: settlementHand,
                notes: [],
              ),
              PlayerRoundResult(
                playerId: 'ai_2',
                playerName: '卡兹戴尔巫师',
                rank: 3,
                busted: false,
                basePoints: 19,
                extraPoints: 4,
                finalPoints: 23,
                pointLimit: 21,
                hpDelta: 0,
                hpAfter: 10,
                goldDelta: 4,
                pointsDelta: 1,
                pointsAfter: 9,
                rankPointsDelta: 1,
                handSnapshot: settlementHand,
                notes: [],
              ),
              PlayerRoundResult(
                playerId: 'ai_3',
                playerName: '佩丽卡助手',
                rank: 4,
                busted: true,
                basePoints: 26,
                extraPoints: 0,
                finalPoints: 26,
                pointLimit: 21,
                hpDelta: 0,
                hpAfter: 10,
                goldDelta: 3,
                pointsDelta: 0,
                pointsAfter: 4,
                rankPointsDelta: 0,
                handSnapshot: settlementHand,
                notes: [],
              ),
            ],
          ),
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          await _renderAndCapture(
            tester,
            size: size,
            state: settlementState,
            outputFileName: 'preview_p3_settlement_clean_$tag.png',
          );
        }

        // 5. Retrospect keep preview modal with generic prompt + numeric limit delta (+5)
        const retroHand = [
          PlayingCard(id: 'rh1', suit: CardSuit.spade, rank: CardRank.three),
          PlayingCard(id: 'rh2', suit: CardSuit.heart, rank: CardRank.four),
          PlayingCard(id: 'rh3', suit: CardSuit.club, rank: CardRank.five),
          PlayingCard(id: 'rh4', suit: CardSuit.diamond, rank: CardRank.five),
          PlayingCard(id: 'rh5', suit: CardSuit.heart, rank: CardRank.three),
        ];
        const retroRevealed = PlayingCard(
          id: 'rh_rev',
          suit: CardSuit.spade,
          rank: CardRank.three,
          enchantment: CardEnchantment.retrospect,
        );
        final retroBase = _buildStressState(
          handCount: 5,
          phase: GamePhase.resolvingStep,
          config: reveriePointsConfig,
        );
        final retroPlayers = [...retroBase.players];
        retroPlayers[0] = retroPlayers[0].copyWith(
          permanentLimitBonus: 0,
          roundLimitBonus: 0,
          hand: retroHand,
          permanentDeck: [...retroHand, retroRevealed],
          blessings: const [
            OwnedBlessing(id: BlessingId.guiYi, chosenSuit: CardSuit.spade),
            OwnedBlessing(id: BlessingId.xieTongZuoZhan),
            OwnedBlessing(id: BlessingId.juShaChengTa),
          ],
          pendingInteractions: const [
            PendingInteraction(
              id: 'retro_p3_preview',
              kind: PendingInteractionKind.retrospectDiscard,
              title: '附术·回溯',
              subtitle: '抽到了 ♠3，是否丢弃这张牌？',
              cardCandidates: [retroRevealed],
            ),
          ],
        );
        final retroState = retroBase.copyWith(
          roundNumber: 5,
          players: retroPlayers,
        );
        for (final size in const [Size(915, 412), Size(800, 360)]) {
          final tag = '${size.width.toInt()}x${size.height.toInt()}';
          final boundaryKey = GlobalKey();
          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          try {
            final container = ProviderContainer(
              overrides: [
                matchControllerProvider.overrideWith(
                  () => _FixedMatchController(retroState),
                ),
              ],
            );
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const EnchantmentClockScope(
                      pinnedPhase: 0.25,
                      child: MatchScreen(),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump();

            expect(
              errors,
              isEmpty,
              reason:
                  'Errors on Retrospect new limit ($tag): '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
            );
            await captureBoundaryPng(
              tester,
              boundaryKey: boundaryKey,
              outputFileName: 'preview_p3_retrospect_new_limit_$tag.png',
            );
          } finally {
            FlutterError.onError = prevHandler;
            tester.view.resetPhysicalSize();
          }
        }
      },
    );
  });
}
