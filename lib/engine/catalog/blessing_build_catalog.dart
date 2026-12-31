import '../models/blessing_model.dart';
import 'blessing_catalog.dart';

/// Priority tier of a blessing within a recommended build.
/// Ordering defines both visual emphasis and reverse-lookup sort priority.
enum BlessingBuildTier {
  core('核心'),
  subCore('次核心'),
  flex('补强'),
  extra('附加');

  const BlessingBuildTier(this.label);
  final String label;
}

/// One functional tier/role group of normal blessings inside a build recipe
/// (e.g. `核心 · 染牌 (任选 1)`, `次核心 · 成长 (任选 1~2)`, `经济 (按需)`).
class BlessingBuildGroup {
  const BlessingBuildGroup({
    required this.tier,
    required this.label,
    required this.blessings,
    this.pickHint = '',
  });

  final BlessingBuildTier tier;
  final String label;
  final List<BlessingId> blessings;
  final String pickHint;
}

/// Resolved role of a specific blessing inside a [BlessingBuildDef].
class BlessingBuildPlacement {
  const BlessingBuildPlacement({
    required this.tier,
    required this.groupLabel,
    this.pickHint = '',
  });

  final BlessingBuildTier tier;
  final String groupLabel;
  final String pickHint;
}

/// Pure-Dart definition of a recommended blessing build.
class BlessingBuildDef {
  const BlessingBuildDef({
    required this.id,
    required this.name,
    required this.archetype,
    required this.groups,
    this.recommendedExtras = const [],
    this.antiSynergyNote = '',
  });

  static const int normalSlotCapacity = 4;

  final String id;
  final String name;
  final BlessingArchetype archetype;
  final List<BlessingBuildGroup> groups;
  final List<BlessingId> recommendedExtras;
  final String antiSynergyNote;

  Iterable<BlessingId> get allNormalBlessings sync* {
    for (final group in groups) {
      yield* group.blessings;
    }
  }

  Iterable<BlessingId> get allBlessings sync* {
    yield* allNormalBlessings;
    yield* recommendedExtras;
  }

  BlessingBuildPlacement? placementOf(BlessingId id) {
    for (final group in groups) {
      if (group.blessings.contains(id)) {
        return BlessingBuildPlacement(
          tier: group.tier,
          groupLabel: group.label,
          pickHint: group.pickHint,
        );
      }
    }
    if (recommendedExtras.contains(id)) {
      return const BlessingBuildPlacement(
        tier: BlessingBuildTier.extra,
        groupLabel: '推荐附加',
        pickHint: '不占格',
      );
    }
    return null;
  }

  BlessingBuildTier? tierOf(BlessingId id) => placementOf(id)?.tier;

  bool isCore(BlessingId id) => tierOf(id) == BlessingBuildTier.core;

  bool containsBlessing(BlessingId id) => placementOf(id) != null;
}

