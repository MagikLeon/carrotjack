import '../models/blessing_model.dart';
import '../models/round_modifier_model.dart';

/// Complete catalog of 牌局异变 (9 Reverie round modifiers).
class RoundModifierCatalog {
  RoundModifierCatalog._();

  static const List<RoundModifierDef> all = [
    RoundModifierDef(
      id: RoundModifierId.emberAirdrop,
      name: '火种空投',
      shortSummary: '优先锁领跑者前 3 张空投/升 3 阶，补满 3 颗；传/拆 +2 金 +4 额外点数',
      description: '开轮时，优先锁定当前领跑者：无火种则于抽牌堆前 3 张空投 2 阶火种，已有火种则原地升至 3 阶并提到前 3 张；其余持雷者火种 +1 阶（封顶 3 阶）；若全场存活火种不足 3 颗（且不超过存活人数），继续随机向无火种玩家补满 2 阶火种。本轮火种未爆传递或拆弹时额外获得 2 巫术金块与 4 额外点数。',
      conditionTag: '狂想 · 3 颗超载',
    ),
    RoundModifierDef(
      id: RoundModifierId.blindBoxTable,
      name: '盲盒牌桌',
      shortSummary: '结算前对手手牌与点数全程暗置，结算逐席翻开',
      description:
          '本轮结算前，其他玩家的手牌、抽牌、弃牌与实时点数均保持暗置隐藏（仅可看到附术卡背与状态变化），进入结算阶段时逐席翻开揭晓。',
      conditionTag: '结算逐席揭晓',
    ),
    RoundModifierDef(
      id: RoundModifierId.goldTide,
      name: '黄金潮汐',
      shortSummary: '每次主动抽牌 +1 金（单人上限 +6 金，定轮积分末轮不出现）',
      description:
          '定轮积分末轮不出现。本轮从第 2 回合起，每次主动抽牌均获得 1 巫术金块（含回溯抽牌，每人本轮最多通过此异变获得 6 巫术金块）。',
      conditionTag: '上限 +6 金 · 末轮禁刷',
    ),
    RoundModifierDef(
      id: RoundModifierId.thinDeckSprint,
      name: '薄牌竞速',
      shortSummary: '未爆且结算手牌 ≤ 2 张时，本轮额外点数 +8',
      description: '仅在第 2～5 轮出现。本轮未爆牌结算时，若冻结手牌数 ≤ 2 张，本轮额外点数 +8。',
      conditionTag: '限 R2～5',
    ),
    RoundModifierDef(
      id: RoundModifierId.onTheLine,
      name: '踩线狂欢',
      shortSummary: '未爆且基础点数恰好等于本轮上限：额外 +10、+4 金',
      description:
          '本轮未爆牌结算时，若基础点数（在「三位魔王」与「7的解放」改写之前）恰好等于本轮点数上限，本轮额外点数 +10 并获得 4 巫术金块。',
      conditionTag: '精准踩线',
    ),
    RoundModifierDef(
      id: RoundModifierId.highPressureTable,
      name: '高压牌桌',
      shortSummary: '开轮全员上限 -3；未爆且基础点数 ≥ 上限 -3 得 +4 金',
      description: '开轮时全员本轮点数上限 -3。本轮未爆牌结算时，若基础点数（在「三位魔王」与「7的解放」改写之前）≥ 本轮点数上限 - 3，获得 4 巫术金块。',
      conditionTag: '上限 -3',
    ),
    RoundModifierDef(
      id: RoundModifierId.spadeAssassin,
      name: '黑桃刺客',
      shortSummary: '手牌每张黑桃牌实时点数 +2；未爆结算每张额外 +4',
      description:
          '本轮手牌中每有 1 张匹配黑桃的牌（含附术·多彩），实时手牌点数 +2；未爆牌结算时，每张匹配黑桃的手牌使本轮额外点数 +4。',
      conditionTag: '含附术·多彩',
    ),
    RoundModifierDef(
      id: RoundModifierId.enchantmentCarnival,
      name: '附术狂欢',
      shortSummary: '开轮各赋 1 张随机附术；抽到并保留附术牌额外 +3',
      description: '开轮时为每名存活玩家牌库中随机 1 张无附术牌赋予随机基础附术（不含火种）。本轮每抽到并保留 1 张带附术牌（消耗前判定），本轮额外点数 +3。',
      conditionTag: '基础附术',
    ),
    RoundModifierDef(
      id: RoundModifierId.nightMarket,
      name: '狂欢夜市',
      shortSummary: '本轮进店前 3 次刷新免费，变化包特价 1 金',
      description:
          '定轮积分末轮不出现。本轮结束进入巫术商店时，全员获得前 3 次刷新免费（第 4 刷起恢复 3 金），且所有变化包特价 1 巫术金块。',
      conditionTag: '末轮禁刷',
    ),
  ];

  static final Map<RoundModifierId, RoundModifierDef> _byId = {
    for (final m in all) m.id: m,
  };

  static RoundModifierDef byId(RoundModifierId id) => _byId[id]!;

  static List<RoundModifierDef> get officialModifiers => all
      .where((m) => m.source == BlessingSource.official)
      .toList(growable: false);

  static List<RoundModifierDef> get expandedModifiers => all
      .where((m) => m.source == BlessingSource.expanded)
      .toList(growable: false);
}
