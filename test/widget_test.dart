import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wushu_brawl/main.dart';
import 'package:wushu_brawl/state/match_controller.dart';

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
}