/// ============================================================================
/// 推荐构筑体系纯中文配方表（可直接手改，也可配合 `tools/build_editor.html` 可视化编辑）
///
/// 语法说明：
///   ## 流派名称 [色系归类]
///   核心 | 标签 | 拿牌提示：祝福1、祝福2
///   次核心 | 标签 | 拿牌提示：祝福1、祝福2
///   补强 | 标签 | 拿牌提示：祝福1、祝福2
///   附加：附加祝福1、附加祝福2
///   避坑：冲突/注意事项
///
/// 简写兼容：
///   - `核心 | 必拿 2：...` 会自动把 `核心` 当标签、`必拿 2` 当拿牌提示。
///   - 同花祝福带不带双引号均可识别（如 `变形` 和 `“变形”` 等效）。
///   - 色系归类可选：手牌与泛用 / 大牌与压制 / 王庭肖像 / 三七二十一 / 扩军牌库 / 同花纯色 / 彩花多色 / 基础增益。
/// ============================================================================
const String kBlessingBuildRecipes = r'''
## 小牌无限连 [手牌与泛用]
核心 | 必拿 3：忌惮、双生子、一即为三
补强 | 经济/ 刷分 | 任选 1：换血、簇拥
补强 | 终结  / 成长 | 按需：末位之金、新兵训练
附加：命结
避坑：严禁搭「裁军」（手牌锁 3 张，无法连抽铺满 15 张）。

## 沙塔连城 [手牌与泛用]
核心 | 必拿 3：忌惮、一即为三、换血
次核心 | 续航 · 连抽 | 任选 1：双生子、新兵训练
补强 | 铺场 · 终结 | 按需：簇拥、末位之金
附加：聚沙成塔、命结
避坑：与「裁军」双向互斥（手牌锁 3 张无法叠满 8 / 11 / 14 张手牌档位）；尽早手牌凑满 5 张后借「换血」压低点数并连抽 A 与 ≤4 小牌稳抬上限。

## 魔王 [王庭肖像]
核心 | 必拿 3：三位魔王、列王、联姻
补强 | 提纯 / 经济 / 兜底 | 任选 1：授勋、众王之礼、暴君
附加：裁军
避坑：避免混入过多数字牌（会断「列王」「授勋」纯肖像条件）。

## 肖像连抽 [王庭肖像]
核心 | 必拿 3：传承、列王、联姻
补强 | 提纯 / 经济 / 兜底 | 任选 1：授勋、众王之礼、暴君
附加：裁军、消费主义
避坑：须先配齐《列王》或足够上限撑住 30 点，再锁《裁军》抽穿牌库。

## 王庭册封 [王庭肖像]
核心 | 必拿 3：传承、列王、联姻
补强 | 提纯 / 爆发 / 经济 / 兜底 | 任选 1：授勋、三位魔王、众王之礼、暴君
附加：册封、裁军、消费主义
避坑：借助「册封」每轮首次转化非肖像牌提纯牌库；若搭「裁军」连抽叠「册封」高额加分，须先配齐「列王」或足够上限撑住 30 点，并避免手牌残留数字牌破坏纯肖像条件。

## 777 [三七二十一]
核心 | 必拿 2：7的解放、7的挽歌
补强 | 养7补强 | 任选 1~2：7的引力、7的膨胀、7的执着
补强 | 经济 | 按需：7的赠物
附加：裁军
避坑：慎拿抬上限祝福（如「容器扩张」「忌惮」），上限过高会不触发挽歌爆牌锁 21。

## 不管三七二十一 [三七二十一]
核心 | 必拿 2：7的解放、7的共鸣
补强 | 养7提纯 | 任选 2：7的膨胀、7的引力、7的执着、7的挽歌
补强 | 经济 | 按需：7的赠物
附加：7的僭越
避坑：与「裁军」双向互斥（锁 3 张手牌无法贪出第 4、5 张 7）；慎拿抬上限祝福以免影响「7的挽歌」补救。

## 扩军 [扩军牌库]
核心 | 必拿 2：扩军、新兵训练
补强 | 铺牌引擎 | 任选 1：一即为三、食腐者
补强 | 厚度变现 | 按需：消耗战、兵源完备
补强 | 控牌稳健 | 按需：入伍检查、精英化
附加：消费主义
避坑：与删牌提纯向的「授勋 / “同化” / 7的膨胀」方向冲突。

## 全员总动员 [扩军牌库]
核心 | 必拿 3：全员征召、扩军、新兵训练
补强 | 铺牌引擎 | 按需：一即为三、食腐者
补强 | 厚度 / 控牌 | 按需：消耗战、兵源完备、入伍检查
附加：协同作战、消费主义
避坑：与删牌提纯向的「授勋 / “同化” / 7的膨胀」方向冲突；慎搭「裁军」（手牌锁 3 张会限制「协同作战」连触发）；每轮优先借「全员征召」前 2 包免费全收，联动「扩军」「新兵训练」快速做厚牌库。

## 夺城大牌 [大牌与压制]
核心 | 必拿 2：食腐者、夺城
补强 | 防爆兜底 | 按需：复生、忌惮、暴君
补强 | 爆发压血 | 按需：歌利亚、虚张声势
补强 | 干扰 / 经济 | 按需：玫瑰回应、不义之财
附加：命结、孤注一掷
避坑：慎搭「换血」（压低数字牌会破坏「夺城」≥8 触发条件）。

## 巨像踏城 [大牌与压制]
核心 | 必拿 2：食腐者、夺城
补强 | 防爆 / 爆发 | 任选 1~2：复生、虚张声势、歌利亚、暴君
补强 | 经济 | 按需：不义之财
附加：巨像越界、命结
避坑：慎搭「换血」（将 8 降为 7 会同时破坏「夺城」与「巨像越界」触发）；触发越界后会立刻强制停牌，注意把控摸牌节奏。

## 同花小牌 [同花纯色]
核心 | 核心 · 染牌 | 任选 1：“变形”、花车游行
次核心 | 次核心 · 成长 | 任选 1~2：“壮大”、“分支”
补强 | 经济 · 联动 | 按需：“积累”、“汇聚”
补强 | 终结 · 加分 | 任选 1：“集群”、“同化”
补强 | 同色组件 | 按主修色：绯色之形、黑色幽默、昭示哀悼、昭示赤诚、昭示规则、昭示奔放
附加：孤注一掷
避坑：达成「“同化”」前避免乱买异色卡包（多彩牌兼容任意花色）。

## 万色归一 [同花纯色]
核心 | 核心 · 染牌 | 任选 1：“变形”、花车游行
次核心 | 次核心 · 成长 | 任选 1~2：“壮大”、“分支”
补强 | 经济 · 联动 | 按需：“积累”、“汇聚”
补强 | 终结 · 加分 | 任选 1：“集群”、“同化”
补强 | 同色组件 | 按主修色：绯色之形、黑色幽默、昭示哀悼、昭示赤诚、昭示规则、昭示奔放
附加：“归一”、孤注一掷
避坑：优先借「“归一”」每轮首次抽牌免费染牌并配合变化包定向清空异色（每清 1 种异色 +8，多彩牌不碍清空）；达成「“同化”」前避免乱买异色卡包。

## 花车多彩 [彩花多色]
核心 | 核心 · 多彩 | 必拿 1：花车游行
次核心 | 次核心 · 上限 | 任选 1~2：绯色之形、黑色幽默
补强 | 联动 / 爆发 | 按需：昭示赤诚、夺城、昭示奔放、昭示规则、昭示哀悼
附加：消费主义
避坑：严禁搭「众魂」（手牌 ≥4 结算会无差别覆写附术，直接洗掉已养好的多彩）。

## 万花齐放 [彩花多色]
核心 | 核心 · 多彩 | 必拿 1：花车游行
次核心 | 次核心 · 上限 | 任选 1~2：绯色之形、黑色幽默
补强 | 昭示联动 | 任选 1~2：昭示赤诚、昭示奔放、昭示规则、昭示哀悼
附加：万花叠影
避坑：与「裁军」双向互斥（锁 3 张手牌无法铺满多彩）；严禁搭「众魂」（结算覆写附术会直接洗掉已养好的多彩）。

## 黄金印钞 [基础增益]
核心 | 必拿 2：永续支票、众魂
补强 | 通用经济 | 按需：不义之财、金块增殖、簇拥
补强 | 体系兼职 | 按需：“汇聚”、众王之礼、7的赠物
附加：消费主义
避坑：严禁搭「孤注一掷」（无法获得金块会直接掐断经济循环）。

## 金本位印钞 [基础增益]
核心 | 必拿 2：永续支票、金块增殖
补强 | 通用经济 | 任选 1~2：不义之财、众魂、簇拥
补强 | 体系兼职 | 按需：“汇聚”、众王之礼、7的赠物
附加：金本位、消费主义
避坑：与「孤注一掷」双向互斥（无法获得金块会直接掐断经济与加分）；结算时「金本位」按进结算瞬间的持有金块封顶 +25，注意商店预留金块保底。
''';

