import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../engine/rules/score_calculator.dart';
import '../../state/animation_timings.dart';
import '../theme/endfield_theme.dart';
import 'blessing_badge.dart';
import 'player_info_dialog.dart';
import 'playing_card_widget.dart';

/// Proportioned 2D 4-sided circular tabletop (station numbers on rims, zero card/dial overlap,
/// unified PlayingCardWidget with smooth 2-row stacking across all 4 seats).
class TabletopBoard extends StatefulWidget {
  const TabletopBoard({
    super.key,
    required this.gameState,
    this.animationSpeed = AnimationSpeed.normal,
  });

  final GameState gameState;
  final AnimationSpeed animationSpeed;

  static const List<(String code, Color color)> stationMeta = [
    ('00', EndfieldColors.yellow), // Seat 0: Human (Bottom)
    ('01', EndfieldColors.band01), // Seat 1: AI 1 (Left)
    ('02', EndfieldColors.cyan), // Seat 2: AI 2 (Top)
    ('03', EndfieldColors.magenta), // Seat 3: AI 3 (Right)
  ];

  @override
  State<TabletopBoard> createState() => _TabletopBoardState();
}

class _FlyingDealCard {
  const _FlyingDealCard({
    required this.seatIndex,
    required this.playerId,
    required this.card,
    this.backEnchantment,
  });

  final int seatIndex;
  final String playerId;
  final PlayingCard card;
  final CardEnchantment? backEnchantment;
}

class _PendingDiscardCard {
  const _PendingDiscardCard({
    required this.eventId,
    required this.seatIndex,
    required this.playerId,
    required this.card,
    this.handIndex,
    required this.isRetrospect,
  });

  final String eventId;
  final int seatIndex;
  final String playerId;
  final PlayingCard card;
  final int? handIndex;
  final bool isRetrospect;
}

