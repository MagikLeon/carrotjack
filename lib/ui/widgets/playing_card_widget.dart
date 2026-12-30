import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/card_model.dart';
import '../theme/endfield_theme.dart';
import 'enchantment_clock.dart';
import 'wushu_icon.dart';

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
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
        child: SizedBox(
          width: width,
          height: height,
          child: faceUp && card != null && !card!.isBlindHidden
              ? _CardFace(
                  card: card!,
                  width: width,
                  height: height,
                  selected: selected,
                )
              : _CardBack(
                  width: width,
                  height: height,
                  enchantment:
                      backEnchantment ??
                      (card?.isBlindHidden == true &&
                              card?.enchantment == CardEnchantment.ember
                          ? null
                          : card?.enchantment),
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
          EnchantmentIconWidget.assetPath(ench),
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

  static Color emberTierColor(int tier) {
    return switch (tier.clamp(1, 3)) {
      1 => const Color(0xFFD9531E), // Tier 1: warm scorched orange
      2 => const Color(0xFFC93A16), // Tier 2: blazing orange-red
      _ => const Color(0xFFA81912), // Tier 3: deep flame crimson
    };
  }

  @override
  Widget build(BuildContext context) {
    final compact = width < 52;
    final ench = card.enchantment;
    final isEmber = ench == CardEnchantment.ember;
    final emberTier = card.resolvedEmberTier;
    final emberAccent = isEmber ? emberTierColor(emberTier) : null;
    final isTwoChar = card.displayLabel.length > 1;
    final rankFontSize = (width * (isTwoChar ? 0.29 : 0.34)).clamp(9.0, 32.0);
    final cornerSuitFontSize = (width * 0.28).clamp(8.5, 26.0);
    final mainSuitSize = (width * 0.52).clamp(14.0, 52.0);

    // Restrained YHMX print inks tuned for crisp readability on muted cardstocks
    final suitColor = card.suit.isRed
        ? (ench == CardEnchantment.gold
              ? const Color(0xFFB5324B) // Deep crimson on matte champagne brass
              : (ench == CardEnchantment.ember
                    ? const Color(
                        0xFFBC1E3B,
                      ) // Crisp deep crimson on warm-white ember center
                    : (ench == CardEnchantment.kingdom ||
                              ench == CardEnchantment.multicolor
                          ? const Color(0xFFC43D56)
                          : EndfieldColors.magenta)))
        : EndfieldColors.ink;

    final borderColor = selected
        ? EndfieldColors.ink
        : (isEmber
              ? emberAccent!
              : (ench != null
                    ? EndfieldColors.enchantmentColor(ench)
                    : EndfieldColors.borderBright));

    final isFaceCard = card.rank.isFace;
    final isAceCard = card.rank.isAce;
    final hasSpecialEmblem = isFaceCard || isAceCard;
    final emberGlyphSize = (width * 0.21).clamp(8.5, 17.5);
    final emberBadgeBottom =
        (compact ? 2.5 : 4.0) +
        emberGlyphSize +
        (compact ? 1.5 : 2.0) +
        (width * 0.036).clamp(1.6, 3.0);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: EndfieldColors.paperCard,
        borderRadius: _CardBack.cardRadius,
        border: Border.all(
          color: borderColor,
          width: selected
              ? 2.2
              : (isEmber
                    ? (emberTier >= 3 ? 1.7 : 1.5)
                    : (ench != null ? 1.4 : 1.0)),
        ),
        boxShadow: [
          BoxShadow(
            color: isEmber
                ? emberAccent!.withValues(alpha: 0.16 + emberTier * 0.05)
                : (ench != null
                      ? EndfieldColors.enchantmentColor(ench)
                            .withValues(alpha: 0.18)
                      : const Color(0x22152331)),
            blurRadius: isEmber
                ? (5.0 + emberTier * 1.2)
                : (ench != null ? 6 : 5),
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          if (ench != null)
            Positioned.fill(
              child: _EnchantmentAnimatedSurface(
                enchantment: ench,
                emberTier: emberTier,
              ),
            ),

          // Precision YHMX compass reticle + oversized suit emblem for Ace (王牌)
          if (isAceCard)
            Positioned.fill(
              child: CustomPaint(
                painter: _AceEmblemPainter(
                  suit: card.suit,
                  inkColor: suitColor.withValues(alpha: compact ? 0.92 : 0.96),
                  compact: compact,
                ),
              ),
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

          // Top-right Ember glyph + 1~3 heat tier bars (staggered below 临 if temporary)
          if (isEmber)
            Positioned(
              right: compact ? 2.5 : 4.0,
              top: card.isTemporary
                  ? (compact ? 15.0 : 17.5)
                  : (compact ? 2.5 : 4.0),
              child: _EmberCornerBadge(
                tier: emberTier,
                color: emberAccent!,
                glyphSize: emberGlyphSize,
                cardWidth: width,
                compact: compact,
              ),
            ),

          // Subtle top-right emblem pip on A / J / Q / K so special cards stay recognizable even in tight stacks;
          // shifts cleanly below the Ember corner badge when both are present.
          if (hasSpecialEmblem && !card.isTemporary)
            Positioned(
              right: compact ? 3 : 5,
              top: isEmber
                  ? emberBadgeBottom + (compact ? 2.0 : 3.5)
                  : (compact ? 3 : 5),
              child: CustomPaint(
                size: Size.square(compact ? 6.5 : 9.0),
                painter: _CourtCornerPipPainter(
                  rank: card.rank,
                  color: suitColor.withValues(alpha: isAceCard ? 0.62 : 0.68),
                ),
              ),
            ),

          // Bold pure-vector bottom-right suit mark for number cards;
          // lower-left anchor suit for J/Q/K face cards; A renders its own centered compass emblem.
          if (!hasSpecialEmblem)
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
          else if (isFaceCard)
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
  const _SuitPipPainter({required this.suit, required this.color});

  final CardSuit suit;
  final Color color;

  /// Reusable pure-vector suit path painter. When [centerDiamond] is true,
  /// diamonds are centered symmetrically inside [rect] (used inside the Ace
  /// compass emblem); otherwise flush-right aligned for bottom-right corner pips.
  static void drawSuit(
    Canvas canvas,
    Rect rect,
    CardSuit suit,
    Paint paint, {
    bool centerDiamond = false,
  }) {
    canvas.save();
    canvas.translate(rect.left, rect.top);
    final w = rect.width;
    final h = rect.height;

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
        final cx = centerDiamond ? w * 0.50 : w * 0.58;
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

    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    drawSuit(canvas, Offset.zero & size, suit, paint);
  }

  @override
  bool shouldRepaint(covariant _SuitPipPainter oldDelegate) =>
      oldDelegate.suit != suit || oldDelegate.color != color;
}

/// Restrained YHMX precision compass crosshair ring + subtle oversized watermark suit
/// framing a centered pure-vector primary suit for Ace (王牌) cards.
class _AceEmblemPainter extends CustomPainter {
  const _AceEmblemPainter({
    required this.suit,
    required this.inkColor,
    required this.compact,
  });

  final CardSuit suit;
  final Color inkColor;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.56, h * 0.62);
    final outerR = math.min(w * 0.355, h * 0.275);
    final innerR = outerR * 0.78;

    // 1. Subtle drafting rule along lower-left edge echoing face cards
    canvas.drawLine(
      Offset(w * 0.08, h * 0.94),
      Offset(w * 0.26, h * 0.94),
      Paint()
        ..color = inkColor.withValues(alpha: 0.20)
        ..strokeWidth = (w * 0.018).clamp(0.6, 1.2),
    );

    // 2. Oversized faint watermark suit behind the compass reticle
    final watermarkSize = outerR * 1.92;
    _SuitPipPainter.drawSuit(
      canvas,
      Rect.fromCenter(
        center: center,
        width: watermarkSize,
        height: watermarkSize,
      ),
      suit,
      Paint()
        ..color = inkColor.withValues(alpha: compact ? 0.065 : 0.08)
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
      centerDiamond: true,
    );

    // 3. Precision segmented outer compass ring (4 clean arcs leaving gaps at cardinal axes)
    final outerStroke = Paint()
      ..color = inkColor.withValues(alpha: compact ? 0.36 : 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.016).clamp(0.7, 1.35)
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;
    final outerRect = Rect.fromCircle(center: center, radius: outerR);
    const gapRad = 0.22; // ~12.6 deg gap at each cardinal axis
    const sweepRad = math.pi / 2 - gapRad * 2;
    for (int i = 0; i < 4; i++) {
      final start = i * (math.pi / 2) + gapRad;
      canvas.drawArc(outerRect, start, sweepRad, false, outerStroke);
    }

    // 4. Inner hairline calibration circle + 45-deg micro ticks (omitted on very tiny cards)
    if (!compact) {
      final innerStroke = Paint()
        ..color = inkColor.withValues(alpha: 0.17)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.010).clamp(0.55, 0.95)
        ..isAntiAlias = true;
      canvas.drawCircle(center, innerR, innerStroke);

      final diagTickPaint = Paint()
        ..color = inkColor.withValues(alpha: 0.32)
        ..strokeWidth = (w * 0.012).clamp(0.6, 1.0)
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 4; i++) {
        final angle = (i * 2 + 1) * math.pi / 4;
        final cosA = math.cos(angle);
        final sinA = math.sin(angle);
        canvas.drawLine(
          center + Offset(cosA * (outerR * 0.88), sinA * (outerR * 0.88)),
          center + Offset(cosA * (outerR * 1.02), sinA * (outerR * 1.02)),
          diagTickPaint,
        );
      }
    }

    // 5. Four cardinal crosshair ticks (N / E / S / W) anchoring the compass
    final tickPaint = Paint()
      ..color = inkColor.withValues(alpha: compact ? 0.46 : 0.44)
      ..strokeWidth = (w * 0.018).clamp(0.75, 1.45)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final tickInner = outerR * (compact ? 0.82 : 0.78);
    final tickOuter = outerR * 1.13;
    for (int i = 0; i < 4; i++) {
      final angle = i * math.pi / 2;
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      canvas.drawLine(
        center + Offset(cosA * tickInner, sinA * tickInner),
        center + Offset(cosA * tickOuter, sinA * tickOuter),
        tickPaint,
      );
    }

    // 6. Crisp centered pure-vector primary suit pip inside the compass
    final suitScale = suit == CardSuit.diamond
        ? (compact ? 1.30 : 1.24)
        : (compact ? 1.24 : 1.18);
    final suitSize = outerR * suitScale;
    _SuitPipPainter.drawSuit(
      canvas,
      Rect.fromCenter(center: center, width: suitSize, height: suitSize),
      suit,
      Paint()
        ..color = inkColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
      centerDiamond: true,
    );
  }

  @override
  bool shouldRepaint(covariant _AceEmblemPainter oldDelegate) =>
      oldDelegate.suit != suit ||
      oldDelegate.inkColor != inkColor ||
      oldDelegate.compact != compact;
}

/// Tiny top-right geometric pip distinguishing A (4-point compass star),
/// J (diamond), Q (petal crown), and K (3-peak crown).
class _CourtCornerPipPainter extends CustomPainter {
  const _CourtCornerPipPainter({required this.rank, required this.color});

  final CardRank rank;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    switch (rank) {
      case CardRank.ace:
        // Sharp 4-point compass star echoing the Ace reticle
        final cx = w * 0.5;
        final cy = h * 0.5;
        final path = Path()
          ..moveTo(cx, 0)
          ..quadraticBezierTo(cx + w * 0.08, cy - h * 0.08, w, cy)
          ..quadraticBezierTo(cx + w * 0.08, cy + h * 0.08, cx, h)
          ..quadraticBezierTo(cx - w * 0.08, cy + h * 0.08, 0, cy)
          ..quadraticBezierTo(cx - w * 0.08, cy - h * 0.08, cx, 0)
          ..close();
        canvas.drawPath(path, paint);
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

/// Official Endfield-inspired monochrome geometric rabbit silhouettes for face cards,
/// matching the card-back (`normal_back.jpg`) half-head-body proportions (~72% tall-eared
/// blocky head : ~28% slim torso, tiny feet & detached floating hands):
/// - J (侍从兔): jaunty angled beret, upright + bent ear, big star eye + wink, diamond cravat, asymmetric salute/tucked hands
/// - Q (王后兔): sleek tall ears, arched pearl tiara, twin big oval-star eyes, ribbon bow, mini-gown torso, poised star-pip hands
/// - K (国王兔): iconic card-back mustache rabbit, broad tall ears + 3-peak crown, oval-star eye + monocle with stem, sharp bowtie, crosshair `+` floating hands
///
/// Uses `saveLayer` + `BlendMode.clear` for crisp interior cutouts so the real paper stock
/// or animated enchantment foil shines straight through the eyes, mustache, crown, and hand marks!
class _FaceCardRabbitPainter extends CustomPainter {
  const _FaceCardRabbitPainter({
    required this.rank,
    required this.inkColor,
    required this.subtleLineColor,
  });

  final CardRank rank;
  final Color inkColor;
  final Color subtleLineColor;

  /// Sharp 4-point star path (used for eyes & hand emblems).
  void _drawFourPointStar(
    Canvas canvas,
    Offset center,
    double rx,
    double ry,
    Paint p, {
    double pinch = 0.24,
  }) {
    final path = Path()
      ..moveTo(center.dx, center.dy - ry)
      ..quadraticBezierTo(
        center.dx + rx * pinch,
        center.dy - ry * pinch,
        center.dx + rx,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + rx * pinch,
        center.dy + ry * pinch,
        center.dx,
        center.dy + ry,
      )
      ..quadraticBezierTo(
        center.dx - rx * pinch,
        center.dy + ry * pinch,
        center.dx - rx,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - rx * pinch,
        center.dy - ry * pinch,
        center.dx,
        center.dy - ry,
      )
      ..close();
    canvas.drawPath(path, p);
  }

  /// Card-back style big vertical oval eye with crisp 4-point star pupil inside.
  void _drawCardBackStarEye(
    Canvas canvas,
    Offset center,
    double rx,
    double ry,
    Paint cut,
    Paint fill,
  ) {
    canvas.drawOval(
      Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
      cut,
    );
    _drawFourPointStar(canvas, center, rx * 0.78, ry * 0.78, fill, pinch: 0.26);
  }

  /// Compact slim card-back torso column splitting into two tiny stubby rounded feet at bottom.
  void _drawSlimBodyAndFeet(
    Canvas canvas, {
    required double cx,
    required double topY,
    required double bottomY,
    required double colW,
    required double footSpanW,
    required Paint fill,
    required Paint cut,
  }) {
    final h = bottomY - topY;
    final body = Path()
      ..moveTo(cx - colW * 0.5, topY)
      ..lineTo(cx + colW * 0.5, topY)
      ..lineTo(cx + colW * 0.54, bottomY - h * 0.24)
      ..quadraticBezierTo(
        cx + footSpanW * 0.52,
        bottomY - h * 0.20,
        cx + footSpanW * 0.50,
        bottomY,
      )
      ..lineTo(cx - footSpanW * 0.50, bottomY)
      ..quadraticBezierTo(
        cx - footSpanW * 0.52,
        bottomY - h * 0.20,
        cx - colW * 0.54,
        bottomY - h * 0.24,
      )
      ..close();
    canvas.drawPath(body, fill);

    // Iconic center slit separating the two tiny feet (matching normal_back.jpg)
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(cx, bottomY - h * 0.14),
        width: colW * 0.26,
        height: h * 0.34,
      ),
      cut,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle thin drafting corner rule framing the portrait area
    canvas.drawLine(
      Offset(w * 0.08, h * 0.94),
      Offset(w * 0.26, h * 0.94),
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
    final fillStroke = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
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
        _paintKing(canvas, w, h, fill, fillStroke, cut, cutStroke);
      case CardRank.queen:
        _paintQueen(canvas, w, h, fill, cut, cutStroke);
      case CardRank.jack:
        _paintJack(canvas, w, h, fill, cut, cutStroke);
      default:
        break;
    }

    canvas.restore();
  }

  /// K: Iconic Endfield card-back mustache rabbit — tall broad ears, sharp boxy head
  /// with cheek notch, big star-oval eye + monocle with stem, sharp bowtie, slim torso
  /// & tiny feet, plus twin detached floating crosshair (`+`) circle hands!
  void _paintKing(
    Canvas canvas,
    double w,
    double h,
    Paint fill,
    Paint fillStroke,
    Paint cut,
    Paint cutStroke,
  ) {
    // 1. Slim card-back body: large crisp bowtie + narrow torso + tiny twin feet
    final bodyCx = w * 0.65;
    final bowtie = Path()
      ..moveTo(bodyCx - w * 0.145, h * 0.785)
      ..lineTo(bodyCx, h * 0.832)
      ..lineTo(bodyCx + w * 0.145, h * 0.785)
      ..lineTo(bodyCx + w * 0.135, h * 0.885)
      ..lineTo(bodyCx, h * 0.850)
      ..lineTo(bodyCx - w * 0.135, h * 0.885)
      ..close();
    canvas.drawPath(bowtie, fill);

    _drawSlimBodyAndFeet(
      canvas,
      cx: bodyCx,
      topY: h * 0.84,
      bottomY: h * 1.005,
      colW: w * 0.115,
      footSpanW: w * 0.25,
      fill: fill,
      cut: cut,
    );

    // K's signature card-back floating crosshair (`+`) circle hands
    final handR = w * 0.064;
    cutStroke.strokeWidth = (w * 0.018).clamp(0.7, 1.4);
    for (final hand in [
      (Offset(w * 0.455, h * 0.898), -0.10),
      (Offset(w * 0.845, h * 0.905), 0.10),
    ]) {
      canvas.save();
      canvas.translate(hand.$1.dx, hand.$1.dy);
      canvas.rotate(hand.$2);
      canvas.drawCircle(Offset.zero, handR, fill);
      final arm = handR * 0.58;
      canvas.drawLine(Offset(-arm, 0), Offset(arm, 0), cutStroke);
      canvas.drawLine(Offset(0, -arm), Offset(0, arm), cutStroke);
      canvas.restore();
    }

    // 2. Big tilted boxy Endfield head + tall broad ears + nestled 3-peak crown (~72% of character height)
    canvas.save();
    canvas.translate(w * 0.64, h * 0.635);
    canvas.rotate(0.06);

    // Broad tall card-back left ear (flat outer slope, curved asymmetric tip)
    final leftEar = Path()
      ..moveTo(-w * 0.235, -h * 0.11)
      ..lineTo(-w * 0.21, -h * 0.38)
      ..quadraticBezierTo(-w * 0.125, -h * 0.405, -w * 0.08, -h * 0.305)
      ..lineTo(-w * 0.075, -h * 0.11)
      ..close();
    canvas.drawPath(leftEar, fill);

    // Broad tall right ear
    final rightEar = Path()
      ..moveTo(w * 0.075, -h * 0.11)
      ..lineTo(w * 0.09, -h * 0.30)
      ..quadraticBezierTo(w * 0.145, -h * 0.39, w * 0.225, -h * 0.355)
      ..lineTo(w * 0.235, -h * 0.11)
      ..close();
    canvas.drawPath(rightEar, fill);

    // Sharp geometric blocky head (minimal rounding to match card back)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: w * 0.49,
          height: h * 0.275,
        ),
        Radius.circular(w * 0.032),
      ),
      fill,
    );

    // Iconic small geometric cheek tab on lower-left jaw (echoing normal_back.jpg!)
    canvas.drawRect(
      Rect.fromLTWH(-w * 0.275, h * 0.045, w * 0.045, h * 0.034),
      fill,
    );

    // Crisp 3-peak royal crown nestled cleanly between the tall ears
    final crown = Path()
      ..moveTo(-w * 0.135, -h * 0.135)
      ..lineTo(-w * 0.15, -h * 0.245)
      ..lineTo(-w * 0.06, -h * 0.185)
      ..lineTo(0, -h * 0.275)
      ..lineTo(w * 0.06, -h * 0.185)
      ..lineTo(w * 0.15, -h * 0.245)
      ..lineTo(w * 0.135, -h * 0.135)
      ..close();
    // Halo clear stroke around crown so it separates cleanly from the broad ears
    cutStroke.strokeWidth = (w * 0.024).clamp(0.8, 1.7);
    canvas.drawPath(crown, cutStroke);
    canvas.drawPath(crown, fill);
    canvas.drawLine(
      Offset(-w * 0.145, -h * 0.135),
      Offset(w * 0.145, -h * 0.135),
      cutStroke,
    );
    canvas.drawCircle(Offset(0, -h * 0.225), w * 0.017, cut);

    // Left eye: big card-back vertical oval with crisp 4-point star pupil
    _drawCardBackStarEye(
      canvas,
      Offset(-w * 0.108, -h * 0.012),
      w * 0.066,
      h * 0.070,
      cut,
      fill,
    );

    // Right eye: bold card-back monocle ring + diagonal lens glint + hanging stem
    final monocleCenter = Offset(w * 0.118, h * 0.005);
    final monocleOuterR = w * 0.088;
    final monocleInnerR = w * 0.060;
    // Outer hanging monocle chain extending neatly to lower-right jaw edge
    fillStroke.strokeWidth = (w * 0.022).clamp(0.8, 1.7);
    canvas.drawLine(
      monocleCenter + Offset(monocleOuterR * 0.85, monocleOuterR * 0.15),
      monocleCenter + Offset(monocleOuterR * 0.85, h * 0.145),
      fillStroke,
    );
    // Crisp monocle ring cutout + diagonal reflection bar across lens
    canvas.drawCircle(monocleCenter, monocleOuterR, cut);
    canvas.drawCircle(monocleCenter, monocleInnerR, fill);
    cutStroke.strokeWidth = (w * 0.026).clamp(0.85, 2.0);
    canvas.drawLine(
      monocleCenter + Offset(-monocleInnerR * 0.72, monocleInnerR * 0.52),
      monocleCenter + Offset(monocleInnerR * 0.72, -monocleInnerR * 0.52),
      cutStroke,
    );

    // Iconic full handlebar mustache cutout near lower face edge
    final mustache = Path()
      ..moveTo(0, h * 0.056)
      ..cubicTo(
        -w * 0.052,
        h * 0.036,
        -w * 0.095,
        h * 0.108,
        -w * 0.172,
        h * 0.076,
      )
      ..cubicTo(-w * 0.118, h * 0.132, -w * 0.036, h * 0.125, 0, h * 0.096)
      ..cubicTo(
        w * 0.036,
        h * 0.125,
        w * 0.118,
        h * 0.132,
        w * 0.172,
        h * 0.076,
      )
      ..cubicTo(w * 0.095, h * 0.108, w * 0.052, h * 0.036, 0, h * 0.056)
      ..close();
    canvas.drawPath(mustache, cut);

    canvas.restore();
  }

  /// Q: Graceful Queen rabbit in matching card-back half-head-body proportions —
  /// tall sweeping twin ears, nestled pearl tiara, twin big oval-star eyes, crisp
  /// ribbon bow + flared mini-gown slim body & tiny feet, and poised star-pip hands!
  void _paintQueen(
    Canvas canvas,
    double w,
    double h,
    Paint fill,
    Paint cut,
    Paint cutStroke,
  ) {
    // 1. Slim regal body: wide ribbon bow + narrow flared mini-gown torso + tiny feet
    final bodyCx = w * 0.65;
    final bow = Path()
      ..moveTo(bodyCx - w * 0.145, h * 0.79)
      ..quadraticBezierTo(bodyCx - w * 0.05, h * 0.805, bodyCx, h * 0.835)
      ..quadraticBezierTo(
        bodyCx + w * 0.05,
        h * 0.805,
        bodyCx + w * 0.145,
        h * 0.79,
      )
      ..quadraticBezierTo(bodyCx + w * 0.13, h * 0.885, bodyCx, h * 0.855)
      ..quadraticBezierTo(
        bodyCx - w * 0.13,
        h * 0.885,
        bodyCx - w * 0.145,
        h * 0.79,
      )
      ..close();
    canvas.drawPath(bow, fill);
    canvas.drawCircle(Offset(bodyCx, h * 0.842), w * 0.022, cut);

    // Petite flared dress-column torso + two little peek-out feet
    final gown = Path()
      ..moveTo(bodyCx - w * 0.052, h * 0.845)
      ..lineTo(bodyCx + w * 0.052, h * 0.845)
      ..lineTo(bodyCx + w * 0.115, h * 0.968)
      ..lineTo(bodyCx + w * 0.125, h * 1.005)
      ..lineTo(bodyCx - w * 0.125, h * 1.005)
      ..lineTo(bodyCx - w * 0.115, h * 0.968)
      ..close();
    canvas.drawPath(gown, fill);
    // Crisp skirt hem accent + foot split notch
    cutStroke.strokeWidth = (w * 0.015).clamp(0.6, 1.1);
    canvas.drawLine(
      Offset(bodyCx - w * 0.105, h * 0.955),
      Offset(bodyCx + w * 0.105, h * 0.955),
      cutStroke,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(bodyCx, h * 0.986),
        width: w * 0.032,
        height: h * 0.048,
      ),
      cut,
    );

    // Q's poised floating hands with crisp 4-point star (`✦`) cutouts
    final handR = w * 0.062;
    for (final pos in [
      Offset(w * 0.455, h * 0.885),
      Offset(w * 0.845, h * 0.902),
    ]) {
      canvas.drawCircle(pos, handR, fill);
      _drawFourPointStar(
        canvas,
        pos,
        handR * 0.62,
        handR * 0.62,
        cut,
        pinch: 0.22,
      );
    }

    // 2. Big sleek boxy head + tall graceful sweeping twin ears + nestled pearl tiara
    canvas.save();
    canvas.translate(w * 0.64, h * 0.635);
    canvas.rotate(-0.04);

    // Tall sweeping broad left ear
    final leftEar = Path()
      ..moveTo(-w * 0.215, -h * 0.10)
      ..quadraticBezierTo(-w * 0.245, -h * 0.27, -w * 0.165, -h * 0.375)
      ..quadraticBezierTo(-w * 0.09, -h * 0.35, -w * 0.075, -h * 0.10)
      ..close();
    canvas.drawPath(leftEar, fill);

    // Tall sweeping broad right ear
    final rightEar = Path()
      ..moveTo(w * 0.075, -h * 0.10)
      ..quadraticBezierTo(w * 0.09, -h * 0.35, w * 0.165, -h * 0.375)
      ..quadraticBezierTo(w * 0.245, -h * 0.27, w * 0.215, -h * 0.10)
      ..close();
    canvas.drawPath(rightEar, fill);

    // Subtle ear inner slits
    cutStroke.strokeWidth = (w * 0.018).clamp(0.6, 1.4);
    canvas.drawLine(
      Offset(-w * 0.15, -h * 0.155),
      Offset(-w * 0.16, -h * 0.295),
      cutStroke,
    );
    canvas.drawLine(
      Offset(w * 0.15, -h * 0.155),
      Offset(w * 0.16, -h * 0.295),
      cutStroke,
    );

    // Sleek geometric head (subtle rounding, keeping Endfield crisp silhouette)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: w * 0.455,
          height: h * 0.265,
        ),
        Radius.circular(w * 0.055),
      ),
      fill,
    );

    // Arched pearl tiara nestled cleanly between the tall ears
    final tiara = Path()
      ..moveTo(-w * 0.135, -h * 0.125)
      ..lineTo(-w * 0.12, -h * 0.215)
      ..lineTo(-w * 0.052, -h * 0.165)
      ..lineTo(0, -h * 0.26)
      ..lineTo(w * 0.052, -h * 0.165)
      ..lineTo(w * 0.12, -h * 0.215)
      ..lineTo(w * 0.135, -h * 0.125)
      ..close();
    cutStroke.strokeWidth = (w * 0.022).clamp(0.75, 1.6);
    canvas.drawPath(tiara, cutStroke);
    canvas.drawPath(tiara, fill);
    canvas.drawCircle(Offset(-w * 0.12, -h * 0.23), w * 0.020, fill);
    canvas.drawCircle(Offset(0, -h * 0.275), w * 0.024, fill);
    canvas.drawCircle(Offset(w * 0.12, -h * 0.23), w * 0.020, fill);
    canvas.drawLine(
      Offset(-w * 0.145, -h * 0.128),
      Offset(w * 0.145, -h * 0.128),
      cutStroke,
    );
    final gem = Path()
      ..moveTo(0, -h * 0.22)
      ..lineTo(w * 0.028, -h * 0.18)
      ..lineTo(0, -h * 0.142)
      ..lineTo(-w * 0.028, -h * 0.18)
      ..close();
    canvas.drawPath(gem, cut);

    // Twin big card-back oval-star eyes + crisp outer lash flicks
    _drawCardBackStarEye(
      canvas,
      Offset(-w * 0.102, -h * 0.006),
      w * 0.058,
      h * 0.062,
      cut,
      fill,
    );
    _drawCardBackStarEye(
      canvas,
      Offset(w * 0.102, -h * 0.006),
      w * 0.058,
      h * 0.062,
      cut,
      fill,
    );
    cutStroke.strokeWidth = (w * 0.018).clamp(0.65, 1.35);
    canvas.drawLine(
      Offset(-w * 0.175, -h * 0.042),
      Offset(-w * 0.150, -h * 0.028),
      cutStroke,
    );
    canvas.drawLine(
      Offset(w * 0.175, -h * 0.042),
      Offset(w * 0.150, -h * 0.028),
      cutStroke,
    );

    // Poised gentle smile
    final smile = Path()
      ..moveTo(-w * 0.046, h * 0.072)
      ..quadraticBezierTo(0, h * 0.102, w * 0.046, h * 0.072);
    canvas.drawPath(smile, cutStroke);

    canvas.restore();
  }

  /// J: Lively Knight/Page rabbit in matching card-back half-head-body proportions —
  /// tall upright + sharply bent ear, jaunty angled beret, big oval-star eye + wink,
  /// diamond page cravat + slim sashed torso & tiny feet, plus playful asymmetric hands!
  void _paintJack(
    Canvas canvas,
    double w,
    double h,
    Paint fill,
    Paint cut,
    Paint cutStroke,
  ) {
    // 1. Slim knight body: pointed diamond cravat collar + narrow sashed torso + tiny feet
    final bodyCx = w * 0.65;
    final collar = Path()
      ..moveTo(bodyCx - w * 0.135, h * 0.785)
      ..lineTo(bodyCx + w * 0.135, h * 0.785)
      ..lineTo(bodyCx, h * 0.895)
      ..close();
    canvas.drawPath(collar, fill);
    // Crisp cutout diamond pin in cravat
    final cravatGem = Path()
      ..moveTo(bodyCx, h * 0.805)
      ..lineTo(bodyCx + w * 0.036, h * 0.840)
      ..lineTo(bodyCx, h * 0.875)
      ..lineTo(bodyCx - w * 0.036, h * 0.840)
      ..close();
    canvas.drawPath(cravatGem, cut);

    _drawSlimBodyAndFeet(
      canvas,
      cx: bodyCx,
      topY: h * 0.845,
      bottomY: h * 1.005,
      colW: w * 0.11,
      footSpanW: w * 0.245,
      fill: fill,
      cut: cut,
    );
    // Diagonal knight belt slash across slim torso
    cutStroke.strokeWidth = (w * 0.022).clamp(0.75, 1.6);
    canvas.drawLine(
      Offset(bodyCx - w * 0.065, h * 0.935),
      Offset(bodyCx + w * 0.065, h * 0.880),
      cutStroke,
    );

    // J's playful asymmetric floating hands:
    // Left hand raised higher with knight diamond (`◆`) cutout; right hand tucked lower with slash
    final handR = w * 0.062;
    final leftHand = Offset(w * 0.455, h * 0.865);
    canvas.drawCircle(leftHand, handR, fill);
    final handDiamond = Path()
      ..moveTo(leftHand.dx, leftHand.dy - handR * 0.56)
      ..lineTo(leftHand.dx + handR * 0.50, leftHand.dy)
      ..lineTo(leftHand.dx, leftHand.dy + handR * 0.56)
      ..lineTo(leftHand.dx - handR * 0.50, leftHand.dy)
      ..close();
    canvas.drawPath(handDiamond, cut);

    final rightHand = Offset(w * 0.840, h * 0.922);
    canvas.drawCircle(rightHand, handR, fill);
    cutStroke.strokeWidth = (w * 0.020).clamp(0.7, 1.5);
    canvas.drawLine(
      rightHand + Offset(-handR * 0.46, handR * 0.36),
      rightHand + Offset(handR * 0.46, -handR * 0.36),
      cutStroke,
    );

    // 2. Jaunty tilted boxy head + broad tall left ear + folded right ear + angled beret
    canvas.save();
    canvas.translate(w * 0.64, h * 0.635);
    canvas.rotate(-0.08);

    // Broad tall upright left ear
    final leftEar = Path()
      ..moveTo(-w * 0.215, -h * 0.10)
      ..lineTo(-w * 0.19, -h * 0.36)
      ..quadraticBezierTo(-w * 0.115, -h * 0.39, -w * 0.065, -h * 0.295)
      ..lineTo(-w * 0.055, -h * 0.10)
      ..close();
    canvas.drawPath(leftEar, fill);

    // Energetic bent/flopped broad right ear
    final rightEar = Path()
      ..moveTo(w * 0.06, -h * 0.10)
      ..lineTo(w * 0.095, -h * 0.31)
      ..lineTo(w * 0.265, -h * 0.26)
      ..quadraticBezierTo(w * 0.295, -h * 0.21, w * 0.235, -h * 0.165)
      ..lineTo(w * 0.16, -h * 0.195)
      ..lineTo(w * 0.19, -h * 0.10)
      ..close();
    canvas.drawPath(rightEar, fill);

    // Crisp boxy geometric head
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: w * 0.46,
          height: h * 0.265,
        ),
        Radius.circular(w * 0.038),
      ),
      fill,
    );

    // Jaunty angled knight/page beret brim across forehead
    final cap = Path()
      ..moveTo(-w * 0.25, -h * 0.105)
      ..lineTo(-w * 0.185, -h * 0.215)
      ..lineTo(w * 0.23, -h * 0.16)
      ..lineTo(w * 0.25, -h * 0.065)
      ..close();
    cutStroke.strokeWidth = (w * 0.022).clamp(0.75, 1.5);
    canvas.drawPath(cap, cutStroke);
    canvas.drawPath(cap, fill);
    canvas.drawLine(
      Offset(-w * 0.235, -h * 0.10),
      Offset(w * 0.235, -h * 0.065),
      cutStroke,
    );
    final pin = Path()
      ..moveTo(-w * 0.10, -h * 0.185)
      ..lineTo(-w * 0.062, -h * 0.15)
      ..lineTo(-w * 0.10, -h * 0.118)
      ..lineTo(-w * 0.138, -h * 0.15)
      ..close();
    canvas.drawPath(pin, cut);

    // Left big card-back oval-star eye
    _drawCardBackStarEye(
      canvas,
      Offset(-w * 0.102, h * 0.012),
      w * 0.060,
      h * 0.062,
      cut,
      fill,
    );

    // Right bold winking chevron eye
    final wink = Path()
      ..moveTo(w * 0.042, h * 0.028)
      ..lineTo(w * 0.112, -h * 0.016)
      ..lineTo(w * 0.178, h * 0.028);
    cutStroke.strokeWidth = (w * 0.030).clamp(0.95, 2.2);
    canvas.drawPath(wink, cutStroke);

    // Cheeky smirk slash
    cutStroke.strokeWidth = (w * 0.022).clamp(0.75, 1.5);
    canvas.drawLine(
      Offset(-w * 0.03, h * 0.092),
      Offset(w * 0.075, h * 0.074),
      cutStroke,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FaceCardRabbitPainter oldDelegate) =>
      oldDelegate.rank != rank ||
      oldDelegate.inkColor != inkColor ||
      oldDelegate.subtleLineColor != subtleLineColor;
}