/// Configurable pure-Dart catalog of recommended blessing builds parsed from
/// [kBlessingBuildRecipes].
class BlessingBuildCatalog {
  BlessingBuildCatalog._();

  static final List<BlessingBuildDef> all = List<BlessingBuildDef>.unmodifiable(
    parseRecipes(kBlessingBuildRecipes),
  );

  static final Map<String, BlessingBuildDef> _byId = {
    for (final build in all) build.id: build,
  };

  static final Map<BlessingId, List<BlessingBuildDef>> _indexByBlessing =
      _buildReverseIndex(all);

  static BlessingBuildDef byId(String id) => _byId[id]!;

  /// Returns all recommended builds referencing [id], ordered by tier priority:
  /// `core` > `subCore` > `flex` > `extra`, preserving catalog order on ties.
  static List<BlessingBuildDef> buildsForBlessing(BlessingId id) {
    return _indexByBlessing[id] ?? const [];
  }

  static final Map<String, BlessingId> _blessingByName = _buildNameIndex();

  static final Map<String, BlessingArchetype> _archetypeByLabel = {
    for (final arch in BlessingArchetype.values) arch.label: arch,
  };

  static Map<String, BlessingId> _buildNameIndex() {
    final map = <String, BlessingId>{};
    for (final def in BlessingCatalog.all) {
      map[_normalizeName(def.name)] = def.id;
    }
    return map;
  }

  static String _normalizeName(String raw) {
    return raw
        .trim()
        .replaceAll('“', '')
        .replaceAll('”', '')
        .replaceAll('"', '')
        .replaceAll('「', '')
        .replaceAll('」', '');
  }

  static bool _looksLikePickHint(String text) {
    return text.startsWith('必拿') ||
        text.startsWith('任选') ||
        text.startsWith('按需') ||
        text.startsWith('按主修') ||
        text.startsWith('可选');
  }

