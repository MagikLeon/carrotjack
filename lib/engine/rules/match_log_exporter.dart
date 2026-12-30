import '../catalog/blessing_catalog.dart';
import '../models/card_model.dart';
import '../models/game_state.dart';
import '../models/player_model.dart';
import 'score_calculator.dart';

/// Builds a deterministic, multiplayer-safe diagnostic text report containing
/// the full current table snapshot and the complete public battle timeline.
///
/// Pure Dart (zero Flutter imports). Never exposes remaining [PlayerState.drawPile]
/// order or hidden opponent decisions/shop slots.
class MatchLogExporter {
  MatchLogExporter._();

  static String buildDetailedLog(
    GameState state, {
    String? localPlayerId,
    String? appVersion,
  }) {
    final buf = StringBuffer();
    final starter =
        state.startingPlayerIndex >= 0 &&
            state.startingPlayerIndex < state.players.length
        ? state.players[state.startingPlayerIndex]
        : null;
    final starterLabel = starter == null
        ? '未知'
        : '${_seatCode(starter.seatIndex)} ${starter.name}';

    final normalizedVersion = appVersion?.trim();
    final versionSuffix =
        (normalizedVersion != null && normalizedVersion.isNotEmpty)
        ? ' $normalizedVersion'
        : '';
    final roundHeader = state.config.isPointsFormat
        ? '第 ${state.roundNumber}/${state.config.pointsMatchTotalRounds} 轮'
        : '第 ${state.roundNumber} 轮';
    buf.writeln('=== 巫数乱斗：改$versionSuffix｜详细战局日志导出 ===');
    buf.writeln(
      '轮次: $roundHeader 第 ${state.stepNumber}/${state.config.maxStepsPerRound} 回合'
      '｜阶段: ${_phaseLabel(state.phase)} (${state.phase.name})'
      '｜先手: $starterLabel'
      '｜AI难度: ${state.aiDifficulty.name}',
    );
    buf.writeln(
      '配置: 卡池 ${state.config.cardPoolMode.label} (${state.config.cardPoolMode.name})'
      '｜赛制 ${state.config.matchFormat.label} (${state.config.matchFormat.name})'
      '｜基础上限 ${state.config.defaultPointLimit}'
      '｜手牌上限 ${state.config.defaultHandLimit}'
      '｜初始血量 ${state.config.initialHp}',
    );
    buf.writeln();
    buf.writeln('--- 当前 ${state.players.length} 席状态快照 ---');

    for (final p in state.players) {
      final limit = p.pointLimit(state.config.defaultPointLimit);
      final score = ScoreCalculator.evaluate(
        hand: p.hand,
        pointLimit: limit,
        pointAdjustment: p.roundPointAdjustment,
        sevenTransgressionCount: p.sevenTransgressionCount,
      );
      final isSelf = localPlayerId != null && p.id == localPlayerId;
      final roleTag =
          '${p.seatType == SeatType.human ? '真人' : 'AI'}'
          '${isSelf ? '/本机' : ''}';
      final status = _playerStatusLabel(p, state.phase);

      if (state.config.isPointsFormat) {
        buf.writeln(
          '[${_seatCode(p.seatIndex)} ${p.name}] ($roleTag)'
          '｜萝卜积分 ${p.carrotPoints}'
          '｜胜场 ${p.roundWinCount}'
          '｜最高单轮 ${p.bestRoundPoints ?? 0}'
          '｜爆牌 ${p.bustCount}'
          '｜金块 ${p.gold}'
          '｜状态: $status',
        );
      } else {
        buf.writeln(
          '[${_seatCode(p.seatIndex)} ${p.name}] ($roleTag)'
          '｜HP ${p.hp}/${state.config.maxHp}'
          '｜金块 ${p.gold}'
          '｜状态: $status',
        );
      }
      buf.writeln(
        '  点数: ${score.currentPoints}/$limit'
        ' (牌面原始 ${score.rawCardsSum}, 修正 ${_signed(p.roundPointAdjustment)};'
        ' 上限=${state.config.defaultPointLimit}${_signed(p.permanentLimitBonus)}永久${_signed(p.roundLimitBonus)}本轮;'
        ' 额外=${p.totalExtraPoints} [永久${p.permanentExtraPoints}+本轮${p.roundExtraPoints}])',
      );
      buf.writeln(
        '  本轮一次性标记: '
        '7的挽歌=${p.qiDeWanGeUsedThisRound ? '已用' : '未用'}, '
        '暴君=${p.baoJunUsedThisRound ? '已用' : '未用'}, '
        '复生=${p.fuShengUsedThisRound ? '已用' : '未用'}, '
        '命结=${p.mingJieUsedThisRound ? '已用' : '未用'}, '
        '列王=${p.lieWangTriggersThisRound}/3, '
        '7的僭越=${p.sevenTransgressionCount}/2',
      );

      final blessingNames = p.blessings.isEmpty
          ? '无'
          : p.blessings
                .map((b) {
                  final def = BlessingCatalog.byId(b.id);
                  final suit = b.chosenSuit != null
                      ? '(${b.chosenSuit!.symbol}${b.chosenSuit!.label})'
                      : '';
                  return '${def.name}$suit';
                })
                .join('、');
      buf.writeln('  祝福(${p.blessings.length}): $blessingNames');

      buf.writeln('  手牌(${p.hand.length}): ${_formatCardListWithIds(p.hand)}');
      if (p.discardedThisRound.isNotEmpty) {
        buf.writeln(
          '  本轮弃牌(${p.discardedThisRound.length}): ${_formatCardListWithIds(p.discardedThisRound)}',
        );
      }

      final sortedDeck = [...p.permanentDeck]..sort(_compareCards);
      buf.writeln(
        '  牌库(${sortedDeck.length}，未抽 ${p.drawPile.length}，已排序防泄密): '
        '${_formatCardListWithIds(sortedDeck)}',
      );

      if (p.roundLogs.isNotEmpty) {
        buf.writeln(
          '  本轮个人记录(${p.roundLogs.length}): ${p.roundLogs.join('；')}',
        );
      }
    }

    buf.writeln();
    buf.writeln('--- 战局时间线日志 (${state.battleLog.length} 条) ---');
    for (int i = 0; i < state.battleLog.length; i++) {
      final lineNo = (i + 1).toString().padLeft(3, '0');
      buf.writeln('$lineNo | ${state.battleLog[i]}');
    }

    return buf.toString().trimRight();
  }

