import 'dart:io';

import 'package:carrotjack/engine/catalog/blessing_catalog.dart';
import 'package:carrotjack/engine/catalog/round_modifier_catalog.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/round_modifier_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';
import 'package:carrotjack/ui/widgets/wushu_icon.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('All 55 official blessing icons, reverie default fallback, pack/change/enchantment assets, card back, and 14 WAV SFX files exist on disk', () {
    expect(BlessingCatalog.officialBlessings.length, 55);
    for (final def in BlessingCatalog.officialBlessings) {
      final path = BlessingIconWidget.assetPath(def.id);
      expect(path, 'assets/icons/blessings/${def.id.name}.webp');
      expect(
        File(path).existsSync(),
        isTrue,
        reason: 'Missing official blessing icon for ${def.id.name}',
      );
    }

    expect(BlessingCatalog.expandedBlessings.length, 10);
    expect(BlessingCatalog.expandedBlessings.map((b) => b.id).toSet(), {
      BlessingId.qiDeGongMing,
      BlessingId.qiDeJianYue,
      BlessingId.quanYuanZhengZhao,
      BlessingId.juXiangYueJie,
      BlessingId.wanHuaDieYing,
      BlessingId.guiYi,
      BlessingId.ceFeng,
      BlessingId.xieTongZuoZhan,
      BlessingId.juShaChengTa,
      BlessingId.jinBenWei,
    });
    for (final def in BlessingCatalog.expandedBlessings) {
      expect(
        BlessingIconWidget.assetPath(def.id),
        'assets/icons/reverie/blessings/${def.id.name}.webp',
      );
    }
    expect(
      BlessingIconWidget.reverieFallbackAssetPath,
      'assets/icons/reverie/blessings/default.webp',
    );
    expect(
      File(BlessingIconWidget.reverieFallbackAssetPath).existsSync(),
      isTrue,
      reason:
          'Missing reverie fallback icon at ${BlessingIconWidget.reverieFallbackAssetPath}',
    );

    expect(RoundModifierCatalog.all.length, 9);
    for (final def in RoundModifierCatalog.all) {
      final path = ModifierIconWidget.assetPath(def.id);
      expect(path, 'assets/icons/reverie/modifiers/${def.id.name}.webp');
      expect(
        File(path).existsSync(),
        isTrue,
        reason: 'Missing dedicated round modifier icon at $path',
      );
    }
    expect(
      ModifierIconWidget.fallbackAssetPath,
      'assets/icons/reverie/modifiers/default.webp',
    );
    expect(
      File(ModifierIconWidget.fallbackAssetPath).existsSync(),
      isTrue,
      reason:
          'Missing modifier fallback icon at ${ModifierIconWidget.fallbackAssetPath}',
    );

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
      const ChangeOption(
        id: 'del',
        kind: ChangeEffectKind.deleteCard,
        label: '删除',
      ),
      for (final s in CardSuit.values)
        ChangeOption(
          id: 's_${s.name}',
          kind: ChangeEffectKind.toSuit,
          label: s.label,
          suit: s,
        ),
      for (final e in CardEnchantment.values)
        ChangeOption(
          id: 'e_${e.name}',
          kind: ChangeEffectKind.toEnchantment,
          label: e.label,
          enchantment: e,
        ),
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
      final expectedPath = e == CardEnchantment.ember
          ? 'assets/icons/reverie/enchantments/ember.webp'
          : 'assets/icons/enchantments/${e.name}.webp';
      expect(EnchantmentIconWidget.assetPath(e), expectedPath);
      expect(
        File(expectedPath).existsSync(),
        isTrue,
        reason: 'Missing enchantment icon for ${e.name} at $expectedPath',
      );
    }
    expect(
      ChangeGlyphIcon.enchantmentAssetPath(CardEnchantment.ember),
      'assets/icons/reverie/changes/ember.webp',
    );
    expect(File('assets/cards/normal_back.jpg').existsSync(), isTrue);

    for (final sfx in const [
      'ui_click.wav',
      'card_deal.wav',
      'card_flip.wav',
      'stand_lock.wav',
      'lock_toggle.wav',
      'shop_buy.wav',
      'shop_refresh.wav',
      'blessing_trigger.wav',
      'bust_alarm.wav',
      'ultimate_crown.wav',
      'ultimate_liberation.wav',
      'ultimate_gold_cap.wav',
      'ultimate_monochrome.wav',
      'ultimate_breaker.wav',
    ]) {
      expect(
        File('assets/audio/$sfx').existsSync(),
        isTrue,
        reason: 'Missing SFX asset: $sfx',
      );
    }
  });

  testWidgets(
    'Expanded reverie blessings and round modifiers safely fall back to their reverie default.webp without throwing',
    (tester) async {
      final errors = <FlutterErrorDetails>[];
      final prevHandler = FlutterError.onError;
      FlutterError.onError = errors.add;

      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildEndfieldTheme(),
            home: Scaffold(
              body: Column(
                children: [
                  Row(
                    children: [
                      for (final def in BlessingCatalog.expandedBlessings)
                        BlessingIconWidget(
                          id: def.id,
                          size: 40,
                          isExtra: def.isSlotlessExtra,
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      for (final id in RoundModifierId.values)
                        ModifierIconWidget(id: id, size: 28),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(
          errors,
          isEmpty,
          reason:
              'Unexpected FlutterError during reverie icon fallback: '
              '${errors.map((e) => e.exceptionAsString()).join('\n')}',
        );

        for (final def in BlessingCatalog.expandedBlessings) {
          final dedicatedExists = File(BlessingIconWidget.assetPath(def.id))
              .existsSync();
          if (!dedicatedExists) {
            final fallbackImages = tester
                .widgetList<Image>(find.byType(Image))
                .where(
                  (img) =>
                      img.image is AssetImage &&
                      (img.image as AssetImage).assetName ==
                          BlessingIconWidget.reverieFallbackAssetPath,
                );
            expect(
              fallbackImages,
              isNotEmpty,
              reason:
                  'Expected ${def.id.name} to fall back to ${BlessingIconWidget.reverieFallbackAssetPath}',
            );
          }
        }

        for (final id in RoundModifierId.values) {
          final dedicatedExists = File(ModifierIconWidget.assetPath(id))
              .existsSync();
          if (!dedicatedExists) {
            final fallbackImages = tester
                .widgetList<Image>(find.byType(Image))
                .where(
                  (img) =>
                      img.image is AssetImage &&
                      (img.image as AssetImage).assetName ==
                          ModifierIconWidget.fallbackAssetPath,
                );
            expect(
              fallbackImages,
              isNotEmpty,
              reason:
                  'Expected ${id.name} to fall back to ${ModifierIconWidget.fallbackAssetPath}',
            );
          }
        }
      } finally {
        FlutterError.onError = prevHandler;
      }
    },
  );
}
