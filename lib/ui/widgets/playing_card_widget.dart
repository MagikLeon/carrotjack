import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/card_model.dart';
import '../theme/endfield_theme.dart';
import 'enchantment_clock.dart';

/// Crisp YHMX printed paper-stock poker card (sharp technical corners, official
/// card back art, and luminous full-bleed enchanted card faces with shared
/// demand-driven ambient motions).
class PlayingCardWidget extends StatelessWidget {
  const PlayingCardWidget({
    super.key,
    this.card,
    this.faceUp = true,
    this.width = 68,
    this.height = 96,
    this.selected = false,
    this.backEnchantment,
    this.onTap,
  });

  final PlayingCard? card;
  final bool faceUp;
  final double width;
  final double height;
  final bool selected;
  final CardEnchantment? backEnchantment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        builder: (context, t, child) {
          final clamped = t.clamp(0.0, 1.0);
          final scale = selected ? 1.05 : (0.82 + 0.18 * t);
          return Opacity(
            opacity: clamped,
            child: Transform.translate(
              offset: Offset(0, (1.0 - clamped) * -14),
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
            ),
          );
        },
        child: SizedBox(
          width: width,
          height: height,
          child: faceUp && card != null
              ? _CardFace(
                  card: card!,
                  width: width,
                  height: height,
                  selected: selected,
                )
              : _CardBack(
                  width: width,
                  height: height,
                  enchantment: backEnchantment ?? card?.enchantment,
                ),
        ),
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack({
    required this.width,
    required this.height,
    this.enchantment,
  });
  final double width;
  final double height;
  final CardEnchantment? enchantment;

  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(3.0));

  @override
  Widget build(BuildContext context) {
    final ench = enchantment;
    if (ench != null) {
      final borderColor = EndfieldColors.enchantmentColor(ench);
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: EndfieldColors.dialDark,
          borderRadius: cardRadius,
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: borderColor.withValues(alpha: 0.28),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Image.asset(
          'assets/icons/enchantments/${ench.name}.webp',
          // Official enchanted backs are 380x550 (1.447) vs normal_back 682x1024 (1.501);
          // fill keeps all 4 X-marks and white borders completely uncropped inside 1.50 cards.
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => CustomPaint(painter: _CardBackPainter()),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: EndfieldColors.dialDark,
        borderRadius: cardRadius,
        border: Border.all(color: EndfieldColors.ink, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x28111111),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Image.asset(
        'assets/cards/normal_back.jpg',
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => CustomPaint(painter: _CardBackPainter()),
      ),
    );
  }
}

