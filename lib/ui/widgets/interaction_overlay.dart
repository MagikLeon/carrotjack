import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/shop_model.dart';
import '../../engine/rules/blessing_effects.dart';
import '../../engine/rules/score_calculator.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import 'phase_countdown_chip.dart';
import 'playing_card_widget.dart';
import 'wushu_icon.dart';

/// Unified YHMX sharp-paper modal handling all 5 human interactive choices:
/// 回溯(保留/丢弃), 入伍检查(3选1), 选花色, 卡包(3选1), 卡牌变化(同屏同时选效果+选牌).
class InteractionOverlay extends StatelessWidget {
  const InteractionOverlay({
    super.key,
    required this.interaction,
    required this.player,
    required this.gameState,
    required this.controller,
    this.phaseDeadline,
  });

  final PendingInteraction interaction;
  final PlayerState player;
  final GameState gameState;
  final MatchController controller;
  final DateTime? phaseDeadline;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final s = isTablet
        ? math.min(screen.width / 860.0, screen.height / 460.0).clamp(1.0, 1.26)
        : 1.0;
    final isSimultaneousChange =
        interaction.kind == PendingInteractionKind.chooseChangeCardAndEffect;
    final maxW = isSimultaneousChange
        ? (isTablet ? (screen.width * 0.84).clamp(780.0, 1040.0) : 780.0)
        : (isTablet ? (screen.width * 0.74).clamp(660.0, 880.0) : 660.0);
    final maxH = isSimultaneousChange
        ? (isTablet ? (screen.height * 0.76).clamp(360.0, 560.0) : 360.0)
        : (isTablet ? (screen.height * 0.66).clamp(330.0, 480.0) : 330.0);

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: 18 * s, vertical: 12 * s),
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // YHMX dark graphite header strip
              Container(
                color: EndfieldColors.dialDark,
                padding: EdgeInsets.symmetric(
                  horizontal: 14 * s,
                  vertical: 9 * s,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 5 * s,
                      height: 20 * s,
                      color: EndfieldColors.yellow,
                    ),
                    SizedBox(width: 10 * s),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            interaction.title,
                            style: TextStyle(
                              fontSize: 14.5 * s,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            interaction.subtitle,
                            style: TextStyle(
                              fontSize: 10.5 * s,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (phaseDeadline != null) ...[
                      SizedBox(width: 8 * s),
                      PhaseCountdownChip(deadline: phaseDeadline!, scale: s),
                    ],
                    if (isSimultaneousChange) ...[
                      SizedBox(width: 8 * s),
                      EndfieldButton(
                        label: '放弃变化',
                        compact: true,
                        backgroundColor: EndfieldColors.magenta,
                        foregroundColor: Colors.white,
                        onPressed: () => controller.resolveChange(skip: true),
                      ),
                    ],
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: EdgeInsets.all(14 * s),
                  child: _buildBody(s),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(double s) {
    switch (interaction.kind) {
      case PendingInteractionKind.retrospectDiscard:
        final card = interaction.cardCandidates.first;
        final limit = player.pointLimit(gameState.config.defaultPointLimit);
        final spadeBonus = ScoreCalculator.spadeBonusForModifier(
          gameState.activeRoundModifier,
        );
        final caiJunDrop =
            player.hasBlessing(BlessingId.caiJun) && player.hand.length >= 3
            ? player.hand.first
            : null;
        final keepPreview = BlessingEffects.previewDrawOutcome(
          player: player,
          card: card,
          defaultPointLimit: gameState.config.defaultPointLimit,
          includeBustHooks: false,
          cardAlreadyRevealed: true,
          spadeBonusPerCard: spadeBonus,
        );
        final hookPreview = keepPreview.isBusted
            ? BlessingEffects.previewDrawOutcome(
                player: player,
                card: card,
                defaultPointLimit: gameState.config.defaultPointLimit,
                includeBustHooks: true,
                cardAlreadyRevealed: true,
                spadeBonusPerCard: spadeBonus,
              )
            : null;
        final savedByColossus =
            hookPreview?.outcome == BustPreviewKind.savedByColossusOverstep;
        final discardSim = ScoreCalculator.evaluate(
          hand: player.hand,
          pointLimit: limit,
          pointAdjustment: player.roundPointAdjustment,
          sevenTransgressionCount: player.sevenTransgressionCount,
          spadeBonusPerCard: spadeBonus,
        );
        final previewPoints = savedByColossus
            ? hookPreview!.points
            : keepPreview.points;
        final previewLimit = savedByColossus
            ? hookPreview!.pointLimit
            : keepPreview.pointLimit;
        final limitDelta = previewLimit - limit;
        final limitDeltaText = limitDelta > 0
            ? '上限 +$limitDelta'
            : (limitDelta < 0 ? '上限 $limitDelta' : null);
        final keepNotes = <String>[
          ?limitDeltaText,
          if (savedByColossus)
            '触发巨像越界 · 强制停牌'
          else if (keepPreview.isBusted)
            '将触发爆牌！'
          else if (keepPreview.sevenTransgressionTriggered)
            '触发 7的僭越',
        ];
        final keepPreviewText = keepNotes.isEmpty
            ? '若保留：点数变为 $previewPoints / $previewLimit'
            : '若保留：点数变为 $previewPoints / $previewLimit（${keepNotes.join(' · ')}）';
        final keepPreviewColor = savedByColossus
            ? EndfieldColors.cyanInk
            : (keepPreview.isBusted
                  ? EndfieldColors.magenta
                  : EndfieldColors.emerald);
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PlayingCardWidget(card: card, width: 84 * s, height: 118 * s),
            SizedBox(width: 24 * s),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    keepPreviewText,
                    style: TextStyle(
                      fontSize: 13 * s,
                      fontWeight: FontWeight.w900,
                      color: keepPreviewColor,
                    ),
                  ),
                  if (caiJunDrop != null) ...[
                    SizedBox(height: 4 * s),
                    Text(
                      '（裁军将弃置首张手牌 ${caiJunDrop.suit.symbol}${caiJunDrop.displayLabel}）',
                      style: TextStyle(
                        fontSize: 11 * s,
                        fontWeight: FontWeight.w700,
                        color: EndfieldColors.textSecondary,
                      ),
                    ),
                  ],
                  if (discardSim.isBusted) ...[
                    SizedBox(height: 4 * s),
                    Text(
                      '若丢弃：当前点数 ${discardSim.currentPoints} / $limit（仍将触发爆牌！）',
                      style: TextStyle(
                        fontSize: 11.5 * s,
                        fontWeight: FontWeight.w800,
                        color: EndfieldColors.magenta,
                      ),
                    ),
                  ],
                  SizedBox(height: 14 * s),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EndfieldButton(
                        label: '保留入手',
                        icon: Icons.check,
                        backgroundColor: EndfieldColors.yellow,
                        foregroundColor: EndfieldColors.ink,
                        onPressed: () =>
                            controller.resolveRetrospect(discard: false),
                      ),
                      SizedBox(width: 12 * s),
                      EndfieldButton(
                        label: '回溯丢弃',
                        icon: Icons.undo,
                        backgroundColor: EndfieldColors.dialDark,
                        foregroundColor: Colors.white,
                        onPressed: () =>
                            controller.resolveRetrospect(discard: true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );

      case PendingInteractionKind.enlistmentInspect:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final c in interaction.cardCandidates)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 10 * s),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlayingCardWidget(
                      card: c,
                      width: 82 * s,
                      height: 116 * s,
                      onTap: () => controller.resolveEnlistment(c.id),
                    ),
                    SizedBox(height: 8 * s),
                    EndfieldButton(
                      label: '抽这张',
                      compact: true,
                      onPressed: () => controller.resolveEnlistment(c.id),
                    ),
                  ],
                ),
              ),
          ],
        );

      case PendingInteractionKind.chooseBlessingSuit:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final suit in CardSuit.values) ...[
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6 * s),
                  child: GestureDetector(
                    onTap: () => controller.resolveBlessingSuit(suit),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: 16 * s),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: EndfieldColors.ink,
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            suit.symbol,
                            style: TextStyle(
                              fontSize: 32 * s,
                              color: suit.isRed
                                  ? EndfieldColors.magenta
                                  : EndfieldColors.ink,
                            ),
                          ),
                          SizedBox(height: 4 * s),
                          Text(
                            suit.label,
                            style: TextStyle(
                              fontSize: 14 * s,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                          SizedBox(height: 2 * s),
                          Text(
                            '牌库已有 ${player.permanentDeck.where((c) => c.matchesSuit(suit)).length} 张',
                            style: TextStyle(
                              fontSize: 10.5 * s,
                              color: EndfieldColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

      case PendingInteractionKind.choosePackCard:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final c in interaction.cardCandidates)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12 * s),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PlayingCardWidget(
                          card: c,
                          width: 80 * s,
                          height: 112 * s,
                          onTap: () => controller.resolvePackCard(c.id),
                        ),
                        SizedBox(height: 6 * s),
                        EndfieldButton(
                          label: '收入牌库',
                          compact: true,
                          onPressed: () => controller.resolvePackCard(c.id),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            SizedBox(height: 10 * s),
            EndfieldButton(
              label: '跳过不拿',
              compact: true,
              backgroundColor: Colors.white,
              foregroundColor: EndfieldColors.textSecondary,
              borderColor: EndfieldColors.borderBright,
              onPressed: () => controller.resolvePackCard(null),
            ),
          ],
        );

      case PendingInteractionKind.chooseChangeCardAndEffect:
        return _SimultaneousChangeBody(
          interaction: interaction,
          player: player,
          scale: s,
          onConfirm: (cardId, optionId) => controller.resolveChange(
            targetCardId: cardId,
            optionId: optionId,
          ),
        );
    }
  }
}

