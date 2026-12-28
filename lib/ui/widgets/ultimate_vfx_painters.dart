import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/endfield_theme.dart';

/// Visual archetype variants supported by `UltimateVfxOverlay`.
enum UltimateVfxKind {
  crown,
  liberation,
  goldCap,
  cluster,
  assimilation,
  tyrant,
  elegy,
  knot,
}

double vfxInterval(double t, double start, double end) {
  if (t <= start) return 0.0;
  if (t >= end) return 1.0;
  return (t - start) / (end - start);
}

double vfxBellCurve(double x) {
  if (x <= 0.0 || x >= 1.0) return 0.0;
  return math.sin(x * math.pi);
}

/// Localized horizontal tactical backdrop band across the tabletop.
/// Keeps top/bottom white paper canvas visible while giving crisp contrast behind the banner.
class TacticalBackdropBandPainter extends CustomPainter {
  const TacticalBackdropBandPainter({
    required this.accentColor,
    required this.secondaryColor,
    required this.bandHeight,
    required this.sweepProgress,
    required this.t,
    required this.scale,
    this.isBreaker = false,
  });

  final Color accentColor;
  final Color secondaryColor;
  final double bandHeight;
  final double sweepProgress;
  final double t;
  final double scale;
  final bool isBreaker;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2 - 4.0 * scale;
    final halfH = bandHeight / 2;
    final bandW = size.width * sweepProgress;
    final left = (size.width - bandW) / 2;
    final bandRect = Rect.fromLTWH(left, cy - halfH, bandW, bandHeight);

    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          EndfieldColors.dialDark.withValues(alpha: 0.0),
          EndfieldColors.dialDark.withValues(alpha: 0.56),
          EndfieldColors.dialDark.withValues(alpha: 0.62),
          EndfieldColors.dialDark.withValues(alpha: 0.56),
          EndfieldColors.dialDark.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.16, 0.5, 0.84, 1.0],
      ).createShader(bandRect);
    canvas.drawRect(bandRect, bgPaint);

    final ruleTop = cy - halfH * 0.80;
    final ruleBot = cy + halfH * 0.80;
    // For bust-prevention breakers, flash vermilion alert lines first then override with accentColor.
    final overrideT =
        isBreaker ? Curves.easeOut.transform(vfxInterval(t, 0.22, 0.36)) : 1.0;
    final resolvedRuleColor = Color.lerp(
      EndfieldColors.magenta,
      accentColor,
      overrideT,
    )!;
    final rulePaint = Paint()
      ..color = resolvedRuleColor.withValues(alpha: 0.90)
      ..strokeWidth = (isBreaker && overrideT < 1.0 ? 2.0 : 1.4);
    canvas.drawLine(
      Offset(left, ruleTop),
      Offset(left + bandW, ruleTop),
      rulePaint,
    );
    canvas.drawLine(
      Offset(left, ruleBot),
      Offset(left + bandW, ruleBot),
      rulePaint,
    );

    final flash = vfxBellCurve(vfxInterval(t, isBreaker ? 0.22 : 0.33, 0.56));
    if (flash > 0.01) {
      final beamPaint = Paint()
        ..color = secondaryColor.withValues(alpha: 0.34 * flash)
        ..strokeWidth = (2.0 + 3.0 * flash) * scale;
      canvas.drawLine(
        Offset(left, cy),
        Offset(left + bandW, cy),
        beamPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TacticalBackdropBandPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.sweepProgress != sweepProgress ||
      oldDelegate.bandHeight != bandHeight ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.isBreaker != isBreaker;
}

/// Clipped left signature color plate with subtle blueprint hatch ticks & corner chamfer.
class LeftColorPlatePainter extends CustomPainter {
  const LeftColorPlatePainter({
    required this.accentColor,
    required this.secondaryColor,
    required this.deepColor,
    required this.t,
    required this.scale,
  });

  final Color accentColor;
  final Color secondaryColor;
  final Color deepColor;
  final double t;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accentColor, deepColor],
        ).createShader(rect),
    );

    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1.0;
    for (double x = -size.height;
        x < size.width + size.height;
        x += 12 * scale) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height * 0.45, 0),
        tickPaint,
      );
    }

    final tri = Path()
      ..moveTo(0, size.height - 14 * scale)
      ..lineTo(14 * scale, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(tri, Paint()..color = secondaryColor);

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(size.width - 0.6, 0),
      Offset(size.width - 0.6, size.height),
      borderPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LeftColorPlatePainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.deepColor != deepColor;
}

