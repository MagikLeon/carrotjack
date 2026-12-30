import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/config/game_balance_config.dart';
import '../../engine/models/round_modifier_model.dart';
import '../../state/animation_timings.dart';
import '../theme/endfield_theme.dart';
import 'wushu_icon.dart';

/// YHMX industrial centered banner displayed at the start of every round across
/// all match formats (`MatchFormat.survival` and `MatchFormat.points`).
///
/// Mounted inside the left tabletop `Stack` alongside `UltimateVfxOverlay` so
/// it stays strictly concentric with the central dial and bounded inside the
/// tabletop frame. Driven by
/// [MatchAnimationTimings.roundStartBannerAnimDuration]; tapping the banner
/// dismisses it immediately and invokes [onTapDismiss].
class RoundStartBanner extends StatefulWidget {
  const RoundStartBanner({
    super.key,
    required this.roundNumber,
    required this.config,
    this.animationSpeed = AnimationSpeed.normal,
    this.scale = 1.0,
    this.mutatorId,
    this.mutatorBadge,
    this.mutatorNote,
    this.pinnedProgress,
    this.onTapDismiss,
    this.onCompleted,
  });

  final int roundNumber;
  final GameBalanceConfig config;
  final AnimationSpeed animationSpeed;
  final double scale;

  /// Optional active round modifier ID for rendering its dedicated icon.
  final RoundModifierId? mutatorId;

  /// Optional badge slot for active round mutators (e.g. `异变 · 火种空投`).
  final String? mutatorBadge;

  /// Optional subtitle note slot for active round mutators.
  final String? mutatorNote;

  /// Optional frozen animation progress (`0.0..1.0`) for deterministic tests
  /// and screenshot capture.
  final double? pinnedProgress;

  /// Invoked immediately when the user taps the banner to skip.
  final VoidCallback? onTapDismiss;

  /// Invoked once when the non-pinned animation completes naturally.
  final VoidCallback? onCompleted;

  @override
  State<RoundStartBanner> createState() => _RoundStartBannerState();
}

