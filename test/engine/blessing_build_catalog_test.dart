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

    test(
      'preserves official 777 build and registers reverie 不管三七二十一 build',
      () {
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
        expect(
          BlessingBuildCatalog.buildsForBlessing(BlessingId.qiDeGongMing),
          [reverieSeven],
        );
        expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.qiDeJianYue), [
          reverieSeven,
        ]);
      },
    );

    test('updates 肖像连抽, preserves official 扩军 purity, and registers P2 reverie builds', () {
      final portraitDraw = BlessingBuildCatalog.byId('肖像连抽');
      expect(portraitDraw.archetype, BlessingArchetype.royal);
      expect(portraitDraw.recommendedExtras, [
        BlessingId.caiJun,
        BlessingId.xiaoFeiZhuYi,
      ]);
      expect(portraitDraw.antiSynergyNote, contains('列王'));
      expect(portraitDraw.antiSynergyNote, contains('裁军'));

      final officialArmy = BlessingBuildCatalog.byId('扩军');
      expect(officialArmy.archetype, BlessingArchetype.army);
      expect(
        officialArmy.allBlessings.every(
          (id) => !BlessingCatalog.byId(id).isExpanded,
        ),
        isTrue,
      );

      final colossus = BlessingBuildCatalog.byId('巨像踏城');
      expect(colossus.archetype, BlessingArchetype.heavyRisk);
      expect(colossus.isCore(BlessingId.shiFuZhe), isTrue);
      expect(colossus.isCore(BlessingId.duoCheng), isTrue);
      expect(colossus.recommendedExtras, [
        BlessingId.juXiangYueJie,
        BlessingId.mingJie,
      ]);
      expect(
        colossus.allNormalBlessings,
        containsAll([
          BlessingId.fuSheng,
          BlessingId.xuZhangShengShi,
          BlessingId.geLiYa,
          BlessingId.baoJun,
          BlessingId.buYiZhiCai,
        ]),
      );
      expect(colossus.antiSynergyNote, contains('换血'));
      expect(colossus.antiSynergyNote, contains('强制停牌'));
      expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.juXiangYueJie), [
        colossus,
      ]);

      final kaleidoscope = BlessingBuildCatalog.byId('万花齐放');
      expect(kaleidoscope.archetype, BlessingArchetype.chromatic);
      expect(kaleidoscope.isCore(BlessingId.huaCheYouXing), isTrue);
      expect(
        kaleidoscope.tierOf(BlessingId.feiSeZhiXing),
        BlessingBuildTier.subCore,
      );
      expect(
        kaleidoscope.tierOf(BlessingId.heiSeYouMo),
        BlessingBuildTier.subCore,
      );
      expect(
        kaleidoscope.allNormalBlessings,
        containsAll([
          BlessingId.zhaoShiChiCheng,
          BlessingId.zhaoShiBenFang,
          BlessingId.zhaoShiGuiZe,
          BlessingId.zhaoShiAiDao,
        ]),
      );
      expect(kaleidoscope.recommendedExtras, [BlessingId.wanHuaDieYing]);
      expect(kaleidoscope.antiSynergyNote, contains('裁军'));
      expect(kaleidoscope.antiSynergyNote, contains('众魂'));
      expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.wanHuaDieYing), [
        kaleidoscope,
      ]);

      final fullMobilization = BlessingBuildCatalog.byId('全员总动员');
      expect(fullMobilization.archetype, BlessingArchetype.army);
      expect(fullMobilization.isCore(BlessingId.quanYuanZhengZhao), isTrue);
      expect(fullMobilization.isCore(BlessingId.kuoJun), isTrue);
      expect(fullMobilization.isCore(BlessingId.xinBingXunLian), isTrue);
      expect(
        fullMobilization.allNormalBlessings,
        containsAll([
          BlessingId.yiJiWeiSan,
          BlessingId.shiFuZhe,
          BlessingId.xiaoHaoZhan,
          BlessingId.bingYuanWanBei,
          BlessingId.ruWuJianCha,
        ]),
      );
      expect(fullMobilization.recommendedExtras, [
        BlessingId.xieTongZuoZhan,
        BlessingId.xiaoFeiZhuYi,
      ]);
      expect(fullMobilization.antiSynergyNote, contains('删牌提纯'));
      expect(fullMobilization.antiSynergyNote, contains('裁军'));
      expect(
        BlessingBuildCatalog.buildsForBlessing(BlessingId.quanYuanZhengZhao),
        [fullMobilization],
      );
      expect(
        BlessingBuildCatalog.buildsForBlessing(BlessingId.xieTongZuoZhan),
        [fullMobilization],
      );
    });

    test(
      'preserves all official builds purity and registers P3 reverie builds',
      () {
        for (final officialId in const [
          '小牌无限连',
          '魔王',
          '肖像连抽',
          '777',
          '扩军',
          '夺城大牌',
          '同花小牌',
          '花车多彩',
          '黄金印钞',
        ]) {
          final build = BlessingBuildCatalog.byId(officialId);
          expect(
            build.allBlessings.every(
              (id) => !BlessingCatalog.byId(id).isExpanded,
            ),
            isTrue,
            reason:
                'Official build $officialId must stay free of reverie cards',
          );
        }

        final wanSe = BlessingBuildCatalog.byId('万色归一');
        expect(wanSe.archetype, BlessingArchetype.suit);
        expect(wanSe.recommendedExtras, contains(BlessingId.guiYi));
        expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.guiYi), [
          wanSe,
        ]);

        final wangTing = BlessingBuildCatalog.byId('王庭册封');
        expect(wangTing.archetype, BlessingArchetype.royal);
        expect(
          wangTing.recommendedExtras,
          containsAll([
            BlessingId.ceFeng,
            BlessingId.caiJun,
            BlessingId.xiaoFeiZhuYi,
          ]),
        );
        expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.ceFeng), [
          wangTing,
        ]);

        final shaTa = BlessingBuildCatalog.byId('沙塔连城');
        expect(shaTa.archetype, BlessingArchetype.general);
        expect(shaTa.recommendedExtras, contains(BlessingId.juShaChengTa));
        expect(shaTa.antiSynergyNote, contains('裁军'));
        expect(
          BlessingBuildCatalog.buildsForBlessing(BlessingId.juShaChengTa),
          [shaTa],
        );

        final jinBenWei = BlessingBuildCatalog.byId('金本位印钞');
        expect(jinBenWei.archetype, BlessingArchetype.utility);
        expect(jinBenWei.recommendedExtras, contains(BlessingId.jinBenWei));
        expect(jinBenWei.antiSynergyNote, contains('孤注一掷'));
        expect(BlessingBuildCatalog.buildsForBlessing(BlessingId.jinBenWei), [
          jinBenWei,
        ]);
      },
    );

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
