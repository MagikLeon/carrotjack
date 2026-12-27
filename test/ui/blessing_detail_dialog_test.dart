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
}) {
  const sampleDeck = [
    PlayingCard(id: 'c1', suit: CardSuit.heart, rank: CardRank.king),
    PlayingCard(id: 'c2', suit: CardSuit.spade, rank: CardRank.queen),
    PlayingCard(id: 'c3', suit: CardSuit.diamond, rank: CardRank.jack),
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
        shopState: const ShopState(
          blessingDiscountActive: false,
          refreshesDone: 0,
          ready: false,
          slots: [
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
          ],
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
            expect(find.byKey(const Key('blessing_detail_back_button')), findsNothing);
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
            expect(
              find.textContaining('若这张牌为红桃'),
              findsOneWidget,
            );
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
            expect(
              find.textContaining('每有 1 种花色'),
              findsOneWidget,
            );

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
        await tester.tap(find.text('王庭肖像 (7)'));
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
        await tester.tap(find.byKey(const Key('codex_preview_ultimate_button')));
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
        expect(find.text(expectedBuildName), findsOneWidget);
        expect(find.byKey(const Key('blessing_build_placement_badge')), findsOneWidget);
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
  });
}