  static String _seatCode(int seatIndex) =>
      (seatIndex + 1).toString().padLeft(2, '0');

  static String _signed(int n) => n >= 0 ? '+$n' : '$n';

  static String _phaseLabel(GamePhase phase) => switch (phase) {
    GamePhase.stepDecision => '决策阶段',
    GamePhase.resolvingStep => '发牌结算中',
    GamePhase.settlingEffects => '结算祝福播报',
    GamePhase.roundSettlement => '轮次结算',
    GamePhase.shop => '巫术商店',
    GamePhase.matchOver => '对局结束',
  };

  static String _playerStatusLabel(PlayerState p, GamePhase phase) {
    if (!p.isAlive) {
      return p.eliminatedRound != null ? '已淘汰(第${p.eliminatedRound}轮)' : '已淘汰';
    }
    if (p.busted) return '爆牌';
    if (p.stood) return '停牌';
    if (phase == GamePhase.stepDecision) {
      return p.stepDecision == StepDecision.none ? '决策中' : '已决策';
    }
    if (phase == GamePhase.shop) {
      return (p.shopState?.ready ?? false) ? '商店就绪' : '商店选购中';
    }
    return '存活';
  }

  static int _compareCards(PlayingCard a, PlayingCard b) {
    final suitCmp = a.suit.index.compareTo(b.suit.index);
    if (suitCmp != 0) return suitCmp;
    final rankCmp = a.rank.index.compareTo(b.rank.index);
    if (rankCmp != 0) return rankCmp;
    final enchA = a.enchantment?.index ?? -1;
    final enchB = b.enchantment?.index ?? -1;
    if (enchA != enchB) return enchA.compareTo(enchB);
    return a.id.compareTo(b.id);
  }

  static String _formatCardListWithIds(List<PlayingCard> cards) {
    if (cards.isEmpty) return '无';
    return cards.map((c) => '$c(#${c.id})').join(' ');
  }
}
