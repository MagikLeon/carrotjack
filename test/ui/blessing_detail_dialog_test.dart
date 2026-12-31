import 'package:carrotjack/engine/catalog/blessing_build_catalog.dart';
import 'package:carrotjack/engine/catalog/blessing_catalog.dart';
import 'package:carrotjack/engine/config/game_balance_config.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/game_state.dart';
import 'package:carrotjack/engine/models/player_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/state/match_controller.dart';
import 'package:carrotjack/ui/screens/codex_screen.dart';
import 'package:carrotjack/ui/screens/match_screen.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/blessing_badge.dart';
import 'package:carrotjack/ui/widgets/player_info_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingShopController extends MatchController {
  _RecordingShopController(this._fixedState);

  final GameState _fixedState;
  final List<int> boughtSlots = [];
  final List<int> toggledLockSlots = [];

  @override
  GameState? build() => _fixedState;

  @override
  void buyShopSlot(int slotIndex) {
    boughtSlots.add(slotIndex);
  }

  @override
  void toggleShopSlotLock(int slotIndex) {
    toggledLockSlots.add(slotIndex);
  }
}

GameState _buildTestShopState({
  List<OwnedBlessing> humanBlessings = const [],
  List<OwnedBlessing> aiBlessings = const [],
  List<ShopSlot>? shopSlots,
  bool blessingDiscountActive = false,
}) {
  const sampleDeck = [
    PlayingCard(id: 'c1', suit: CardSuit.heart, rank: CardRank.king),
    PlayingCard(id: 'c2', suit: CardSuit.spade, rank: CardRank.queen),
    PlayingCard(id: 'c3', suit: CardSuit.diamond, rank: CardRank.jack),
  ];

  final effectiveSlots =
      shopSlots ??
      const [
        ShopSlot(
          slotIndex: 0,
          kind: ShopItemKind.blessing,
          blessingId: BlessingId.lieWang,
          basePrice: 5,
          purchased: false,
        ),
        ShopSlot(
          slotIndex: 1,
          kind: ShopItemKind.blessing,
          blessingId: BlessingId.sanWeiMoWang,
          basePrice: 5,
          purchased: false,
        ),
        ShopSlot(
          slotIndex: 2,
          kind: ShopItemKind.cardPack,
          cardPackType: CardPackType.face,
          basePrice: 1,
          purchased: false,
        ),
      ];

  return GameState(
    config: GameBalanceConfig.standard,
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
        gold: 12,
        permanentDeck: sampleDeck,
        drawPile: sampleDeck,
        blessings: humanBlessings,
        shopState: ShopState(
          blessingDiscountActive: blessingDiscountActive,
          refreshesDone: 0,
          ready: false,
          slots: effectiveSlots,
        ),
      ),
      PlayerState(
        id: 'ai_1',
        name: '塞什卡信使',
        seatIndex: 1,
        seatType: SeatType.ai,
        hp: 9,
        gold: 6,
        permanentDeck: sampleDeck,
        drawPile: sampleDeck,
        blessings: aiBlessings,
      ),
      const PlayerState(
        id: 'ai_2',
        name: '卡兹戴尔巫师',
        seatIndex: 2,
        seatType: SeatType.ai,
        hp: 8,
        gold: 4,
        permanentDeck: sampleDeck,
        drawPile: sampleDeck,
        blessings: [],
      ),
      const PlayerState(
        id: 'ai_3',
        name: '佩丽卡助手',
        seatIndex: 3,
        seatType: SeatType.ai,
        hp: 7,
        gold: 5,
        permanentDeck: sampleDeck,
        drawPile: sampleDeck,
        blessings: [],
      ),
    ],
  );
}

