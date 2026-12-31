import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../config/app_info.dart';
import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/catalog/round_modifier_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/round_modifier_model.dart';
import '../../engine/models/shop_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../engine/rules/match_log_exporter.dart';
import '../../engine/rules/points_standings.dart';
import '../../engine/rules/score_calculator.dart';
import '../../state/animation_timings.dart';
import '../../state/match_controller.dart';
import '../../state/match_view_state.dart';
import '../theme/endfield_theme.dart';
import '../widgets/blessing_badge.dart';
import '../widgets/interaction_overlay.dart';
import '../widgets/pack_loot_overlay.dart';
import '../widgets/phase_countdown_chip.dart';
import '../widgets/player_info_dialog.dart';
import '../widgets/round_start_banner.dart';
import '../widgets/settlement_overlay.dart';
import '../widgets/tabletop_board.dart';
import '../widgets/ultimate_vfx_overlay.dart';
import '../widgets/wushu_icon.dart';
import 'codex_screen.dart';
import 'rules_settings_screen.dart';

class MatchScreen extends ConsumerStatefulWidget {
  const MatchScreen({super.key, this.pinnedRoundStartBannerProgress});

  /// Optional frozen progress (`0.0..1.0`) to pin [RoundStartBanner] inside the
  /// tabletop `Stack` for deterministic widget/screenshot tests.
  final double? pinnedRoundStartBannerProgress;

  @override
  ConsumerState<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends ConsumerState<MatchScreen> {
  int? _dismissedSettlementRound;
  String? _dismissedPackLootId;
  int? _lastPackLootSessionNonce;
  int _lastPackLootRound = 0;
  int? _lastBannerSessionNonce;
  int _lastShownBannerRound = 0;
  bool _showRoundStartBanner = false;
  int _activeBannerRound = 0;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(matchViewStateProvider);
    if (initial != null) {
      _lastPackLootSessionNonce = initial.sessionNonce;
      _lastPackLootRound = initial.gameState.roundNumber;
      _syncRoundStartBanner(initial, fromListener: false);
    }
  }

