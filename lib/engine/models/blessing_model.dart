import 'card_model.dart';

enum BlessingSource { official, expanded }

enum BlessingArchetype {
  general('手牌与泛用'),
  heavyRisk('大牌与压制'),
  royal('王庭肖像'),
  seven('三七二十一'),
  army('扩军牌库'),
  suit('同花纯色'),
  chromatic('彩花多色'),
  utility('基础增益'),
  extra('附加祝福');

  const BlessingArchetype(this.label);
  final String label;
}

enum BlessingId {
  // 1. 手牌 / 抽牌 / 泛用 (#1-#7)
  zhongHun, // 众魂
  jiDan, // 忌惮
  cuYong, // 簇拥
  yiJiWeiSan, // 一即为三
  shuangShengZi, // 双生子
  moWeiZhiJin, // 末位之金
  huanXue, // 换血
  // 2. 大牌 / 风险 / 压制 (#8-#14)
  shiFuZhe, // 食腐者
  geLiYa, // 歌利亚
  buYiZhiCai, // 不义之财
  meiGuiHuiYing, // 玫瑰回应
  xuZhangShengShi, // 虚张声势
  duoCheng, // 夺城
  fuSheng, // 复生
  // 3. 肖像 / 王庭 (#15-#21)
  lianYin, // 联姻
  shouXun, // 授勋
  zhongWangZhiLi, // 众王之礼
  baoJun, // 暴君
  chuanCheng, // 传承
  sanWeiMoWang, // 三位魔王
  lieWang, // 列王
  // 4. 7 点体系 (#22-#27 + 狂想扩展)
  qiDeZhiZhuo, // 7的执着
  qiDeZengWu, // 7的赠物
  qiDeYinLi, // 7的引力
  qiDeJieFang, // 7的解放
  qiDeWanGe, // 7的挽歌
  qiDePengZhang, // 7的膨胀
  qiDeGongMing, // 7的共鸣（狂想扩展）
  // 5. 扩军 / 牌库厚度 (#28-#33 + 狂想扩展)
  kuoJun, // 扩军
  xinBingXunLian, // 新兵训练
  ruWuJianCha, // 入伍检查
  jingYingHua, // 精英化
  bingYuanWanBei, // 兵源完备
  xiaoHaoZhan, // 消耗战
  quanYuanZhengZhao, // 全员征召（狂想扩展）
  // 6. 花色 / 同花 (#34-#47)
  bianXing, // “变形”
  huiJu, // “汇聚”
  jiQun, // “集群”
  zhuangDa, // “壮大”
  tongHua, // “同化”
  fenZhi, // “分支”
  jiLei, // “积累”
  huaCheYouXing, // 花车游行
  feiSeZhiXing, // 绯色之形
  heiSeYouMo, // 黑色幽默
  zhaoShiChiCheng, // 昭示赤诚
  zhaoShiAiDao, // 昭示哀悼
  zhaoShiGuiZe, // 昭示规则
  zhaoShiBenFang, // 昭示奔放
  // 7. 基础数值 / 经济 (#48-#51)
  rongQiKuoZhang, // 容器扩张
  shuZhiPengZhang, // 数值膨胀
  jinKuaiZengZhi, // 金块增殖
  yongXuZhiPiao, // 永续支票
  // 8. 附加祝福（不占用槽位，#52-#55 + 狂想觉醒扩展）
  caiJun, // 裁军
  mingJie, // 命结
  guZhuYiZhi, // 孤注一掷
  xiaoFeiZhuYi, // 消费主义
  qiDeJianYue, // 7的僭越（狂想扩展·流派觉醒附加）
  juXiangYueJie, // 巨像越界（狂想扩展·流派觉醒附加）
  wanHuaDieYing, // 万花叠影（狂想扩展·流派觉醒附加）
  guiYi, // “归一”（狂想扩展·流派觉醒附加）
  ceFeng, // 册封（狂想扩展·流派觉醒附加）
  xieTongZuoZhan, // 协同作战（狂想扩展·流派觉醒附加）
  juShaChengTa, // 聚沙成塔（狂想扩展·流派觉醒附加）
  jinBenWei, // 金本位（狂想扩展·通用附加）
}

class BlessingDef {
  const BlessingDef({
    required this.id,
    required this.name,
    required this.archetype,
    required this.description,
    this.source = BlessingSource.official,
    this.isSlotlessExtra = false,
    this.requiresSuitChoice = false,
    this.synergyHint = '',
    this.unlockArchetype,
    this.unlockMinCount = 0,
    this.mutuallyExclusiveWith = const <BlessingId>{},
  });

  final BlessingId id;
  final String name;
  final BlessingArchetype archetype;
  final String description;
  final BlessingSource source;
  final bool isSlotlessExtra;
  final bool requiresSuitChoice;
  final String synergyHint;
  final BlessingArchetype? unlockArchetype;
  final int unlockMinCount;
  final Set<BlessingId> mutuallyExclusiveWith;

  bool get isExpanded => source == BlessingSource.expanded;
  bool get isAwakeningExtra => isSlotlessExtra && unlockArchetype != null;
}

class OwnedBlessing {
  const OwnedBlessing({required this.id, this.chosenSuit});

  final BlessingId id;
  final CardSuit? chosenSuit;

  OwnedBlessing copyWith({BlessingId? id, CardSuit? chosenSuit}) {
    return OwnedBlessing(
      id: id ?? this.id,
      chosenSuit: chosenSuit ?? this.chosenSuit,
    );
  }
}
