import 'package:material_ui/material_ui.dart';

import '../../engine/config/game_balance_config.dart';
import '../../state/animation_timings.dart';
import '../theme/endfield_theme.dart';
import 'wushu_icon.dart';

/// YHMX industrial centered banner displayed at the start of every round across
/// all match formats (`MatchFormat.survival` and `MatchFormat.points`).
///
/// Mounted in `MatchScreen`'s outer `Stack` with zero coupling to
/// `TabletopBoard` geometry. Driven by
/// [MatchAnimationTimings.roundStartBannerAnimDuration]; tapping the banner
/// dismisses it immediately and invokes [onTapDismiss].
class RoundStartBanner extends StatefulWidget {
  const RoundStartBanner({
    super.key,
    required this.roundNumber,
    required this.config,
    this.animationSpeed = AnimationSpeed.normal,
    this.scale = 1.0,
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

  /// Optional reserved badge slot for future roguelike round mutators.
  final String? mutatorBadge;

  /// Optional reserved subtitle note slot for future roguelike round mutators.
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
        (widget.mutatorBadge != null && widget.mutatorBadge!.isNotEmpty) ||
        (widget.mutatorNote != null && widget.mutatorNote!.isNotEmpty);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = (widget.pinnedProgress ?? _controller.value).clamp(0.0, 1.0);
        final double opacity;
        final double slideY;
        final double animScale;

        if (t < 0.16) {
          final u = Curves.easeOutCubic.transform(t / 0.16);
          opacity = u;
          slideY = (1.0 - u) * 10.0 * s;
          animScale = 0.94 + 0.06 * u;
        } else if (t > 0.82) {
          final u = Curves.easeInCubic.transform((t - 0.82) / 0.18);
          opacity = (1.0 - u).clamp(0.0, 1.0);
          slideY = -6.0 * s * u;
          animScale = 1.0 - 0.02 * u;
        } else {
          opacity = 1.0;
          slideY = 0.0;
          animScale = 1.0;
        }

        final remainingFrac = (1.0 - t).clamp(0.0, 1.0);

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
                    minWidth: 268 * s,
                    maxWidth: (isFinalDouble ? 420 : 376) * s,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isFinalDouble
                          ? EndfieldColors.yellow
                          : EndfieldColors.dialDark,
                      border: Border.all(
                        color: isFinalDouble
                            ? EndfieldColors.ink
                            : (isPoints
                                  ? EndfieldColors.yellow
                                  : EndfieldColors.magenta),
                        width: isFinalDouble ? 2.2 : 1.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.36),
                          blurRadius: 18 * s,
                          offset: Offset(0, 6 * s),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Top industrial telemetry header bar
                        Container(
                          color: isFinalDouble
                              ? EndfieldColors.ink
                              : EndfieldColors.dialSurface,
                          padding: EdgeInsets.symmetric(
                            horizontal: 12 * s,
                            vertical: 5 * s,
                          ),
                          child: Row(
                            children: [
                              YhDiagonalStripes(
                                width: (isFinalDouble ? 24 : 18) * s,
                                height: 9 * s,
                                color: isFinalDouble
                                    ? EndfieldColors.yellow
                                    : (isPoints
                                          ? EndfieldColors.cyan
                                          : EndfieldColors.magenta),
                              ),
                              SizedBox(width: 8 * s),
                              Expanded(
                                child: Text(
                                  headerCode,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9.5 * s,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                    color: isFinalDouble
                                        ? EndfieldColors.yellow
                                        : EndfieldColors.dialMuted,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8 * s),
                              Text(
                                '点击跳过',
                                style: TextStyle(
                                  fontSize: 8.5 * s,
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
                            16 * s,
                            10 * s,
                            16 * s,
                            11 * s,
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
                                      width: 22 * s,
                                      height: 14 * s,
                                      color: EndfieldColors.ink,
                                    ),
                                    SizedBox(width: 10 * s),
                                  ],
                                  Flexible(
                                    child: Text(
                                      titleText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 22 * s,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                        color: isFinalDouble
                                            ? EndfieldColors.ink
                                            : Colors.white,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                  if (isFinalDouble) ...[
                                    SizedBox(width: 10 * s),
                                    YhDiagonalStripes(
                                      width: 22 * s,
                                      height: 14 * s,
                                      color: EndfieldColors.ink,
                                    ),
                                  ],
                                ],
                              ),
                              SizedBox(height: 6 * s),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6 * s,
                                runSpacing: 4 * s,
                                children: [
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 8 * s,
                                      vertical: 3 * s,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isFinalDouble
                                          ? EndfieldColors.ink
                                          : Colors.white.withValues(
                                              alpha: 0.08,
                                            ),
                                      border: Border.all(
                                        color: isFinalDouble
                                            ? EndfieldColors.ink
                                            : (isPoints
                                                  ? EndfieldColors.yellow
                                                        .withValues(alpha: 0.72)
                                                  : EndfieldColors.magenta),
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isPoints) ...[
                                          CarrotPointIcon(
                                            size: 12 * s,
                                            color: isFinalDouble
                                                ? EndfieldColors.yellow
                                                : null,
                                          ),
                                          SizedBox(width: 5 * s),
                                        ] else ...[
                                          Icon(
                                            Icons.warning_amber_rounded,
                                            size: 12 * s,
                                            color: EndfieldColors.magenta,
                                          ),
                                          SizedBox(width: 4 * s),
                                        ],
                                        Text(
                                          subtitleText,
                                          style: TextStyle(
                                            fontSize: 11.5 * s,
                                            fontWeight: FontWeight.w900,
                                            color: isFinalDouble
                                                ? EndfieldColors.yellow
                                                : Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (auxiliaryPointsBadge != null)
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 7 * s,
                                        vertical: 3 * s,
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
                                          fontSize: 10.5 * s,
                                          fontWeight: FontWeight.w900,
                                          color: EndfieldColors.ink,
                                        ),
                                      ),
                                    ),
                                ],
                              ),

                              // Reserved optional slot for future roguelike round mutators
                              if (hasMutator) ...[
                                SizedBox(height: 6 * s),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8 * s,
                                    vertical: 3 * s,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isFinalDouble
                                        ? EndfieldColors.ink.withValues(
                                            alpha: 0.12,
                                          )
                                        : EndfieldColors.dialSurface,
                                    border: Border.all(
                                      color: isFinalDouble
                                          ? EndfieldColors.ink
                                          : EndfieldColors.cyan,
                                      width: 0.9,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (widget.mutatorBadge != null &&
                                          widget.mutatorBadge!.isNotEmpty) ...[
                                        Text(
                                          widget.mutatorBadge!,
                                          style: TextStyle(
                                            fontSize: 9.5 * s,
                                            fontWeight: FontWeight.w900,
                                            color: isFinalDouble
                                                ? EndfieldColors.ink
                                                : EndfieldColors.cyan,
                                          ),
                                        ),
                                        if (widget.mutatorNote != null &&
                                            widget.mutatorNote!.isNotEmpty)
                                          SizedBox(width: 6 * s),
                                      ],
                                      if (widget.mutatorNote != null &&
                                          widget.mutatorNote!.isNotEmpty)
                                        Flexible(
                                          child: Text(
                                            widget.mutatorNote!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 9.5 * s,
                                              fontWeight: FontWeight.w700,
                                              color: isFinalDouble
                                                  ? EndfieldColors.ink
                                                  : Colors.white,
                                            ),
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
                        SizedBox(
                          height: 3 * s,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: remainingFrac,
                              child: ColoredBox(
                                color: isFinalDouble
                                    ? EndfieldColors.ink
                                    : (isPoints
                                          ? EndfieldColors.yellow
                                          : EndfieldColors.magenta),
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
  }
}
