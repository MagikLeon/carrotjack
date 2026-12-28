import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../state/animation_timings.dart';
import '../theme/endfield_theme.dart';
import 'tabletop_board.dart';
import 'ultimate_vfx_painters.dart';
import 'wushu_icon.dart';

/// Independent YHMX-style horizontal breakout banner overlay for signature
/// archetype ultimate triggers (三位魔王 / 7的解放 / 末位之金 / “集群” / “同化”).
///
/// Decoupled from [TabletopBoard]: consumes only [event], optional [resolvedSuit],
/// and [animationSpeed], never mutates tabletop geometry, and uses [IgnorePointer]
/// so it never blocks controls or dialogs.
class UltimateVfxOverlay extends StatefulWidget {
  const UltimateVfxOverlay({
    super.key,
    required this.event,
    this.animationSpeed = AnimationSpeed.normal,
    this.resolvedSuit,
    this.pinnedProgress,
    this.onCompleted,
  });

  final TriggerEvent? event;
  final AnimationSpeed animationSpeed;

  /// Optional pure suit inferred for suit-archetype ultimates (“集群” / “同化”).
  /// When `null` (e.g. 100% multicolor hand/deck), renders in prism mode.
  final CardSuit? resolvedSuit;

  /// Optional frozen animation progress (`0.0..1.0`) for deterministic tests
  /// and screenshot capture.
  final double? pinnedProgress;

  /// Invoked when a non-pinned ultimate playback finishes naturally.
  final VoidCallback? onCompleted;

  static bool supportsEvent(TriggerEvent? event) =>
      MatchAnimationTimings.isUltimateEvent(event);

  /// Infers the dominant non-multicolor suit for “集群” (hand) or “同化” (deck)
  /// directly from client-visible player state without engine/protocol changes.
  static CardSuit? resolveSuitForEvent(
    TriggerEvent? event,
    List<PlayerState> players,
  ) {
    if (event == null) return null;
    if (event.blessingId != BlessingId.jiQun &&
        event.blessingId != BlessingId.tongHua) {
      return null;
    }
    PlayerState? actor;
    for (final p in players) {
      if (p.id == event.playerId) {
        actor = p;
        break;
      }
    }
    if (actor == null) return null;
    final sourceCards = event.blessingId == BlessingId.jiQun
        ? actor.hand
        : actor.permanentDeck;
    for (final c in sourceCards) {
      if (!c.isMulticolor) return c.suit;
    }
    return null;
  }

  /// Representative suit used when previewing suit ultimates in the Codex.
  static CardSuit? previewSuitFor(BlessingId blessingId) {
    return switch (blessingId) {
      BlessingId.jiQun => CardSuit.heart,
      BlessingId.tongHua => CardSuit.spade,
      _ => null,
    };
  }

  /// Builds a sample [TriggerEvent] for previewing an ultimate blessing in the Codex.
  static TriggerEvent? previewEventFor(BlessingId blessingId, {int seq = 0}) {
    return switch (blessingId) {
      BlessingId.sanWeiMoWang => TriggerEvent(
          id: 'ev_codex_preview_crown_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.settlement,
          sourceName: '三位魔王',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.sanWeiMoWang,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '当前点数变为 66',
            ),
            TriggerEffectItem(
              icon: TriggerEffectIcon.hp,
              label: '恢复 2 萝卜点',
            ),
          ],
        ),
      BlessingId.qiDeJieFang => TriggerEvent(
          id: 'ev_codex_preview_liberation_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.settlement,
          sourceName: '7的解放',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.qiDeJieFang,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '点数翻倍（21 → 42）',
            ),
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +3',
            ),
          ],
        ),
      BlessingId.moWeiZhiJin => TriggerEvent(
          id: 'ev_codex_preview_goldcap_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.settlement,
          sourceName: '末位之金',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.moWeiZhiJin,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +10',
            ),
          ],
        ),
      BlessingId.jiQun => TriggerEvent(
          id: 'ev_codex_preview_cluster_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.settlement,
          sourceName: '“集群”',
          sourceSubtitle: '结算祝福效果触发',
          blessingId: BlessingId.jiQun,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +6',
            ),
            TriggerEffectItem(
              icon: TriggerEffectIcon.gold,
              label: '巫术金块 +4',
            ),
          ],
        ),
      BlessingId.tongHua => TriggerEvent(
          id: 'ev_codex_preview_assimilation_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.roundStart,
          sourceName: '“同化”',
          sourceSubtitle: '轮次开始祝福触发',
          blessingId: BlessingId.tongHua,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.extraUp,
              label: '本轮额外点数 +8',
            ),
          ],
        ),
      BlessingId.baoJun => TriggerEvent(
          id: 'ev_codex_preview_tyrant_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.bustPrevention,
          sourceName: '暴君',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.baoJun,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.limitUp,
              label: '本轮点数上限 +10',
            ),
          ],
          seatDeltas: const [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'codex_preview',
              limitDelta: 10,
            ),
          ],
        ),
      BlessingId.qiDeWanGe => TriggerEvent(
          id: 'ev_codex_preview_elegy_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.bustPrevention,
          sourceName: '7的挽歌',
          sourceSubtitle: '巫术祝福效果触发',
          blessingId: BlessingId.qiDeWanGe,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '阻止爆牌，点数设为 21',
            ),
            TriggerEffectItem(
              icon: TriggerEffectIcon.card,
              label: '牌库随机 1 张牌点数变为 7',
            ),
          ],
          seatDeltas: const [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'codex_preview',
              scoreBadgeText: '→21',
            ),
          ],
        ),
      BlessingId.mingJie => TriggerEvent(
          id: 'ev_codex_preview_knot_$seq',
          seatIndex: 0,
          playerId: 'codex_preview',
          playerName: '图鉴预览',
          timing: TriggerTiming.bustPrevention,
          sourceName: '命结',
          sourceSubtitle: '附加祝福效果触发',
          blessingId: BlessingId.mingJie,
          effects: const [
            TriggerEffectItem(
              icon: TriggerEffectIcon.scoreSet,
              label: '阻止爆牌，当前点数转为 4',
            ),
          ],
          seatDeltas: const [
            TriggerSeatDelta(
              seatIndex: 0,
              playerId: 'codex_preview',
              scoreBadgeText: '→4',
            ),
          ],
        ),
      _ => null,
    };
  }

  @override
  State<UltimateVfxOverlay> createState() => _UltimateVfxOverlayState();
}

