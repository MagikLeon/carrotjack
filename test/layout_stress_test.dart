import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/engine/models/trigger_event.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/state/match_view_state.dart';
import 'package:carrotjack/ui/screens/home_screen.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/screens/rules_settings_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/enchantment_clock.dart';
import 'package:carrotjack/ui/widgets/playing_card_widget.dart';
import 'package:carrotjack/ui/widgets/wushu_icon.dart';

class _FixedMatchController extends MatchController {
  _FixedMatchController(this._fixedState);
  final GameState _fixedState;

  @override
  GameState? build() => _fixedState;

  void replaceState(GameState next) {
    state = next;
  }
}

Future<void> _loadPreviewFonts() async {
  // Load Arial regular + bold (includes ASCII + ♠ ♥ ♣ ♦ suit glyphs) as primary
  // Roboto, and Windows CJK regular + bold TTF fonts as Microsoft YaHei fallback
  // so exported screenshots show crisp Chinese + numbers + bold weights instead
  // of Ahem test boxes or flat regular-only text.
  const latinFontSets = [
    [r'C:\Windows\Fonts\arial.ttf', r'C:\Windows\Fonts\arialbd.ttf'],
    [r'C:\Windows\Fonts\seguisym.ttf'],
  ];
  for (final paths in latinFontSets) {
    final existing = paths.map(File.new).where((f) => f.existsSync()).toList();
    if (existing.isNotEmpty) {
      final loader = FontLoader('Roboto');
      for (final file in existing) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
      break;
    }
  }

  const cjkFontSets = [
    [r'C:\Windows\Fonts\Deng.ttf', r'C:\Windows\Fonts\Dengb.ttf'],
    [r'C:\Windows\Fonts\simhei.ttf'],
    [r'C:\Windows\Fonts\msyh.ttc', r'C:\Windows\Fonts\msyhbd.ttc'],
  ];
  for (final paths in cjkFontSets) {
    final existing = paths.map(File.new).where((f) => f.existsSync()).toList();
    if (existing.isNotEmpty) {
      final loader = FontLoader('Microsoft YaHei');
      for (final file in existing) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
      break;
    }
  }

  // Also load MaterialIcons if present in the local Flutter SDK cache.
  final iconFontFile = _findMaterialIconsFont();
  if (iconFontFile != null) {
    final bytes = await iconFontFile.readAsBytes();
    final loader = FontLoader('MaterialIcons');
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

File? _findMaterialIconsFont() {
  final sep = Platform.pathSeparator;
  final relFromRoot = [
    'bin',
    'cache',
    'artifacts',
    'material_fonts',
    'MaterialIcons-Regular.otf',
  ].join(sep);

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final file = File('$flutterRoot$sep$relFromRoot');
    if (file.existsSync()) return file;
  }

  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final rel in [
      ['material_fonts', 'MaterialIcons-Regular.otf'].join(sep),
      ['artifacts', 'material_fonts', 'MaterialIcons-Regular.otf'].join(sep),
      relFromRoot,
    ]) {
      final candidate = File('${dir.path}$sep$rel');
      if (candidate.existsSync()) return candidate;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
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
  List<PendingInteraction> humanInteractions = const [],
  Map<String, SettledScoreSnapshot> settledScores = const {},
  String? activeSettlementBanner,
}) {
  final hands = List.generate(4, (seat) => _makeSampleHand('p$seat', handCount));
  final extraPile = _makeSampleHand('deck', 4);

  return GameState(
    config: GameBalanceConfig.standard,
    aiDifficulty: AiDifficulty.normal,
    roundNumber: 5,
    stepNumber: handCount,
    startingPlayerIndex: 0,
    activePointerSeatIndex: 0,
    phase: phase,
    settledScores: settledScores,
    activeSettlementBanner: activeSettlementBanner,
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

class _FixedUiMetaNotifier extends MatchUiMetaNotifier {
  _FixedUiMetaNotifier(this._fixedMeta);
  final MatchUiMeta _fixedMeta;

  @override
  MatchUiMeta build() => _fixedMeta;
}

Future<void> _renderAndCapture(
  WidgetTester tester, {
  required Size size,
  required GameState state,
  required String outputFileName,
  MatchUiMeta? uiMeta,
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
    await tester.runAsync(() => _loadPreviewFonts());

    final container = ProviderContainer(
      overrides: [
        matchControllerProvider.overrideWith(() => _FixedMatchController(state)),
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
    await tester.pump(const Duration(milliseconds: 400));
    // Allow local .webp Image.asset decoders to complete before capturing PNG
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await tester.pump();

    // Assert zero layout overflows or Flutter framework errors!
    expect(
      errors,
      isEmpty,
      reason:
          'Found FlutterError(s) on ${size.width.toInt()}x${size.height.toInt()} ($outputFileName): '
          '${errors.map((e) => e.exceptionAsString()).join('\n')}',
    );

    // Export real PNG preview for visual inspection
    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('test_screenshots');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final file = File('${dir.path}/$outputFileName');
      await file.writeAsBytes(byteData!.buffer.asUint8List());
    });
  } finally {
    FlutterError.onError = prevHandler;
    tester.view.resetPhysicalSize();
  }
}

void main() {
  group('Layout Stress Tests (15-card max, 8-card row, 2-card clearance, Change modal, Settlement banner)', () {
    testWidgets('All 4 players with 15 cards on 915x412 (zero overflow + PNG)',
        (tester) async {
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: _buildStressState(handCount: 15),
        outputFileName: 'stress_15cards_915x412.png',
      );
    });

    testWidgets('All 4 players with 15 cards on compact 800x360 (zero overflow + PNG)',
        (tester) async {
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: _buildStressState(handCount: 15),
        outputFileName: 'stress_15cards_800x360.png',
      );
    });

    testWidgets('All 4 players with 8 cards (single-row max) on 915x412 (zero overflow + PNG)',
        (tester) async {
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: _buildStressState(handCount: 8),
        outputFileName: 'stress_8cards_915x412.png',
      );
    });

    testWidgets('0-card extreme + upright seat status badges on 800x360',
        (tester) async {
      final base = _buildStressState(handCount: 0);
      final players = [...base.players];
      players[0] = players[0].copyWith(stepDecision: StepDecision.draw);
      players[1] = players[1].copyWith(stood: true, drawPile: const []);
      players[2] = players[2].copyWith(stepDecision: StepDecision.stand);
      players[3] = players[3].copyWith(busted: true, stood: true);
      final state = base.copyWith(
        stepNumber: 3,
        phase: GamePhase.stepDecision,
        players: players,
      );
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: state,
        outputFileName: 'stress_0cards_badges_800x360.png',
      );
    });

    testWidgets('0-card extreme + upright seat status badges on 915x412',
        (tester) async {
      final base = _buildStressState(handCount: 0);
      final players = [...base.players];
      players[0] = players[0].copyWith(stepDecision: StepDecision.draw);
      players[1] = players[1].copyWith(stood: true, drawPile: const []);
      players[2] = players[2].copyWith(stepDecision: StepDecision.stand);
      players[3] = players[3].copyWith(busted: true, stood: true);
      final state = base.copyWith(
        stepNumber: 3,
        phase: GamePhase.stepDecision,
        players: players,
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'stress_0cards_badges_915x412.png',
      );
    });

    testWidgets('15-card resolvingStep draw/stand/bust badges on 800x360',
        (tester) async {
      final base = _buildStressState(handCount: 15);
      final state = base.copyWith(
        stepNumber: 3,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0, 2],
        activePointerSeatIndex: 0,
      );
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: state,
        outputFileName: 'stress_15cards_resolving_800x360.png',
      );
    });

    testWidgets('15-card resolvingStep draw/stand/bust badges on 915x412',
        (tester) async {
      final base = _buildStressState(handCount: 15);
      final state = base.copyWith(
        stepNumber: 3,
        phase: GamePhase.resolvingStep,
        revealDrawQueue: const [0, 2],
        activePointerSeatIndex: 0,
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'stress_15cards_resolving_915x412.png',
      );
    });

    testWidgets('Roster sync: deciding, decided, stand, eliminated on 800x360',
        (tester) async {
      final base = _buildStressState(handCount: 4);
      final players = [...base.players];
      players[0] = players[0].copyWith(stepDecision: StepDecision.none);
      players[1] = players[1].copyWith(stood: true);
      players[2] = players[2].copyWith(stepDecision: StepDecision.draw);
      players[3] = players[3].copyWith(hp: 0);
      final state = base.copyWith(
        stepNumber: 3,
        phase: GamePhase.stepDecision,
        players: players,
      );
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: state,
        outputFileName: 'stress_roster_sync_800x360.png',
      );
    });

    testWidgets('Early game 2 cards + active settlement playback banner on 915x412',
        (tester) async {
      final state = _buildStressState(
        handCount: 2,
        phase: GamePhase.settlingEffects,
        settledScores: const {
          'human': SettledScoreSnapshot(
            basePoints: 66,
            extraPoints: 9,
            finalPoints: 75,
            triggeredNotes: ['三位魔王：凑齐J/Q/K，当前点数变为66', '联姻：额外点数+3，金块+3，恢复2萝卜点'],
          ),
        },
        activeSettlementBanner:
            '管理员 结算触发：三位魔王：凑齐J/Q/K，当前点数变为66 · 联姻：额外点数+3，金块+3，恢复2萝卜点',
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_2cards_settlement_915x412.png',
      );
    });

    testWidgets('Simultaneous Change Pack overlay (4 options + 7 cards) on 915x412',
        (tester) async {
      final candidates = _makeSampleHand('chg', 7);
      const options = [
        ChangeOption(
          id: 'opt_1',
          label: '附术·多彩',
          kind: ChangeEffectKind.toEnchantment,
          enchantment: CardEnchantment.multicolor,
        ),
        ChangeOption(
          id: 'opt_2',
          label: '删除',
          kind: ChangeEffectKind.deleteCard,
        ),
        ChangeOption(
          id: 'opt_3',
          label: '变为梅花',
          kind: ChangeEffectKind.toSuit,
          suit: CardSuit.club,
        ),
        ChangeOption(
          id: 'opt_4',
          label: '变为 A',
          kind: ChangeEffectKind.toAce,
        ),
      ];
      final state = _buildStressState(
        handCount: 3,
        phase: GamePhase.shop,
        humanInteractions: [
          PendingInteraction(
            id: 'change_preview',
            kind: PendingInteractionKind.chooseChangeCardAndEffect,
            title: '卡牌变化（4选1）',
            subtitle: '请同时选择 1 项变化效果与 1 张卡牌，或点击右上角放弃变化',
            cardCandidates: candidates,
            changeOptions: options,
          ),
        ],
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_change_modal_915x412.png',
      );
    });

    testWidgets('Separated Trigger Card (暴君 +10) & dial delta badges on 915x412',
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
    });

    testWidgets('Separated Trigger Card (“壮大” +1/+1) on AI seat & dial delta badge on 915x412',
        (tester) async {
      const ev = TriggerEvent(
        id: 'ev_preview_zhuangda',
        seatIndex: 1,
        playerId: 'ai_1',
        playerName: '塞什卡信使',
        timing: TriggerTiming.drawEffect,
        sourceName: '“壮大”',
        sourceSubtitle: '巫术祝福效果触发',
        blessingId: BlessingId.zhuangDa,
        effects: [
          TriggerEffectItem(
            icon: TriggerEffectIcon.limitUp,
            label: '本轮点数上限 +1',
          ),
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: '巫术金块 +1',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 1,
            playerId: 'ai_1',
            limitDelta: 1,
            snapshot: VisualSeatSnapshot(
              currentPoints: 18,
              pointLimit: 24,
              extraPoints: 4,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 4,
        phase: GamePhase.resolvingStep,
      );
      final state = base.copyWith(
        activePointerSeatIndex: 1,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'ai_1': VisualSeatSnapshot(
            currentPoints: 18,
            pointLimit: 24,
            extraPoints: 4,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_trigger_zhuangda_915x412.png',
      );
    });

    testWidgets('Separated Trigger Card (“簇拥” 2 effects) unclipped on compact 800x360',
        (tester) async {
      const ev = TriggerEvent(
        id: 'ev_preview_cuyong_compact',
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
          TriggerEffectItem(
            icon: TriggerEffectIcon.gold,
            label: '巫术金块 +2',
          ),
        ],
        seatDeltas: [
          TriggerSeatDelta(
            seatIndex: 2,
            playerId: 'ai_2',
            extraDelta: 2,
            snapshot: VisualSeatSnapshot(
              currentPoints: 25,
              pointLimit: 28,
              extraPoints: 4,
              busted: false,
            ),
          ),
        ],
      );

      final base = _buildStressState(
        handCount: 5,
        phase: GamePhase.settlingEffects,
      );
      final state = base.copyWith(
        activePointerSeatIndex: 2,
        activePlaybackEvent: ev,
        playbackSeatSnapshots: const {
          'ai_2': VisualSeatSnapshot(
            currentPoints: 25,
            pointLimit: 28,
            extraPoints: 4,
            busted: false,
          ),
        },
      );
      await _renderAndCapture(
        tester,
        size: const Size(800, 360),
        state: state,
        outputFileName: 'preview_trigger_cuyong_800x360.png',
      );
    });

    test('All 79 local icon assets exist on disk (55 blessings + 9 packs + 11 changes + 4 enchantments)', () {
      for (final b in BlessingId.values) {
        expect(
          File('assets/icons/blessings/${b.name}.webp').existsSync(),
          isTrue,
          reason: 'Missing blessing icon for ${b.name}',
        );
      }
      for (final p in CardPackType.values) {
        expect(
          File('assets/icons/packs/${p.name}.webp').existsSync(),
          isTrue,
          reason: 'Missing card pack icon for ${p.name}',
        );
      }
      expect(File('assets/icons/packs/change.webp').existsSync(), isTrue);
      final allChangeOptions = <ChangeOption>[
        const ChangeOption(id: 'to7', kind: ChangeEffectKind.toSeven, label: '7'),
        const ChangeOption(id: 'toA', kind: ChangeEffectKind.toAce, label: 'A'),
        const ChangeOption(id: 'del', kind: ChangeEffectKind.deleteCard, label: '删除'),
        for (final s in CardSuit.values)
          ChangeOption(id: 's_${s.name}', kind: ChangeEffectKind.toSuit, label: s.label, suit: s),
        for (final e in CardEnchantment.values)
          ChangeOption(id: 'e_${e.name}', kind: ChangeEffectKind.toEnchantment, label: e.label, enchantment: e),
      ];
      for (final opt in allChangeOptions) {
        final path = ChangeEffectIconWidget.assetPath(opt);
        expect(path, isNotNull, reason: 'Missing assetPath for ${opt.id}');
        expect(
          File(path!).existsSync(),
          isTrue,
          reason: 'Missing change effect icon at $path',
        );
      }
      for (final e in CardEnchantment.values) {
        expect(
          File('assets/icons/enchantments/${e.name}.webp').existsSync(),
          isTrue,
          reason: 'Missing enchantment icon for ${e.name}',
        );
      }
      expect(File('assets/cards/normal_back.jpg').existsSync(), isTrue);
      for (final sfx in [
        'ui_click.wav',
        'card_deal.wav',
        'card_flip.wav',
        'stand_lock.wav',
        'lock_toggle.wav',
        'shop_buy.wav',
        'shop_refresh.wav',
        'blessing_trigger.wav',
        'bust_alarm.wav',
      ]) {
        expect(
          File('assets/audio/$sfx').existsSync(),
          isTrue,
          reason: 'Missing SFX asset: $sfx',
        );
      }
    });

    testWidgets('Witch Shop with real bundled blessing & pack icons on 915x412',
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
      final state = base.copyWith(players: players);

      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_shop_icons_915x412.png',
      );
    });

    testWidgets('Round 1 3-slot centered Witch Shop (同花纯色 + 彩花多色) on 915x412',
        (tester) async {
      final base = _buildStressState(handCount: 2, phase: GamePhase.shop);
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
            blessingId: BlessingId.zhuangDa,
          ),
          ShopSlot(
            slotIndex: 1,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            locked: true,
            blessingId: BlessingId.huaCheYouXing,
          ),
          ShopSlot(
            slotIndex: 2,
            kind: ShopItemKind.blessing,
            basePrice: 6,
            purchased: false,
            blessingId: BlessingId.qiDeJieFang,
          ),
        ],
      );
      final players = [...base.players];
      players[0] = players[0].copyWith(
        shopState: shop,
        hp: 10,
        gold: 6,
        blessings: const [],
      );
      final state = base.copyWith(roundNumber: 1, players: players);

      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_shop_round1_3slots_915x412.png',
      );
    });

    testWidgets('All 4 corner decks showing their top card enchantment backs on 915x412',
        (tester) async {
      final base = _buildStressState(handCount: 3, phase: GamePhase.stepDecision);
      final players = [...base.players];
      const topEnchants = [
        CardEnchantment.gold,
        CardEnchantment.multicolor,
        CardEnchantment.retrospect,
        CardEnchantment.kingdom,
      ];
      for (int i = 0; i < 4; i++) {
        final topCard = PlayingCard(
          id: 'top_ench_$i',
          suit: CardSuit.values[i],
          rank: CardRank.ace,
          enchantment: topEnchants[i],
        );
        final rest = players[i].drawPile;
        players[i] = players[i].copyWith(drawPile: [topCard, ...rest]);
      }
      final state = base.copyWith(players: players);

      await _renderAndCapture(
        tester,
        size: const Size(915, 412),
        state: state,
        outputFileName: 'preview_enchanted_decks_915x412.png',
      );
    });

    testWidgets('Showcase all 4 new enchanted card faces & motion keyframes on 915x412',
        (tester) async {
      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.runAsync(() => _loadPreviewFonts());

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
                            for (int i = 0; i < showcaseCards.length; i++) ...[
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
                                    mainAxisAlignment: MainAxisAlignment.center,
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
                                        pinnedPhase: (showcaseCards[i].$4 + 0.25) % 1.0,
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
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump();

        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('test_screenshots');
          if (!dir.existsSync()) dir.createSync(recursive: true);
          await File('${dir.path}/preview_enchanted_faces_915x412.png')
              .writeAsBytes(byteData!.buffer.asUint8List());
        });
      } finally {
        tester.view.resetPhysicalSize();
      }
    });

    testWidgets('Mid-animation preview of 7的膨胀 sequential card destruction on 915x412',
        (tester) async {
      final base = _buildStressState(handCount: 4, phase: GamePhase.settlingEffects);
      final targetIds = [
        base.players[0].hand[1].id,
        base.players[0].hand[3].id,
      ];
      final ev = TriggerEvent(
        id: 'ev_destroy_preview',
        seatIndex: 0,
        playerId: 'human',
        playerName: '管理员',
        timing: TriggerTiming.settlement,
        sourceName: '7的膨胀',
        sourceSubtitle: '结算祝福效果触发',
        blessingId: BlessingId.qiDePengZhang,
        removedCardIds: targetIds,
        effects: const [
          TriggerEffectItem(
            icon: TriggerEffectIcon.card,
            label: '删除 2 张非 7 手牌',
          ),
        ],
      );
      final state = base.copyWith(
        activePointerSeatIndex: 0,
        activePlaybackEvent: ev,
      );

      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      try {
        await tester.runAsync(() => _loadPreviewFonts());
        final container = ProviderContainer(
          overrides: [
            matchControllerProvider.overrideWith(() => _FixedMatchController(state)),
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
        // Pump ~260ms into the sequential destruction so card 1 is slashed & card 2 is lifted!
        await tester.pump(const Duration(milliseconds: 260));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump();

        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('test_screenshots');
          if (!dir.existsSync()) dir.createSync(recursive: true);
          await File('${dir.path}/preview_destroy_animation_915x412.png')
              .writeAsBytes(byteData!.buffer.asUint8List());
        });
      } finally {
        tester.view.resetPhysicalSize();
      }
    });

    testWidgets('Showcase J/Q/K Endfield rabbit face cards (plain + enchanted) on 915x412',
        (tester) async {
      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      try {
        await tester.runAsync(() => _loadPreviewFonts());

        final rowPlain = [
          ('A · 王牌 (黑桃)', const PlayingCard(id: 'fa_s', suit: CardSuit.spade, rank: CardRank.ace)),
          ('A · 王牌 (方片)', const PlayingCard(id: 'fa_d', suit: CardSuit.diamond, rank: CardRank.ace)),
          ('J · 侍从兔 (黑桃)', const PlayingCard(id: 'fj_s', suit: CardSuit.spade, rank: CardRank.jack)),
          ('Q · 王后兔 (红桃)', const PlayingCard(id: 'fq_h', suit: CardSuit.heart, rank: CardRank.queen)),
          ('K · 国王兔 (黑桃)', const PlayingCard(id: 'fk_s', suit: CardSuit.spade, rank: CardRank.king)),
          ('10 · 普通牌对比', const PlayingCard(id: 'fn_10', suit: CardSuit.club, rank: CardRank.ten)),
        ];
        final rowEnch = [
          ('黄金 × K', const PlayingCard(id: 'fe_g', suit: CardSuit.heart, rank: CardRank.king, enchantment: CardEnchantment.gold)),
          ('回溯 × A', const PlayingCard(id: 'fe_r', suit: CardSuit.spade, rank: CardRank.ace, enchantment: CardEnchantment.retrospect)),
          ('多彩 × Q', const PlayingCard(id: 'fe_m', suit: CardSuit.heart, rank: CardRank.queen, enchantment: CardEnchantment.multicolor)),
          ('王国 × J', const PlayingCard(id: 'fe_k', suit: CardSuit.club, rank: CardRank.jack, enchantment: CardEnchantment.kingdom)),
        ];

        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildEndfieldTheme(),
              home: Scaffold(
                backgroundColor: EndfieldColors.bgCanvas,
                body: EnchantmentClockScope(
                  pinnedPhase: 0.08,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          '王牌（A）与肖像牌（J / Q / K）卡面实测对比',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: Row(
                            children: [
                              for (int i = 0; i < rowPlain.length; i++) ...[
                                if (i > 0) const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(color: EndfieldColors.borderBright),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          rowPlain[i].$1,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: EndfieldColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        PlayingCardWidget(
                                          card: rowPlain[i].$2,
                                          width: 78,
                                          height: 110,
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            PlayingCardWidget(
                                              card: rowPlain[i].$2,
                                              width: 44,
                                              height: 58,
                                            ),
                                            const SizedBox(width: 8),
                                            PlayingCardWidget(
                                              card: rowPlain[i].$2,
                                              width: 34,
                                              height: 46,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: EndfieldColors.borderBright),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              for (final item in rowEnch)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    PlayingCardWidget(
                                      card: item.$2,
                                      width: 58,
                                      height: 82,
                                    ),
                                    const SizedBox(width: 8),
                                    PlayingCardWidget(
                                      card: item.$2,
                                      width: 38,
                                      height: 52,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      item.$1,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();

        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('test_screenshots');
          if (!dir.existsSync()) dir.createSync(recursive: true);
          await File('${dir.path}/preview_face_cards_915x412.png')
              .writeAsBytes(byteData!.buffer.asUint8List());
        });
      } finally {
        tester.view.resetPhysicalSize();
      }
    });

    testWidgets('Upgraded HomeScreen with live Endfield rabbit hero card fan on 915x412',
        (tester) async {
      final boundaryKey = GlobalKey();
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1.0;
      try {
        await tester.runAsync(() => _loadPreviewFonts());

        await tester.pumpWidget(
          ProviderScope(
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
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump();

        expect(tester.takeException(), isNull);

        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('test_screenshots');
          if (!dir.existsSync()) dir.createSync(recursive: true);
          await File('${dir.path}/preview_home_screen_915x412.png')
              .writeAsBytes(byteData!.buffer.asUint8List());
        });

        // Verify rotary carousel interaction: tap centered golden card -> flips to enchanted back!
        expect(find.text('附术·黄金'), findsOneWidget);
        await tester.tap(find.byKey(const Key('hero_tap_k_gold')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('附术卡背'), findsOneWidget);

        // Rotating away auto-flips the previous card back to face-up
        await tester.tap(find.byKey(const Key('hero_next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 460));
        expect(find.text('附术·多彩'), findsOneWidget);

        // Rotate via next arrow until the card back reaches center (index 3 -> 4 -> 0)
        await tester.tap(find.byKey(const Key('hero_next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byKey(const Key('hero_next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('ENDFIELD 卡背'), findsOneWidget);

        // Capture card-back centered at 1.50 ratio to visually verify all 4 white borders
        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2.0);
          final byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('test_screenshots');
          if (!dir.existsSync()) dir.createSync(recursive: true);
          await File('${dir.path}/preview_home_back_915x412.png')
              .writeAsBytes(byteData!.buffer.asUint8List());
        });

        // Centered card back flips open into a random card!
        await tester.tap(find.byKey(const Key('hero_tap_back')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 520));
        expect(find.text('点击翻开，随机抽出一张牌。'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        tester.view.resetPhysicalSize();
      }
    });

    testWidgets('RulesSettingsScreen layout & scroll screenshots on 800x360 and 915x412',
        (tester) async {
      await tester.runAsync(() => _loadPreviewFonts());

      for (final size in [const Size(915, 412), const Size(800, 360)]) {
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

          final w = size.width.toInt();
          final h = size.height.toInt();
          await tester.runAsync(() async {
            final boundary = boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2.0);
            final byteData =
                await image.toByteData(format: ui.ImageByteFormat.png);
            final dir = Directory('test_screenshots');
            if (!dir.existsSync()) dir.createSync(recursive: true);
            await File('${dir.path}/preview_settings_${w}x$h.png')
                .writeAsBytes(byteData!.buffer.asUint8List());
          });

          // On compact 800x360, verify the right settings scroll view reaches bottom cleanly
          if (w == 800) {
            final scrollable = find.byType(SingleChildScrollView);
            expect(scrollable, findsOneWidget);
            await tester.drag(scrollable, const Offset(0, -520));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull);

            expect(find.byKey(const Key('copy_github_repo_button')), findsOneWidget);
            expect(find.byKey(const Key('copy_github_release_button')), findsOneWidget);

            await tester.runAsync(() async {
              final boundary = boundaryKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 2.0);
              final byteData =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              final dir = Directory('test_screenshots');
              await File('${dir.path}/preview_settings_800x360_scrolled.png')
                  .writeAsBytes(byteData!.buffer.asUint8List());
            });

            // Verify copy button writes expected URL and shows floating feedback
            String? copiedText;
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>?;
                copiedText = args?['text'] as String?;
              }
              return null;
            });
            try {
              await tester.tap(find.byKey(const Key('copy_github_release_button')));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 250));
              expect(
                copiedText,
                'https://github.com/MagikLeon/carrotjack/releases/latest',
              );
              expect(find.textContaining('已复制最新版下载页链接'), findsOneWidget);
              expect(tester.takeException(), isNull);
            } finally {
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                  .setMockMethodCallHandler(SystemChannels.platform, null);
            }
          }
        } finally {
          tester.view.resetPhysicalSize();
        }
      }
    });

    testWidgets('Bust vermilion pulse, winner golden sector sweep, and MatchOver recap PNGs (915x412 & 800x360)',
        (tester) async {
      final base = _buildStressState(handCount: 4);

      // 1. Bust vermilion pulse mid-frame (human self-bust)
      final bustPlayers = [...base.players];
      bustPlayers[0] = bustPlayers[0].copyWith(busted: true, stood: true);
      final bustState = base.copyWith(
        phase: GamePhase.resolvingStep,
        players: bustPlayers,
        activePointerSeatIndex: 0,
        activePlaybackEvent: const TriggerEvent(
          id: 'stress_bust_human',
          seatIndex: 0,
          playerId: 'human',
          playerName: '管理员',
          timing: TriggerTiming.bust,
          sourceName: '爆牌',
          sourceSubtitle: '当前点数超过上限',
          effects: [
            TriggerEffectItem(icon: TriggerEffectIcon.bust, label: '超出上限'),
          ],
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'human',
              snapshot: VisualSeatSnapshot(
                currentPoints: 26,
                pointLimit: 21,
                extraPoints: 0,
                busted: true,
              ),
            ),
          ],
        ),
      );
      {
        final boundaryKey = GlobalKey();
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        try {
          await tester.runAsync(() => _loadPreviewFonts());
          final controller = _FixedMatchController(base);
          final container = ProviderContainer(
            overrides: [
              matchControllerProvider.overrideWith(() => controller),
            ],
          );
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const MatchScreen(),
                  ),
                ),
              ),
            ),
          );
          // Let existing hand cards finish initial fade-in before bust hits
          await tester.pump(const Duration(milliseconds: 300));
          controller.replaceState(bustState);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 65));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.runAsync(() async {
            final boundary = boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2.0);
            final byteData =
                await image.toByteData(format: ui.ImageByteFormat.png);
            final dir = Directory('test_screenshots');
            if (!dir.existsSync()) dir.createSync(recursive: true);
            await File('${dir.path}/preview_bust_pulse_915x412.png')
                .writeAsBytes(byteData!.buffer.asUint8List());
          });
        } finally {
          tester.view.resetPhysicalSize();
        }
      }

      // 2. Settlement 1st-place golden sector sweep mid-frame (human rank #1)
      final sweepState = base.copyWith(
        phase: GamePhase.settlingEffects,
        settleQueue: const [],
        activePointerSeatIndex: 0,
        settledScores: const {
          'human': SettledScoreSnapshot(
            basePoints: 21,
            extraPoints: 6,
            finalPoints: 27,
            triggeredNotes: [],
          ),
          'ai_1': SettledScoreSnapshot(
            basePoints: 19,
            extraPoints: 4,
            finalPoints: 23,
            triggeredNotes: [],
          ),
          'ai_2': SettledScoreSnapshot(
            basePoints: 18,
            extraPoints: 3,
            finalPoints: 21,
            triggeredNotes: [],
          ),
          'ai_3': SettledScoreSnapshot(
            basePoints: 17,
            extraPoints: 0,
            finalPoints: 17,
            triggeredNotes: [],
          ),
        },
      );
      {
        final boundaryKey = GlobalKey();
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        try {
          await tester.runAsync(() => _loadPreviewFonts());
          final container = ProviderContainer(
            overrides: [
              matchControllerProvider
                  .overrideWith(() => _FixedMatchController(sweepState)),
            ],
          );
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: EnchantmentClockScope(
                pinnedPhase: 0.25,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildEndfieldTheme(),
                    home: const MatchScreen(),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 260));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.runAsync(() async {
            final boundary = boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2.0);
            final byteData =
                await image.toByteData(format: ui.ImageByteFormat.png);
            final dir = Directory('test_screenshots');
            if (!dir.existsSync()) dir.createSync(recursive: true);
            await File('${dir.path}/preview_winner_sweep_915x412.png')
                .writeAsBytes(byteData!.buffer.asUint8List());
          });
        } finally {
          tester.view.resetPhysicalSize();
        }
      }

      // 3. MatchOverOverlay recap summary on both 915x412 and 800x360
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
        // 1. 1280x800 early round (1 card each, matching user tablet screenshot scenario)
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

        // 2. 1280x800 15-card full stress
        await _renderAndCapture(
          tester,
          size: const Size(1280, 800),
          state: _buildStressState(handCount: 15),
          outputFileName: 'tablet_15cards_1280x800.png',
        );

        // 3. 1024x768 (4:3) 15-card full stress
        await _renderAndCapture(
          tester,
          size: const Size(1024, 768),
          state: _buildStressState(handCount: 15),
          outputFileName: 'tablet_15cards_1024x768.png',
        );

        // 4. 1280x800 Witch Shop overlay
        final shopBase = _buildStressState(
          handCount: 4,
          phase: GamePhase.shop,
        );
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
      'Rotated non-0 local perspective (Seat 2 at bottom) with countdown and offline HUD on 915x412',
      (tester) async {
        final base = _buildStressState(
          handCount: 4,
          phase: GamePhase.stepDecision,
        );
        final players = [...base.players];
        players[0] = players[0].copyWith(
          stepDecision: StepDecision.lockedHidden,
        );
        players[2] = players[2].copyWith(
          stepDecision: StepDecision.none,
        );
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
            seatPresence: {
              players[3].id: SeatPresence.offline,
            },
          ),
        );
      },
    );

    testWidgets(
      'Change pack simultaneous picker renders official change effect icons cleanly on 915x412',
      (tester) async {
        final candidates = _makeSampleHand('chg', 7);

        final randomChangeState = _buildStressState(
          handCount: 4,
          phase: GamePhase.shop,
          humanInteractions: [
            PendingInteraction(
              id: 'change_preview_random',
              kind: PendingInteractionKind.chooseChangeCardAndEffect,
              title: '随机变化：同时选择变化效果与卡牌',
              subtitle: '左侧选择 1 项变化效果，右侧选择 1 张牌库卡牌并确认（也可放弃）。',
              cardCandidates: candidates,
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

        final suitChangeState = _buildStressState(
          handCount: 4,
          phase: GamePhase.shop,
          humanInteractions: [
            PendingInteraction(
              id: 'change_preview_suit',
              kind: PendingInteractionKind.chooseChangeCardAndEffect,
              title: '花色变化：同时选择变化效果与卡牌',
              subtitle: '左侧选择 1 项变化效果，右侧选择 1 张牌库卡牌并确认（也可放弃）。',
              cardCandidates: candidates,
              changePackType: ChangePackType.suit,
              changeOptions: [
                for (final suit in CardSuit.values)
                  ChangeOption(
                    id: 'suit_${suit.name}',
                    kind: ChangeEffectKind.toSuit,
                    label: '变为${suit.label}${suit.symbol}',
                    suit: suit,
                  ),
              ],
            ),
          ],
        );

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: suitChangeState,
          outputFileName: 'preview_change_modal_suit_915x412.png',
        );

        final enchChangeState = _buildStressState(
          handCount: 4,
          phase: GamePhase.shop,
          humanInteractions: [
            PendingInteraction(
              id: 'change_preview_ench',
              kind: PendingInteractionKind.chooseChangeCardAndEffect,
              title: '附术变化：同时选择变化效果与卡牌',
              subtitle: '左侧选择 1 项变化效果，右侧选择 1 张牌库卡牌并确认（也可放弃）。',
              cardCandidates: candidates,
              changePackType: ChangePackType.enchantment,
              changeOptions: [
                for (final ench in CardEnchantment.values)
                  ChangeOption(
                    id: 'ench_${ench.name}',
                    kind: ChangeEffectKind.toEnchantment,
                    label: '赋予附术·${ench.label}',
                    enchantment: ench,
                  ),
              ],
            ),
          ],
        );

        await _renderAndCapture(
          tester,
          size: const Size(915, 412),
          state: enchChangeState,
          outputFileName: 'preview_change_modal_ench_915x412.png',
        );
      },
    );
  });
}