/// Top-right Ember glyph + 1~3 heat tier indicator bars.
class _EmberCornerBadge extends StatelessWidget {
  const _EmberCornerBadge({
    required this.tier,
    required this.color,
    required this.glyphSize,
    required this.cardWidth,
    required this.compact,
  });

  final int tier;
  final Color color;
  final double glyphSize;
  final double cardWidth;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final clampedTier = tier.clamp(1, 3);
    final barW = (cardWidth * 0.068).clamp(2.5, 5.8);
    final barH = (cardWidth * 0.036).clamp(1.6, 3.0);
    final barGap = compact ? 1.0 : 1.5;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ChangeGlyphIcon.enchantment(
          CardEnchantment.ember,
          size: glyphSize,
          color: color,
        ),
        SizedBox(height: compact ? 1.2 : 2.0),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < 3; i++) ...[
              if (i > 0) SizedBox(width: barGap),
              Container(
                width: barW,
                height: barH,
                color: i < clampedTier ? color : const Color(0x36171819),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Demand-driven animated surface for all 5 enchantments (4 official + Reverie Ember).
/// Attaches to the single shared [EnchantmentClockScope] controller so even
/// 60 enchanted cards on screen share only 1 repeating Ticker.
class _EnchantmentAnimatedSurface extends StatefulWidget {
  const _EnchantmentAnimatedSurface({
    required this.enchantment,
    this.emberTier = 1,
  });
  final CardEnchantment enchantment;
  final int emberTier;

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
          emberTier: widget.emberTier,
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
            emberTier: widget.emberTier,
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
    this.emberTier = 1,
  });

  final CardEnchantment enchantment;
  final double phase;
  final int emberTier;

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
      case CardEnchantment.ember:
        _paintEmberHeat(canvas, size);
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
      canvas.drawPath(sheenPath, Paint()..color = const Color(0x46FFFDF0));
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
      ..quadraticBezierTo(
        l + width * 0.07,
        bandTop - height * 0.22,
        l + width * 0.03,
        sidePeakY,
      )
      ..quadraticBezierTo(
        l + width * 0.18,
        valleyY,
        center.dx - width * 0.14,
        valleyY - height * 0.06,
      )
      ..quadraticBezierTo(
        center.dx - width * 0.08,
        peakTop + height * 0.18,
        center.dx,
        peakTop,
      )
      ..quadraticBezierTo(
        center.dx + width * 0.08,
        peakTop + height * 0.18,
        center.dx + width * 0.14,
        valleyY - height * 0.06,
      )
      ..quadraticBezierTo(
        r - width * 0.18,
        valleyY,
        r - width * 0.03,
        sidePeakY,
      )
      ..quadraticBezierTo(
        r - width * 0.07,
        bandTop - height * 0.22,
        r - width * 0.14,
        bandTop,
      )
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
      Rect.fromLTRB(
        l + width * 0.13,
        bandTop + height * 0.045,
        r - width * 0.13,
        b,
      ),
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

  /// 火种 (Tier 1..3): Ultra-light warm-white cardstock center preserving red
  /// suit legibility, ringed by a scorched-orange radial heat halo, crisp
  /// chamfered-diamond thermal wave lines, rising edge micro-sparks, and an
  /// integer-frequency heartbeat pulse (3x / 4x / 6x per 12s clock = 100% seamless).
  void _paintEmberHeat(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    final tier = emberTier.clamp(1, 3);

    // Integer multiples of the 12s shared clock so phase 0 -> 1 wraps seamlessly.
    final cycles = switch (tier) {
      1 => 3.0, // 4.0s heartbeat
      2 => 4.0, // 3.0s heartbeat
      _ => 6.0, // 2.0s urgent heartbeat
    };
    final beat = (phase * cycles) % 1.0;
    final primaryWave = math.sin(beat * math.pi);
    final secondaryThump = math.max(0.0, math.sin(beat * 2 * math.pi));
    final pulse =
        (0.58 * primaryWave * primaryWave +
                0.42 *
                    secondaryThump *
                    secondaryThump *
                    secondaryThump *
                    secondaryThump)
            .clamp(0.0, 1.0);

    final edgeColor = _CardFace.emberTierColor(tier);
    final warmMidColor = switch (tier) {
      1 => const Color(0xFFF29A4B),
      2 => const Color(0xFFE86A2C),
      _ => const Color(0xFFDF3E1F),
    };

    // 1. Ultra-light warm-white paper base (keeps center crisp for ♥/♦ suits)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFFFEFB),
            tier >= 3 ? const Color(0xFFFFF5EA) : const Color(0xFFFFF9F0),
            tier >= 3 ? const Color(0xFFFFE7D2) : const Color(0xFFFFF0DE),
          ],
          stops: const [0.0, 0.60, 1.0],
        ).createShader(rect),
    );

    // 2. Perimeter radial scorched-orange heat halo (clear center, pulsing edges)
    final midAlpha =
        (switch (tier) {
          1 => 0.08,
          2 => 0.13,
          _ => 0.19,
        }) +
        pulse * (0.04 + tier * 0.02);
    final outerAlpha =
        (switch (tier) {
          1 => 0.24,
          2 => 0.34,
          _ => 0.46,
        }) +
        pulse * (0.08 + tier * 0.03);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.0, -0.05),
          radius: 0.92,
          colors: [
            const Color(0x00FFF8EE),
            const Color(0x00FFF8EE),
            warmMidColor.withValues(alpha: midAlpha.clamp(0.0, 0.55)),
            edgeColor.withValues(alpha: outerAlpha.clamp(0.0, 0.68)),
          ],
          stops: const [0.0, 0.44, 0.74, 1.0],
        ).createShader(rect),
    );

    // Subtle rising heat glow anchored along the bottom rim
    final bottomGlowAlpha = (0.12 + tier * 0.06 + pulse * (0.06 + tier * 0.025))
        .clamp(0.0, 0.48);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: const Alignment(0.0, 0.12),
          colors: [
            edgeColor.withValues(alpha: bottomGlowAlpha),
            warmMidColor.withValues(alpha: bottomGlowAlpha * 0.35),
            const Color(0x00FFFFFF),
          ],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(rect),
    );

    // 3. Sharp chamfered-diamond thermal wave lines (YHMX architectural precision)
    final waveCount = tier == 1 ? 2 : 3;
    final waveCenter = Offset(w * 0.52, h * 0.64);
    final maxRx = w * 0.56;
    final maxRy = h * 0.46;
    final strokeBase = (w * 0.015).clamp(0.65, 1.25);

    for (int i = 0; i < waveCount; i++) {
      final p = (beat + i / waveCount) % 1.0;
      final scale = 0.42 + p * 0.68;
      double fade;
      if (p < 0.18) {
        fade = p / 0.18;
      } else if (p > 0.72) {
        fade = (1.0 - p) / 0.28;
      } else {
        fade = 1.0;
      }
      final lineAlpha = (fade * (0.14 + tier * 0.055)).clamp(0.0, 0.36);
      final rx = maxRx * scale;
      final ry = maxRy * scale;
      final cutX = rx * 0.24;
      final cutY = ry * 0.24;

      final diamond = Path()
        ..moveTo(waveCenter.dx - cutX, waveCenter.dy - ry)
        ..lineTo(waveCenter.dx + cutX, waveCenter.dy - ry)
        ..lineTo(waveCenter.dx + rx, waveCenter.dy - cutY)
        ..lineTo(waveCenter.dx + rx, waveCenter.dy + cutY)
        ..lineTo(waveCenter.dx + cutX, waveCenter.dy + ry)
        ..lineTo(waveCenter.dx - cutX, waveCenter.dy + ry)
        ..lineTo(waveCenter.dx - rx, waveCenter.dy + cutY)
        ..lineTo(waveCenter.dx - rx, waveCenter.dy - cutY)
        ..close();

      canvas.drawPath(
        diamond,
        Paint()
          ..color = edgeColor.withValues(alpha: lineAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeBase,
      );
    }

    // 4. Rising edge micro-sparks along left/right & lower rims (seamless 12s wrap)
    const sparkSpecs =
        <(double xFrac, double phaseOff, double maxRise, double sizeScale)>[
          (0.09, 0.05, 0.56, 1.00),
          (0.91, 0.38, 0.52, 0.95),
          (0.16, 0.68, 0.44, 0.85),
          (0.84, 0.86, 0.48, 0.90),
          // Tier 2+
          (0.06, 0.22, 0.62, 0.80),
          (0.94, 0.58, 0.60, 0.88),
          // Tier 3
          (0.24, 0.14, 0.36, 0.78),
          (0.76, 0.48, 0.38, 0.86),
          (0.50, 0.78, 0.26, 0.82),
        ];
    final sparkCount = switch (tier) {
      1 => 4,
      2 => 6,
      _ => sparkSpecs.length,
    };
    final baseSparkR = (w * 0.028).clamp(1.1, 2.8);

    for (int i = 0; i < sparkCount; i++) {
      final spec = sparkSpecs[i];
      final sp = (beat + spec.$2) % 1.0;
      double alpha;
      if (sp < 0.18) {
        alpha = sp / 0.18;
      } else if (sp > 0.68) {
        alpha = (1.0 - sp) / 0.32;
      } else {
        alpha = 1.0;
      }
      alpha *= (0.48 + tier * 0.14 + pulse * 0.14).clamp(0.0, 0.92);

      final sway = math.sin((sp * 2.0 + i * 0.6) * math.pi) * w * 0.024;
      final cx = w * spec.$1 + sway;
      final cy = h * (0.96 - sp * spec.$3);
      final r = baseSparkR * spec.$4 * (0.75 + 0.35 * (1.0 - sp));

      final sparkPath = Path()
        ..moveTo(cx, cy - r * 1.25)
        ..lineTo(cx + r * 0.85, cy)
        ..lineTo(cx, cy + r * 1.25)
        ..lineTo(cx - r * 0.85, cy)
        ..close();

      canvas.drawPath(
        sparkPath,
        Paint()..color = edgeColor.withValues(alpha: alpha),
      );
      if (r >= 1.5) {
        canvas.drawCircle(
          Offset(cx, cy),
          r * 0.34,
          Paint()
            ..color = const Color(0xFFFFE599).withValues(alpha: alpha * 0.9),
        );
      }
    }

    // 5. Subtle technical inner thermal hairline for Tier 2 & 3
    if (tier >= 2) {
      final inset = (w * 0.042).clamp(2.0, 3.6);
      canvas.drawRect(
        rect.deflate(inset),
        Paint()
          ..color = edgeColor.withValues(
            alpha: (tier == 3 ? 0.24 + pulse * 0.18 : 0.16 + pulse * 0.10)
                .clamp(0.0, 0.48),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = (w * 0.012).clamp(0.6, 1.0),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EnchantmentSurfacePainter oldDelegate) =>
      oldDelegate.enchantment != enchantment ||
      oldDelegate.phase != phase ||
      oldDelegate.emberTier != emberTier;
}
