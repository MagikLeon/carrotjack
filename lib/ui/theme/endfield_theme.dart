import 'package:material_ui/material_ui.dart';

import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';

/// Exact YHMX Art Library Design Tokens (https://yhmx6.github.io/YHMX/art-library/#guide).
class EndfieldColors {
  EndfieldColors._();

  // Core YHMX System Tokens (--paper, --ink, --white, --yellow, --muted)
  static const Color bgCanvas = Color(0xFFF5F5F3); // --paper
  static const Color bgPage = Color(0xFFF6F6F3); // --page
  static const Color bgPanel = Color(0xFFFFFFFF); // --white (sheet surface)
  static const Color bgPanelLight = Color(0xFFFAFAF8); // dialog / mast surface
  static const Color bgCardDark = Color(
    0xFFEAECE9,
  ); // subtle tinted surface / pill
  static const Color bgSubtle = Color(0xFFE6E8E6); // inline code / tag bg

  // Graphite Ink & Dark Instrument Dial (--ink, night dial, dark table header)
  static const Color ink = Color(0xFF171819); // --ink
  static const Color dialDark = Color(
    0xFF181C21,
  ); // dark header / instrument dial
  static const Color dialSurface = Color(0xFF192027); // toast / code surface
  static const Color dialInk = Color(0xFFF1F4F5); // --terminal-ink (night)
  static const Color dialMuted = Color(0xFFBEC8CE); // --terminal-muted (night)
  static const Color dialRule = Color(0x46E7F2FF); // --rule (night)

  // Borders / Hairlines (--rule)
  static const Color border = Color(0x2619212A); // --rule
  static const Color borderBright = Color(0x4A171B23); // emphasized hairline

  // Card Paper
  static const Color paperCard = Color(0xFFFFFFFF);
  static const Color paperInk = Color(0xFF171819);

  // Text hierarchy (light paper default)
  static const Color textPrimary = Color(0xFF171819); // --ink
  static const Color textBody = Color(0xFF343B3F); // guide body
  static const Color textSecondary = Color(0xFF54616B); // --steel
  static const Color textMuted = Color(0xFF777A7D); // --muted

  // Signature YHMX Signal & Station Band Accents
  static const Color yellow = Color(0xFFFFEF00); // --yellow (Signal Yellow)
  static const Color yellowDark = Color(0xFFD6C700);
  static const Color band01 = Color(0xFFFFEC00); // --band-01 (Snowline)
  static const Color cyan = Color(0xFF7DDEEE); // --band-02 (Coastal Cyan)
  static const Color cyanInk = Color(
    0xFF0E6C80,
  ); // darker readable cyan on paper
  static const Color magenta = Color(
    0xFFFF6947,
  ); // --band-03 (Red Sand Vermilion)
  static const Color emerald = Color(
    0xFF148A5E,
  ); // crisp technical green on light
  static const Color gold = Color(
    0xFFC28A00,
  ); // readable gold ink on light paper
  static const Color purple = Color(
    0xFF1444D9,
  ); // IRIS Cobalt Blue (poster swatch)

  static Color enchantmentColor(CardEnchantment ench) {
    return switch (ench) {
      CardEnchantment.multicolor => const Color(
        0xFF7B9AB8,
      ), // Muted pearl-slate blue
      CardEnchantment.retrospect => const Color(
        0xFF56606E,
      ), // Cool graphite slate
      CardEnchantment.gold => const Color(0xFFAD8F43), // Matte champagne brass
      CardEnchantment.kingdom => const Color(
        0xFF4B84A3,
      ), // Misty blueprint blue
      CardEnchantment.ember => const Color(0xFFD9531E), // Scorched ember orange
    };
  }

  /// Progressive heat-tier accent for 「附术·火种」 (1: warm scorched orange,
  /// 2: blazing orange-red, 3: deep flame crimson).
  static Color emberTierColor(int tier) {
    return switch (tier.clamp(1, 3)) {
      1 => const Color(0xFFD9531E),
      2 => const Color(0xFFC93A16),
      _ => const Color(0xFFA81912),
    };
  }