  /// Parses the plain-Chinese [kBlessingBuildRecipes] text into typed builds.
  static List<BlessingBuildDef> parseRecipes(String source) {
    final results = <BlessingBuildDef>[];
    String? currentName;
    BlessingArchetype currentArch = BlessingArchetype.general;
    var currentGroups = <BlessingBuildGroup>[];
    var currentExtras = <BlessingId>[];
    var currentAvoid = '';

    void flushCurrent() {
      if (currentName == null) return;
      results.add(
        BlessingBuildDef(
          id: currentName!,
          name: currentName!,
          archetype: currentArch,
          groups: List<BlessingBuildGroup>.unmodifiable(currentGroups),
          recommendedExtras: List<BlessingId>.unmodifiable(currentExtras),
          antiSynergyNote: currentAvoid,
        ),
      );
      currentName = null;
      currentArch = BlessingArchetype.general;
      currentGroups = [];
      currentExtras = [];
      currentAvoid = '';
    }

    final lines = source.split('\n');
    for (int i = 0; i < lines.length; i++) {
      final lineNo = i + 1;
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('//') || line.startsWith('# ')) {
        continue;
      }

      if (line.startsWith('##')) {
        flushCurrent();
        final rest = line.substring(2).trim();
        final match = RegExp(r'^(.+?)\s*[\[【](.+?)[\]】]\s*$').firstMatch(rest);
        if (match != null) {
          currentName = match.group(1)!.trim();
          final archLabel = match.group(2)!.trim();
          final arch = _archetypeByLabel[archLabel];
          if (arch == null) {
            throw FormatException('推荐体系配方第 $lineNo 行：未知色系归类「$archLabel」');
          }
          currentArch = arch;
        } else {
          currentName = rest;
          currentArch = BlessingArchetype.general;
        }
        continue;
      }

      if (currentName == null) {
        throw FormatException('推荐体系配方第 $lineNo 行：流派内容必须写在 `## 流派名 [色系]` 标题之下');
      }

      final colonIdx = _firstColonIndex(line);
      if (colonIdx < 0) {
        throw FormatException('推荐体系配方第 $lineNo 行：缺少冒号分隔符（`：` 或 `:`）');
      }
      final left = line.substring(0, colonIdx).trim();
      final right = line.substring(colonIdx + 1).trim();

      if (left == '避坑') {
        currentAvoid = right;
        continue;
      }

      if (left == '附加') {
        if (right.isNotEmpty) {
          currentExtras.addAll(_parseBlessingList(right, lineNo));
        }
        continue;
      }

      final segments = left
          .split('|')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.isEmpty) {
        throw FormatException('推荐体系配方第 $lineNo 行：分组标签不能为空');
      }

      final tier = switch (segments[0]) {
        '核心' => BlessingBuildTier.core,
        '次核心' => BlessingBuildTier.subCore,
        '补强' => BlessingBuildTier.flex,
        _ => throw FormatException(
          '推荐体系配方第 $lineNo 行：未知层级「${segments[0]}」（仅支持 核心 / 次核心 / 补强 / 附加 / 避坑）',
        ),
      };

      String label = tier.label;
      String pickHint = '';
      if (segments.length == 2) {
        if (_looksLikePickHint(segments[1])) {
          pickHint = segments[1];
        } else {
          label = segments[1];
        }
      } else if (segments.length >= 3) {
        label = segments[1];
        pickHint = segments[2];
      }

      currentGroups.add(
        BlessingBuildGroup(
          tier: tier,
          label: label,
          pickHint: pickHint,
          blessings: List<BlessingId>.unmodifiable(
            _parseBlessingList(right, lineNo),
          ),
        ),
      );
    }

    flushCurrent();
    return results;
  }

  static int _firstColonIndex(String line) {
    final cn = line.indexOf('：');
    final en = line.indexOf(':');
    if (cn < 0) return en;
    if (en < 0) return cn;
    return cn < en ? cn : en;
  }

  static List<BlessingId> _parseBlessingList(String text, int lineNo) {
    final tokens = text
        .split(RegExp(r'[、,，]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final ids = <BlessingId>[];
    for (final raw in tokens) {
      final id = _blessingByName[_normalizeName(raw)];
      if (id == null) {
        throw FormatException('推荐体系配方第 $lineNo 行：找不到祝福「$raw」');
      }
      ids.add(id);
    }
    return ids;
  }

  static Map<BlessingId, List<BlessingBuildDef>> _buildReverseIndex(
    List<BlessingBuildDef> builds,
  ) {
    final map = <BlessingId, List<BlessingBuildDef>>{};
    for (final id in BlessingId.values) {
      final buckets = {
        for (final tier in BlessingBuildTier.values) tier: <BlessingBuildDef>[],
      };
      for (final build in builds) {
        final tier = build.tierOf(id);
        if (tier != null) {
          buckets[tier]!.add(build);
        }
      }
      final combined = [
        for (final tier in BlessingBuildTier.values) ...buckets[tier]!,
      ];
      if (combined.isNotEmpty) {
        map[id] = List<BlessingBuildDef>.unmodifiable(combined);
      }
    }
    return map;
  }
}