class _UltimateVfxOverlayState extends State<UltimateVfxOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  TriggerEvent? _activeEvent;

  Duration _durationFor(TriggerEvent? ev) {
    if (ev == null) {
      return MatchAnimationTimings.ultimateBannerAnimDuration(
        widget.animationSpeed,
      );
    }
    return MatchAnimationTimings.ultimateBannerAnimDurationForEvent(
      ev,
      widget.animationSpeed,
    );
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationFor(widget.event),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            widget.pinnedProgress == null &&
            mounted) {
          widget.onCompleted?.call();
        }
      });
    _syncWithEvent(widget.event, isInit: true);
  }

  @override
  void didUpdateWidget(covariant UltimateVfxOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animationSpeed != oldWidget.animationSpeed) {
      _controller.duration = _durationFor(_activeEvent ?? widget.event);
    }
    if (widget.event?.id != oldWidget.event?.id ||
        widget.pinnedProgress != oldWidget.pinnedProgress) {
      _syncWithEvent(widget.event);
    }
  }

  void _syncWithEvent(TriggerEvent? next, {bool isInit = false}) {
    if (!UltimateVfxOverlay.supportsEvent(next)) {
      _activeEvent = null;
      if (!isInit) {
        _controller.stop();
        _controller.value = 0.0;
      }
      return;
    }

    final isNew = _activeEvent?.id != next!.id;
    _activeEvent = next;
    if (widget.pinnedProgress != null) {
      _controller.stop();
      _controller.value = widget.pinnedProgress!.clamp(0.0, 1.0);
    } else if (isNew) {
      _controller.duration = _durationFor(next);
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ev = _activeEvent;
    if (ev == null) return const SizedBox.shrink();

    final spec = _UltimateSpec.forEvent(ev, resolvedSuit: widget.resolvedSuit);
    if (spec == null) return const SizedBox.shrink();

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = (widget.pinnedProgress ?? _controller.value).clamp(0.0, 1.0);
          if (t >= 1.0 && widget.pinnedProgress == null) {
            return const SizedBox.shrink();
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth;
              final maxH = constraints.maxHeight;
              if (maxW < 180 || maxH < 120) return const SizedBox.shrink();

              final s = math
                  .min(maxW / 540.0, maxH / 320.0)
                  .clamp(0.76, 1.38);
              final bannerW = (408.0 * s).clamp(268.0, maxW - 20.0);
              final bannerH = (96.0 * s).clamp(74.0, maxH * 0.42);
              final leftBlockW = (108.0 * s).clamp(80.0, bannerW * 0.31);

              final enterEase =
                  Curves.easeOutCubic.transform(vfxInterval(t, 0.00, 0.16));
              final exitEase =
                  Curves.easeInCubic.transform(vfxInterval(t, 0.84, 1.00));

              final overallOpacity =
                  (enterEase * (1.0 - exitEase)).clamp(0.0, 1.0);
              final bandSweep =
                  Curves.easeOutExpo.transform(vfxInterval(t, 0.00, 0.18));
              final slideX =
                  (1.0 - enterEase) * (-34.0 * s) + exitEase * (26.0 * s);
              final bannerScaleY =
                  (0.86 + 0.14 * enterEase) * (1.0 - 0.12 * exitEase);

              final stationIdx = ev.seatIndex % TabletopBoard.stationMeta.length;
              final stationCode = TabletopBoard.stationMeta[stationIdx].$1;
              final stationColor = TabletopBoard.stationMeta[stationIdx].$2;

              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: overallOpacity,
                      child: CustomPaint(
                        painter: TacticalBackdropBandPainter(
                          accentColor: spec.accentColor,
                          secondaryColor: spec.secondaryColor,
                          bandHeight: bannerH * 1.48,
                          sweepProgress: bandSweep,
                          t: t,
                          scale: s,
                          isBreaker: spec.isBreaker,
                        ),
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: overallOpacity,
                    child: Transform.translate(
                      offset: Offset(slideX, -4.0 * s),
                      child: Transform.scale(
                        scaleY: bannerScaleY,
                        child: SizedBox(
                          width: bannerW,
                          height: bannerH + 28.0 * s,
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Positioned(
                                left: 0,
                                right: 0,
                                top: 14.0 * s,
                                height: bannerH,
                                child: _BannerFrame(
                                  spec: spec,
                                  event: ev,
                                  stationCode: stationCode,
                                  stationColor: stationColor,
                                  leftBlockW: leftBlockW,
                                  t: t,
                                  scale: s,
                                ),
                              ),
                              Positioned(
                                left: 0,
                                top: 0,
                                width: leftBlockW,
                                height: bannerH + 28.0 * s,
                                child: _BreakoutEmblemStage(
                                  spec: spec,
                                  t: t,
                                  scale: s,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _UltimateSpec {
  const _UltimateSpec({
    required this.kind,
    required this.blessingId,
    required this.title,
    required this.roleTag,
    required this.codeTag,
    required this.accentColor,
    required this.secondaryColor,
    required this.emblemBgColor,
    required this.detailColor,
    this.resolvedSuit,
    this.isBreaker = false,
  });

  final UltimateVfxKind kind;
  final BlessingId blessingId;
  final String title;
  final String roleTag;
  final String codeTag;
  final Color accentColor;
  final Color secondaryColor;
  final Color emblemBgColor;
  final Color detailColor;
  final CardSuit? resolvedSuit;
  final bool isBreaker;

  static _UltimateSpec? forEvent(
    TriggerEvent ev, {
    CardSuit? resolvedSuit,
  }) {
    final suitDetailColor = resolvedSuit == null
        ? EndfieldColors.yellow
        : (resolvedSuit.isRed ? EndfieldColors.magenta : EndfieldColors.cyan);

    return switch (ev.blessingId) {
      BlessingId.sanWeiMoWang => _UltimateSpec(
          kind: UltimateVfxKind.crown,
          blessingId: BlessingId.sanWeiMoWang,
          title: '三位魔王',
          roleTag: '王庭终结技',
          codeTag: 'OVERRIDE // 066',
          accentColor: EndfieldColors.archetypeColor(BlessingArchetype.royal),
          secondaryColor: EndfieldColors.yellow,
          emblemBgColor: const Color(0xFF9F1A36),
          detailColor: EndfieldColors.yellow,
        ),
      BlessingId.qiDeJieFang => _UltimateSpec(
          kind: UltimateVfxKind.liberation,
          blessingId: BlessingId.qiDeJieFang,
          title: '7的解放',
          roleTag: '7点解限技',
          codeTag: 'SYNC 21 // ×2',
          accentColor: EndfieldColors.archetypeColor(BlessingArchetype.seven),
          secondaryColor: EndfieldColors.yellow,
          emblemBgColor: const Color(0xFF0E6C49),
          detailColor: EndfieldColors.yellow,
        ),
      BlessingId.moWeiZhiJin => const _UltimateSpec(
          kind: UltimateVfxKind.goldCap,
          blessingId: BlessingId.moWeiZhiJin,
          title: '末位之金',
          roleTag: '满牌终结技',
          codeTag: 'LIMIT 15/15 // GOLD',
          accentColor: EndfieldColors.gold,
          secondaryColor: EndfieldColors.yellow,
          emblemBgColor: Color(0xFF232529),
          detailColor: EndfieldColors.yellow,
        ),
      BlessingId.jiQun => _UltimateSpec(
          kind: UltimateVfxKind.cluster,
          blessingId: BlessingId.jiQun,
          title: '“集群”',
          roleTag: '同花聚拢技',
          codeTag: resolvedSuit != null
              ? 'CLUSTER // ${resolvedSuit.name.toUpperCase()}'
              : 'CLUSTER // PRISM',
          accentColor: EndfieldColors.cyanInk,
          secondaryColor: EndfieldColors.cyan,
          emblemBgColor: const Color(0xFF0A4B5C),
          detailColor: suitDetailColor,
          resolvedSuit: resolvedSuit,
        ),
      BlessingId.tongHua => _UltimateSpec(
          kind: UltimateVfxKind.assimilation,
          blessingId: BlessingId.tongHua,
          title: '“同化”',
          roleTag: '纯色宣言技',
          codeTag: resolvedSuit != null
              ? 'ASSIMILATE // ${resolvedSuit.name.toUpperCase()}'
              : 'ASSIMILATE // PRISM',
          accentColor: EndfieldColors.cyanInk,
          secondaryColor: EndfieldColors.cyan,
          emblemBgColor: const Color(0xFF093E4D),
          detailColor: suitDetailColor,
          resolvedSuit: resolvedSuit,
        ),
      BlessingId.baoJun => _UltimateSpec(
          kind: UltimateVfxKind.tyrant,
          blessingId: BlessingId.baoJun,
          title: '暴君',
          roleTag: '破限反压',
          codeTag: 'BREAKER // +10',
          accentColor: EndfieldColors.archetypeColor(BlessingArchetype.royal),
          secondaryColor: EndfieldColors.yellow,
          emblemBgColor: const Color(0xFF8B162F),
          detailColor: EndfieldColors.yellow,
          isBreaker: true,
        ),
      BlessingId.qiDeWanGe => _UltimateSpec(
          kind: UltimateVfxKind.elegy,
          blessingId: BlessingId.qiDeWanGe,
          title: '7的挽歌',
          roleTag: '绝境拉回',
          codeTag: 'BREAKER // 21',
          accentColor: EndfieldColors.archetypeColor(BlessingArchetype.seven),
          secondaryColor: EndfieldColors.yellow,
          emblemBgColor: const Color(0xFF0E6C49),
          detailColor: EndfieldColors.yellow,
          isBreaker: true,
        ),
      BlessingId.mingJie => const _UltimateSpec(
          kind: UltimateVfxKind.knot,
          blessingId: BlessingId.mingJie,
          title: '命结',
          roleTag: '溢出折返',
          codeTag: 'BREAKER // KNOT',
          accentColor: Color(0xFF283038),
          secondaryColor: EndfieldColors.yellow,
          emblemBgColor: EndfieldColors.dialDark,
          detailColor: EndfieldColors.cyan,
          isBreaker: true,
        ),
      _ => null,
    };
  }
}

class _BannerFrame extends StatelessWidget {
  const _BannerFrame({
    required this.spec,
    required this.event,
    required this.stationCode,
    required this.stationColor,
    required this.leftBlockW,
    required this.t,
    required this.scale,
  });

  final _UltimateSpec spec;
  final TriggerEvent event;
  final String stationCode;
  final Color stationColor;
  final double leftBlockW;
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final sheenT = vfxInterval(t, 0.24, 0.56);

    return Container(
      decoration: BoxDecoration(
        color: EndfieldColors.dialDark.withValues(alpha: 0.94),
        border: Border.all(color: EndfieldColors.ink, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0x4A0C1219),
            blurRadius: 18 * s,
            offset: Offset(0, 6 * s),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: leftBlockW,
            child: CustomPaint(
              painter: LeftColorPlatePainter(
                accentColor: spec.accentColor,
                secondaryColor: spec.secondaryColor,
                deepColor: spec.emblemBgColor,
                t: t,
                scale: s,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(8 * s, 5 * s, 9 * s, 5 * s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      YhDiagonalStripes(
                        width: 26 * s,
                        height: 8 * s,
                        color: spec.secondaryColor,
                      ),
                      SizedBox(width: 7 * s),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4 * s,
                          vertical: 1 * s,
                        ),
                        color: stationColor,
                        child: Text(
                          stationCode,
                          style: TextStyle(
                            fontSize: 8.5 * s,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                            height: 1.05,
                          ),
                        ),
                      ),
                      SizedBox(width: 5 * s),
                      Expanded(
                        child: Text(
                          event.playerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5 * s,
                            fontWeight: FontWeight.w800,
                            color: EndfieldColors.dialInk,
                            height: 1.1,
                          ),
                        ),
                      ),
                      SizedBox(width: 6 * s),
                      Text(
                        spec.codeTag,
                        style: TextStyle(
                          fontSize: 8.2 * s,
                          fontWeight: FontWeight.w900,
                          color: spec.secondaryColor,
                          letterSpacing: 0.7,
                          height: 1.05,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4 * s),
                  Expanded(
                    flex: 11,
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            color: Colors.white,
                            padding: EdgeInsets.symmetric(horizontal: 8 * s),
                            child: Row(
                              children: [
                                Container(
                                  width: 3.5 * s,
                                  height: 16 * s,
                                  color: spec.accentColor,
                                ),
                                SizedBox(width: 7 * s),
                                Expanded(
                                  child: Text(
                                    spec.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17.5 * s,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                      letterSpacing: 1.0,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 5 * s,
                                    vertical: 1.5 * s,
                                  ),
                                  color: EndfieldColors.dialDark,
                                  child: Text(
                                    spec.roleTag,
                                    style: TextStyle(
                                      fontSize: 8.0 * s,
                                      fontWeight: FontWeight.w900,
                                      color: spec.secondaryColor,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (sheenT > 0.0 && sheenT < 1.0)
                            Positioned.fill(
                              child: CustomPaint(
                                painter: TitleSheenPainter(
                                  progress: sheenT,
                                  color: spec.accentColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 4 * s),
                  Container(
                    height: 1.0,
                    color: Colors.white.withValues(alpha: 0.42),
                  ),
                  SizedBox(height: 4 * s),
                  Expanded(
                    flex: 10,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _buildPayoffStrip(spec, event, t, s),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildPayoffStrip(
    _UltimateSpec spec,
    TriggerEvent event,
    double t,
    double s,
  ) {
    final hasGoldGain =
        event.effects.any((e) => e.icon == TriggerEffectIcon.gold);
    return switch (spec.kind) {
      UltimateVfxKind.crown => _CrownPayoffStrip(t: t, scale: s),
      UltimateVfxKind.liberation => _LiberationPayoffStrip(
          hasGoldGain: hasGoldGain,
          t: t,
          scale: s,
        ),
      UltimateVfxKind.goldCap => _GoldCapPayoffStrip(t: t, scale: s),
      UltimateVfxKind.cluster => _ClusterPayoffStrip(
          suit: spec.resolvedSuit,
          hasGoldGain: hasGoldGain,
          t: t,
          scale: s,
        ),
      UltimateVfxKind.assimilation => _AssimilationPayoffStrip(
          suit: spec.resolvedSuit,
          t: t,
          scale: s,
        ),
      UltimateVfxKind.tyrant => _TyrantPayoffStrip(t: t, scale: s),
      UltimateVfxKind.elegy => _ElegyPayoffStrip(t: t, scale: s),
      UltimateVfxKind.knot => _KnotPayoffStrip(event: event, t: t, scale: s),
    };
  }
}

// ============================================================================
// Shared Payoff Micro-Widgets (zero duplication across the 5 ultimates)
// ============================================================================

class _ArrowCue extends StatelessWidget {
  const _ArrowCue({
    required this.t,
    required this.start,
    required this.scale,
    this.color = EndfieldColors.yellow,
  });

  final double t;
  final double start;
  final double scale;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final op = Curves.easeOut.transform(vfxInterval(t, start, start + 0.09));
    return Opacity(
      opacity: op,
      child: Icon(Icons.double_arrow_rounded, size: 15 * scale, color: color),
    );
  }
}

class _ImpactStampBadge extends StatelessWidget {
  const _ImpactStampBadge({
    required this.label,
    required this.t,
    required this.start,
    required this.scale,
    this.subTag,
  });

  final String label;
  final double t;
  final double start;
  final double scale;
  final String? subTag;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final raw = vfxInterval(t, start, start + 0.16);
    final pop = raw <= 0.0
        ? 0.0
        : (raw < 0.45
            ? Curves.easeOutCubic.transform(raw / 0.45) * 1.24
            : 1.24 -
                0.24 * Curves.easeOutBack.transform((raw - 0.45) / 0.55));

    return Opacity(
      opacity: vfxInterval(t, start, start + 0.06),
      child: Transform.scale(
        scale: pop.clamp(0.0, 1.3),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 8 * s, vertical: 2 * s),
          decoration: BoxDecoration(
            color: EndfieldColors.yellow,
            border: Border.all(color: EndfieldColors.ink, width: 1.3),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 15 * s,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                  letterSpacing: 0.6,
                  height: 1.0,
                ),
              ),
              if (subTag != null) ...[
                SizedBox(width: 3 * s),
                Text(
                  subTag!,
                  style: TextStyle(
                    fontSize: 8.5 * s,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.ink.withValues(alpha: 0.78),
                    height: 1.0,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RewardPill extends StatelessWidget {
  const _RewardPill({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
    required this.borderColor,
    required this.t,
    required this.start,
    required this.scale,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;
  final Color borderColor;
  final double t;
  final double start;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final op =
        Curves.easeOutCubic.transform(vfxInterval(t, start, start + 0.12));
    return Opacity(
      opacity: op,
      child: Transform.translate(
        offset: Offset((1.0 - op) * 8 * s, 0),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 2.5 * s),
          decoration: BoxDecoration(
            color: bgColor,
            border: Border.all(color: borderColor, width: 1.1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 10.5 * s, color: fgColor),
              SizedBox(width: 3 * s),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11 * s,
                  fontWeight: FontWeight.w900,
                  color: fgColor,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Five Focused Payoff Strips
// ============================================================================

/// 三位魔王: `[J] [Q] [K]  ▸  66   +2 ♥`
class _CrownPayoffStrip extends StatelessWidget {
  const _CrownPayoffStrip({required this.t, required this.scale});
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final royal = EndfieldColors.archetypeColor(BlessingArchetype.royal);

    Widget rankChip(String label, double start) {
      final p =
          Curves.easeOutBack.transform(vfxInterval(t, start, start + 0.11));
      return Opacity(
        opacity: vfxInterval(t, start, start + 0.05),
        child: Transform.scale(
          scale: 0.55 + 0.45 * p,
          child: Container(
            width: 21 * s,
            height: 21 * s,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: royal, width: 1.4),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5 * s,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.ink,
                height: 1.0,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        rankChip('J', 0.12),
        SizedBox(width: 4 * s),
        rankChip('Q', 0.19),
        SizedBox(width: 4 * s),
        rankChip('K', 0.26),
        SizedBox(width: 7 * s),
        _ArrowCue(t: t, start: 0.30, scale: s),
        SizedBox(width: 5 * s),
        _ImpactStampBadge(label: '66', t: t, start: 0.34, scale: s),
        SizedBox(width: 8 * s),
        _RewardPill(
          icon: Icons.favorite,
          label: '+2',
          bgColor: EndfieldColors.emerald,
          fgColor: Colors.white,
          borderColor: Colors.white.withValues(alpha: 0.45),
          t: t,
          start: 0.46,
          scale: s,
        ),
      ],
    );
  }
}

/// 7的解放: `[21]  ×2  ▸  42   +3 金`
class _LiberationPayoffStrip extends StatelessWidget {
  const _LiberationPayoffStrip({
    required this.hasGoldGain,
    required this.t,
    required this.scale,
  });

  final bool hasGoldGain;
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final emerald = EndfieldColors.archetypeColor(BlessingArchetype.seven);
    final multScale =
        0.6 + 0.4 * Curves.easeOutBack.transform(vfxInterval(t, 0.23, 0.36));

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: Curves.easeOut.transform(vfxInterval(t, 0.11, 0.22)),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 2 * s),
            decoration: BoxDecoration(
              color: const Color(0xFF232A32),
              border: Border.all(color: emerald, width: 1.3),
            ),
            child: Text(
              '21',
              style: TextStyle(
                fontSize: 12 * s,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1.0,
              ),
            ),
          ),
        ),
        SizedBox(width: 6 * s),
        Opacity(
          opacity: vfxInterval(t, 0.23, 0.29),
          child: Transform.scale(
            scale: multScale,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 2 * s),
              color: emerald,
              child: Text(
                '×2',
                style: TextStyle(
                  fontSize: 12 * s,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: 6 * s),
        _ArrowCue(t: t, start: 0.32, scale: s),
        SizedBox(width: 6 * s),
        _ImpactStampBadge(label: '42', t: t, start: 0.36, scale: s),
        if (hasGoldGain) ...[
          SizedBox(width: 8 * s),
          _RewardPill(
            icon: Icons.monetization_on,
            label: '+3',
            bgColor: const Color(0xFF282F37),
            fgColor: EndfieldColors.yellow,
            borderColor: EndfieldColors.yellow,
            t: t,
            start: 0.47,
            scale: s,
          ),
        ],
      ],
    );
  }
}

/// 末位之金 (Direction A): miniature 8+7 two-row 15-card matrix where slot #15
/// locks into gold + `15/15` tag -> `+10 额外`.
class _GoldCapPayoffStrip extends StatelessWidget {
  const _GoldCapPayoffStrip({required this.t, required this.scale});
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final fill14 = vfxInterval(t, 0.08, 0.30);
    final litCount = (fill14 * 14.0).floor().clamp(0, 14);
    final slot15Pop =
        Curves.easeOutBack.transform(vfxInterval(t, 0.32, 0.46));

    Widget slotCell(int idx) {
      final isFinal = idx == 14;
      final isLit = isFinal ? slot15Pop > 0.02 : idx < litCount;
      final cell = Container(
        width: (isFinal ? 8.0 : 6.2) * s,
        height: (isFinal ? 8.5 : 7.0) * s,
        margin: EdgeInsets.only(right: 2.2 * s),
        decoration: BoxDecoration(
          color: isFinal
              ? (isLit ? EndfieldColors.yellow : const Color(0xFF2E353D))
              : (isLit ? Colors.white : const Color(0xFF2E353D)),
          border: Border.all(
            color: isFinal && isLit
                ? EndfieldColors.gold
                : Colors.white.withValues(alpha: isLit ? 0.85 : 0.22),
            width: 0.8,
          ),
        ),
      );
      if (!isFinal) return cell;
      return Transform.scale(scale: 0.85 + 0.30 * slot15Pop, child: cell);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [for (int i = 0; i < 8; i++) slotCell(i)],
            ),
            SizedBox(height: 2.2 * s),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 4.0 * s),
                for (int i = 8; i < 15; i++) slotCell(i),
              ],
            ),
          ],
        ),
        SizedBox(width: 6 * s),
        Opacity(
          opacity: Curves.easeOut.transform(vfxInterval(t, 0.24, 0.36)),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 5 * s, vertical: 2 * s),
            decoration: BoxDecoration(
              color: const Color(0xFF232A32),
              border: Border.all(color: EndfieldColors.gold, width: 1.1),
            ),
            child: Text(
              '15/15',
              style: TextStyle(
                fontSize: 10.5 * s,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.yellow,
                height: 1.0,
              ),
            ),
          ),
        ),
        SizedBox(width: 6 * s),
        _ArrowCue(t: t, start: 0.33, scale: s),
        SizedBox(width: 6 * s),
        _ImpactStampBadge(
          label: '+10',
          subTag: '额外',
          t: t,
          start: 0.37,
          scale: s,
        ),
      ],
    );
  }
}

Widget _suitOrPrismGlyph({
  required CardSuit? suit,
  required double size,
  required Color color,
}) {
  if (suit != null) {
    return ChangeGlyphIcon.suit(suit, size: size, color: color);
  }
  return ChangeGlyphIcon.enchantment(
    CardEnchantment.multicolor,
    size: size,
    color: color,
  );
}

/// “集群”: 3 matching official suit glyph chips converge inward -> `+6 额外` + `+4 金`.
class _ClusterPayoffStrip extends StatelessWidget {
  const _ClusterPayoffStrip({
    required this.suit,
    required this.hasGoldGain,
    required this.t,
    required this.scale,
  });

  final CardSuit? suit;
  final bool hasGoldGain;
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final converge =
        Curves.easeOutCubic.transform(vfxInterval(t, 0.10, 0.32));
    final spread = (1.0 - converge) * 5.0 * s;
    final glyphColor = suit == null
        ? EndfieldColors.cyanInk
        : (suit!.isRed ? EndfieldColors.magenta : EndfieldColors.ink);

    Widget suitChip(double dx, double start) {
      return Opacity(
        opacity: vfxInterval(t, start, start + 0.08),
        child: Transform.translate(
          offset: Offset(dx, 0),
          child: Container(
            width: 21 * s,
            height: 21 * s,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: EndfieldColors.cyan, width: 1.3),
            ),
            child: _suitOrPrismGlyph(
              suit: suit,
              size: 14 * s,
              color: glyphColor,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        suitChip(-spread, 0.08),
        SizedBox(width: 3.5 * s),
        suitChip(0, 0.13),
        SizedBox(width: 3.5 * s),
        suitChip(spread, 0.18),
        SizedBox(width: 7 * s),
        _ArrowCue(t: t, start: 0.28, scale: s, color: EndfieldColors.cyan),
        SizedBox(width: 5 * s),
        _ImpactStampBadge(
          label: '+6',
          subTag: '额外',
          t: t,
          start: 0.33,
          scale: s,
        ),
        if (hasGoldGain) ...[
          SizedBox(width: 7 * s),
          _RewardPill(
            icon: Icons.monetization_on,
            label: '+4',
            bgColor: const Color(0xFF282F37),
            fgColor: EndfieldColors.yellow,
            borderColor: EndfieldColors.yellow,
            t: t,
            start: 0.44,
            scale: s,
          ),
        ],
      ],
    );
  }
}

/// “同化”: full-deck pure suit declaration chip (official glyph + `100%`) -> `+8 额外`.
class _AssimilationPayoffStrip extends StatelessWidget {
  const _AssimilationPayoffStrip({
    required this.suit,
    required this.t,
    required this.scale,
  });

  final CardSuit? suit;
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final op = Curves.easeOut.transform(vfxInterval(t, 0.10, 0.24));
    final badgeFg = suit == null
        ? EndfieldColors.cyan
        : (suit!.isRed ? EndfieldColors.magenta : EndfieldColors.cyan);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: op,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 3 * s),
            decoration: BoxDecoration(
              color: const Color(0xFF202A33),
              border: Border.all(color: EndfieldColors.cyan, width: 1.3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _suitOrPrismGlyph(
                  suit: suit,
                  size: 13 * s,
                  color: badgeFg,
                ),
                SizedBox(width: 4 * s),
                Text(
                  '100%',
                  style: TextStyle(
                    fontSize: 11 * s,
                    fontWeight: FontWeight.w900,
                    color: badgeFg,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 7 * s),
        _ArrowCue(t: t, start: 0.26, scale: s, color: EndfieldColors.cyan),
        SizedBox(width: 6 * s),
        _ImpactStampBadge(
          label: '+8',
          subTag: '额外',
          t: t,
          start: 0.32,
          scale: s,
        ),
      ],
    );
  }
}

/// Shared red-alert threat chip that gets diagonally slashed once the breaker overrides bust.
class _SlashedThreatChip extends StatelessWidget {
  const _SlashedThreatChip({
    required this.label,
    required this.t,
    required this.scale,
  });

  final String label;
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final op = Curves.easeOut.transform(vfxInterval(t, 0.06, 0.16));
    final slashT = Curves.easeOutCubic.transform(vfxInterval(t, 0.20, 0.34));

    return Opacity(
      opacity: (op * (1.0 - 0.25 * slashT)).clamp(0.0, 1.0),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 2.5 * s),
            decoration: BoxDecoration(
              color: EndfieldColors.magenta.withValues(alpha: 0.22),
              border: Border.all(color: EndfieldColors.magenta, width: 1.2),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10.5 * s,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1.0,
              ),
            ),
          ),
          if (slashT > 0.01)
            Positioned.fill(
              child: CustomPaint(
                painter: _DiagonalSlashPainter(
                  progress: slashT,
                  color: EndfieldColors.yellow,
                  strokeWidth: 2.0 * s,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DiagonalSlashPainter extends CustomPainter {
  const _DiagonalSlashPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final p1 = Offset(2, size.height - 2);
    final p2 = Offset(
      2 + (size.width - 4) * progress,
      size.height - 2 - (size.height - 4) * progress,
    );
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = color
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.square,
    );
  }

  @override
  bool shouldRepaint(covariant _DiagonalSlashPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 暴君: `[超限 ≥9]` (slashed) `▸  +10 上限`
class _TyrantPayoffStrip extends StatelessWidget {
  const _TyrantPayoffStrip({required this.t, required this.scale});
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SlashedThreatChip(label: '超限 ≥9', t: t, scale: s),
        SizedBox(width: 7 * s),
        _ArrowCue(t: t, start: 0.24, scale: s),
        SizedBox(width: 6 * s),
        _ImpactStampBadge(
          label: '+10',
          subTag: '上限',
          t: t,
          start: 0.29,
          scale: s,
        ),
      ],
    );
  }
}

/// 7的挽歌: `[≤24]` (slashed) `▸  21 锁分` + official `toSeven.webp` glyph pill.
class _ElegyPayoffStrip extends StatelessWidget {
  const _ElegyPayoffStrip({required this.t, required this.scale});
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final pillOp = Curves.easeOutCubic.transform(vfxInterval(t, 0.42, 0.56));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SlashedThreatChip(label: '≤24', t: t, scale: s),
        SizedBox(width: 7 * s),
        _ArrowCue(t: t, start: 0.24, scale: s),
        SizedBox(width: 6 * s),
        _ImpactStampBadge(
          label: '21',
          subTag: '锁分',
          t: t,
          start: 0.29,
          scale: s,
        ),
        SizedBox(width: 8 * s),
        Opacity(
          opacity: pillOp,
          child: Transform.translate(
            offset: Offset((1.0 - pillOp) * 8 * s, 0),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 2.5 * s),
              decoration: BoxDecoration(
                color: EndfieldColors.emerald,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.45),
                  width: 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ChangeGlyphIcon(
                    assetPath: 'assets/icons/changes/toSeven.webp',
                    fallbackIcon: Icons.filter_7,
                    size: 12 * s,
                    color: Colors.white,
                  ),
                  SizedBox(width: 3.5 * s),
                  Text(
                    '牌库变7',
                    style: TextStyle(
                      fontSize: 10 * s,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 命结: `[爆牌]` (slashed) `▸  →N 折返` (dynamically reflects actual overflow score).
class _KnotPayoffStrip extends StatelessWidget {
  const _KnotPayoffStrip({
    required this.event,
    required this.t,
    required this.scale,
  });

  final TriggerEvent event;
  final double t;
  final double scale;

  String _resolveOverflowBadge() {
    for (final d in event.seatDeltas) {
      if (d.scoreBadgeText != null && d.scoreBadgeText!.isNotEmpty) {
        return d.scoreBadgeText!;
      }
      if (d.snapshot != null) {
        return '→${d.snapshot!.currentPoints}';
      }
    }
    return '→溢出';
  }

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SlashedThreatChip(label: '爆牌', t: t, scale: s),
        SizedBox(width: 7 * s),
        _ArrowCue(t: t, start: 0.24, scale: s, color: EndfieldColors.cyan),
        SizedBox(width: 6 * s),
        _ImpactStampBadge(
          label: _resolveOverflowBadge(),
          subTag: '折返',
          t: t,
          start: 0.29,
          scale: s,
        ),
      ],
    );
  }
}

/// Break-out emblem stage on the left color block.
class _BreakoutEmblemStage extends StatelessWidget {
  const _BreakoutEmblemStage({
    required this.spec,
    required this.t,
    required this.scale,
  });

  final _UltimateSpec spec;
  final double t;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final popT = Curves.easeOutBack.transform(vfxInterval(t, 0.05, 0.24));
    final impactPulse = vfxBellCurve(vfxInterval(t, 0.34, 0.56));
    final emblemScale = (0.72 + 0.28 * popT) * (1.0 + 0.10 * impactPulse);
    final iconSize = 62.0 * s;

    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: UltimateEmblemVectorPainter(
              kind: spec.kind,
              accentColor: spec.accentColor,
              secondaryColor: spec.secondaryColor,
              detailColor: spec.detailColor,
              t: t,
              scale: s,
            ),
          ),
        ),
        Transform.scale(
          scale: emblemScale,
          child: Container(
            width: iconSize,
            height: iconSize,
            padding: EdgeInsets.all(5.5 * s),
            decoration: BoxDecoration(
              color: EndfieldColors.dialDark,
              border: Border.all(
                color: Color.lerp(
                  Colors.white,
                  spec.secondaryColor,
                  impactPulse,
                )!,
                width: 2.0 * s,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0x660B1016),
                  blurRadius: 10 * s,
                  offset: Offset(0, 3 * s),
                ),
              ],
            ),
            child: Image.asset(
              BlessingIconWidget.assetPath(spec.blessingId),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => Icon(
                Icons.auto_awesome,
                size: iconSize * 0.56,
                color: spec.secondaryColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
