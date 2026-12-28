import 'package:carrotjack/engine/catalog/blessing_build_catalog.dart';
import 'package:carrotjack/engine/catalog/blessing_catalog.dart';
import 'package:carrotjack/engine/models/blessing_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BlessingBuildCatalog structural invariants', () {
    test('every build satisfies layered schema, uniqueness, and normal/extra boundaries', () {
      expect(BlessingBuildCatalog.all, isNotEmpty);

      final seenIds = <String>{};
      final seenNames = <String>{};

      for (final build in BlessingBuildCatalog.all) {
        expect(build.id.trim(), isNotEmpty);
        expect(build.name.trim(), isNotEmpty);
        expect(
          seenIds.add(build.id),
          isTrue,
          reason: 'Duplicate build id: ${build.id}',
        );
        expect(
          seenNames.add(build.name),
          isTrue,
          reason: 'Duplicate build name: ${build.name}',
        );
        expect(BlessingBuildCatalog.byId(build.id), same(build));

        // Must declare at least one core group and keep tiers non-decreasing
        expect(
          build.groups,
          isNotEmpty,
          reason:
              '${build.name} must define at least one normal blessing group',
        );
        expect(
          build.groups.any((g) => g.tier == BlessingBuildTier.core),
          isTrue,
          reason: '${build.name} must define at least one core group',
        );

        int maxTierIndex = -1;
        for (final group in build.groups) {
          expect(
            group.label.trim(),
            isNotEmpty,
            reason: '${build.name} has a group with empty label',
          );
          expect(
            group.tier,
            isNot(BlessingBuildTier.extra),
            reason:
                '${build.name} group "${group.label}" must not use extra tier',
          );
          expect(
            group.blessings,
            isNotEmpty,
            reason: '${build.name} group "${group.label}" must not be empty',
          );
          expect(
            group.tier.index,
            greaterThanOrEqualTo(maxTierIndex),
            reason:
                '${build.name} group "${group.label}" breaks tier order (core <= subCore <= flex)',
          );
          maxTierIndex = group.tier.index;

          for (final id in group.blessings) {
            final def = BlessingCatalog.byId(id);
            expect(
              def.isSlotlessExtra,
              isFalse,
              reason:
                  '${build.name} group "${group.label}" contains extra blessing ${def.name}',
            );
          }
        }

        // Recommended extras must all be slotless extras
        for (final id in build.recommendedExtras) {
          final def = BlessingCatalog.byId(id);
          expect(
            def.isSlotlessExtra,
            isTrue,
            reason:
                '${build.name} recommendedExtra ${def.name} must be a slotless extra',
          );
        }

        // No duplicate blessings anywhere within the same build
        final allInBuild = build.allBlessings.toList();
        expect(
          allInBuild.toSet().length,
          allInBuild.length,
          reason:
              '${build.name} contains duplicate blessings across groups/extras',
        );
      }
    });

    test('reverse lookup returns exact matching builds ordered by core > subCore > flex > extra', () {
      for (final id in BlessingId.values) {
        final expectedBuilds = BlessingBuildCatalog.all
            .where((b) => b.containsBlessing(id))
            .toSet();
        final actualBuilds = BlessingBuildCatalog.buildsForBlessing(id);

        expect(
          actualBuilds.toSet(),
          expectedBuilds,
          reason: 'Reverse lookup set mismatch for $id',
        );
        expect(
          actualBuilds.length,
          expectedBuilds.length,
          reason: 'Reverse lookup returned duplicate builds for $id',
        );

        int maxTierOrder = -1;
        for (final build in actualBuilds) {
          final placement = build.placementOf(id);
          expect(placement, isNotNull);
          expect(
            placement!.tier.index,
            greaterThanOrEqualTo(maxTierOrder),
            reason:
                'Reverse lookup for $id violated priority order (core <= subCore <= flex <= extra)',
          );
          maxTierOrder = placement.tier.index;
        }
      }
    });

    test('preserves official 777 build and registers reverie 不管三七二十一 build', () {
      final officialSeven = BlessingBuildCatalog.byId('777');
      expect(officialSeven.archetype, BlessingArchetype.seven);
      expect(officialSeven.isCore(BlessingId.qiDeJieFang), isTrue);
      expect(officialSeven.isCore(BlessingId.qiDeWanGe), isTrue);
      expect(officialSeven.recommendedExtras, [BlessingId.caiJun]);

      final reverieSeven = BlessingBuildCatalog.byId('不管三七二十一');
      expect(reverieSeven.archetype, BlessingArchetype.seven);
      expect(reverieSeven.isCore(BlessingId.qiDeJieFang), isTrue);
      expect(reverieSeven.isCore(BlessingId.qiDeGongMing), isTrue);
      expect(reverieSeven.recommendedExtras, [BlessingId.qiDeJianYue]);
      expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.qiDeGongMing), [
        reverieSeven,
      ]);
      expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.qiDeJianYue), [
        reverieSeven,
      ]);
    });

    test('Chinese recipe parser supports quote-optional names and reports unknown names clearly', () {
      final parsed = BlessingBuildCatalog.parseRecipes('''
## 测试流派 [同花纯色]
核心 | 必拿 1：变形
补强 | 经济 | 按需：汇聚
附加：孤注一掷
避坑：测试提醒
''');
      expect(parsed.length, 1);
      expect(parsed.first.groups.first.blessings, [BlessingId.bianXing]);
      expect(parsed.first.groups.last.blessings, [BlessingId.huiJu]);
      expect(parsed.first.recommendedExtras, [BlessingId.guZhuYiZhi]);

      expect(
        () => BlessingBuildCatalog.parseRecipes('''
## 错别字流派 [彩花多色]
核心：绯色之行
'''),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('绯色之行'),
          ),
        ),
      );
    });
  });
}
