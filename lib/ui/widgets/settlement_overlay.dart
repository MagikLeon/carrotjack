import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/config/game_balance_config.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/rules/points_standings.dart';
import '../theme/endfield_theme.dart';
import 'blessing_badge.dart';
import 'phase_countdown_chip.dart';
import 'playing_card_widget.dart';
import 'wushu_icon.dart';

class SettlementOverlay extends StatelessWidget {
  const SettlementOverlay({
    super.key,
    required this.settlement,
    required this.isMatchOver,
    required this.onProceed,
    this.config = GameBalanceConfig.standard,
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
  final GameBalanceConfig config;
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
    final isCompactH = !isTablet && screen.height < 380;
    final s = isTablet
        ? math.min(screen.width / 860.0, screen.height / 460.0).clamp(1.0, 1.28)
        : 1.0;
    final maxW = isTablet ? (screen.width * 0.80).clamp(740.0, 1020.0) : 740.0;
    final maxH = isTablet ? (screen.height * 0.72).clamp(350.0, 540.0) : 350.0;

    final isPointsFormat = config.isPointsFormat;
    final isFinalDouble = config.isFinalDoubleRound(settlement.roundNumber);
    final effectiveIsMatchOver =
        isMatchOver ||
        (isPointsFormat &&
            settlement.roundNumber >= config.pointsMatchTotalRounds);

    final pointsMultiplier = config.pointsMultiplierForRound(
      settlement.roundNumber,
    );
    final pointsTierText = [
      for (final base in config.pointsByRank)
        (base * pointsMultiplier) > 0 ? '+${base * pointsMultiplier}' : '0',
    ].join(' / ');
    final headerTitle = isPointsFormat
        ? '第 ${settlement.roundNumber} / ${config.pointsMatchTotalRounds} 轮决算 // SETTLEMENT'
        : '第 ${settlement.roundNumber} 轮决算 // SETTLEMENT';
    final headerSubtitle = isPointsFormat
        ? '名次积分 $pointsTierText（爆牌 +0）'
        : '第一名保住萝卜点，其余按轮次扣点';

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: 20 * s,
        vertical: (isCompactH ? 6 : 12) * s,
      ),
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
                  vertical: (isCompactH ? 7 : 10) * s,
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
                      headerTitle,
                      style: TextStyle(
                        fontSize: 14.5 * s,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.6,
                      ),
                    ),
                    if (isFinalDouble) ...[
                      SizedBox(width: 8 * s),
                      Container(
                        key: const ValueKey('settlement_final_double_badge'),
                        padding: EdgeInsets.symmetric(
                          horizontal: 6 * s,
                          vertical: 2 * s,
                        ),
                        decoration: BoxDecoration(
                          color: EndfieldColors.yellow,
                          border: Border.all(
                            color: EndfieldColors.ink,
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            YhDiagonalStripes(
                              width: 10 * s,
                              height: 8 * s,
                              color: EndfieldColors.ink,
                            ),
                            SizedBox(width: 4 * s),
                            Text(
                              '决胜轮 ×2',
                              style: TextStyle(
                                fontSize: 10 * s,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    SizedBox(width: 8 * s),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          headerSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11 * s,
                            color: EndfieldColors.dialMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12 * s,
                    vertical: (isCompactH ? 6 : 8) * s,
                  ),
                  itemCount: settlement.results.length,
                  separatorBuilder: (_, _) =>
                      SizedBox(height: (isCompactH ? 4 : 6) * s),
                  itemBuilder: (_, idx) => _ResultRow(
                    result: settlement.results[idx],
                    isPointsFormat: isPointsFormat,
                    localPlayerId: localPlayerId,
                    compactRow: isCompactH,
                    scale: s,
                  ),
                ),
              ),
              Container(
                color: EndfieldColors.bgSubtle,
                padding: EdgeInsets.symmetric(
                  horizontal: 14 * s,
                  vertical: (isCompactH ? 5 : 8) * s,
                ),
                child: Row(
                  children: [
                    if (phaseDeadline != null)
                      PhaseCountdownChip(
                        deadline: phaseDeadline!,
                        scale: s,
                        suffix: effectiveIsMatchOver ? ' 后查看最终战果' : ' 后自动进入商店',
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
                      label: isLocalEliminated && !effectiveIsMatchOver
                          ? '继续观战'
                          : (hasAcknowledged && !isLocalEliminated
                                ? '等待继续...'
                                : (effectiveIsMatchOver ? '查看最终战果' : '进入巫术商店')),
                      icon: isLocalEliminated && !effectiveIsMatchOver
                          ? Icons.visibility_outlined
                          : (hasAcknowledged && !isLocalEliminated
                                ? Icons.hourglass_top
                                : (effectiveIsMatchOver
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
    this.isPointsFormat = false,
    this.localPlayerId = 'human',
    this.compactRow = false,
    this.scale = 1.0,
  });

  final PlayerRoundResult result;
  final bool isPointsFormat;
  final String localPlayerId;
  final bool compactRow;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final isHuman = result.playerId == localPlayerId;
    final isFirst = result.rank == 1 && !result.busted;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10 * s,
        vertical: (compactRow ? 4 : 6) * s,
      ),
      decoration: BoxDecoration(
        color: isHuman ? const Color(0xFFFFFCE0) : Colors.white,
        border: Border.all(
          color: isFirst || isHuman
              ? EndfieldColors.ink
              : EndfieldColors.border,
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
                : (result.busted
                      ? EndfieldColors.magenta
                      : EndfieldColors.dialDark),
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
                    color: result.busted
                        ? EndfieldColors.magenta
                        : EndfieldColors.ink,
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
          if (isPointsFormat)
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: 126 * s),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      CarrotPointIcon(
                        size: 12.5 * s,
                        color: result.pointsDelta == 0
                            ? EndfieldColors.textMuted
                            : null,
                      ),
                      SizedBox(width: 3 * s),
                      Text(
                        '+${result.pointsDelta}',
                        style: TextStyle(
                          fontSize: 11.5 * s,
                          fontWeight: FontWeight.w900,
                          color: result.pointsDelta > 0
                              ? EndfieldColors.emerald
                              : EndfieldColors.textMuted,
                        ),
                      ),
                      Text(
                        '(${result.pointsAfter})',
                        style: TextStyle(
                          fontSize: 10 * s,
                          fontWeight: FontWeight.w700,
                          color: result.pointsDelta > 0
                              ? EndfieldColors.textSecondary
                              : EndfieldColors.textMuted,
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
                  if (result.bonusPointsDelta > 0) ...[
                    SizedBox(height: 2 * s),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4 * s,
                        vertical: 1 * s,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF7FA),
                        border: Border.all(
                          color: EndfieldColors.cyan.withValues(alpha: 0.7),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        '名次+${result.rankPointsDelta} 祝福+${result.bonusPointsDelta}',
                        style: TextStyle(
                          fontSize: 8.5 * s,
                          fontWeight: FontWeight.w800,
                          color: EndfieldColors.cyanInk,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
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

enum _PointsMatchOverTab { standings, recap }

class MatchOverOverlay extends StatefulWidget {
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

  @override
  State<MatchOverOverlay> createState() => _MatchOverOverlayState();
}

class _MatchOverOverlayState extends State<MatchOverOverlay> {
  static const List<CardSuit> _suitOrder = [
    CardSuit.spade,
    CardSuit.diamond,
    CardSuit.club,
    CardSuit.heart,
  ];

  _PointsMatchOverTab _activeTab = _PointsMatchOverTab.standings;

  int? _resolveLocalBestPoints(PlayerState localPlayer) {
    if (localPlayer.bestRoundPoints != null) return localPlayer.bestRoundPoints;
    final last = widget.gameState.lastSettlement;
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
      final suitCmp = _suitOrder
          .indexOf(a.suit)
          .compareTo(_suitOrder.indexOf(b.suit));
      if (suitCmp != 0) return suitCmp;
      return a.rank.index.compareTo(b.rank.index);
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final gameState = widget.gameState;
    final human = widget.localPlayerId != null
        ? gameState.playerByIdOrFallback(widget.localPlayerId!)
        : gameState.humanPlayer;
    final bestPoints = _resolveLocalBestPoints(human);
    final sortedDeck = _sortedDeck(human.permanentDeck);
    final enchantedCount = sortedDeck
        .where((c) => c.enchantment != null)
        .length;

    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final overMaxW = isTablet
        ? (screen.width * 0.78).clamp(740.0, 980.0)
        : 740.0;
    final overMaxH = isTablet
        ? (screen.height * 0.76).clamp(352.0, 560.0)
        : 352.0;

    if (gameState.config.isPointsFormat) {
      return _buildPointsOverlay(
        gameState: gameState,
        human: human,
        bestPoints: bestPoints,
        sortedDeck: sortedDeck,
        enchantedCount: enchantedCount,
        overMaxW: overMaxW,
        overMaxH: overMaxH,
      );
    }

    return _buildSurvivalOverlay(
      gameState: gameState,
      human: human,
      bestPoints: bestPoints,
      sortedDeck: sortedDeck,
      enchantedCount: enchantedCount,
      overMaxW: overMaxW,
      overMaxH: overMaxH,
    );
  }

  Widget _buildSurvivalOverlay({
    required GameState gameState,
    required PlayerState human,
    required int? bestPoints,
    required List<PlayingCard> sortedDeck,
    required int enchantedCount,
    required double overMaxW,
    required double overMaxH,
  }) {
    final humanWon = gameState.winnerId == human.id;
    final winner = gameState.players.firstWhere(
      (p) => p.id == gameState.winnerId,
      orElse: () => gameState.players.first,
    );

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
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
                      humanWon ? 'VICTORY // 最终战果复盘' : 'ELIMINATED // 本局战果复盘',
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
                                  humanWon ? '恭喜吃鸡！' : '${winner.name} 赢得本局',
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
                      _buildCoreBlessingsCard(human),
                      const SizedBox(height: 8),
                      _buildFinalDeckCard(
                        sortedDeck: sortedDeck,
                        enchantedCount: enchantedCount,
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Bottom Action Bar
              _buildBottomActionBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPointsOverlay({
    required GameState gameState,
    required PlayerState human,
    required int? bestPoints,
    required List<PlayingCard> sortedDeck,
    required int enchantedCount,
    required double overMaxW,
    required double overMaxH,
  }) {
    final standings = PointsStandingsCalculator.rankFinalStandings(gameState);
    final winners = standings.where((e) => e.isWinner).toList();
    final isTiedChampion = winners.length > 1;
    final localEntry = standings.firstWhere(
      (e) => e.player.id == human.id,
      orElse: () => standings.first,
    );
    final localWon = localEntry.isWinner;
    final winnerNames = winners.map((e) => e.player.name).join(' · ');

    final String headlineText;
    final String summarySubtext;
    if (isTiedChampion) {
      headlineText = localWon ? '并列夺冠！' : '并列冠军：$winnerNames';
      summarySubtext = localWon
          ? '并列冠军：$winnerNames'
          : '共 ${winners.length} 位玩家并列第 1 · 我的排名 #${localEntry.rank}';
    } else {
      final soleWinnerName = winners.isNotEmpty
          ? winners.first.player.name
          : human.name;
      headlineText = localWon ? '恭喜夺冠！' : '$soleWinnerName 赢得积分赛';
      summarySubtext = localWon
          ? '${human.name} 赢得 ${gameState.config.pointsMatchTotalRounds} 轮积分赛总冠军'
          : '我的排名 #${localEntry.rank} · 总积分 ${human.carrotPoints} 分';
    }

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
              // 1. Dark Instrument Header Bar with Compact Dual Tabs
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 5,
                      height: 16,
                      color: localWon
                          ? EndfieldColors.yellow
                          : EndfieldColors.cyan,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      localWon ? 'VICTORY // 积分赛终局战绩' : 'FINAL // 积分赛终局战绩',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: localWon ? EndfieldColors.yellow : Colors.white,
                      ),
                    ),
                    const SizedBox(width: 14),
                    _PointsTabSwitcher(
                      activeTab: _activeTab,
                      onChanged: (tab) => setState(() => _activeTab = tab),
                    ),
                    const Spacer(),
                    Text(
                      '${gameState.config.pointsMatchTotalRounds} 轮 · ${gameState.aiDifficulty.label}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: EndfieldColors.dialMuted,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Active Tab Body
              Expanded(
                child: _activeTab == _PointsMatchOverTab.standings
                    ? _buildPointsStandingsBody(
                        standings: standings,
                        localPlayerId: human.id,
                        headlineText: headlineText,
                        summarySubtext: summarySubtext,
                        championScore: winners.isNotEmpty
                            ? winners.first.player.carrotPoints
                            : 0,
                        isTiedChampion: isTiedChampion,
                      )
                    : _buildPointsRecapBody(
                        gameState: gameState,
                        human: human,
                        localEntry: localEntry,
                        bestPoints: bestPoints,
                        sortedDeck: sortedDeck,
                        enchantedCount: enchantedCount,
                      ),
              ),

              // 3. Bottom Action Bar
              _buildBottomActionBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPointsStandingsBody({
    required List<PointsStandingEntry> standings,
    required String localPlayerId,
    required String headlineText,
    required String summarySubtext,
    required int championScore,
    required bool isTiedChampion,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Compact Champion Summary Strip
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      headlineText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.ink,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summarySubtext,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: EndfieldColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: EndfieldColors.yellow,
                      border: Border.all(color: EndfieldColors.ink, width: 1.1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CarrotPointIcon(
                          size: 12,
                          color: EndfieldColors.ink,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isTiedChampion
                              ? '并列榜首 $championScore 分'
                              : '冠军总分 $championScore 分',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    '破平：总积分 › 胜场 › 单轮最高 › 末轮分',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      color: EndfieldColors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 7),

          // 4-Player 6-Column Complete Standings Table (fits 800x360 with zero scroll)
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: EndfieldColors.ink, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Table Header Row
                  Container(
                    height: 26,
                    color: EndfieldColors.dialDark,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: const Row(
                      children: [
                        Expanded(
                          flex: 12,
                          child: Text(
                            '排名',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 28,
                          child: Text(
                            '玩家',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 15,
                          child: Text(
                            '总积分',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 11,
                          child: Text(
                            '胜场',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 19,
                          child: Text(
                            '单轮最高',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 15,
                          child: Text(
                            '爆牌',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4 Seat Rows
                  for (int i = 0; i < standings.length; i++)
                    Expanded(
                      child: _PointsStandingRow(
                        entry: standings[i],
                        isLocal: standings[i].player.id == localPlayerId,
                        showTopDivider: i > 0,
                        isAlternate: i.isOdd,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPointsRecapBody({
    required GameState gameState,
    required PlayerState human,
    required PointsStandingEntry localEntry,
    required int? bestPoints,
    required List<PlayingCard> sortedDeck,
    required int enchantedCount,
  }) {
    final rankSublabel = localEntry.isTiedWinner
        ? '并列冠'
        : (localEntry.isWinner ? '冠军' : null);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '我的复盘 · ${human.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.ink,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '共 ${gameState.config.pointsMatchTotalRounds} 轮 · 胜场 ${human.roundWinCount} · 爆牌 ${human.bustCount} 次',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: EndfieldColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _RecapKpiTile(
                label: '总积分',
                value: '${human.carrotPoints} 分',
                leadingIcon: const CarrotPointIcon(size: 12),
                accentColor: EndfieldColors.yellow,
                highlightBorder: true,
                minWidth: 72,
              ),
              const SizedBox(width: 5),
              _RecapKpiTile(
                label: '排名',
                value: '#${localEntry.rank}',
                sublabel: rankSublabel,
                minWidth: 64,
              ),
              const SizedBox(width: 5),
              _RecapKpiTile(
                label: '最高单轮',
                value: bestPoints != null ? '$bestPoints 点' : '—',
                sublabel: localEntry.isTopSingleRound ? '最高' : null,
                minWidth: 72,
              ),
              const SizedBox(width: 5),
              _RecapKpiTile(
                label: '最终牌库',
                value: '${sortedDeck.length} 张',
                sublabel: enchantedCount > 0 ? '附术 $enchantedCount' : null,
                minWidth: 72,
              ),
            ],
          ),
          const SizedBox(height: 9),
          _buildCoreBlessingsCard(human),
          const SizedBox(height: 8),
          _buildFinalDeckCard(
            sortedDeck: sortedDeck,
            enchantedCount: enchantedCount,
          ),
        ],
      ),
    );
  }

  Widget _buildCoreBlessingsCard(PlayerState human) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: EndfieldColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, idx) => BlessingBadge(
                        owned: human.blessings[idx],
                        compact: true,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinalDeckCard({
    required List<PlayingCard> sortedDeck,
    required int enchantedCount,
  }) {
    return Container(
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
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                    separatorBuilder: (_, _) => const SizedBox(width: 4),
                    itemBuilder: (_, idx) => PlayingCardWidget(
                      card: sortedDeck[idx],
                      width: 38,
                      height: 52,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionBar() {
    return Container(
      color: EndfieldColors.bgSubtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          EndfieldButton(
            label: '返回主页',
            icon: Icons.home,
            backgroundColor: EndfieldColors.dialDark,
            foregroundColor: Colors.white,
            compact: true,
            onPressed: widget.onBackHome,
          ),
          const SizedBox(width: 10),
          EndfieldButton(
            label: widget.playAgainLabel,
            icon: Icons.replay,
            compact: true,
            onPressed: widget.onPlayAgain,
          ),
        ],
      ),
    );
  }
}

class _PointsTabSwitcher extends StatelessWidget {
  const _PointsTabSwitcher({required this.activeTab, required this.onChanged});

  final _PointsMatchOverTab activeTab;
  final ValueChanged<_PointsMatchOverTab> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: EndfieldColors.dialSurface,
        border: Border.all(color: EndfieldColors.dialRule, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tabItem(
            key: const ValueKey('match_over_tab_standings'),
            label: '总榜战绩',
            selected: activeTab == _PointsMatchOverTab.standings,
            onTap: () => onChanged(_PointsMatchOverTab.standings),
          ),
          _tabItem(
            key: const ValueKey('match_over_tab_recap'),
            label: '我的复盘',
            selected: activeTab == _PointsMatchOverTab.recap,
            onTap: () => onChanged(_PointsMatchOverTab.recap),
          ),
        ],
      ),
    );
  }

  Widget _tabItem({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        color: selected ? EndfieldColors.yellow : Colors.transparent,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: selected ? EndfieldColors.ink : EndfieldColors.dialMuted,
          ),
        ),
      ),
    );
  }
}

class _PointsStandingRow extends StatelessWidget {
  const _PointsStandingRow({
    required this.entry,
    required this.isLocal,
    required this.showTopDivider,
    required this.isAlternate,
  });

  final PointsStandingEntry entry;
  final bool isLocal;
  final bool showTopDivider;
  final bool isAlternate;

  @override
  Widget build(BuildContext context) {
    final p = entry.player;
    final rowBg = isLocal
        ? const Color(0xFFFFFCE0)
        : (isAlternate ? const Color(0xFFF7F8FA) : Colors.white);

    return Container(
      key: ValueKey('standing_row_${p.id}'),
      decoration: BoxDecoration(
        color: rowBg,
        border: showTopDivider
            ? const Border(
                top: BorderSide(color: EndfieldColors.border, width: 1.0),
              )
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            color: isLocal
                ? EndfieldColors.ink
                : (entry.isWinner ? EndfieldColors.yellow : Colors.transparent),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 0, 10, 0),
              child: Row(
                children: [
                  // 1. 排名
                  Expanded(
                    flex: 12,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 28,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: entry.isWinner
                                ? EndfieldColors.yellow
                                : EndfieldColors.dialDark,
                            border: entry.isWinner
                                ? Border.all(
                                    color: EndfieldColors.ink,
                                    width: 1.0,
                                  )
                                : null,
                          ),
                          child: Text(
                            '#${entry.rank}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: entry.isWinner
                                  ? EndfieldColors.ink
                                  : Colors.white,
                            ),
                          ),
                        ),
                        if (entry.isTiedWinner) ...[
                          const SizedBox(width: 4),
                          const Text(
                            '并列',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // 2. 玩家
                  Expanded(
                    flex: 28,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isLocal || entry.isWinner
                                  ? FontWeight.w900
                                  : FontWeight.w800,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                        if (isLocal) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            color: EndfieldColors.ink,
                            child: const Text(
                              '我',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.yellow,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // 3. 总积分
                  Expanded(
                    flex: 15,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const CarrotPointIcon(size: 12.5),
                        const SizedBox(width: 4),
                        Text(
                          '${p.carrotPoints}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4. 胜场
                  Expanded(
                    flex: 11,
                    child: Text(
                      '${p.roundWinCount} 胜',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: p.roundWinCount > 0
                            ? EndfieldColors.ink
                            : EndfieldColors.textMuted,
                      ),
                    ),
                  ),

                  // 5. 单轮最高 (+ 全场最高微标)
                  Expanded(
                    flex: 19,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          p.bestRoundPoints != null
                              ? '${p.bestRoundPoints} 点'
                              : '—',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: entry.isTopSingleRound
                                ? FontWeight.w900
                                : FontWeight.w800,
                            color: entry.isTopSingleRound
                                ? EndfieldColors.ink
                                : EndfieldColors.textSecondary,
                          ),
                        ),
                        if (entry.isTopSingleRound) ...[
                          const SizedBox(width: 4),
                          Container(
                            key: ValueKey('standing_top_single_${p.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: EndfieldColors.yellow,
                              border: Border.all(
                                color: EndfieldColors.ink,
                                width: 0.9,
                              ),
                            ),
                            child: const Text(
                              '最高',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // 6. 爆牌 (+ 翠绿零爆微标)
                  Expanded(
                    flex: 15,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '${p.bustCount} 次',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: entry.isZeroBust
                                ? FontWeight.w900
                                : FontWeight.w800,
                            color: entry.isZeroBust
                                ? EndfieldColors.emerald
                                : (p.bustCount >= 3
                                      ? EndfieldColors.magenta
                                      : EndfieldColors.textSecondary),
                          ),
                        ),
                        if (entry.isZeroBust) ...[
                          const SizedBox(width: 4),
                          Container(
                            key: ValueKey('standing_zero_bust_${p.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: EndfieldColors.emerald,
                              border: Border.all(
                                color: const Color(0xFF0E6F44),
                                width: 0.8,
                              ),
                            ),
                            child: const Text(
                              '零爆',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecapKpiTile extends StatelessWidget {
  const _RecapKpiTile({
    required this.label,
    required this.value,
    this.sublabel,
    this.leadingIcon,
    this.accentColor,
    this.highlightBorder = false,
    this.minWidth = 78,
  });

  final String label;
  final String value;
  final String? sublabel;
  final Widget? leadingIcon;
  final Color? accentColor;
  final bool highlightBorder;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leadingIcon != null) ...[
                leadingIcon!,
                const SizedBox(width: 3),
              ],
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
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