  static Color archetypeColor(BlessingArchetype arch) {
    return switch (arch) {
      BlessingArchetype.general => ink,
      BlessingArchetype.heavyRisk => magenta,
      BlessingArchetype.royal => const Color(0xFFC82848),
      BlessingArchetype.seven => emerald,
      BlessingArchetype.army => purple,
      BlessingArchetype.suit => cyanInk,
      BlessingArchetype.chromatic => gold,
      BlessingArchetype.utility => const Color(0xFF54616B),
      BlessingArchetype.extra => const Color(0xFF171819),
    };
  }
}

ThemeData buildEndfieldTheme() {
  return ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: EndfieldColors.bgCanvas,
    colorScheme: const ColorScheme.light(
      primary: EndfieldColors.yellow,
      onPrimary: EndfieldColors.ink,
      secondary: EndfieldColors.ink,
      onSecondary: Colors.white,
      surface: EndfieldColors.bgPanel,
      onSurface: EndfieldColors.ink,
      error: EndfieldColors.magenta,
    ),
    dividerColor: EndfieldColors.border,
    fontFamilyFallback: const ['Microsoft YaHei', 'PingFang SC', 'sans-serif'],
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        color: EndfieldColors.ink,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.5,
      ),
      titleMedium: TextStyle(
        color: EndfieldColors.ink,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.2,
      ),
      bodyMedium: TextStyle(color: EndfieldColors.ink, height: 1.4),
      bodySmall: TextStyle(color: EndfieldColors.textSecondary, height: 1.35),
    ),
  );
}

/// YHMX flat paper sheet container: sharp 0px edges, 1px hairline border,
/// localized subtle depth shadow, and optional top/left technical accent stripe.
class ChamferPanel extends StatelessWidget {
  const ChamferPanel({
    super.key,
    required this.child,
    this.cut = 0, // Default flat sharp sheet per YHMX guide; use >0 only for cut-action/cut-tab
    this.color = EndfieldColors.bgPanel,
    this.borderColor = EndfieldColors.border,
    this.borderWidth = 1.0,
    this.padding,
    this.accentStripeColor,
    this.elevated = false,
  });

  final Widget child;
  final double cut;
  final Color color;
  final Color borderColor;
  final double borderWidth;
  final EdgeInsetsGeometry? padding;
  final Color? accentStripeColor;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    if (cut <= 0) {
      return Container(
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: borderColor, width: borderWidth),
          boxShadow: elevated
              ? const [
                  BoxShadow(
                    color: Color(0x1F152331),
                    blurRadius: 12,
                    offset: Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Stack(
          children: [
            if (accentStripeColor != null)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 4,
                child: ColoredBox(color: accentStripeColor!),
              ),
            Padding(padding: padding ?? EdgeInsets.zero, child: child),
          ],
        ),
      );
    }

    // Single bottom-right chamfer cut matching YHMX --cut-action / --cut-tab!
    return CustomPaint(
      painter: _BottomRightCutPainter(
        cut: cut,
        fillColor: color,
        borderColor: borderColor,
        borderWidth: borderWidth,
        accentStripeColor: accentStripeColor,
      ),
      child: ClipPath(
        clipper: _BottomRightCutClipper(cut: cut),
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      ),
    );
  }
}

/// Strictly bottom-right 45-degree chamfer matching YHMX CSS `--cut-action` & `--cut-tab`.
class _BottomRightCutClipper extends CustomClipper<Path> {
  const _BottomRightCutClipper({required this.cut});
  final double cut;

  @override
  Path getClip(Size size) {
    final c = cut.clamp(0.0, size.shortestSide * 0.45);
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - c)
      ..lineTo(size.width - c, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant _BottomRightCutClipper oldClipper) =>
      oldClipper.cut != cut;
}

class _BottomRightCutPainter extends CustomPainter {
  const _BottomRightCutPainter({
    required this.cut,
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
    this.accentStripeColor,
  });

