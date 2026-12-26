import 'package:material_ui/material_ui.dart';

import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../theme/endfield_theme.dart';
import 'wushu_icon.dart';

class BlessingBadge extends StatelessWidget {
  const BlessingBadge({
    super.key,
    required this.owned,
    this.compact = false,
  });

  final OwnedBlessing owned;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final def = BlessingCatalog.byId(owned.id);
    final color = EndfieldColors.archetypeColor(def.archetype);

    return GestureDetector(
      onTap: () => showBlessingDetailDialog(context, def, owned: owned),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 3 : 4,
        ),
        decoration: BoxDecoration(
          color: def.isSlotlessExtra ? EndfieldColors.ink : EndfieldColors.bgPanel,
          border: Border.all(
            color: def.isSlotlessExtra ? EndfieldColors.ink : EndfieldColors.borderBright,
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BlessingIconWidget(
              id: def.id,
              size: compact ? 16 : 20,
              accentColor: color,
              isExtra: def.isSlotlessExtra,
            ),
            const SizedBox(width: 5),
            Text(
              def.name,
              style: TextStyle(
                color: def.isSlotlessExtra ? Colors.white : EndfieldColors.ink,
                fontSize: compact ? 10 : 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (owned.chosenSuit != null) ...[
              const SizedBox(width: 4),
              Text(
                owned.chosenSuit!.symbol,
                style: TextStyle(
                  color: owned.chosenSuit!.isRed
                      ? EndfieldColors.magenta
                      : (def.isSlotlessExtra
                          ? EndfieldColors.cyan
                          : EndfieldColors.cyanInk),
                  fontSize: compact ? 10 : 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
            if (def.isSlotlessExtra && !compact) ...[
              const SizedBox(width: 5),
              const Text(
                '附加',
                style: TextStyle(
                  color: EndfieldColors.yellow,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

void showBlessingDetailDialog(
  BuildContext context,
  BlessingDef def, {
  OwnedBlessing? owned,
  VoidCallback? onPreviewUltimate,
}) {
  final color = EndfieldColors.archetypeColor(def.archetype);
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
                blurRadius: 48,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // YHMX dark graphite header bar
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      color: def.isSlotlessExtra ? EndfieldColors.yellow : color,
                      child: Text(
                        def.isSlotlessExtra ? '附加祝福 · 不占槽位' : def.archetype.label,
                        style: TextStyle(
                          color: def.isSlotlessExtra ? EndfieldColors.ink : Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (owned?.chosenSuit != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '已选：${owned!.chosenSuit!.label}${owned.chosenSuit!.symbol}',
                        style: const TextStyle(
                          color: EndfieldColors.yellow,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(),
                      child: const Icon(Icons.close, size: 18, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        BlessingIconWidget(
                          id: def.id,
                          size: 44,
                          accentColor: color,
                          isExtra: def.isSlotlessExtra,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            def.name,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                        ),
                        if (onPreviewUltimate != null) ...[
                          const SizedBox(width: 8),
                          EndfieldButton(
                            key: const Key('codex_preview_ultimate_button'),
                            label: '试看动效',
                            icon: Icons.play_arrow_rounded,
                            compact: true,
                            backgroundColor: EndfieldColors.yellow,
                            foregroundColor: EndfieldColors.ink,
                            borderColor: EndfieldColors.ink,
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              onPreviewUltimate();
                            },
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      def.description,
                      style: const TextStyle(
                        fontSize: 13,
                        color: EndfieldColors.textBody,
                        height: 1.48,
                      ),
                    ),
                    if (def.synergyHint.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(9),
                        decoration: const BoxDecoration(
                          color: EndfieldColors.bgSubtle,
                          border: Border(
                            left: BorderSide(color: EndfieldColors.ink, width: 3.5),
                          ),
                        ),
                        child: Text(
                          '构筑提示：${def.synergyHint}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: EndfieldColors.textSecondary,
                            fontWeight: FontWeight.w600,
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
    ),
  );
}