class _CardBackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final framePaint = Paint()
      ..color = EndfieldColors.dialRule
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRect(
      Rect.fromLTWH(4, 4, size.width - 8, size.height - 8),
      framePaint,
    );

    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = math.min(size.width, size.height) * 0.24;

    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..color = EndfieldColors.cyan.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      Offset(cx, cy),
      2.4,
      Paint()..color = EndfieldColors.yellow,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CardFace extends StatelessWidget {
  const _CardFace({
    required this.card,
    required this.width,
    required this.height,
    required this.selected,
  });

  final PlayingCard card;
  final double width;
  final double height;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final compact = width < 52;
    final ench = card.enchantment;
    final isTwoChar = card.displayLabel.length > 1;
    final rankFontSize = (width * (isTwoChar ? 0.29 : 0.34)).clamp(9.0, 32.0);
    final cornerSuitFontSize = (width * 0.28).clamp(8.5, 26.0);
    final mainSuitSize = (width * 0.52).clamp(14.0, 52.0);

    // Restrained YHMX print inks tuned for crisp readability on muted cardstocks
    final suitColor = card.suit.isRed
        ? (ench == CardEnchantment.gold
            ? const Color(0xFFB5324B) // Deep crimson on matte champagne brass
            : (ench == CardEnchantment.kingdom ||
                    ench == CardEnchantment.multicolor
                ? const Color(0xFFC43D56)
                : EndfieldColors.magenta))
        : EndfieldColors.ink;

    final borderColor = selected
        ? EndfieldColors.ink
        : (ench != null
            ? EndfieldColors.enchantmentColor(ench)
            : EndfieldColors.borderBright);

    final isFaceCard = card.rank.isFace;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: EndfieldColors.paperCard,
        borderRadius: _CardBack.cardRadius,
        border: Border.all(
          color: borderColor,
          width: selected ? 2.2 : (ench != null ? 1.4 : 1.0),
        ),
        boxShadow: [
          BoxShadow(
            color: ench != null
                ? EndfieldColors.enchantmentColor(ench).withValues(alpha: 0.18)
                : const Color(0x22152331),
            blurRadius: ench != null ? 6 : 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          if (ench != null)
            Positioned.fill(
              child: _EnchantmentAnimatedSurface(enchantment: ench),
            ),

          // Royal Endfield rabbit silhouette for face cards (J / Q / K)
          if (isFaceCard)
            Positioned.fill(
              child: CustomPaint(
                painter: _FaceCardRabbitPainter(
                  rank: card.rank,
                  inkColor: suitColor.withValues(alpha: compact ? 0.90 : 0.94),
                  subtleLineColor: suitColor.withValues(alpha: 0.18),
                ),
              ),
            ),

          // Top-left rank & suit index (bold proportional scale, unobstructed even in tight stacks!)
          Positioned(
            left: (width * 0.065).clamp(2.0, 6.0),
            top: (height * 0.035).clamp(1.5, 4.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  card.displayLabel,
                  style: TextStyle(
                    color: suitColor,
                    fontWeight: FontWeight.w900,
                    fontSize: rankFontSize,
                    letterSpacing: isTwoChar ? -0.6 : 0.0,
                    height: 0.95,
                  ),
                ),
                Text(
                  card.suit.symbol,
                  style: TextStyle(
                    color: suitColor,
                    fontSize: cornerSuitFontSize,
                    height: 0.96,
                  ),
                ),
              ],
            ),
          ),

          // Subtle top-right court mark on J/Q/K so face cards stay recognizable even in tight stacks
          if (isFaceCard && !card.isTemporary)
            Positioned(
              right: compact ? 3 : 5,
              top: compact ? 3 : 5,
              child: CustomPaint(
                size: Size.square(compact ? 6.5 : 9.0),
                painter: _CourtCornerPipPainter(
                  rank: card.rank,
                  color: suitColor.withValues(alpha: 0.68),
                ),
              ),
            ),

          // Bold pure-vector bottom-right suit mark (tight-bounded flush to right edge across all platforms);
          // lower-left anchor suit for J/Q/K face cards.
          if (!isFaceCard)
            Positioned(
              right: (width * 0.03).clamp(1.0, 2.5),
              bottom: (height * 0.03).clamp(1.0, 3.0),
              child: CustomPaint(
                size: Size.square(mainSuitSize),
                painter: _SuitPipPainter(
                  suit: card.suit,
                  color: suitColor.withValues(alpha: compact ? 0.92 : 0.96),
                ),
              ),
            )
          else
            Positioned(
              left: compact ? 3.5 : 6,
              bottom: compact ? 3.5 : 7,
              child: Text(
                card.suit.symbol,
                style: TextStyle(
                  color: suitColor.withValues(alpha: 0.88),
                  fontSize: compact ? 10.5 : 15,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                ),
              ),
            ),

          if (card.isTemporary)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                color: EndfieldColors.ink,
                child: const Text(
                  '临',
                  style: TextStyle(
                    color: EndfieldColors.yellow,
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pure-vector tight-bounded suit pip (♠ ♥ ♦ ♣) aligned flush to the right edge
/// with zero font side-bearing drift across Android/desktop platforms.
class _SuitPipPainter extends CustomPainter {
  const _SuitPipPainter({
    required this.suit,
    required this.color,
  });

  final CardSuit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    switch (suit) {
      case CardSuit.heart:
        final path = Path()
          ..moveTo(w * 0.50, h * 0.98)
          ..cubicTo(w * 0.14, h * 0.72, 0.0, h * 0.48, 0.0, h * 0.30)
          ..cubicTo(0.0, h * 0.10, w * 0.16, 0.0, w * 0.30, 0.0)
          ..cubicTo(w * 0.41, 0.0, w * 0.48, h * 0.08, w * 0.50, h * 0.18)
          ..cubicTo(w * 0.52, h * 0.08, w * 0.59, 0.0, w * 0.70, 0.0)
          ..cubicTo(w * 0.84, 0.0, w, h * 0.10, w, h * 0.30)
          ..cubicTo(w, h * 0.48, w * 0.86, h * 0.72, w * 0.50, h * 0.98)
          ..close();
        canvas.drawPath(path, paint);

      case CardSuit.spade:
        final leaf = Path()
          ..moveTo(w * 0.50, 0.0)
          ..cubicTo(w * 0.86, h * 0.28, w, h * 0.48, w, h * 0.64)
          ..cubicTo(w, h * 0.80, w * 0.86, h * 0.87, w * 0.72, h * 0.85)
          ..cubicTo(w * 0.61, h * 0.84, w * 0.54, h * 0.78, w * 0.50, h * 0.71)
          ..cubicTo(w * 0.46, h * 0.78, w * 0.39, h * 0.84, w * 0.28, h * 0.85)
          ..cubicTo(w * 0.14, h * 0.87, 0.0, h * 0.80, 0.0, h * 0.64)
          ..cubicTo(0.0, h * 0.48, w * 0.14, h * 0.28, w * 0.50, 0.0)
          ..close();
        final stem = Path()
          ..moveTo(w * 0.46, h * 0.66)
          ..quadraticBezierTo(w * 0.44, h * 0.88, w * 0.28, h)
          ..lineTo(w * 0.72, h)
          ..quadraticBezierTo(w * 0.56, h * 0.88, w * 0.54, h * 0.66)
          ..close();
        canvas.drawPath(leaf, paint);
        canvas.drawPath(stem, paint);

      case CardSuit.diamond:
        // Architectural diamond right-aligned flush to x = w so it never looks inset
        final cx = w * 0.58;
        final rx = w * 0.42;
        final path = Path()
          ..moveTo(cx, 0.0)
          ..quadraticBezierTo(cx + rx * 0.36, h * 0.32, cx + rx, h * 0.50)
          ..quadraticBezierTo(cx + rx * 0.36, h * 0.68, cx, h)
          ..quadraticBezierTo(cx - rx * 0.36, h * 0.68, cx - rx, h * 0.50)
          ..quadraticBezierTo(cx - rx * 0.36, h * 0.32, cx, 0.0)
          ..close();
        canvas.drawPath(path, paint);

      case CardSuit.club:
        final r = w * 0.255;
        canvas.drawCircle(Offset(w * 0.50, h * 0.26), r, paint);
        canvas.drawCircle(Offset(w * 0.255, h * 0.56), r, paint);
        canvas.drawCircle(Offset(w * 0.745, h * 0.56), r, paint);
        canvas.drawCircle(Offset(w * 0.50, h * 0.48), r * 0.55, paint);
        final stem = Path()
          ..moveTo(w * 0.46, h * 0.54)
          ..quadraticBezierTo(w * 0.44, h * 0.86, w * 0.28, h)
          ..lineTo(w * 0.72, h)
          ..quadraticBezierTo(w * 0.56, h * 0.86, w * 0.54, h * 0.54)
          ..close();
        canvas.drawPath(stem, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SuitPipPainter oldDelegate) =>
      oldDelegate.suit != suit || oldDelegate.color != color;
}

/// Tiny top-right geometric pip distinguishing J (diamond), Q (petal crown), and K (3-peak crown).
class _CourtCornerPipPainter extends CustomPainter {
  const _CourtCornerPipPainter({
    required this.rank,
    required this.color,
  });

  final CardRank rank;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (rank) {
      case CardRank.jack:
        final path = Path()
          ..moveTo(w * 0.5, 0)
          ..lineTo(w * 0.92, h * 0.5)
          ..lineTo(w * 0.5, h)
          ..lineTo(w * 0.08, h * 0.5)
          ..close();
        canvas.drawPath(path, paint);
      case CardRank.queen:
        // Slender pearl-tipped tiara silhouette
        final path = Path()
          ..moveTo(w * 0.10, h * 0.88)
          ..lineTo(w * 0.04, h * 0.36)
          ..lineTo(w * 0.34, h * 0.56)
          ..lineTo(w * 0.50, h * 0.12)
          ..lineTo(w * 0.66, h * 0.56)
          ..lineTo(w * 0.96, h * 0.36)
          ..lineTo(w * 0.90, h * 0.88)
          ..close();
        canvas.drawPath(path, paint);
      case CardRank.king:
        // Bold royal 3-peak crown with flat base
        final path = Path()
          ..moveTo(w * 0.08, h * 0.92)
          ..lineTo(w * 0.08, h * 0.24)
          ..lineTo(w * 0.32, h * 0.52)
          ..lineTo(w * 0.50, h * 0.10)
          ..lineTo(w * 0.68, h * 0.52)
          ..lineTo(w * 0.92, h * 0.24)
          ..lineTo(w * 0.92, h * 0.92)
          ..close();
        canvas.drawPath(path, paint);
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _CourtCornerPipPainter oldDelegate) =>
      oldDelegate.rank != rank || oldDelegate.color != color;
}

/// Official Endfield-inspired monochrome geometric rabbit silhouettes for face cards:
/// - J (侍从兔): jaunty knight/page cap, perked + bent ears, winking sparkle eyes, diamond cravat
/// - Q (王后兔): graceful twin ears, arched pearl tiara, lashed sparkle eyes, ribbon bow collar
/// - K (国王兔): iconic card-back mustache rabbit, royal 3-peak crown, star eye + monocle, bowtie
///
/// Uses `saveLayer` + `BlendMode.clear` for crisp interior cutouts so the real paper stock
/// or animated enchantment foil shines straight through the eyes, mustache, crown, and bowtie!
class _FaceCardRabbitPainter extends CustomPainter {
  const _FaceCardRabbitPainter({
    required this.rank,
    required this.inkColor,
    required this.subtleLineColor,
  });

  final CardRank rank;
  final Color inkColor;
  final Color subtleLineColor;

  void _drawStarEye(Canvas canvas, Offset center, double rx, double ry, Paint p) {
    final path = Path()
      ..moveTo(center.dx, center.dy - ry)
      ..quadraticBezierTo(center.dx + rx * 0.22, center.dy - ry * 0.22, center.dx + rx, center.dy)
      ..quadraticBezierTo(center.dx + rx * 0.22, center.dy + ry * 0.22, center.dx, center.dy + ry)
      ..quadraticBezierTo(center.dx - rx * 0.22, center.dy + ry * 0.22, center.dx - rx, center.dy)
      ..quadraticBezierTo(center.dx - rx * 0.22, center.dy - ry * 0.22, center.dx, center.dy - ry)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle thin drafting corner rule framing the portrait area
    canvas.drawLine(
      Offset(w * 0.08, h * 0.94),
      Offset(w * 0.28, h * 0.94),
      Paint()
        ..color = subtleLineColor
        ..strokeWidth = (w * 0.018).clamp(0.6, 1.2),
    );

    final rect = Offset.zero & size;
    canvas.saveLayer(rect, Paint());

    final fill = Paint()
      ..color = inkColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final cut = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final cutStroke = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (rank) {
      case CardRank.king:
        _paintKing(canvas, w, h, fill, cut, cutStroke);
      case CardRank.queen:
        _paintQueen(canvas, w, h, fill, cut, cutStroke);
      case CardRank.jack:
        _paintJack(canvas, w, h, fill, cut, cutStroke);
      default:
        break;
    }

    canvas.restore();
  }

  /// K: Iconic Endfield mustache rabbit echoing `normal_back.jpg`!
  void _paintKing(
    Canvas canvas,
    double w,
    double h,
    Paint fill,
    Paint cut,
    Paint cutStroke,
  ) {
    // 1. Royal shoulders / tuxedo bust
    final bust = Path()
      ..moveTo(w * 0.30, h * 1.04)
      ..lineTo(w * 0.38, h * 0.84)
      ..quadraticBezierTo(w * 0.42, h * 0.78, w * 0.56, h * 0.77)
      ..lineTo(w * 0.82, h * 0.77)
      ..quadraticBezierTo(w * 0.96, h * 0.78, w * 1.04, h * 0.86)
      ..lineTo(w * 1.04, h * 1.04)
      ..close();
    canvas.drawPath(bust, fill);

    // 2. Slightly tilted blocky Endfield head + tall ears + royal 3-peak crown
    canvas.save();
    canvas.translate(w * 0.68, h * 0.62);
    canvas.rotate(-0.07);

    // Left tall upright rabbit ear
    final leftEar = Path()
      ..moveTo(-w * 0.21, -h * 0.08)
      ..lineTo(-w * 0.20, -h * 0.33)
      ..quadraticBezierTo(-w * 0.14, -h * 0.40, -w * 0.09, -h * 0.30)
      ..lineTo(-w * 0.07, -h * 0.08)
      ..close();
    canvas.drawPath(leftEar, fill);

    // Right tall upright rabbit ear
    final rightEar = Path()
      ..moveTo(w * 0.06, -h * 0.08)
      ..lineTo(w * 0.08, -h * 0.29)
      ..quadraticBezierTo(w * 0.14, -h * 0.37, w * 0.20, -h * 0.28)
      ..lineTo(w * 0.20, -h * 0.08)
      ..close();
    canvas.drawPath(rightEar, fill);

    // Blocky geometric rabbit head
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: w * 0.49,
          height: h * 0.29,
        ),
        Radius.circular(w * 0.065),
      ),
      fill,
    );

    // Chunky royal 3-peak crown nestled across the forehead
    final crown = Path()
      ..moveTo(-w * 0.17, -h * 0.13)
      ..lineTo(-w * 0.19, -h * 0.26)
      ..lineTo(-w * 0.07, -h * 0.19)
      ..lineTo(0, -h * 0.31)
      ..lineTo(w * 0.07, -h * 0.19)
      ..lineTo(w * 0.19, -h * 0.26)
      ..lineTo(w * 0.17, -h * 0.13)
      ..close();
    canvas.drawPath(crown, fill);
    // Clean outline notch separating crown band from head
    cutStroke.strokeWidth = (w * 0.022).clamp(0.7, 1.6);
    canvas.drawLine(Offset(-w * 0.18, -h * 0.13), Offset(w * 0.18, -h * 0.13), cutStroke);
    // 3 tiny cutout diamond jewels on crown peaks
    canvas.drawCircle(Offset(-w * 0.16, -h * 0.23), w * 0.017, cut);
    canvas.drawCircle(Offset(0, -h * 0.265), w * 0.020, cut);
    canvas.drawCircle(Offset(w * 0.16, -h * 0.23), w * 0.017, cut);

    // Cutout left Endfield 4-point star sparkle eye
    _drawStarEye(canvas, Offset(-w * 0.105, -h * 0.01), w * 0.062, h * 0.056, cut);

    // Cutout right monocle eye ring + diagonal lens glint
    final monocleCenter = Offset(w * 0.105, -h * 0.01);
    cutStroke.strokeWidth = (w * 0.026).clamp(0.9, 2.0);
    canvas.drawCircle(monocleCenter, w * 0.068, cutStroke);
    canvas.drawLine(
      monocleCenter + Offset(-w * 0.032, h * 0.022),
      monocleCenter + Offset(w * 0.032, -h * 0.022),
      cutStroke,
    );

    // Iconic curled handlebar mustache cutout!
    final mustache = Path()
      ..moveTo(0, h * 0.062)
      ..cubicTo(-w * 0.05, h * 0.045, -w * 0.09, h * 0.105, -w * 0.16, h * 0.078)
      ..cubicTo(-w * 0.11, h * 0.132, -w * 0.035, h * 0.125, 0, h * 0.098)
      ..cubicTo(w * 0.035, h * 0.125, w * 0.11, h * 0.132, w * 0.16, h * 0.078)
      ..cubicTo(w * 0.09, h * 0.105, w * 0.05, h * 0.045, 0, h * 0.062)
      ..close();
    canvas.drawPath(mustache, cut);

    canvas.restore();

    // 3. Tuxedo bowtie + crisp shirt placket cutout on bust
    final bowtie = Path()
      ..moveTo(w * 0.56, h * 0.82)
      ..lineTo(w * 0.69, h * 0.865)
      ..lineTo(w * 0.82, h * 0.82)
      ..lineTo(w * 0.82, h * 0.91)
      ..lineTo(w * 0.69, h * 0.875)
      ..lineTo(w * 0.56, h * 0.91)
      ..close();
    canvas.drawPath(bowtie, cut);
    canvas.drawRect(Rect.fromLTWH(w * 0.668, h * 0.885, w * 0.044, h * 0.16), cut);
  }

  /// Q: Graceful Queen rabbit with slender twin ears, arched pearl tiara & ribbon bow!
  void _paintQueen(
    Canvas canvas,
    double w,
    double h,
    Paint fill,
    Paint cut,
    Paint cutStroke,
  ) {
    // 1. Poised flared royal collar bust
    final bust = Path()
      ..moveTo(w * 0.34, h * 1.04)
      ..lineTo(w * 0.43, h * 0.85)
      ..quadraticBezierTo(w * 0.49, h * 0.78, w * 0.59, h * 0.78)
      ..lineTo(w * 0.79, h * 0.78)
      ..quadraticBezierTo(w * 0.91, h * 0.78, w * 1.02, h * 0.88)
      ..lineTo(w * 1.02, h * 1.04)
      ..close();
    canvas.drawPath(bust, fill);

    // 2. Slightly tilted sleek head + graceful twin ears + arched tiara
    canvas.save();
    canvas.translate(w * 0.68, h * 0.63);
    canvas.rotate(0.05);

    // Graceful outward-sweeping slender left ear
    final leftEar = Path()
      ..moveTo(-w * 0.18, -h * 0.08)
      ..quadraticBezierTo(-w * 0.23, -h * 0.26, -w * 0.15, -h * 0.37)
      ..quadraticBezierTo(-w * 0.08, -h * 0.34, -w * 0.07, -h * 0.09)
      ..close();
    canvas.drawPath(leftEar, fill);

    // Graceful right ear
    final rightEar = Path()
      ..moveTo(w * 0.07, -h * 0.09)
      ..quadraticBezierTo(w * 0.09, -h * 0.33, w * 0.16, -h * 0.36)
      ..quadraticBezierTo(w * 0.23, -h * 0.25, w * 0.18, -h * 0.08)
      ..close();
    canvas.drawPath(rightEar, fill);

    // Subtle ear inner slits
    cutStroke.strokeWidth = (w * 0.020).clamp(0.6, 1.5);
    canvas.drawLine(Offset(-w * 0.135, -h * 0.14), Offset(-w * 0.145, -h * 0.29), cutStroke);
    canvas.drawLine(Offset(w * 0.135, -h * 0.14), Offset(w * 0.145, -h * 0.28), cutStroke);

    // Sleek rounded head
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: w * 0.44,
          height: h * 0.275,
        ),
        Radius.circular(w * 0.09),
      ),
      fill,
    );

    // Delicate arched pearl tiara across forehead
    final tiara = Path()
      ..moveTo(-w * 0.16, -h * 0.11)
      ..lineTo(-w * 0.14, -h * 0.21)
      ..lineTo(-w * 0.06, -h * 0.15)
      ..lineTo(0, -h * 0.26)
      ..lineTo(w * 0.06, -h * 0.15)
      ..lineTo(w * 0.14, -h * 0.21)
      ..lineTo(w * 0.16, -h * 0.11)
      ..close();
    canvas.drawPath(tiara, fill);
    canvas.drawCircle(Offset(-w * 0.14, -h * 0.225), w * 0.022, fill);
    canvas.drawCircle(Offset(0, -h * 0.275), w * 0.026, fill);
    canvas.drawCircle(Offset(w * 0.14, -h * 0.225), w * 0.022, fill);
    cutStroke.strokeWidth = (w * 0.020).clamp(0.7, 1.5);
    canvas.drawLine(Offset(-w * 0.17, -h * 0.115), Offset(w * 0.17, -h * 0.115), cutStroke);
    // Central cutout diamond gem
    final gem = Path()
      ..moveTo(0, -h * 0.215)
      ..lineTo(w * 0.032, -h * 0.17)
      ..lineTo(0, -h * 0.128)
      ..lineTo(-w * 0.032, -h * 0.17)
      ..close();
    canvas.drawPath(gem, cut);

    // Twin expressive star-oval eyes with tiny outer lash flicks
    _drawStarEye(canvas, Offset(-w * 0.092, -h * 0.005), w * 0.052, h * 0.050, cut);
    _drawStarEye(canvas, Offset(w * 0.092, -h * 0.005), w * 0.052, h * 0.050, cut);
    cutStroke.strokeWidth = (w * 0.018).clamp(0.6, 1.3);
    canvas.drawLine(Offset(-w * 0.145, -h * 0.032), Offset(-w * 0.125, -h * 0.020), cutStroke);
    canvas.drawLine(Offset(w * 0.145, -h * 0.032), Offset(w * 0.125, -h * 0.020), cutStroke);

    // Tiny poised sweet smile
    final smile = Path()
      ..moveTo(-w * 0.042, h * 0.068)
      ..quadraticBezierTo(0, h * 0.098, w * 0.042, h * 0.068);
    canvas.drawPath(smile, cutStroke);

    canvas.restore();

    // 3. Elegant ribbon bow & teardrop jewel cutout on collar
    final bow = Path()
      ..moveTo(w * 0.56, h * 0.83)
      ..lineTo(w * 0.69, h * 0.87)
      ..lineTo(w * 0.82, h * 0.83)
      ..quadraticBezierTo(w * 0.80, h * 0.91, w * 0.69, h * 0.885)
      ..quadraticBezierTo(w * 0.58, h * 0.91, w * 0.56, h * 0.83)
      ..close();
    canvas.drawPath(bow, cut);
    final pendant = Path()
      ..moveTo(w * 0.69, h * 0.90)
      ..lineTo(w * 0.725, h * 0.955)
      ..lineTo(w * 0.69, h * 1.00)
      ..lineTo(w * 0.655, h * 0.955)
      ..close();
    canvas.drawPath(pendant, cut);
  }

  /// J: Lively Knight/Page rabbit with jaunty angled beret, bent ear & winking eye!
  void _paintJack(
    Canvas canvas,
    double w,
    double h,
    Paint fill,
    Paint cut,
    Paint cutStroke,
  ) {
    // 1. Sharp diagonal tunic / cape bust
    final bust = Path()
      ..moveTo(w * 0.30, h * 1.04)
      ..lineTo(w * 0.40, h * 0.84)
      ..lineTo(w * 0.58, h * 0.77)
      ..lineTo(w * 0.84, h * 0.77)
      ..lineTo(w * 1.03, h * 0.88)
      ..lineTo(w * 1.03, h * 1.04)
      ..close();
    canvas.drawPath(bust, fill);

    // 2. Jaunty tilted head + perked left ear + playful bent right ear + beret cap
    canvas.save();
    canvas.translate(w * 0.67, h * 0.63);
    canvas.rotate(-0.10);

    // Tall perked left ear
    final leftEar = Path()
      ..moveTo(-w * 0.19, -h * 0.08)
      ..lineTo(-w * 0.17, -h * 0.33)
      ..quadraticBezierTo(-w * 0.11, -h * 0.39, -w * 0.06, -h * 0.29)
      ..lineTo(-w * 0.05, -h * 0.08)
      ..close();
    canvas.drawPath(leftEar, fill);

    // Playful bent/flopped right ear tip
    final rightEar = Path()
      ..moveTo(w * 0.05, -h * 0.08)
      ..lineTo(w * 0.09, -h * 0.28)
      ..lineTo(w * 0.24, -h * 0.24)
      ..quadraticBezierTo(w * 0.27, -h * 0.20, w * 0.21, -h * 0.16)
      ..lineTo(w * 0.14, -h * 0.19)
      ..lineTo(w * 0.17, -h * 0.08)
      ..close();
    canvas.drawPath(rightEar, fill);

    // Sleek geometric head
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: w * 0.44,
          height: h * 0.27,
        ),
        Radius.circular(w * 0.07),
      ),
      fill,
    );

    // Jaunty angled knight/page beret brim tilted across forehead
    final cap = Path()
      ..moveTo(-w * 0.24, -h * 0.10)
      ..lineTo(-w * 0.18, -h * 0.20)
      ..lineTo(w * 0.22, -h * 0.15)
      ..lineTo(w * 0.24, -h * 0.06)
      ..close();
    canvas.drawPath(cap, fill);
    cutStroke.strokeWidth = (w * 0.022).clamp(0.7, 1.5);
    canvas.drawLine(Offset(-w * 0.22, -h * 0.095), Offset(w * 0.22, -h * 0.06), cutStroke);
    // Tiny diamond cap pin cutout
    final pin = Path()
      ..moveTo(-w * 0.10, -h * 0.175)
      ..lineTo(-w * 0.065, -h * 0.142)
      ..lineTo(-w * 0.10, -h * 0.112)
      ..lineTo(-w * 0.135, -h * 0.142)
      ..close();
    canvas.drawPath(pin, cut);

    // Left sparkling 4-point star eye
    _drawStarEye(canvas, Offset(-w * 0.095, h * 0.012), w * 0.056, h * 0.050, cut);

    // Right playful winking chevron eye
    final wink = Path()
      ..moveTo(w * 0.045, h * 0.024)
      ..lineTo(w * 0.105, -h * 0.012)
      ..lineTo(w * 0.16, h * 0.024);
    cutStroke.strokeWidth = (w * 0.028).clamp(0.9, 2.0);
    canvas.drawPath(wink, cutStroke);

    // Cheeky smirk slash
    cutStroke.strokeWidth = (w * 0.020).clamp(0.7, 1.4);
    canvas.drawLine(Offset(-w * 0.03, h * 0.088), Offset(w * 0.06, h * 0.072), cutStroke);

    canvas.restore();

    // 3. Diagonal knight sash + diamond cravat pin cutout
    cutStroke.strokeWidth = (w * 0.034).clamp(1.2, 2.6);
    canvas.drawLine(Offset(w * 0.45, h * 1.03), Offset(w * 0.85, h * 0.78), cutStroke);
    final cravat = Path()
      ..moveTo(w * 0.67, h * 0.82)
      ..lineTo(w * 0.73, h * 0.90)
      ..lineTo(w * 0.67, h * 0.99)
      ..lineTo(w * 0.61, h * 0.90)
      ..close();
    canvas.drawPath(cravat, cut);
  }

  @override
  bool shouldRepaint(covariant _FaceCardRabbitPainter oldDelegate) =>
      oldDelegate.rank != rank ||
      oldDelegate.inkColor != inkColor ||
      oldDelegate.subtleLineColor != subtleLineColor;
}