class _TabletopBoardState extends State<TabletopBoard>
    with TickerProviderStateMixin {
  late int _lastSeatIndex;
  late double _clockwiseAngle;
  late int _lastRoundNumber;
  final Map<String, Set<String>> _seenHandCardIds = {};
  final Map<String, CardEnchantment> _preConsumeEnchantments = {};

  late final AnimationController _flightController;
  _FlyingDealCard? _activeFlight;

  late final AnimationController _consumeController;
  String? _activeConsumeEventId;
  String? _activeConsumeCardId;
  int? _activeConsumeSeatIndex;
  CardEnchantment? _activeConsumeEnchantment;

  late final AnimationController _discardController;
  String? _activeDiscardEventId;
  _PendingDiscardCard? _activeDiscard;
  final Map<String, _PendingDiscardCard> _pendingDiscardsByEventId = {};
  final Set<String> _completedDiscardEventIds = {};

  late final AnimationController _destroyController;
  String? _activeDestroyEventId;
  List<String> _activeDestroyIds = const [];
  final Set<String> _destroyedCardIds = {};

  static double _baseAngleForSeat(int seatIndex) {
    return switch (seatIndex % 4) {
      0 => math.pi / 2,
      1 => math.pi,
      2 => 3 * math.pi / 2,
      _ => 2 * math.pi,
    };
  }

  PlayingCard? _pendingRetrospectCardFor(PlayerState p) {
    final inter = p.currentInteraction;
    if (inter != null &&
        inter.kind == PendingInteractionKind.retrospectDiscard &&
        inter.cardCandidates.isNotEmpty) {
      return inter.cardCandidates.first;
    }
    return null;
  }

  List<PlayingCard> _visualHandFor(PlayerState p) {
    final cards = [...p.hand];
    final existingIds = cards.map((c) => c.id).toSet();

    for (final entry in _pendingDiscardsByEventId.values) {
      if (entry.playerId != p.id) continue;
      if (existingIds.contains(entry.card.id)) continue;
      if (entry.handIndex != null) {
        final insertAt = entry.handIndex!.clamp(0, cards.length);
        cards.insert(insertAt, entry.card);
      } else {
        cards.add(entry.card);
      }
      existingIds.add(entry.card.id);
    }

    final staged = _pendingRetrospectCardFor(p);
    if (staged != null && !existingIds.contains(staged.id)) {
      cards.add(staged);
    }

    return cards;
  }

  void _syncSeenCards(GameState s) {
    for (final p in s.players) {
      _seenHandCardIds[p.id] = _visualHandFor(p).map((c) => c.id).toSet();
    }
  }

  @override
  void initState() {
    super.initState();
    _lastSeatIndex = widget.gameState.activePointerSeatIndex;
    _clockwiseAngle = _baseAngleForSeat(_lastSeatIndex);
    _lastRoundNumber = widget.gameState.roundNumber;

    _flightController = AnimationController(
      vsync: this,
      duration:
          MatchAnimationTimings.dealFlightAnimDuration(widget.animationSpeed),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _activeFlight = null);
        }
      });

    _consumeController = AnimationController(
      vsync: this,
      duration:
          MatchAnimationTimings.consumeFlipAnimDuration(widget.animationSpeed),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            if (_activeConsumeCardId != null) {
              _preConsumeEnchantments.remove(_activeConsumeCardId);
            }
            _activeConsumeCardId = null;
            _activeConsumeSeatIndex = null;
            _activeConsumeEnchantment = null;
          });
        }
      });

    _discardController = AnimationController(
      vsync: this,
      duration:
          MatchAnimationTimings.discardAnimDuration(widget.animationSpeed),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            if (_activeDiscard != null) {
              _completedDiscardEventIds.add(_activeDiscard!.eventId);
              _pendingDiscardsByEventId.remove(_activeDiscard!.eventId);
            }
            _activeDiscard = null;
          });
        }
      });

    _destroyController = AnimationController(
      vsync: this,
      duration: MatchAnimationTimings.destroyTotalAnimDuration(
        1,
        widget.animationSpeed,
      ),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            _destroyedCardIds.addAll(_activeDestroyIds);
            _activeDestroyIds = const [];
          });
        }
      });

    _recordPreConsumeEnchantments(widget.gameState);
    _recordPendingDiscards(widget.gameState);
    _syncSeenCards(widget.gameState);
    _inspectActivePlaybackEvent(widget.gameState);
  }

  void _recordPreConsumeEnchantments(GameState s) {
    // Track any upcoming one-shot enchantment consume so cards stay enchanted until their flip!
    for (final ev in s.lastDispatchEvents) {
      if (ev.subjectCardId != null &&
          (ev.enchantment == CardEnchantment.gold ||
              ev.enchantment == CardEnchantment.kingdom) &&
          ev.id != _activeConsumeEventId) {
        _preConsumeEnchantments.putIfAbsent(
          ev.subjectCardId!,
          () => ev.enchantment!,
        );
      }
    }
  }

  void _recordPendingDiscards(GameState s) {
    final liveIds = <String>{
      for (final ev in s.lastDispatchEvents) ev.id,
      if (s.activePlaybackEvent != null) s.activePlaybackEvent!.id,
      if (_activeDiscard != null) _activeDiscard!.eventId,
    };
    _pendingDiscardsByEventId.removeWhere((id, _) => !liveIds.contains(id));

    for (final ev in s.lastDispatchEvents) {
      final card = ev.discardedCard;
      if (card != null && !_completedDiscardEventIds.contains(ev.id)) {
        _pendingDiscardsByEventId.putIfAbsent(
          ev.id,
          () => _PendingDiscardCard(
            eventId: ev.id,
            seatIndex: ev.seatIndex,
            playerId: ev.playerId,
            card: card,
            handIndex: ev.discardedHandIndex,
            isRetrospect: ev.enchantment == CardEnchantment.retrospect,
          ),
        );
      }
    }

    final active = s.activePlaybackEvent;
    if (active != null &&
        active.discardedCard != null &&
        !_completedDiscardEventIds.contains(active.id)) {
      _pendingDiscardsByEventId.putIfAbsent(
        active.id,
        () => _PendingDiscardCard(
          eventId: active.id,
          seatIndex: active.seatIndex,
          playerId: active.playerId,
          card: active.discardedCard!,
          handIndex: active.discardedHandIndex,
          isRetrospect: active.enchantment == CardEnchantment.retrospect,
        ),
      );
    }
  }

  void _inspectActivePlaybackEvent(GameState s) {
    _recordPreConsumeEnchantments(s);
    _recordPendingDiscards(s);

    final ev = s.activePlaybackEvent;
    if (ev == null) {
      return;
    }

    // Trigger 黄金 / 王国 one-shot consume flip
    if (ev.subjectCardId != null &&
        (ev.enchantment == CardEnchantment.gold ||
            ev.enchantment == CardEnchantment.kingdom) &&
        ev.id != _activeConsumeEventId) {
      _activeConsumeEventId = ev.id;
      _activeConsumeCardId = ev.subjectCardId;
      _activeConsumeSeatIndex = ev.seatIndex;
      _activeConsumeEnchantment = ev.enchantment;
      _preConsumeEnchantments[ev.subjectCardId!] = ev.enchantment!;
      _consumeController.duration =
          MatchAnimationTimings.consumeFlipAnimDuration(widget.animationSpeed);
      _consumeController.forward(from: 0.0);
    }

    // Trigger single-card round discard (附术·回溯 / 裁军)
    if (ev.discardedCard != null && ev.id != _activeDiscardEventId) {
      _activeDiscardEventId = ev.id;
      final entry = _pendingDiscardsByEventId[ev.id] ??
          _PendingDiscardCard(
            eventId: ev.id,
            seatIndex: ev.seatIndex,
            playerId: ev.playerId,
            card: ev.discardedCard!,
            handIndex: ev.discardedHandIndex,
            isRetrospect: ev.enchantment == CardEnchantment.retrospect,
          );
      _pendingDiscardsByEventId[ev.id] = entry;
      _activeDiscard = entry;
      _discardController.duration =
          MatchAnimationTimings.discardAnimDuration(widget.animationSpeed);
      _discardController.forward(from: 0.0);
    }

    // Trigger sequential card destruction (e.g. 7的膨胀 deleting multiple non-7 cards)
    if (ev.removedCardIds.isNotEmpty && ev.id != _activeDestroyEventId) {
      _activeDestroyEventId = ev.id;
      _activeDestroyIds = List<String>.unmodifiable(ev.removedCardIds);
      final n = _activeDestroyIds.length;
      _destroyController.duration =
          MatchAnimationTimings.destroyTotalAnimDuration(
        n,
        widget.animationSpeed,
      );
      _destroyController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _flightController.dispose();
    _consumeController.dispose();
    _discardController.dispose();
    _destroyController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TabletopBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSeat = widget.gameState.activePointerSeatIndex;
    if (nextSeat != _lastSeatIndex) {
      final cwSteps = (nextSeat - _lastSeatIndex) % 4;
      _clockwiseAngle += cwSteps * (math.pi / 2);
      _lastSeatIndex = nextSeat;
    }

    if (widget.animationSpeed != oldWidget.animationSpeed) {
      _flightController.duration =
          MatchAnimationTimings.dealFlightAnimDuration(widget.animationSpeed);
      _consumeController.duration =
          MatchAnimationTimings.consumeFlipAnimDuration(widget.animationSpeed);
      _discardController.duration =
          MatchAnimationTimings.discardAnimDuration(widget.animationSpeed);
      _destroyController.duration =
          MatchAnimationTimings.destroyTotalAnimDuration(
        _activeDestroyIds.length,
        widget.animationSpeed,
      );
    }

    if (widget.gameState.roundNumber != _lastRoundNumber) {
      _lastRoundNumber = widget.gameState.roundNumber;
      _flightController.stop();
      _consumeController.stop();
      _discardController.stop();
      _destroyController.stop();
      _activeFlight = null;
      _activeConsumeCardId = null;
      _activeConsumeSeatIndex = null;
      _activeConsumeEnchantment = null;
      _activeDiscard = null;
      _pendingDiscardsByEventId.clear();
      _completedDiscardEventIds.clear();
      _activeDestroyIds = const [];
      _preConsumeEnchantments.clear();
      _destroyedCardIds.clear();
      _syncSeenCards(widget.gameState);
      return;
    }

    _recordPreConsumeEnchantments(widget.gameState);
    _recordPendingDiscards(widget.gameState);

    // Detect newly dealt card(s) entering any player's visual hand during active round play.
    _FlyingDealCard? newlyDealt;
    for (final p in widget.gameState.players) {
      final prevIds = _seenHandCardIds[p.id] ?? const <String>{};
      final visualHand = _visualHandFor(p);
      final added = visualHand.where((c) => !prevIds.contains(c.id)).toList();
      if (added.length == 1) {
        final drawn = added.last;
        // Preserve one-shot enchantment (黄金 / 王国) on both back and face during deal flight!
        final flightEnchantment =
            _preConsumeEnchantments[drawn.id] ?? drawn.enchantment;
        final flightCard = (flightEnchantment != null &&
                drawn.enchantment != flightEnchantment)
            ? drawn.copyWith(enchantment: flightEnchantment)
            : drawn;
        newlyDealt = _FlyingDealCard(
          seatIndex: p.seatIndex,
          playerId: p.id,
          card: flightCard,
          backEnchantment: flightEnchantment,
        );
      }
      _seenHandCardIds[p.id] = visualHand.map((c) => c.id).toSet();
    }

    if (newlyDealt != null) {
      _activeFlight = newlyDealt;
      _flightController.forward(from: 0.0);
    }

    _inspectActivePlaybackEvent(widget.gameState);
  }

  double _destroyProgressForCard(String cardId) {
    if (_destroyedCardIds.contains(cardId)) return 1.0;
    final idx = _activeDestroyIds.indexOf(cardId);
    if (idx < 0) return -1.0;
    final n = _activeDestroyIds.length;
    final stepMs =
        MatchAnimationTimings.destroyStepMs(widget.animationSpeed).toDouble();
    final cardMs =
        MatchAnimationTimings.destroyCardMs(widget.animationSpeed).toDouble();
    final totalMs =
        MatchAnimationTimings.destroyTotalAnimMs(n, widget.animationSpeed)
            .toDouble();
    final elapsedMs = _destroyController.value * totalMs;
    final startMs = idx * stepMs;
    if (elapsedMs < startMs) return 0.0;
    return ((elapsedMs - startMs) / cardMs).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final gameState = widget.gameState;
    final human = gameState.players[0];
    final leftAi = gameState.players[1];
    final topAi = gameState.players[2];
    final rightAi = gameState.players[3];
    final isPointerActive = gameState.phase == GamePhase.resolvingStep ||
        gameState.phase == GamePhase.settlingEffects ||
        gameState.activePlaybackEvent != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        // Proportioned 2D tabletop (max ~1.58 aspect ratio so Left/Right feel balanced & near-square!)
        final tableH = (h - 6.0).clamp(240.0, h);
        final tableW = math.min(w - 6.0, tableH * 1.58).clamp(360.0, w - 4.0);
        final tableLeft = (w - tableW) / 2;
        final tableTop = (h - tableH) / 2;

        // Strict vertical clearance budget so hands NEVER collide with the dial or 点数上限!
        final isTall = tableH >= 320;
        const topRimH = 24.0;
        const bottomRimH = 26.0;

        final topCardW = isTall ? 34.0 : 28.0;
        final topCardH = isTall ? 46.0 : 38.0;
        final humanCardW = isTall ? 44.0 : 38.0;
        final humanCardH = isTall ? 58.0 : 48.0;
        final sideCardW = isTall ? 34.0 : 28.0;
        final sideCardH = isTall ? 46.0 : 38.0;

        final visualTopHand = _visualHandFor(topAi);
        final visualHumanHand = _visualHandFor(human);
        final visualLeftHand = _visualHandFor(leftAi);
        final visualRightHand = _visualHandFor(rightAi);

        // Compact 2-row depth: when a player holds >8 cards, cards scale slightly so
        // 2 rows fit cleanly inside ~1.12x single-row height without touching the dial.
        final topBandH = visualTopHand.length > 8 ? topCardH * 1.12 : topCardH;
        final humanBandH =
            visualHumanHand.length > 8 ? humanCardH * 1.12 : humanCardH;
        final sideBandDepth = sideCardH * 1.12;

        final topZoneBottom = tableTop + topRimH + topBandH;
        final bottomZoneTop = tableTop + tableH - bottomRimH - humanBandH;
        final freeCenterH = (bottomZoneTop - topZoneBottom - 12.0).clamp(124.0, 220.0);

        final ringDiameter = math.min(tableW * 0.41, freeCenterH).clamp(124.0, 208.0);
        final ringRadius = ringDiameter / 2;
        final centerX = tableLeft + tableW / 2;
        // Visually center the dial in the free vertical gap between top hand and taller bottom hand!
        final centerY = topZoneBottom + 6.0 + freeCenterH / 2;

        void openInfo(PlayerState target, PlayerInfoTab tab) {
          showPlayerInfoDialog(
            context,
            player: target,
            gameState: gameState,
            initialTab: tab,
          );
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // 1. White-Model Architectural Table Plate + Blueprint Floor + Mats + Smoothly Rotating Bezel Dial
            Positioned(
              left: tableLeft,
              top: tableTop,
              width: tableW,
              height: tableH,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _clockwiseAngle),
                duration: MatchAnimationTimings.pointerTurnAnimDuration(
                  widget.animationSpeed,
                ),
                curve: Curves.easeOutCubic,
                builder: (context, animatedAngle, _) {
                  return CustomPaint(
                    painter: _TabletopPainter(
                      ringDiameter: ringDiameter,
                      dialCenterYOffset: centerY - (tableTop + tableH / 2),
                      pointerAngle: animatedAngle,
                      isActivePhase: isPointerActive,
                      handMats: [
                        // Top AI
                        Rect.fromLTWH(74, topRimH, tableW - 148, topBandH),
                        // Human (Bottom)
                        Rect.fromLTWH(
                          74,
                          tableH - bottomRimH - humanBandH,
                          tableW - 148,
                          humanBandH,
                        ),
                        // Left AI
                        Rect.fromLTWH(27, 48, sideBandDepth, tableH - 108),
                        // Right AI
                        Rect.fromLTWH(
                          tableW - 27 - sideBandDepth,
                          48,
                          sideBandDepth,
                          tableH - 108,
                        ),
                      ],
                      deckSlots: [
                        // Top AI (Seat 2, portrait)
                        const Rect.fromLTWH(36, 4, 26, 36),
                        // Right AI (Seat 3, landscape)
                        Rect.fromLTWH(tableW - 70, 10, 40, 27),
                        // Left AI (Seat 1, landscape)
                        Rect.fromLTWH(28, tableH - 42, 40, 27),
                        // Human (Seat 0, portrait)
                        Rect.fromLTWH(tableW - 67, tableH - 54, 35, 48),
                      ],
                    ),
                  );
                },
              ),
            ),

            // 2. Rim Status Strips (Station Number Badge + Blessing Button + 10-pip Carrot HP + Starter Flag)
            Positioned(
              left: tableLeft + tableW * 0.16,
              top: tableTop + 4,
              width: tableW * 0.68,
              child: Center(
                child: _HorizontalRimStatus(
                  player: topAi,
                  stationCode: TabletopBoard.stationMeta[2].$1,
                  stationColor: TabletopBoard.stationMeta[2].$2,
                  maxHp: gameState.config.maxHp,
                  isStarter: gameState.startingPlayerIndex == topAi.seatIndex,
                  onTapBlessings: () => openInfo(topAi, PlayerInfoTab.blessings),
                ),
              ),
            ),
            Positioned(
              left: tableLeft + tableW * 0.14,
              top: tableTop + tableH - 24,
              width: tableW * 0.72,
              child: Center(
                child: _HorizontalRimStatus(
                  player: human,
                  stationCode: TabletopBoard.stationMeta[0].$1,
                  stationColor: TabletopBoard.stationMeta[0].$2,
                  maxHp: gameState.config.maxHp,
                  isStarter: gameState.startingPlayerIndex == human.seatIndex,
                  highlight: true,
                  onTapBlessings: () => openInfo(human, PlayerInfoTab.blessings),
                ),
              ),
            ),
            Positioned(
              left: tableLeft + 6,
              top: tableTop + tableH * 0.13,
              height: tableH * 0.74,
              child: _VerticalRimStatus(
                player: leftAi,
                stationCode: TabletopBoard.stationMeta[1].$1,
                stationColor: TabletopBoard.stationMeta[1].$2,
                maxHp: gameState.config.maxHp,
                isStarter: gameState.startingPlayerIndex == leftAi.seatIndex,
                onTapBlessings: () => openInfo(leftAi, PlayerInfoTab.blessings),
              ),
            ),
            Positioned(
              left: tableLeft + tableW - 26,
              top: tableTop + tableH * 0.13,
              height: tableH * 0.74,
              child: _VerticalRimStatus(
                player: rightAi,
                stationCode: TabletopBoard.stationMeta[3].$1,
                stationColor: TabletopBoard.stationMeta[3].$2,
                maxHp: gameState.config.maxHp,
                isStarter: gameState.startingPlayerIndex == rightAi.seatIndex,
                onTapBlessings: () => openInfo(rightAi, PlayerInfoTab.blessings),
              ),
            ),

            // 3. Four Corner Deck Stacks — each on the player's RIGHT hand,
            // rotated radially outward so card back bottoms face each player:
            // Seat 0 (Bottom/Human): 0°, Seat 1 (Left): 90° CW, Seat 2 (Top): 180°, Seat 3 (Right): 270° CW.
            // If drawPile.first is enchanted, display that enchantment's official card back on top!
            Positioned(
              left: tableLeft + 36,
              top: tableTop + 4,
              child: _CornerDeckStack(
                count: topAi.drawPile.length,
                alive: topAi.isAlive,
                quarterTurns: 2,
                animationSpeed: widget.animationSpeed,
                topEnchantment: topAi.drawPile.isEmpty
                    ? null
                    : topAi.drawPile.first.enchantment,
                onTap: () => openInfo(topAi, PlayerInfoTab.deck),
              ),
            ),
            Positioned(
              left: tableLeft + tableW - 70,
              top: tableTop + 10,
              child: _CornerDeckStack(
                count: rightAi.drawPile.length,
                alive: rightAi.isAlive,
                quarterTurns: 3,
                animationSpeed: widget.animationSpeed,
                topEnchantment: rightAi.drawPile.isEmpty
                    ? null
                    : rightAi.drawPile.first.enchantment,
                onTap: () => openInfo(rightAi, PlayerInfoTab.deck),
              ),
            ),
            Positioned(
              left: tableLeft + 28,
              top: tableTop + tableH - 42,
              child: _CornerDeckStack(
                count: leftAi.drawPile.length,
                alive: leftAi.isAlive,
                quarterTurns: 1,
                animationSpeed: widget.animationSpeed,
                topEnchantment: leftAi.drawPile.isEmpty
                    ? null
                    : leftAi.drawPile.first.enchantment,
                onTap: () => openInfo(leftAi, PlayerInfoTab.deck),
              ),
            ),
            Positioned(
              left: tableLeft + tableW - 67,
              top: tableTop + tableH - 54,
              child: _CornerDeckStack(
                count: human.drawPile.length,
                alive: human.isAlive,
                isHuman: true,
                quarterTurns: 0,
                animationSpeed: widget.animationSpeed,
                topEnchantment: human.drawPile.isEmpty
                    ? null
                    : human.drawPile.first.enchantment,
                onTap: () => openInfo(human, PlayerInfoTab.deck),
              ),
            ),

            // 4. Four Unified Adaptive Stacked Hand Zones (up to 15 cards -> smooth 2-row fan!)
            Positioned(
              left: tableLeft + 74,
              top: tableTop + topRimH,
              width: tableW - 148,
              height: topBandH,
              child: AnimatedBuilder(
                animation: _destroyController,
                builder: (_, _) => _AdaptiveStackedHand(
                  player: topAi,
                  cards: visualTopHand,
                  cardWidth: topCardW,
                  cardHeight: topCardH,
                  animationSpeed: widget.animationSpeed,
                  hiddenCardId: _hiddenCardIdFor(topAi.id),
                  stagedCardId: _pendingRetrospectCardFor(topAi)?.id,
                  visualEnchantmentOverrides: _preConsumeEnchantments,
                  destroyProgressForCard: _destroyProgressForCard,
                ),
              ),
            ),
            Positioned(
              left: tableLeft + 74,
              top: tableTop + tableH - bottomRimH - humanBandH,
              width: tableW - 148,
              height: humanBandH,
              child: AnimatedBuilder(
                animation: _destroyController,
                builder: (_, _) => _AdaptiveStackedHand(
                  player: human,
                  cards: visualHumanHand,
                  cardWidth: humanCardW,
                  cardHeight: humanCardH,
                  isHuman: true,
                  animationSpeed: widget.animationSpeed,
                  hideEmptyPlaceholder: () {
                    final s = resolveSeatStatus(human, gameState);
                    return s != SeatStatusKind.none &&
                        s != SeatStatusKind.eliminated;
                  }(),
                  hiddenCardId: _hiddenCardIdFor(human.id),
                  stagedCardId: _pendingRetrospectCardFor(human)?.id,
                  visualEnchantmentOverrides: _preConsumeEnchantments,
                  destroyProgressForCard: _destroyProgressForCard,
                ),
              ),
            ),
            Positioned(
              left: tableLeft + 27,
              top: tableTop + 48,
              width: sideBandDepth,
              height: tableH - 108,
              child: RotatedBox(
                quarterTurns: 1,
                child: AnimatedBuilder(
                  animation: _destroyController,
                  builder: (_, _) => _AdaptiveStackedHand(
                    player: leftAi,
                    cards: visualLeftHand,
                    cardWidth: sideCardW,
                    cardHeight: sideCardH,
                    alignSingleRowToBottom: true,
                    animationSpeed: widget.animationSpeed,
                    hiddenCardId: _hiddenCardIdFor(leftAi.id),
                    stagedCardId: _pendingRetrospectCardFor(leftAi)?.id,
                    visualEnchantmentOverrides: _preConsumeEnchantments,
                    destroyProgressForCard: _destroyProgressForCard,
                  ),
                ),
              ),
            ),
            Positioned(
              left: tableLeft + tableW - 27 - sideBandDepth,
              top: tableTop + 48,
              width: sideBandDepth,
              height: tableH - 108,
              child: RotatedBox(
                quarterTurns: 3,
                child: AnimatedBuilder(
                  animation: _destroyController,
                  builder: (_, _) => _AdaptiveStackedHand(
                    player: rightAi,
                    cards: visualRightHand,
                    cardWidth: sideCardW,
                    cardHeight: sideCardH,
                    alignSingleRowToBottom: true,
                    animationSpeed: widget.animationSpeed,
                    hiddenCardId: _hiddenCardIdFor(rightAi.id),
                    stagedCardId: _pendingRetrospectCardFor(rightAi)?.id,
                    visualEnchantmentOverrides: _preConsumeEnchantments,
                    destroyProgressForCard: _destroyProgressForCard,
                  ),
                ),
              ),
            ),

            // 5. Central Graphite Dial Liquid-Fill Progress Score Meters
            Positioned(
              left: centerX - 35,
              top: centerY - ringRadius * 0.61 - 21,
              width: 70,
              child: _CenterScoreNode(
                player: topAi,
                gameState: gameState,
                compact: true,
                animationSpeed: widget.animationSpeed,
                isHighlighted: isPointerActive &&
                    gameState.activePointerSeatIndex == topAi.seatIndex,
              ),
            ),
            Positioned(
              left: centerX - 38,
              top: centerY + ringRadius * 0.59 - 23,
              width: 76,
              child: _CenterScoreNode(
                player: human,
                gameState: gameState,
                isHuman: true,
                animationSpeed: widget.animationSpeed,
                isHighlighted: isPointerActive &&
                    gameState.activePointerSeatIndex == human.seatIndex,
              ),
            ),
            Positioned(
              left: centerX - ringRadius * 0.59 - 31,
              top: centerY - 21,
              width: 62,
              child: _CenterScoreNode(
                player: leftAi,
                gameState: gameState,
                compact: true,
                animationSpeed: widget.animationSpeed,
                isHighlighted: isPointerActive &&
                    gameState.activePointerSeatIndex == leftAi.seatIndex,
              ),
            ),
            Positioned(
              left: centerX + ringRadius * 0.59 - 31,
              top: centerY - 21,
              width: 62,
              child: _CenterScoreNode(
                player: rightAi,
                gameState: gameState,
                compact: true,
                animationSpeed: widget.animationSpeed,
                isHighlighted: isPointerActive &&
                    gameState.activePointerSeatIndex == rightAi.seatIndex,
              ),
            ),

            // 5.5. Upright Horizontal Seat Status Badges (above hands, below flight/consume overlays)
            for (final (seatPlayer, handRect) in [
              (
                topAi,
                Rect.fromLTWH(
                  tableLeft + 74,
                  tableTop + topRimH,
                  tableW - 148,
                  topBandH,
                ),
              ),
              (
                human,
                Rect.fromLTWH(
                  tableLeft + 74,
                  tableTop + tableH - bottomRimH - humanBandH,
                  tableW - 148,
                  humanBandH,
                ),
              ),
              (
                leftAi,
                Rect.fromLTWH(
                  tableLeft + 27,
                  tableTop + 48,
                  sideBandDepth,
                  tableH - 108,
                ),
              ),
              (
                rightAi,
                Rect.fromLTWH(
                  tableLeft + tableW - 27 - sideBandDepth,
                  tableTop + 48,
                  sideBandDepth,
                  tableH - 108,
                ),
              ),
            ])
              if (resolveSeatStatus(seatPlayer, gameState) !=
                      SeatStatusKind.none &&
                  resolveSeatStatus(seatPlayer, gameState) !=
                      SeatStatusKind.eliminated)
                Positioned(
                  left: handRect.center.dx - 42,
                  top: handRect.center.dy - 14,
                  width: 84,
                  height: 28,
                  child: IgnorePointer(
                    child: Center(
                      child: _SeatStatusBadge(
                        status: resolveSeatStatus(seatPlayer, gameState),
                      ),
                    ),
                  ),
                ),

            // 6. Active Card Deal Flight Overlay (parabolic arc + mid-air flip from right-hand deck!)
            if (_activeFlight != null)
              _buildFlyingCardLayer(
                flight: _activeFlight!,
                gameState: gameState,
                tableLeft: tableLeft,
                tableTop: tableTop,
                tableW: tableW,
                tableH: tableH,
                topRimH: topRimH,
                bottomRimH: bottomRimH,
                topCardW: topCardW,
                topCardH: topCardH,
                humanCardW: humanCardW,
                humanCardH: humanCardH,
                sideCardW: sideCardW,
                sideCardH: sideCardH,
                topBandH: topBandH,
                humanBandH: humanBandH,
                sideBandDepth: sideBandDepth,
                tableCenter: Offset(centerX, centerY),
              ),

            // 7. One-Shot Enchantment Consume Flip Overlay (黄金 / 王国: lift -> flip back -> hold -> flip plain!)
            if (_activeConsumeCardId != null &&
                _activeConsumeSeatIndex != null &&
                _activeConsumeEnchantment != null)
              _buildConsumeFlipLayer(
                cardId: _activeConsumeCardId!,
                seatIndex: _activeConsumeSeatIndex!,
                enchantment: _activeConsumeEnchantment!,
                gameState: gameState,
                tableLeft: tableLeft,
                tableTop: tableTop,
                tableW: tableW,
                tableH: tableH,
                topRimH: topRimH,
                bottomRimH: bottomRimH,
                topCardW: topCardW,
                topCardH: topCardH,
                humanCardW: humanCardW,
                humanCardH: humanCardH,
                sideCardW: sideCardW,
                sideCardH: sideCardH,
                topBandH: topBandH,
                humanBandH: humanBandH,
                sideBandDepth: sideBandDepth,
              ),

            // 8. Round Discard Overlay (通用本轮弃置如裁军 + 回溯专属翻面退场变体)
            if (_activeDiscard != null)
              _buildDiscardLayer(
                discard: _activeDiscard!,
                gameState: gameState,
                tableLeft: tableLeft,
                tableTop: tableTop,
                tableW: tableW,
                tableH: tableH,
                topRimH: topRimH,
                bottomRimH: bottomRimH,
                topCardW: topCardW,
                topCardH: topCardH,
                humanCardW: humanCardW,
                humanCardH: humanCardH,
                sideCardW: sideCardW,
                sideCardH: sideCardH,
                topBandH: topBandH,
                humanBandH: humanBandH,
                sideBandDepth: sideBandDepth,
              ),
          ],
        );
      },
    );
  }

  String? _hiddenCardIdFor(String playerId) {
    if (_activeFlight?.playerId == playerId) return _activeFlight!.card.id;
    if (_activeDiscard?.playerId == playerId) return _activeDiscard!.card.id;
    if (_activeConsumeCardId != null &&
        _activeConsumeSeatIndex != null &&
        widget.gameState.players[_activeConsumeSeatIndex!].id == playerId) {
      return _activeConsumeCardId;
    }
    return null;
  }

  Widget _buildDiscardLayer({
    required _PendingDiscardCard discard,
    required GameState gameState,
    required double tableLeft,
    required double tableTop,
    required double tableW,
    required double tableH,
    required double topRimH,
    required double bottomRimH,
    required double topCardW,
    required double topCardH,
    required double humanCardW,
    required double humanCardH,
    required double sideCardW,
    required double sideCardH,
    required double topBandH,
    required double humanBandH,
    required double sideBandDepth,
  }) {
    final player = gameState.players[discard.seatIndex];
    final visualHand = _visualHandFor(player);
    final cardIdx = visualHand.indexWhere((c) => c.id == discard.card.id);
    if (cardIdx < 0) return const SizedBox.shrink();

    final total = visualHand.length;
    late final Offset slotCenter;
    late final Offset deckCenter;
    late final Offset inwardDir;
    late final double targetW;
    late final double targetH;
    late final double angle;

    switch (discard.seatIndex) {
      case 0: // Human bottom
        deckCenter = Offset(tableLeft + tableW - 49.5, tableTop + tableH - 30);
        inwardDir = const Offset(0, -1);
        final handLeft = tableLeft + 74;
        final handTop = tableTop + tableH - bottomRimH - humanBandH;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: tableW - 148,
          maxH: humanBandH,
          cardWidth: humanCardW,
          cardHeight: humanCardH,
          isHuman: true,
          alignSingleRowToBottom: false,
        );
        slotCenter = Offset(handLeft + p.center.dx, handTop + p.center.dy);
        targetW = p.width;
        targetH = p.height;
        angle = 0.0;
        break;
      case 1: // Left AI
        deckCenter = Offset(tableLeft + 48, tableTop + tableH - 28.5);
        inwardDir = const Offset(1, 0);
        final handLeft = tableLeft + 27;
        final handTop = tableTop + 48;
        final handW = sideBandDepth;
        final handH = tableH - 108;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: handH,
          maxH: handW,
          cardWidth: sideCardW,
          cardHeight: sideCardH,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        slotCenter =
            Offset(handLeft + (handW - p.center.dy), handTop + p.center.dx);
        targetW = p.width;
        targetH = p.height;
        angle = math.pi / 2;
        break;
      case 2: // Top AI
        deckCenter = Offset(tableLeft + 49, tableTop + 22);
        inwardDir = const Offset(0, 1);
        final handLeft = tableLeft + 74;
        final handTop = tableTop + topRimH;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: tableW - 148,
          maxH: topBandH,
          cardWidth: topCardW,
          cardHeight: topCardH,
          isHuman: false,
          alignSingleRowToBottom: false,
        );
        slotCenter = Offset(handLeft + p.center.dx, handTop + p.center.dy);
        targetW = p.width;
        targetH = p.height;
        angle = 0.0;
        break;
      default: // Right AI
        deckCenter = Offset(tableLeft + tableW - 50, tableTop + 23.5);
        inwardDir = const Offset(-1, 0);
        final handLeft = tableLeft + tableW - 27 - sideBandDepth;
        final handTop = tableTop + 48;
        final handW = sideBandDepth;
        final handH = tableH - 108;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: handH,
          maxH: handW,
          cardWidth: sideCardW,
          cardHeight: sideCardH,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        slotCenter =
            Offset(handLeft + p.center.dy, handTop + (handH - p.center.dx));
        targetW = p.width;
        targetH = p.height;
        angle = -math.pi / 2;
        break;
    }

    final isRetrospect = discard.isRetrospect;
    final accent = isRetrospect
        ? EndfieldColors.enchantmentColor(CardEnchantment.retrospect)
        : EndfieldColors.dialDark;

    return AnimatedBuilder(
      animation: _discardController,
      builder: (context, _) {
        final t = _discardController.value;

        late final Offset pos;
        late final double scale;
        late final double flipScaleX;
        late final double rot;
        late final double opacity;
        late final bool faceUp;
        double ringProgress = 0.0;

        if (isRetrospect) {
          // 附术·回溯: 0.00..0.28 lift + slate halo | 0.28..0.58 flip to retrospect back + inward ring | 0.58..1.00 retract & fade
          final liftT =
              t < 0.28 ? Curves.easeOutCubic.transform(t / 0.28) : 1.0;
          final liftedPos = slotCenter + inwardDir * (14.0 * liftT);
          final retractT = t >= 0.58
              ? Curves.easeInCubic.transform((t - 0.58) / 0.42)
              : 0.0;

          pos = Offset.lerp(liftedPos, deckCenter, 0.42 * retractT)!;
          scale = (1.0 + 0.12 * liftT) * (1.0 - 0.44 * retractT);
          rot = angle;
          opacity = (1.0 - retractT).clamp(0.0, 1.0);

          if (t < 0.28) {
            faceUp = true;
            flipScaleX = 1.0;
          } else if (t < 0.58) {
            final u = (t - 0.28) / 0.30;
            ringProgress = u;
            if (u < 0.5) {
              faceUp = true;
              flipScaleX = (1.0 - u * 2.0).clamp(0.06, 1.0);
            } else {
              faceUp = false;
              flipScaleX = ((u - 0.5) * 2.0).clamp(0.06, 1.0);
            }
          } else {
            faceUp = false;
            flipScaleX = 1.0;
          }
        } else {
          // Generic round discard (e.g. 裁军): 0.00..0.30 micro-lift + charcoal '弃' | 0.30..1.00 gentle slide & fade
          final liftT =
              t < 0.30 ? Curves.easeOutCubic.transform(t / 0.30) : 1.0;
          final slideT = t >= 0.30
              ? Curves.easeInCubic.transform((t - 0.30) / 0.70)
              : 0.0;
          final tangentDir = Offset(-inwardDir.dy, inwardDir.dx);
          pos = slotCenter +
              inwardDir * (10.0 * liftT + 14.0 * slideT) -
              tangentDir * (14.0 * slideT);
          scale = (1.0 + 0.08 * liftT) * (1.0 - 0.34 * slideT);
          flipScaleX = 1.0;
          rot = angle - 0.16 * slideT;
          opacity = (1.0 - slideT).clamp(0.0, 1.0);
          faceUp = true;
        }

        final showBadge = t >= 0.08 && t <= 0.85;

        return Positioned(
          left: pos.dx - targetW / 2,
          top: pos.dy - targetH / 2,
          width: targetW,
          height: targetH,
          child: IgnorePointer(
            child: Opacity(
              opacity: opacity,
              child: Transform.rotate(
                angle: rot,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    if (isRetrospect && ringProgress > 0.0)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _RetrospectDiscardRingPainter(
                            progress: ringProgress,
                            color: accent,
                          ),
                        ),
                      ),
                    Transform.scale(
                      scaleX: scale * flipScaleX,
                      scaleY: scale,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3.0),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(
                                alpha: isRetrospect ? 0.55 : 0.30,
                              ),
                              blurRadius: isRetrospect ? 12 : 8,
                              spreadRadius: isRetrospect ? 1.2 : 0.4,
                            ),
                          ],
                        ),
                        child: PlayingCardWidget(
                          card: discard.card,
                          faceUp: faceUp,
                          backEnchantment: isRetrospect
                              ? CardEnchantment.retrospect
                              : discard.card.enchantment,
                          width: targetW,
                          height: targetH,
                        ),
                      ),
                    ),
                    if (showBadge)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4.5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: EndfieldColors.dialDark.withValues(alpha: 0.92),
                          border: Border.all(
                            color: isRetrospect
                                ? const Color(0xFFB5C4D4)
                                : EndfieldColors.borderBright,
                            width: 0.9,
                          ),
                        ),
                        child: Text(
                          isRetrospect ? '回溯' : '弃',
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildConsumeFlipLayer({
    required String cardId,
    required int seatIndex,
    required CardEnchantment enchantment,
    required GameState gameState,
    required double tableLeft,
    required double tableTop,
    required double tableW,
    required double tableH,
    required double topRimH,
    required double bottomRimH,
    required double topCardW,
    required double topCardH,
    required double humanCardW,
    required double humanCardH,
    required double sideCardW,
    required double sideCardH,
    required double topBandH,
    required double humanBandH,
    required double sideBandDepth,
  }) {
    final player = gameState.players[seatIndex];
    final visualHand = _visualHandFor(player);
    final cardIdx = visualHand.indexWhere((c) => c.id == cardId);
    if (cardIdx < 0) return const SizedBox.shrink();

    final rawCard = visualHand[cardIdx];
    final enchantedCard = rawCard.copyWith(enchantment: enchantment);
    final plainCard = rawCard.copyWith(clearEnchantment: true);
    final accent = EndfieldColors.enchantmentColor(enchantment);

    final total = visualHand.length;
    late final Offset slotCenter;
    late final Offset showcaseCenter;
    late final double targetW;
    late final double targetH;
    late final double angle;

    switch (seatIndex) {
      case 0: // Human bottom
        final handLeft = tableLeft + 74;
        final handTop = tableTop + tableH - bottomRimH - humanBandH;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: tableW - 148,
          maxH: humanBandH,
          cardWidth: humanCardW,
          cardHeight: humanCardH,
          isHuman: true,
          alignSingleRowToBottom: false,
        );
        slotCenter = Offset(handLeft + p.center.dx, handTop + p.center.dy);
        showcaseCenter = Offset(tableLeft + tableW / 2, handTop + humanBandH / 2 - 20);
        targetW = p.width;
        targetH = p.height;
        angle = 0.0;
        break;
      case 1: // Left AI
        final handLeft = tableLeft + 27;
        final handTop = tableTop + 48;
        final handW = sideBandDepth;
        final handH = tableH - 108;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: handH,
          maxH: handW,
          cardWidth: sideCardW,
          cardHeight: sideCardH,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        slotCenter = Offset(handLeft + (handW - p.center.dy), handTop + p.center.dx);
        showcaseCenter = Offset(handLeft + handW / 2 + 22, tableTop + tableH / 2);
        targetW = p.width;
        targetH = p.height;
        angle = math.pi / 2;
        break;
      case 2: // Top AI
        final handLeft = tableLeft + 74;
        final handTop = tableTop + topRimH;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: tableW - 148,
          maxH: topBandH,
          cardWidth: topCardW,
          cardHeight: topCardH,
          isHuman: false,
          alignSingleRowToBottom: false,
        );
        slotCenter = Offset(handLeft + p.center.dx, handTop + p.center.dy);
        showcaseCenter = Offset(tableLeft + tableW / 2, handTop + topBandH / 2 + 20);
        targetW = p.width;
        targetH = p.height;
        angle = 0.0;
        break;
      default: // Right AI
        final handLeft = tableLeft + tableW - 27 - sideBandDepth;
        final handTop = tableTop + 48;
        final handW = sideBandDepth;
        final handH = tableH - 108;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: handH,
          maxH: handW,
          cardWidth: sideCardW,
          cardHeight: sideCardH,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        slotCenter = Offset(handLeft + p.center.dy, handTop + (handH - p.center.dx));
        showcaseCenter = Offset(handLeft + handW / 2 - 22, tableTop + tableH / 2);
        targetW = p.width;
        targetH = p.height;
        angle = -math.pi / 2;
        break;
    }

    return AnimatedBuilder(
      animation: _consumeController,
      builder: (context, _) {
        final t = _consumeController.value;
        final double posFactor;
        if (t < 0.24) {
          posFactor = Curves.easeOutCubic.transform(t / 0.24);
        } else if (t > 0.78) {
          posFactor = 1.0 - Curves.easeInCubic.transform((t - 0.78) / 0.22);
        } else {
          posFactor = 1.0;
        }

        final pos = Offset.lerp(slotCenter, showcaseCenter, posFactor)!;
        final scale = 1.0 + 0.30 * posFactor;

        double flipScaleX = 1.0;
        bool showBack = false;
        bool consumedFace = false;

        if (t >= 0.24 && t < 0.38) {
          flipScaleX = (1.0 - (t - 0.24) / 0.14).clamp(0.05, 1.0);
        } else if (t >= 0.38 && t < 0.64) {
          showBack = true;
          flipScaleX = ((t - 0.38) / 0.10).clamp(0.05, 1.0);
        } else if (t >= 0.64 && t < 0.78) {
          consumedFace = true;
          final u = (t - 0.64) / 0.14;
          if (u < 0.5) {
            showBack = true;
            flipScaleX = (1.0 - u * 2.0).clamp(0.05, 1.0);
          } else {
            showBack = false;
            flipScaleX = ((u - 0.5) * 2.0).clamp(0.05, 1.0);
          }
        } else if (t >= 0.78) {
          consumedFace = true;
        }

        final haloPulse = showBack ? 0.55 + 0.45 * math.sin((t - 0.38) / 0.26 * math.pi) : 0.35;

        return Positioned(
          left: pos.dx - targetW / 2,
          top: pos.dy - targetH / 2,
          width: targetW,
          height: targetH,
          child: IgnorePointer(
            child: Transform.rotate(
              angle: angle,
              child: Transform.scale(
                scaleX: scale * flipScaleX,
                scaleY: scale,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3.0),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: haloPulse * posFactor),
                        blurRadius: 12 * posFactor + 3,
                        spreadRadius: showBack ? 1.5 : 0.5,
                      ),
                    ],
                  ),
                  child: PlayingCardWidget(
                    card: consumedFace ? plainCard : enchantedCard,
                    faceUp: !showBack,
                    backEnchantment: enchantment,
                    width: targetW,
                    height: targetH,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFlyingCardLayer({
    required _FlyingDealCard flight,
    required GameState gameState,
    required double tableLeft,
    required double tableTop,
    required double tableW,
    required double tableH,
    required double topRimH,
    required double bottomRimH,
    required double topCardW,
    required double topCardH,
    required double humanCardW,
    required double humanCardH,
    required double sideCardW,
    required double sideCardH,
    required double topBandH,
    required double humanBandH,
    required double sideBandDepth,
    required Offset tableCenter,
  }) {
    final player = gameState.players[flight.seatIndex];
    final visualHand = _visualHandFor(player);
    final cardIdx = visualHand.indexWhere((c) => c.id == flight.card.id);
    if (cardIdx < 0) return const SizedBox.shrink();

    final int total = visualHand.length;
    late final Offset startCenter;
    late final Offset endCenter;
    late final double targetW;
    late final double targetH;
    late final double targetAngle;

    switch (flight.seatIndex) {
      case 0: // Human (Bottom) — portrait deck at bottom-right
        startCenter = Offset(tableLeft + tableW - 49.5, tableTop + tableH - 30);
        final handLeft = tableLeft + 74;
        final handTop = tableTop + tableH - bottomRimH - humanBandH;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: tableW - 148,
          maxH: humanBandH,
          cardWidth: humanCardW,
          cardHeight: humanCardH,
          isHuman: true,
          alignSingleRowToBottom: false,
        );
        endCenter = Offset(handLeft + p.center.dx, handTop + p.center.dy);
        targetW = p.width;
        targetH = p.height;
        targetAngle = 0.0;
        break;
      case 1: // Left AI — landscape deck at bottom-left, hand rotated 90° CW
        startCenter = Offset(tableLeft + 48, tableTop + tableH - 28.5);
        final handLeft = tableLeft + 27;
        final handTop = tableTop + 48;
        final handW = sideBandDepth;
        final handH = tableH - 108;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: handH,
          maxH: handW,
          cardWidth: sideCardW,
          cardHeight: sideCardH,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        // 90° CW map: (cx, cy) -> (handW - cy, cx)
        endCenter = Offset(
          handLeft + (handW - p.center.dy),
          handTop + p.center.dx,
        );
        targetW = p.width;
        targetH = p.height;
        targetAngle = math.pi / 2;
        break;
      case 2: // Top AI — portrait deck at top-left (180° rotated)
        startCenter = Offset(tableLeft + 49, tableTop + 22);
        final handLeft = tableLeft + 74;
        final handTop = tableTop + topRimH;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: tableW - 148,
          maxH: topBandH,
          cardWidth: topCardW,
          cardHeight: topCardH,
          isHuman: false,
          alignSingleRowToBottom: false,
        );
        endCenter = Offset(handLeft + p.center.dx, handTop + p.center.dy);
        targetW = p.width;
        targetH = p.height;
        targetAngle = 0.0;
        break;
      default: // Right AI (seat 3) — landscape deck at top-right, hand rotated 270° CW
        startCenter = Offset(tableLeft + tableW - 50, tableTop + 23.5);
        final handLeft = tableLeft + tableW - 27 - sideBandDepth;
        final handTop = tableTop + 48;
        final handW = sideBandDepth;
        final handH = tableH - 108;
        final p = _computeHandCardPlacement(
          index: cardIdx,
          totalCount: total,
          maxW: handH,
          maxH: handW,
          cardWidth: sideCardW,
          cardHeight: sideCardH,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        // 270° CW map: (cx, cy) -> (cy, handH - cx)
        endCenter = Offset(
          handLeft + p.center.dy,
          handTop + (handH - p.center.dx),
        );
        targetW = p.width;
        targetH = p.height;
        targetAngle = -math.pi / 2;
        break;
    }

    // Pull Bezier midpoint gently toward table center for a natural table-skim curve.
    final mid = Offset.lerp(startCenter, endCenter, 0.5)!;
    final controlPoint = Offset.lerp(mid, tableCenter, 0.20)!;
    final startAngle = targetAngle + (flight.seatIndex.isEven ? 0.22 : -0.22);

    return AnimatedBuilder(
      animation: _flightController,
      builder: (context, _) {
        final rawT = _flightController.value;
        final t = Curves.easeOutCubic.transform(rawT);
        final inv = 1.0 - t;
        final pos = Offset(
          inv * inv * startCenter.dx +
              2 * inv * t * controlPoint.dx +
              t * t * endCenter.dx,
          inv * inv * startCenter.dy +
              2 * inv * t * controlPoint.dy +
              t * t * endCenter.dy,
        );

        // Quick face-down -> face-up mid-air flip during first 26% of flight!
        const flipPoint = 0.26;
        final bool showFace = rawT >= flipPoint;
        final double flipScaleX = rawT < flipPoint
            ? (1.0 - (rawT / flipPoint)).clamp(0.08, 1.0)
            : ((rawT - flipPoint) / 0.22).clamp(0.08, 1.0);

        // Lift scale: 0.64 -> subtle 1.05 pop -> 1.0 crisp touch-down
        final double scale = t < 0.78
            ? 0.64 + (t / 0.78) * 0.41
            : 1.05 - ((t - 0.78) / 0.22) * 0.05;
        final double angle = startAngle + (targetAngle - startAngle) * t;
        final double airHeight = math.sin(math.pi * t);

        return Positioned(
          left: pos.dx - targetW / 2,
          top: pos.dy - targetH / 2,
          width: targetW,
          height: targetH,
          child: IgnorePointer(
            child: Transform.rotate(
              angle: angle,
              child: Transform.scale(
                scaleX: scale * flipScaleX,
                scaleY: scale,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Color.fromARGB(
                          (airHeight * 75).round(),
                          10,
                          16,
                          24,
                        ),
                        blurRadius: 4 + airHeight * 12,
                        offset: Offset(0, 2 + airHeight * 6),
                      ),
                    ],
                  ),
                  child: PlayingCardWidget(
                    card: flight.card,
                    faceUp: showFace,
                    backEnchantment: flight.backEnchantment,
                    width: targetW,
                    height: targetH,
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

class _TabletopPainter extends CustomPainter {
  const _TabletopPainter({
    required this.ringDiameter,
    required this.dialCenterYOffset,
    required this.pointerAngle,
    required this.isActivePhase,
    required this.handMats,
    required this.deckSlots,
  });

  final double ringDiameter;
  final double dialCenterYOffset;
  final double pointerAngle;
  final bool isActivePhase;
  final List<Rect> handMats;
  final List<Rect> deckSlots;

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    double dash = 4.0,
    double gap = 3.5,
  }) {
    final delta = end - start;
    final len = delta.distance;
    if (len <= 0.1) return;
    final dir = delta / len;
    double dist = 0;
    while (dist < len) {
      final segEnd = math.min(dist + dash, len);
      canvas.drawLine(start + dir * dist, start + dir * segEnd, paint);
      dist += dash + gap;
    }
  }

  void _drawDashedRRect(
    Canvas canvas,
    RRect rrect,
    Paint paint, {
    double dash = 4.0,
    double gap = 3.0,
  }) {
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final segEnd = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, segEnd), paint);
        dist += dash + gap;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outerRect = Offset.zero & size;
    final innerRect = Rect.fromLTWH(5, 5, size.width - 10, size.height - 10);
    final center = Offset(size.width / 2, size.height / 2 + dialCenterYOffset);
    final radius = ringDiameter / 2;

    // 1. Soft architectural elevation shadow & outer chassis plate
    canvas.drawRect(
      outerRect.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x1C152331)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawRect(outerRect, Paint()..color = const Color(0xFFEAECE9));
    canvas.drawRect(innerRect, Paint()..color = const Color(0xFFFAFAF8));

    // 2. Architectural Blueprint Floor (clipped strictly inside innerRect)
    canvas.save();
    canvas.clipRect(innerRect);

    // 2a. Whisper-light precision drafting dot matrix
    final dotPaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.055);
    const dotStep = 16.0;
    for (double y = innerRect.top + 8; y < innerRect.bottom; y += dotStep) {
      for (double x = innerRect.left + 8; x < innerRect.right; x += dotStep) {
        canvas.drawCircle(Offset(x, y), 0.75, dotPaint);
      }
    }

    // 2b. Subtle concentric blueprint locator rings radiating from dial center
    final locatorRingPaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    canvas.drawCircle(center, radius + 28, locatorRingPaint);
    canvas.drawCircle(center, radius + 68, locatorRingPaint);

    // 2c. Four 45° diagonal dashed sightlines connecting dial to corners
    final sightlinePaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.085)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final outerSightLen = math.max(size.width, size.height) * 0.44;
    for (int i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * (math.pi / 2);
      final dir = Offset(math.cos(a), math.sin(a));
      _drawDashedLine(
        canvas,
        center + dir * (radius + 11),
        center + dir * outerSightLen,
        sightlinePaint,
        dash: 5.0,
        gap: 4.5,
      );
    }

    // 2d. Four soft recessed card-zone mat trays (behind hands)
    final matFillPaint = Paint()..color = const Color(0xFFF1F3EF);
    final matStrokePaint = Paint()
      ..color = const Color(0xFFD9DEE2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final humanAccentPaint = Paint()
      ..color = EndfieldColors.yellow.withValues(alpha: 0.75)
      ..strokeWidth = 1.6;
    for (int i = 0; i < handMats.length; i++) {
      final matRect = handMats[i].inflate(4.0).intersect(innerRect.deflate(2));
      final rrect = RRect.fromRectAndRadius(matRect, const Radius.circular(3.0));
      canvas.drawRRect(rrect, matFillPaint);
      canvas.drawRRect(rrect, matStrokePaint);

      // Tiny corner ticks on each tray for precision drafting polish
      final tickPaint = Paint()
        ..color = const Color(0xFF9AA4AF)
        ..strokeWidth = 1.0;
      const t = 4.5;
      // Top-left & bottom-right micro ticks
      canvas.drawLine(matRect.topLeft, matRect.topLeft + const Offset(t, 0), tickPaint);
      canvas.drawLine(matRect.topLeft, matRect.topLeft + const Offset(0, t), tickPaint);
      canvas.drawLine(
        matRect.bottomRight,
        matRect.bottomRight - const Offset(t, 0),
        tickPaint,
      );
      canvas.drawLine(
        matRect.bottomRight,
        matRect.bottomRight - const Offset(0, t),
        tickPaint,
      );

      // Subtle yellow baseline marking the human player's home tray
      if (i == 1) {
        canvas.drawLine(
          Offset(matRect.left + 12, matRect.bottom),
          Offset(matRect.right - 12, matRect.bottom),
          humanAccentPaint,
        );
      }
    }

    // 2e. Dashed deck drop-zone frames under all 4 corner decks
    final deckSlotFill = Paint()..color = const Color(0xFFECEDE9);
    final deckSlotDash = Paint()
      ..color = const Color(0xFFB3BCC5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    for (final slot in deckSlots) {
      final rect = slot.inflate(2.5);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3.5));
      canvas.drawRRect(rrect, deckSlotFill);
      _drawDashedRRect(canvas, rrect, deckSlotDash, dash: 3.5, gap: 2.5);
    }

    // 2f. Subtle inner-corner L-brackets & tiny drafting crosshairs
    final bracketPaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const bLen = 10.0;
    const bOff = 4.0;
    final tl = innerRect.topLeft + const Offset(bOff, bOff);
    final tr = innerRect.topRight + const Offset(-bOff, bOff);
    final bl = innerRect.bottomLeft + const Offset(bOff, -bOff);
    final br = innerRect.bottomRight + const Offset(-bOff, -bOff);
    canvas.drawLine(tl, tl + const Offset(bLen, 0), bracketPaint);
    canvas.drawLine(tl, tl + const Offset(0, bLen), bracketPaint);
    canvas.drawLine(tr, tr + const Offset(-bLen, 0), bracketPaint);
    canvas.drawLine(tr, tr + const Offset(0, bLen), bracketPaint);
    canvas.drawLine(bl, bl + const Offset(bLen, 0), bracketPaint);
    canvas.drawLine(bl, bl + const Offset(0, -bLen), bracketPaint);
    canvas.drawLine(br, br + const Offset(-bLen, 0), bracketPaint);
    canvas.drawLine(br, br + const Offset(0, -bLen), bracketPaint);

    canvas.restore();

    // 3. Outer frame borders & bottom Endfield yellow chassis strip
    canvas.drawRect(
      outerRect,
      Paint()
        ..color = EndfieldColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawRect(
      innerRect,
      Paint()
        ..color = EndfieldColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.22, size.height - 4, size.width * 0.56, 4),
      Paint()..color = EndfieldColors.yellow,
    );

    // 4. Upgraded Center Dial: dual-ring precision bezel + quadrant ticks + dynamic active-seat arc
    canvas.drawCircle(
      center,
      radius + 7,
      Paint()
        ..color = const Color(0x20152331)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    // Outer metallic-drafting bezel collar
    canvas.drawCircle(
      center,
      radius + 5.5,
      Paint()..color = const Color(0xFFDFE3E6),
    );
    canvas.drawCircle(
      center,
      radius + 5.5,
      Paint()
        ..color = const Color(0xFF8C97A3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    // Main graphite dial core
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = EndfieldColors.dialDark,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = EndfieldColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Faint inner compass ring & 4 diagonal quadrant dividers separating the 4 score nodes
    canvas.drawCircle(
      center,
      radius * 0.84,
      Paint()
        ..color = EndfieldColors.dialRule.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7,
    );
    final quadPaint = Paint()
      ..color = EndfieldColors.dialRule.withValues(alpha: 0.45)
      ..strokeWidth = 0.9;
    for (int i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * (math.pi / 2);
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * (radius * 0.25),
        center + Offset(math.cos(a), math.sin(a)) * (radius * 0.84),
        quadPaint,
      );
    }

    // 36 fine perimeter instrument ticks with 4 major cardinal yellow ticks
    final tickPaint = Paint()
      ..color = EndfieldColors.dialRule
      ..strokeWidth = 1.0;
    for (int i = 0; i < 36; i++) {
      final a = (i / 36) * 2 * math.pi;
      final isMajor = i % 9 == 0;
      final r1 = radius - (isMajor ? 8 : 4.5);
      final r2 = radius - 2;
      canvas.drawLine(
        Offset(center.dx + math.cos(a) * r1, center.dy + math.sin(a) * r1),
        Offset(center.dx + math.cos(a) * r2, center.dy + math.sin(a) * r2),
        isMajor
            ? (Paint()
              ..color = EndfieldColors.yellow
              ..strokeWidth = 1.4)
            : tickPaint,
      );
    }

    // Dynamic highlighted bezel arc smoothly tracking pointerAngle!
    const arcSweep = 1.18; // ~68° sector highlight
    final arcColor = isActivePhase
        ? EndfieldColors.yellow
        : const Color(0xFF5CB8CC).withValues(alpha: 0.82);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius + 2.8),
      pointerAngle - arcSweep / 2,
      arcSweep,
      false,
      Paint()
        ..color = arcColor.withValues(alpha: isActivePhase ? 0.32 : 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius + 2.8),
      pointerAngle - arcSweep / 2,
      arcSweep,
      false,
      Paint()
        ..color = arcColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Inner dashed orbit & rotating yellow compass needle
    final innerR = radius * 0.16;
    const segments = 14;
    final dashPaint = Paint()
      ..color = EndfieldColors.yellow.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    for (int i = 0; i < segments; i += 2) {
      final start = (i / segments) * 2 * math.pi;
      final sweep = (1 / segments) * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerR),
        start,
        sweep,
        false,
        dashPaint,
      );
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(pointerAngle);
    final needle = Path()
      ..moveTo(innerR * 0.30, -3.5)
      ..lineTo(innerR * 1.38, 0)
      ..lineTo(innerR * 0.30, 3.5)
      ..close();
    canvas.drawPath(needle, Paint()..color = EndfieldColors.yellow);
    canvas.drawCircle(
      Offset.zero,
      3.5,
      Paint()
        ..color = EndfieldColors.yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TabletopPainter oldDelegate) =>
      oldDelegate.ringDiameter != ringDiameter ||
      oldDelegate.dialCenterYOffset != dialCenterYOffset ||
      oldDelegate.pointerAngle != pointerAngle ||
      oldDelegate.isActivePhase != isActivePhase ||
      !_rectListsEqual(oldDelegate.handMats, handMats) ||
      !_rectListsEqual(oldDelegate.deckSlots, deckSlots);

  static bool _rectListsEqual(List<Rect> a, List<Rect> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _HorizontalRimStatus extends StatelessWidget {
  const _HorizontalRimStatus({
    required this.player,
    required this.stationCode,
    required this.stationColor,
    required this.maxHp,
    required this.isStarter,
    required this.onTapBlessings,
    this.highlight = false,
  });

  final PlayerState player;
  final String stationCode;
  final Color stationColor;
  final int maxHp;
  final bool isStarter;
  final VoidCallback onTapBlessings;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTapBlessings,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: player.isAlive ? stationColor : EndfieldColors.bgSubtle,
              border: Border.all(color: EndfieldColors.ink, width: 1.0),
            ),
            child: Text(
              stationCode,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 5),
        _BlessingIconChip(
          count: player.blessings.length,
          onTap: onTapBlessings,
          highlight: highlight,
        ),
        const SizedBox(width: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < maxHp; i++)
              Container(
                width: highlight ? 9.5 : 7.5,
                height: highlight ? 12 : 9.5,
                margin: const EdgeInsets.symmetric(horizontal: 1.3),
                decoration: BoxDecoration(
                  color: i < player.hp
                      ? EndfieldColors.magenta
                      : const Color(0xFFDCDFD9),
                  border: Border.all(
                    color: i < player.hp
                        ? EndfieldColors.ink
                        : const Color(0xFFB5BCBA),
                    width: 0.7,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 5),
        if (isStarter)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            color: EndfieldColors.yellow,
            child: const Icon(Icons.flag, size: 10, color: EndfieldColors.ink),
          ),
      ],
    );
  }
}

