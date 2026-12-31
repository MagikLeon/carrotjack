import '../config/game_balance_config.dart';
import '../models/blessing_model.dart';

/// Complete catalog of 巫术祝福 (55 official + 10 reverie expanded = 65 total).
class BlessingCatalog {
  BlessingCatalog._();

  static const List<BlessingDef> all = [
    // ===== 1. 手牌 / 抽牌 / 泛用 (#1-#7) =====
    BlessingDef(
      id: BlessingId.zhongHun,
      name: '众魂',
      archetype: BlessingArchetype.general,
      description: '结算时，若你的手牌数 ≥ 4，为每张手牌随机赋予一种附术。',
      synergyHint: '万金油经济与附术引擎，快速催化黄金/回溯/多彩牌库。',
    ),
    BlessingDef(
      id: BlessingId.jiDan,
      name: '忌惮',
      archetype: BlessingArchetype.general,
      description: '点数上限 -5；抽牌时，所有玩家本轮点数上限 +2。',
      synergyHint: '适合多抽小牌流，自己高频抽牌拉高上限。',
    ),
    BlessingDef(
      id: BlessingId.cuYong,
      name: '簇拥',
      archetype: BlessingArchetype.general,
      description: '额外点数 +2；结算时，你的手牌每有 5 张牌，本轮额外点数 +2，获得 2 巫术金块。',
      synergyHint: '搭配小牌多抽或一即为三，稳定拿额外分与金块。',
    ),
    BlessingDef(
      id: BlessingId.yiJiWeiSan,
      name: '一即为三',
      archetype: BlessingArchetype.general,
      description: '抽牌时，向你的牌库中洗入 1 张点数为 3 并带有随机附术的临时牌。',
      synergyHint: '与「新兵训练」「扩军」绝配，无限制造带附术临时牌叠永久上限。',
    ),
    BlessingDef(
      id: BlessingId.shuangShengZi,
      name: '双生子',
      archetype: BlessingArchetype.general,
      description: '抽牌时，若抽到手牌中已有的点数，本轮额外点数 +1；若未抽到已有点数，本轮点数上限 +1。',
      synergyHint: '抽任何牌都有收益：不重复涨上限、重复涨额外分。',
    ),
    BlessingDef(
      id: BlessingId.moWeiZhiJin,
      name: '末位之金',
      archetype: BlessingArchetype.general,
      description: '结算时，若你的手牌达到上限（15 张），本轮额外点数 +10。',
      synergyHint: '极限多抽小牌流终端奖励（注意「裁军」会锁上限为 3，不兼容）。',
    ),
    BlessingDef(
      id: BlessingId.huanXue,
      name: '换血',
      archetype: BlessingArchetype.general,
      description: '抽牌时，若这张牌是点数 < 5 的数字牌，获得 1 巫术金块；若是点数 ≥ 5 的数字牌，使这张牌点数 -1。',
      synergyHint: '逐步压低大数字牌并把小牌变成提款机。',
    ),

    // ===== 2. 大牌 / 风险 / 压制 (#8-#14) =====
    BlessingDef(
      id: BlessingId.shiFuZhe,
      name: '食腐者',
      archetype: BlessingArchetype.heavyRisk,
      description: '点数上限 +2，并获得 1 张点数为 10 且带有随机附术的牌；进入巫术商店时，再次发动此效果。',
      synergyHint: '大牌流与「夺城」核心发动机，每轮稳步加永久上限并给附术 10。',
    ),
    BlessingDef(
      id: BlessingId.geLiYa,
      name: '歌利亚',
      archetype: BlessingArchetype.heavyRisk,
      description: '点数上限 +5；抽牌时，若这张牌是数字牌，你的点数 +10。',
      synergyHint: '前期暴力压血快攻核心，抽一张数字牌立刻打出极高点数。',
    ),
    BlessingDef(
      id: BlessingId.buYiZhiCai,
      name: '不义之财',
      archetype: BlessingArchetype.heavyRisk,
      description: '每轮开始时，获得 9 巫术金块；抽牌时，失去 2 巫术金块。',
      synergyHint: '少抽大牌流绝佳经济源，抽 2~3 张就停牌可净赚巨额金块。',
    ),
    BlessingDef(
      id: BlessingId.meiGuiHuiYing,
      name: '玫瑰回应',
      archetype: BlessingArchetype.heavyRisk,
      description: '点数上限 +3；每轮开始时，将你牌库中最大的数字牌复制到所有其他玩家的牌库。',
      synergyHint: '向对手塞大牌干扰节奏（小心给对面的食腐/夺城送弹药）。',
    ),
    BlessingDef(
      id: BlessingId.xuZhangShengShi,
      name: '虚张声势',
      archetype: BlessingArchetype.heavyRisk,
      description: '点数上限 +25；抽牌时，本轮点数上限 -5。',
      synergyHint: '少抽大牌爆发神卡：抽 2~3 张大牌仍有 30+ 巨额上限。',
    ),
    BlessingDef(
      id: BlessingId.duoCheng,
      name: '夺城',
      archetype: BlessingArchetype.heavyRisk,
      description: '抽牌时，若这张牌是数字牌且点数 ≥ 8，本轮点数上限 +4。',
      synergyHint: '与「食腐者」成套平推，8/9/10 越抽上限越高。',
    ),
    BlessingDef(
      id: BlessingId.fuSheng,
      name: '复生',
      archetype: BlessingArchetype.heavyRisk,
      description: '抽牌导致爆牌时，恢复 1 萝卜点，点数上限 +2，获得 3 巫术金块（每轮限 1 次）。',
      synergyHint: '大牌高压流极强兜底与发育祝福，爆牌反赚永久上限与金块。',
    ),

    // ===== 3. 肖像 / 王庭 (#15-#21) =====
    BlessingDef(
      id: BlessingId.lianYin,
      name: '联姻',
      archetype: BlessingArchetype.royal,
      description:
          '结算时，若你的手牌有 ≥ 2 张肖像牌，本轮额外点数 +3，获得 3 巫术金块；否则随机将你牌库中 1 张牌变为随机肖像牌。',
      synergyHint: '王庭流提纯器：没凑够就转化牌库，凑够直接加分加钱。',
    ),
    BlessingDef(
      id: BlessingId.shouXun,
      name: '授勋',
      archetype: BlessingArchetype.royal,
      description: '每轮开始时，若你的牌库中只有肖像牌，每有 1 张，本轮额外点数 +1；获得该祝福时，删除 2 张非肖像牌。',
      synergyHint: '纯肖像牌库高额额外分引擎，入手自带删 2 张非肖像。',
    ),
    BlessingDef(
      id: BlessingId.zhongWangZhiLi,
      name: '众王之礼',
      archetype: BlessingArchetype.royal,
      description: '结算时，你的手牌每有 1 张肖像牌，获得 2 巫术金块；获得该祝福时，获得 2 张带有随机附术的肖像牌。',
      synergyHint: '王庭流点火器兼印钞机，开局送两张附术肖像。',
    ),
    BlessingDef(
      id: BlessingId.baoJun,
      name: '暴君',
      archetype: BlessingArchetype.royal,
      description: '抽牌导致爆牌时，若点数超出点数上限 ≥ 9 点，本轮点数上限 +10（每轮限 1 次）。',
      synergyHint: '肖像/10点大牌专属免爆盾，20 点再摸 10 点直接 30 爆 9 反抬 10 上限！',
    ),
    BlessingDef(
      id: BlessingId.chuanCheng,
      name: '传承',
      archetype: BlessingArchetype.royal,
      description: '抽牌时，若你连续抽到肖像牌，本轮额外点数 +3；若它无附术，额外赋予这张牌「附术·黄金」。',
      synergyHint: '肖像连抽直接给额外分并贴黄金附术，滚雪球极快。',
    ),
    BlessingDef(
      id: BlessingId.sanWeiMoWang,
      name: '三位魔王',
      archetype: BlessingArchetype.royal,
      description: '结算时，若你的手牌恰好为一张 J、一张 Q 和一张 K，将你的点数变为 66，并恢复 2 萝卜点。',
      synergyHint: '王庭流终结技！配合「列王」把上限抬到 30 或配合「裁军」精准保留 JQK。',
    ),
    BlessingDef(
      id: BlessingId.lieWang,
      name: '列王',
      archetype: BlessingArchetype.royal,
      description: '抽牌时，若你的手牌中只有肖像牌，本轮点数上限 +3，获得 1 巫术金块（每轮限 3 次）。',
      synergyHint: '三张肖像刚好将上限 21→24→27→30，完美护送「三位魔王」登台。',
    ),

    // ===== 4. 三七二十一（7 点体系，#22-#27） =====
    BlessingDef(
      id: BlessingId.qiDeZhiZhuo,
      name: '7的执着',
      archetype: BlessingArchetype.seven,
      description:
          '结算时，若你的手牌中有 7，赋予牌库随机 1 张牌「附术·回溯」；进入巫术商店时，你牌库中随机 1 张牌的点数变为 7。',
      synergyHint: '7点流养牌引擎，源源不断造 7 并贴回溯控牌。',
    ),
    BlessingDef(
      id: BlessingId.qiDeZengWu,
      name: '7的赠物',
      archetype: BlessingArchetype.seven,
      description: '结算时，若你的手牌中有 7，获得 2 巫术金块；若有 ≥ 2 张 7，赋予手牌中所有 7「附术·黄金」。',
      synergyHint: '7点流经济引擎，两张 7 直接批量贴黄金。',
    ),
    BlessingDef(
      id: BlessingId.qiDeYinLi,
      name: '7的引力',
      archetype: BlessingArchetype.seven,
      description: '将你所有 < 7 的数字牌点数 +1，所有 > 7 的数字牌点数 -1；进入巫术商店时，再次发动此效果。',
      synergyHint: '全牌库数字向 7 聚拢，买大牌包（7~10）很快就能炼成满手 7。',
    ),
    BlessingDef(
      id: BlessingId.qiDeJieFang,
      name: '7的解放',
      archetype: BlessingArchetype.seven,
      description: '结算时，若你的点数恰好为 21，将其翻倍，额外获得 3 巫术金块。',
      synergyHint: '核心倍增器！21 点翻倍成 42 点，配合「7的挽歌」容错拉满。',
    ),
    BlessingDef(
      id: BlessingId.qiDeWanGe,
      name: '7的挽歌',
      archetype: BlessingArchetype.seven,
      description:
          '抽牌导致爆牌时，若点数 ≤ 24，阻止爆牌，将点数设置为 21，并将牌库中随机 1 张牌的点数变为 7（每轮限 1 次）。',
      synergyHint: '注意前提是必须触发爆牌，不要随意抬高点数上限。',
    ),
    BlessingDef(
      id: BlessingId.qiDePengZhang,
      name: '7的膨胀',
      archetype: BlessingArchetype.seven,
      description: '结算时，若你的手牌中只有 7，获得 2 张带有随机附术的 7；否则将点数不为 7 的牌删除。',
      synergyHint: '极致提纯 7 点牌库的神卡，非 7 自动清理。',
    ),
    BlessingDef(
      id: BlessingId.qiDeGongMing,
      name: '7的共鸣',
      archetype: BlessingArchetype.seven,
      source: BlessingSource.expanded,
      description: '结算时，若你的手牌中有 ≥ 3 张 7，你的全部牌（手牌、抽牌堆与弃牌堆）中每有 1 张 7，本轮额外点数 +2。',
      synergyHint: '纯 7 牌库的高额结算放大器，与「7的膨胀」「7的引力」协同拉满全牌库 7 数量（不参与「7的解放」翻倍）。',
    ),

    // ===== 5. 扩军 / 牌库厚度 (#28-#33 + 狂想扩展) =====
    BlessingDef(
      id: BlessingId.kuoJun,
      name: '扩军',
      archetype: BlessingArchetype.army,
      description: '每当你获得 1 张卡牌，额外获得 1 张它的复制品；立刻获得 1 张带有「附术·回溯」的 A。',
      synergyHint: '复制流核心！与「新兵训练」「食腐者」「汇聚」联动收益翻倍。',
    ),
    BlessingDef(
      id: BlessingId.xinBingXunLian,
      name: '新兵训练',
      archetype: BlessingArchetype.army,
      description: '点数上限 -4；每当你获得 1 张牌，有 50% 概率使点数上限 +1。',
      synergyHint: '无限叠永久上限流核心！配合「一即为三」「扩军」「食腐者」爽刷上限。',
    ),
    BlessingDef(
      id: BlessingId.ruWuJianCha,
      name: '入伍检查',
      archetype: BlessingArchetype.army,
      description: '抽牌时，若你的牌库有 ≥ 12 张牌，你可以查看 3 张牌，并从中选择 1 张作为本轮要抽的牌。',
      synergyHint: '厚牌库精准定向抽牌，彻底告别鬼抽爆牌。',
    ),
    BlessingDef(
      id: BlessingId.jingYingHua,
      name: '精英化',
      archetype: BlessingArchetype.army,
      description: '获得该祝福时，若你的牌库有 ≥ 12 张牌，删除 3 张牌，获得 3 张带有随机附术的 A。',
      synergyHint: '牌库够厚时瞬间换 3 张带附术的灵活 A，极强控分能力。',
    ),
    BlessingDef(
      id: BlessingId.bingYuanWanBei,
      name: '兵源完备',
      archetype: BlessingArchetype.army,
      description: '每轮开始时，你的牌库每有 5 张牌，本轮点数上限 +2。',
      synergyHint: '厚牌库直接转化为高额本轮点数上限。',
    ),
    BlessingDef(
      id: BlessingId.xiaoHaoZhan,
      name: '消耗战',
      archetype: BlessingArchetype.army,
      description: '结算时，牌库中每有 3 张未抽出的牌，本轮额外点数 +1。',
      synergyHint: '厚牌库停牌即可白嫖大量额外结算点数。',
    ),
    BlessingDef(
      id: BlessingId.quanYuanZhengZhao,
      name: '全员征召',
      archetype: BlessingArchetype.army,
      source: BlessingSource.expanded,
      description: '每轮巫术商店中，前 2 次购买卡包免费，并将卡包中的全部 3 张牌直接加入牌库（不含变化包）。',
      synergyHint: '扩军流最强发动机！每轮前 2 包免费全收，配合「扩军」最高 12 张牌入库，高效触发「新兵训练」与「“汇聚”」。',
    ),

    // ===== 6. 同花体系 (#34-#40) =====
    BlessingDef(
      id: BlessingId.bianXing,
      name: '“变形”',
      archetype: BlessingArchetype.suit,
      description: '首次获得该祝福时，选择一个花色。随机将牌库中 1 张变为该花色，并使点数上限 +1；进入巫术商店时，重复该效果。',
      requiresSuitChoice: true,
      synergyHint: '同花流稳步染牌 + 涨永久上限。',
    ),
    BlessingDef(
      id: BlessingId.huiJu,
      name: '“汇聚”',
      archetype: BlessingArchetype.suit,
      description: '选择一个花色，每当你获得该花色的牌，点数上限 +1，巫术金块 +1。',
      requiresSuitChoice: true,
      synergyHint: '配合对应花色卡包与「扩军」，边买牌边回血经济和涨永久上限。',
    ),
    BlessingDef(
      id: BlessingId.jiQun,
      name: '“集群”',
      archetype: BlessingArchetype.suit,
      description: '结算时，若你手牌中所有牌花色相同，本轮额外点数 +6，巫术金块 +4。',
      synergyHint: '同花流核心大额加分与经济奖励，多彩牌兼容任何花色。',
    ),
    BlessingDef(
      id: BlessingId.zhuangDa,
      name: '“壮大”',
      archetype: BlessingArchetype.suit,
      description: '选择一个花色，每当你抽到该花色的牌，本轮点数上限 +1，巫术金块 +1。',
      requiresSuitChoice: true,
      synergyHint: '同花流核心发动机，配合「众魂」出多彩几乎每张牌都能触发。',
    ),
    BlessingDef(
      id: BlessingId.tongHua,
      name: '“同化”',
      archetype: BlessingArchetype.suit,
      description: '每轮开始时，若你牌库中所有牌花色相同，本轮额外点数 +8。',
      synergyHint: '纯色牌库终极奖励，开局直接白嫖 +8 额外分。',
    ),
    BlessingDef(
      id: BlessingId.fenZhi,
      name: '“分支”',
      archetype: BlessingArchetype.suit,
      description: '选择一个花色，每轮开始时，你牌库中每有 2 张该花色的牌，本轮点数上限 +1，本轮额外点数 +1。',
      requiresSuitChoice: true,
      synergyHint: '花色数量越多越强，攻守兼备。',
    ),
    BlessingDef(
      id: BlessingId.jiLei,
      name: '“积累”',
      archetype: BlessingArchetype.suit,
      description: '抽牌时，若你连续抽到相同花色的牌，本轮额外点数 +1，巫术金块 +1。',
      synergyHint: '同花或多彩牌库每抽一次都在叠分叠金块。',
    ),
    // ===== 7. 彩花体系 (#41-#47) =====
    BlessingDef(
      id: BlessingId.huaCheYouXing,
      name: '花车游行',
      archetype: BlessingArchetype.chromatic,
      description: '结算时，手牌中每有 1 种花色，本轮额外点数 +1；进入巫术商店时，赋予 1 张牌「附术·多彩」。',
      synergyHint: '既能给杂色流补分，每轮还稳定送一张多彩润滑牌库。',
    ),
    BlessingDef(
      id: BlessingId.feiSeZhiXing,
      name: '绯色之形',
      archetype: BlessingArchetype.chromatic,
      description: '抽牌时，若这张牌为红桃，本轮点数上限 +1；若这张牌为方片，本轮点数上限 +1。',
      synergyHint: '红色系（红桃/方片/多彩）通用拉上限组件。',
    ),
    BlessingDef(
      id: BlessingId.heiSeYouMo,
      name: '黑色幽默',
      archetype: BlessingArchetype.chromatic,
      description: '抽牌时，若这张牌为黑桃，本轮点数上限 +1；若这张牌为梅花，本轮点数上限 +1。',
      synergyHint: '黑色系（黑桃/梅花/多彩）通用拉上限组件。',
    ),
    BlessingDef(
      id: BlessingId.zhaoShiChiCheng,
      name: '昭示赤诚',
      archetype: BlessingArchetype.chromatic,
      description:
          '抽牌时，若这张牌为红桃，本轮额外点数 +1；结算时，若手牌有 ≥ 3 张红桃牌，赋予牌库随机 1 张牌「附术·多彩」。',
      synergyHint: '红桃专属引擎，稳定补充多彩附术。',
    ),
    BlessingDef(
      id: BlessingId.zhaoShiAiDao,
      name: '昭示哀悼',
      archetype: BlessingArchetype.chromatic,
      description: '抽牌时，若这张牌为黑桃，本轮额外点数 +1；结算时，若手牌有 ≥ 3 张黑桃牌，使牌库随机 2 张数字牌点数 -1。',
      synergyHint: '黑桃专属小牌引擎，越打牌越小、越抽越多。',
    ),
    BlessingDef(
      id: BlessingId.zhaoShiGuiZe,
      name: '昭示规则',
      archetype: BlessingArchetype.chromatic,
      description: '抽牌时，若这张牌为方片，本轮额外点数 +1；结算时，若手牌有 ≥ 3 张方片牌，点数上限 +1。',
      synergyHint: '方片专属成长引擎，持续永久提升点数上限。',
    ),
    BlessingDef(
      id: BlessingId.zhaoShiBenFang,
      name: '昭示奔放',
      archetype: BlessingArchetype.chromatic,
      description:
          '抽牌时，若这张牌为梅花，本轮额外点数 +1；结算时，若手牌有 ≥ 3 张梅花牌，获得 1 张带有「附术·多彩」的 A。',
      synergyHint: '梅花专属神卡，持续往牌库塞多彩 A。',
    ),

    // ===== 8. 基础数值 / 经济 (#48-#51) =====
    BlessingDef(
      id: BlessingId.rongQiKuoZhang,
      name: '容器扩张',
      archetype: BlessingArchetype.utility,
      description: '点数上限 +4。',
      synergyHint: '朴实无华的永久 +4 上限（7点挽歌流慎拿）。',
    ),
    BlessingDef(
      id: BlessingId.shuZhiPengZhang,
      name: '数值膨胀',
      archetype: BlessingArchetype.utility,
      description: '额外点数 +3。',
      synergyHint: '每轮结算稳定白嫖 +3 分，不占爆牌上限。',
    ),
    BlessingDef(
      id: BlessingId.jinKuaiZengZhi,
      name: '金块增殖',
      archetype: BlessingArchetype.utility,
      description: '结算时，巫术金块 +3。',
      synergyHint: '前期极其稳健的经济过渡祝福。',
    ),
    BlessingDef(
      id: BlessingId.yongXuZhiPiao,
      name: '永续支票',
      archetype: BlessingArchetype.utility,
      description: '赋予 1 张牌「附术·黄金」；进入巫术商店时，重复该效果。',
      synergyHint: '每轮稳定给牌库贴 1 张黄金（5 金块），中后期财源滚滚。',
    ),

    // ===== 9. 附加祝福（不占用 4 格槽位，#52-#55 + 狂想觉醒扩展） =====
    BlessingDef(
      id: BlessingId.caiJun,
      name: '裁军',
      archetype: BlessingArchetype.extra,
      description: '附加祝福，不占用槽位。你的手牌上限始终为 3 张，当你抽取第 4 张牌时，会丢弃第 1 张牌。',
      isSlotlessExtra: true,
      mutuallyExclusiveWith: {
        BlessingId.qiDeJianYue,
        BlessingId.wanHuaDieYing,
        BlessingId.juShaChengTa,
      },
      synergyHint: '王庭「三位魔王」或 7 点流精准拼三张的超级神器！',
    ),
    BlessingDef(
      id: BlessingId.mingJie,
      name: '命结',
      archetype: BlessingArchetype.extra,
      description:
          '附加祝福，不占用槽位。点数上限 +3；抽牌导致爆牌时，阻止爆牌，并将超出上限的部分变为你的当前点数（每轮限 1 次）。',
      isSlotlessExtra: true,
      synergyHint: '顶级防爆容错神卡，爆牌变小分后还能继续往上限冲！',
    ),
    BlessingDef(
      id: BlessingId.guZhuYiZhi,
      name: '孤注一掷',
      archetype: BlessingArchetype.extra,
      description: '附加祝福，不占用槽位。点数上限 +6，额外点数 +6，但你无法再获得巫术金块。',
      isSlotlessExtra: true,
      mutuallyExclusiveWith: {BlessingId.jinBenWei},
      synergyHint: '后期成型或决赛圈锁血终结技，直接 +6 上限 +6 额外分。',
    ),
    BlessingDef(
      id: BlessingId.xiaoFeiZhuYi,
      name: '消费主义',
      archetype: BlessingArchetype.extra,
      description: '附加祝福，不占用槽位。每次购买商品时，有 50% 概率使额外点数 +1。',
      isSlotlessExtra: true,
      synergyHint: '经济流/1金卡包流后期无限叠永久额外分！',
    ),
    BlessingDef(
      id: BlessingId.qiDeJianYue,
      name: '7的僭越',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。手牌只有 7 且点数为 21 时，再抽到 7 仍计 21 点（每轮限 2 次）；结算时，每触发 1 次本轮额外点数 +21。',
      isSlotlessExtra: true,
      unlockArchetype: BlessingArchetype.seven,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {BlessingId.caiJun},
      synergyHint:
          '「不管三七二十一，四七五七也是二十一！」纯 7 牌库破限终结技，贪满 5 张 7 结算狂加 42 分（与「裁军」互斥）。',
    ),
    BlessingDef(
      id: BlessingId.juXiangYueJie,
      name: '巨像越界',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。抽到点数 ≥ 8 的数字牌导致爆牌时，阻止爆牌、保留全部点数并强制停牌（每轮限 1 次）；结算时，手牌每有 1 张点数 ≥ 8 的数字牌，本轮额外点数 +4，本轮触发过越界停牌再 +12。',
      isSlotlessExtra: true,
      unlockArchetype: BlessingArchetype.heavyRisk,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {},
      synergyHint: '大牌流高风险破限终结技！配合「食腐者」「夺城」放心抽大牌，一击越界锁分爆发（与「裁军」「命结」不互斥）。',
    ),
    BlessingDef(
      id: BlessingId.wanHuaDieYing,
      name: '万花叠影',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。抽到带有「附术·多彩」的牌时，本轮点数上限 +1；结算时，手牌每有 1 张「附术·多彩」牌，本轮额外点数 +3，若有 ≥ 6 张再 +10。',
      isSlotlessExtra: true,
      unlockArchetype: BlessingArchetype.chromatic,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {BlessingId.caiJun},
      synergyHint: '彩花流多牌引擎终端！配合「花车游行」「昭示赤诚」「昭示奔放」铺满多彩手牌（与「裁军」互斥，慎搭「众魂」）。',
    ),
    BlessingDef(
      id: BlessingId.guiYi,
      name: '“归一”',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。选择一个花色；每轮首次抽到非该花色的牌时，将其变为该花色；结算时，牌库中每清空 1 种其他花色，本轮额外点数 +8。',
      isSlotlessExtra: true,
      requiresSuitChoice: true,
      unlockArchetype: BlessingArchetype.suit,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {},
      synergyHint: '同花流染牌终结技！每轮白嫖一次永久染牌，彻底清空其他 3 种花色可获 +24 额外点数（多彩牌不碍清空）。',
    ),
    BlessingDef(
      id: BlessingId.ceFeng,
      name: '册封',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。每轮首次抽到非肖像牌时，将其变为随机肖像牌；结算时，若手牌只有肖像牌，本轮每抽到 1 张肖像牌，本轮额外点数 +2（最多 +24）。',
      isSlotlessExtra: true,
      unlockArchetype: BlessingArchetype.royal,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {},
      synergyHint: '王庭流提纯兼高额加分终端！搭配「裁军」「传承」「列王」持续连抽肖像叠满 +24 额外点数。',
    ),
    BlessingDef(
      id: BlessingId.xieTongZuoZhan,
      name: '协同作战',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description:
          '附加祝福，不占用槽位。抽牌时，若这张牌与手牌中已有牌点数和花色均相同，本轮点数上限 +4，本轮额外点数 +6（每轮限 4 次）。',
      isSlotlessExtra: true,
      unlockArchetype: BlessingArchetype.army,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {},
      synergyHint: '扩军复制流强力终端！配合「扩军」「全员征召」批量入库同牌，连抽同名牌直接拉高上限与额外点数（慎搭「裁军」）。',
    ),
    BlessingDef(
      id: BlessingId.juShaChengTa,
      name: '聚沙成塔',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。手牌 ≥ 5 张时，抽到 A 或点数 ≤ 4 的牌使本轮点数上限 +1；结算时，手牌达到 8 / 11 / 14 张，本轮额外点数 +10 / +22 / +36。',
      isSlotlessExtra: true,
      unlockArchetype: BlessingArchetype.general,
      unlockMinCount: 2,
      mutuallyExclusiveWith: {BlessingId.caiJun},
      synergyHint: '小牌多抽流大核终端！配合「一即为三」「换血」「忌惮」铺满 8/11/14 张手牌爆发加分（与「裁军」互斥）。',
    ),
    BlessingDef(
      id: BlessingId.jinBenWei,
      name: '金本位',
      archetype: BlessingArchetype.extra,
      source: BlessingSource.expanded,
      description: '附加祝福，不占用槽位。结算时，你每持有 1 巫术金块，本轮额外点数 +1（最多 +25）。',
      isSlotlessExtra: true,
      mutuallyExclusiveWith: {BlessingId.guZhuYiZhi},
      synergyHint: '通用经济流终结技！配合「永续支票」「不义之财」「金块增殖」囤积金块直接转化为高额额外点数（与「孤注一掷」互斥）。',
    ),
  ];