/// Clean YHMX 2-column simultaneous picker: Left = 4 change effects, Right = up to 7 deck cards.
class _SimultaneousChangeBody extends StatefulWidget {
  const _SimultaneousChangeBody({
    required this.interaction,
    required this.player,
    required this.onConfirm,
    this.scale = 1.0,
  });

  final PendingInteraction interaction;
  final PlayerState player;
  final void Function(String cardId, String optionId) onConfirm;
  final double scale;

  @override
  State<_SimultaneousChangeBody> createState() =>
      _SimultaneousChangeBodyState();
}

class _SimultaneousChangeBodyState extends State<_SimultaneousChangeBody> {
  String? _selectedOptionId;
  String? _selectedCardId;

  String? _firstEnabledOptionId(List<ChangeOption> options) {
    return options.where((o) => !o.isDisabled).firstOrNull?.id;
  }

  @override
  void initState() {
    super.initState();
    _selectedOptionId = _firstEnabledOptionId(widget.interaction.changeOptions);
    if (widget.interaction.cardCandidates.isNotEmpty) {
      _selectedCardId = widget.interaction.cardCandidates.first.id;
    }
  }

  @override
  void didUpdateWidget(covariant _SimultaneousChangeBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final options = widget.interaction.changeOptions;
    final currentOpt = options
        .where((o) => o.id == _selectedOptionId)
        .firstOrNull;
    if (currentOpt == null || currentOpt.isDisabled) {
      _selectedOptionId = _firstEnabledOptionId(options);
    }
    final cards = widget.interaction.cardCandidates;
    if (!cards.any((c) => c.id == _selectedCardId)) {
      _selectedCardId = cards.firstOrNull?.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.interaction.changeOptions;
    final cards = widget.interaction.cardCandidates;
    final topRow = cards.take(4).toList();
    final bottomRow = cards.skip(4).toList();

    final suitCounts = {
      for (final s in CardSuit.values)
        s: widget.player.permanentDeck.where((c) => c.matchesSuit(s)).length,
    };

    final selectedOption = options
        .where((o) => o.id == _selectedOptionId)
        .firstOrNull;
    final selectedCard = cards
        .where((c) => c.id == _selectedCardId)
        .firstOrNull;
    final canConfirm =
        selectedOption != null &&
        !selectedOption.isDisabled &&
        selectedCard != null;
    final compactOptions = options.length >= 5;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left Column: Change Effect Options (4 or 5 options)
        SizedBox(
          width: 212 * widget.scale,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '01 · 选择变化效果（${options.length}选1）',
                style: TextStyle(
                  fontSize: 11 * widget.scale,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.textSecondary,
                ),
              ),
              SizedBox(height: 6 * widget.scale),
              Expanded(
                child: ListView.separated(
                  itemCount: options.length,
                  separatorBuilder: (_, _) => SizedBox(
                    height: (compactOptions ? 4.5 : 6) * widget.scale,
                  ),
                  itemBuilder: (_, idx) {
                    final opt = options[idx];
                    final disabled = opt.isDisabled;
                    final active = !disabled && opt.id == _selectedOptionId;
                    final isDelete = opt.kind == ChangeEffectKind.deleteCard;
                    return GestureDetector(
                      key: ValueKey('change_option_${opt.id}'),
                      onTap: disabled
                          ? null
                          : () => setState(() => _selectedOptionId = opt.id),
                      child: Opacity(
                        opacity: disabled ? 0.62 : 1.0,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 9 * widget.scale,
                            vertical: (compactOptions ? 6 : 8) * widget.scale,
                          ),
                          decoration: BoxDecoration(
                            color: disabled
                                ? EndfieldColors.bgSubtle
                                : (active
                                      ? (isDelete
                                            ? EndfieldColors.magenta
                                            : EndfieldColors.yellow)
                                      : Colors.white),
                            border: Border.all(
                              color: disabled
                                  ? EndfieldColors.border
                                  : (active
                                        ? EndfieldColors.ink
                                        : EndfieldColors.borderBright),
                              width: active ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              ChangeEffectIconWidget(
                                option: opt,
                                size: (compactOptions ? 18 : 20) * widget.scale,
                                color: disabled
                                    ? EndfieldColors.textMuted
                                    : (active
                                          ? (isDelete
                                                ? Colors.white
                                                : EndfieldColors.ink)
                                          : (isDelete
                                                ? EndfieldColors.magenta
                                                : EndfieldColors.ink)),
                              ),
                              SizedBox(width: 7 * widget.scale),
                              Expanded(
                                child: Text(
                                  opt.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize:
                                        (compactOptions ? 11.2 : 12) *
                                        widget.scale,
                                    fontWeight: FontWeight.w900,
                                    color: disabled
                                        ? EndfieldColors.textMuted
                                        : (active
                                              ? (isDelete
                                                    ? Colors.white
                                                    : EndfieldColors.ink)
                                              : EndfieldColors.ink),
                                  ),
                                ),
                              ),
                              if (disabled && opt.disabledReason != null) ...[
                                SizedBox(width: 4 * widget.scale),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 4.5 * widget.scale,
                                    vertical: 1.5 * widget.scale,
                                  ),
                                  decoration: BoxDecoration(
                                    color: EndfieldColors.dialDark,
                                    border: Border.all(
                                      color: EndfieldColors.magenta.withValues(
                                        alpha: 0.7,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    opt.disabledReason!,
                                    style: TextStyle(
                                      fontSize: 8.2 * widget.scale,
                                      fontWeight: FontWeight.w800,
                                      color: EndfieldColors.dialMuted,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (selectedOption != null &&
                  !selectedOption.isDisabled &&
                  selectedCard != null)
                Container(
                  padding: EdgeInsets.all(7 * widget.scale),
                  decoration: const BoxDecoration(
                    color: EndfieldColors.bgSubtle,
                    border: Border(
                      left: BorderSide(color: EndfieldColors.ink, width: 3),
                    ),
                  ),
                  child: Text(
                    '将 ${selectedCard.suit.symbol}${selectedCard.displayLabel} → ${selectedOption.label}',
                    style: TextStyle(
                      fontSize: 10.5 * widget.scale,
                      fontWeight: FontWeight.w800,
                      color: EndfieldColors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(width: 14 * widget.scale),

        // Right Column: Up to 7 Deck Cards (4 top + 3 bottom) + Deck Summary + Confirm CTA
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '02 · 选择目标牌（${cards.length}张候选）',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  for (final s in CardSuit.values) ...[
                    Text(
                      '${s.symbol}${suitCounts[s]}  ',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: s.isRed
                            ? EndfieldColors.magenta
                            : EndfieldColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Container(
                  color: EndfieldColors.bgCanvas,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final c in topRow)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: _selectableCard(c),
                            ),
                        ],
                      ),
                      if (bottomRow.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final c in bottomRow)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                child: _selectableCard(c),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  EndfieldButton(
                    label: '确认选择',
                    icon: Icons.check_box,
                    onPressed: canConfirm
                        ? () => widget.onConfirm(
                            selectedCard.id,
                            selectedOption.id,
                          )
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _selectableCard(PlayingCard card) {
    final s = widget.scale;
    final isSelected = card.id == _selectedCardId;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        PlayingCardWidget(
          card: card,
          width: 60 * s,
          height: 82 * s,
          selected: isSelected,
          onTap: () => setState(() => _selectedCardId = card.id),
        ),
        if (isSelected)
          Positioned(
            bottom: -4 * s,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 5 * s, vertical: 1 * s),
              color: EndfieldColors.yellow,
              child: Text(
                '已选',
                style: TextStyle(
                  fontSize: 8.5 * s,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
