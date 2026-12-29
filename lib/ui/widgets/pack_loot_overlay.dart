import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/shop_model.dart';
import '../theme/endfield_theme.dart';
import 'playing_card_widget.dart';

/// Pure local YHMX modal displaying the 3-card pack haul granted by 《全员征召》.
/// Cards have already been added to the player's deck; dismissing only updates
/// local UI state without dispatching any engine/network action.
class PackLootOverlay extends StatelessWidget {
  const PackLootOverlay({
    super.key,
    required this.loot,
    required this.onDismiss,
  });

  final ShopPackLoot loot;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final s = isTablet
        ? math.min(screen.width / 860.0, screen.height / 460.0).clamp(1.0, 1.26)
        : 1.0;
    final maxW = isTablet ? (screen.width * 0.74).clamp(660.0, 880.0) : 660.0;
    final maxH = isTablet ? (screen.height * 0.66).clamp(330.0, 480.0) : 330.0;

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('pack_loot_backdrop'),
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: const ColoredBox(color: Color(0xC410181F)),
          ),
        ),
        Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18 * s, vertical: 12 * s),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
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
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '全员征召 · 3 牌全收',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    loot.doubledByKuoJun
                                        ? '${loot.packType.label} · 3 张牌已翻倍加入牌库'
                                        : '${loot.packType.label} · 3 张牌已全部加入牌库',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5 * s,
                                      color: EndfieldColors.dialMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (loot.doubledByKuoJun) ...[
                              SizedBox(width: 8 * s),
                              Container(
                                key: const ValueKey('pack_loot_kuojun_badge'),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8 * s,
                                  vertical: 4 * s,
                                ),
                                color: EndfieldColors.yellow,
                                child: Text(
                                  '×2 扩军翻倍（共入库 6 张）',
                                  style: TextStyle(
                                    fontSize: 10.5 * s,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Flexible(
                        child: Padding(
                          padding: EdgeInsets.all(14 * s),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        for (final card in loot.cards)
                                          Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 12 * s,
                                            ),
                                            child: PlayingCardWidget(
                                              card: card,
                                              width: 80 * s,
                                              height: 112 * s,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: 14 * s),
                              EndfieldButton(
                                key: const ValueKey('pack_loot_confirm_button'),
                                label: '全部收下',
                                icon: Icons.check,
                                backgroundColor: EndfieldColors.yellow,
                                foregroundColor: EndfieldColors.ink,
                                onPressed: onDismiss,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
