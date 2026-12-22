import 'package:material_ui/material_ui.dart';

import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../theme/endfield_theme.dart';
import 'blessing_badge.dart';
import 'playing_card_widget.dart';

class SettlementOverlay extends StatelessWidget {
  const SettlementOverlay({
    super.key,
    required this.settlement,
    required this.isMatchOver,
    required this.onProceed,
  });

  final RoundSettlementRecord settlement;
  final bool isMatchOver;
  final VoidCallback onProceed;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 350),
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
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Container(width: 5, height: 18, color: EndfieldColors.yellow),
                    const SizedBox(width: 8),
                    Text(
                      '第 ${settlement.roundNumber} 轮决算 // SETTLEMENT',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      '第一名保住萝卜点，其余按轮次扣点',
                      style: TextStyle(
                        fontSize: 11,
                        color: EndfieldColors.dialMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: settlement.results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) =>
                      _ResultRow(result: settlement.results[idx]),
                ),
              ),
              Container(
                color: EndfieldColors.bgSubtle,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    EndfieldButton(
                      label: isMatchOver ? '查看最终战果' : '进入巫术商店',
                      icon: isMatchOver ? Icons.emoji_events : Icons.storefront,
                      onPressed: onProceed,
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
  const _ResultRow({required this.result});
  final PlayerRoundResult result;

  @override
  Widget build(BuildContext context) {
    final isHuman = result.playerId == 'human';
    final isFirst = result.rank == 1 && !result.busted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            width: 28,
            height: 28,
            alignment: Alignment.center,
            color: isFirst
                ? EndfieldColors.yellow
                : (result.busted ? EndfieldColors.magenta : EndfieldColors.dialDark),
            child: Text(
              result.busted ? '爆' : '0${result.rank}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: isFirst ? EndfieldColors.ink : Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 84,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.playerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.ink,
                  ),
                ),
                Text(
                  '上限 ${result.pointLimit}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: EndfieldColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: result.handSnapshot.length,
                separatorBuilder: (_, _) => const SizedBox(width: 3),
                itemBuilder: (_, i) => PlayingCardWidget(
                  card: result.handSnapshot[i],
                  width: 31,
                  height: 44,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 90,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  result.busted ? '爆牌' : '${result.finalPoints} 点',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: result.busted ? EndfieldColors.magenta : EndfieldColors.ink,
                  ),
                ),
                if (!result.busted && result.extraPoints > 0)
                  Text(
                    '${result.basePoints} + 额外${result.extraPoints}',
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: EndfieldColors.emerald,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 116,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  result.hpDelta == 0 ? '♥保住' : '♥${result.hpDelta}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: result.hpDelta == 0
                        ? EndfieldColors.emerald
                        : EndfieldColors.magenta,
                  ),
                ),
                Text(
                  '(${result.hpAfter})',
                  style: const TextStyle(
                    fontSize: 10,
                    color: EndfieldColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '+${result.goldDelta}金',
                  style: const TextStyle(
                    fontSize: 11.5,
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
  });

  final GameState gameState;
  final VoidCallback onPlayAgain;
  final VoidCallback onBackHome;

  static const List<CardSuit> _suitOrder = [
    CardSuit.spade,
    CardSuit.diamond,
    CardSuit.club,
    CardSuit.heart,
  ];

  int? _resolveHumanBestPoints() {
    final human = gameState.humanPlayer;
    if (human.bestRoundPoints != null) return human.bestRoundPoints;
    final last = gameState.lastSettlement;
    if (last != null) {
      for (final r in last.results) {
        if (r.playerId == human.id && !r.busted) {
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
    final human = gameState.humanPlayer;
    final humanWon = gameState.winnerId == human.id;
    final winner = gameState.players.firstWhere(
      (p) => p.id == gameState.winnerId,
      orElse: () => gameState.players.first,
    );
    final bestPoints = _resolveHumanBestPoints();
    final sortedDeck = _sortedDeck(human.permanentDeck);
    final enchantedCount =
        sortedDeck.where((c) => c.enchantment != null).length;

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 352),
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
                      label: '再来一局',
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
