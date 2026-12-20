import 'package:material_ui/material_ui.dart';

import '../../engine/models/game_state.dart';
import '../theme/endfield_theme.dart';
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

  @override
  Widget build(BuildContext context) {
    final humanWon = gameState.winnerId == 'human';
    final winner = gameState.players.firstWhere(
      (p) => p.id == gameState.winnerId,
      orElse: () => gameState.players.first,
    );

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 16,
                      color: humanWon ? EndfieldColors.yellow : EndfieldColors.magenta,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      humanWon ? 'VICTORY // 最终胜者' : 'ELIMINATED // 对局结束',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: humanWon ? EndfieldColors.yellow : EndfieldColors.magenta,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Text(
                      humanWon ? '恭喜吃鸡！' : '${winner.name} 赢得本局',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '共激战 ${gameState.roundNumber} 轮 · 难度：${gameState.aiDifficulty.label}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: EndfieldColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        EndfieldButton(
                          label: '再来一局',
                          icon: Icons.replay,
                          onPressed: onPlayAgain,
                        ),
                        const SizedBox(width: 14),
                        EndfieldButton(
                          label: '返回主页',
                          icon: Icons.home,
                          backgroundColor: EndfieldColors.dialDark,
                          foregroundColor: Colors.white,
                          onPressed: onBackHome,
                        ),
                      ],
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