/// Demand-driven animated surface for all 4 official-style enchantments.
/// Attaches to the single shared [EnchantmentClockScope] controller so even
/// 60 enchanted cards on screen share only 1 repeating Ticker.
class _EnchantmentAnimatedSurface extends StatefulWidget {
  const _EnchantmentAnimatedSurface({required this.enchantment});
  final CardEnchantment enchantment;

  @override
  State<_EnchantmentAnimatedSurface> createState() =>
      _EnchantmentAnimatedSurfaceState();
}

class _EnchantmentAnimatedSurfaceState
    extends State<_EnchantmentAnimatedSurface> {
  EnchantmentClockController? _clock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextClock = EnchantmentClockScope.maybeOf(context);
    if (nextClock != _clock) {
      _clock?.detach();
      _clock = nextClock;
      _clock?.attach();
    }
  }

  @override
  void dispose() {
    _clock?.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clock = _clock;
    if (clock == null) {
      return CustomPaint(
        painter: _EnchantmentSurfacePainter(
          enchantment: widget.enchantment,
          phase: 0.32,
        ),
      );
    }

    return AnimatedBuilder(
      animation: clock.listenable,
      builder: (context, _) {
        return CustomPaint(
          painter: _EnchantmentSurfacePainter(
            enchantment: widget.enchantment,
            phase: clock.value,
          ),
        );
      },
    );
  }
}

