import 'package:material_ui/material_ui.dart';

import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/shop_model.dart';
import '../theme/endfield_theme.dart';

/// Displays an official white-emblem 巫术祝福 icon on a crisp dark graphite plate
/// so it maintains razor-sharp contrast on both light paper and dark surfaces.
class BlessingIconWidget extends StatelessWidget {
  const BlessingIconWidget({
    super.key,
    required this.id,
    this.size = 32,
    this.accentColor,
    this.isExtra = false,
  });

  final BlessingId id;
  final double size;
  final Color? accentColor;
  final bool isExtra;

  static String assetPath(BlessingId id) =>
      'assets/icons/blessings/${id.name}.webp';

  @override
  Widget build(BuildContext context) {
    final border = isExtra
        ? EndfieldColors.yellow
        : (accentColor ?? EndfieldColors.borderBright);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all((size * 0.1).clamp(1.5, 4.0)),
      decoration: BoxDecoration(
        color: EndfieldColors.dialDark,
        border: Border.all(
          color: border,
          width: isExtra ? 1.4 : 1.0,
        ),
      ),
      child: Image.asset(
        assetPath(id),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.auto_awesome,
          size: size * 0.56,
          color: isExtra ? EndfieldColors.yellow : Colors.white,
        ),
      ),
    );
  }
}

/// Displays a Card Pack or Change Pack booster artwork from local assets.
class PackIconWidget extends StatelessWidget {
  const PackIconWidget({
    super.key,
    this.cardPackType,
    this.isChange = false,
    this.size = 36,
  });

  final CardPackType? cardPackType;
  final bool isChange;
  final double size;

  static String assetPath({CardPackType? cardPackType, bool isChange = false}) {
    if (isChange || cardPackType == null) {
      return 'assets/icons/packs/change.webp';
    }
    return 'assets/icons/packs/${cardPackType.name}.webp';
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        assetPath(cardPackType: cardPackType, isChange: isChange),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Container(
          color: EndfieldColors.dialDark,
          alignment: Alignment.center,
          child: Icon(
            isChange ? Icons.transform : Icons.style,
            size: size * 0.52,
            color: isChange ? EndfieldColors.magenta : EndfieldColors.cyan,
          ),
        ),
      ),
    );
  }
}

/// Displays an Enchantment holographic texture thumbnail from local assets.
class EnchantmentIconWidget extends StatelessWidget {
  const EnchantmentIconWidget({
    super.key,
    required this.enchantment,
    this.width = 24,
    this.height = 32,
  });

  final CardEnchantment enchantment;
  final double width;
  final double height;

  static String assetPath(CardEnchantment ench) =>
      'assets/icons/enchantments/${ench.name}.webp';

  @override
  Widget build(BuildContext context) {
    final color = EndfieldColors.enchantmentColor(enchantment);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: EndfieldColors.dialDark,
        border: Border.all(color: color, width: 1.2),
      ),
      child: Image.asset(
        assetPath(enchantment),
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Center(
          child: Icon(
            Icons.auto_fix_high,
            size: width * 0.6,
            color: color,
          ),
        ),
      ),
    );
  }
}
