import 'package:material_ui/material_ui.dart';

import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/shop_model.dart';
import '../../engine/rules/score_calculator.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import 'playing_card_widget.dart';

/// Unified YHMX sharp-paper modal handling all 5 human interactive choices:
/// 回溯(保留/丢弃), 入伍检查(3选1), 选花色, 卡包(3选1), 卡牌变化(同屏同时选效果+选牌).
class InteractionOverlay extends StatelessWidget {
  const InteractionOverlay({
    super.key,
    required this.interaction,
    required this.player,
    required this.gameState,
    required this.controller,
  });

  final PendingInteraction interaction;
  final PlayerState player;
  final GameState gameState;
  final MatchController controller;

  @override
  Widget build(BuildContext context) {
    final isSimultaneousChange =
        interaction.kind == PendingInteractionKind.chooseChangeCardAndEffect;

    return Container(
      color: const Color(0xC410181F),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isSimultaneousChange ? 780 : 660,
          maxHeight: isSimultaneousChange ? 360 : 330,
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // YHMX dark graphite header strip
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(
                  children: [
                    Container(width: 5, height: 20, color: EndfieldColors.yellow),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            interaction.title,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            interaction.subtitle,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: EndfieldColors.dialMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSimultaneousChange)
                      EndfieldButton(
                        label: '放弃变化',
                        compact: true,
                        backgroundColor: EndfieldColors.magenta,
                        foregroundColor: Colors.white,
                        onPressed: () => controller.resolveChange(skip: true),
                      ),
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: _buildBody(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (interaction.kind) {
      case PendingInteractionKind.retrospectDiscard:
        final card = interaction.cardCandidates.first;
        final limit = player.pointLimit(gameState.config.defaultPointLimit);
        final sim = ScoreCalculator.evaluate(
          hand: [...player.hand, card],
          pointLimit: limit,
          pointAdjustment: player.roundPointAdjustment,
        );
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PlayingCardWidget(card: card, width: 84, height: 118),
            const SizedBox(width: 24),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sim.isBusted
                      ? '若保留：点数变为 ${sim.currentPoints} / $limit（将触发爆牌！）'
                      : '若保留：点数变为 ${sim.currentPoints} / $limit',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: sim.isBusted
                        ? EndfieldColors.magenta
                        : EndfieldColors.emerald,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    EndfieldButton(
                      label: '保留入手',
                      icon: Icons.check,
                      backgroundColor: EndfieldColors.yellow,
                      foregroundColor: EndfieldColors.ink,
                      onPressed: () => controller.resolveRetrospect(discard: false),
                    ),
                    const SizedBox(width: 12),
                    EndfieldButton(
                      label: '回溯丢弃',
                      icon: Icons.undo,
                      backgroundColor: EndfieldColors.dialDark,
                      foregroundColor: Colors.white,
                      onPressed: () => controller.resolveRetrospect(discard: true),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

      case PendingInteractionKind.enlistmentInspect:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final c in interaction.cardCandidates)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlayingCardWidget(
                      card: c,
                      width: 82,
                      height: 116,
                      onTap: () => controller.resolveEnlistment(c.id),
                    ),
                    const SizedBox(height: 8),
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
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: GestureDetector(
                    onTap: () => controller.resolveBlessingSuit(suit),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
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
                              fontSize: 32,
                              color: suit.isRed
                                  ? EndfieldColors.magenta
                                  : EndfieldColors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            suit.label,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '牌库已有 ${player.permanentDeck.where((c) => c.matchesSuit(suit)).length} 张',
                            style: const TextStyle(
                              fontSize: 10.5,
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
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PlayingCardWidget(
                          card: c,
                          width: 80,
                          height: 112,
                          onTap: () => controller.resolvePackCard(c.id),
                        ),
                        const SizedBox(height: 6),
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
            const SizedBox(height: 10),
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
  });

  final PendingInteraction interaction;
  final PlayerState player;
  final void Function(String cardId, String optionId) onConfirm;

  @override
  State<_SimultaneousChangeBody> createState() => _SimultaneousChangeBodyState();
}

class _SimultaneousChangeBodyState extends State<_SimultaneousChangeBody> {
  String? _selectedOptionId;
  String? _selectedCardId;

  @override
  void initState() {
    super.initState();
    if (widget.interaction.changeOptions.isNotEmpty) {
      _selectedOptionId = widget.interaction.changeOptions.first.id;
    }
    if (widget.interaction.cardCandidates.isNotEmpty) {
      _selectedCardId = widget.interaction.cardCandidates.first.id;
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

    final selectedOption = options.where((o) => o.id == _selectedOptionId).firstOrNull;
    final selectedCard = cards.where((c) => c.id == _selectedCardId).firstOrNull;
    final canConfirm = selectedOption != null && selectedCard != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left Column: 4 Change Effect Options
        SizedBox(
          width: 196,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '01 · 选择变化效果（4选1）',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.separated(
                  itemCount: options.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final opt = options[idx];
                    final active = opt.id == _selectedOptionId;
                    final isDelete = opt.kind == ChangeEffectKind.deleteCard;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedOptionId = opt.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? (isDelete
                                  ? EndfieldColors.magenta
                                  : EndfieldColors.yellow)
                              : Colors.white,
                          border: Border.all(
                            color: active
                                ? EndfieldColors.ink
                                : EndfieldColors.borderBright,
                            width: active ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _iconForOption(opt),
                              size: 15,
                              color: active
                                  ? (isDelete ? Colors.white : EndfieldColors.ink)
                                  : (isDelete
                                      ? EndfieldColors.magenta
                                      : EndfieldColors.ink),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                opt.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: active
                                      ? (isDelete
                                          ? Colors.white
                                          : EndfieldColors.ink)
                                      : EndfieldColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (selectedOption != null && selectedCard != null)
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: const BoxDecoration(
                    color: EndfieldColors.bgSubtle,
                    border: Border(
                      left: BorderSide(color: EndfieldColors.ink, width: 3),
                    ),
                  ),
                  child: Text(
                    '将 ${selectedCard.suit.symbol}${selectedCard.displayLabel} → ${selectedOption.label}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: EndfieldColors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 14),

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
                        color: s.isRed ? EndfieldColors.magenta : EndfieldColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Container(
                  color: EndfieldColors.bgCanvas,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final c in topRow)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 5),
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
                                padding: const EdgeInsets.symmetric(horizontal: 5),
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
    final isSelected = card.id == _selectedCardId;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        PlayingCardWidget(
          card: card,
          width: 60,
          height: 82,
          selected: isSelected,
          onTap: () => setState(() => _selectedCardId = card.id),
        ),
        if (isSelected)
          Positioned(
            bottom: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              color: EndfieldColors.yellow,
              child: const Text(
                '已选',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
            ),
          ),
      ],
    );
  }

  IconData _iconForOption(ChangeOption opt) {
    return switch (opt.kind) {
      ChangeEffectKind.deleteCard => Icons.delete_outline,
      ChangeEffectKind.toSeven => Icons.filter_7,
      ChangeEffectKind.toAce => Icons.looks_one,
      ChangeEffectKind.toSuit => Icons.palette_outlined,
      ChangeEffectKind.toEnchantment => Icons.auto_awesome,
    };
  }
}
