import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/shop_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../engine/rules/score_calculator.dart';
import '../../state/animation_timings.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import '../widgets/interaction_overlay.dart';
import '../widgets/player_info_dialog.dart';
import '../widgets/settlement_overlay.dart';
import '../widgets/tabletop_board.dart';
import '../widgets/wushu_icon.dart';
import 'codex_screen.dart';
import 'rules_settings_screen.dart';

class MatchScreen extends ConsumerWidget {
  const MatchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(matchControllerProvider);
    final controller = ref.read(matchControllerProvider.notifier);

    if (state == null) {
      return const Scaffold(
        body: Center(child: Text('对局未启动')),
      );
    }

    final human = state.humanPlayer;
    final animationSpeed = ref.watch(appSettingsProvider).animationSpeed;
    final roundDmg = state.config.damageForRound(state.roundNumber);
    final canAct = state.phase == GamePhase.stepDecision &&
        state.activePlaybackEvent == null &&
        human.isAlive &&
        !human.stood &&
        !human.busted &&
        human.stepDecision == StepDecision.none &&
        !human.hasPendingInteraction;

    final rawBust = ScoreCalculator.calculateRawBustProbability(
      hand: human.hand,
      drawPile: human.drawPile,
      pointLimit: human.pointLimit(state.config.defaultPointLimit),
      pointAdjustment: human.roundPointAdjustment,
    );