  static final Map<BlessingId, BlessingDef> _byId = {
    for (final def in all) def.id: def,
  };

  static final List<BlessingDef> officialBlessings =
      List<BlessingDef>.unmodifiable(
        all.where((b) => b.source == BlessingSource.official),
      );

  static final List<BlessingDef> expandedBlessings =
      List<BlessingDef>.unmodifiable(
        all.where((b) => b.source == BlessingSource.expanded),
      );

  static BlessingDef byId(BlessingId id) => _byId[id]!;

  static List<BlessingDef> forMode(CardPoolMode mode) => switch (mode) {
    CardPoolMode.classic => officialBlessings,
    CardPoolMode.reverie => all,
  };

  static List<BlessingDef> normalBlessingsFor(CardPoolMode mode) =>
      forMode(mode).where((b) => !b.isSlotlessExtra).toList(growable: false);

  static List<BlessingDef> extraBlessingsFor(CardPoolMode mode) =>
      forMode(mode).where((b) => b.isSlotlessExtra).toList(growable: false);

  /// Legacy official (`classic`) normal pool view. Use [normalBlessingsFor] for
  /// mode-aware queries (including `reverie` expanded blessings).
  static List<BlessingDef> get normalBlessings =>
      normalBlessingsFor(CardPoolMode.classic);

  /// Legacy official (`classic`) extra pool view. Use [extraBlessingsFor] for
  /// mode-aware queries (including `reverie` awakening extra blessings).
  static List<BlessingDef> get extraBlessings =>
      extraBlessingsFor(CardPoolMode.classic);
}