  void _syncRoundStartBanner(
    MatchViewState viewState, {
    required bool fromListener,
  }) {
    final state = viewState.gameState;
    final isNewRoundStepOne =
        state.phase == GamePhase.resolvingStep && state.stepNumber == 1;
    final isFreshEmptyRoundStart =
        isNewRoundStepOne && state.players.every((p) => p.hand.isEmpty);

    bool nextShow = _showRoundStartBanner;
    int nextActiveRound = _activeBannerRound;

    if (_lastBannerSessionNonce == null ||
        viewState.sessionNonce != _lastBannerSessionNonce) {
      _lastBannerSessionNonce = viewState.sessionNonce;
      _lastShownBannerRound = state.roundNumber;
      if (isFreshEmptyRoundStart) {
        nextShow = true;
        nextActiveRound = state.roundNumber;
      } else {
        nextShow = false;
      }
    } else if (state.roundNumber > _lastShownBannerRound) {
      _lastShownBannerRound = state.roundNumber;
      if (isNewRoundStepOne) {
        nextShow = true;
        nextActiveRound = state.roundNumber;
      } else {
        nextShow = false;
      }
    } else if (_showRoundStartBanner &&
        (state.phase == GamePhase.roundSettlement ||
            state.phase == GamePhase.shop ||
            state.phase == GamePhase.matchOver ||
            state.roundNumber != _activeBannerRound)) {
      nextShow = false;
    }

    if (nextShow != _showRoundStartBanner ||
        nextActiveRound != _activeBannerRound) {
      if (fromListener && mounted) {
        setState(() {
          _showRoundStartBanner = nextShow;
          _activeBannerRound = nextActiveRound;
        });
      } else {
        _showRoundStartBanner = nextShow;
        _activeBannerRound = nextActiveRound;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<MatchViewState?>(matchViewStateProvider, (_, next) {
      if (next == null) {
        _lastBannerSessionNonce = null;
        _lastShownBannerRound = 0;
        _lastPackLootSessionNonce = null;
        _lastPackLootRound = 0;
        _dismissedPackLootId = null;
        if (_showRoundStartBanner && mounted) {
          setState(() => _showRoundStartBanner = false);
        } else {
          _showRoundStartBanner = false;
        }
        return;
      }
      if (_lastPackLootSessionNonce != next.sessionNonce ||
          next.gameState.roundNumber != _lastPackLootRound) {
        _lastPackLootSessionNonce = next.sessionNonce;
        _lastPackLootRound = next.gameState.roundNumber;
        if (_dismissedPackLootId != null) {
          if (mounted) {
            setState(() => _dismissedPackLootId = null);
          } else {
            _dismissedPackLootId = null;
          }
        }
      }
      _syncRoundStartBanner(next, fromListener: true);
    });

    final viewState = ref.watch(matchViewStateProvider);
    final controller = ref.read(matchControllerProvider.notifier);

    if (viewState == null) {
      return const Scaffold(body: Center(child: Text('对局未启动')));
    }

    final state = viewState.gameState;
    final human = viewState.localPlayer;
    final settings = ref.watch(appSettingsProvider);
    final animationSpeed =
        viewState.animationSpeedOverride ?? settings.animationSpeed;
    final isPointsFormat = state.config.isPointsFormat;
    final isFinalDoubleRound = state.config.isFinalDoubleRound(
      state.roundNumber,
    );
    final roundDmg = state.config.damageForRound(state.roundNumber);
    final canAct =
        state.phase == GamePhase.stepDecision &&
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
      sevenTransgressionCount: human.sevenTransgressionCount,
      spadeBonusPerCard: ScoreCalculator.spadeBonusForModifier(
        state.activeRoundModifier,
      ),
    );
    final activeModifierDef = state.activeRoundModifier != null
        ? RoundModifierCatalog.byId(state.activeRoundModifier!)
        : null;
    final maxSteps = state.config.maxStepsPerRound;
    final isFinalStep = state.stepNumber >= maxSteps;
    final isNearStepCap =
        !isFinalStep && state.stepNumber >= math.max(2, maxSteps - 3);
    final stepDisplayText = isFinalStep
        ? '末回合 ${state.stepNumber}/$maxSteps'
        : isNearStepCap
        ? '第${state.stepNumber}/$maxSteps回合'
        : '第${state.stepNumber}回合';

    final phaseStatusText = switch (state.activePlaybackEvent?.timing) {
      TriggerTiming.roundStart => '轮次祝福触发中...',
      TriggerTiming.bustPrevention => '爆牌挽救触发！',
      _ => switch (state.phase) {
        GamePhase.stepDecision =>
          human.stepDecision != StepDecision.none
              ? '等待对手决策...'
              : (human.stood || human.busted
                    ? '等待对手完成本轮...'
                    : (canAct && isFinalStep ? '终局回合（本回合后全员强制停牌）' : '决策阶段')),
        GamePhase.resolvingStep =>
          state.stepNumber == 1 ? '首轮自动发牌中...' : '顺时针发牌中...',
        GamePhase.settlingEffects => '祝福结算阶段...',
        GamePhase.roundSettlement => '本轮决算中...',
        GamePhase.shop =>
          human.isAlive && (human.shopState?.ready ?? false)
              ? '已就绪 · 等待其他玩家购物...'
              : '巫术商店营业中',
        GamePhase.matchOver => '对局结束',
      },
    };

    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isTablet =
                  constraints.maxWidth >= 900 && constraints.maxHeight >= 500;
              final double uiScale = isTablet
                  ? math
                        .min(
                          constraints.maxWidth / 860.0,
                          constraints.maxHeight / 460.0,
                        )
                        .clamp(1.0, 1.32)
                  : 1.0;
              final double railWidth = isTablet
                  ? (176.0 * (1.0 + (uiScale - 1.0) * 1.15)).clamp(176.0, 242.0)
                  : 176.0;
              final double shopMaxW = isTablet
                  ? (constraints.maxWidth * 0.90).clamp(860.0, 1140.0)
                  : 860.0;
              final double shopMaxH = isTablet
                  ? (constraints.maxHeight * 0.78).clamp(350.0, 560.0)
                  : 350.0;
              final packLoot = human.shopState?.lastPackLoot;

              return Stack(
                children: [
                  // Main 2-Zone Layout: Top Slim Telemetry Bar + [Left Full Tabletop | Right Control Rail]
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      8 * uiScale,
                      4 * uiScale,
                      8 * uiScale,
                      6 * uiScale,
                    ),
                    child: Column(
                      children: [
                        // 1. Slim Top Bar
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => _confirmQuit(
                                context,
                                controller,
                                warningText: viewState.quitWarningText,
                              ),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8 * uiScale,
                                  vertical: 3 * uiScale,
                                ),
                                decoration: BoxDecoration(
                                  color: EndfieldColors.dialDark,
                                  border: Border.all(color: EndfieldColors.ink),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.logout,
                                      size: 11 * uiScale,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 4 * uiScale),
                                    Text(
                                      '离场',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5 * uiScale,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(width: 6 * uiScale),
                            Container(
                              key: const ValueKey('top_bar_round_step_badge'),
                              padding: EdgeInsets.symmetric(
                                horizontal: 7 * uiScale,
                                vertical: 3 * uiScale,
                              ),
                              decoration: BoxDecoration(
                                color: isFinalStep
                                    ? EndfieldColors.magenta.withValues(
                                        alpha: 0.14,
                                      )
                                    : isNearStepCap
                                    ? EndfieldColors.yellow.withValues(
                                        alpha: 0.20,
                                      )
                                    : Colors.white,
                                border: Border.all(
                                  color: isFinalStep
                                      ? EndfieldColors.magenta
                                      : isNearStepCap
                                      ? EndfieldColors.yellowDark
                                      : EndfieldColors.borderBright,
                                  width: (isFinalStep || isNearStepCap)
                                      ? 1.2
                                      : 1.0,
                                ),
                              ),
                              child: isPointsFormat
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '第 ${state.roundNumber} / ${state.config.pointsMatchTotalRounds} 轮',
                                          style: TextStyle(
                                            fontSize: 10.5 * uiScale,
                                            fontWeight: FontWeight.w900,
                                            color: EndfieldColors.ink,
                                          ),
                                        ),
                                        Container(
                                          width: 1,
                                          height: 10 * uiScale,
                                          margin: EdgeInsets.symmetric(
                                            horizontal: 5 * uiScale,
                                          ),
                                          color: isFinalStep
                                              ? EndfieldColors.magenta
                                                    .withValues(alpha: 0.5)
                                              : isNearStepCap
                                              ? EndfieldColors.yellowDark
                                              : EndfieldColors.borderBright,
                                        ),
                                        Text(
                                          stepDisplayText,
                                          style: TextStyle(
                                            fontSize: 10.5 * uiScale,
                                            fontWeight:
                                                (isFinalStep || isNearStepCap)
                                                ? FontWeight.w900
                                                : FontWeight.w800,
                                            color: isFinalStep
                                                ? EndfieldColors.magenta
                                                : isNearStepCap
                                                ? EndfieldColors.gold
                                                : EndfieldColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Text(
                                      '${state.roundNumber}轮  $stepDisplayText',
                                      style: TextStyle(
                                        fontSize: 11 * uiScale,
                                        fontWeight: FontWeight.w900,
                                        color: isFinalStep
                                            ? EndfieldColors.magenta
                                            : EndfieldColors.ink,
                                      ),
                                    ),
                            ),
                            SizedBox(width: 6 * uiScale),
                            if (!isPointsFormat)
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6 * uiScale,
                                  vertical: 3 * uiScale,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(
                                    color: EndfieldColors.magenta,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      size: 11 * uiScale,
                                      color: EndfieldColors.magenta,
                                    ),
                                    SizedBox(width: 2 * uiScale),
                                    Text(
                                      '本轮失败惩罚 -$roundDmg',
                                      style: TextStyle(
                                        fontSize: 10 * uiScale,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if (isFinalDoubleRound)
                              Container(
                                key: const ValueKey(
                                  'top_bar_final_double_badge',
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6 * uiScale,
                                  vertical: 3 * uiScale,
                                ),
                                decoration: BoxDecoration(
                                  color: EndfieldColors.yellow,
                                  border: Border.all(
                                    color: EndfieldColors.ink,
                                    width: 1.2,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    YhDiagonalStripes(
                                      width: 12 * uiScale,
                                      height: 9 * uiScale,
                                      color: EndfieldColors.ink,
                                    ),
                                    SizedBox(width: 4 * uiScale),
                                    Text(
                                      '决胜 ×2',
                                      style: TextStyle(
                                        fontSize: 10 * uiScale,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Container(
                                key: const ValueKey(
                                  'top_bar_points_rule_badge',
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6 * uiScale,
                                  vertical: 3 * uiScale,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(
                                    color: EndfieldColors.borderBright,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CarrotPointIcon(size: 11 * uiScale),
                                    SizedBox(width: 3 * uiScale),
                                    Text(
                                      constraints.maxWidth < 860
                                          ? '积分'
                                          : '积分 +4/+2/+1/0',
                                      style: TextStyle(
                                        fontSize: 10 * uiScale,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            SizedBox(width: 6 * uiScale),
                            Expanded(
                              child: Row(
                                children: [
                                  if (activeModifierDef != null) ...[
                                    GestureDetector(
                                      key: const ValueKey(
                                        'top_bar_round_modifier_badge',
                                      ),
                                      onTap: () =>
                                          _showRoundModifierDetailDialog(
                                            context,
                                            activeModifierDef,
                                          ),
                                      child: Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 5.5 * uiScale,
                                          vertical: 2.5 * uiScale,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          border: Border.all(
                                            color: EndfieldColors.cyanInk,
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ModifierIconWidget(
                                              id: activeModifierDef.id,
                                              size: 13 * uiScale,
                                              accentColor:
                                                  EndfieldColors.cyanInk,
                                            ),
                                            SizedBox(width: 3.5 * uiScale),
                                            Text(
                                              activeModifierDef.name,
                                              style: TextStyle(
                                                fontSize: 10 * uiScale,
                                                fontWeight: FontWeight.w900,
                                                color: EndfieldColors.cyanInk,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 5 * uiScale),
                                  ],
                                  Flexible(
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 6 * uiScale,
                                        vertical: 3 * uiScale,
                                      ),
                                      decoration: BoxDecoration(
                                        color: EndfieldColors.yellow,
                                        border: Border.all(
                                          color: EndfieldColors.ink,
                                        ),
                                      ),
                                      child: Text(
                                        phaseStatusText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10 * uiScale,
                                          fontWeight: FontWeight.w900,
                                          color: EndfieldColors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (viewState.phaseDeadline != null) ...[
                                    SizedBox(width: 6 * uiScale),
                                    PhaseCountdownChip(
                                      deadline: viewState.phaseDeadline!,
                                      scale: uiScale,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            SizedBox(width: 6 * uiScale),
                            ChamferPanel(
                              cut: 6,
                              color: EndfieldColors.dialDark,
                              borderColor: EndfieldColors.ink,
                              padding: EdgeInsets.symmetric(
                                horizontal: 8 * uiScale,
                                vertical: 4 * uiScale,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.monetization_on,
                                    size: 12 * uiScale,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4 * uiScale),
                                  Text(
                                    '金块',
                                    style: TextStyle(
                                      fontSize: 10 * uiScale,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 10 * uiScale,
                                    margin: EdgeInsets.symmetric(
                                      horizontal: 5 * uiScale,
                                    ),
                                    color: const Color(0x55FFFFFF),
                                  ),
                                  Text(
                                    '${human.gold}',
                                    style: TextStyle(
                                      fontSize: 12 * uiScale,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.yellow,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: 4 * uiScale),
                            _toolHudBtn(
                              icon: ref.watch(appSettingsProvider).sfxEnabled
                                  ? Icons.volume_up_outlined
                                  : Icons.volume_off_outlined,
                              tooltip: ref.watch(appSettingsProvider).sfxEnabled
                                  ? '静音'
                                  : '开启音效',
                              scale: uiScale,
                              onTap: () {
                                final current = ref
                                    .read(appSettingsProvider)
                                    .sfxEnabled;
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setSfx(!current);
                              },
                            ),
                            SizedBox(width: 4 * uiScale),
                            _toolHudBtn(
                              icon: Icons.badge_outlined,
                              tooltip: '玩家信息',
                              scale: uiScale,
                              onTap: () => showPlayerInfoDialog(
                                context,
                                player: human,
                                gameState: state,
                                initialTab: PlayerInfoTab.blessings,
                                localPlayerId: viewState.localPlayerId,
                              ),
                            ),
                            SizedBox(width: 4 * uiScale),
                            _toolHudBtn(
                              icon: Icons.menu_book,
                              tooltip: '图鉴',
                              scale: uiScale,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const CodexScreen(),
                                ),
                              ),
                            ),
                            SizedBox(width: 4 * uiScale),
                            _toolHudBtn(
                              icon: Icons.receipt_long,
                              tooltip: '日志',
                              scale: uiScale,
                              onTap: () => _showBattleLog(
                                context,
                                state,
                                localPlayerId: viewState.localPlayerId,
                              ),
                            ),
                            SizedBox(width: 4 * uiScale),
                            _toolHudBtn(
                              icon: Icons.help_outline,
                              tooltip: '规则',
                              scale: uiScale,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const RulesSettingsScreen(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 5 * uiScale),

                        // 2. Main Split Content: Left Full Tabletop + Right Roster & Action Rail
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // LEFT: Full-bleed 4-Sided Tabletop + decoupled Tabletop-Centered Overlays
                              Expanded(
                                child: Stack(
                                  children: [
                                    TabletopBoard(
                                      gameState: state,
                                      animationSpeed: animationSpeed,
                                      localSeatIndex: viewState.localSeatIndex,
                                      localPlayerId: viewState.localPlayerId,
                                      showDialHpBadge: settings.showDialHpBadge,
                                    ),
                                    Positioned.fill(
                                      child: UltimateVfxOverlay(
                                        event: state.activePlaybackEvent,
                                        animationSpeed: animationSpeed,
                                        resolvedSuit:
                                            UltimateVfxOverlay.resolveSuitForEvent(
                                              state.activePlaybackEvent,
                                              state.players,
                                            ),
                                      ),
                                    ),
                                    if (_showRoundStartBanner ||
                                        widget.pinnedRoundStartBannerProgress !=
                                            null)
                                      Positioned.fill(
                                        child: Align(
                                          alignment: Alignment.center,
                                          child: RoundStartBanner(
                                            key: ValueKey(
                                              'round_start_banner_${viewState.sessionNonce}_${widget.pinnedRoundStartBannerProgress != null ? state.roundNumber : _activeBannerRound}',
                                            ),
                                            roundNumber:
                                                widget.pinnedRoundStartBannerProgress !=
                                                    null
                                                ? state.roundNumber
                                                : _activeBannerRound,
                                            config: state.config,
                                            animationSpeed: animationSpeed,
                                            scale: uiScale,
                                            mutatorId: activeModifierDef?.id,
                                            mutatorBadge:
                                                activeModifierDef != null
                                                ? '异变 · ${activeModifierDef.name}'
                                                : null,
                                            mutatorNote:
                                                activeModifierDef?.shortSummary,
                                            pinnedProgress: widget
                                                .pinnedRoundStartBannerProgress,
                                            onTapDismiss: () {
                                              if (_showRoundStartBanner) {
                                                setState(
                                                  () => _showRoundStartBanner =
                                                      false,
                                                );
                                              }
                                              controller.skipRoundStartBanner();
                                            },
                                            onCompleted: () {
                                              if (mounted &&
                                                  _showRoundStartBanner) {
                                                setState(
                                                  () => _showRoundStartBanner =
                                                      false,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 8 * uiScale),

                              // RIGHT: Dedicated Tactical Control Column (Roster + Toast + Bust% + HIT + STAND)
                              SizedBox(
                                width: railWidth,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Upper-Right: All 4 Players Roster (tap any row -> PlayerInfoDialog!)
                                    _PlayerRosterPanel(
                                      gameState: state,
                                      localPlayerId: viewState.localPlayerId,
                                      seatPresence: viewState.seatPresence,
                                      scale: uiScale,
                                    ),
                                    SizedBox(height: 6 * uiScale),

                                    // Middle-Right: Separated YHMX Trigger Telemetry Card (Name/Source header + separated Effect rows)
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: SingleChildScrollView(
                                          child: _buildRightRailFeed(
                                            state: state,
                                            human: human,
                                            animationSpeed: animationSpeed,
                                            scale: uiScale,
                                          ),
                                        ),
                                      ),
                                    ),

                                    // Lower-Right: STAND (isolated lock) -> bulkhead gap -> coupled [Bust% + HIT]
                                    // Shown only while actionable so playback cards get full vertical space.
                                    if (canAct) ...[
                                      _DecisionControlCluster(
                                        bustPercent: rawBust.percent,
                                        scale: uiScale,
                                        isTablet: isTablet,
                                        onDraw: controller.draw,
                                        onStand: controller.stand,
                                      ),
                                    ] else if (viewState.isSpectating) ...[
                                      _SpectatorNoticeCard(
                                        scale: uiScale,
                                        onLeave: () => _confirmQuit(
                                          context,
                                          controller,
                                          warningText:
                                              viewState.quitWarningText,
                                        ),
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

                  // 3. Witch Shop Overlay Panel (hides cleanly once local player clicks Ready so they can watch tabletop!)
                  if (state.phase == GamePhase.shop &&
                      human.isAlive &&
                      !(human.shopState?.ready ?? false))
                    Positioned.fill(
                      child: Container(
                        color: const Color(0xC410181F),
                        alignment: Alignment.center,
                        padding: EdgeInsets.fromLTRB(
                          20,
                          isTablet ? 28 : 42,
                          20,
                          14,
                        ),
                        child: _WitchShopOverlay(
                          state: state,
                          human: human,
                          controller: controller,
                          animationSpeed: animationSpeed,
                          phaseDeadline: viewState.phaseDeadline,
                          maxWidth: shopMaxW,
                          maxHeight: shopMaxH,
                          scale: uiScale,
                          onOpenBlessings: () => showPlayerInfoDialog(
                            context,
                            player: human,
                            gameState: state,
                            initialTab: PlayerInfoTab.blessings,
                            localPlayerId: viewState.localPlayerId,
                          ),
                          onOpenDeck: () => showPlayerInfoDialog(
                            context,
                            player: human,
                            gameState: state,
                            initialTab: PlayerInfoTab.deck,
                            localPlayerId: viewState.localPlayerId,
                          ),
                        ),
                      ),
                    ),

                  // 3b. Pure local 3-card pack loot display modal (《全员征召》)
                  if (state.phase == GamePhase.shop &&
                      human.isAlive &&
                      !(human.shopState?.ready ?? false) &&
                      packLoot != null &&
                      packLoot.id != _dismissedPackLootId)
                    Positioned.fill(
                      child: PackLootOverlay(
                        loot: packLoot,
                        onDismiss: () {
                          if (settings.hapticsEnabled) {
                            HapticFeedback.selectionClick();
                          }
                          unawaited(
                            SoundService.instance.play(
                              GameSfx.uiClick,
                              enabled: settings.sfxEnabled,
                            ),
                          );
                          setState(() => _dismissedPackLootId = packLoot.id);
                        },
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
                        phaseDeadline: viewState.phaseDeadline,
                      ),
                    ),

                  // 5. Round Settlement Modal
                  if (state.phase == GamePhase.roundSettlement &&
                      state.lastSettlement != null &&
                      _dismissedSettlementRound != state.roundNumber)
                    Positioned.fill(
                      child: Builder(
                        builder: (_) {
                          final isMatchOver =
                              state.winnerId != null ||
                              state.alivePlayers.length <= 1 ||
                              (state.config.isPointsFormat &&
                                  state.roundNumber >=
                                      state.config.pointsMatchTotalRounds);
                          final requiredCount = state.players
                              .where(
                                (p) =>
                                    p.seatType == SeatType.human && p.isAlive,
                              )
                              .length;
                          final localEliminated = !human.isAlive;
                          return SettlementOverlay(
                            settlement: state.lastSettlement!,
                            config: state.config,
                            isMatchOver: isMatchOver,
                            localPlayerId: viewState.localPlayerId,
                            isLocalEliminated: localEliminated,
                            hasAcknowledged:
                                viewState.hasAcknowledgedSettlement,
                            acknowledgedCount:
                                state.settlementReadyPlayerIds.length,
                            totalRequiredCount: requiredCount,
                            phaseDeadline: viewState.phaseDeadline,
                            onProceed: () {
                              if (localEliminated &&
                                  !isMatchOver &&
                                  requiredCount > 0) {
                                setState(
                                  () => _dismissedSettlementRound =
                                      state.roundNumber,
                                );
                              } else {
                                controller.proceedFromSettlement();
                              }
                            },
                          );
                        },
                      ),
                    ),

                  // 6. Match Over Modal
                  if (state.phase == GamePhase.matchOver)
                    Positioned.fill(
                      child: MatchOverOverlay(
                        gameState: state,
                        localPlayerId: viewState.localPlayerId,
                        playAgainLabel: viewState.rematchLabel,
                        onPlayAgain: controller.playAgainOrRematch,
                        onBackHome: () {
                          controller.quitMatch();
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _toolHudBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    double scale = 1.0,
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
            width: 26 * scale,
            height: 26 * scale,
            child: Icon(icon, size: 14 * scale, color: EndfieldColors.ink),
          ),
        ),
      ),
    );
  }

  void _showBattleLog(
    BuildContext context,
    GameState state, {
    String? localPlayerId,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xC410181F),
      builder: (_) =>
          _BattleLogDialog(state: state, localPlayerId: localPlayerId),
    );
  }

  void _showRoundModifierDetailDialog(
    BuildContext context,
    RoundModifierDef def,
  ) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xC410181F),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            decoration: const BoxDecoration(
              color: EndfieldColors.bgPanelLight,
              boxShadow: [
                BoxShadow(
                  color: Color(0x4A050812),
                  blurRadius: 40,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: EndfieldColors.dialDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      const YhDiagonalStripes(
                        width: 18,
                        height: 9,
                        color: EndfieldColors.cyan,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          '牌局异变 // ROUND MODIFIER',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(),
                        child: const Icon(
                          Icons.close,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ModifierIconWidget(
                            id: def.id,
                            size: 46,
                            accentColor: EndfieldColors.cyanInk,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        def.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: EndfieldColors.ink,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const ReverieBadge(),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1.5,
                                      ),
                                      color: EndfieldColors.yellow,
                                      child: const Text(
                                        '本轮生效中',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          color: EndfieldColors.ink,
                                        ),
                                      ),
                                    ),
                                    if (def.conditionTag != null &&
                                        def.conditionTag!.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: EndfieldColors.bgSubtle,
                                          border: Border.all(
                                            color: EndfieldColors.borderBright,
                                          ),
                                        ),
                                        child: Text(
                                          def.conditionTag!,
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: EndfieldColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(
                            color: EndfieldColors.borderBright,
                          ),
                        ),
                        child: Text(
                          def.description,
                          style: const TextStyle(
                            fontSize: 12,
                            color: EndfieldColors.textBody,
                            height: 1.45,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          EndfieldButton(
                            label: '知道了',
                            compact: true,
                            onPressed: () => Navigator.of(ctx).pop(),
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

  void _confirmQuit(
    BuildContext context,
    MatchController controller, {
    required String warningText,
  }) {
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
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
                      Text(
                        warningText,
                        style: const TextStyle(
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
  const _PlayerRosterPanel({
    required this.gameState,
    required this.localPlayerId,
    this.seatPresence = const {},
    this.scale = 1.0,
  });
  final GameState gameState;
  final String localPlayerId;
  final Map<String, SeatPresence> seatPresence;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final isPointsFormat = gameState.config.isPointsFormat;
    final liveStandings = isPointsFormat
        ? PointsStandingsCalculator.rankLiveStandings(gameState)
        : null;
    final showPointsDelta =
        isPointsFormat &&
        (gameState.phase == GamePhase.roundSettlement ||
            gameState.phase == GamePhase.shop) &&
        gameState.lastSettlement != null;
    final pointsDeltaById = showPointsDelta
        ? {
            for (final r in gameState.lastSettlement!.results)
              r.playerId: r.pointsDelta,
          }
        : const <String, int>{};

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
            padding: EdgeInsets.symmetric(horizontal: 8 * s, vertical: 4 * s),
            child: Row(
              children: [
                YhDiagonalStripes(
                  width: 14 * s,
                  height: 8 * s,
                  color: EndfieldColors.yellow,
                ),
                SizedBox(width: 5 * s),
                Expanded(
                  child: Text(
                    '牌桌成员 // ROSTER',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5 * s,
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
              isLocalPlayer: gameState.players[i].id == localPlayerId,
              presence:
                  seatPresence[gameState.players[i].id] ?? SeatPresence.online,
              stationCode: TabletopBoard.stationMeta[i].$1,
              stationColor: TabletopBoard.stationMeta[i].$2,
              isStarter: gameState.startingPlayerIndex == i,
              pointsStanding:
                  liveStandings?.byPlayerId[gameState.players[i].id],
              hasPointsLeader: liveStandings?.hasLeader ?? false,
              roundPointsDelta: pointsDeltaById[gameState.players[i].id],
              scale: s,
              onTap: () => showPlayerInfoDialog(
                context,
                player: gameState.players[i],
                gameState: gameState,
                initialTab: PlayerInfoTab.blessings,
                localPlayerId: localPlayerId,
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
    required this.isLocalPlayer,
    required this.presence,
    required this.stationCode,
    required this.stationColor,
    required this.isStarter,
    required this.onTap,
    this.pointsStanding,
    this.hasPointsLeader = false,
    this.roundPointsDelta,
    this.scale = 1.0,
  });

  final PlayerState player;
  final GameState gameState;
  final bool isLocalPlayer;
  final SeatPresence presence;
  final String stationCode;
  final Color stationColor;
  final bool isStarter;
  final VoidCallback onTap;
  final LivePointsStandingEntry? pointsStanding;
  final bool hasPointsLeader;
  final int? roundPointsDelta;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final status = resolveSeatStatus(player, gameState);
    final statusStyle = seatStatusStyle(status);
    final isOffline = player.isAlive && presence == SeatPresence.offline;

    final String chipLabel;
    final Color rosterTint;
    final Color rosterFg;
    if (isOffline) {
      chipLabel = '离线';
      rosterTint = EndfieldColors.magenta;
      rosterFg = EndfieldColors.magenta;
    } else {
      chipLabel = statusStyle.label;
      final pair = switch (status) {
        SeatStatusKind.bust => (EndfieldColors.magenta, EndfieldColors.magenta),
        SeatStatusKind.stand => (EndfieldColors.ink, EndfieldColors.ink),
        SeatStatusKind.draw => (EndfieldColors.yellowDark, EndfieldColors.ink),
        SeatStatusKind.decided || SeatStatusKind.shopReady => (
          EndfieldColors.emerald,
          EndfieldColors.emerald,
        ),
        SeatStatusKind.eliminated => (
          const Color(0xFF232930),
          const Color(0xFF232930),
        ),
        SeatStatusKind.none || SeatStatusKind.shopPreparing => (
          EndfieldColors.textSecondary,
          EndfieldColors.textSecondary,
        ),
      };
      rosterTint = pair.$1;
      rosterFg = pair.$2;
    }

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: player.isAlive ? 1.0 : 0.45,
        child: Container(
          color: isLocalPlayer ? const Color(0xFFFFFDE6) : Colors.white,
          padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 5 * s),
          child: Row(
            children: [
              // Station Code (00/01/02/03)
              Container(
                width: 20 * s,
                height: 18 * s,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: player.isAlive
                      ? stationColor
                      : EndfieldColors.bgSubtle,
                  border: Border.all(color: EndfieldColors.ink, width: 0.8),
                ),
                child: Text(
                  stationCode,
                  style: TextStyle(
                    fontSize: 9 * s,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.ink,
                  ),
                ),
              ),
              SizedBox(width: 5 * s),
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
                            style: TextStyle(
                              fontSize: 10.5 * s,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (isStarter)
                          Icon(
                            Icons.flag,
                            size: 10 * s,
                            color: EndfieldColors.ink,
                          ),
                      ],
                    ),
                    SizedBox(height: 1.5 * s),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (gameState.config.isPointsFormat) ...[
                            Builder(
                              builder: (_) {
                                final showRank =
                                    hasPointsLeader && pointsStanding != null;
                                final isLeader =
                                    showRank && pointsStanding!.isLeader;
                                final rankLabel = showRank
                                    ? '#${pointsStanding!.rank}'
                                    : '#-';
                                return Container(
                                  key: ValueKey('roster_rank_${player.id}'),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 3.5 * s,
                                    vertical: 0.5 * s,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLeader
                                        ? EndfieldColors.yellow
                                        : EndfieldColors.bgSubtle,
                                    border: isLeader
                                        ? Border.all(
                                            color: EndfieldColors.ink,
                                            width: 0.8,
                                          )
                                        : null,
                                  ),
                                  child: Text(
                                    rankLabel,
                                    style: TextStyle(
                                      fontSize: 8.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: isLeader
                                          ? EndfieldColors.ink
                                          : (showRank
                                                ? EndfieldColors.textSecondary
                                                : EndfieldColors.textMuted),
                                      height: 1.05,
                                    ),
                                  ),
                                );
                              },
                            ),
                            SizedBox(width: 4 * s),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CarrotPointIcon(size: 9.5 * s),
                                SizedBox(width: 1.5 * s),
                                Text(
                                  '${player.carrotPoints}',
                                  style: TextStyle(
                                    fontSize: 9 * s,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                    height: 1.05,
                                  ),
                                ),
                                if (roundPointsDelta != null &&
                                    roundPointsDelta! > 0) ...[
                                  SizedBox(width: 2.5 * s),
                                  Text(
                                    '+$roundPointsDelta',
                                    style: TextStyle(
                                      fontSize: 8.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.emerald,
                                      height: 1.05,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ] else
                            _rosterStat(
                              icon: Icons.favorite,
                              value: '${player.hp}',
                              color: EndfieldColors.magenta,
                              fontWeight: FontWeight.w900,
                              scale: s,
                            ),
                          SizedBox(width: 6 * s),
                          _rosterStat(
                            icon: Icons.monetization_on,
                            value: '${player.gold}',
                            color: EndfieldColors.gold,
                            fontWeight: FontWeight.w800,
                            scale: s,
                          ),
                          SizedBox(width: 6 * s),
                          _rosterStat(
                            icon: Icons.auto_awesome,
                            value: '${player.blessings.length}',
                            color: EndfieldColors.textSecondary,
                            fontWeight: FontWeight.w700,
                            scale: s,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 4 * s),
              // Compact live status chip (16% tinted borderless, hue-aligned with tabletop)
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 4.5 * s,
                  vertical: 1.5 * s,
                ),
                color: rosterTint.withValues(alpha: 0.16),
                child: Text(
                  chipLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 8.5 * s,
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

  static Widget _rosterStat({
    required IconData icon,
    required String value,
    required Color color,
    required FontWeight fontWeight,
    required double scale,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 9.5 * scale, color: color),
        SizedBox(width: 1.5 * scale),
        Text(
          value,
          style: TextStyle(
            fontSize: 9 * scale,
            fontWeight: fontWeight,
            color: color,
            height: 1.05,
          ),
        ),
      ],
    );
  }
}

/// Decision action cluster in the lower-right rail:
/// 1. Compact `停牌 STAND` isolated at the top (highlighted when bust == 100%).
/// 2. Clear hairline bulkhead separator.
/// 3. Coupled `[爆牌概率 + 抽牌 HIT]` module at the bottom thumb zone, with
///    YHMX diagonal hazard stripes on `HIT` when raw bust risk >= 80%.
class _DecisionControlCluster extends StatelessWidget {
  const _DecisionControlCluster({
    required this.bustPercent,
    required this.scale,
    required this.isTablet,
    required this.onDraw,
    required this.onStand,
  });

  final int bustPercent;
  final double scale;
  final bool isTablet;
  final VoidCallback onDraw;
  final VoidCallback onStand;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final extremeRisk = bustPercent >= 80;
    final certainBust = bustPercent >= 100;
    final standHeight = isTablet ? (32.0 * s).clamp(34.0, 42.0) : 30.0;
    final hitHeight = isTablet ? (42.0 * s).clamp(44.0, 54.0) : 40.0;
    final hitBorderColor = extremeRisk
        ? EndfieldColors.magenta
        : EndfieldColors.ink;
    final hitBorderWidth = certainBust ? 1.8 : (extremeRisk ? 1.5 : 1.2);
    final stripeColor = certainBust
        ? EndfieldColors.magenta
        : EndfieldColors.ink;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Isolated compact STAND lock button
        GestureDetector(
          key: const ValueKey('match_stand_button'),
          behavior: HitTestBehavior.opaque,
          onTap: onStand,
          child: SizedBox(
            height: standHeight,
            child: ChamferPanel(
              cut: 7 * s,
              color: EndfieldColors.dialDark,
              borderColor: certainBust
                  ? EndfieldColors.yellow
                  : EndfieldColors.ink,
              borderWidth: certainBust ? 1.8 : 1.2,
              accentStripeColor: certainBust ? EndfieldColors.yellow : null,
              padding: EdgeInsets.symmetric(horizontal: 10 * s),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.pan_tool_alt,
                    size: 13.5 * s,
                    color: certainBust ? EndfieldColors.yellow : Colors.white,
                  ),
                  SizedBox(width: 6 * s),
                  Flexible(
                    child: Text(
                      '停牌 STAND',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12 * s,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 2. Industrial bulkhead separator creating physical distance
        SizedBox(
          height: 12 * s,
          child: Row(
            children: [
              Container(
                width: 4 * s,
                height: 1.5,
                color: EndfieldColors.ink.withValues(alpha: 0.45),
              ),
              SizedBox(width: 4 * s),
              const Expanded(
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: EndfieldColors.borderBright,
                ),
              ),
              SizedBox(width: 4 * s),
              Container(
                width: 4 * s,
                height: 1.5,
                color: EndfieldColors.ink.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),

        // 3. Coupled [Bust Probability Telemetry + Primary HIT Trigger]
        _BustProbabilityBanner(
          key: const ValueKey('match_bust_banner'),
          percent: bustPercent,
          scale: s,
          coupledToHit: true,
        ),
        GestureDetector(
          key: const ValueKey('match_hit_button'),
          behavior: HitTestBehavior.opaque,
          onTap: onDraw,
          child: SizedBox(
            height: hitHeight,
            child: ChamferPanel(
              cut: 10 * s,
              color: EndfieldColors.yellow,
              borderColor: hitBorderColor,
              borderWidth: hitBorderWidth,
              accentStripeColor: certainBust ? EndfieldColors.magenta : null,
              padding: EdgeInsets.symmetric(horizontal: 10 * s),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (extremeRisk) ...[
                    YhDiagonalStripes(
                      width: 13 * s,
                      height: 11 * s,
                      color: stripeColor,
                    ),
                    SizedBox(width: 6 * s),
                  ],
                  Icon(
                    Icons.style,
                    size: 16.5 * s,
                    color: certainBust
                        ? EndfieldColors.magenta
                        : EndfieldColors.ink,
                  ),
                  SizedBox(width: 6 * s),
                  Flexible(
                    child: Text(
                      '抽牌  HIT',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: EndfieldColors.ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5 * s,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  if (extremeRisk) ...[
                    SizedBox(width: 6 * s),
                    YhDiagonalStripes(
                      width: 13 * s,
                      height: 11 * s,
                      color: stripeColor,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bust probability telemetry badge coupled directly above the HIT button.
class _BustProbabilityBanner extends StatelessWidget {
  const _BustProbabilityBanner({
    super.key,
    required this.percent,
    this.scale = 1.0,
    this.coupledToHit = false,
  });
  final int percent;
  final double scale;
  final bool coupledToHit;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final highRisk = percent >= 50;
    final certainBust = percent >= 100;
    final bg = highRisk ? EndfieldColors.dialDark : Colors.white;
    final border = highRisk ? EndfieldColors.magenta : EndfieldColors.ink;
    final borderW = certainBust ? 1.6 : 1.3;
    final accent = highRisk ? EndfieldColors.magenta : EndfieldColors.yellow;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8 * s, vertical: 5 * s),
      decoration: BoxDecoration(
        color: bg,
        border: coupledToHit
            ? Border(
                top: BorderSide(color: border, width: borderW),
                left: BorderSide(color: border, width: borderW),
                right: BorderSide(color: border, width: borderW),
              )
            : Border.all(color: border, width: borderW),
      ),
      child: Row(
        children: [
          Container(
            width: 18 * s,
            height: 18 * s,
            color: accent,
            alignment: Alignment.center,
            child: Icon(
              Icons.warning_amber_rounded,
              size: 12 * s,
              color: highRisk ? Colors.white : EndfieldColors.ink,
            ),
          ),
          SizedBox(width: 6 * s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '爆牌概率',
                  style: TextStyle(
                    fontSize: 9.5 * s,
                    fontWeight: FontWeight.w900,
                    color: highRisk ? Colors.white : EndfieldColors.ink,
                    height: 1.05,
                  ),
                ),
                Text(
                  '不含祝福影响',
                  style: TextStyle(
                    fontSize: 8 * s,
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
              fontSize: 16 * s,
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

class _ShopPurchaseAnim {
  _ShopPurchaseAnim({
    required this.controller,
    required this.prevSlot,
    required this.prevDiscountActive,
    required this.prevPlayerGold,
    required this.prevNormalFull,
    required this.prevFreeAllPacksRemaining,
    this.prevChangePackPriceOverride,
  });

  final AnimationController controller;
  final ShopSlot prevSlot;
  final bool prevDiscountActive;
  final int prevPlayerGold;
  final bool prevNormalFull;
  final int prevFreeAllPacksRemaining;
  final int? prevChangePackPriceOverride;
}

class _WitchShopOverlay extends StatefulWidget {
  const _WitchShopOverlay({
    required this.state,
    required this.human,
    required this.controller,
    required this.animationSpeed,
    required this.onOpenBlessings,
    required this.onOpenDeck,
    this.phaseDeadline,
    this.maxWidth = 860,
    this.maxHeight = 350,
    this.scale = 1.0,
  });

  final GameState state;
  final PlayerState human;
  final MatchController controller;
  final AnimationSpeed animationSpeed;
  final VoidCallback onOpenBlessings;
  final VoidCallback onOpenDeck;
  final DateTime? phaseDeadline;
  final double maxWidth;
  final double maxHeight;
  final double scale;

  @override
  State<_WitchShopOverlay> createState() => _WitchShopOverlayState();
}

class _WitchShopOverlayState extends State<_WitchShopOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _refreshController;

  List<ShopSlot?> _refreshPrevSlots = const [];
  bool _refreshPrevDiscountActive = false;
  int _refreshPrevPlayerGold = 0;
  bool _refreshPrevNormalFull = false;
  int _refreshPrevFreeAllPacksRemaining = 0;
  int? _refreshPrevChangePackPriceOverride;
  List<int> _refreshAnimatedOrder = const [];

  final Map<int, _ShopPurchaseAnim> _purchaseAnims = <int, _ShopPurchaseAnim>{};

  @override
  void initState() {
    super.initState();
    _refreshController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.shopRefreshDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          // Only clear on completed; forward(from: 0) emits dismissed on 2nd+ run!
          if (status == AnimationStatus.completed) {
            if (!mounted) return;
            setState(() {
              _refreshPrevSlots = const [];
              _refreshAnimatedOrder = const [];
            });
          }
        });
  }

  @override
  void didUpdateWidget(covariant _WitchShopOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.animationSpeed != oldWidget.animationSpeed) {
      _refreshController.duration = MatchAnimationTimings.shopRefreshDuration(
        widget.animationSpeed,
      );
      for (final anim in _purchaseAnims.values) {
        anim.controller.duration = MatchAnimationTimings.shopPurchaseDuration(
          widget.animationSpeed,
        );
      }
    }

    final oldShop = oldWidget.human.shopState;
    final newShop = widget.human.shopState;
    if (oldShop == null ||
        newShop == null ||
        widget.state.roundNumber != oldWidget.state.roundNumber) {
      _resetTransientAnimations();
      return;
    }

    final oldNormalFull =
        oldWidget.human.blessings
            .where((b) => !BlessingCatalog.byId(b.id).isSlotlessExtra)
            .length >=
        oldWidget.state.config.maxNormalBlessings;
    final oldFreeAllPacksRemaining = oldWidget.human.remainingFreeAllPacks(
      oldWidget.state.config,
    );

    // 1. Detect shop refresh (unlocked slots play staggered diagonal wipe).
    if (newShop.refreshesDone > oldShop.refreshesDone) {
      _clearPurchaseAnims();
      final animated = <int>[];
      for (int i = 0; i < newShop.slots.length; i++) {
        final wasLocked =
            i < oldShop.slots.length &&
            oldShop.slots[i].locked &&
            !oldShop.slots[i].purchased;
        final isStillLocked =
            newShop.slots[i].locked && !newShop.slots[i].purchased;
        if (!(wasLocked && isStillLocked)) {
          animated.add(i);
        }
      }
      _refreshPrevSlots = List<ShopSlot?>.generate(
        newShop.slots.length,
        (i) => i < oldShop.slots.length ? oldShop.slots[i] : null,
      );
      _refreshPrevDiscountActive = oldShop.blessingDiscountActive;
      _refreshPrevPlayerGold = oldWidget.human.gold;
      _refreshPrevNormalFull = oldNormalFull;
      _refreshPrevFreeAllPacksRemaining = oldFreeAllPacksRemaining;
      _refreshPrevChangePackPriceOverride = oldShop.changePackPriceOverride;
      _refreshAnimatedOrder = animated;
      if (animated.isNotEmpty) {
        _refreshController.forward(from: 0.0);
      }
      return;
    }

    // 2. Detect newly purchased slot(s) for lightweight fade/shrink transition.
    final count = math.min(oldShop.slots.length, newShop.slots.length);
    for (int i = 0; i < count; i++) {
      if (!oldShop.slots[i].purchased && newShop.slots[i].purchased) {
        _startPurchaseAnim(
          slotIndex: i,
          prevSlot: oldShop.slots[i],
          prevDiscountActive: oldShop.blessingDiscountActive,
          prevPlayerGold: oldWidget.human.gold,
          prevNormalFull: oldNormalFull,
          prevFreeAllPacksRemaining: oldFreeAllPacksRemaining,
          prevChangePackPriceOverride: oldShop.changePackPriceOverride,
        );
      }
    }
  }

  void _startPurchaseAnim({
    required int slotIndex,
    required ShopSlot prevSlot,
    required bool prevDiscountActive,
    required int prevPlayerGold,
    required bool prevNormalFull,
    required int prevFreeAllPacksRemaining,
    int? prevChangePackPriceOverride,
  }) {
    _purchaseAnims.remove(slotIndex)?.controller.dispose();
    final ctrl = AnimationController(
      vsync: this,
      duration: MatchAnimationTimings.shopPurchaseDuration(
        widget.animationSpeed,
      ),
    );
    final anim = _ShopPurchaseAnim(
      controller: ctrl,
      prevSlot: prevSlot,
      prevDiscountActive: prevDiscountActive,
      prevPlayerGold: prevPlayerGold,
      prevNormalFull: prevNormalFull,
      prevFreeAllPacksRemaining: prevFreeAllPacksRemaining,
      prevChangePackPriceOverride: prevChangePackPriceOverride,
    );
    _purchaseAnims[slotIndex] = anim;
    ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (_purchaseAnims[slotIndex] == anim) {
          _purchaseAnims.remove(slotIndex);
          ctrl.dispose();
          if (mounted) setState(() {});
        }
      }
    });
    ctrl.forward(from: 0.0);
  }

  void _clearPurchaseAnims() {
    for (final anim in _purchaseAnims.values) {
      anim.controller.dispose();
    }
    _purchaseAnims.clear();
  }

  void _resetTransientAnimations() {
    _refreshController.stop();
    _refreshController.value = 0.0;
    _refreshPrevSlots = const [];
    _refreshAnimatedOrder = const [];
    _clearPurchaseAnims();
  }

  @override
  void dispose() {
    _refreshController.dispose();
    _clearPurchaseAnims();
    super.dispose();
  }

  Widget _buildCardBody({
    required ShopSlot slot,
    required int slotIndex,
    required bool discountActive,
    required int playerGold,
    required bool normalFull,
    required int freeAllPacksRemaining,
    required int freeAllPacksTotal,
    required int? changePackPriceOverride,
    required bool shopReady,
    required bool interactive,
    required double s,
    required Map<BlessingId, OwnedBlessing> ownedById,
    required Set<BlessingId> ownedIds,
  }) {
    if (slot.kind == ShopItemKind.blessing) {
      return _BlessingShopCard(
        slot: slot,
        discountActive: discountActive,
        normalDiscountPrice: widget.state.config.normalBlessingDiscountPrice,
        extraDiscountPrice: widget.state.config.extraBlessingDiscountPrice,
        playerGold: playerGold,
        normalBlessingsFull: normalFull,
        scale: s,
        onInspect: interactive
            ? () => showBlessingDetailDialog(
                context,
                BlessingCatalog.byId(slot.blessingId!),
                ownedById: ownedById,
                ownedBlessingIds: ownedIds,
                ownedLabel: '已拥有',
              )
            : () {},
        onBuy: interactive
            ? () {
                if (!shopReady) {
                  widget.controller.buyShopSlot(slotIndex);
                }
              }
            : () {},
        onToggleLock: interactive
            ? () {
                if (!shopReady) {
                  widget.controller.toggleShopSlotLock(slotIndex);
                }
              }
            : () {},
      );
    }
    return _PackShopCard(
      slot: slot,
      playerGold: playerGold,
      freeAllPacksRemaining: freeAllPacksRemaining,
      freeAllPacksTotal: freeAllPacksTotal,
      changePackPriceOverride: changePackPriceOverride,
      standardChangePackPrice: widget.state.config.changePackPrice,
      scale: s,
      onBuy: interactive
          ? () {
              if (!shopReady) {
                widget.controller.buyShopSlot(slotIndex);
              }
            }
          : () {},
      onToggleLock: interactive
          ? () {
              if (!shopReady) {
                widget.controller.toggleShopSlotLock(slotIndex);
              }
            }
          : () {},
    );
  }

  Widget _buildRawSlotCard({
    required ShopSlot slot,
    required int slotIndex,
    required bool discountActive,
    required int playerGold,
    required bool normalFull,
    required int freeAllPacksRemaining,
    required int freeAllPacksTotal,
    required int? changePackPriceOverride,
    required bool shopReady,
    required bool interactive,
    required double s,
    required Map<BlessingId, OwnedBlessing> ownedById,
    required Set<BlessingId> ownedIds,
    double stampProgress = 1.0,
  }) {
    final card = _buildCardBody(
      slot: slot,
      slotIndex: slotIndex,
      discountActive: discountActive,
      playerGold: playerGold,
      normalFull: normalFull,
      freeAllPacksRemaining: freeAllPacksRemaining,
      freeAllPacksTotal: freeAllPacksTotal,
      changePackPriceOverride: changePackPriceOverride,
      shopReady: shopReady,
      interactive: interactive && !slot.purchased,
      s: s,
      ownedById: ownedById,
      ownedIds: ownedIds,
    );
    if (slot.purchased) {
      return _ShopPurchasedSlot(
        slot: slot,
        scale: s,
        stampProgress: stampProgress,
        underlay: card,
      );
    }
    return card;
  }

  Widget _buildAnimatedSlot({
    required ShopSlot slot,
    required int slotIndex,
    required ShopState shop,
    required bool normalFull,
    required int freeAllPacksRemaining,
    required int freeAllPacksTotal,
    required double s,
    required Map<BlessingId, OwnedBlessing> ownedById,
    required Set<BlessingId> ownedIds,
  }) {
    // 1. Refresh high-contrast diagonal shutter reveal (only for unlocked slots).
    final refreshOrderIdx = _refreshController.isAnimating
        ? _refreshAnimatedOrder.indexOf(slotIndex)
        : -1;
    if (refreshOrderIdx >= 0) {
      final totalAnimated = _refreshAnimatedOrder.length;
      final staggerStep = totalAnimated <= 1 ? 0.0 : 0.09;
      final start = refreshOrderIdx * staggerStep;
      final span = (1.0 - staggerStep * (totalAnimated - 1)).clamp(0.45, 1.0);
      final prevSlot = slotIndex < _refreshPrevSlots.length
          ? _refreshPrevSlots[slotIndex]
          : null;

      return AnimatedBuilder(
        animation: _refreshController,
        builder: (context, _) {
          final localT = ((_refreshController.value - start) / span).clamp(
            0.0,
            1.0,
          );
          const swapT = 0.44;
          final showPrev = localT < swapT && prevSlot != null;
          final baseCard = showPrev
              ? _buildRawSlotCard(
                  slot: prevSlot,
                  slotIndex: slotIndex,
                  discountActive: _refreshPrevDiscountActive,
                  playerGold: _refreshPrevPlayerGold,
                  normalFull: _refreshPrevNormalFull,
                  freeAllPacksRemaining: _refreshPrevFreeAllPacksRemaining,
                  freeAllPacksTotal: freeAllPacksTotal,
                  changePackPriceOverride: _refreshPrevChangePackPriceOverride,
                  shopReady: shop.ready,
                  interactive: false,
                  s: s,
                  ownedById: ownedById,
                  ownedIds: ownedIds,
                )
              : _buildRawSlotCard(
                  slot: slot,
                  slotIndex: slotIndex,
                  discountActive: shop.blessingDiscountActive,
                  playerGold: widget.human.gold,
                  normalFull: normalFull,
                  freeAllPacksRemaining: freeAllPacksRemaining,
                  freeAllPacksTotal: freeAllPacksTotal,
                  changePackPriceOverride: shop.changePackPriceOverride,
                  shopReady: shop.ready,
                  interactive: localT >= 0.85,
                  s: s,
                  ownedById: ownedById,
                  ownedIds: ownedIds,
                );

          final revealT = showPrev
              ? 0.0
              : ((localT - swapT) / (1.0 - swapT)).clamp(0.0, 1.0);
          final settleScale = showPrev
              ? 1.0
              : 0.93 + 0.07 * Curves.easeOutBack.transform(revealT);

          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Transform.scale(
                  scale: settleScale.clamp(0.90, 1.03),
                  child: baseCard,
                ),
                if (localT > 0.0 && localT < 1.0)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _ShopRefreshShutterPainter(
                        progress: localT,
                        scale: s,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    // 2. Purchase punch + high-contrast diagonal scan wipe + industrial stamp slam.
    final purchaseAnim = _purchaseAnims[slotIndex];
    if (purchaseAnim != null && purchaseAnim.controller.isAnimating) {
      final prevCardSnapshot = _buildCardBody(
        slot: purchaseAnim.prevSlot,
        slotIndex: slotIndex,
        discountActive: purchaseAnim.prevDiscountActive,
        playerGold: purchaseAnim.prevPlayerGold,
        normalFull: purchaseAnim.prevNormalFull,
        freeAllPacksRemaining: purchaseAnim.prevFreeAllPacksRemaining,
        freeAllPacksTotal: freeAllPacksTotal,
        changePackPriceOverride: purchaseAnim.prevChangePackPriceOverride,
        shopReady: true,
        interactive: false,
        s: s,
        ownedById: ownedById,
        ownedIds: ownedIds,
      );
      final purchasedUnderlay = _buildCardBody(
        slot: slot,
        slotIndex: slotIndex,
        discountActive: shop.blessingDiscountActive,
        playerGold: widget.human.gold,
        normalFull: normalFull,
        freeAllPacksRemaining: freeAllPacksRemaining,
        freeAllPacksTotal: freeAllPacksTotal,
        changePackPriceOverride: shop.changePackPriceOverride,
        shopReady: true,
        interactive: false,
        s: s,
        ownedById: ownedById,
        ownedIds: ownedIds,
      );

      return AnimatedBuilder(
        animation: purchaseAnim.controller,
        builder: (context, _) {
          final t = purchaseAnim.controller.value;
          final punchT = (t / 0.22).clamp(0.0, 1.0);
          final punchWave = t < 0.22 ? math.sin(punchT * math.pi) : 0.0;
          final wipeT = Curves.easeInOutCubic.transform(
            ((t - 0.16) / 0.58).clamp(0.0, 1.0),
          );
          final stampT = ((t - 0.48) / 0.52).clamp(0.0, 1.0);

          return Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              _ShopPurchasedSlot(
                slot: slot,
                scale: s,
                stampProgress: stampT,
                underlay: purchasedUnderlay,
              ),
              if (wipeT < 1.0)
                IgnorePointer(
                  child: Transform.translate(
                    offset: Offset(0, -3.5 * s * punchWave),
                    child: Transform.scale(
                      scale: 1.0 + 0.032 * punchWave,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipPath(
                            clipper: _ShopDiagonalWipeClipper(progress: wipeT),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                prevCardSnapshot,
                                if (punchWave > 0.0)
                                  ColoredBox(
                                    color: EndfieldColors.yellow.withValues(
                                      alpha: 0.48 * punchWave,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (wipeT > 0.02 && wipeT < 0.98)
                            CustomPaint(
                              painter: _ShopPurchaseScanBladePainter(
                                progress: wipeT,
                                scale: s,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    // 3. Steady state.
    return _buildRawSlotCard(
      slot: slot,
      slotIndex: slotIndex,
      discountActive: shop.blessingDiscountActive,
      playerGold: widget.human.gold,
      normalFull: normalFull,
      freeAllPacksRemaining: freeAllPacksRemaining,
      freeAllPacksTotal: freeAllPacksTotal,
      changePackPriceOverride: shop.changePackPriceOverride,
      shopReady: shop.ready,
      interactive: true,
      s: s,
      ownedById: ownedById,
      ownedIds: ownedIds,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final state = widget.state;
    final human = widget.human;
    final controller = widget.controller;
    final shop = human.shopState;
    if (shop == null) return const SizedBox.shrink();

    final freeRefreshes = shop.freeRefreshesRemaining;
    final hasFreeRefresh = freeRefreshes > 0;
    final isNightMarketShop =
        hasFreeRefresh || shop.changePackPriceOverride != null;
    final refreshCost = hasFreeRefresh
        ? 0
        : state.config.refreshCostForCount(shop.refreshesDone);
    final normalBlessings = human.blessings
        .where((b) => !BlessingCatalog.byId(b.id).isSlotlessExtra)
        .toList(growable: false);
    final extraBlessings = human.blessings
        .where((b) => BlessingCatalog.byId(b.id).isSlotlessExtra)
        .toList(growable: false);
    final normalFull =
        normalBlessings.length >= state.config.maxNormalBlessings;
    final freeAllPacksTotal = state.config.quanYuanZhengZhaoFreePacksPerShop;
    final freeAllPacksRemaining = human.remainingFreeAllPacks(state.config);
    final lockedCount = shop.slots
        .where((slot) => slot.locked && !slot.purchased)
        .length;
    final permanentLimit =
        state.config.defaultPointLimit + human.permanentLimitBonus;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: widget.maxWidth,
        maxHeight: widget.maxHeight,
      ),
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
                vertical: 8 * s,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.storefront,
                    size: 15 * s,
                    color: EndfieldColors.yellow,
                  ),
                  SizedBox(width: 6 * s),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Text(
                            '巫术商店 // SHOP',
                            style: TextStyle(
                              fontSize: 14 * s,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          if (isNightMarketShop) ...[
                            SizedBox(width: 8 * s),
                            Container(
                              key: const ValueKey('shop_night_market_badge'),
                              padding: EdgeInsets.symmetric(
                                horizontal: 6 * s,
                                vertical: 2 * s,
                              ),
                              decoration: BoxDecoration(
                                color: EndfieldColors.cyanInk,
                                border: Border.all(
                                  color: EndfieldColors.cyan,
                                  width: 0.9,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ModifierIconWidget(
                                    id: RoundModifierId.nightMarket,
                                    size: 13 * s,
                                    accentColor: EndfieldColors.cyan,
                                  ),
                                  SizedBox(width: 4 * s),
                                  Text(
                                    '狂欢夜市 · 变化包${shop.changePackPriceOverride ?? 1}金',
                                    style: TextStyle(
                                      fontSize: 9.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (shop.blessingDiscountActive) ...[
                            SizedBox(width: (isNightMarketShop ? 6 : 10) * s),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: (isNightMarketShop ? 6 : 7) * s,
                                vertical: 2 * s,
                              ),
                              color: EndfieldColors.yellow,
                              child: Text(
                                isNightMarketShop
                                    ? '祝福首购特价'
                                    : '首购折扣生效：全部祝福特价（买 1 个后恢复原价）',
                                style: TextStyle(
                                  fontSize: (isNightMarketShop ? 9.5 : 10) * s,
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
                  if (widget.phaseDeadline != null) ...[
                    SizedBox(width: 8 * s),
                    PhaseCountdownChip(
                      deadline: widget.phaseDeadline!,
                      scale: s,
                    ),
                  ],
                  SizedBox(width: 8 * s),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 9 * s,
                      vertical: 3 * s,
                    ),
                    color: const Color(0xFF282F37),
                    child: Row(
                      children: [
                        Icon(
                          Icons.monetization_on,
                          size: 13 * s,
                          color: EndfieldColors.yellow,
                        ),
                        SizedBox(width: 4 * s),
                        Text(
                          '${human.gold} 金块',
                          style: TextStyle(
                            fontSize: 12.5 * s,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.yellow,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (lockedCount > 0) ...[
                    SizedBox(width: 6 * s),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6 * s,
                        vertical: 3 * s,
                      ),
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
                          Icon(
                            Icons.lock,
                            size: 11 * s,
                            color: EndfieldColors.yellow,
                          ),
                          SizedBox(width: 3 * s),
                          Text(
                            '已锁 $lockedCount',
                            style: TextStyle(
                              fontSize: 10 * s,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.yellow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(width: 8 * s),
                  EndfieldButton(
                    label: hasFreeRefresh
                        ? '刷新（免费×$freeRefreshes）'
                        : (refreshCost == 0 ? '刷新（免费）' : '刷新（$refreshCost金）'),
                    icon: Icons.refresh,
                    compact: true,
                    backgroundColor: hasFreeRefresh
                        ? EndfieldColors.cyan
                        : Colors.white,
                    foregroundColor: EndfieldColors.ink,
                    onPressed:
                        !shop.ready &&
                            human.gold >= refreshCost &&
                            !human.hasPendingInteraction
                        ? controller.refreshShop
                        : null,
                  ),
                  SizedBox(width: 8 * s),
                  EndfieldButton(
                    label: shop.ready ? '已就绪 · 等待中' : '下一轮',
                    icon: shop.ready ? Icons.hourglass_top : Icons.play_arrow,
                    compact: true,
                    onPressed: !shop.ready && !human.hasPendingInteraction
                        ? controller.shopReady
                        : null,
                  ),
                ],
              ),
            ),

            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(12 * s, 9 * s, 12 * s, 7 * s),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final slotCount = shop.slots.length;
                    final baseSlots = state.config.shopSlotCount;
                    final gap = 8 * s;
                    final fixedCardWidth =
                        slotCount < baseSlots && baseSlots > 0
                        ? (constraints.maxWidth - gap * (baseSlots - 1)) /
                              baseSlots
                        : null;
                    final ownedById = {
                      for (final b in human.blessings) b.id: b,
                    };
                    final ownedIds = ownedById.keys.toSet();
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (int i = 0; i < slotCount; i++) ...[
                          if (i > 0) SizedBox(width: gap),
                          (() {
                            final cardWidget = _buildAnimatedSlot(
                              slot: shop.slots[i],
                              slotIndex: i,
                              shop: shop,
                              normalFull: normalFull,
                              freeAllPacksRemaining: freeAllPacksRemaining,
                              freeAllPacksTotal: freeAllPacksTotal,
                              s: s,
                              ownedById: ownedById,
                              ownedIds: ownedIds,
                            );
                            return fixedCardWidth != null
                                ? SizedBox(
                                    width: fixedCardWidth,
                                    child: cardWidget,
                                  )
                                : Expanded(child: cardWidget);
                          })(),
                        ],
                      ],
                    );
                  },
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
              padding: EdgeInsets.symmetric(
                horizontal: 12 * s,
                vertical: 6 * s,
              ),
              child: Row(
                children: [
                  // 1. Permanent Limit & Extra Points
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 8 * s,
                      vertical: 3 * s,
                    ),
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
                            Icon(
                              Icons.vertical_align_top,
                              size: 10 * s,
                              color: EndfieldColors.cyan,
                            ),
                            SizedBox(width: 3 * s),
                            Text(
                              '上限',
                              style: TextStyle(
                                fontSize: 9 * s,
                                fontWeight: FontWeight.w700,
                                color: EndfieldColors.dialMuted,
                              ),
                            ),
                            SizedBox(width: 4 * s),
                            Text(
                              '$permanentLimit',
                              style: TextStyle(
                                fontSize: 10.5 * s,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 1 * s),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_circle_outline,
                              size: 10 * s,
                              color: EndfieldColors.yellow,
                            ),
                            SizedBox(width: 3 * s),
                            Text(
                              '额外',
                              style: TextStyle(
                                fontSize: 9 * s,
                                fontWeight: FontWeight.w700,
                                color: EndfieldColors.dialMuted,
                              ),
                            ),
                            SizedBox(width: 4 * s),
                            Text(
                              '+${human.permanentExtraPoints}',
                              style: TextStyle(
                                fontSize: 10.5 * s,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.yellow,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 10 * s),

                  // 2. Carrot HP Pips (survival) or Carrot Points & Live Rank card (points)
                  if (state.config.isPointsFormat)
                    Builder(
                      builder: (_) {
                        final standings =
                            PointsStandingsCalculator.rankLiveStandings(state);
                        final rank = standings.rankOf(human.id);
                        final isLeader = standings.isLeader(human.id);
                        return Container(
                          key: const ValueKey('shop_bar_points_card'),
                          padding: EdgeInsets.symmetric(
                            horizontal: 8 * s,
                            vertical: 3 * s,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: isLeader
                                  ? EndfieldColors.ink
                                  : EndfieldColors.borderBright,
                              width: isLeader ? 1.2 : 1.0,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '萝卜积分',
                                style: TextStyle(
                                  fontSize: 9 * s,
                                  fontWeight: FontWeight.w800,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                              SizedBox(height: 1.5 * s),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CarrotPointIcon(size: 12 * s),
                                  SizedBox(width: 3 * s),
                                  Text(
                                    '${human.carrotPoints}',
                                    style: TextStyle(
                                      fontSize: 12.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                      height: 1.05,
                                    ),
                                  ),
                                  SizedBox(width: 5 * s),
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 4 * s,
                                      vertical: 1 * s,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isLeader
                                          ? EndfieldColors.yellow
                                          : EndfieldColors.bgSubtle,
                                      border: isLeader
                                          ? Border.all(
                                              color: EndfieldColors.ink,
                                              width: 0.8,
                                            )
                                          : null,
                                    ),
                                    child: Text(
                                      '#$rank',
                                      style: TextStyle(
                                        fontSize: 9.5 * s,
                                        fontWeight: FontWeight.w900,
                                        color: isLeader
                                            ? EndfieldColors.ink
                                            : EndfieldColors.textSecondary,
                                        height: 1.05,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  else
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '萝卜点',
                              style: TextStyle(
                                fontSize: 9.5 * s,
                                fontWeight: FontWeight.w800,
                                color: EndfieldColors.textSecondary,
                              ),
                            ),
                            SizedBox(width: 5 * s),
                            Text(
                              '${human.hp}/${state.config.maxHp}',
                              style: TextStyle(
                                fontSize: 11 * s,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 3 * s),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int i = 0; i < state.config.maxHp; i++) ...[
                              if (i > 0) SizedBox(width: 2 * s),
                              Container(
                                width: 7 * s,
                                height: 9 * s,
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
                  SizedBox(width: 12 * s),
                  Container(
                    width: 1,
                    height: 30 * s,
                    color: EndfieldColors.borderBright,
                  ),
                  SizedBox(width: 12 * s),

                  // 3. 4 Concrete Normal Blessing Slots + Slotless Extra Blessings
                  Expanded(
                    child: GestureDetector(
                      onTap: widget.onOpenBlessings,
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '巫术祝福',
                                style: TextStyle(
                                  fontSize: 9.5 * s,
                                  fontWeight: FontWeight.w800,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                              Text(
                                '${normalBlessings.length}/${state.config.maxNormalBlessings}',
                                style: TextStyle(
                                  fontSize: 11.5 * s,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(width: 8 * s),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (
                                    int i = 0;
                                    i < state.config.maxNormalBlessings;
                                    i++
                                  ) ...[
                                    if (i > 0) SizedBox(width: 5 * s),
                                    _ShopBlessingSlotBox(
                                      owned: i < normalBlessings.length
                                          ? normalBlessings[i]
                                          : null,
                                      scale: s,
                                    ),
                                  ],
                                  if (extraBlessings.isNotEmpty) ...[
                                    SizedBox(width: 7 * s),
                                    Container(
                                      width: 1,
                                      height: 22 * s,
                                      color: EndfieldColors.yellow,
                                    ),
                                    for (final ex in extraBlessings) ...[
                                      SizedBox(width: 5 * s),
                                      _ShopBlessingSlotBox(
                                        owned: ex,
                                        isExtra: true,
                                        scale: s,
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
                  SizedBox(width: 10 * s),

                  // 4. Mini Deck Thumbnail Button
                  GestureDetector(
                    onTap: widget.onOpenDeck,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8 * s,
                        vertical: 3 * s,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: EndfieldColors.ink),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 18 * s,
                            height: 25 * s,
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
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                          SizedBox(width: 6 * s),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '牌库',
                                style: TextStyle(
                                  fontSize: 9 * s,
                                  fontWeight: FontWeight.w700,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                              Text(
                                '${human.permanentDeck.length} 张',
                                style: TextStyle(
                                  fontSize: 11.5 * s,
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

const ColorFilter _kSoldGrayscaleFilter = ColorFilter.matrix(<double>[
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
]);

/// Grayscaled original card silhouette topped with a crisp tilted YHMX stamp.
class _ShopPurchasedSlot extends StatelessWidget {
  const _ShopPurchasedSlot({
    required this.slot,
    required this.underlay,
    this.scale = 1.0,
    this.stampProgress = 1.0,
  });

  final ShopSlot slot;
  final Widget underlay;
  final double scale;
  final double stampProgress;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final isPack = slot.kind != ShopItemKind.blessing;
    final stampLabel = isPack ? '已拆封' : '已购买';
    final subCode = isPack ? 'OPENED' : 'SOLD';
    final p = stampProgress.clamp(0.0, 1.0);
    final slamScale = p < 0.72
        ? 1.40 - 0.44 * Curves.easeOutCubic.transform(p / 0.72)
        : 0.96 + 0.04 * Curves.easeOut.transform((p - 0.72) / 0.28);
    final ringAlpha = p > 0.15 && p < 0.95
        ? (1.0 - ((p - 0.15) / 0.80)) * 0.75
        : 0.0;
    final ringScale = 1.0 + 0.22 * p;

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: Opacity(
            opacity: 0.30,
            child: ColorFiltered(
              colorFilter: _kSoldGrayscaleFilter,
              child: underlay,
            ),
          ),
        ),
        if (p > 0.0)
          Center(
            child: Transform.rotate(
              angle: -0.09,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (ringAlpha > 0.01)
                    Transform.scale(
                      scale: ringScale,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14 * s,
                          vertical: 7 * s,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: EndfieldColors.yellow.withValues(
                              alpha: ringAlpha,
                            ),
                            width: 2.0 * s,
                          ),
                        ),
                        child: Text(
                          stampLabel,
                          style: TextStyle(
                            fontSize: 11 * s,
                            fontWeight: FontWeight.w900,
                            color: Colors.transparent,
                          ),
                        ),
                      ),
                    ),
                  Opacity(
                    opacity: (p / 0.35).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: slamScale,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 11 * s,
                          vertical: 5 * s,
                        ),
                        decoration: BoxDecoration(
                          color: EndfieldColors.dialDark,
                          border: Border.all(
                            color: EndfieldColors.yellow,
                            width: 1.4,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x38050812),
                              blurRadius: 8,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isPack
                                  ? Icons.inventory_2_outlined
                                  : Icons.check_circle,
                              size: 12 * s,
                              color: EndfieldColors.yellow,
                            ),
                            SizedBox(width: 4 * s),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stampLabel,
                                  style: TextStyle(
                                    fontSize: 11 * s,
                                    height: 1.05,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  subCode,
                                  style: TextStyle(
                                    fontSize: 7.5 * s,
                                    height: 1.05,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                    color: EndfieldColors.yellow,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Path _diagonalCornerPath(Size size, double c, {required bool topLeft}) {
  final w = size.width;
  final h = size.height;
  final path = Path();
  if (topLeft) {
    if (c <= 0.0) return path;
    if (c >= 2.0) return path..addRect(Rect.fromLTWH(0, 0, w, h));
    if (c <= 1.0) {
      return path
        ..moveTo(0, 0)
        ..lineTo(c * w, 0)
        ..lineTo(0, c * h)
        ..close();
    }
    final r = c - 1.0;
    return path
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, r * h)
      ..lineTo(r * w, h)
      ..lineTo(0, h)
      ..close();
  }
  if (c >= 2.0) return path;
  if (c <= 0.0) return path..addRect(Rect.fromLTWH(0, 0, w, h));
  if (c <= 1.0) {
    return path
      ..moveTo(c * w, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..lineTo(0, c * h)
      ..close();
  }
  final r = c - 1.0;
  return path
    ..moveTo(w, r * h)
    ..lineTo(w, h)
    ..lineTo(r * w, h)
    ..close();
}

/// High-contrast charcoal + signal-yellow diagonal shutter wipe for shop refresh.
class _ShopRefreshShutterPainter extends CustomPainter {
  const _ShopRefreshShutterPainter({
    required this.progress,
    required this.scale,
  });

  final double progress;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final bool sweepingIn = progress < 0.44;
    final double t = sweepingIn
        ? Curves.easeOutCubic.transform((progress / 0.44).clamp(0.0, 1.0))
        : Curves.easeInOutCubic.transform(
            ((progress - 0.44) / 0.56).clamp(0.0, 1.0),
          );
    final double c = 2.0 * t;

    canvas.drawPath(
      _diagonalCornerPath(size, c, topLeft: sweepingIn),
      Paint()
        ..color = sweepingIn
            ? EndfieldColors.dialDark
            : Color.lerp(EndfieldColors.dialDark, const Color(0xFFF6F7F5), t)!,
    );

    if (c > 0.03 && c < 1.97) {
      final p1 = c <= 1.0 ? Offset(c * w, 0) : Offset(w, (c - 1.0) * h);
      final p2 = c <= 1.0 ? Offset(0, c * h) : Offset((c - 1.0) * w, h);
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = EndfieldColors.yellow
          ..strokeWidth = 3.2 * scale,
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1.2 * scale,
      );
    }

    // Crisp diagonal light glint sweeping across the freshly revealed card.
    if (!sweepingIn && progress > 0.56 && progress < 0.96) {
      final glintT = ((progress - 0.56) / 0.40).clamp(0.0, 1.0);
      final gx = -w * 0.4 + w * 1.8 * glintT;
      final alpha = math.sin(glintT * math.pi) * 0.42;
      final beam = Path()
        ..moveTo(gx, 0)
        ..lineTo(gx + w * 0.22, 0)
        ..lineTo(gx - w * 0.14, h)
        ..lineTo(gx - w * 0.36, h)
        ..close();
      canvas.drawPath(
        beam,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ShopRefreshShutterPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.scale != scale;
}

class _ShopDiagonalWipeClipper extends CustomClipper<Path> {
  const _ShopDiagonalWipeClipper({required this.progress});

  final double progress;

  @override
  Path getClip(Size size) =>
      _diagonalCornerPath(size, 2.0 * progress, topLeft: false);

  @override
  bool shouldReclip(covariant _ShopDiagonalWipeClipper oldClipper) =>
      oldClipper.progress != progress;
}

class _ShopPurchaseScanBladePainter extends CustomPainter {
  const _ShopPurchaseScanBladePainter({
    required this.progress,
    required this.scale,
  });

  final double progress;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = 2.0 * progress;
    if (w <= 0 || h <= 0 || c <= 0.02 || c >= 1.98) return;
    final p1 = c <= 1.0 ? Offset(c * w, 0) : Offset(w, (c - 1.0) * h);
    final p2 = c <= 1.0 ? Offset(0, c * h) : Offset((c - 1.0) * w, h);
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = EndfieldColors.dialDark
        ..strokeWidth = 4.6 * scale,
    );
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = EndfieldColors.yellow
        ..strokeWidth = 2.4 * scale,
    );
  }

  @override
  bool shouldRepaint(covariant _ShopPurchaseScanBladePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.scale != scale;
}

class _ShopLockToggle extends StatelessWidget {
  const _ShopLockToggle({
    required this.locked,
    required this.onTap,
    this.scale = 1.0,
  });

  final bool locked;
  final VoidCallback onTap;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 4.5 * s, vertical: 1.5 * s),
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
              size: 9.5 * s,
              color: EndfieldColors.ink,
            ),
            SizedBox(width: 2 * s),
            Text(
              locked ? '已锁' : '锁定',
              style: TextStyle(
                fontSize: 8.5 * s,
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
    this.scale = 1.0,
  });

  final OwnedBlessing? owned;
  final bool isExtra;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final item = owned;
    if (item == null) {
      return Container(
        width: 28 * s,
        height: 28 * s,
        decoration: BoxDecoration(
          color: const Color(0xFFE7EAED),
          border: Border.all(color: const Color(0xFFB5BDC5), width: 1.0),
        ),
        child: Center(
          child: Icon(Icons.add, size: 11 * s, color: const Color(0xFF9AA3AD)),
        ),
      );
    }

    final def = BlessingCatalog.byId(item.id);
    final chosenSuit = item.chosenSuit;
    final tooltipMessage = chosenSuit == null
        ? '${def.name}：${def.description}'
        : '${def.name}：${def.description}（已选：${chosenSuit.label}${chosenSuit.symbol}）';
    return Tooltip(
      message: tooltipMessage,
      child: Container(
        key: ValueKey('shop_blessing_slot_${item.id.name}'),
        width: 28 * s,
        height: 28 * s,
        decoration: BoxDecoration(
          color: isExtra ? EndfieldColors.dialDark : Colors.white,
          border: Border.all(
            color: isExtra ? EndfieldColors.yellow : EndfieldColors.ink,
            width: isExtra ? 1.5 : 1.0,
          ),
        ),
        child: Center(
          child: BlessingIconWidget(
            id: def.id,
            size: 22 * s,
            accentColor: EndfieldColors.archetypeColor(def.archetype),
            isExtra: isExtra,
          ),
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
    required this.onInspect,
    required this.onBuy,
    required this.onToggleLock,
    this.scale = 1.0,
  });

  final ShopSlot slot;
  final bool discountActive;
  final int normalDiscountPrice;
  final int extraDiscountPrice;
  final int playerGold;
  final bool normalBlessingsFull;
  final VoidCallback onInspect;
  final VoidCallback onBuy;
  final VoidCallback onToggleLock;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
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
    final archColor = isExtra
        ? EndfieldColors.yellow
        : EndfieldColors.archetypeColor(def.archetype);

    return Container(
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
            padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 3.5 * s),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 10.5 * s,
                  color: isExtra ? EndfieldColors.yellow : Colors.white,
                ),
                SizedBox(width: 3 * s),
                Expanded(
                  child: Text(
                    isExtra ? '附加·不占格' : def.archetype.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9 * s,
                      fontWeight: FontWeight.w900,
                      color: isExtra
                          ? EndfieldColors.yellow
                          : EndfieldColors.dialInk,
                    ),
                  ),
                ),
                if (!slot.purchased) ...[
                  SizedBox(width: 3 * s),
                  _ShopLockToggle(
                    locked: slot.locked,
                    scale: s,
                    onTap: onToggleLock,
                  ),
                ],
                if (discountActive && !slot.purchased) ...[
                  SizedBox(width: 3 * s),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 4 * s,
                      vertical: 1 * s,
                    ),
                    color: EndfieldColors.yellow,
                    child: Text(
                      '折',
                      style: TextStyle(
                        fontSize: 8.5 * s,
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
            child: GestureDetector(
              key: ValueKey('shop_blessing_body_${def.id.name}'),
              onTap: onInspect,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: EdgeInsets.fromLTRB(8 * s, 5 * s, 8 * s, 4 * s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        BlessingIconWidget(
                          id: def.id,
                          size: 30 * s,
                          accentColor: EndfieldColors.archetypeColor(
                            def.archetype,
                          ),
                          isExtra: isExtra,
                        ),
                        SizedBox(width: 7 * s),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                def.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13 * s,
                                  fontWeight: FontWeight.w900,
                                  color: isExtra
                                      ? Colors.white
                                      : EndfieldColors.ink,
                                ),
                              ),
                              if (def.isExpanded) ...[
                                SizedBox(height: 2 * s),
                                ReverieBadge(
                                  key: ValueKey(
                                    'shop_blessing_reverie_${def.id.name}',
                                  ),
                                  fontSize: 8 * s,
                                  horizontalPadding: 4 * s,
                                  verticalPadding: 0.8 * s,
                                  onDark: isExtra,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4 * s),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(
                          def.description,
                          style: TextStyle(
                            fontSize: 10.5 * s,
                            color: isExtra
                                ? EndfieldColors.dialMuted
                                : EndfieldColors.textBody,
                            height: 1.28,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(6 * s, 0, 6 * s, 6 * s),
            child: GestureDetector(
              onTap: buyable ? onBuy : null,
              child: Container(
                padding: EdgeInsets.symmetric(vertical: 5 * s),
                alignment: Alignment.center,
                color: slot.purchased
                    ? EndfieldColors.bgSubtle
                    : (buyable
                          ? EndfieldColors.yellow
                          : EndfieldColors.bgSubtle),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (slot.purchased)
                      Text(
                        '---',
                        style: TextStyle(
                          fontSize: 11 * s,
                          fontWeight: FontWeight.w800,
                          color: EndfieldColors.textMuted,
                        ),
                      )
                    else if (blockedByCap)
                      Text(
                        '槽位已满',
                        style: TextStyle(
                          fontSize: 11 * s,
                          fontWeight: FontWeight.w800,
                          color: EndfieldColors.magenta,
                        ),
                      )
                    else ...[
                      if (discountActive) ...[
                        Text(
                          '${slot.basePrice}',
                          style: TextStyle(
                            fontSize: 10 * s,
                            decoration: TextDecoration.lineThrough,
                            color: buyable
                                ? EndfieldColors.textSecondary
                                : EndfieldColors.textMuted,
                          ),
                        ),
                        SizedBox(width: 4 * s),
                      ],
                      Text(
                        '$price 金块',
                        style: TextStyle(
                          fontSize: 11.5 * s,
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
    );
  }
}

class _PackShopCard extends StatelessWidget {
  const _PackShopCard({
    required this.slot,
    required this.playerGold,
    required this.onBuy,
    required this.onToggleLock,
    this.freeAllPacksRemaining = 0,
    this.freeAllPacksTotal = 2,
    this.changePackPriceOverride,
    this.standardChangePackPrice = 2,
    this.scale = 1.0,
  });

  final ShopSlot slot;
  final int playerGold;
  final VoidCallback onBuy;
  final VoidCallback onToggleLock;
  final int freeAllPacksRemaining;
  final int freeAllPacksTotal;
  final int? changePackPriceOverride;
  final int standardChangePackPrice;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final isChange = slot.kind == ShopItemKind.changePack;
    final isFreeAll = !isChange && freeAllPacksRemaining > 0 && !slot.purchased;
    final isNightMarketChange =
        isChange && changePackPriceOverride != null && !slot.purchased;
    final price = isChange && changePackPriceOverride != null
        ? changePackPriceOverride!
        : slot.effectivePrice(
            blessingDiscountActive: false,
            normalDiscount: 0,
            extraDiscount: 0,
            freeCardPackActive: freeAllPacksRemaining > 0,
          );
    final canAfford = playerGold >= price;
    final buyable = !slot.purchased && canAfford;
    final isLocked = slot.locked && !slot.purchased;

    final bandColor = isChange ? EndfieldColors.magenta : EndfieldColors.cyan;
    final bandInk = isChange ? Colors.white : EndfieldColors.ink;
    final title = isChange
        ? slot.changePackType!.label
        : slot.cardPackType!.label;
    final desc = isChange
        ? slot.changePackType!.description
        : slot.cardPackType!.description;
    final badgeText = isChange ? '变化·7选1' : '牌包·3选1';

    return Container(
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
            padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 3.5 * s),
            child: Row(
              children: [
                YhDiagonalStripes(width: 10 * s, height: 8 * s, color: bandInk),
                SizedBox(width: 4 * s),
                Expanded(
                  child: Text(
                    badgeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9 * s,
                      fontWeight: FontWeight.w900,
                      color: bandInk,
                    ),
                  ),
                ),
                if (!slot.purchased) ...[
                  SizedBox(width: 3 * s),
                  _ShopLockToggle(
                    locked: slot.locked,
                    scale: s,
                    onTap: onToggleLock,
                  ),
                ],
              ],
            ),
          ),
          Container(height: 1.5, color: EndfieldColors.ink),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(8 * s, 7 * s, 8 * s, 6 * s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PackIconWidget(
                        cardPackType: slot.cardPackType,
                        isChange: isChange,
                        size: 38 * s,
                      ),
                      SizedBox(width: 6 * s),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5 * s,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 5 * s),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            desc,
                            style: TextStyle(
                              fontSize: 10 * s,
                              color: EndfieldColors.textBody,
                              height: 1.3,
                            ),
                          ),
                          if (isFreeAll) ...[
                            SizedBox(height: 6 * s),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6 * s,
                                vertical: 4 * s,
                              ),
                              decoration: const BoxDecoration(
                                color: Color(0x14007A8C),
                                border: Border(
                                  left: BorderSide(
                                    color: EndfieldColors.cyanInk,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              child: Text(
                                '全员征召（剩 $freeAllPacksRemaining/$freeAllPacksTotal）\n展示的 3 张牌全部入库',
                                style: TextStyle(
                                  fontSize: 9.5 * s,
                                  fontWeight: FontWeight.w800,
                                  color: EndfieldColors.cyanInk,
                                  height: 1.28,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(6 * s, 0, 6 * s, 6 * s),
            child: GestureDetector(
              onTap: buyable ? onBuy : null,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 4 * s,
                  vertical: 5 * s,
                ),
                alignment: Alignment.center,
                color: slot.purchased
                    ? EndfieldColors.bgSubtle
                    : (isFreeAll
                          ? EndfieldColors.yellow
                          : (buyable
                                ? EndfieldColors.dialDark
                                : EndfieldColors.bgSubtle)),
                child: isFreeAll
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${slot.basePrice}',
                              style: TextStyle(
                                fontSize: 10 * s,
                                fontWeight: FontWeight.w800,
                                decoration: TextDecoration.lineThrough,
                                decorationColor: EndfieldColors.textSecondary,
                                color: EndfieldColors.textSecondary,
                              ),
                            ),
                            SizedBox(width: 4 * s),
                            Text(
                              '0 金 · 全拿',
                              style: TextStyle(
                                fontSize: 11 * s,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                          ],
                        ),
                      )
                    : (isNightMarketChange && price < standardChangePackPrice
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$standardChangePackPrice',
                                    style: TextStyle(
                                      fontSize: 9.5 * s,
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: EndfieldColors.dialMuted,
                                      color: EndfieldColors.dialMuted,
                                    ),
                                  ),
                                  SizedBox(width: 4 * s),
                                  Text(
                                    '$price 金块 · 夜市特价',
                                    style: TextStyle(
                                      fontSize: 10.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: buyable
                                          ? EndfieldColors.yellow
                                          : EndfieldColors.magenta,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Text(
                              slot.purchased ? '---' : '$price 金块 · 开启',
                              style: TextStyle(
                                fontSize: 11 * s,
                                fontWeight: FontWeight.w900,
                                color: slot.purchased
                                    ? EndfieldColors.textMuted
                                    : (buyable
                                          ? bandColor
                                          : EndfieldColors.magenta),
                              ),
                            )),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _buildRightRailFeed({
  required GameState state,
  required PlayerState human,
  required AnimationSpeed animationSpeed,
  double scale = 1.0,
}) {
  final s = scale;
  final activeEvent = state.activePlaybackEvent;
  if (activeEvent != null && activeEvent.timing != TriggerTiming.cardDraw) {
    return AnimatedSwitcher(
      duration: MatchAnimationTimings.triggerCardSwitchDuration(animationSpeed),
      child: _TriggerPlaybackCard(
        key: ValueKey(activeEvent.id),
        event: activeEvent,
        playbackEffectApplied: state.playbackEffectApplied,
        isLocalSelf: activeEvent.playerId == human.id,
        scale: s,
      ),
    );
  }
  if (state.phase == GamePhase.settlingEffects &&
      state.activeSettlementBanner != null) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(8 * s, 6 * s, 8 * s, 7 * s),
      decoration: BoxDecoration(
        color: EndfieldColors.dialSurface,
        border: Border.all(color: EndfieldColors.yellow, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome,
                size: 11 * s,
                color: EndfieldColors.yellow,
              ),
              SizedBox(width: 4 * s),
              Text(
                '结算触发 // SETTLE',
                style: TextStyle(
                  fontSize: 9 * s,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                  color: EndfieldColors.yellow,
                ),
              ),
            ],
          ),
          SizedBox(height: 3 * s),
          Text(
            state.activeSettlementBanner!,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5 * s,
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
      padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 4 * s),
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
        style: TextStyle(
          fontSize: 9.5 * s,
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
  const _TriggerPlaybackCard({
    super.key,
    required this.event,
    this.playbackEffectApplied = true,
    this.isLocalSelf = false,
    this.scale = 1.0,
  });

  final TriggerEvent event;
  final bool playbackEffectApplied;
  final bool isLocalSelf;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final station = TabletopBoard.stationMeta[event.seatIndex % 4];
    final hideBlindRevealEffects =
        MatchAnimationTimings.isBlindSeatRevealEvent(event) &&
        !playbackEffectApplied;
    final visibleEffects = hideBlindRevealEffects
        ? <TriggerEffectItem>[
            TriggerEffectItem(
              icon: TriggerEffectIcon.card,
              label: isLocalSelf ? '向全桌公开本轮手牌' : '翻开暗置手牌，揭晓真实点数...',
            ),
          ]
        : event.effects;
    final accentColor = switch (event.timing) {
      TriggerTiming.bust => EndfieldColors.magenta,
      TriggerTiming.bustPrevention => EndfieldColors.yellow,
      _ =>
        event.enchantment == CardEnchantment.ember
            ? EndfieldColors.enchantmentColor(CardEnchantment.ember)
            : (event.modifierId != null || event.enchantment != null
                  ? EndfieldColors.cyan
                  : EndfieldColors.yellow),
    };

    final headerIcon = switch (event.timing) {
      TriggerTiming.bust => Icons.warning_amber_rounded,
      TriggerTiming.bustPrevention => Icons.shield,
      _ =>
        event.enchantment != null
            ? Icons.auto_fix_high
            : (event.modifierId != null ? Icons.bolt : Icons.auto_awesome),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Separated Header Block (Name + Trigger Subtitle)
        Container(
          padding: EdgeInsets.fromLTRB(7 * s, 5 * s, 7 * s, 5 * s),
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
                  size: 26 * s,
                  accentColor: accentColor,
                )
              else if (event.enchantment != null)
                EnchantmentIconWidget(
                  enchantment: event.enchantment!,
                  width: 20 * s,
                  height: 26 * s,
                )
              else if (event.modifierId != null)
                ModifierIconWidget(
                  id: event.modifierId!,
                  size: 26 * s,
                  accentColor: accentColor,
                )
              else
                Container(
                  width: 22 * s,
                  height: 22 * s,
                  color: accentColor,
                  alignment: Alignment.center,
                  child: Icon(
                    headerIcon,
                    size: 13.5 * s,
                    color: event.timing == TriggerTiming.bust
                        ? Colors.white
                        : EndfieldColors.ink,
                  ),
                ),
              SizedBox(width: 6 * s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 3 * s,
                            vertical: 0.5 * s,
                          ),
                          color: station.$2,
                          child: Text(
                            station.$1,
                            style: TextStyle(
                              fontSize: 7.5 * s,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                        SizedBox(width: 4 * s),
                        Expanded(
                          child: Text(
                            event.sourceName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11 * s,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 1.5 * s),
                    Text(
                      '${event.playerName} · ${event.sourceSubtitle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5 * s,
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
        for (final item in visibleEffects) ...[
          SizedBox(height: 2 * s),
          _TriggerEffectRow(item: item, scale: s),
        ],
      ],
    );
  }
}

class _TriggerEffectRow extends StatelessWidget {
  const _TriggerEffectRow({required this.item, this.scale = 1.0});

  final TriggerEffectItem item;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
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
      TriggerEffectIcon.card => (Icons.style, Colors.white, EndfieldColors.ink),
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
      padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 3.5 * s),
      decoration: BoxDecoration(
        color: EndfieldColors.dialSurface,
        border: Border.all(color: const Color(0x38E7F2FF), width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            width: 14 * s,
            height: 14 * s,
            color: iconBg,
            alignment: Alignment.center,
            child: Icon(icon, size: 10 * s, color: iconFg),
          ),
          SizedBox(width: 6 * s),
          Expanded(
            child: Text(
              item.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5 * s,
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

/// Compact spectator card shown in the lower-right rail once the local player is eliminated.
class _SpectatorNoticeCard extends StatelessWidget {
  const _SpectatorNoticeCard({required this.onLeave, this.scale = 1.0});

  final VoidCallback onLeave;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Container(
      padding: EdgeInsets.all(8 * s),
      decoration: BoxDecoration(
        color: EndfieldColors.dialDark,
        border: Border.all(color: EndfieldColors.ink, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 12 * s,
                color: EndfieldColors.yellow,
              ),
              SizedBox(width: 5 * s),
              Expanded(
                child: Text(
                  '观战中 // SPECTATING',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10 * s,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.yellow,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 4 * s),
          Text(
            '你已被淘汰，可继续观看剩余对局或随时离场。',
            style: TextStyle(
              fontSize: 9.5 * s,
              color: Colors.white,
              height: 1.25,
            ),
          ),
          SizedBox(height: 7 * s),
          EndfieldButton(
            label: '离开对局',
            icon: Icons.logout,
            compact: true,
            backgroundColor: EndfieldColors.magenta,
            foregroundColor: Colors.white,
            onPressed: onLeave,
          ),
        ],
      ),
    );
  }
}

class _BattleLogDialog extends StatefulWidget {
  const _BattleLogDialog({required this.state, this.localPlayerId});

  final GameState state;
  final String? localPlayerId;

  @override
  State<_BattleLogDialog> createState() => _BattleLogDialogState();
}

class _BattleLogDialogState extends State<_BattleLogDialog> {
  bool _copied = false;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyDetailedLog() async {
    final report = MatchLogExporter.buildDetailedLog(
      widget.state,
      localPlayerId: widget.localPlayerId,
      appVersion: AppInfo.fullVersion,
    );
    await Clipboard.setData(ClipboardData(text: report));
    if (!mounted) return;
    _copiedResetTimer?.cancel();
    setState(() => _copied = true);
    _copiedResetTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final logs = widget.state.battleLog;
    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final logMaxW = isTablet
        ? (screen.width * 0.62).clamp(540.0, 780.0)
        : 540.0;
    final logMaxH = isTablet
        ? (screen.height * 0.68).clamp(320.0, 540.0)
        : 320.0;
    final textScale = isTablet ? 1.12 : 1.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: logMaxW, maxHeight: logMaxH),
        child: Container(
          color: EndfieldColors.bgPanelLight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '战局日志 // TELEMETRY LOG',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5 * textScale,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _copyDetailedLog,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 9 * textScale,
                          vertical: 4 * textScale,
                        ),
                        color: _copied
                            ? EndfieldColors.emerald
                            : EndfieldColors.yellow,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _copied ? Icons.check : Icons.content_copy,
                              size: 12 * textScale,
                              color: _copied
                                  ? Colors.white
                                  : EndfieldColors.ink,
                            ),
                            SizedBox(width: 4 * textScale),
                            Text(
                              _copied ? '已复制详细日志' : '导出详细日志',
                              style: TextStyle(
                                fontSize: 11 * textScale,
                                fontWeight: FontWeight.w900,
                                color: _copied
                                    ? Colors.white
                                    : EndfieldColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.white,
                      ),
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
                    final isSubEntry = entry.startsWith('  ↳ ');
                    return Padding(
                      padding: EdgeInsets.only(
                        top: isSubEntry ? 1 : 2,
                        bottom: 2,
                        left: isSubEntry ? 8 : 0,
                      ),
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
                            fontSize: (isSubEntry ? 10.8 : 11.5) * textScale,
                            fontWeight: isHeader
                                ? FontWeight.w900
                                : FontWeight.w500,
                            color: isHeader
                                ? EndfieldColors.ink
                                : (isSubEntry
                                      ? EndfieldColors.textSecondary
                                      : EndfieldColors.textBody),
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
    );
  }
}