    final phaseStatusText = switch (state.activePlaybackEvent?.timing) {
      TriggerTiming.roundStart => '轮次祝福触发中...',
      TriggerTiming.bustPrevention => '爆牌挽救触发！',
      _ => switch (state.phase) {
          GamePhase.stepDecision => human.stepDecision != StepDecision.none
              ? '等待对手决策...'
              : (human.stood || human.busted ? '等待对手完成本轮...' : '决策阶段'),
          GamePhase.resolvingStep =>
            state.stepNumber == 1 ? '首轮自动发牌中...' : '顺时针发牌中...',
          GamePhase.settlingEffects => '祝福结算阶段...',
          GamePhase.roundSettlement => '本轮决算中...',
          GamePhase.shop => '巫术商店营业中',
          GamePhase.matchOver => '对局结束',
        },
    };

    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: Stack(
            children: [
              // Main 2-Zone Layout: Top Slim Telemetry Bar + [Left Full Tabletop | Right Control Rail]
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                child: Column(
                  children: [
                    // 1. Slim Top Bar
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _confirmQuit(context, controller),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: EndfieldColors.dialDark,
                              border: Border.all(color: EndfieldColors.ink),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.logout, size: 11, color: Colors.white),
                                SizedBox(width: 4),
                                Text(
                                  '离场',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: EndfieldColors.borderBright),
                          ),
                          child: Text(
                            '${state.roundNumber}轮  第${state.stepNumber}回合',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: EndfieldColors.magenta),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.warning_amber_rounded,
                                size: 11,
                                color: EndfieldColors.magenta,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '本轮失败惩罚 -$roundDmg',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: EndfieldColors.yellow,
                            border: Border.all(color: EndfieldColors.ink),
                          ),
                          child: Text(
                            phaseStatusText,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                        const Spacer(),
                        ChamferPanel(
                          cut: 6,
                          color: EndfieldColors.dialDark,
                          borderColor: EndfieldColors.ink,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.monetization_on,
                                size: 12,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                '金块',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 10,
                                margin: const EdgeInsets.symmetric(horizontal: 5),
                                color: const Color(0x55FFFFFF),
                              ),
                              Text(
                                '${human.gold}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.yellow,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        _toolHudBtn(
                          icon: ref.watch(appSettingsProvider).sfxEnabled
                              ? Icons.volume_up_outlined
                              : Icons.volume_off_outlined,
                          tooltip: ref.watch(appSettingsProvider).sfxEnabled
                              ? '静音'
                              : '开启音效',
                          onTap: () {
                            final current = ref.read(appSettingsProvider).sfxEnabled;
                            ref.read(appSettingsProvider.notifier).setSfx(!current);
                          },
                        ),
                        const SizedBox(width: 4),
                        _toolHudBtn(
                          icon: Icons.badge_outlined,
                          tooltip: '玩家信息',
                          onTap: () => showPlayerInfoDialog(
                            context,
                            player: human,
                            gameState: state,
                            initialTab: PlayerInfoTab.blessings,
                          ),
                        ),
                        const SizedBox(width: 4),
                        _toolHudBtn(
                          icon: Icons.menu_book,
                          tooltip: '图鉴',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CodexScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        _toolHudBtn(
                          icon: Icons.receipt_long,
                          tooltip: '日志',
                          onTap: () => _showBattleLog(context, state.battleLog),
                        ),
                        const SizedBox(width: 4),
                        _toolHudBtn(
                          icon: Icons.help_outline,
                          tooltip: '规则',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const RulesSettingsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),

                    // 2. Main Split Content: Left Full Tabletop + Right Roster & Action Rail
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // LEFT: Full-bleed 4-Sided Tabletop (zero overlap!)
                          Expanded(
                            child: TabletopBoard(
                              gameState: state,
                              animationSpeed: animationSpeed,
                            ),
                          ),
                          const SizedBox(width: 8),

                          // RIGHT: Dedicated Tactical Control Column (Roster + Toast + Bust% + HIT + STAND)
                          SizedBox(
                            width: 176,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Upper-Right: All 4 Players Roster (tap any row -> PlayerInfoDialog!)
                                _PlayerRosterPanel(gameState: state),
                                const SizedBox(height: 6),

                                // Middle-Right: Separated YHMX Trigger Telemetry Card (Name/Source header + separated Effect rows)
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: SingleChildScrollView(
                                      child: _buildRightRailFeed(
                                        state: state,
                                        human: human,
                                        animationSpeed: animationSpeed,
                                      ),
                                    ),
                                  ),
                                ),

                                // Lower-Right: Bust Probability -> HIT -> STAND
                                if (state.phase != GamePhase.shop &&
                                    state.phase != GamePhase.matchOver &&
                                    human.isAlive) ...[
                                  if (canAct) ...[
                                    _BustProbabilityBanner(
                                      percent: rawBust.percent,
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  EndfieldButton(
                                    label: '抽牌  HIT',
                                    icon: Icons.style,
                                    backgroundColor: EndfieldColors.yellow,
                                    foregroundColor: EndfieldColors.ink,
                                    borderColor: EndfieldColors.ink,
                                    onPressed: canAct ? controller.draw : null,
                                  ),
                                  const SizedBox(height: 7),
                                  EndfieldButton(
                                    label: '停牌 STAND',
                                    icon: Icons.pan_tool_alt,
                                    backgroundColor: EndfieldColors.dialDark,
                                    foregroundColor: Colors.white,
                                    borderColor: EndfieldColors.ink,
                                    onPressed: canAct ? controller.stand : null,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Witch Shop Overlay Panel
              if (state.phase == GamePhase.shop && human.isAlive)
                Positioned.fill(
                  child: Container(
                    color: const Color(0xC410181F),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.fromLTRB(20, 42, 20, 14),
                    child: _WitchShopOverlay(
                      state: state,
                      human: human,
                      controller: controller,
                      onOpenBlessings: () => showPlayerInfoDialog(
                        context,
                        player: human,
                        gameState: state,
                        initialTab: PlayerInfoTab.blessings,
                      ),
                      onOpenDeck: () => showPlayerInfoDialog(
                        context,
                        player: human,
                        gameState: state,
                        initialTab: PlayerInfoTab.deck,
                      ),
                    ),
                  ),
                ),

              // 4. Interactive Modals (for 回溯, wait until the drawn card finishes flying onto the tabletop)
              if (human.hasPendingInteraction &&
                  !(human.currentInteraction!.kind ==
                          PendingInteractionKind.retrospectDiscard &&
                      state.activePlaybackEvent != null))
                Positioned.fill(
                  child: InteractionOverlay(
                    interaction: human.currentInteraction!,
                    player: human,
                    gameState: state,
                    controller: controller,
                  ),
                ),

              // 5. Round Settlement Modal
              if (state.phase == GamePhase.roundSettlement &&
                  state.lastSettlement != null)
                Positioned.fill(
                  child: SettlementOverlay(
                    settlement: state.lastSettlement!,
                    isMatchOver: state.winnerId != null,
                    onProceed: controller.proceedFromSettlement,
                  ),
                ),

              // 6. Match Over Modal
              if (state.phase == GamePhase.matchOver)
                Positioned.fill(
                  child: MatchOverOverlay(
                    gameState: state,
                    onPlayAgain: () => controller.startNewMatch(),
                    onBackHome: () {
                      controller.quitMatch();
                      Navigator.of(context).pop();
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolHudBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: ChamferPanel(
          cut: 5,
          color: Colors.white,
          borderColor: EndfieldColors.borderBright,
          child: SizedBox(
            width: 26,
            height: 26,
            child: Icon(icon, size: 14, color: EndfieldColors.ink),
          ),
        ),
      ),
    );
  }

  void _showBattleLog(BuildContext context, List<String> logs) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xC410181F),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 320),
          child: Container(
            color: EndfieldColors.bgPanelLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: EndfieldColors.dialDark,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      const Text(
                        '战局日志 // TELEMETRY LOG',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(),
                        child: const Icon(Icons.close, size: 18, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    reverse: true,
                    itemCount: logs.length,
                    itemBuilder: (_, idx) {
                      final entry = logs[logs.length - 1 - idx];
                      final isHeader =
                          entry.startsWith('===') || entry.startsWith('---');
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Container(
                          color: isHeader
                              ? EndfieldColors.yellow.withValues(alpha: 0.45)
                              : Colors.transparent,
                          padding: isHeader
                              ? const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                )
                              : EdgeInsets.zero,
                          child: Text(
                            entry,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  isHeader ? FontWeight.w900 : FontWeight.w500,
                              color: isHeader
                                  ? EndfieldColors.ink
                                  : EndfieldColors.textBody,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmQuit(BuildContext context, MatchController controller) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xC410181F),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Container(
            color: EndfieldColors.bgPanelLight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: EndfieldColors.dialDark,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: const Text(
                    '离场并退出当前对局？',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '当前牌桌进度将不会保存。',
                        style: TextStyle(
                          fontSize: 12,
                          color: EndfieldColors.textBody,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          EndfieldButton(
                            label: '继续对局',
                            compact: true,
                            backgroundColor: Colors.white,
                            foregroundColor: EndfieldColors.ink,
                            borderColor: EndfieldColors.borderBright,
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                          const SizedBox(width: 8),
                          EndfieldButton(
                            label: '确认离场',
                            compact: true,
                            backgroundColor: EndfieldColors.magenta,
                            foregroundColor: Colors.white,
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              controller.quitMatch();
                              Navigator.of(context).pop();
                            },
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
      ),
    );
  }
}

/// Upper-Right All-4-Players Roster List (matches tabletop station codes 00/01/02/03).
/// Tapping any player row immediately opens their unified PlayerInfoDialog!
class _PlayerRosterPanel extends StatelessWidget {
  const _PlayerRosterPanel({required this.gameState});
  final GameState gameState;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: EndfieldColors.ink, width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: EndfieldColors.dialDark,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: const Row(
              children: [
                YhDiagonalStripes(
                  width: 14,
                  height: 8,
                  color: EndfieldColors.yellow,
                ),
                SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '牌桌成员 // ROSTER',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < gameState.players.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1),
            _RosterRow(
              player: gameState.players[i],
              gameState: gameState,
              stationCode: TabletopBoard.stationMeta[i].$1,
              stationColor: TabletopBoard.stationMeta[i].$2,
              isStarter: gameState.startingPlayerIndex == i,
              onTap: () => showPlayerInfoDialog(
                context,
                player: gameState.players[i],
                gameState: gameState,
                initialTab: PlayerInfoTab.blessings,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RosterRow extends StatelessWidget {
  const _RosterRow({
    required this.player,
    required this.gameState,
    required this.stationCode,
    required this.stationColor,
    required this.isStarter,
    required this.onTap,
  });

  final PlayerState player;
  final GameState gameState;
  final String stationCode;
  final Color stationColor;
  final bool isStarter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isHuman = player.seatType == SeatType.human;
    final status = resolveSeatStatus(player, gameState);
    final statusStyle = seatStatusStyle(status);
    final (Color rosterTint, Color rosterFg) = switch (status) {
      SeatStatusKind.bust => (EndfieldColors.magenta, EndfieldColors.magenta),
      SeatStatusKind.stand => (EndfieldColors.ink, EndfieldColors.ink),
      SeatStatusKind.draw => (EndfieldColors.yellowDark, EndfieldColors.ink),
      SeatStatusKind.decided => (
          EndfieldColors.emerald,
          EndfieldColors.emerald,
        ),
      SeatStatusKind.eliminated => (
          const Color(0xFF232930),
          const Color(0xFF232930),
        ),
      SeatStatusKind.none => (
          EndfieldColors.textSecondary,
          EndfieldColors.textSecondary,
        ),
    };

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: player.isAlive ? 1.0 : 0.45,
        child: Container(
          color: isHuman ? const Color(0xFFFFFDE6) : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: Row(
            children: [
              // Station Code (00/01/02/03)
              Container(
                width: 20,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: player.isAlive ? stationColor : EndfieldColors.bgSubtle,
                  border: Border.all(color: EndfieldColors.ink, width: 0.8),
                ),
                child: Text(
                  stationCode,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              // Name & Stats
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            player.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (isStarter)
                          const Icon(
                            Icons.flag,
                            size: 10,
                            color: EndfieldColors.ink,
                          ),
                      ],
                    ),
                    const SizedBox(height: 1.5),
                    Row(
                      children: [
                        Text(
                          '♥${player.hp}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.magenta,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '金${player.gold}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: EndfieldColors.gold,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '祝${player.blessings.length}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: EndfieldColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              // Compact live status chip (16% tinted borderless, hue-aligned with tabletop)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4.5,
                  vertical: 1.5,
                ),
                color: rosterTint.withValues(alpha: 0.16),
                child: Text(
                  statusStyle.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: rosterFg,
                    height: 1.05,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bust probability telemetry badge directly above the HIT button.
class _BustProbabilityBanner extends StatelessWidget {
  const _BustProbabilityBanner({required this.percent});
  final int percent;

  @override
  Widget build(BuildContext context) {
    final highRisk = percent >= 50;
    final bg = highRisk ? EndfieldColors.dialDark : Colors.white;
    final border = highRisk ? EndfieldColors.magenta : EndfieldColors.ink;
    final accent = highRisk ? EndfieldColors.magenta : EndfieldColors.yellow;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border, width: 1.3),
      ),
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            color: accent,
            alignment: Alignment.center,
            child: Icon(
              Icons.warning_amber_rounded,
              size: 12,
              color: highRisk ? Colors.white : EndfieldColors.ink,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '爆牌概率',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: highRisk ? Colors.white : EndfieldColors.ink,
                    height: 1.05,
                  ),
                ),
                Text(
                  '不含祝福影响',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    color: highRisk
                        ? EndfieldColors.dialMuted
                        : EndfieldColors.textMuted,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '$percent%',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: highRisk ? EndfieldColors.magenta : EndfieldColors.ink,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _WitchShopOverlay extends StatelessWidget {
  const _WitchShopOverlay({
    required this.state,
    required this.human,
    required this.controller,
    required this.onOpenBlessings,
    required this.onOpenDeck,
  });

  final GameState state;
  final PlayerState human;
  final MatchController controller;
  final VoidCallback onOpenBlessings;
  final VoidCallback onOpenDeck;

  @override
  Widget build(BuildContext context) {
    final shop = human.shopState;
    if (shop == null) return const SizedBox.shrink();

    final refreshCost = state.config.refreshCostForCount(shop.refreshesDone);
    final normalBlessings = human.blessings
        .where((b) => !BlessingCatalog.byId(b.id).isSlotlessExtra)
        .toList(growable: false);
    final extraBlessings = human.blessings
        .where((b) => BlessingCatalog.byId(b.id).isSlotlessExtra)
        .toList(growable: false);
    final normalFull = normalBlessings.length >= state.config.maxNormalBlessings;
    final lockedCount =
        shop.slots.where((s) => s.locked && !s.purchased).length;
    final permanentLimit = state.config.defaultPointLimit + human.permanentLimitBonus;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860, maxHeight: 350),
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.storefront, size: 15, color: EndfieldColors.yellow),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          const Text(
                            '巫术商店 // SHOP',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          if (shop.blessingDiscountActive) ...[
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              color: EndfieldColors.yellow,
                              child: const Text(
                                '首购折扣生效：全部祝福特价（买 1 个后恢复原价）',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    color: const Color(0xFF282F37),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.monetization_on,
                          size: 13,
                          color: EndfieldColors.yellow,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${human.gold} 金块',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.yellow,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (lockedCount > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0x33F9D616),
                        border: Border.all(
                          color: EndfieldColors.yellow,
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.lock,
                            size: 11,
                            color: EndfieldColors.yellow,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '已锁 $lockedCount',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.yellow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  EndfieldButton(
                    label: refreshCost == 0 ? '刷新（免费）' : '刷新（$refreshCost金）',
                    icon: Icons.refresh,
                    compact: true,
                    backgroundColor: Colors.white,
                    foregroundColor: EndfieldColors.ink,
                    onPressed:
                        human.gold >= refreshCost && !human.hasPendingInteraction
                            ? controller.refreshShop
                            : null,
                  ),
                  const SizedBox(width: 8),
                  EndfieldButton(
                    label: '下一轮',
                    icon: Icons.play_arrow,
                    compact: true,
                    onPressed: !human.hasPendingInteraction
                        ? controller.shopReady
                        : null,
                  ),
                ],
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
                child: Row(
                  children: [
                    for (int i = 0; i < shop.slots.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: shop.slots[i].kind == ShopItemKind.blessing
                            ? _BlessingShopCard(
                                slot: shop.slots[i],
                                discountActive: shop.blessingDiscountActive,
                                normalDiscountPrice:
                                    state.config.normalBlessingDiscountPrice,
                                extraDiscountPrice:
                                    state.config.extraBlessingDiscountPrice,
                                playerGold: human.gold,
                                normalBlessingsFull: normalFull,
                                onBuy: () => controller.buyShopSlot(i),
                                onToggleLock: () =>
                                    controller.toggleShopSlotLock(i),
                              )
                            : _PackShopCard(
                                slot: shop.slots[i],
                                playerGold: human.gold,
                                onBuy: () => controller.buyShopSlot(i),
                                onToggleLock: () =>
                                    controller.toggleShopSlotLock(i),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // YHMX Industrial Build Status Bar (Limit/Extra, Carrot HP pips, 4+Extra Blessing Slots, Mini Deck)
            Container(
              decoration: const BoxDecoration(
                color: EndfieldColors.bgSubtle,
                border: Border(
                  top: BorderSide(color: EndfieldColors.borderBright),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  // 1. Permanent Limit & Extra Points
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: EndfieldColors.dialDark,
                      border: Border.all(color: EndfieldColors.ink),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.vertical_align_top,
                              size: 10,
                              color: EndfieldColors.cyan,
                            ),
                            const SizedBox(width: 3),
                            const Text(
                              '上限',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: EndfieldColors.dialMuted,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$permanentLimit',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 1),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_circle_outline,
                              size: 10,
                              color: EndfieldColors.yellow,
                            ),
                            const SizedBox(width: 3),
                            const Text(
                              '额外',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: EndfieldColors.dialMuted,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '+${human.permanentExtraPoints}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.yellow,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),

                  // 2. Carrot HP Pips
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            '萝卜点',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: EndfieldColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${human.hp}/${state.config.maxHp}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < state.config.maxHp; i++) ...[
                            if (i > 0) const SizedBox(width: 2),
                            Container(
                              width: 7,
                              height: 9,
                              decoration: BoxDecoration(
                                color: i < human.hp
                                    ? const Color(0xFFFF6D3B)
                                    : const Color(0xFFD5D9DC),
                                border: Border.all(
                                  color: i < human.hp
                                      ? EndfieldColors.ink
                                      : const Color(0xFFB4BCC3),
                                  width: 0.7,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Container(width: 1, height: 30, color: EndfieldColors.borderBright),
                  const SizedBox(width: 12),

                  // 3. 4 Concrete Normal Blessing Slots + Slotless Extra Blessings
                  Expanded(
                    child: GestureDetector(
                      onTap: onOpenBlessings,
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '巫术祝福',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                              Text(
                                '${normalBlessings.length}/${state.config.maxNormalBlessings}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (int i = 0;
                                      i < state.config.maxNormalBlessings;
                                      i++) ...[
                                    if (i > 0) const SizedBox(width: 5),
                                    _ShopBlessingSlotBox(
                                      owned: i < normalBlessings.length
                                          ? normalBlessings[i]
                                          : null,
                                    ),
                                  ],
                                  if (extraBlessings.isNotEmpty) ...[
                                    const SizedBox(width: 7),
                                    Container(
                                      width: 1,
                                      height: 22,
                                      color: EndfieldColors.yellow,
                                    ),
                                    for (final ex in extraBlessings) ...[
                                      const SizedBox(width: 5),
                                      _ShopBlessingSlotBox(
                                        owned: ex,
                                        isExtra: true,
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // 4. Mini Deck Thumbnail Button
                  GestureDetector(
                    onTap: onOpenDeck,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: EndfieldColors.ink),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 18,
                            height: 25,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(2.0),
                              border: Border.all(
                                color: EndfieldColors.ink,
                                width: 0.9,
                              ),
                            ),
                            child: Image.asset(
                              'assets/cards/normal_back.jpg',
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '牌库',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                              Text(
                                '${human.permanentDeck.length} 张',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShopLockToggle extends StatelessWidget {
  const _ShopLockToggle({
    required this.locked,
    required this.onTap,
  });

  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
        decoration: BoxDecoration(
          color: locked ? EndfieldColors.yellow : const Color(0xF2FFFFFF),
          border: Border.all(
            color: locked ? EndfieldColors.ink : EndfieldColors.borderBright,
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked ? Icons.lock : Icons.lock_open,
              size: 9.5,
              color: EndfieldColors.ink,
            ),
            const SizedBox(width: 2),
            Text(
              locked ? '已锁' : '锁定',
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShopBlessingSlotBox extends StatelessWidget {
  const _ShopBlessingSlotBox({
    this.owned,
    this.isExtra = false,
  });

  final OwnedBlessing? owned;
  final bool isExtra;

  @override
  Widget build(BuildContext context) {
    final item = owned;
    if (item == null) {
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: const Color(0xFFE7EAED),
          border: Border.all(
            color: const Color(0xFFB5BDC5),
            width: 1.0,
          ),
        ),
        child: const Center(
          child: Icon(
            Icons.add,
            size: 11,
            color: Color(0xFF9AA3AD),
          ),
        ),
      );
    }

    final def = BlessingCatalog.byId(item.id);
    return Tooltip(
      message: '${def.name}：${def.description}',
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isExtra ? EndfieldColors.dialDark : Colors.white,
          border: Border.all(
            color: isExtra ? EndfieldColors.yellow : EndfieldColors.ink,
            width: isExtra ? 1.5 : 1.0,
          ),
        ),
        child: BlessingIconWidget(
          id: def.id,
          size: 22,
          accentColor: EndfieldColors.archetypeColor(def.archetype),
          isExtra: isExtra,
        ),
      ),
    );
  }
}

class _BlessingShopCard extends StatelessWidget {
  const _BlessingShopCard({
    required this.slot,
    required this.discountActive,
    required this.normalDiscountPrice,
    required this.extraDiscountPrice,
    required this.playerGold,
    required this.normalBlessingsFull,
    required this.onBuy,
    required this.onToggleLock,
  });

  final ShopSlot slot;
  final bool discountActive;
  final int normalDiscountPrice;
  final int extraDiscountPrice;
  final int playerGold;
  final bool normalBlessingsFull;
  final VoidCallback onBuy;
  final VoidCallback onToggleLock;

  @override
  Widget build(BuildContext context) {
    final def = BlessingCatalog.byId(slot.blessingId!);
    final isExtra = def.isSlotlessExtra;
    final price = slot.effectivePrice(
      blessingDiscountActive: discountActive,
      normalDiscount: normalDiscountPrice,
      extraDiscount: extraDiscountPrice,
    );
    final blockedByCap = !isExtra && normalBlessingsFull;
    final canAfford = playerGold >= price;
    final buyable = !slot.purchased && !blockedByCap && canAfford;
    final isLocked = slot.locked && !slot.purchased;
    final archColor =
        isExtra ? EndfieldColors.yellow : EndfieldColors.archetypeColor(def.archetype);

    return Opacity(
      opacity: slot.purchased ? 0.36 : 1.0,
      child: Container(
        decoration: BoxDecoration(
          color: isExtra ? EndfieldColors.dialDark : Colors.white,
          border: Border(
            left: BorderSide(
              color: isLocked
                  ? EndfieldColors.yellow
                  : (isExtra ? EndfieldColors.yellow : archColor),
              width: (isLocked || isExtra) ? 4.0 : 3.0,
            ),
            top: BorderSide(
              color: isLocked
                  ? EndfieldColors.yellow
                  : (buyable ? EndfieldColors.ink : EndfieldColors.border),
              width: isLocked ? 1.8 : 1.0,
            ),
            right: BorderSide(
              color: isLocked
                  ? EndfieldColors.yellow
                  : (buyable ? EndfieldColors.ink : EndfieldColors.border),
              width: isLocked ? 1.8 : 1.0,
            ),
            bottom: BorderSide(
              color: isLocked
                  ? EndfieldColors.yellow
                  : (buyable ? EndfieldColors.ink : EndfieldColors.border),
              width: isLocked ? 1.8 : 1.0,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: isExtra ? const Color(0xFF0E1116) : EndfieldColors.dialDark,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 10.5,
                    color: isExtra ? EndfieldColors.yellow : Colors.white,
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      isExtra ? '附加·不占格' : def.archetype.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: isExtra ? EndfieldColors.yellow : EndfieldColors.dialInk,
                      ),
                    ),
                  ),
                  if (!slot.purchased) ...[
                    const SizedBox(width: 3),
                    _ShopLockToggle(
                      locked: slot.locked,
                      onTap: onToggleLock,
                    ),
                  ],
                  if (discountActive && !slot.purchased) ...[
                    const SizedBox(width: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      color: EndfieldColors.yellow,
                      child: const Text(
                        '折',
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
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        BlessingIconWidget(
                          id: def.id,
                          size: 30,
                          accentColor: EndfieldColors.archetypeColor(def.archetype),
                          isExtra: isExtra,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            def.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: isExtra ? Colors.white : EndfieldColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(
                          def.description,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isExtra
                                ? EndfieldColors.dialMuted
                                : EndfieldColors.textBody,
                            height: 1.32,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              child: GestureDetector(
                onTap: buyable ? onBuy : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  alignment: Alignment.center,
                  color: slot.purchased
                      ? EndfieldColors.bgSubtle
                      : (buyable ? EndfieldColors.yellow : EndfieldColors.bgSubtle),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (slot.purchased)
                        const Text(
                          '已购买',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: EndfieldColors.textMuted,
                          ),
                        )
                      else if (blockedByCap)
                        const Text(
                          '槽位已满',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: EndfieldColors.magenta,
                          ),
                        )
                      else ...[
                        if (discountActive) ...[
                          Text(
                            '${slot.basePrice}',
                            style: TextStyle(
                              fontSize: 10,
                              decoration: TextDecoration.lineThrough,
                              color: buyable
                                  ? EndfieldColors.textSecondary
                                  : EndfieldColors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '$price 金块',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: buyable
                                ? EndfieldColors.ink
                                : EndfieldColors.magenta,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackShopCard extends StatelessWidget {
  const _PackShopCard({
    required this.slot,
    required this.playerGold,
    required this.onBuy,
    required this.onToggleLock,
  });

  final ShopSlot slot;
  final int playerGold;
  final VoidCallback onBuy;
  final VoidCallback onToggleLock;

  @override
  Widget build(BuildContext context) {
    final isChange = slot.kind == ShopItemKind.changePack;
    final price = slot.basePrice;
    final canAfford = playerGold >= price;
    final buyable = !slot.purchased && canAfford;
    final isLocked = slot.locked && !slot.purchased;

    final bandColor = isChange ? EndfieldColors.magenta : EndfieldColors.cyan;
    final bandInk = isChange ? Colors.white : EndfieldColors.ink;
    final title = isChange ? slot.changePackType!.label : slot.cardPackType!.label;
    final desc =
        isChange ? slot.changePackType!.description : slot.cardPackType!.description;
    final badgeText = isChange ? '变化·7选1' : '牌包·3选1';

    return Opacity(
      opacity: slot.purchased ? 0.36 : 1.0,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF3F4F1),
          border: Border.all(
            color: isLocked
                ? EndfieldColors.yellow
                : (buyable ? EndfieldColors.ink : EndfieldColors.border),
            width: isLocked ? 2.0 : (buyable ? 1.2 : 1.0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: bandColor,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
              child: Row(
                children: [
                  YhDiagonalStripes(width: 10, height: 8, color: bandInk),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      badgeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: bandInk,
                      ),
                    ),
                  ),
                  if (!slot.purchased) ...[
                    const SizedBox(width: 3),
                    _ShopLockToggle(
                      locked: slot.locked,
                      onTap: onToggleLock,
                    ),
                  ],
                ],
              ),
            ),
            Container(height: 1.5, color: EndfieldColors.ink),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PackIconWidget(
                          cardPackType: slot.cardPackType,
                          isChange: isChange,
                          size: 34,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(
                          desc,
                          style: const TextStyle(
                            fontSize: 10,
                            color: EndfieldColors.textBody,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              child: GestureDetector(
                onTap: buyable ? onBuy : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  alignment: Alignment.center,
                  color: slot.purchased
                      ? EndfieldColors.bgSubtle
                      : (buyable ? EndfieldColors.dialDark : EndfieldColors.bgSubtle),
                  child: Text(
                    slot.purchased ? '已拆封' : '$price 金块 · 开启',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: slot.purchased
                          ? EndfieldColors.textMuted
                          : (buyable ? bandColor : EndfieldColors.magenta),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _buildRightRailFeed({
  required GameState state,
  required PlayerState human,
  required AnimationSpeed animationSpeed,
}) {
  final activeEvent = state.activePlaybackEvent;
  if (activeEvent != null && activeEvent.timing != TriggerTiming.cardDraw) {
    return AnimatedSwitcher(
      duration: MatchAnimationTimings.triggerCardSwitchDuration(animationSpeed),
      child: _TriggerPlaybackCard(
        key: ValueKey(activeEvent.id),
        event: activeEvent,
      ),
    );
  }
  if (state.phase == GamePhase.settlingEffects &&
      state.activeSettlementBanner != null) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
      decoration: BoxDecoration(
        color: EndfieldColors.dialSurface,
        border: Border.all(
          color: EndfieldColors.yellow,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            children: [
              Icon(
                Icons.auto_awesome,
                size: 11,
                color: EndfieldColors.yellow,
              ),
              SizedBox(width: 4),
              Text(
                '结算触发 // SETTLE',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                  color: EndfieldColors.yellow,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            state.activeSettlementBanner!,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
  if (human.roundLogs.isNotEmpty) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: const BoxDecoration(
        color: EndfieldColors.dialSurface,
        border: Border(
          left: BorderSide(color: EndfieldColors.yellow, width: 4),
        ),
      ),
      child: Text(
        human.roundLogs.last,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
  return const SizedBox.shrink();
}

/// Separated YHMX Trigger Telemetry Card:
/// Top block = source icon + blessing/enchantment name + triggering seat & timing;
/// Bottom blocks = each concrete effect row separated cleanly with its own icon.
class _TriggerPlaybackCard extends StatelessWidget {
  const _TriggerPlaybackCard({super.key, required this.event});

  final TriggerEvent event;

  @override
  Widget build(BuildContext context) {
    final station = TabletopBoard.stationMeta[event.seatIndex % 4];
    final accentColor = switch (event.timing) {
      TriggerTiming.bust => EndfieldColors.magenta,
      TriggerTiming.bustPrevention => EndfieldColors.yellow,
      _ => event.enchantment != null
          ? EndfieldColors.cyan
          : EndfieldColors.yellow,
    };

    final headerIcon = switch (event.timing) {
      TriggerTiming.bust => Icons.warning_amber_rounded,
      TriggerTiming.bustPrevention => Icons.shield,
      _ => event.enchantment != null ? Icons.auto_fix_high : Icons.auto_awesome,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Separated Header Block (Name + Trigger Subtitle)
        Container(
          padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
          decoration: BoxDecoration(
            color: EndfieldColors.dialDark,
            border: Border(
              left: BorderSide(color: accentColor, width: 3.5),
              top: const BorderSide(color: EndfieldColors.ink, width: 1),
              right: const BorderSide(color: EndfieldColors.ink, width: 1),
              bottom: const BorderSide(color: EndfieldColors.ink, width: 1),
            ),
          ),
          child: Row(
            children: [
              if (event.blessingId != null)
                BlessingIconWidget(
                  id: event.blessingId!,
                  size: 26,
                  accentColor: accentColor,
                )
              else if (event.enchantment != null)
                EnchantmentIconWidget(
                  enchantment: event.enchantment!,
                  width: 20,
                  height: 26,
                )
              else
                Container(
                  width: 22,
                  height: 22,
                  color: accentColor,
                  alignment: Alignment.center,
                  child: Icon(
                    headerIcon,
                    size: 13.5,
                    color: event.timing == TriggerTiming.bust
                        ? Colors.white
                        : EndfieldColors.ink,
                  ),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 0.5,
                          ),
                          color: station.$2,
                          child: Text(
                            station.$1,
                            style: const TextStyle(
                              fontSize: 7.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            event.sourceName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      '${event.playerName} · ${event.sourceSubtitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: EndfieldColors.dialMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 2. Separated Sub-Effect Rows (each concrete stat/action on its own line)
        for (final item in event.effects) ...[
          const SizedBox(height: 2),
          _TriggerEffectRow(item: item),
        ],
      ],
    );
  }
}

class _TriggerEffectRow extends StatelessWidget {
  const _TriggerEffectRow({required this.item});

  final TriggerEffectItem item;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color iconBg, Color iconFg) = switch (item.icon) {
      TriggerEffectIcon.limitUp => (
          Icons.arrow_upward,
          EndfieldColors.yellow,
          EndfieldColors.ink,
        ),
      TriggerEffectIcon.limitDown => (
          Icons.arrow_downward,
          EndfieldColors.magenta,
          Colors.white,
        ),
      TriggerEffectIcon.scoreUp || TriggerEffectIcon.scoreSet => (
          Icons.bolt,
          EndfieldColors.yellow,
          EndfieldColors.ink,
        ),
      TriggerEffectIcon.scoreDown => (
          Icons.remove,
          EndfieldColors.cyan,
          EndfieldColors.ink,
        ),
      TriggerEffectIcon.extraUp => (
          Icons.add,
          EndfieldColors.cyan,
          EndfieldColors.ink,
        ),
      TriggerEffectIcon.gold => (
          Icons.monetization_on,
          EndfieldColors.gold,
          Colors.white,
        ),
      TriggerEffectIcon.hp => (
          Icons.favorite,
          EndfieldColors.magenta,
          Colors.white,
        ),
      TriggerEffectIcon.card => (
          Icons.style,
          Colors.white,
          EndfieldColors.ink,
        ),
      TriggerEffectIcon.enchant => (
          Icons.auto_awesome,
          EndfieldColors.cyan,
          EndfieldColors.ink,
        ),
      TriggerEffectIcon.bust => (
          Icons.warning_amber_rounded,
          EndfieldColors.magenta,
          Colors.white,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
      decoration: BoxDecoration(
        color: EndfieldColors.dialSurface,
        border: Border.all(color: const Color(0x38E7F2FF), width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            color: iconBg,
            alignment: Alignment.center,
            child: Icon(icon, size: 10, color: iconFg),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              item.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