class _EnchantmentSurfacePainter extends CustomPainter {
  const _EnchantmentSurfacePainter({
    required this.enchantment,
    required this.phase,
  });

  final CardEnchantment enchantment;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    switch (enchantment) {
      case CardEnchantment.gold:
        _paintGoldFoil(canvas, size);
      case CardEnchantment.retrospect:
        _paintRetrospectRings(canvas, size);
      case CardEnchantment.multicolor:
        _paintMulticolorHolo(canvas, size);
      case CardEnchantment.kingdom:
        _paintKingdomCrowns(canvas, size);
    }
  }

  // Centralized YHMX low-saturation print palettes (easy to tune anytime!)
  static const List<Color> _goldBaseColors = [
    Color(0xFFEDE0AC), // Soft champagne highlight
    Color(0xFFDFCB82), // Matte brass midtone
    Color(0xFFCBB05D), // Warm muted gold shadow
  ];
  static const List<Color> _retrospectBaseColors = [
    Color(0xFFF3F4F6),
    Color(0xFFE7EAEE),
  ];
  static const List<Color> _multicolorBaseColors = [
    Color(0xFFD6ECF6), // Misty aqua silk
    Color(0xFFECD5E7), // Soft dusty rose-pink
    Color(0xFFD7DCF3), // Cool periwinkle mist
    Color(0xFFD3ECE3), // Soft mint pearl
    Color(0xFFEBE0F2), // Airy lavender pearl
  ];

  /// 黄金: Matte champagne brass foil cardstock with periodic crisp diagonal sheen.
  void _paintGoldFoil(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _goldBaseColors,
        ).createShader(rect),
    );

    // Subtle geometric triangular foil facets
    void drawTri(Offset a, Offset b, Offset c, Color color) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    drawTri(
      Offset(0, 0),
      Offset(w * 0.58, 0),
      Offset(w * 0.24, h * 0.42),
      const Color(0x2EFFF8D4),
    );
    drawTri(
      Offset(w * 0.58, 0),
      Offset(w, 0),
      Offset(w * 0.66, h * 0.36),
      const Color(0x1F9A7B2C),
    );
    drawTri(
      Offset(w * 0.24, h * 0.42),
      Offset(w * 0.66, h * 0.36),
      Offset(w * 0.44, h * 0.78),
      const Color(0x26FFF5C4),
    );
    drawTri(
      Offset(0, h * 0.48),
      Offset(w * 0.44, h * 0.78),
      Offset(0, h),
      const Color(0x1E8C6E21),
    );
    drawTri(
      Offset(w, h * 0.34),
      Offset(w, h),
      Offset(w * 0.44, h * 0.78),
      const Color(0x22FFF7CC),
    );
    drawTri(
      Offset(w * 0.44, h * 0.78),
      Offset(w, h),
      Offset(0, h),
      const Color(0x1A7D621B),
    );

    // Periodic crisp diagonal metallic sheen sweep (4s cycle within 12s shared clock)
    final goldPhase = (phase * 3.0) % 1.0;
    if (goldPhase < 0.32) {
      final p = goldPhase / 0.32;
      final cx = -w * 0.6 + p * (w * 2.2);
      final sheenPath = Path()
        ..moveTo(cx - w * 0.14, h)
        ..lineTo(cx + w * 0.18, 0)
        ..lineTo(cx + w * 0.36, 0)
        ..lineTo(cx + w * 0.04, h)
        ..close();
      canvas.drawPath(
        sheenPath,
        Paint()..color = const Color(0x46FFFDF0),
      );
    }
  }

  /// 回溯: Cool silver-white cardstock with 3 crisp concentric rings emerging
  /// just outside the card width (diameter ≈ 1.10x width), shrinking smoothly
  /// inward toward the center suit, and fading out cleanly.
  void _paintRetrospectRings(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width * 0.5, size.height * 0.53);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _retrospectBaseColors,
        ).createShader(rect),
    );

    final maxR = size.width * 0.55;
    final strokeW = (size.width * 0.036).clamp(1.2, 2.8);

    // 3 staggered rings smoothly shrinking inward (4s per ring within 12s clock -> new ring every ~1.33s)
    const ringCount = 3;
    for (int i = 0; i < ringCount; i++) {
      final p = (phase * 3.0 + i / ringCount) % 1.0;
      final radius = maxR * (1.0 - p * 0.90);
      if (radius <= 1.2) continue;

      double opacity;
      if (p < 0.16) {
        opacity = p / 0.16;
      } else if (p > 0.76) {
        opacity = (1.0 - p) / 0.24;
      } else {
        opacity = 1.0;
      }
      final alpha = (opacity * 0.44).clamp(0.0, 0.48);

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0xFF5D6673).withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW * (0.76 + (1.0 - p) * 0.30),
      );
    }
  }

  /// 多彩 (Option A): Silky low-saturation pearlescent holographic cardstock
  /// with zero grid lines — drifting multi-hue silk washes and feathered
  /// diagonal reflection ribbons inspired by real iridescent foil.
  void _paintMulticolorHolo(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    final holoPhase = (phase * 3.0) % 1.0;
    final theta = holoPhase * 2 * math.pi;
    final wave = math.sin(theta);
    final wave2 = math.cos(theta);

    // 1. Luminous low-saturation pearlescent rainbow base (slowly shifting angle)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-0.9 + wave * 0.5, -1.0 + wave2 * 0.35),
          end: Alignment(0.9 - wave * 0.5, 1.0 - wave2 * 0.35),
          colors: _multicolorBaseColors,
          stops: const [0.0, 0.27, 0.53, 0.78, 1.0],
        ).createShader(rect),
    );

    // 2. Two counter-drifting translucent silk color pools so hues melt organically
    final poolRadius = math.max(w, h) * 0.85;
    final roseCenter = Offset(
      w * (0.28 + 0.44 * (0.5 + 0.5 * wave)),
      h * (0.26 + 0.22 * (0.5 + 0.5 * wave2)),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(
            (roseCenter.dx / w) * 2 - 1,
            (roseCenter.dy / h) * 2 - 1,
          ),
          radius: poolRadius / math.min(w, h),
          colors: const [
            Color(0x52F6C8E2), // Soft blush silk glow
            Color(0x20D9CEFA), // Pale lilac transition
            Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    final aquaCenter = Offset(
      w * (0.72 - 0.44 * (0.5 + 0.5 * wave2)),
      h * (0.76 - 0.26 * (0.5 + 0.5 * wave)),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(
            (aquaCenter.dx / w) * 2 - 1,
            (aquaCenter.dy / h) * 2 - 1,
          ),
          radius: poolRadius / math.min(w, h),
          colors: const [
            Color(0x4CBBEBF5), // Soft misty aqua glow
            Color(0x1EC8F0E0), // Pale mint fade
            Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // 3. Feathered diagonal pearl sheen ribbons (no hard edges, silky holographic sweep)
    final diagShift = -0.8 + 1.6 * (0.5 + 0.5 * wave);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(diagShift - 0.65, -1.0),
          end: Alignment(diagShift + 0.65, 1.0),
          colors: const [
            Color(0x00FFFFFF),
            Color(0x1EF5FAFF),
            Color(0x66FFFFFF), // Soft pearlescent crest
            Color(0x24FCEAF6),
            Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.30, 0.50, 0.68, 1.0],
        ).createShader(rect),
    );

    final diagShift2 = 0.7 - 1.4 * (0.5 + 0.5 * wave2);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(diagShift2 - 0.45, -1.0),
          end: Alignment(diagShift2 + 0.45, 1.0),
          colors: const [
            Color(0x00FFFFFF),
            Color(0x38E0F7FF),
            Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.50, 1.0],
        ).createShader(rect),
    );
  }

  /// 王国 (Option B): Misty blueprint-blue cardstock with 3 refined curved royal
  /// crowns gliding in staggered embossed relief from outside the top-right edge
  /// to outside the bottom-left edge — shrinking 100% -> 50%, fading 100% -> 50%,
  /// with gentle lateral stagger, breeze sway, and soft tilt so they never look queued.
  void _paintKingdomCrowns(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    final kingdomPhase = (phase * 3.0) % 1.0;

    // Subtle breathing diagonal misty blue wash
    final mistShift = math.sin(kingdomPhase * 2 * math.pi) * 0.25;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(0.6 + mistShift, -1.0),
          end: Alignment(-0.6 + mistShift, 1.0),
          colors: const [
            Color(0xFFCDE4F0),
            Color(0xFFB3D5E6),
            Color(0xFF9AC3D8),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // Subtle diagonal blueprint highlight band along the drift direction
    final bandShift = (kingdomPhase - 0.5) * w * 0.22;
    final mistBand = Path()
      ..moveTo(w * 0.40 + bandShift, 0)
      ..lineTo(w * 0.72 + bandShift, 0)
      ..lineTo(w * 0.14 + bandShift, h)
      ..lineTo(-w * 0.18 + bandShift, h)
      ..close();
    canvas.drawPath(mistBand, Paint()..color = const Color(0x1EFFFFFF));

    // Entry slightly outside TR edge -> exit slightly outside BL edge
    final start = Offset(w * 1.04, -h * 0.04);
    final end = Offset(-w * 0.08, h * 1.04);
    final crownW = (w * 0.48).clamp(14.0, 52.0);
    final crownH = crownW * 0.66;

    // Per-crown staggered lateral offsets & base tilts to break robotic straight-line queueing
    const lateralOffsets = [-0.075, 0.085, -0.025];
    const baseTiltDegs = [-10.0, -4.0, -13.0];

    const crownCount = 3;
    for (int i = 0; i < crownCount; i++) {
      final p = (kingdomPhase + i / crownCount) % 1.0;
      final linearPos = Offset.lerp(start, end, p)!;
      final sway = math.sin((p * 2.0 + i * 0.7) * math.pi) * w * 0.022;
      final pos = Offset(
        linearPos.dx + lateralOffsets[i] * w + sway,
        linearPos.dy + lateralOffsets[i] * h * 0.42,
      );

      // Smoothly shrink 100% -> 50% and fade opacity 100% -> 50%
      final scale = 1.0 - p * 0.50;
      double opacity = 1.0 - p * 0.50;
      if (p < 0.05) {
        opacity *= p / 0.05;
      } else if (p > 0.90) {
        opacity *= (1.0 - p) / 0.10;
      }
      opacity = opacity.clamp(0.0, 1.0);

      // Gentle breeze tilt straightening slightly as it descends (-10° -> +2°)
      final angleRad = (baseTiltDegs[i] + p * 12.0) * math.pi / 180.0;

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angleRad);
      _drawCrown(
        canvas,
        center: Offset.zero,
        width: crownW * scale,
        height: crownH * scale,
        fill: const Color(0xFFEDF7FC).withValues(alpha: opacity * 0.86),
        stroke: const Color(0xFF3E7898).withValues(alpha: opacity * 0.40),
        jewelTint: const Color(0xFF5D9AB8).withValues(alpha: opacity * 0.34),
      );
      canvas.restore();
    }
  }

  /// Refined symmetrical curved royal crown echoing Endfield's official kingdom emblem.
  void _drawCrown(
    Canvas canvas, {
    required Offset center,
    required double width,
    required double height,
    required Color fill,
    required Color stroke,
    required Color jewelTint,
  }) {
    final l = center.dx - width / 2;
    final r = center.dx + width / 2;
    final t = center.dy - height / 2;
    final b = center.dy + height / 2;
    final bandTop = b - height * 0.24;
    final peakTop = t + height * 0.08;
    final sidePeakY = t + height * 0.30;
    final valleyY = t + height * 0.56;

    // Graceful outward-flaring crown body with curved valleys
    final body = Path()
      ..moveTo(l + width * 0.14, bandTop)
      ..quadraticBezierTo(l + width * 0.07, bandTop - height * 0.22, l + width * 0.03, sidePeakY)
      ..quadraticBezierTo(l + width * 0.18, valleyY, center.dx - width * 0.14, valleyY - height * 0.06)
      ..quadraticBezierTo(center.dx - width * 0.08, peakTop + height * 0.18, center.dx, peakTop)
      ..quadraticBezierTo(center.dx + width * 0.08, peakTop + height * 0.18, center.dx + width * 0.14, valleyY - height * 0.06)
      ..quadraticBezierTo(r - width * 0.18, valleyY, r - width * 0.03, sidePeakY)
      ..quadraticBezierTo(r - width * 0.07, bandTop - height * 0.22, r - width * 0.14, bandTop)
      ..close();

    final strokePaint = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = (width * 0.032).clamp(0.65, 1.5)
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(body, Paint()..color = fill);
    canvas.drawPath(body, strokePaint);

    // Subtle jewel pearl tips on the 3 peaks
    final pearlR = (width * 0.048).clamp(0.9, 2.5);
    final fillPaint = Paint()..color = fill;
    for (final pt in [
      Offset(l + width * 0.03, sidePeakY - pearlR * 0.5),
      Offset(center.dx, peakTop - pearlR * 0.6),
      Offset(r - width * 0.03, sidePeakY - pearlR * 0.5),
    ]) {
      canvas.drawCircle(pt, pearlR, fillPaint);
      canvas.drawCircle(pt, pearlR, strokePaint);
    }

    // Layered double-edge crown base band
    final bandRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(l + width * 0.13, bandTop + height * 0.045, r - width * 0.13, b),
      Radius.circular(height * 0.05),
    );
    canvas.drawRRect(bandRect, fillPaint);
    canvas.drawRRect(bandRect, strokePaint);

    // 3 tiny carved diamond studs inside the crown band
    if (width >= 18) {
      final studY = (bandTop + height * 0.045 + b) / 2;
      final studR = (height * 0.055).clamp(0.8, 2.2);
      final studPaint = Paint()..color = jewelTint;
      for (final dx in [-width * 0.18, 0.0, width * 0.18]) {
        final c = Offset(center.dx + dx, studY);
        final diamond = Path()
          ..moveTo(c.dx, c.dy - studR)
          ..lineTo(c.dx + studR * 0.9, c.dy)
          ..lineTo(c.dx, c.dy + studR)
          ..lineTo(c.dx - studR * 0.9, c.dy)
          ..close();
        canvas.drawPath(diamond, studPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EnchantmentSurfacePainter oldDelegate) =>
      oldDelegate.enchantment != enchantment || oldDelegate.phase != phase;
}
