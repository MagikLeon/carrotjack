import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:carrotjack/engine/models/card_model.dart';
import 'package:carrotjack/engine/models/shop_model.dart';
import 'package:carrotjack/ui/widgets/wushu_icon.dart';

void main() {
  test(
    'All 79 local icon assets, card back, and 14 WAV SFX files exist on disk',
    () {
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
        const ChangeOption(
          id: 'to7',
          kind: ChangeEffectKind.toSeven,
          label: '7',
        ),
        const ChangeOption(
          id: 'toA',
          kind: ChangeEffectKind.toAce,
          label: 'A',
        ),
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
        expect(
          File('assets/icons/enchantments/${e.name}.webp').existsSync(),
          isTrue,
          reason: 'Missing enchantment icon for ${e.name}',
        );
      }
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
    },
  );
}
