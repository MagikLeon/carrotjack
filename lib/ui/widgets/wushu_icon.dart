import 'package:material_ui/material_ui.dart';

import '../../engine/catalog/blessing_catalog.dart';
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

  static const String reverieFallbackAssetPath =
      'assets/icons/reverie/default.webp';

  static String assetPath(BlessingId id) {
    final def = BlessingCatalog.byId(id);
    if (def.isExpanded) {
      return 'assets/icons/reverie/${id.name}.webp';
    }
    return 'assets/icons/blessings/${id.name}.webp';
  }

  Widget _buildCodeFallback() {
    return Icon(
      Icons.auto_awesome,
      size: size * 0.56,
      color: isExtra ? EndfieldColors.yellow : Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final def = BlessingCatalog.byId(id);
    final border = isExtra
        ? EndfieldColors.yellow
        : (accentColor ?? EndfieldColors.borderBright);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all((size * 0.1).clamp(1.5, 4.0)),
      decoration: BoxDecoration(
        color: EndfieldColors.dialDark,
        border: Border.all(color: border, width: isExtra ? 1.4 : 1.0),
      ),
      child: Image.asset(
        assetPath(id),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) {
          if (!def.isExpanded) {
            return _buildCodeFallback();
          }
          return Image.asset(
            reverieFallbackAssetPath,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => _buildCodeFallback(),
          );
        },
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
          child: Icon(Icons.auto_fix_high, size: width * 0.6, color: color),
        ),
      ),
    );
  }
}

/// Displays a tinted monochrome silhouette glyph from `assets/icons/changes/`.
///
/// The source `.webp` sprites are white silhouettes with a baked dark drop
/// shadow; a luminance-to-alpha [ColorFilter.matrix] extracts only the white
/// glyph and tints it cleanly to [color] without dark halo artifacts.
class ChangeGlyphIcon extends StatelessWidget {
  const ChangeGlyphIcon({
    super.key,
    required this.assetPath,
    required this.fallbackIcon,
    this.size = 20,
    this.color = EndfieldColors.ink,
  });

  factory ChangeGlyphIcon.enchantment(
    CardEnchantment enchantment, {
    Key? key,
    double size = 20,
    Color color = EndfieldColors.ink,
  }) => ChangeGlyphIcon(
    key: key,
    assetPath: 'assets/icons/changes/${enchantment.name}.webp',
    fallbackIcon: Icons.auto_awesome,
    size: size,
    color: color,
  );

  factory ChangeGlyphIcon.suit(
    CardSuit suit, {
    Key? key,
    double size = 20,
    Color color = EndfieldColors.ink,
  }) => ChangeGlyphIcon(
    key: key,
    assetPath: 'assets/icons/changes/${suit.name}.webp',
    fallbackIcon: Icons.palette_outlined,
    size: size,
    color: color,
  );

  final String assetPath;
  final IconData fallbackIcon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final a = color.a;
    final filter = ColorFilter.matrix(<double>[
      0,
      0,
      0,
      0,
      color.r * 255.0,
      0,
      0,
      0,
      0,
      color.g * 255.0,
      0,
      0,
      0,
      0,
      color.b * 255.0,
      0.3333 * a,
      0.3333 * a,
      0.3333 * a,
      a,
      -255.0 * a,
    ]);
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        assetPath,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        frameBuilder: (_, child, _, _) =>
            ColorFiltered(colorFilter: filter, child: child),
        errorBuilder: (_, _, _) =>
            Icon(fallbackIcon, size: size * 0.8, color: color),
      ),
    );
  }
}

/// Displays an official change-pack effect icon from local assets.
class ChangeEffectIconWidget extends StatelessWidget {
  const ChangeEffectIconWidget({
    super.key,
    required this.option,
    this.size = 20,
    this.color = EndfieldColors.ink,
  });

  final ChangeOption option;
  final double size;
  final Color color;

  static String? assetPath(ChangeOption option) {
    return switch (option.kind) {
      ChangeEffectKind.toSeven => 'assets/icons/changes/toSeven.webp',
      ChangeEffectKind.toAce => 'assets/icons/changes/toAce.webp',
      ChangeEffectKind.deleteCard => 'assets/icons/changes/deleteCard.webp',
      ChangeEffectKind.toSuit =>
        option.suit == null
            ? null
            : 'assets/icons/changes/${option.suit!.name}.webp',
      ChangeEffectKind.toEnchantment =>
        option.enchantment == null
            ? null
            : 'assets/icons/changes/${option.enchantment!.name}.webp',
    };
  }

  static IconData fallbackIcon(ChangeOption option) {
    return switch (option.kind) {
      ChangeEffectKind.deleteCard => Icons.delete_outline,
      ChangeEffectKind.toSeven => Icons.filter_7,
      ChangeEffectKind.toAce => Icons.looks_one,
      ChangeEffectKind.toSuit => Icons.palette_outlined,
      ChangeEffectKind.toEnchantment => Icons.auto_awesome,
    };
  }

  @override
  Widget build(BuildContext context) {
    final path = assetPath(option);
    if (path == null) {
      return Icon(fallbackIcon(option), size: size * 0.8, color: color);
    }
    return ChangeGlyphIcon(
      assetPath: path,
      fallbackIcon: fallbackIcon(option),
      size: size,
      color: color,
    );
  }
}