void main() {
  group('Blessing detail dialog recommended builds & navigation', () {
    testWidgets(
      'switches multi-build tabs, navigates chips in-place, and supports back stack without overflow on 800x360 and 915x412',
      (tester) async {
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
                  body: Builder(
                    builder: (ctx) => Center(
                      child: EndfieldButton(
                        label: '打开花车游行',
                        onPressed: () => showBlessingDetailDialog(
                          ctx,
                          BlessingCatalog.byId(BlessingId.huaCheYouXing),
                          ownedBlessingIds: const {
                            BlessingId.huaCheYouXing,
                            BlessingId.zhuangDa,
                          },
                          ownedLabel: '已拥有',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            await tester.tap(find.text('打开花车游行'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));

            // Shows multi-build tabs, current card placement badge, and owned summary
            final matchedBuilds = BlessingBuildCatalog.buildsForBlessing(
              BlessingId.huaCheYouXing,
            );
            expect(matchedBuilds.length, greaterThanOrEqualTo(2));
            expect(find.text('推荐体系'), findsOneWidget);
            expect(find.text('${matchedBuilds.length} 套'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_build_placement_badge')),
              findsOneWidget,
            );
            expect(
              find.byKey(ValueKey('blessing_build_tab_${matchedBuilds[0].id}')),
              findsOneWidget,
            );
            expect(
              find.byKey(ValueKey('blessing_build_tab_${matchedBuilds[1].id}')),
              findsOneWidget,
            );
            expect(find.text('已拥有'), findsOneWidget);
            expect(find.text('已拥有 2'), findsOneWidget);

            // Switch to second build tab (彩花多彩昭示流)
            await tester.tap(
              find.byKey(ValueKey('blessing_build_tab_${matchedBuilds[1].id}')),
            );
            await tester.pump();
            expect(
              find.byKey(const ValueKey('blessing_build_chip_zhaoShiChiCheng')),
              findsOneWidget,
            );

            // Jump in-place to 昭示赤诚 via chip tap (no stacked dialogs)
            expect(
              find.byKey(const Key('blessing_detail_back_button')),
              findsNothing,
            );
            await tester.ensureVisible(
              find.byKey(const ValueKey('blessing_build_chip_zhaoShiChiCheng')),
            );
            await tester.pump();
            await tester.tap(
              find.byKey(const ValueKey('blessing_build_chip_zhaoShiChiCheng')),
            );
            await tester.pump();

            expect(find.byType(Dialog), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_detail_back_button')),
              findsOneWidget,
            );
            expect(find.textContaining('若这张牌为红桃'), findsOneWidget);
            // 昭示赤诚 is not owned, so title owned badge is absent
            expect(
              find.byKey(const Key('blessing_detail_owned_badge')),
              findsNothing,
            );

            // Navigate back via header back button -> returns to 花车游行
            await tester.tap(
              find.byKey(const Key('blessing_detail_back_button')),
            );
            await tester.pump();
            expect(
              find.byKey(const Key('blessing_detail_back_button')),
              findsNothing,
            );
            expect(
              find.byKey(const Key('blessing_detail_owned_badge')),
              findsOneWidget,
            );
            expect(find.textContaining('每有 1 种花色'), findsOneWidget);

            // Close dialog cleanly
            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            expect(find.byType(Dialog), findsNothing);

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on ${size.width.toInt()}x${size.height.toInt()}: '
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
      'Codex detail dialog keeps ultimate preview working after in-place jump',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const CodexScreen(),
            ),
          ),
        );
        await tester.pump();

        // Filter to 王庭肖像 and open 列王 (non-ultimate)
        await tester.tap(find.text('王庭肖像 (8)'));
        await tester.pump();
        await tester.tap(find.text('列王'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsNothing,
        );

        // Jump in-place to 三位魔王 (has ultimate VFX)
        final targetChip = find.byKey(
          const ValueKey('blessing_build_chip_sanWeiMoWang'),
        );
        await tester.ensureVisible(targetChip);
        await tester.pump();
        await tester.tap(targetChip);
        await tester.pump();

        // Now both back button and ultimate preview button are shown
        expect(
          find.byKey(const Key('blessing_detail_back_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsOneWidget,
        );

        // Tap 试看动效 -> closes dialog and triggers preview overlay
        await tester.tap(
          find.byKey(const Key('codex_preview_ultimate_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(Dialog), findsNothing);
        expect(
          find.byKey(const Key('codex_preview_dismiss_barrier')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Shop blessing card middle tap opens detail dialog without interfering with lock or buy',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final state = _buildTestShopState(
          humanBlessings: const [
            OwnedBlessing(id: BlessingId.lianYin),
            OwnedBlessing(id: BlessingId.shouXun),
          ],
        );
        final controller = _RecordingShopController(state);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [matchControllerProvider.overrideWith(() => controller)],
            child: MaterialApp(
              theme: buildEndfieldTheme(),
              home: const MatchScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // 1. Tap middle body of 三位魔王 shop card -> opens detail dialog without preview button
        await tester.tap(
          find.byKey(const ValueKey('shop_blessing_body_sanWeiMoWang')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final expectedBuildName = BlessingBuildCatalog.buildsForBlessing(
          BlessingId.sanWeiMoWang,
        ).first.name;
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text(expectedBuildName), findsWidgets);
        expect(
          find.byKey(const Key('blessing_build_placement_badge')),
          findsOneWidget,
        );
        expect(find.text('已拥有 2'), findsOneWidget);
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsNothing,
        );
        expect(controller.boughtSlots, isEmpty);
        expect(controller.toggledLockSlots, isEmpty);

        // Close dialog
        await tester.tap(find.byKey(const Key('blessing_detail_close_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byType(Dialog), findsNothing);

        // 2. Tap top-bar 锁定 toggle -> toggles lock without opening detail dialog
        await tester.tap(find.text('锁定').first);
        await tester.pump();
        expect(controller.toggledLockSlots, [0]);
        expect(find.byType(Dialog), findsNothing);

        // 3. Tap bottom-bar buy button -> buys without opening detail dialog
        await tester.tap(find.text('5 金块').first);
        await tester.pump();
        expect(controller.boughtSlots, [0]);
        expect(find.byType(Dialog), findsNothing);
      },
    );

    testWidgets(
      'PlayerInfoDialog blessings tab opens detail with self vs opponent ownership labels and no ultimate preview',
      (tester) async {
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final state = _buildTestShopState(
          humanBlessings: const [
            OwnedBlessing(id: BlessingId.sanWeiMoWang),
            OwnedBlessing(id: BlessingId.lieWang),
          ],
          aiBlessings: const [
            OwnedBlessing(id: BlessingId.qiDeJieFang),
            OwnedBlessing(id: BlessingId.qiDeWanGe),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    EndfieldButton(
                      label: '查自己',
                      onPressed: () => showPlayerInfoDialog(
                        ctx,
                        player: state.players[0],
                        gameState: state,
                        localPlayerId: 'human',
                      ),
                    ),
                    const SizedBox(height: 12),
                    EndfieldButton(
                      label: '查对手',
                      onPressed: () => showPlayerInfoDialog(
                        ctx,
                        player: state.players[1],
                        gameState: state,
                        localPlayerId: 'human',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // 1. Inspect self -> label is 已拥有, no 试看动效 even on 三位魔王
        await tester.tap(find.text('查自己'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(
          find.byKey(const ValueKey('player_info_blessing_sanWeiMoWang')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('已拥有'), findsOneWidget);
        expect(find.text('已拥有 2'), findsOneWidget);
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsNothing,
        );

        // Close blessing detail & player info dialog
        await tester.tap(find.byKey(const Key('blessing_detail_close_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byIcon(Icons.close).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // 2. Inspect opponent -> label is 该玩家已拥有, no 试看动效 even on 7的解放
        await tester.tap(find.text('查对手'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(
          find.byKey(const ValueKey('player_info_blessing_qiDeJieFang')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('该玩家已拥有'), findsOneWidget);
        expect(find.text('该玩家已拥有 2'), findsOneWidget);
        expect(
          find.byKey(const Key('codex_preview_ultimate_button')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'CodexScreen displays 55 + 10 counts, source filters, awakening cross-listing, and deduplicated total without overflow',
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
                  home: const CodexScreen(),
                ),
              ),
            );
            await tester.pump();

            expect(find.text('巫术祝福 (65)'), findsOneWidget);
            expect(find.text('卡包与变化 (11)'), findsOneWidget);
            expect(find.text('附术 (5)'), findsOneWidget);
            expect(find.text('异变 (9)'), findsOneWidget);
            expect(
              find.byKey(const Key('codex_source_filter_all')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('codex_source_filter_official')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('codex_source_filter_expanded')),
              findsOneWidget,
            );
            expect(find.text('全部'), findsOneWidget);
            expect(find.text('原版'), findsOneWidget);
            expect(find.text('狂想'), findsOneWidget);
            expect(find.text('全部流派 (65)'), findsOneWidget);
            expect(find.text('手牌与泛用 (8)'), findsOneWidget);
            expect(find.text('大牌与压制 (8)'), findsOneWidget);
            expect(find.text('王庭肖像 (8)'), findsOneWidget);
            expect(find.text('三七二十一 (8)'), findsOneWidget);

            // Switch to 狂想 source filter -> all 10 expanded blessings shown with 狂想 badges
            await tester.tap(
              find.byKey(const Key('codex_source_filter_expanded')),
            );
            await tester.pump();
            expect(find.text('巫术祝福 (10)'), findsOneWidget);
            expect(find.text('卡包与变化 (0)'), findsOneWidget);
            expect(find.text('附术 (1)'), findsOneWidget);
            expect(find.text('异变 (9)'), findsOneWidget);
            expect(find.text('全部流派 (10)'), findsOneWidget);
            expect(find.text('众魂'), findsNothing);
            final expandedGrid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (expandedGrid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              10,
            );
            expect(find.text('7的共鸣'), findsOneWidget);
            expect(find.text('全员征召'), findsOneWidget);
            expect(find.text('7的僭越'), findsOneWidget);
            expect(find.text('巨像越界'), findsOneWidget);
            expect(find.text('万花叠影'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('codex_blessing_reverie_qiDeGongMing')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('codex_blessing_reverie_quanYuanZhengZhao'),
              ),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('codex_blessing_reverie_qiDeJianYue')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('codex_blessing_reverie_juXiangYueJie'),
              ),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('codex_blessing_reverie_wanHuaDieYing'),
              ),
              findsOneWidget,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -140));
            await tester.pump();
            expect(find.text('“归一”'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('codex_blessing_reverie_guiYi')),
              findsOneWidget,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -220));
            await tester.pump();
            expect(find.text('册封'), findsOneWidget);
            expect(find.text('协同作战'), findsOneWidget);
            expect(find.text('聚沙成塔'), findsOneWidget);
            expect(find.text('金本位'), findsOneWidget);
            expect(
              find.byKey(const ValueKey('codex_blessing_reverie_ceFeng')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('codex_blessing_reverie_xieTongZuoZhan'),
              ),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('codex_blessing_reverie_juShaChengTa')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('codex_blessing_reverie_jinBenWei')),
              findsOneWidget,
            );

            // Switch to 原版 source filter -> expanded blessings hidden, official visible
            await tester.tap(
              find.byKey(const Key('codex_source_filter_official')),
            );
            await tester.pump();
            await tester.drag(find.byType(GridView), const Offset(0, 500));
            await tester.pump();
            expect(find.text('巫术祝福 (55)'), findsOneWidget);
            expect(find.text('卡包与变化 (11)'), findsOneWidget);
            expect(find.text('附术 (4)'), findsOneWidget);
            expect(find.text('异变 (0)'), findsOneWidget);
            expect(find.text('全部流派 (55)'), findsOneWidget);
            expect(find.text('众魂'), findsOneWidget);
            expect(find.text('7的共鸣'), findsNothing);
            expect(find.text('全员征召'), findsNothing);
            expect(find.text('巨像越界'), findsNothing);
            expect(find.text('万花叠影'), findsNothing);
            expect(find.text('金本位'), findsNothing);

            // Switch back to 全部 -> verify 大牌与压制 (8) includes 巨像越界
            await tester.tap(find.byKey(const Key('codex_source_filter_all')));
            await tester.pump();
            await tester.tap(find.text('大牌与压制 (8)'));
            await tester.pump();
            final heavyGrid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (heavyGrid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              8,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -300));
            await tester.pump();
            expect(find.text('巨像越界'), findsOneWidget);

            // 三七二十一 (8) includes both 7的共鸣 and 7的僭越
            await tester.tap(find.text('三七二十一 (8)'));
            await tester.pump();
            final grid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (grid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              8,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -300));
            await tester.pump();
            expect(find.text('7的共鸣'), findsOneWidget);
            expect(find.text('7的僭越'), findsOneWidget);

            // Scroll archetype bar right to verify 扩军牌库 (8), 同花纯色 (8), 彩花多色 (8), 基础增益 (4), and 附加祝福 (12)
            await tester.drag(
              find.byKey(const Key('codex_archetype_list')),
              const Offset(-360, 0),
            );
            await tester.pump();
            await tester.tap(find.text('扩军牌库 (8)'));
            await tester.pump();
            final armyGrid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (armyGrid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              8,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -300));
            await tester.pump();
            expect(find.text('全员征召'), findsOneWidget);
            expect(find.text('协同作战'), findsOneWidget);

            await tester.drag(
              find.byKey(const Key('codex_archetype_list')),
              const Offset(-360, 0),
            );
            await tester.pump();
            await tester.tap(find.text('彩花多色 (8)'));
            await tester.pump();
            final chromaGrid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (chromaGrid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              8,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -300));
            await tester.pump();
            expect(find.text('万花叠影'), findsOneWidget);

            await tester.drag(
              find.byKey(const Key('codex_archetype_list')),
              const Offset(-360, 0),
            );
            await tester.pump();
            // 基础增益 stays 4 (金本位 is a general extra with no unlockArchetype)
            expect(find.text('基础增益 (4)'), findsOneWidget);
            await tester.tap(find.text('基础增益 (4)'));
            await tester.pump();
            expect(find.text('金本位'), findsNothing);

            await tester.tap(find.text('附加祝福 (12)'));
            await tester.pump();
            final extraGrid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (extraGrid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              12,
            );
            await tester.drag(find.byType(GridView), const Offset(0, -240));
            await tester.pump();
            expect(find.text('“归一”'), findsOneWidget);
            expect(find.text('册封'), findsOneWidget);
            await tester.drag(find.byType(GridView), const Offset(0, -240));
            await tester.pump();
            expect(find.text('协同作战'), findsOneWidget);
            expect(find.text('聚沙成塔'), findsOneWidget);
            expect(find.text('金本位'), findsOneWidget);

            // Switch back to 全部流派 -> deduplicated unique count remains 65
            await tester.drag(
              find.byKey(const Key('codex_archetype_list')),
              const Offset(1200, 0),
            );
            await tester.pump();
            await tester.tap(
              find.byKey(const Key('codex_archetype_filter_all')),
            );
            await tester.pump();
            final allGrid = tester.widget<GridView>(find.byType(GridView));
            expect(
              (allGrid.childrenDelegate as SliverChildBuilderDelegate)
                  .estimatedChildCount,
              65,
            );

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on CodexScreen ${size.width.toInt()}x${size.height.toInt()}: '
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
      'P3 金本位 detail dialog displays 金本位印钞 & 狂想 badge without an archetype awakening badge on 800x360 and 915x412',
      (tester) async {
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
                  body: Builder(
                    builder: (ctx) => Center(
                      child: EndfieldButton(
                        label: '打开金本位',
                        onPressed: () => showBlessingDetailDialog(
                          ctx,
                          BlessingCatalog.byId(BlessingId.jinBenWei),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            await tester.tap(find.text('打开金本位'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(find.text('附加祝福 · 不占槽位'), findsOneWidget);
            expect(find.textContaining('觉醒'), findsNothing);
            expect(
              find.byKey(const Key('blessing_detail_reverie_badge')),
              findsOneWidget,
            );
            expect(find.text('金本位印钞'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('blessing_build_chip_reverie_jinBenWei'),
              ),
              findsOneWidget,
            );

            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on 金本位 detail dialog ${size.width.toInt()}x${size.height.toInt()}: '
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
      'Reverie blessing detail dialog renders 不管三七二十一 build, awakening & 狂想 badges without overflow on 800x360 and 915x412',
      (tester) async {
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
                  body: Builder(
                    builder: (ctx) => Center(
                      child: EndfieldButton(
                        label: '打开7的僭越',
                        onPressed: () => showBlessingDetailDialog(
                          ctx,
                          BlessingCatalog.byId(BlessingId.qiDeJianYue),
                          ownedBlessingIds: const {
                            BlessingId.qiDeJianYue,
                            BlessingId.qiDeGongMing,
                            BlessingId.qiDeJieFang,
                          },
                          ownedLabel: '已拥有',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            await tester.tap(find.text('打开7的僭越'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(find.text('附加祝福 · 不占槽位'), findsOneWidget);
            expect(find.text('三七二十一觉醒'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_detail_reverie_badge')),
              findsOneWidget,
            );
            expect(find.text('不管三七二十一'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('blessing_build_chip_reverie_qiDeGongMing'),
              ),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('blessing_build_chip_reverie_qiDeJianYue'),
              ),
              findsOneWidget,
            );

            // Jump in-place to 7的解放 -> multi-build tabs include both 777 and 不管三七二十一
            final liberationChip = find.byKey(
              const ValueKey('blessing_build_chip_qiDeJieFang'),
            );
            await tester.ensureVisible(liberationChip);
            await tester.pump();
            await tester.tap(liberationChip);
            await tester.pump();

            expect(
              find.byKey(const Key('blessing_detail_back_button')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('blessing_build_tab_777')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('blessing_build_tab_不管三七二十一')),
              findsOneWidget,
            );

            // Switch to 不管三七二十一 tab and jump to 7的共鸣
            await tester.tap(
              find.byKey(const ValueKey('blessing_build_tab_不管三七二十一')),
            );
            await tester.pump();
            final resonanceChip = find.byKey(
              const ValueKey('blessing_build_chip_qiDeGongMing'),
            );
            await tester.ensureVisible(resonanceChip);
            await tester.pump();
            await tester.tap(resonanceChip);
            await tester.pump();

            expect(
              find.byKey(const Key('blessing_detail_reverie_badge')),
              findsOneWidget,
            );
            expect(find.text('三七二十一'), findsOneWidget);

            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on Reverie detail dialog ${size.width.toInt()}x${size.height.toInt()}: '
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
      'P2 Reverie blessings detail dialogs render awakening badges, reverie builds, and pure official 扩军 build without overflow on 800x360 and 915x412',
      (tester) async {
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
                  body: Builder(
                    builder: (ctx) => Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        EndfieldButton(
                          label: '巨像越界',
                          onPressed: () => showBlessingDetailDialog(
                            ctx,
                            BlessingCatalog.byId(BlessingId.juXiangYueJie),
                          ),
                        ),
                        const SizedBox(width: 8),
                        EndfieldButton(
                          label: '万花叠影',
                          onPressed: () => showBlessingDetailDialog(
                            ctx,
                            BlessingCatalog.byId(BlessingId.wanHuaDieYing),
                          ),
                        ),
                        const SizedBox(width: 8),
                        EndfieldButton(
                          label: '全员征召',
                          onPressed: () => showBlessingDetailDialog(
                            ctx,
                            BlessingCatalog.byId(BlessingId.quanYuanZhengZhao),
                          ),
                        ),
                        const SizedBox(width: 8),
                        EndfieldButton(
                          label: '传承',
                          onPressed: () => showBlessingDetailDialog(
                            ctx,
                            BlessingCatalog.byId(BlessingId.chuanCheng),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            // 1. 巨像越界 -> 巨像踏城 + 大牌与压制觉醒 + 狂想 badges
            await tester.tap(find.text('巨像越界'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            expect(find.text('附加祝福 · 不占槽位'), findsOneWidget);
            expect(find.text('大牌与压制觉醒'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_detail_reverie_badge')),
              findsOneWidget,
            );
            expect(find.text('巨像踏城'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('blessing_build_chip_reverie_juXiangYueJie'),
              ),
              findsOneWidget,
            );
            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            // 2. 万花叠影 -> 万花齐放 + 彩花多色觉醒 + 狂想 badges
            await tester.tap(find.text('万花叠影'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            expect(find.text('附加祝福 · 不占槽位'), findsOneWidget);
            expect(find.text('彩花多色觉醒'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_detail_reverie_badge')),
              findsOneWidget,
            );
            expect(find.text('万花齐放'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('blessing_build_chip_reverie_wanHuaDieYing'),
              ),
              findsOneWidget,
            );
            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            // 3. 全员征召 -> 全员总动员; jump to 扩军 verifies official 扩军 build has NO 狂想 header badge
            await tester.tap(find.text('全员征召'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            expect(find.text('扩军牌库'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_detail_reverie_badge')),
              findsOneWidget,
            );
            expect(find.text('全员总动员'), findsOneWidget);
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsOneWidget,
            );
            expect(
              find.byKey(
                const ValueKey('blessing_build_chip_reverie_quanYuanZhengZhao'),
              ),
              findsOneWidget,
            );

            final kuoJunChip = find.byKey(
              const ValueKey('blessing_build_chip_kuoJun'),
            );
            await tester.ensureVisible(kuoJunChip);
            await tester.pump();
            await tester.tap(kuoJunChip);
            await tester.pump();

            expect(
              find.byKey(const ValueKey('blessing_build_tab_扩军')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('blessing_build_tab_全员总动员')),
              findsOneWidget,
            );
            // Default selected tab is official 扩军 -> must NOT show 狂想 badge
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsNothing,
            );
            // Switch to 全员总动员 -> shows 狂想 badge
            await tester.tap(
              find.byKey(const ValueKey('blessing_build_tab_全员总动员')),
            );
            await tester.pump();
            expect(
              find.byKey(const Key('blessing_build_header_reverie_badge')),
              findsOneWidget,
            );
            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            // 4. 传承 -> 肖像连抽 includes both 裁军 and 消费主义 extra chips
            await tester.tap(find.text('传承'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            expect(
              find.byKey(const ValueKey('blessing_build_tab_肖像连抽')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('blessing_build_tab_王庭册封')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('blessing_build_chip_caiJun')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('blessing_build_chip_xiaoFeiZhuYi')),
              findsOneWidget,
            );
            await tester.tap(
              find.byKey(const Key('blessing_detail_close_button')),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on P2 Reverie detail dialogs ${size.width.toInt()}x${size.height.toInt()}: '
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
      'Shop blessing cards render 狂想 badge cleanly without overlapping 锁定/已锁 or 折 on 800x360 and 915x412',
      (tester) async {
        for (final size in const [Size(800, 360), Size(915, 412)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final errors = <FlutterErrorDetails>[];
          final prevHandler = FlutterError.onError;
          FlutterError.onError = errors.add;

          try {
            final state = _buildTestShopState(
              blessingDiscountActive: true,
              shopSlots: const [
                ShopSlot(
                  slotIndex: 0,
                  kind: ShopItemKind.blessing,
                  blessingId: BlessingId.qiDeGongMing,
                  basePrice: 5,
                  purchased: false,
                  locked: true,
                ),
                ShopSlot(
                  slotIndex: 1,
                  kind: ShopItemKind.blessing,
                  blessingId: BlessingId.qiDeJianYue,
                  basePrice: 10,
                  purchased: false,
                  locked: false,
                ),
                ShopSlot(
                  slotIndex: 2,
                  kind: ShopItemKind.cardPack,
                  cardPackType: CardPackType.face,
                  basePrice: 1,
                  purchased: false,
                ),
              ],
            );
            final controller = _RecordingShopController(state);

            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  matchControllerProvider.overrideWith(() => controller),
                ],
                child: MaterialApp(
                  theme: buildEndfieldTheme(),
                  home: const MatchScreen(),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));

            final gongMingBadge = find.byKey(
              const ValueKey('shop_blessing_reverie_qiDeGongMing'),
            );
            final jianYueBadge = find.byKey(
              const ValueKey('shop_blessing_reverie_qiDeJianYue'),
            );
            expect(gongMingBadge, findsOneWidget);
            expect(jianYueBadge, findsOneWidget);

            final lockedTag = find.text('已锁');
            final unlockTag = find.text('锁定');
            final discountTags = find.text('折');
            expect(lockedTag, findsOneWidget);
            expect(unlockTag, findsAtLeastNWidgets(1));
            expect(discountTags, findsNWidgets(2));

            // Verify 狂想 badge rects do not overlap with 锁定/已锁 or 折 rects
            final badgeRects = [
              tester.getRect(gongMingBadge),
              tester.getRect(jianYueBadge),
            ];
            final topTagRects = [
              tester.getRect(lockedTag),
              tester.getRect(unlockTag.first),
              tester.getRect(discountTags.at(0)),
              tester.getRect(discountTags.at(1)),
            ];
            for (final bRect in badgeRects) {
              for (final tRect in topTagRects) {
                expect(
                  bRect.overlaps(tRect),
                  isFalse,
                  reason:
                      'Reverie badge $bRect overlaps top bar badge $tRect on ${size.width.toInt()}x${size.height.toInt()}',
                );
              }
            }

            expect(
              errors,
              isEmpty,
              reason:
                  'Unexpected FlutterError on Shop reverie cards ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join('\n')}',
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