class _RoundStartBannerState extends State<RoundStartBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.roundStartBannerAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          // Single-direction replay guard (docs/gotchas.md #18): only react to completed.
          if (status == AnimationStatus.completed &&
              widget.pinnedProgress == null &&
              mounted) {
            widget.onCompleted?.call();
          }
        });
    if (widget.pinnedProgress == null) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant RoundStartBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animationSpeed != oldWidget.animationSpeed) {
      _controller.duration = MatchAnimationTimings.roundStartBannerAnimDuration(
        widget.animationSpeed,
      );
    }
    if (widget.pinnedProgress != null) {
      _controller.stop();
    } else if (widget.roundNumber != oldWidget.roundNumber ||
        oldWidget.pinnedProgress != null) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    _controller.stop();
    widget.onTapDismiss?.call();
  }

  String _formatRankPointsText(int multiplier) {
    final pts = widget.config.pointsByRank;
    return [
      for (final base in pts)
        (base * multiplier) > 0 ? '+${base * multiplier}' : '0',
    ].join(' / ');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final config = widget.config;
    final isPoints = config.isPointsFormat;
    final isFinalDouble = config.isFinalDoubleRound(widget.roundNumber);
    final roundDmg = config.damageForRound(widget.roundNumber);

    final String headerCode;
    final String titleText;
    final String subtitleText;
    final String? auxiliaryPointsBadge;

    if (!isPoints) {
      headerCode = 'ROUND START // 生存淘汰';
      titleText = '第 ${widget.roundNumber} 轮';
      subtitleText = '本轮失败惩罚 -$roundDmg';
      auxiliaryPointsBadge = null;
    } else if (!isFinalDouble) {
      headerCode = 'POINTS RACE // 萝卜积分赛';
      titleText =
          '第 ${widget.roundNumber} / ${config.pointsMatchTotalRounds} 轮';
      subtitleText = '名次积分 ${_formatRankPointsText(1)}';
      auxiliaryPointsBadge = null;
    } else {
      headerCode = 'FINAL SPRINT // 决胜双倍';
      titleText =
          '第 ${widget.roundNumber} / ${config.pointsMatchTotalRounds} 轮';
      subtitleText = '决胜轮 · 名次积分 ×2';
      auxiliaryPointsBadge = _formatRankPointsText(
        config.pointsMultiplierForRound(widget.roundNumber),
      );
    }

    final hasMutator =
        widget.mutatorId != null ||
        (widget.mutatorBadge != null && widget.mutatorBadge!.isNotEmpty) ||
        (widget.mutatorNote != null && widget.mutatorNote!.isNotEmpty);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = (widget.pinnedProgress ?? _controller.value).clamp(0.0, 1.0);
        if (t >= 1.0 && widget.pinnedProgress == null) {
          return const SizedBox.shrink();
        }

        final double opacity;
        final double slideY;
        final double animScale;

        if (t < 0.16) {
          final u = Curves.easeOutCubic.transform(t / 0.16);
          opacity = u;
          slideY = (1.0 - u) * 8.0 * s;
          animScale = 0.95 + 0.05 * u;
        } else if (t > 0.82) {
          final u = Curves.easeInCubic.transform((t - 0.82) / 0.18);
          opacity = (1.0 - u).clamp(0.0, 1.0);
          slideY = -5.0 * s * u;
          animScale = 1.0 - 0.02 * u;
        } else {
          opacity = 1.0;
          slideY = 0.0;
          animScale = 1.0;
        }

        final remainingFrac = (1.0 - t).clamp(0.0, 1.0);
        final cutSize = (isFinalDouble ? 12.0 : 11.0) * s;

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxAvailW = constraints.maxWidth.isFinite
                ? math.max(180.0, constraints.maxWidth - 24.0 * s)
                : (isFinalDouble ? 344.0 : 304.0) * s;
            final targetMaxW = (isFinalDouble ? 344.0 : 304.0) * s;
            final targetMinW = (isFinalDouble ? 236.0 : 216.0) * s;
            final maxWidth = math.min(targetMaxW, maxAvailW);
            final minWidth = math.min(targetMinW, maxWidth);

            return Opacity(
              opacity: opacity,
              child: Transform.translate(
                offset: Offset(0, slideY),
                child: Transform.scale(
                  scale: animScale,
                  child: GestureDetector(
                    key: const ValueKey('round_start_banner_tap'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _handleTap,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: minWidth,
                        maxWidth: maxWidth,
                      ),
                      child: _BannerCutShell(
                        key: ValueKey(
                          isFinalDouble
                              ? 'round_start_banner_shell_final'
                              : 'round_start_banner_shell_regular',
                        ),
                        cut: cutSize,
                        fillColor: isFinalDouble
                            ? EndfieldColors.yellow
                            : EndfieldColors.bgPanel,
                        borderColor: EndfieldColors.ink,
                        borderWidth: isFinalDouble ? 2.0 : 1.5,
                        shadowColor: Colors.black.withValues(
                          alpha: isFinalDouble ? 0.34 : 0.24,
                        ),
                        shadowElevation: (isFinalDouble ? 12.0 : 9.0) * s,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Top dark-ink industrial telemetry header strip
                            Container(
                              color: isFinalDouble
                                  ? EndfieldColors.ink
                                  : EndfieldColors.dialDark,
                              padding: EdgeInsets.symmetric(
                                horizontal: 10 * s,
                                vertical: (isFinalDouble ? 4.0 : 3.5) * s,
                              ),
                              child: Row(
                                children: [
                                  YhDiagonalStripes(
                                    width: (isFinalDouble ? 22 : 16) * s,
                                    height: 8 * s,
                                    color: isFinalDouble
                                        ? EndfieldColors.yellow
                                        : (isPoints
                                              ? EndfieldColors.yellow
                                              : EndfieldColors.magenta),
                                  ),
                                  SizedBox(width: 7 * s),
                                  Expanded(
                                    child: Text(
                                      headerCode,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.0 * s,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.7,
                                        color: isFinalDouble
                                            ? EndfieldColors.yellow
                                            : EndfieldColors.dialInk,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 6 * s),
                                  Text(
                                    '点击跳过',
                                    style: TextStyle(
                                      fontSize: 8.0 * s,
                                      fontWeight: FontWeight.w700,
                                      color: EndfieldColors.dialMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Main round headline + rule subtitle
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                12 * s,
                                (isFinalDouble ? 7.5 : 8.0) * s,
                                12 * s,
                                (isFinalDouble ? 8.0 : 8.5) * s,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (isFinalDouble) ...[
                                        YhDiagonalStripes(
                                          width: 18 * s,
                                          height: 12 * s,
                                          color: EndfieldColors.ink,
                                        ),
                                        SizedBox(width: 8 * s),
                                      ],
                                      Flexible(
                                        child: Text(
                                          titleText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize:
                                                (isFinalDouble ? 19.5 : 19.0) *
                                                s,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.5,
                                            color: EndfieldColors.ink,
                                            height: 1.08,
                                          ),
                                        ),
                                      ),
                                      if (isFinalDouble) ...[
                                        SizedBox(width: 8 * s),
                                        YhDiagonalStripes(
                                          width: 18 * s,
                                          height: 12 * s,
                                          color: EndfieldColors.ink,
                                        ),
                                      ],
                                    ],
                                  ),
                                  SizedBox(height: 5.5 * s),
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 5 * s,
                                    runSpacing: 4 * s,
                                    children: [
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 7.5 * s,
                                          vertical: 2.5 * s,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isFinalDouble
                                              ? EndfieldColors.ink
                                              : EndfieldColors.bgCanvas,
                                          border: Border.all(
                                            color: isFinalDouble
                                                ? EndfieldColors.ink
                                                : (isPoints
                                                      ? EndfieldColors
                                                            .borderBright
                                                      : EndfieldColors.magenta),
                                            width: 1.0,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (isPoints) ...[
                                              CarrotPointIcon(
                                                size: 11 * s,
                                                color: isFinalDouble
                                                    ? EndfieldColors.yellow
                                                    : null,
                                              ),
                                              SizedBox(width: 4 * s),
                                            ] else ...[
                                              Icon(
                                                Icons.warning_amber_rounded,
                                                size: 11.5 * s,
                                                color: EndfieldColors.magenta,
                                              ),
                                              SizedBox(width: 3.5 * s),
                                            ],
                                            Text(
                                              subtitleText,
                                              style: TextStyle(
                                                fontSize: 10.5 * s,
                                                fontWeight: FontWeight.w900,
                                                color: isFinalDouble
                                                    ? EndfieldColors.yellow
                                                    : EndfieldColors.ink,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (auxiliaryPointsBadge != null)
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 6.5 * s,
                                            vertical: 2.5 * s,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            border: Border.all(
                                              color: EndfieldColors.ink,
                                              width: 1.1,
                                            ),
                                          ),
                                          child: Text(
                                            auxiliaryPointsBadge,
                                            style: TextStyle(
                                              fontSize: 10.0 * s,
                                              fontWeight: FontWeight.w900,
                                              color: EndfieldColors.ink,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),

                                  // Active round modifier ("牌局异变") badge & summary strip
                                  if (hasMutator) ...[
                                    SizedBox(height: 5.5 * s),
                                    Container(
                                      key: const ValueKey(
                                        'round_start_banner_mutator',
                                      ),
                                      width: double.infinity,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 7.5 * s,
                                        vertical: 4.5 * s,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isFinalDouble
                                            ? EndfieldColors.ink.withValues(
                                                alpha: 0.10,
                                              )
                                            : EndfieldColors.bgSubtle,
                                        border: Border.all(
                                          color: isFinalDouble
                                              ? EndfieldColors.ink
                                              : EndfieldColors.cyanInk,
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          if (widget.mutatorId != null) ...[
                                            ModifierIconWidget(
                                              id: widget.mutatorId!,
                                              size: 22 * s,
                                              accentColor: isFinalDouble
                                                  ? EndfieldColors.ink
                                                  : EndfieldColors.cyanInk,
                                            ),
                                            SizedBox(width: 7 * s),
                                          ],
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (widget.mutatorBadge !=
                                                        null &&
                                                    widget
                                                        .mutatorBadge!
                                                        .isNotEmpty)
                                                  Container(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                          horizontal: 4.5 * s,
                                                          vertical: 1.0 * s,
                                                        ),
                                                    color: isFinalDouble
                                                        ? EndfieldColors.ink
                                                        : EndfieldColors
                                                              .cyanInk,
                                                    child: Text(
                                                      widget.mutatorBadge!,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 8.5 * s,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: isFinalDouble
                                                            ? EndfieldColors
                                                                  .yellow
                                                            : Colors.white,
                                                        height: 1.08,
                                                      ),
                                                    ),
                                                  ),
                                                if (widget.mutatorNote !=
                                                        null &&
                                                    widget
                                                        .mutatorNote!
                                                        .isNotEmpty) ...[
                                                  if (widget.mutatorBadge !=
                                                          null &&
                                                      widget
                                                          .mutatorBadge!
                                                          .isNotEmpty)
                                                    SizedBox(height: 2.5 * s),
                                                  Text(
                                                    widget.mutatorNote!,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 8.8 * s,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: EndfieldColors.ink,
                                                      height: 1.22,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // Bottom remaining-duration technical hairline bar
                            ColoredBox(
                              color: isFinalDouble
                                  ? EndfieldColors.ink.withValues(alpha: 0.14)
                                  : EndfieldColors.bgSubtle,
                              child: SizedBox(
                                height: (isFinalDouble ? 3.0 : 2.5) * s,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: remainingFrac,
                                    child: ColoredBox(
                                      color: isFinalDouble
                                          ? EndfieldColors.ink
                                          : (isPoints
                                                ? EndfieldColors.ink
                                                : EndfieldColors.magenta),
                                    ),
                                  ),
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
            );
          },
        );
      },
    );
  }
}

/// YHMX single bottom-right 45-degree chamfer shell with crisp border & shadow.
class _BannerCutShell extends StatelessWidget {
  const _BannerCutShell({
    super.key,
    required this.cut,
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
    required this.shadowColor,
    required this.shadowElevation,
    required this.child,
  });

  final double cut;
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final Color shadowColor;
  final double shadowElevation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BannerCutShadowPainter(
        cut: cut,
        fillColor: fillColor,
        shadowColor: shadowColor,
        shadowElevation: shadowElevation,
      ),
      foregroundPainter: _BannerCutBorderPainter(
        cut: cut,
        borderColor: borderColor,
        borderWidth: borderWidth,
      ),
      child: ClipPath(
        clipper: _BannerCutClipper(cut: cut),
        child: child,
      ),
    );
  }
}

Path _buildBannerCutPath(Size size, double cut) {
  final c = cut.clamp(0.0, size.shortestSide * 0.4);
  return Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - c)
    ..lineTo(size.width - c, size.height)
    ..lineTo(0, size.height)
    ..close();
}

class _BannerCutClipper extends CustomClipper<Path> {
  const _BannerCutClipper({required this.cut});
  final double cut;

  @override
  Path getClip(Size size) => _buildBannerCutPath(size, cut);

  @override
  bool shouldReclip(covariant _BannerCutClipper oldClipper) =>
      oldClipper.cut != cut;
}

class _BannerCutShadowPainter extends CustomPainter {
  const _BannerCutShadowPainter({
    required this.cut,
    required this.fillColor,
    required this.shadowColor,
    required this.shadowElevation,
  });

  final double cut;
  final Color fillColor;
  final Color shadowColor;
  final double shadowElevation;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildBannerCutPath(size, cut);
    canvas.drawShadow(path, shadowColor, shadowElevation, true);
    canvas.drawPath(path, Paint()..color = fillColor);
  }

  @override
  bool shouldRepaint(covariant _BannerCutShadowPainter oldDelegate) =>
      oldDelegate.cut != cut ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.shadowColor != shadowColor ||
      oldDelegate.shadowElevation != shadowElevation;
}

class _BannerCutBorderPainter extends CustomPainter {
  const _BannerCutBorderPainter({
    required this.cut,
    required this.borderColor,
    required this.borderWidth,
  });

  final double cut;
  final Color borderColor;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (borderWidth <= 0) return;
    final path = _buildBannerCutPath(size, cut);
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _BannerCutBorderPainter oldDelegate) =>
      oldDelegate.cut != cut ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.borderWidth != borderWidth;
}