  final double cut;
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final Color? accentStripeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = cut.clamp(0.0, size.shortestSide * 0.45);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - c)
      ..lineTo(size.width - c, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(path, Paint()..color = fillColor);

    if (accentStripeColor != null) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, 4, size.height),
        Paint()..color = accentStripeColor!,
      );
    }

    if (borderWidth > 0 && borderColor.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BottomRightCutPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.accentStripeColor != accentStripeColor;
}

/// YHMX Paper-white canvas with fine halftone dots, elevation contour arcs & registration crosshairs.
class EndfieldGridBackground extends StatelessWidget {
  const EndfieldGridBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: ColoredBox(color: EndfieldColors.bgCanvas),
        ),
        Positioned.fill(child: CustomPaint(painter: _YhmxPaperFieldPainter())),
        child,
      ],
    );
  }
}

class _YhmxPaperFieldPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 1. Fine halftone dot matrix (low contrast on #F5F5F3 paper)
    final dotPaint = Paint()..color = const Color(0x16171819);
    const step = 28.0;
    for (double x = 14; x < size.width; x += step) {
      for (double y = 14; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
      }
    }

    // 2. Subtle topographic elevation contour hairlines (top-right & bottom-left)
    final contourPaint = Paint()
      ..color = const Color(0x14171819)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (int i = 1; i <= 4; i++) {
      canvas.drawCircle(
        Offset(size.width * 0.94, size.height * 0.08),
        60.0 * i,
        contourPaint,
      );
      canvas.drawCircle(
        Offset(size.width * 0.06, size.height * 0.94),
        55.0 * i,
        contourPaint,
      );
    }

    // 3. Corner registration crosshairs (+)
    final crossPaint = Paint()
      ..color = const Color(0x38171819)
      ..strokeWidth = 1.0;
    final marks = [
      const Offset(18, 18),
      Offset(size.width - 18, 18),
      Offset(18, size.height - 18),
      Offset(size.width - 18, size.height - 18),
    ];
    for (final m in marks) {
      canvas.drawLine(
        Offset(m.dx - 5, m.dy),
        Offset(m.dx + 5, m.dy),
        crossPaint,
      );
      canvas.drawLine(
        Offset(m.dx, m.dy - 5),
        Offset(m.dx, m.dy + 5),
        crossPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Signature YHMX diagonal hatch stripe motif (.stripes).
class YhDiagonalStripes extends StatelessWidget {
  const YhDiagonalStripes({
    super.key,
    this.width = 30,
    this.height = 10,
    this.color = EndfieldColors.ink,
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: _StripesPainter(color)),
      ),
    );
  }
}

class _StripesPainter extends CustomPainter {
  const _StripesPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.6;
    for (double x = -size.height; x < size.width + size.height; x += 6) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height * 0.55, 0),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StripesPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// YHMX primary/secondary action button with single bottom-right chamfer (--cut-action).
class EndfieldButton extends StatelessWidget {
  const EndfieldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.sublabel,
    this.backgroundColor = EndfieldColors.yellow,
    this.foregroundColor = EndfieldColors.ink,
    this.borderColor,
    this.compact = false,
  });

  final String label;
  final String? sublabel;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final bg = disabled ? EndfieldColors.bgSubtle : backgroundColor;
    final fg = disabled ? EndfieldColors.textMuted : foregroundColor;
    final bColor = disabled
        ? EndfieldColors.border
        : (borderColor ??
              (backgroundColor == EndfieldColors.bgPanel ||
                      backgroundColor == EndfieldColors.bgPanelLight
                  ? EndfieldColors.borderBright
                  : backgroundColor));

    return GestureDetector(
      onTap: onPressed,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: disabled ? 0.6 : 1.0,
        child: ChamferPanel(
          cut: compact ? 7 : 10,
          color: bg,
          borderColor: bColor,
          borderWidth: 1.0,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 15,
            vertical: compact ? 6 : 9,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 14 : 17, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w900,
                        fontSize: compact ? 11.5 : 13.5,
                        letterSpacing: 0.5,
                      ),
                    ),
                    if (sublabel != null)
                      Text(
                        sublabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg.withValues(alpha: 0.72),
                          fontWeight: FontWeight.w600,
                          fontSize: 9.5,
                        ),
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