/// Diagonal light sheen sweeping across the crisp white title bar.
class TitleSheenPainter extends CustomPainter {
  const TitleSheenPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = -size.height + (size.width + size.height * 2.5) * progress;
    const w = 26.0;
    final path = Path()
      ..moveTo(x, size.height)
      ..lineTo(x + size.height * 0.65, 0)
      ..lineTo(x + size.height * 0.65 + w, 0)
      ..lineTo(x + w, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = color.withValues(alpha: 0.22),
    );
  }

  @override
  bool shouldRepaint(covariant TitleSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Unified vector geometry backdrop behind the left break-out blessing emblem.
class UltimateEmblemVectorPainter extends CustomPainter {
  const UltimateEmblemVectorPainter({
    required this.kind,
    required this.accentColor,
    required this.secondaryColor,
    required this.detailColor,
    required this.t,
    required this.scale,
  });

  final UltimateVfxKind kind;
  final Color accentColor;
  final Color secondaryColor;
  final Color detailColor;
  final double t;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = math.min(size.width, size.height) * 0.42;

    switch (kind) {
      case UltimateVfxKind.crown:
        _paintCrown(canvas, center, baseR);
      case UltimateVfxKind.liberation:
        _paintLiberation(canvas, center, baseR);
      case UltimateVfxKind.goldCap:
        _paintGoldCap(canvas, center, baseR);
      case UltimateVfxKind.cluster:
        _paintCluster(canvas, center, baseR);
      case UltimateVfxKind.assimilation:
        _paintAssimilation(canvas, center, baseR);
      case UltimateVfxKind.tyrant:
        _paintTyrant(canvas, center, baseR);
      case UltimateVfxKind.elegy:
        _paintElegy(canvas, center, baseR);
      case UltimateVfxKind.knot:
        _paintKnot(canvas, center, baseR);
    }
  }

  /// 三位魔王: dual counter-rotating sovereign rings + 3-spike crown + shockwave.
  void _paintCrown(Canvas canvas, Offset center, double baseR) {
    final waveT = vfxInterval(t, 0.34, 0.68);
    if (waveT > 0.0 && waveT < 1.0) {
      final ease = Curves.easeOutCubic.transform(waveT);
      canvas.drawCircle(
        center,
        baseR * (0.85 + 0.72 * ease),
        Paint()
          ..color = secondaryColor.withValues(alpha: (1.0 - ease) * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (2.6 * (1.0 - ease * 0.5)) * scale,
      );
    }

    final rotOuter = t * math.pi * 0.9;
    final outerPaint = Paint()
      ..color = secondaryColor.withValues(alpha: 0.90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * scale;
    final outerRect = Rect.fromCircle(center: center, radius: baseR * 1.06);
    for (int i = 0; i < 3; i++) {
      canvas.drawArc(
        outerRect,
        rotOuter + i * (2 * math.pi / 3) - 0.42,
        0.84,
        false,
        outerPaint,
      );
    }

    final rotInner = -t * math.pi * 1.25;
    final innerPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1 * scale;
    final innerRect = Rect.fromCircle(center: center, radius: baseR * 0.90);
    for (int i = 0; i < 6; i++) {
      canvas.drawArc(
        innerRect,
        rotInner + i * (math.pi / 3),
        0.28,
        false,
        innerPaint,
      );
    }

    final crownRise = Curves.easeOutBack.transform(vfxInterval(t, 0.16, 0.36));
    if (crownRise > 0.01) {
      final topY = center.dy - baseR * 0.95 - 4.0 * scale * crownRise;
      final crownPath = Path()
        ..moveTo(center.dx - 16 * scale, topY + 6 * scale)
        ..lineTo(center.dx - 12 * scale, topY - 4 * scale * crownRise)
        ..lineTo(center.dx - 5 * scale, topY + 3 * scale)
        ..lineTo(center.dx, topY - 8 * scale * crownRise)
        ..lineTo(center.dx + 5 * scale, topY + 3 * scale)
        ..lineTo(center.dx + 12 * scale, topY - 4 * scale * crownRise)
        ..lineTo(center.dx + 16 * scale, topY + 6 * scale)
        ..close();
      canvas.drawPath(crownPath, Paint()..color = secondaryColor);
      canvas.drawPath(
        crownPath,
        Paint()
          ..color = EndfieldColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0 * scale,
      );
    }
  }

  /// 7的解放: 7-tick precision caliper ring unlatching & expanding + heptagonal pulse.
  void _paintLiberation(Canvas canvas, Offset center, double baseR) {
    final unlatch = Curves.easeOutBack.transform(vfxInterval(t, 0.26, 0.44));
    final ringR = baseR * (0.94 + 0.18 * unlatch);

    final pulseT = vfxInterval(t, 0.34, 0.68);
    if (pulseT > 0.0 && pulseT < 1.0) {
      final ease = Curves.easeOutCubic.transform(pulseT);
      final r = baseR * (0.90 + 0.68 * ease);
      final poly = Path();
      for (int i = 0; i < 7; i++) {
        final a = -math.pi / 2 + i * (2 * math.pi / 7) + ease * 0.35;
        final pt = Offset(
          center.dx + math.cos(a) * r,
          center.dy + math.sin(a) * r,
        );
        if (i == 0) {
          poly.moveTo(pt.dx, pt.dy);
        } else {
          poly.lineTo(pt.dx, pt.dy);
        }
      }
      poly.close();
      canvas.drawPath(
        poly,
        Paint()
          ..color = secondaryColor.withValues(alpha: (1.0 - ease) * 0.90)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * scale,
      );
    }

    final splitOffset = 5.0 * scale * unlatch;
    final bracketPaint = Paint()
      ..color = secondaryColor.withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * scale;
    canvas.drawArc(
      Rect.fromCircle(center: center.translate(-splitOffset, 0), radius: ringR),
      math.pi * 0.62,
      math.pi * 0.76,
      false,
      bracketPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center.translate(splitOffset, 0), radius: ringR),
      -math.pi * 0.38,
      math.pi * 0.76,
      false,
      bracketPaint,
    );

    final tickRot = t * math.pi * 0.75;
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 1.5 * scale;
    for (int i = 0; i < 7; i++) {
      final a = tickRot + i * (2 * math.pi / 7);
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * (ringR - 3.0 * scale),
          center.dy + math.sin(a) * (ringR - 3.0 * scale),
        ),
        Offset(
          center.dx + math.cos(a) * (ringR + 4.0 * scale),
          center.dy + math.sin(a) * (ringR + 4.0 * scale),
        ),
        tickPaint,
      );
    }

    final flash = vfxBellCurve(vfxInterval(t, 0.28, 0.52));
    if (flash > 0.01) {
      final d = ringR * 1.18;
      canvas.drawLine(
        Offset(center.dx - d * 0.7, center.dy + d * 0.7),
        Offset(center.dx + d * 0.7, center.dy - d * 0.7),
        Paint()
          ..color = secondaryColor.withValues(alpha: 0.72 * flash)
          ..strokeWidth = 1.6 * scale,
      );
    }
  }

  /// 末位之金: 15-segment circular capacity gauge where slots 1..14 race clockwise
  /// and slot #15 (top-dead-center) locks into gleaming gold with a 4-point star flare.
  void _paintGoldCap(Canvas canvas, Offset center, double baseR) {
    const count = 15;
    final ringR = baseR * 1.07;
    final ringRect = Rect.fromCircle(center: center, radius: ringR);
    final fill14 = vfxInterval(t, 0.06, 0.30);
    final litCount = (fill14 * 14.0).floor().clamp(0, 14);
    final finalSlotT = Curves.easeOutBack.transform(vfxInterval(t, 0.33, 0.48));
    final slotStep = 2 * math.pi / count;
    const gap = 0.085;

    // Start just after top-dead-center so the 15th slot (index 14) lands squarely at 12 o'clock!
    final startBase = -math.pi / 2 + slotStep * 0.5;
    for (int i = 0; i < count; i++) {
      final segStart = startBase + i * slotStep + gap / 2;
      final sweep = slotStep - gap;
      final isFinal = i == count - 1;

      if (isFinal) {
        final active = finalSlotT > 0.02;
        final r = active ? ringR + 2.5 * scale * finalSlotT : ringR;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          segStart,
          sweep,
          false,
          Paint()
            ..color = active
                ? secondaryColor
                : Colors.white.withValues(alpha: 0.20)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (active ? 4.4 : 2.2) * scale,
        );
      } else {
        final isLit = i < litCount;
        canvas.drawArc(
          ringRect,
          segStart,
          sweep,
          false,
          Paint()
            ..color = isLit
                ? Colors.white.withValues(alpha: 0.90)
                : Colors.white.withValues(alpha: 0.20)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (isLit ? 2.6 : 1.8) * scale,
        );
      }
    }

    // Expanding gold shockwave ring on 15th slot lock
    final waveT = vfxInterval(t, 0.34, 0.68);
    if (waveT > 0.0 && waveT < 1.0) {
      final ease = Curves.easeOutCubic.transform(waveT);
      canvas.drawCircle(
        center,
        ringR * (0.95 + 0.55 * ease),
        Paint()
          ..color = secondaryColor.withValues(alpha: (1.0 - ease) * 0.88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (2.4 * (1.0 - ease * 0.4)) * scale,
      );
    }

    // Crisp 4-point star glint perched directly on the 15th slot at 12 o'clock
    if (finalSlotT > 0.02) {
      final glintCenter = Offset(center.dx, center.dy - ringR - 2.5 * scale);
      final arm = 8.5 * scale * finalSlotT;
      final thin = 2.1 * scale * finalSlotT;
      final star = Path()
        ..moveTo(glintCenter.dx, glintCenter.dy - arm)
        ..lineTo(glintCenter.dx + thin, glintCenter.dy - thin)
        ..lineTo(glintCenter.dx + arm, glintCenter.dy)
        ..lineTo(glintCenter.dx + thin, glintCenter.dy + thin)
        ..lineTo(glintCenter.dx, glintCenter.dy + arm)
        ..lineTo(glintCenter.dx - thin, glintCenter.dy + thin)
        ..lineTo(glintCenter.dx - arm, glintCenter.dy)
        ..lineTo(glintCenter.dx - thin, glintCenter.dy - thin)
        ..close();
      canvas.drawPath(star, Paint()..color = secondaryColor);
      canvas.drawPath(
        star,
        Paint()
          ..color = EndfieldColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9 * scale,
      );
    }
  }

  /// “集群”: 4 symmetrical coastal-cyan brackets converge inward to lock onto the emblem
  /// and emit a crisp diamond pulse wave.
  void _paintCluster(Canvas canvas, Offset center, double baseR) {
    final lockEase = Curves.easeOutCubic.transform(vfxInterval(t, 0.06, 0.34));
    final offsetR = baseR * (1.42 - 0.38 * lockEase);

    // Diamond shockwave on lock-in
    final waveT = vfxInterval(t, 0.32, 0.66);
    if (waveT > 0.0 && waveT < 1.0) {
      final ease = Curves.easeOutCubic.transform(waveT);
      final d = baseR * (0.95 + 0.65 * ease);
      final diamond = Path()
        ..moveTo(center.dx, center.dy - d)
        ..lineTo(center.dx + d, center.dy)
        ..lineTo(center.dx, center.dy + d)
        ..lineTo(center.dx - d, center.dy)
        ..close();
      canvas.drawPath(
        diamond,
        Paint()
          ..color = secondaryColor.withValues(alpha: (1.0 - ease) * 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * scale,
      );
    }

    // Four inward-pointing corner chevrons
    final chevronPaint = Paint()
      ..color = secondaryColor.withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * scale
      ..strokeCap = StrokeCap.square;
    final wing = 8.5 * scale;
    for (int i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * (math.pi / 2);
      final corner = Offset(
        center.dx + math.cos(a) * offsetR,
        center.dy + math.sin(a) * offsetR,
      );
      final p1 = Offset(
        corner.dx + math.cos(a + math.pi * 0.72) * wing,
        corner.dy + math.sin(a + math.pi * 0.72) * wing,
      );
      final p2 = Offset(
        corner.dx + math.cos(a - math.pi * 0.72) * wing,
        corner.dy + math.sin(a - math.pi * 0.72) * wing,
      );
      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(p2.dx, p2.dy);
      canvas.drawPath(path, chevronPaint);

      // Suit-tinted precision node dot at each converging bracket tip
      canvas.drawCircle(
        corner,
        2.3 * scale,
        Paint()..color = detailColor,
      );
    }

    // Subtle crisp inner lock square
    final sqHalf = baseR * 0.96;
    canvas.drawRect(
      Rect.fromCenter(center: center, width: sqHalf * 2, height: sqHalf * 2),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35 * lockEase)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 * scale,
    );
  }

  /// “同化”: outward-sweeping radar contour ring converts 4 outer suit nodes
  /// into unified coastal-cyan / resolved suit harmony.
  void _paintAssimilation(Canvas canvas, Offset center, double baseR) {
    final sweepT = Curves.easeOutCubic.transform(vfxInterval(t, 0.12, 0.56));
    final outerR = baseR * 1.10;

    // Static outer blueprint radar circle + crosshairs
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1 * scale,
    );

    // Expanding assimilation wave ring
    if (sweepT > 0.0 && sweepT < 1.0) {
      final waveR = baseR * (0.45 + 1.05 * sweepT);
      canvas.drawCircle(
        center,
        waveR,
        Paint()
          ..color = secondaryColor.withValues(alpha: (1.0 - sweepT * 0.75) * 0.95)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * scale,
      );
      // Secondary trailing harmonic contour
      if (sweepT > 0.15) {
        final trailR = baseR * (0.45 + 1.05 * (sweepT - 0.15));
        canvas.drawCircle(
          center,
          trailR,
          Paint()
            ..color = Colors.white.withValues(alpha: (1.0 - sweepT) * 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1 * scale,
        );
      }
    }

    // 4 outer quadrant nodes that "assimilate" as the radar wave crosses outerR
    final converted = sweepT >= 0.58;
    final nodeGlow = Curves.easeOut.transform(vfxInterval(t, 0.34, 0.52));
    for (int i = 0; i < 4; i++) {
      final a = -math.pi / 2 + i * (math.pi / 2);
      final pt = Offset(
        center.dx + math.cos(a) * outerR,
        center.dy + math.sin(a) * outerR,
      );
      final r = (converted ? 4.4 : 3.2) * scale;
      final fill = Color.lerp(
        const Color(0xFF6B7785),
        i.isEven ? secondaryColor : detailColor,
        nodeGlow,
      )!;
      canvas.drawCircle(pt, r, Paint()..color = fill);
      canvas.drawCircle(
        pt,
        r,
        Paint()
          ..color = EndfieldColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0 * scale,
      );
    }
  }

  /// 暴君: heavy upper & lower black-gold hydraulic ceiling gates force outward,
  /// shattering the dashed vermilion bust-limit ring (+10 limit ceiling break).
  void _paintTyrant(Canvas canvas, Offset center, double baseR) {
    final pushT = Curves.easeOutBack.transform(vfxInterval(t, 0.16, 0.40));
    final shatterFade = 1.0 - Curves.easeOut.transform(vfxInterval(t, 0.24, 0.52));

    // Shattering vermilion bust warning dashed ring
    if (shatterFade > 0.02) {
      final warnR = baseR * (0.98 + 0.30 * (1.0 - shatterFade));
      final warnPaint = Paint()
        ..color = EndfieldColors.magenta.withValues(alpha: 0.85 * shatterFade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * scale;
      final warnRect = Rect.fromCircle(center: center, radius: warnR);
      for (int i = 0; i < 8; i++) {
        canvas.drawArc(warnRect, i * (math.pi / 4) + 0.1, 0.48, false, warnPaint);
      }
    }

    // Upper & lower hydraulic ceiling bars pushing outward
    final halfW = baseR * 0.96;
    final gateY = baseR * (0.80 + 0.28 * pushT);
    final barH = 5.0 * scale;
    final barPaint = Paint()..color = secondaryColor;
    final inkStroke = Paint()
      ..color = EndfieldColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1 * scale;

    for (final dir in const [-1.0, 1.0]) {
      final y = center.dy + dir * gateY;
      final rect = Rect.fromCenter(
        center: Offset(center.dx, y),
        width: halfW * 2,
        height: barH,
      );
      canvas.drawRect(rect, barPaint);
      canvas.drawRect(rect, inkStroke);

      // Outward chevron thrust wedge on top/bottom center
      final tipY = y + dir * (7.5 * scale * pushT);
      final wedge = Path()
        ..moveTo(center.dx - 8 * scale, y)
        ..lineTo(center.dx, tipY)
        ..lineTo(center.dx + 8 * scale, y)
        ..close();
      canvas.drawPath(wedge, barPaint);
      canvas.drawPath(wedge, inkStroke);
    }

    // Side vertical hydraulic guide rails
    final railPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.3 * scale;
    for (final sx in const [-1.0, 1.0]) {
      final x = center.dx + sx * halfW;
      canvas.drawLine(
        Offset(x, center.dy - gateY),
        Offset(x, center.dy + gateY),
        railPaint,
      );
    }
  }

  /// 7的挽歌: spiked vermilion overload ECG wave flattens instantaneously into
  /// a locked emerald/yellow stability baseline inside a 7-tick precision reticle.
  void _paintElegy(Canvas canvas, Offset center, double baseR) {
    final flattenT = Curves.easeOutCubic.transform(vfxInterval(t, 0.22, 0.42));
    final ringR = baseR * 1.04;

    // Expanding stability wave at lock moment
    final waveT = vfxInterval(t, 0.26, 0.62);
    if (waveT > 0.0 && waveT < 1.0) {
      final ease = Curves.easeOutCubic.transform(waveT);
      canvas.drawCircle(
        center,
        ringR * (0.90 + 0.52 * ease),
        Paint()
          ..color = secondaryColor.withValues(alpha: (1.0 - ease) * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * scale,
      );
    }

    // Outer 7-tick precision stability ring
    canvas.drawCircle(
      center,
      ringR,
      Paint()
        ..color = Color.lerp(
          EndfieldColors.magenta,
          secondaryColor,
          flattenT,
        )!.withValues(alpha: 0.88)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * scale,
    );
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 1.5 * scale;
    for (int i = 0; i < 7; i++) {
      final a = -math.pi / 2 + i * (2 * math.pi / 7);
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * (ringR - 3 * scale),
          center.dy + math.sin(a) * (ringR - 3 * scale),
        ),
        Offset(
          center.dx + math.cos(a) * (ringR + 3.5 * scale),
          center.dy + math.sin(a) * (ringR + 3.5 * scale),
        ),
        tickPaint,
      );
    }

    // Top & bottom ECG wave flattening from spiked vermilion to locked signal yellow
    final amp = (1.0 - flattenT) * 7.5 * scale;
    final waveColor = Color.lerp(
      EndfieldColors.magenta,
      secondaryColor,
      flattenT,
    )!;
    final ecgPaint = Paint()
      ..color = waveColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter;

    for (final dir in const [-1.0, 1.0]) {
      final baseY = center.dy + dir * (ringR + 4.5 * scale);
      final w = baseR * 0.88;
      final path = Path()
        ..moveTo(center.dx - w, baseY)
        ..lineTo(center.dx - w * 0.45, baseY)
        ..lineTo(center.dx - w * 0.22, baseY - dir * amp)
        ..lineTo(center.dx, baseY + dir * amp * 1.15)
        ..lineTo(center.dx + w * 0.22, baseY - dir * amp * 0.85)
        ..lineTo(center.dx + w * 0.45, baseY)
        ..lineTo(center.dx + w, baseY);
      canvas.drawPath(path, ecgPaint);
    }
  }

  /// 命结: interlocking Signal Yellow + Coastal Cyan precision U-turn arcs fold
  /// an overflowing vermilion spike 180° back into the center core.
  void _paintKnot(Canvas canvas, Offset center, double baseR) {
    final foldT = Curves.easeOutBack.transform(vfxInterval(t, 0.14, 0.44));
    final ringR = baseR * 1.05;
    final rot = foldT * math.pi * 0.65;

    // Expanding rebound pulse ring
    final waveT = vfxInterval(t, 0.28, 0.64);
    if (waveT > 0.0 && waveT < 1.0) {
      final ease = Curves.easeOutCubic.transform(waveT);
      canvas.drawCircle(
        center,
        ringR * (1.28 - 0.36 * ease),
        Paint()
          ..color = detailColor.withValues(alpha: (1.0 - ease) * 0.88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * scale,
      );
    }

    final arcRect = Rect.fromCircle(center: center, radius: ringR);
    final sweep = math.pi * 0.72 * foldT.clamp(0.15, 1.0);
    // Two opposing reversal arcs (Yellow & Coastal Cyan)
    final arcs = [
      (rot - math.pi * 0.15, secondaryColor),
      (rot + math.pi * 0.85, detailColor),
    ];
    for (final (startA, col) in arcs) {
      canvas.drawArc(
        arcRect,
        startA,
        sweep,
        false,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6 * scale
          ..strokeCap = StrokeCap.butt,
      );

      // Crisp triangular arrowhead at the leading end of each reversal arc
      final endA = startA + sweep;
      final tip = Offset(
        center.dx + math.cos(endA) * ringR,
        center.dy + math.sin(endA) * ringR,
      );
      final tangent = endA + math.pi / 2;
      final head = Path()
        ..moveTo(
          tip.dx + math.cos(tangent) * 6.5 * scale,
          tip.dy + math.sin(tangent) * 6.5 * scale,
        )
        ..lineTo(
          tip.dx + math.cos(tangent + 2.35) * 6.0 * scale,
          tip.dy + math.sin(tangent + 2.35) * 6.0 * scale,
        )
        ..lineTo(
          tip.dx + math.cos(tangent - 2.35) * 6.0 * scale,
          tip.dy + math.sin(tangent - 2.35) * 6.0 * scale,
        )
        ..close();
      canvas.drawPath(head, Paint()..color = col);
    }

    // Inner subtle dashed white reference ring
    final innerRect = Rect.fromCircle(center: center, radius: baseR * 0.90);
    final innerPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 * scale;
    for (int i = 0; i < 6; i++) {
      canvas.drawArc(innerRect, -rot + i * (math.pi / 3), 0.30, false, innerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant UltimateEmblemVectorPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.kind != kind ||
      oldDelegate.scale != scale ||
      oldDelegate.detailColor != detailColor;
}