class _VerticalRimStatus extends StatelessWidget {
  const _VerticalRimStatus({
    required this.player,
    required this.stationCode,
    required this.stationColor,
    required this.maxHp,
    required this.isStarter,
    required this.onTapBlessings,
  });

  final PlayerState player;
  final String stationCode;
  final Color stationColor;
  final int maxHp;
  final bool isStarter;
  final VoidCallback onTapBlessings;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: onTapBlessings,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 1.5),
            decoration: BoxDecoration(
              color: player.isAlive ? stationColor : EndfieldColors.bgSubtle,
              border: Border.all(color: EndfieldColors.ink, width: 1.0),
            ),
            child: Text(
              stationCode,
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _BlessingIconChip(
          count: player.blessings.length,
          onTap: onTapBlessings,
          compact: true,
        ),
        const SizedBox(height: 4),
        for (int i = 0; i < maxHp; i++)
          Container(
            width: 11,
            height: 6,
            margin: const EdgeInsets.symmetric(vertical: 1.2),
            decoration: BoxDecoration(
              color: i < player.hp
                  ? EndfieldColors.magenta
                  : const Color(0xFFDCDFD9),
              border: Border.all(
                color: i < player.hp
                    ? EndfieldColors.ink
                    : const Color(0xFFB5BCBA),
                width: 0.6,
              ),
            ),
          ),
        if (isStarter) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(2),
            color: EndfieldColors.yellow,
            child: const Icon(Icons.flag, size: 9, color: EndfieldColors.ink),
          ),
        ],
      ],
    );
  }
}

