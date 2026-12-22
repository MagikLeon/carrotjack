import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../theme/endfield_theme.dart';
import 'blessing_badge.dart';
import 'phase_countdown_chip.dart';
import 'playing_card_widget.dart';

class SettlementOverlay extends StatelessWidget {
  const SettlementOverlay({
    super.key,
    required this.settlement,
    required this.isMatchOver,
    required this.onProceed,
    this.localPlayerId = 'human',
    this.isLocalEliminated = false,
    this.hasAcknowledged = false,
    this.acknowledgedCount,
    this.totalRequiredCount,
    this.phaseDeadline,
  });

  final RoundSettlementRecord settlement;
  final bool isMatchOver;
  final VoidCallback onProceed;
  final String localPlayerId;
  final bool isLocalEliminated;
  final bool hasAcknowledged;
  final int? acknowledgedCount;
  final int? totalRequiredCount;
  final DateTime? phaseDeadline;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final s = isTablet
        ? math.min(screen.width / 860.0, screen.height / 460.0).clamp(1.0, 1.28)
        : 1.0;
    final maxW = isTablet ? (screen.width * 0.80).clamp(740.0, 1020.0) : 740.0;
    final maxH = isTablet ? (screen.height * 0.72).clamp(350.0, 540.0) : 350.0;

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: 20 * s, vertical: 12 * s),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
        child: Container(
          decoration: const BoxDecoration(
            color: EndfieldColors.bgPanelLight,
            boxShadow: [
              BoxShadow(
                color: Color(0x4A050812),
                blurRadius: 48,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                color: EndfieldColors.dialDark,
                padding: EdgeInsets.symmetric(
                  horizontal: 14 * s,
                  vertical: 10 * s,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 5 * s,
                      height: 18 * s,
                      color: EndfieldColors.yellow,
                    ),
                    SizedBox(width: 8 * s),
                    Text(
                      '第 ${settlement.roundNumber} 轮决算 // SETTLEMENT',
                      style: TextStyle(
                        fontSize: 14.5 * s,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '第一名保住萝卜点，其余按轮次扣点',
                      style: TextStyle(
                        fontSize: 11 * s,
                        color: EndfieldColors.dialMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.all(12 * s),
                  itemCount: settlement.results.length,
                  separatorBuilder: (_, _) => SizedBox(height: 6 * s),
                  itemBuilder: (_, idx) => _ResultRow(
                    result: settlement.results[idx],
                    localPlayerId: localPlayerId,
                    scale: s,
                  ),
                ),
              ),
              Container(
                color: EndfieldColors.bgSubtle,
                padding: EdgeInsets.symmetric(
                  horizontal: 14 * s,
                  vertical: 8 * s,
                ),
                child: Row(
                  children: [
                    if (phaseDeadline != null)
                      PhaseCountdownChip(
                        deadline: phaseDeadline!,
                        scale: s,
                        suffix: isMatchOver ? ' 后查看最终战果' : ' 后自动进入商店',
                      ),
                    const Spacer(),
                    if (!isLocalEliminated &&
                        hasAcknowledged &&
                        acknowledgedCount != null &&
                        totalRequiredCount != null &&
                        totalRequiredCount! > 1)
                      Padding(
                        padding: EdgeInsets.only(right: 12 * s),
                        child: Text(
                          '已确认，等待存活玩家 ($acknowledgedCount/$totalRequiredCount)...',
                          style: TextStyle(
                            fontSize: 11 * s,
                            fontWeight: FontWeight.w800,
                            color: EndfieldColors.textSecondary,
                          ),
                        ),
                      ),
                    EndfieldButton(
                      label: isLocalEliminated && !isMatchOver
                          ? '继续观战'
                          : (hasAcknowledged && !isLocalEliminated
                              ? '等待继续...'
                              : (isMatchOver ? '查看最终战果' : '进入巫术商店')),
                      icon: isLocalEliminated && !isMatchOver
                          ? Icons.visibility_outlined
                          : (hasAcknowledged && !isLocalEliminated
                              ? Icons.hourglass_top
                              : (isMatchOver
                                  ? Icons.emoji_events
                                  : Icons.storefront)),
                      onPressed: (hasAcknowledged && !isLocalEliminated)
                          ? null
                          : onProceed,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.result,
    this.localPlayerId = 'human',
    this.scale = 1.0,
  });
  final PlayerRoundResult result;
  final String localPlayerId;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final isHuman = result.playerId == localPlayerId;
    final isFirst = result.rank == 1 && !result.busted;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 6 * s),
      decoration: BoxDecoration(
        color: isHuman ? const Color(0xFFFFFCE0) : Colors.white,
        border: Border.all(
          color: isFirst || isHuman ? EndfieldColors.ink : EndfieldColors.border,
          width: isFirst || isHuman ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 28 * s,
            height: 28 * s,
            alignment: Alignment.center,
            color: isFirst
                ? EndfieldColors.yellow
                : (result.busted ? EndfieldColors.magenta : EndfieldColors.dialDark),
            child: Text(
              result.busted ? '爆' : '0${result.rank}',
              style: TextStyle(
                fontSize: 11.5 * s,
                fontWeight: FontWeight.w900,
                color: isFirst ? EndfieldColors.ink : Colors.white,
              ),
            ),
          ),
          SizedBox(width: 10 * s),
          SizedBox(
            width: 84 * s,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.playerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12 * s,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.ink,
                  ),
                ),
                Text(
                  '上限 ${result.pointLimit}',
                  style: TextStyle(
                    fontSize: 10 * s,
                    color: EndfieldColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 44 * s,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: result.handSnapshot.length,
                separatorBuilder: (_, _) => SizedBox(width: 3 * s),
                itemBuilder: (_, i) => PlayingCardWidget(
                  card: result.handSnapshot[i],
                  width: 31 * s,
                  height: 44 * s,
                ),
              ),
            ),
          ),
          SizedBox(width: 10 * s),
          SizedBox(
            width: 90 * s,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  result.busted ? '爆牌' : '${result.finalPoints} 点',
                  style: TextStyle(
                    fontSize: 15 * s,
                    fontWeight: FontWeight.w900,
                    color: result.busted ? EndfieldColors.magenta : EndfieldColors.ink,
                  ),
                ),
                if (!result.busted && result.extraPoints > 0)
                  Text(
                    '${result.basePoints} + 额外${result.extraPoints}',
                    style: TextStyle(
                      fontSize: 9.5 * s,
                      color: EndfieldColors.emerald,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: 10 * s),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: 116 * s),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  result.hpDelta == 0 ? '♥保住' : '♥${result.hpDelta}',
                  style: TextStyle(
                    fontSize: 11.5 * s,
                    fontWeight: FontWeight.w900,
                    color: result.hpDelta == 0
                        ? EndfieldColors.emerald
                        : EndfieldColors.magenta,
                  ),
                ),
                Text(
                  '(${result.hpAfter})',
                  style: TextStyle(
                    fontSize: 10 * s,
                    color: EndfieldColors.textSecondary,
                  ),
                ),
                SizedBox(width: 8 * s),
                Text(
                  '+${result.goldDelta}金',
                  style: TextStyle(
                    fontSize: 11.5 * s,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.gold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MatchOverOverlay extends StatelessWidget {
  const MatchOverOverlay({
    super.key,
    required this.gameState,
    required this.onPlayAgain,
    required this.onBackHome,
    this.localPlayerId,
    this.playAgainLabel = '再来一局',
  });

  final GameState gameState;
  final VoidCallback onPlayAgain;
  final VoidCallback onBackHome;
  final String? localPlayerId;
  final String playAgainLabel;

  static const List<CardSuit> _suitOrder = [
    CardSuit.spade,
    CardSuit.diamond,
    CardSuit.club,
    CardSuit.heart,
  ];

  int? _resolveLocalBestPoints(PlayerState localPlayer) {
    if (localPlayer.bestRoundPoints != null) return localPlayer.bestRoundPoints;
    final last = gameState.lastSettlement;
    if (last != null) {
      for (final r in last.results) {
        if (r.playerId == localPlayer.id && !r.busted) {
          return r.finalPoints;
        }
      }
    }
    return null;
  }

  List<PlayingCard> _sortedDeck(List<PlayingCard> deck) {
    final sorted = [...deck];
    sorted.sort((a, b) {
      final suitCmp =
          _suitOrder.indexOf(a.suit).compareTo(_suitOrder.indexOf(b.suit));
      if (suitCmp != 0) return suitCmp;
      return a.rank.index.compareTo(b.rank.index);
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final human = localPlayerId != null
        ? gameState.playerByIdOrFallback(localPlayerId!)
        : gameState.humanPlayer;
    final humanWon = gameState.winnerId == human.id;
    final winner = gameState.players.firstWhere(
      (p) => p.id == gameState.winnerId,
      orElse: () => gameState.players.first,
    );
    final bestPoints = _resolveLocalBestPoints(human);
    final sortedDeck = _sortedDeck(human.permanentDeck);
    final enchantedCount =
        sortedDeck.where((c) => c.enchantment != null).length;

    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final overMaxW =
        isTablet ? (screen.width * 0.78).clamp(740.0, 980.0) : 740.0;
    final overMaxH =
        isTablet ? (screen.height * 0.76).clamp(352.0, 560.0) : 352.0;

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: overMaxW, maxHeight: overMaxH),
        child: Container(
          decoration: const BoxDecoration(
            color: EndfieldColors.bgPanelLight,
            boxShadow: [
              BoxShadow(
                color: Color(0x4A050812),
                blurRadius: 48,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Dark Instrument Header Bar
              Container(
                color: EndfieldColors.dialDark,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 5,
                      height: 16,
                      color: humanWon
                          ? EndfieldColors.yellow
                          : EndfieldColors.magenta,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      humanWon
                          ? 'VICTORY // 最终战果复盘'
                          : 'ELIMINATED // 本局战果复盘',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                        color: humanWon
                            ? EndfieldColors.yellow
                            : EndfieldColors.magenta,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '难度：${gameState.aiDifficulty.label}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: EndfieldColors.dialMuted,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Main Recap Body (Result Hero + KPI Strip + Core Blessings + Final Deck)
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 2a. Outcome Headline + Key Telemetry KPIs
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  humanWon
                                      ? '恭喜吃鸡！'
                                      : '${winner.name} 赢得本局',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  humanWon
                                      ? '本局复盘（${human.name}）· 剩余萝卜点 ${human.hp}/${gameState.config.maxHp}'
                                      : '本局复盘（${human.name}）· 第 ${human.eliminatedRound ?? gameState.roundNumber} 轮止步',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: EndfieldColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _RecapKpiTile(
                            label: '总轮次',
                            value: '${gameState.roundNumber} 轮',
                          ),
                          const SizedBox(width: 6),
                          _RecapKpiTile(
                            label: '最高点数',
                            value: bestPoints != null ? '$bestPoints 点' : '—',
                            accentColor: EndfieldColors.yellow,
                            highlightBorder: true,
                          ),
                          const SizedBox(width: 6),
                          _RecapKpiTile(
                            label: '最终牌库',
                            value: '${sortedDeck.length} 张',
                            sublabel: enchantedCount > 0
                                ? '附术 $enchantedCount'
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),

                      // 2b. Core Blessings Row
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: EndfieldColors.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              color: EndfieldColors.dialDark,
                              child: Text(
                                '核心祝福 ${human.blessings.length}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.yellow,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: human.blessings.isEmpty
                                  ? const Text(
                                      '本局未获取祝福',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: EndfieldColors.textMuted,
                                      ),
                                    )
                                  : SizedBox(
                                      height: 26,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: human.blessings.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 6),
                                        itemBuilder: (_, idx) => BlessingBadge(
                                          owned: human.blessings[idx],
                                          compact: true,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // 2c. Final Permanent Deck Preview
                      Container(
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: EndfieldColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  color: EndfieldColors.bgSubtle,
                                  child: Text(
                                    '最终牌库 · ${sortedDeck.length} 张',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                for (final suit in _suitOrder) ...[
                                  Text(
                                    '${suit.symbol}${sortedDeck.where((c) => c.suit == suit).length}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: suit.isRed
                                          ? EndfieldColors.magenta
                                          : EndfieldColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                const Spacer(),
                                if (enchantedCount > 0)
                                  Text(
                                    '附术牌 $enchantedCount 张',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: EndfieldColors.cyanInk,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 52,
                              child: sortedDeck.isEmpty
                                  ? const Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '牌库为空',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: EndfieldColors.textMuted,
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: sortedDeck.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 4),
                                      itemBuilder: (_, idx) =>
                                          PlayingCardWidget(
                                        card: sortedDeck[idx],
                                        width: 38,
                                        height: 52,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Bottom Action Bar
              Container(
                color: EndfieldColors.bgSubtle,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    EndfieldButton(
                      label: '返回主页',
                      icon: Icons.home,
                      backgroundColor: EndfieldColors.dialDark,
                      foregroundColor: Colors.white,
                      compact: true,
                      onPressed: onBackHome,
                    ),
                    const SizedBox(width: 10),
                    EndfieldButton(
                      label: playAgainLabel,
                      icon: Icons.replay,
                      compact: true,
                      onPressed: onPlayAgain,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecapKpiTile extends StatelessWidget {
  const _RecapKpiTile({
    required this.label,
    required this.value,
    this.sublabel,
    this.accentColor,
    this.highlightBorder = false,
  });

  final String label;
  final String value;
  final String? sublabel;
  final Color? accentColor;
  final bool highlightBorder;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 78),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: accentColor != null ? const Color(0xFFFFFCE0) : Colors.white,
        border: Border.all(
          color: highlightBorder ? EndfieldColors.ink : EndfieldColors.border,
          width: highlightBorder ? 1.3 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: EndfieldColors.textSecondary,
            ),
          ),
          const SizedBox(height: 1),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
              if (sublabel != null) ...[
                const SizedBox(width: 4),
                Text(
                  sublabel!,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: EndfieldColors.cyanInk,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