class _BlessingIconChip extends StatelessWidget {
  const _BlessingIconChip({
    required this.count,
    required this.onTap,
    this.highlight = false,
    this.compact = false,
  });

  final int count;
  final VoidCallback onTap;
  final bool highlight;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 3.5 : 5.5,
          vertical: compact ? 1.5 : 2,
        ),
        decoration: BoxDecoration(
          color: active ? EndfieldColors.ink : Colors.white,
          border: Border.all(color: EndfieldColors.ink, width: 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome,
              size: compact ? 8.5 : 10.5,
              color: active ? EndfieldColors.yellow : EndfieldColors.textMuted,
            ),
            const SizedBox(width: 2),
            Text(
              '$count',
              style: TextStyle(
                fontSize: compact ? 8.5 : 10,
                fontWeight: FontWeight.w900,
                color: active ? EndfieldColors.yellow : EndfieldColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CornerDeckStack extends StatefulWidget {
  const _CornerDeckStack({
    required this.count,
    required this.alive,
    required this.quarterTurns,
    this.isHuman = false,
    this.animationSpeed = AnimationSpeed.normal,
    this.topEnchantment,
    this.onTap,
  });

  final int count;
  final bool alive;
  final int quarterTurns;
  final bool isHuman;
  final AnimationSpeed animationSpeed;
  final CardEnchantment? topEnchantment;
  final VoidCallback? onTap;

  @override
  State<_CornerDeckStack> createState() => _CornerDeckStackState();
}

class _CornerDeckStackState extends State<_CornerDeckStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _recoilController;

  @override
  void initState() {
    super.initState();
    _recoilController = AnimationController(
      vsync: this,
      duration: MatchAnimationTimings.deckRecoilDuration(widget.animationSpeed),
    );
  }

  @override
  void didUpdateWidget(covariant _CornerDeckStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animationSpeed != oldWidget.animationSpeed) {
      _recoilController.duration =
          MatchAnimationTimings.deckRecoilDuration(widget.animationSpeed);
    }
    // Physical draw recoil kick whenever a card leaves this deck!
    if (widget.count < oldWidget.count) {
      _recoilController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _recoilController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isHuman = widget.isHuman;
    final ench = widget.count > 0 ? widget.topEnchantment : null;
    final enchColor =
        ench != null ? EndfieldColors.enchantmentColor(ench) : null;
    final isVertical = widget.quarterTurns.isEven;
    final deckW = isVertical
        ? (isHuman ? 35.0 : 26.0)
        : (isHuman ? 48.0 : 40.0);
    final deckH = isVertical
        ? (isHuman ? 48.0 : 36.0)
        : (isHuman ? 35.0 : 27.0);

    return GestureDetector(
      onTap: widget.onTap,
      child: Opacity(
        opacity: !widget.alive ? 0.3 : (widget.count == 0 ? 0.52 : 1.0),
        child: AnimatedBuilder(
          animation: _recoilController,
          builder: (context, child) {
            final t = _recoilController.value;
            final pulse = t == 0 ? 0.0 : math.sin(math.pi * t);
            final scale = t == 0
                ? 1.0
                : (t < 0.35
                    ? 1.0 - (t / 0.35) * 0.10
                    : 0.90 + ((t - 0.35) / 0.65) * 0.10);
            final flashYellow = pulse > 0.25;
            final activeBorder = flashYellow
                ? EndfieldColors.yellow
                : (enchColor ?? EndfieldColors.ink);

            return Transform.scale(
              scale: scale,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(2.5 - pulse * 1.5, 2.5 - pulse * 1.5),
                    child: Container(
                      width: deckW,
                      height: deckH,
                      decoration: BoxDecoration(
                        color: EndfieldColors.bgSubtle,
                        borderRadius: BorderRadius.circular(3.0),
                        border: Border.all(
                          color: enchColor?.withValues(alpha: 0.55) ??
                              EndfieldColors.borderBright,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: deckW,
                    height: deckH,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: isHuman ? EndfieldColors.dialDark : Colors.white,
                      borderRadius: BorderRadius.circular(3.0),
                      border: Border.all(
                        color: activeBorder,
                        width: (flashYellow || ench != null)
                            ? 1.8
                            : (isHuman ? 1.5 : 1.0),
                      ),
                      boxShadow: (flashYellow || ench != null)
                          ? [
                              BoxShadow(
                                color: (flashYellow
                                        ? EndfieldColors.yellow
                                        : enchColor!)
                                    .withValues(
                                        alpha: flashYellow ? 0.45 * pulse : 0.35),
                                blurRadius: flashYellow ? 8 : 6,
                              ),
                            ]
                          : null,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Official card back texture rotated radially outward per seat
                        // (enchantment back when top card is enchanted, normal_back otherwise)
                        if (widget.count > 0)
                          Positioned.fill(
                            child: RotatedBox(
                              quarterTurns: widget.quarterTurns,
                              child: Image.asset(
                                ench != null
                                    ? 'assets/icons/enchantments/${ench.name}.webp'
                                    : 'assets/cards/normal_back.jpg',
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.medium,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        child!,
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: widget.count > 0 ? 4.5 : 4,
              vertical: widget.count > 0 ? 1.5 : 1,
            ),
            decoration: widget.count > 0
                ? BoxDecoration(
                    color: const Color(0xD9181C21),
                    border: Border.all(
                      color: enchColor ?? const Color(0x88E7F2FF),
                      width: 0.8,
                    ),
                  )
                : null,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${widget.count}',
                    style: TextStyle(
                      fontSize: isHuman ? 11 : 9,
                      fontWeight: FontWeight.w900,
                      color: (isHuman || widget.count > 0)
                          ? EndfieldColors.yellow
                          : EndfieldColors.ink,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.style,
                    size: isHuman ? 9.5 : 8,
                    color: (isHuman || widget.count > 0)
                        ? Colors.white
                        : EndfieldColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HandCardPlacement {
  const _HandCardPlacement({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  Offset get center => Offset(left + width / 2, top + height / 2);
}

_HandCardPlacement _computeHandCardPlacement({
  required int index,
  required int totalCount,
  required double maxW,
  required double maxH,
  required double cardWidth,
  required double cardHeight,
  required bool isHuman,
  required bool alignSingleRowToBottom,
}) {
  const maxPerRow = 8;
  final row1Count = math.min(totalCount, maxPerRow);
  final row2Count = math.max(0, totalCount - maxPerRow);
  final hasTwoRows = row2Count > 0;
  final effCardW = hasTwoRows ? cardWidth * 0.86 : cardWidth;
  final effCardH = hasTwoRows ? cardHeight * 0.84 : cardHeight;
  final rowOffset = effCardH * 0.28;

  final double row1Top = hasTwoRows
      ? ((maxH - (effCardH + rowOffset)) / 2).clamp(0.0, maxH)
      : ((isHuman || alignSingleRowToBottom)
          ? (maxH - effCardH).clamp(0.0, maxH)
          : 0.0);
  final double row2Top = row1Top + rowOffset;

  double computeStep(int count) {
    if (count <= 1) return 0;
    final normalStep = effCardW + 4.0;
    final neededNormalW = effCardW + (count - 1) * normalStep;
    if (neededNormalW <= maxW) return normalStep;
    final fitStep = (maxW - effCardW) / (count - 1);
    return fitStep.clamp(effCardW * 0.42, normalStep);
  }

  if (index < maxPerRow) {
    final step1 = computeStep(row1Count);
    final width1 = effCardW + (row1Count - 1) * step1;
    final startX1 = ((maxW - width1) / 2).clamp(0.0, maxW);
    return _HandCardPlacement(
      left: startX1 + index * step1,
      top: row1Top,
      width: effCardW,
      height: effCardH,
    );
  } else {
    final j = index - maxPerRow;
    final step2 = computeStep(row2Count);
    final width2 = row2Count > 0 ? (effCardW + (row2Count - 1) * step2) : 0.0;
    final startX2 = ((maxW - width2) / 2).clamp(0.0, maxW);
    return _HandCardPlacement(
      left: startX2 + j * step2,
      top: row2Top,
      width: effCardW,
      height: effCardH,
    );
  }
}

class _AdaptiveStackedHand extends StatelessWidget {
  const _AdaptiveStackedHand({
    required this.player,
    required this.cards,
    required this.cardWidth,
    required this.cardHeight,
    this.isHuman = false,
    this.animationSpeed = AnimationSpeed.normal,
    this.hideEmptyPlaceholder = false,
    this.alignSingleRowToBottom = false,
    this.hiddenCardId,
    this.stagedCardId,
    this.visualEnchantmentOverrides = const {},
    this.destroyProgressForCard,
  });

  final PlayerState player;
  final List<PlayingCard> cards;
  final double cardWidth;
  final double cardHeight;
  final bool isHuman;
  final AnimationSpeed animationSpeed;
  final bool hideEmptyPlaceholder;
  final bool alignSingleRowToBottom;
  final String? hiddenCardId;
  final String? stagedCardId;
  final Map<String, CardEnchantment> visualEnchantmentOverrides;
  final double Function(String cardId)? destroyProgressForCard;

  @override
  Widget build(BuildContext context) {
    if (!player.isAlive) return const SizedBox.shrink();

    if (cards.isEmpty) {
      if (!isHuman || hideEmptyPlaceholder) return const SizedBox.shrink();
      return const Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            '等待发牌中...',
            style: TextStyle(
              fontSize: 10.5,
              color: EndfieldColors.textMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;

        final placements = [
          for (int i = 0; i < cards.length; i++)
            _computeHandCardPlacement(
              index: i,
              totalCount: cards.length,
              maxW: maxW,
              maxH: maxH,
              cardWidth: cardWidth,
              cardHeight: cardHeight,
              isHuman: isHuman,
              alignSingleRowToBottom: alignSingleRowToBottom,
            ),
        ];

        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            for (int i = 0; i < cards.length; i++)
              AnimatedPositioned(
                key: ValueKey('pos_${player.id}_${cards[i].id}'),
                duration: MatchAnimationTimings.handReorderDuration(
                  animationSpeed,
                ),
                curve: Curves.easeOutCubic,
                left: placements[i].left,
                top: placements[i].top,
                child: Builder(
                  builder: (_) {
                    final raw = cards[i];
                    final overrideEnch = visualEnchantmentOverrides[raw.id];
                    final displayCard = overrideEnch != null
                        ? raw.copyWith(enchantment: overrideEnch)
                        : raw;
                    final dProg = destroyProgressForCard?.call(raw.id) ?? -1.0;

                    if (raw.id == hiddenCardId) {
                      return Opacity(
                        opacity: 0.0,
                        child: PlayingCardWidget(
                          key: ValueKey('${player.id}_${raw.id}'),
                          card: displayCard,
                          faceUp: true,
                          width: placements[i].width,
                          height: placements[i].height,
                        ),
                      );
                    }

                    // Normal card (not being destroyed)
                    if (dProg < 0.0) {
                      final isStaged = raw.id == stagedCardId;
                      final cardWidget = PlayingCardWidget(
                        key: ValueKey('${player.id}_${raw.id}'),
                        card: displayCard,
                        faceUp: true,
                        width: placements[i].width,
                        height: placements[i].height,
                      );
                      if (!isStaged) return cardWidget;
                      return Transform.translate(
                        offset: const Offset(0, -4),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3.0),
                            boxShadow: [
                              BoxShadow(
                                color: EndfieldColors.enchantmentColor(
                                  CardEnchantment.retrospect,
                                ).withValues(alpha: 0.45),
                                blurRadius: 8,
                                spreadRadius: 1.0,
                              ),
                            ],
                          ),
                          child: cardWidget,
                        ),
                      );
                    }

                    // Already destroyed -> gone cleanly
                    if (dProg >= 1.0) {
                      return SizedBox(
                        width: placements[i].width,
                        height: placements[i].height,
                      );
                    }

                    // Destruction sequence: 0.00..0.36 lift + vermilion warning | 0.36..1.00 slash + shrink/fade!
                    final bool slashPhase = dProg >= 0.36;
                    final double liftT =
                        dProg < 0.36 ? Curves.easeOut.transform(dProg / 0.36) : 1.0;
                    final double vanishT = slashPhase
                        ? Curves.easeInCubic.transform((dProg - 0.36) / 0.64)
                        : 0.0;
                    final double scale = (1.0 + 0.09 * liftT) * (1.0 - 0.38 * vanishT);
                    final double opacity = (1.0 - vanishT).clamp(0.0, 1.0);

                    return Opacity(
                      opacity: opacity,
                      child: Transform.translate(
                        offset: Offset(0, -6.0 * liftT - 6.0 * vanishT),
                        child: Transform.scale(
                          scale: scale,
                          child: SizedBox(
                            width: placements[i].width,
                            height: placements[i].height,
                            child: Stack(
                              children: [
                                PlayingCardWidget(
                                  key: ValueKey('${player.id}_${raw.id}'),
                                  card: displayCard,
                                  faceUp: true,
                                  width: placements[i].width,
                                  height: placements[i].height,
                                ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _DestroyOverlayPainter(
                                        slashProgress: slashPhase
                                            ? ((dProg - 0.36) / 0.32)
                                                .clamp(0.0, 1.0)
                                            : 0.0,
                                        showWarningBorder: dProg > 0.0,
                                      ),
                                    ),
                                  ),
                                ),
                                if (slashPhase)
                                  Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1.5,
                                      ),
                                      color: EndfieldColors.magenta,
                                      child: const Text(
                                        '删',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
        );
      },
    );
  }
}

/// Shared seat status taxonomy across TabletopBoard, center dial, and right roster.
enum SeatStatusKind { none, eliminated, bust, stand, decided, draw }

/// Visual style definition for a [SeatStatusKind] badge/chip.
class SeatStatusStyle {
  const SeatStatusStyle({
    required this.label,
    required this.bg,
    required this.border,
    required this.fg,
    this.icon,
    this.showBorder = true,
  });

  final String label;
  final Color bg;
  final Color border;
  final Color fg;
  final IconData? icon;
  final bool showBorder;
}

/// Resolves a player's visible seat status without spoiling pending busts or
/// 15-card auto-stands during active event playback.
SeatStatusKind resolveSeatStatus(PlayerState player, GameState gameState) {
  if (!player.isAlive) return SeatStatusKind.eliminated;

  final snap = gameState.playbackSeatSnapshots[player.id];
  final effectiveBusted = snap?.busted ?? player.busted;
  final isPendingSelfBust = player.busted && !effectiveBusted;
  final isPlayingSelfDrawBatch = gameState.activePlaybackEvent != null &&
      gameState.lastDispatchEvents.any(
        (e) =>
            e.seatIndex == player.seatIndex &&
            e.timing == TriggerTiming.cardDraw,
      );
  final effectiveStood =
      player.stood && !isPendingSelfBust && !isPlayingSelfDrawBatch;

  if (effectiveBusted) return SeatStatusKind.bust;
  if (effectiveStood) return SeatStatusKind.stand;
  if (gameState.phase == GamePhase.stepDecision &&
      player.stepDecision != StepDecision.none) {
    return SeatStatusKind.decided;
  }
  if (gameState.phase == GamePhase.resolvingStep &&
      gameState.stepNumber > 1 &&
      gameState.revealDrawQueue.contains(player.seatIndex)) {
    return SeatStatusKind.draw;
  }
  return SeatStatusKind.none;
}

/// Returns the shared label and YHMX colors for [status].
SeatStatusStyle seatStatusStyle(SeatStatusKind status) {
  return switch (status) {
    SeatStatusKind.bust => const SeatStatusStyle(
        label: '爆牌',
        bg: EndfieldColors.magenta,
        border: EndfieldColors.ink,
        fg: Colors.white,
        icon: Icons.warning_amber_rounded,
      ),
    SeatStatusKind.stand => const SeatStatusStyle(
        label: '停牌',
        bg: EndfieldColors.ink,
        border: EndfieldColors.yellow,
        fg: EndfieldColors.yellow,
        icon: Icons.pan_tool_alt,
      ),
    SeatStatusKind.draw => const SeatStatusStyle(
        label: '抽牌',
        bg: EndfieldColors.yellow,
        border: EndfieldColors.ink,
        fg: EndfieldColors.ink,
        icon: Icons.style,
      ),
    SeatStatusKind.decided => const SeatStatusStyle(
        label: '已决策',
        bg: EndfieldColors.emerald,
        border: EndfieldColors.ink,
        fg: Colors.white,
        icon: Icons.check_circle_outline,
      ),
    SeatStatusKind.eliminated => const SeatStatusStyle(
        label: '已淘汰',
        bg: Color(0xFF232930),
        border: EndfieldColors.dialRule,
        fg: EndfieldColors.dialMuted,
      ),
    SeatStatusKind.none => const SeatStatusStyle(
        label: '决策中',
        bg: EndfieldColors.bgSubtle,
        border: Colors.transparent,
        fg: EndfieldColors.textSecondary,
        showBorder: false,
      ),
  };
}

class _SeatStatusBadge extends StatelessWidget {
  const _SeatStatusBadge({required this.status});

  static const double _bgAlpha = 0.58;
  static const double _borderAlpha = 0.72;
  static const double _fgAlpha = 0.92;

  final SeatStatusKind status;

  @override
  Widget build(BuildContext context) {
    if (status == SeatStatusKind.none || status == SeatStatusKind.eliminated) {
      return const SizedBox.shrink();
    }

    final s = seatStatusStyle(status);
    final fgColor = s.fg.withValues(alpha: _fgAlpha);
    final isLightFg = s.fg.computeLuminance() > 0.5;
    final fgShadows = isLightFg
        ? [
            Shadow(
              color: EndfieldColors.ink.withValues(alpha: 0.45),
              blurRadius: 1.5,
            ),
          ]
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: s.bg.withValues(alpha: _bgAlpha),
        border: Border.all(
          color: s.border.withValues(alpha: _borderAlpha),
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (s.icon != null) ...[
            Icon(s.icon, size: 10.5, color: fgColor, shadows: fgShadows),
            const SizedBox(width: 3),
          ],
          Text(
            s.label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: fgColor,
              shadows: fgShadows,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterScoreNode extends StatelessWidget {
  const _CenterScoreNode({
    required this.player,
    required this.gameState,
    this.compact = false,
    this.isHuman = false,
    this.isHighlighted = false,
    this.animationSpeed = AnimationSpeed.normal,
  });

  final PlayerState player;
  final GameState gameState;
  final bool compact;
  final bool isHuman;
  final bool isHighlighted;
  final AnimationSpeed animationSpeed;

  @override
  Widget build(BuildContext context) {
    if (!player.isAlive) {
      final elim = seatStatusStyle(SeatStatusKind.eliminated);
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
          decoration: BoxDecoration(
            color: elim.bg,
            border: Border.all(color: elim.border),
          ),
          child: Text(
            elim.label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: elim.fg,
            ),
          ),
        ),
      );
    }

    final snap = gameState.playbackSeatSnapshots[player.id];
    final settled = gameState.settledScores[player.id];
    final activeEvent = gameState.activePlaybackEvent;
    final seatDelta = activeEvent?.deltaForPlayer(player.id);
    final scoreBadge = seatDelta?.resolvedScoreBadge;
    final limitBadge = seatDelta?.resolvedLimitBadge;
    final extraBadge = seatDelta?.resolvedExtraBadge;

    final limit =
        snap?.pointLimit ?? player.pointLimit(gameState.config.defaultPointLimit);
    final busted = snap?.busted ?? player.busted;

    // During sequential playback or settlingEffects, show step-by-step live numbers!
    final liveScore = ScoreCalculator.evaluate(
      hand: player.hand,
      pointLimit: limit,
      pointAdjustment: player.roundPointAdjustment,
    );
    final displayedPoints = snap != null
        ? snap.currentPoints
        : (settled != null ? settled.basePoints : liveScore.currentPoints);
    final extra = snap != null
        ? snap.extraPoints
        : (settled != null ? settled.extraPoints : player.totalExtraPoints);

    final targetRatio = busted ? 1.0 : (displayedPoints / limit).clamp(0.0, 1.0);

    final fillColor = busted
        ? EndfieldColors.magenta
        : (isHuman ? EndfieldColors.yellow : EndfieldColors.cyan);
    final filledTextColor = busted ? Colors.white : EndfieldColors.ink;
    final labelText = busted ? '爆' : '$displayedPoints';

    final boxW = compact ? 34.0 : 40.0;
    final boxH = compact ? 26.0 : 32.0;
    final fontSize = compact ? 13.5 : 16.5;

    final scoreDeltaIsNegative = (seatDelta?.scoreDelta ?? 0) < 0;
    final limitDeltaIsNegative = (seatDelta?.limitDelta ?? 0) < 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: targetRatio),
              duration: MatchAnimationTimings.dialLiquidDuration(
                animationSpeed,
              ),
              curve: Curves.easeOutCubic,
              builder: (context, ratio, _) {
                final isFull = ratio >= 0.999 && !busted;
                return AnimatedScale(
                  scale: isHighlighted ? 1.12 : 1.0,
                  duration: MatchAnimationTimings.highlightScaleDuration(
                    animationSpeed,
                  ),
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: boxW,
                    height: boxH,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10141A),
                      border: Border.all(
                        color: isHighlighted
                            ? EndfieldColors.yellow
                            : (isFull
                                ? fillColor
                                : fillColor.withValues(alpha: 0.78)),
                        width: isHighlighted ? 2.0 : (isFull ? 1.6 : 1.1),
                      ),
                      boxShadow: (isFull || isHighlighted)
                          ? [
                              BoxShadow(
                                color: (isHighlighted
                                        ? EndfieldColors.yellow
                                        : fillColor)
                                    .withValues(alpha: 0.55),
                                blurRadius: isHighlighted ? 12 : 8,
                              ),
                            ]
                          : null,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          labelText,
                          style: TextStyle(
                            fontSize: fontSize,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                        if (ratio > 0)
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: ClipRect(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  heightFactor: ratio,
                                  child: Container(
                                    width: boxW,
                                    height: boxH,
                                    decoration: BoxDecoration(
                                      color: fillColor,
                                      border: ratio < 0.99
                                          ? const Border(
                                              top: BorderSide(
                                                color: Colors.white,
                                                width: 1.2,
                                              ),
                                            )
                                          : null,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      labelText,
                                      style: TextStyle(
                                        fontSize: fontSize,
                                        fontWeight: FontWeight.w900,
                                        color: filledTextColor,
                                        height: 1.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (extra > 0 && !busted)
              Positioned(
                right: -18,
                top: -6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 1),
                  decoration: BoxDecoration(
                    color: extraBadge != null ? EndfieldColors.yellow : Colors.white,
                    border: Border.all(color: EndfieldColors.ink, width: 1.0),
                  ),
                  child: Text(
                    '+$extra',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.ink,
                    ),
                  ),
                ),
              ),
            // Floating Current-Score Delta Pill (e.g. "+8", "+10", "→66", "×2")
            if (scoreBadge != null && activeEvent != null)
              Positioned(
                bottom: -7,
                child: _DialDeltaBadge(
                  key: ValueKey('${activeEvent.id}_sc_${player.id}'),
                  text: scoreBadge,
                  isNegative: scoreDeltaIsNegative,
                  animationSpeed: animationSpeed,
                ),
              ),
            // Floating Extra-Score Delta Pill (e.g. "+3")
            if (extraBadge != null && activeEvent != null)
              Positioned(
                right: -24,
                top: -19,
                child: _DialDeltaBadge(
                  key: ValueKey('${activeEvent.id}_ex_${player.id}'),
                  text: '额外$extraBadge',
                  isNegative: false,
                  accentColor: EndfieldColors.cyan,
                  animationSpeed: animationSpeed,
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: MatchAnimationTimings.limitBoxDuration(animationSpeed),
              padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xEB181C21),
                border: Border.all(
                  color: limitBadge != null
                      ? (limitDeltaIsNegative
                          ? EndfieldColors.magenta
                          : EndfieldColors.yellow)
                      : const Color(0x40E7F2FF),
                  width: limitBadge != null ? 1.2 : 0.7,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '点数上限 $limit',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: compact ? 8.5 : 9.5,
                    fontWeight: FontWeight.w800,
                    color: limitBadge != null
                        ? (limitDeltaIsNegative
                            ? EndfieldColors.magenta
                            : EndfieldColors.yellow)
                        : EndfieldColors.dialInk,
                  ),
                ),
              ),
            ),
            // Floating Point-Limit Delta Pill (e.g. "+1", "+10", "-5") right beside 点数上限!
            if (limitBadge != null && activeEvent != null)
              Positioned(
                right: -24,
                top: -3,
                child: _DialDeltaBadge(
                  key: ValueKey('${activeEvent.id}_lm_${player.id}'),
                  text: limitBadge,
                  isNegative: limitDeltaIsNegative,
                  animationSpeed: animationSpeed,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DialDeltaBadge extends StatelessWidget {
  const _DialDeltaBadge({
    super.key,
    required this.text,
    required this.isNegative,
    this.accentColor,
    this.animationSpeed = AnimationSpeed.normal,
  });

  final String text;
  final bool isNegative;
  final Color? accentColor;
  final AnimationSpeed animationSpeed;

  @override
  Widget build(BuildContext context) {
    final bg = isNegative
        ? EndfieldColors.magenta
        : (accentColor ?? EndfieldColors.yellow);
    final fg = isNegative ? Colors.white : EndfieldColors.ink;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: MatchAnimationTimings.deltaPopupDuration(animationSpeed),
      curve: Curves.easeOutBack,
      builder: (context, t, child) {
        return Transform.translate(
          offset: Offset(0, (1.0 - t) * 5.0),
          child: Transform.scale(
            scale: 0.72 + 0.28 * t,
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: EndfieldColors.ink, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: bg.withValues(alpha: 0.55),
              blurRadius: 6,
            ),
          ],
        ),
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w900,
            color: fg,
            height: 1.05,
          ),
        ),
      ),
    );
  }
}

class _DestroyOverlayPainter extends CustomPainter {
  const _DestroyOverlayPainter({
    required this.slashProgress,
    required this.showWarningBorder,
  });

  final double slashProgress;
  final bool showWarningBorder;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3.0));

    if (showWarningBorder) {
      canvas.drawRRect(
        rrect,
        Paint()..color = const Color(0x36FF6947),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = EndfieldColors.magenta
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    if (slashProgress > 0.0) {
      final p = slashProgress.clamp(0.0, 1.0);
      final start = Offset(size.width * 0.10, size.height * 0.12);
      final end = Offset(
        size.width * (0.10 + 0.80 * p),
        size.height * (0.12 + 0.76 * p),
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = EndfieldColors.magenta
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.square,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DestroyOverlayPainter oldDelegate) =>
      oldDelegate.slashProgress != slashProgress ||
      oldDelegate.showWarningBorder != showWarningBorder;
}

class _RetrospectDiscardRingPainter extends CustomPainter {
  const _RetrospectDiscardRingPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.0 || p >= 1.0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final baseR = math.max(size.width, size.height) * 0.72;
    final outerR = baseR * (1.12 - 0.52 * p);
    final innerR = baseR * (0.86 - 0.42 * p);
    final alpha = math.sin(p * math.pi).clamp(0.0, 1.0);

    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = color.withValues(alpha: 0.55 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      center,
      innerR,
      Paint()
        ..color = const Color(0xFFB5C4D4).withValues(alpha: 0.65 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(covariant _RetrospectDiscardRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class HumanBlessingStrip extends StatelessWidget {
  const HumanBlessingStrip({super.key, required this.blessings});
  final List<OwnedBlessing> blessings;

  @override
  Widget build(BuildContext context) {
    if (blessings.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final b in blessings) BlessingBadge(owned: b, compact: true),
      ],
    );
  }
}
