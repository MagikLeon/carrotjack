import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/game_state.dart';
import '../../engine/models/player_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../engine/rules/ember_rules.dart';
import '../../engine/rules/points_standings.dart';
import '../../engine/rules/score_calculator.dart';
import '../../state/animation_timings.dart';
import '../theme/endfield_theme.dart';
import 'blessing_badge.dart';
import 'player_info_dialog.dart';
import 'playing_card_widget.dart';
import 'wushu_icon.dart';

/// Proportioned 2D 4-sided circular tabletop (station numbers on rims, zero card/dial overlap,
/// unified PlayingCardWidget with smooth 2-row stacking across all 4 seats).
class TabletopBoard extends StatefulWidget {
  const TabletopBoard({
    super.key,
    required this.gameState,
    this.animationSpeed = AnimationSpeed.normal,
    this.localSeatIndex = 0,
    this.localPlayerId,
    this.showDialHpBadge = false,
  });

  final GameState gameState;
  final AnimationSpeed animationSpeed;

  /// Absolute seat index of the local viewer (always rotated to the bottom slot).
  final int localSeatIndex;

  /// Optional explicit local viewer player ID (falls back to seat at [localSeatIndex]).
  final String? localPlayerId;

  /// Whether to render the numeric `♥N` badge on the upper-left corner of each dial score box.
  /// Curved 10-segment HP arcs inside the dial remain visible regardless of this setting.
  final bool showDialHpBadge;

  /// Maps an engine absolute seat index (0..3) to a visual tabletop slot:
  /// 0 = Bottom (local viewer), 1 = Left, 2 = Top, 3 = Right.
  static int toVisualSlot(int absoluteSeat, int localSeatIndex) =>
      ((absoluteSeat - localSeatIndex) % 4 + 4) % 4;

  /// Maps a visual tabletop slot (0..3) back to the engine absolute seat index.
  static int toAbsoluteSeat(int visualSlot, int localSeatIndex) =>
      ((localSeatIndex + visualSlot) % 4 + 4) % 4;

  static const List<(String code, Color color)> stationMeta = [
    ('01', EndfieldColors.yellow), // Seat 0
    ('02', EndfieldColors.band01), // Seat 1
    ('03', EndfieldColors.cyan), // Seat 2
    ('04', EndfieldColors.magenta), // Seat 3
  ];

  /// Resolves the highest 「附术·火种」 tier (`1..3`) currently held by an alive
  /// [player] across `drawPile` and `permanentDeck` (public in both standard
  /// and Blind Box rounds). Returns `null` when eliminated or holding no ember.
  static int? heldEmberTierFor(PlayerState player) {
    if (!player.isAlive) return null;
    int? maxTier;
    for (final c in player.drawPile) {
      if (c.isEmber) {
        final t = c.resolvedEmberTier;
        if (maxTier == null || t > maxTier) maxTier = t;
      }
    }
    for (final c in player.permanentDeck) {
      if (c.isEmber) {
        final t = c.resolvedEmberTier;
        if (maxTier == null || t > maxTier) maxTier = t;
      }
    }
    return maxTier;
  }

  /// Resolves visual deck ember tiers (`1..3` or `null`) per player ID,
  /// preventing premature badge teleportation while ember transfer/cooling
  /// [TriggerEvent]s are still queued or playing Phase 1 (`!playbackEffectApplied`).
  static Map<String, int?> visualEmberTiersFor(GameState s) {
    final tiers = <String, int?>{
      for (final p in s.players) p.id: heldEmberTierFor(p),
    };
    final active = s.activePlaybackEvent;
    if (active == null) return tiers;

    final transferInBatch = <TriggerEvent>[
      for (final ev in s.lastDispatchEvents)
        if (MatchAnimationTimings.isEmberTransferEvent(ev)) ev,
    ];

    final unapplied = <TriggerEvent>[];
    final activeIdx = transferInBatch.indexWhere((e) => e.id == active.id);
    if (activeIdx >= 0) {
      final startIdx = s.playbackEffectApplied ? activeIdx + 1 : activeIdx;
      unapplied.addAll(transferInBatch.sublist(startIdx));
    } else {
      if (MatchAnimationTimings.isEmberTransferEvent(active) &&
          !s.playbackEffectApplied) {
        unapplied.add(active);
      }
      final activeBatchIdx = s.lastDispatchEvents.indexWhere(
        (e) => e.id == active.id,
      );
      if (activeBatchIdx >= 0) {
        for (int i = activeBatchIdx + 1; i < s.lastDispatchEvents.length; i++) {
          final ev = s.lastDispatchEvents[i];
          if (MatchAnimationTimings.isEmberTransferEvent(ev)) {
            unapplied.add(ev);
          }
        }
      }
    }

    if (unapplied.isEmpty) return tiers;

    // First hide destination badges for transfers/drifts that have not landed yet.
    for (final ev in unapplied) {
      final toId = ev.emberCoolingToPlayerId;
      if (toId != null && tiers.containsKey(toId)) {
        tiers[toId] = null;
      }
    }
    // Preserve origin deck badges ONLY for round-end cooling (draw-time pass
    // already consumed its ember from the carrier's deck during the draw step).
    for (final ev in unapplied) {
      if (!MatchAnimationTimings.isEmberCoolingEvent(ev)) continue;
      final fromId = ev.emberCoolingFromPlayerId;
      final fromTier = ev.emberCoolingFromTier;
      if (fromId != null && fromTier != null && tiers.containsKey(fromId)) {
        tiers[fromId] = fromTier;
      }
    }
    return tiers;
  }

  @override
  State<TabletopBoard> createState() => _TabletopBoardState();
}

class _FlyingDealCard {
  const _FlyingDealCard({
    required this.seatIndex,
    required this.playerId,
    required this.card,
    this.backEnchantment,
    this.isBlindCard = false,
  });

  final int seatIndex;
  final String playerId;
  final PlayingCard card;
  final CardEnchantment? backEnchantment;
  final bool isBlindCard;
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

class _PendingCardMorph {
  const _PendingCardMorph({
    required this.eventId,
    required this.seatIndex,
    required this.playerId,
    required this.mutations,
  });

  final String eventId;
  final int seatIndex;
  final String playerId;
  final List<CardMutationRecord> mutations;
}

class _TabletopBoardState extends State<TabletopBoard>
    with TickerProviderStateMixin {
  late int _lastVisualSlot;
  late double _clockwiseAngle;
  late int _lastRoundNumber;
  final Map<String, Set<String>> _seenHandCardIds = {};
  final Map<String, CardEnchantment> _preConsumeEnchantments = {};
  final Map<String, int> _preConsumeEmberTiers = {};

  late final AnimationController _flightController;
  _FlyingDealCard? _activeFlight;

  late final AnimationController _consumeController;
  String? _activeConsumeEventId;
  String? _activeConsumeCardId;
  int? _activeConsumeSeatIndex;
  CardEnchantment? _activeConsumeEnchantment;
  int _activeConsumeEmberTier = 1;
  bool _activeConsumeIsBlind = false;

  late final AnimationController _morphController;
  String? _activeMorphEventId;
  _PendingCardMorph? _activeMorph;
  final Map<String, _PendingCardMorph> _pendingMorphsByEventId = {};
  final Set<String> _completedMorphEventIds = {};

  late final AnimationController _discardController;
  String? _activeDiscardEventId;
  _PendingDiscardCard? _activeDiscard;
  final Map<String, _PendingDiscardCard> _pendingDiscardsByEventId = {};
  final Set<String> _completedDiscardEventIds = {};

  late final AnimationController _destroyController;
  String? _activeDestroyEventId;
  List<String> _activeDestroyIds = const [];
  final Set<String> _destroyedCardIds = {};

  late final AnimationController _bustFeedbackController;
  String? _lastBustEventId;
  int? _activeBustSeatIndex;
  bool _activeBustIsSelf = false;

  late final AnimationController _winnerSweepController;
  int? _lastWinnerSweepRound;
  List<int> _winnerSweepSeats = const [];

  late final AnimationController _blindRevealController;
  String? _activeBlindRevealEventId;
  String? _activeBlindRevealPlayerId;
  bool _activeBlindRevealIsSelf = false;

  late final AnimationController _emberCoolingController;
  String? _activeEmberCoolingEventId;
  TriggerEvent? _activeEmberCoolingEvent;
  bool _activeEmberCoolingPhase2 = false;

  int _toVisualSlot(int absoluteSeat) =>
      TabletopBoard.toVisualSlot(absoluteSeat, widget.localSeatIndex);

  String get _resolvedLocalPlayerId {
    if (widget.localPlayerId != null) return widget.localPlayerId!;
    final players = widget.gameState.players;
    final safeIdx = widget.localSeatIndex % players.length;
    return players[safeIdx].id;
  }

  bool _isBlindOpponentSeat(GameState s, String playerId) =>
      s.isPlayerBlindHiddenFor(playerId, _resolvedLocalPlayerId);

  bool _isDialScoreBlindHidden(GameState s, String playerId) {
    if (_isBlindOpponentSeat(s, playerId)) return true;
    final activeEv = s.activePlaybackEvent;
    if (activeEv != null &&
        !s.playbackEffectApplied &&
        MatchAnimationTimings.isBlindSeatRevealEvent(activeEv) &&
        activeEv.playerId == playerId &&
        playerId != _resolvedLocalPlayerId) {
      return true;
    }
    return false;
  }

  static bool _isOneShotConsumeEnchantment(CardEnchantment? ench) =>
      ench == CardEnchantment.gold ||
      ench == CardEnchantment.kingdom ||
      ench == CardEnchantment.ember;

  static int _resolveEventEmberTier(TriggerEvent ev) {
    final limitDelta = ev.deltaForPlayer(ev.playerId)?.limitDelta;
    if (limitDelta != null && limitDelta < 0) {
      return EmberRules.tierFromLimitDelta(limitDelta);
    }
    return 1;
  }

  static double _baseAngleForSeat(int visualSlot) {
    return switch (visualSlot % 4) {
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
    _lastVisualSlot = _toVisualSlot(widget.gameState.activePointerSeatIndex);
    _clockwiseAngle = _baseAngleForSeat(_lastVisualSlot);
    _lastRoundNumber = widget.gameState.roundNumber;

    _flightController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.dealFlightAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _activeFlight = null);
          }
        });

    _consumeController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.consumeFlipAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              if (_activeConsumeCardId != null) {
                _preConsumeEnchantments.remove(_activeConsumeCardId);
                _preConsumeEmberTiers.remove(_activeConsumeCardId);
              }
              _activeConsumeCardId = null;
              _activeConsumeSeatIndex = null;
              _activeConsumeEnchantment = null;
              _activeConsumeEmberTier = 1;
              _activeConsumeIsBlind = false;
            });
          }
        });

    _morphController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.cardMorphAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              if (_activeMorph != null) {
                _completedMorphEventIds.add(_activeMorph!.eventId);
                _pendingMorphsByEventId.remove(_activeMorph!.eventId);
              }
              _activeMorph = null;
            });
          }
        });

    _discardController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.discardAnimDuration(
            widget.animationSpeed,
          ),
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

    _destroyController =
        AnimationController(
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

    _bustFeedbackController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.bustFeedbackAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              _activeBustSeatIndex = null;
              _activeBustIsSelf = false;
            });
          }
        });

    _winnerSweepController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.winnerSweepAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              _winnerSweepSeats = const [];
            });
          }
        });

    _blindRevealController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.blindSeatRevealAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              _activeBlindRevealPlayerId = null;
              _activeBlindRevealIsSelf = false;
            });
          }
        });

    _emberCoolingController =
        AnimationController(
          vsync: this,
          duration: MatchAnimationTimings.emberCoolingAnimDuration(
            widget.animationSpeed,
          ),
        )..addStatusListener((status) {
          // Single-direction replay: only clean up on completed (never dismissed).
          if (status == AnimationStatus.completed &&
              mounted &&
              _activeEmberCoolingPhase2) {
            setState(() {
              _activeEmberCoolingEvent = null;
              _activeEmberCoolingPhase2 = false;
            });
          }
        });

    _recordPreConsumeEnchantments(widget.gameState);
    _recordPendingCardMutations(widget.gameState);
    _recordPendingDiscards(widget.gameState);
    _syncSeenCards(widget.gameState);
    _inspectActivePlaybackEvent(widget.gameState);
    _inspectSettlementWinnerSweep(widget.gameState);
  }

  void _recordPreConsumeEnchantments(GameState s) {
    // Track any upcoming one-shot enchantment consume (黄金 / 王国 / 火种) so cards stay enchanted until their flip!
    for (final ev in s.lastDispatchEvents) {
      if (ev.subjectCardId != null &&
          _isOneShotConsumeEnchantment(ev.enchantment) &&
          ev.id != _activeConsumeEventId) {
        _preConsumeEnchantments.putIfAbsent(
          ev.subjectCardId!,
          () => ev.enchantment!,
        );
        if (ev.enchantment == CardEnchantment.ember) {
          _preConsumeEmberTiers.putIfAbsent(
            ev.subjectCardId!,
            () => _resolveEventEmberTier(ev),
          );
        }
      }
    }
  }

  void _recordPendingCardMutations(GameState s) {
    if (s.activePlaybackEvent == null && _activeMorph == null) {
      _pendingMorphsByEventId.clear();
      return;
    }
    final liveIds = <String>{
      for (final ev in s.lastDispatchEvents) ev.id,
      if (s.activePlaybackEvent != null) s.activePlaybackEvent!.id,
      if (_activeMorph != null) _activeMorph!.eventId,
    };
    _pendingMorphsByEventId.removeWhere((id, _) => !liveIds.contains(id));

    for (final ev in s.lastDispatchEvents) {
      if (ev.cardMutations.isNotEmpty &&
          !_completedMorphEventIds.contains(ev.id)) {
        _pendingMorphsByEventId.putIfAbsent(
          ev.id,
          () => _PendingCardMorph(
            eventId: ev.id,
            seatIndex: ev.seatIndex,
            playerId: ev.playerId,
            mutations: ev.cardMutations,
          ),
        );
      }
    }

    final active = s.activePlaybackEvent;
    if (active != null &&
        active.cardMutations.isNotEmpty &&
        !_completedMorphEventIds.contains(active.id)) {
      _pendingMorphsByEventId.putIfAbsent(
        active.id,
        () => _PendingCardMorph(
          eventId: active.id,
          seatIndex: active.seatIndex,
          playerId: active.playerId,
          mutations: active.cardMutations,
        ),
      );
    }
  }

  Map<String, PlayingCard> _buildVisualCardOverrides(GameState s) {
    final overrides = <String, PlayingCard>{};
    // 1. Earliest uncompleted mutation holds pre-mutation face (supports chained morphs).
    for (final entry in _pendingMorphsByEventId.values) {
      if (_completedMorphEventIds.contains(entry.eventId)) continue;
      for (final m in entry.mutations) {
        overrides.putIfAbsent(m.cardId, () => m.before);
      }
    }
    // 2. Preserve unconsumed one-shot enchantment (黄金 / 王国 / 火种) on top of base face.
    if (_preConsumeEnchantments.isNotEmpty) {
      for (final p in s.players) {
        for (final c in _visualHandFor(p)) {
          final ench = _preConsumeEnchantments[c.id];
          if (ench != null) {
            final base = overrides[c.id] ?? c;
            if (base.enchantment != ench) {
              overrides[c.id] = base.copyWith(
                enchantment: ench,
                emberTier: ench == CardEnchantment.ember
                    ? (_preConsumeEmberTiers[c.id] ?? 1)
                    : null,
              );
            }
          }
        }
      }
    }
    return overrides;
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
    _recordPendingCardMutations(s);
    _recordPendingDiscards(s);

    final ev = s.activePlaybackEvent;
    if (ev == null) {
      if (_activeEmberCoolingEvent != null) {
        _emberCoolingController.stop();
        _activeEmberCoolingEvent = null;
        _activeEmberCoolingPhase2 = false;
      }
      return;
    }

    // Trigger Scheme 1 ember transfer/cooling (Phase 1 arc/extinguish -> Phase 2 impact ripple)
    if (MatchAnimationTimings.isEmberTransferEvent(ev)) {
      if (!s.playbackEffectApplied && ev.id != _activeEmberCoolingEventId) {
        _activeEmberCoolingEventId = ev.id;
        _activeEmberCoolingEvent = ev;
        _activeEmberCoolingPhase2 = false;
        _emberCoolingController.duration =
            MatchAnimationTimings.emberCoolingAnimDuration(
              widget.animationSpeed,
            );
        _emberCoolingController.forward(from: 0.0);
      } else if (s.playbackEffectApplied &&
          (ev.id != _activeEmberCoolingEventId || !_activeEmberCoolingPhase2)) {
        _activeEmberCoolingEventId = ev.id;
        if (ev.emberCoolingToPlayerId != null) {
          _activeEmberCoolingEvent = ev;
          _activeEmberCoolingPhase2 = true;
          _emberCoolingController.duration =
              MatchAnimationTimings.emberCoolingApplyHoldDuration(
                widget.animationSpeed,
              );
          _emberCoolingController.forward(from: 0.0);
        } else {
          _emberCoolingController.stop();
          _activeEmberCoolingEvent = null;
          _activeEmberCoolingPhase2 = false;
        }
      }
    } else if (_activeEmberCoolingEvent != null &&
        ev.id != _activeEmberCoolingEventId) {
      _emberCoolingController.stop();
      _activeEmberCoolingEvent = null;
      _activeEmberCoolingPhase2 = false;
    }

    // Trigger 《盲盒牌桌》 per-seat in-place staggered reveal wave (Phase 1 only)
    if (MatchAnimationTimings.isBlindSeatRevealEvent(ev)) {
      if (!s.playbackEffectApplied && ev.id != _activeBlindRevealEventId) {
        _activeBlindRevealEventId = ev.id;
        _activeBlindRevealPlayerId = ev.playerId;
        _activeBlindRevealIsSelf = ev.playerId == _resolvedLocalPlayerId;
        _blindRevealController.duration =
            MatchAnimationTimings.blindSeatRevealAnimDuration(
              widget.animationSpeed,
            );
        _blindRevealController.forward(from: 0.0);
      }
    } else if (_activeBlindRevealPlayerId != null &&
        ev.id != _activeBlindRevealEventId) {
      _blindRevealController.stop();
      _activeBlindRevealPlayerId = null;
      _activeBlindRevealIsSelf = false;
    }

    // Trigger 黄金 / 王国 / 火种 one-shot consume flip
    if (ev.subjectCardId != null &&
        _isOneShotConsumeEnchantment(ev.enchantment) &&
        ev.id != _activeConsumeEventId) {
      _activeConsumeEventId = ev.id;
      _activeConsumeCardId = ev.subjectCardId;
      _activeConsumeSeatIndex = ev.seatIndex;
      _activeConsumeEnchantment = ev.enchantment;
      _activeConsumeIsBlind =
          ev.isBlindCardReveal || _isBlindOpponentSeat(s, ev.playerId);
      _preConsumeEnchantments[ev.subjectCardId!] = ev.enchantment!;
      if (ev.enchantment == CardEnchantment.ember) {
        _activeConsumeEmberTier = _resolveEventEmberTier(ev);
        _preConsumeEmberTiers[ev.subjectCardId!] = _activeConsumeEmberTier;
      } else {
        _activeConsumeEmberTier = 1;
      }
      _consumeController.duration =
          MatchAnimationTimings.consumeFlipAnimDuration(widget.animationSpeed);
      _consumeController.forward(from: 0.0);
    }

    // Trigger unified in-hand card morph (e.g. 换血 -1, 传承/众魂/7的赠物/昭示赤诚 enchant)
    if (ev.cardMutations.isNotEmpty && ev.id != _activeMorphEventId) {
      if (_activeMorph != null) {
        _completedMorphEventIds.add(_activeMorph!.eventId);
        _pendingMorphsByEventId.remove(_activeMorph!.eventId);
      }
      _activeMorphEventId = ev.id;
      final entry =
          _pendingMorphsByEventId[ev.id] ??
          _PendingCardMorph(
            eventId: ev.id,
            seatIndex: ev.seatIndex,
            playerId: ev.playerId,
            mutations: ev.cardMutations,
          );
      _pendingMorphsByEventId[ev.id] = entry;
      _activeMorph = entry;
      _morphController.duration = MatchAnimationTimings.cardMorphAnimDuration(
        widget.animationSpeed,
      );
      _morphController.forward(from: 0.0);
    }

    // Trigger single-card round discard (附术·回溯 / 裁军)
    if (ev.discardedCard != null && ev.id != _activeDiscardEventId) {
      _activeDiscardEventId = ev.id;
      final entry =
          _pendingDiscardsByEventId[ev.id] ??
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
      _discardController.duration = MatchAnimationTimings.discardAnimDuration(
        widget.animationSpeed,
      );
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

    // Trigger bust micro-shake & vermilion pulse (local player stronger, opponent seats restrained)
    if (ev.timing == TriggerTiming.bust && ev.id != _lastBustEventId) {
      _lastBustEventId = ev.id;
      _activeBustSeatIndex = ev.seatIndex;
      _activeBustIsSelf = ev.playerId == _resolvedLocalPlayerId;
      _bustFeedbackController.duration =
          MatchAnimationTimings.bustFeedbackAnimDuration(widget.animationSpeed);
      _bustFeedbackController.forward(from: 0.0);
    }
  }

  List<int> _resolveFirstPlaceSeats(GameState s) {
    final candidates = s.players
        .where(
          (p) => p.isAlive && !p.busted && s.settledScores.containsKey(p.id),
        )
        .toList();
    if (candidates.isEmpty) return const [];
    int bestScore = s.settledScores[candidates.first.id]!.finalPoints;
    for (final p in candidates.skip(1)) {
      final score = s.settledScores[p.id]!.finalPoints;
      if (score > bestScore) bestScore = score;
    }
    return [
      for (final p in candidates)
        if (s.settledScores[p.id]!.finalPoints == bestScore) p.seatIndex,
    ];
  }

  void _inspectSettlementWinnerSweep(GameState s) {
    if (s.phase != GamePhase.settlingEffects ||
        s.settleQueue.isNotEmpty ||
        s.activePlaybackEvent != null ||
        _lastWinnerSweepRound == s.roundNumber) {
      return;
    }
    _lastWinnerSweepRound = s.roundNumber;
    final winners = _resolveFirstPlaceSeats(s);
    if (winners.isEmpty) return;
    _winnerSweepSeats = List<int>.unmodifiable(winners);
    _winnerSweepController.duration =
        MatchAnimationTimings.winnerSweepAnimDuration(widget.animationSpeed);
    _winnerSweepController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _flightController.dispose();
    _consumeController.dispose();
    _morphController.dispose();
    _discardController.dispose();
    _destroyController.dispose();
    _bustFeedbackController.dispose();
    _winnerSweepController.dispose();
    _blindRevealController.dispose();
    _emberCoolingController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TabletopBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextVisualSlot = _toVisualSlot(
      widget.gameState.activePointerSeatIndex,
    );
    if (widget.localSeatIndex != oldWidget.localSeatIndex) {
      _lastVisualSlot = nextVisualSlot;
      _clockwiseAngle = _baseAngleForSeat(_lastVisualSlot);
    } else if (nextVisualSlot != _lastVisualSlot) {
      final cwSteps = (nextVisualSlot - _lastVisualSlot) % 4;
      _clockwiseAngle += cwSteps * (math.pi / 2);
      _lastVisualSlot = nextVisualSlot;
    }

    if (widget.animationSpeed != oldWidget.animationSpeed) {
      _flightController.duration = MatchAnimationTimings.dealFlightAnimDuration(
        widget.animationSpeed,
      );
      _consumeController.duration =
          MatchAnimationTimings.consumeFlipAnimDuration(widget.animationSpeed);
      _morphController.duration = MatchAnimationTimings.cardMorphAnimDuration(
        widget.animationSpeed,
      );
      _discardController.duration = MatchAnimationTimings.discardAnimDuration(
        widget.animationSpeed,
      );
      _destroyController.duration =
          MatchAnimationTimings.destroyTotalAnimDuration(
            _activeDestroyIds.length,
            widget.animationSpeed,
          );
      _bustFeedbackController.duration =
          MatchAnimationTimings.bustFeedbackAnimDuration(widget.animationSpeed);
      _winnerSweepController.duration =
          MatchAnimationTimings.winnerSweepAnimDuration(widget.animationSpeed);
      _blindRevealController.duration =
          MatchAnimationTimings.blindSeatRevealAnimDuration(
            widget.animationSpeed,
          );
      _emberCoolingController.duration = _activeEmberCoolingPhase2
          ? MatchAnimationTimings.emberCoolingApplyHoldDuration(
              widget.animationSpeed,
            )
          : MatchAnimationTimings.emberCoolingAnimDuration(
              widget.animationSpeed,
            );
    }

    if (widget.gameState.roundNumber != _lastRoundNumber) {
      final prevRound = _lastRoundNumber;
      _lastRoundNumber = widget.gameState.roundNumber;
      if (_lastRoundNumber < prevRound) {
        _lastWinnerSweepRound = null;
      }
      _flightController.stop();
      _consumeController.stop();
      _morphController.stop();
      _discardController.stop();
      _destroyController.stop();
      _bustFeedbackController.stop();
      _winnerSweepController.stop();
      _blindRevealController.stop();
      _emberCoolingController.stop();
      _activeFlight = null;
      _activeConsumeCardId = null;
      _activeConsumeSeatIndex = null;
      _activeConsumeEnchantment = null;
      _activeConsumeEmberTier = 1;
      _activeConsumeIsBlind = false;
      _activeMorphEventId = null;
      _activeMorph = null;
      _pendingMorphsByEventId.clear();
      _completedMorphEventIds.clear();
      _activeDiscard = null;
      _pendingDiscardsByEventId.clear();
      _completedDiscardEventIds.clear();
      _activeDestroyIds = const [];
      _activeBustSeatIndex = null;
      _activeBustIsSelf = false;
      _winnerSweepSeats = const [];
      _activeBlindRevealEventId = null;
      _activeBlindRevealPlayerId = null;
      _activeBlindRevealIsSelf = false;
      _activeEmberCoolingEventId = null;
      _activeEmberCoolingEvent = null;
      _activeEmberCoolingPhase2 = false;
      _preConsumeEnchantments.clear();
      _preConsumeEmberTiers.clear();
      _destroyedCardIds.clear();
      _syncSeenCards(widget.gameState);
      return;
    }

    _recordPreConsumeEnchantments(widget.gameState);
    _recordPendingCardMutations(widget.gameState);
    _recordPendingDiscards(widget.gameState);
    final visualOverrides = _buildVisualCardOverrides(widget.gameState);

    // Detect newly dealt card(s) entering any player's visual hand during active round play.
    _FlyingDealCard? newlyDealt;
    for (final p in widget.gameState.players) {
      final prevIds = _seenHandCardIds[p.id] ?? const <String>{};
      final visualHand = _visualHandFor(p);
      final added = visualHand.where((c) => !prevIds.contains(c.id)).toList();
      if (added.length == 1) {
        final drawn = added.last;
        // Preserve pre-mutation rank/value and one-shot enchantment (黄金 / 王国 / 火种) during deal flight!
        final flightCard = visualOverrides[drawn.id] ?? drawn;
        final flightEnchantment =
            _preConsumeEnchantments[drawn.id] ?? flightCard.enchantment;
        // Ember always disguises its card back as normal while flying from deck.
        final flightBackEnch = flightEnchantment == CardEnchantment.ember
            ? null
            : flightEnchantment;
        final isBlind =
            _isBlindOpponentSeat(widget.gameState, p.id) ||
            flightCard.isBlindHidden;
        newlyDealt = _FlyingDealCard(
          seatIndex: p.seatIndex,
          playerId: p.id,
          card: flightCard,
          backEnchantment: flightBackEnch,
          isBlindCard: isBlind,
        );
      }
      _seenHandCardIds[p.id] = visualHand.map((c) => c.id).toSet();
    }

    if (newlyDealt != null) {
      _activeFlight = newlyDealt;
      _flightController.forward(from: 0.0);
    }

    _inspectActivePlaybackEvent(widget.gameState);
    _inspectSettlementWinnerSweep(widget.gameState);
  }

  double _destroyProgressForCard(String cardId) {
    if (_destroyedCardIds.contains(cardId)) return 1.0;
    final idx = _activeDestroyIds.indexOf(cardId);
    if (idx < 0) return -1.0;
    final n = _activeDestroyIds.length;
    final stepMs = MatchAnimationTimings.destroyStepMs(widget.animationSpeed)
        .toDouble();
    final cardMs = MatchAnimationTimings.destroyCardMs(widget.animationSpeed)
        .toDouble();
    final totalMs = MatchAnimationTimings.destroyTotalAnimMs(
      n,
      widget.animationSpeed,
    ).toDouble();
    final elapsedMs = _destroyController.value * totalMs;
    final startMs = idx * stepMs;
    if (elapsedMs < startMs) return 0.0;
    return ((elapsedMs - startMs) / cardMs).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final gameState = widget.gameState;
    final human = gameState
        .players[TabletopBoard.toAbsoluteSeat(0, widget.localSeatIndex)];
    final leftAi = gameState
        .players[TabletopBoard.toAbsoluteSeat(1, widget.localSeatIndex)];
    final topAi = gameState
        .players[TabletopBoard.toAbsoluteSeat(2, widget.localSeatIndex)];
    final rightAi = gameState
        .players[TabletopBoard.toAbsoluteSeat(3, widget.localSeatIndex)];
    final isPointerActive =
        gameState.phase == GamePhase.resolvingStep ||
        gameState.phase == GamePhase.settlingEffects ||
        gameState.activePlaybackEvent != null;
    final isPointsFormat = gameState.config.isPointsFormat;
    final livePointsStandings = isPointsFormat
        ? PointsStandingsCalculator.rankLiveStandings(gameState)
        : null;
    final visualCardOverrides = _buildVisualCardOverrides(gameState);
    final visualEmberTiers = TabletopBoard.visualEmberTiersFor(gameState);
    final activeExtinguishPlayerId =
        _activeEmberCoolingEvent != null &&
            !_activeEmberCoolingPhase2 &&
            _activeEmberCoolingEvent!.emberCoolingToPlayerId == null
        ? _activeEmberCoolingEvent!.emberCoolingFromPlayerId
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        // Proportioned 2D tabletop (max ~1.58 aspect ratio so Left/Right feel balanced & near-square!)
        final tableH = (h - 6.0).clamp(240.0, h);
        final tableW = math.min(w - 6.0, tableH * 1.58).clamp(360.0, w - 4.0);
        final tableLeft = (w - tableW) / 2;
        final tableTop = (h - tableH) / 2;

        // Strict clearance budget: rim strips moved into symmetric corner pockets,
        // freeing vertical & horizontal space for full-size side cards + 1:1 corner decks.
        final isTall = tableH >= 320;
        // Continuous responsive scale: 1.0 on phone viewports (800x360 / 915x412),
        // smoothly scaling up to 1.52x on tablets while preserving 15-card clearance.
        final double uiScale = isTall
            ? math.min(tableW / 564.0, tableH / 360.0).clamp(1.0, 1.52)
            : 1.0;

        final topPad = (isTall ? 9.0 : 8.0) * uiScale;
        final bottomPad = (isTall ? 11.0 : 9.0) * uiScale;
        final sidePad = 10.0 * uiScale;
        final sideVertPad = (isTall ? 59.0 : 52.0) * uiScale;
        final cardGap = (isTall ? 4.0 : 3.0) * uiScale;
        const rowOffsetRatio = 0.26;
        const twoRowFactor = 1.0 + rowOffsetRatio;

        final topCardW = (isTall ? 34.0 : 28.0) * uiScale;
        final topCardH = (isTall ? 46.0 : 38.0) * uiScale;
        final humanCardW = (isTall ? 44.0 : 38.0) * uiScale;
        final humanCardH = (isTall ? 58.0 : 48.0) * uiScale;
        final sideCardW = humanCardW;
        final sideCardH = humanCardH;

        final visualTopHand = _visualHandFor(topAi);
        final visualHumanHand = _visualHandFor(human);
        final visualLeftHand = _visualHandFor(leftAi);
        final visualRightHand = _visualHandFor(rightAi);

        // No card shrinking on 2 rows: band depth expands cleanly by rowOffsetRatio when >8 cards.
        final topBandH = visualTopHand.length > 8
            ? topCardH * twoRowFactor
            : topCardH;
        final humanBandH = visualHumanHand.length > 8
            ? humanCardH * twoRowFactor
            : humanCardH;
        final leftBandDepth = visualLeftHand.length > 8
            ? sideCardH * twoRowFactor
            : sideCardH;
        final rightBandDepth = visualRightHand.length > 8
            ? sideCardH * twoRowFactor
            : sideCardH;
        final maxSideDepth = sideCardH * twoRowFactor;

        final horizSideReserve = 180.0 * uiScale;
        final topSpanW = math.min(
          tableW - horizSideReserve,
          5 * topCardW + 4 * cardGap,
        );
        final humanSpanW = math.min(
          tableW - horizSideReserve,
          5 * humanCardW + 4 * cardGap,
        );
        final maxSideSpanH = (tableH - sideVertPad * 2).clamp(140.0, tableH);
        final sideSpanH = math.min(maxSideSpanH, 5 * sideCardW + 4 * cardGap);
        final sideTop = (tableH - sideSpanH) / 2;

        // Single-source local hand zone rects (0..tableW, 0..tableH)
        final topHandRect = Rect.fromLTWH(
          (tableW - topSpanW) / 2,
          topPad,
          topSpanW,
          topBandH,
        );
        final humanHandRect = Rect.fromLTWH(
          (tableW - humanSpanW) / 2,
          tableH - bottomPad - humanBandH,
          humanSpanW,
          humanBandH,
        );
        final leftHandRect = Rect.fromLTWH(
          sidePad,
          sideTop,
          leftBandDepth,
          sideSpanH,
        );
        final rightHandRect = Rect.fromLTWH(
          tableW - sidePad - rightBandDepth,
          sideTop,
          rightBandDepth,
          sideSpanH,
        );

        // Single-source 1:1 corner deck rects (each on player's RIGHT hand, matching card size)
        final leftMaxRight = sidePad + maxSideDepth + 4.0 * uiScale;
        final rightMaxLeft = tableW - leftMaxRight;
        final topDeckLeft = math.max(
          leftMaxRight + 6.0 * uiScale,
          topHandRect.left - (isTall ? 16.0 : 14.0) * uiScale - topCardW,
        );
        final desiredHumanDeckLeft =
            humanHandRect.right + (isTall ? 16.0 : 14.0) * uiScale;
        final maxHumanDeckLeft = rightMaxLeft - humanCardW - 4.0 * uiScale;
        final humanDeckLeft = uiScale > 1.01
            ? math
                  .min(desiredHumanDeckLeft, maxHumanDeckLeft)
                  .clamp(
                    humanHandRect.right + 4.0 * uiScale,
                    tableW - sidePad - humanCardW,
                  )
                  .toDouble()
            : (humanHandRect.right + 4.0 + rightMaxLeft - humanCardW) / 2;

        final sideEdgePad = (isTall ? 8.0 : 7.5) * uiScale;
        final sideDeckGap = (isTall ? 14.0 : 12.0) * uiScale;
        final rightDeckTop = math.max(
          sideEdgePad,
          rightHandRect.top - sideDeckGap - sideCardW,
        );
        final leftDeckTop = math.min(
          tableH - sideEdgePad - sideCardW,
          leftHandRect.bottom + sideDeckGap,
        );

        final topDeckRect = Rect.fromLTWH(
          topDeckLeft,
          topPad,
          topCardW,
          topCardH,
        );
        final rightDeckRect = Rect.fromLTWH(
          tableW - sidePad - sideCardH,
          rightDeckTop,
          sideCardH,
          sideCardW,
        );
        final leftDeckRect = Rect.fromLTWH(
          sidePad,
          leftDeckTop,
          sideCardH,
          sideCardW,
        );
        final humanDeckRect = Rect.fromLTWH(
          humanDeckLeft,
          tableH - bottomPad - humanCardH,
          humanCardW,
          humanCardH,
        );

        final topZoneBottom = topPad + topBandH;
        final bottomZoneTop = tableH - bottomPad - humanBandH;
        final actualCenterGapH = math.max(
          124.0,
          bottomZoneTop - topZoneBottom - 12.0 * uiScale,
        );
        final freeCenterW =
            (tableW -
                    2 * sidePad -
                    leftBandDepth -
                    rightBandDepth -
                    32.0 * uiScale)
                .clamp(160.0, tableW);

        // Scheme A: gentle horizontal elliptical dial (w:h ≈ 1.24) with true-circle center needle pod
        final maxDialRy = (isTall ? 104.0 : 90.0) * uiScale;
        final maxDialRx = (isTall ? 132.0 : 114.0) * uiScale;
        final dialRy = math
            .min(actualCenterGapH / 2, freeCenterW / (2 * 1.12))
            .clamp(64.0, maxDialRy)
            .toDouble();
        final dialRx = math
            .min(freeCenterW / 2, dialRy * 1.24)
            .clamp(math.min(freeCenterW / 2, dialRy * 1.10), maxDialRx)
            .toDouble();
        final dialScale = (dialRy / 104.0).clamp(1.0, 1.52);
        final centerX = tableLeft + tableW / 2;
        final centerY = tableTop + (topZoneBottom + bottomZoneTop) / 2;

        final anchorGap = 6.0 * uiScale;
        final sideAnchorGap = 5.5 * uiScale;
        final humanAnchorMinLeft = leftDeckRect.right + 4.0 * uiScale;
        final humanAnchorRight = humanHandRect.left - anchorGap;
        final humanAnchorLeft = math.max(
          humanAnchorMinLeft,
          humanAnchorRight - 120.0 * uiScale,
        );
        final humanAnchorWidth = math.max(
          46.0 * uiScale,
          humanAnchorRight - humanAnchorLeft,
        );
        final leftAnchorBottom = leftHandRect.top - sideAnchorGap;
        final leftAnchorTop = math.max(
          7.0 * uiScale,
          leftAnchorBottom - 60.0 * uiScale,
        );
        final leftAnchorHeight = math.max(
          32.0 * uiScale,
          leftAnchorBottom - leftAnchorTop,
        );
        final topAnchorLeft = topHandRect.right + anchorGap;
        final topAnchorWidth =
            (rightDeckRect.left - 4.0 * uiScale - topAnchorLeft).clamp(
              46.0 * uiScale,
              120.0 * uiScale,
            );
        final rightAnchorTop = rightHandRect.bottom + sideAnchorGap;
        final rightAnchorHeight = (tableH - 7.0 * uiScale - rightAnchorTop)
            .clamp(32.0 * uiScale, 60.0 * uiScale);

        void openInfo(PlayerState target, PlayerInfoTab tab) {
          showPlayerInfoDialog(
            context,
            player: target,
            gameState: gameState,
            initialTab: tab,
            localPlayerId: _resolvedLocalPlayerId,
          );
        }

        final boardStack = Stack(
          clipBehavior: Clip.none,
          children: [
            // 1. White-Model Architectural Table Plate + Blueprint Floor + Mats + Smoothly Rotating Elliptical Bezel Dial
            Positioned(
              left: tableLeft,
              top: tableTop,
              width: tableW,
              height: tableH,
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  _bustFeedbackController,
                  _winnerSweepController,
                ]),
                builder: (context, _) {
                  final bustActive =
                      _activeBustSeatIndex != null &&
                      _bustFeedbackController.value > 0.0 &&
                      _bustFeedbackController.value < 1.0;
                  final bustT = bustActive
                      ? _bustFeedbackController.value
                      : 0.0;
                  final bustPulse = !bustActive
                      ? 0.0
                      : (bustT <= 0.22
                            ? Curves.easeOut.transform(bustT / 0.22)
                            : (1.0 -
                                  Curves.easeOutCubic.transform(
                                    (bustT - 0.22) / 0.78,
                                  )));
                  final sweepActive =
                      _winnerSweepSeats.isNotEmpty &&
                      _winnerSweepController.value > 0.0 &&
                      _winnerSweepController.value < 1.0;
                  return TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: _clockwiseAngle),
                    duration: MatchAnimationTimings.pointerTurnAnimDuration(
                      widget.animationSpeed,
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, animatedAngle, _) {
                      return CustomPaint(
                        painter: _TabletopPainter(
                          dialRx: dialRx,
                          dialRy: dialRy,
                          dialCenterYOffset: centerY - (tableTop + tableH / 2),
                          pointerAngle: animatedAngle,
                          isActivePhase: isPointerActive,
                          uiScale: uiScale,
                          handMats: [
                            topHandRect,
                            humanHandRect,
                            leftHandRect,
                            rightHandRect,
                          ],
                          deckSlots: [
                            topDeckRect,
                            rightDeckRect,
                            leftDeckRect,
                            humanDeckRect,
                          ],
                          seatHps: [
                            human.isAlive ? human.hp : 0,
                            leftAi.isAlive ? leftAi.hp : 0,
                            topAi.isAlive ? topAi.hp : 0,
                            rightAi.isAlive ? rightAi.hp : 0,
                          ],
                          seatMaxHp: gameState.config.maxHp,
                          showHpArcs: !isPointsFormat,
                          dangerHpThreshold: gameState.config.damageForRound(
                            gameState.roundNumber,
                          ),
                          bustPulseStrength: bustPulse,
                          bustSeatIndex: bustActive
                              ? _toVisualSlot(_activeBustSeatIndex!)
                              : null,
                          bustIsSelf: _activeBustIsSelf,
                          winnerSweepSeats: sweepActive
                              ? [
                                  for (final s in _winnerSweepSeats)
                                    _toVisualSlot(s),
                                ]
                              : const [],
                          winnerSweepProgress: sweepActive
                              ? _winnerSweepController.value
                              : 0.0,
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            // 2. Fixed-Size Two-Row Station Plates hugging each seat's own hand tray (never shrink on starter flag!)
            // Seat 0 (Human): hugs LEFT edge of Human hand tray
            Positioned(
              left: tableLeft + humanAnchorLeft,
              width: humanAnchorWidth,
              top: tableTop + tableH - bottomPad - humanCardH,
              height: humanCardH,
              child: Align(
                alignment: Alignment.centerRight,
                child: _SeatCornerAnchor(
                  player: human,
                  stationCode:
                      TabletopBoard.stationMeta[human.seatIndex % 4].$1,
                  stationColor:
                      TabletopBoard.stationMeta[human.seatIndex % 4].$2,
                  isStarter: gameState.startingPlayerIndex == human.seatIndex,
                  attachSide: _AnchorAttachSide.right,
                  highlight: true,
                  compact: !isTall,
                  scale: uiScale,
                  onTapBlessings: () =>
                      openInfo(human, PlayerInfoTab.blessings),
                ),
              ),
            ),
            // Visual Slot 1 (Left): hugs TOP edge of Left hand tray
            Positioned(
              left: tableLeft + sidePad,
              width: sideCardH,
              top: tableTop + leftAnchorTop,
              height: leftAnchorHeight,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: _SeatCornerAnchor(
                  player: leftAi,
                  stationCode:
                      TabletopBoard.stationMeta[leftAi.seatIndex % 4].$1,
                  stationColor:
                      TabletopBoard.stationMeta[leftAi.seatIndex % 4].$2,
                  isStarter: gameState.startingPlayerIndex == leftAi.seatIndex,
                  attachSide: _AnchorAttachSide.bottom,
                  compact: !isTall,
                  scale: uiScale,
                  onTapBlessings: () =>
                      openInfo(leftAi, PlayerInfoTab.blessings),
                ),
              ),
            ),
            // Visual Slot 2 (Top): hugs RIGHT edge of Top hand tray
            Positioned(
              left: tableLeft + topAnchorLeft,
              width: topAnchorWidth,
              top: tableTop + topPad,
              height: topCardH,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _SeatCornerAnchor(
                  player: topAi,
                  stationCode:
                      TabletopBoard.stationMeta[topAi.seatIndex % 4].$1,
                  stationColor:
                      TabletopBoard.stationMeta[topAi.seatIndex % 4].$2,
                  isStarter: gameState.startingPlayerIndex == topAi.seatIndex,
                  attachSide: _AnchorAttachSide.left,
                  compact: !isTall,
                  scale: uiScale,
                  onTapBlessings: () =>
                      openInfo(topAi, PlayerInfoTab.blessings),
                ),
              ),
            ),
            // Visual Slot 3 (Right): hugs BOTTOM edge of Right hand tray (lifted off bottom baseline!)
            Positioned(
              left: tableLeft + tableW - sidePad - sideCardH,
              width: sideCardH,
              top: tableTop + rightAnchorTop,
              height: rightAnchorHeight,
              child: Align(
                alignment: Alignment.topCenter,
                child: _SeatCornerAnchor(
                  player: rightAi,
                  stationCode:
                      TabletopBoard.stationMeta[rightAi.seatIndex % 4].$1,
                  stationColor:
                      TabletopBoard.stationMeta[rightAi.seatIndex % 4].$2,
                  isStarter: gameState.startingPlayerIndex == rightAi.seatIndex,
                  attachSide: _AnchorAttachSide.top,
                  compact: !isTall,
                  scale: uiScale,
                  onTapBlessings: () =>
                      openInfo(rightAi, PlayerInfoTab.blessings),
                ),
              ),
            ),

            // 3. Four 1:1 Card-Matched Corner Deck Stacks — each on the player's RIGHT hand,
            // rotated radially outward so card back bottoms face each player:
            // Slot 0 (Bottom): 0°, Slot 1 (Left): 90° CW, Slot 2 (Top): 180°, Slot 3 (Right): 270° CW.
            // If top draw card is enchanted, display that enchantment's official card back on top!
            Positioned(
              left: tableLeft + topDeckRect.left,
              top: tableTop + topDeckRect.top,
              child: _CornerDeckStack(
                playerId: topAi.id,
                count: topAi.drawPile.length,
                alive: topAi.isAlive,
                quarterTurns: 2,
                deckWidth: topDeckRect.width,
                deckHeight: topDeckRect.height,
                uiScale: uiScale,
                animationSpeed: widget.animationSpeed,
                topEnchantment: topAi.visibleTopDrawEnchantment,
                emberTier: visualEmberTiers[topAi.id],
                emberExtinguishAnimation: activeExtinguishPlayerId == topAi.id
                    ? _emberCoolingController
                    : null,
                onTap: () => openInfo(topAi, PlayerInfoTab.deck),
              ),
            ),
            Positioned(
              left: tableLeft + rightDeckRect.left,
              top: tableTop + rightDeckRect.top,
              child: _CornerDeckStack(
                playerId: rightAi.id,
                count: rightAi.drawPile.length,
                alive: rightAi.isAlive,
                quarterTurns: 3,
                deckWidth: rightDeckRect.width,
                deckHeight: rightDeckRect.height,
                uiScale: uiScale,
                animationSpeed: widget.animationSpeed,
                topEnchantment: rightAi.visibleTopDrawEnchantment,
                emberTier: visualEmberTiers[rightAi.id],
                emberExtinguishAnimation: activeExtinguishPlayerId == rightAi.id
                    ? _emberCoolingController
                    : null,
                onTap: () => openInfo(rightAi, PlayerInfoTab.deck),
              ),
            ),
            Positioned(
              left: tableLeft + leftDeckRect.left,
              top: tableTop + leftDeckRect.top,
              child: _CornerDeckStack(
                playerId: leftAi.id,
                count: leftAi.drawPile.length,
                alive: leftAi.isAlive,
                quarterTurns: 1,
                deckWidth: leftDeckRect.width,
                deckHeight: leftDeckRect.height,
                uiScale: uiScale,
                animationSpeed: widget.animationSpeed,
                topEnchantment: leftAi.visibleTopDrawEnchantment,
                emberTier: visualEmberTiers[leftAi.id],
                emberExtinguishAnimation: activeExtinguishPlayerId == leftAi.id
                    ? _emberCoolingController
                    : null,
                onTap: () => openInfo(leftAi, PlayerInfoTab.deck),
              ),
            ),
            Positioned(
              left: tableLeft + humanDeckRect.left,
              top: tableTop + humanDeckRect.top,
              child: _CornerDeckStack(
                playerId: human.id,
                count: human.drawPile.length,
                alive: human.isAlive,
                isHuman: true,
                quarterTurns: 0,
                deckWidth: humanDeckRect.width,
                deckHeight: humanDeckRect.height,
                uiScale: uiScale,
                animationSpeed: widget.animationSpeed,
                topEnchantment: human.visibleTopDrawEnchantment,
                emberTier: visualEmberTiers[human.id],
                emberExtinguishAnimation: activeExtinguishPlayerId == human.id
                    ? _emberCoolingController
                    : null,
                onTap: () => openInfo(human, PlayerInfoTab.deck),
              ),
            ),

            // 4. Four Unified Adaptive Stacked Hand Zones (5 flat -> 6..8 overlap -> 9..15 2-row, zero shrink!)
            Positioned(
              left: tableLeft + topHandRect.left,
              top: tableTop + topHandRect.top,
              width: topHandRect.width,
              height: topHandRect.height,
              child: AnimatedBuilder(
                animation: _activeBlindRevealPlayerId == topAi.id
                    ? Listenable.merge([
                        _destroyController,
                        _blindRevealController,
                      ])
                    : _destroyController,
                builder: (_, _) => _AdaptiveStackedHand(
                  player: topAi,
                  cards: visualTopHand,
                  cardWidth: topCardW,
                  cardHeight: topCardH,
                  cardGap: cardGap,
                  animationSpeed: widget.animationSpeed,
                  forceFaceDown: _isBlindOpponentSeat(gameState, topAi.id),
                  hiddenCardIds: _hiddenCardIdsFor(topAi.id),
                  stagedCardId: _pendingRetrospectCardFor(topAi)?.id,
                  visualCardOverrides: visualCardOverrides,
                  destroyProgressForCard: _destroyProgressForCard,
                  blindRevealProgress: _activeBlindRevealPlayerId == topAi.id
                      ? _blindRevealController.value
                      : null,
                  blindRevealIsSelf:
                      _activeBlindRevealPlayerId == topAi.id &&
                      _activeBlindRevealIsSelf,
                ),
              ),
            ),
            Positioned(
              left: tableLeft + humanHandRect.left,
              top: tableTop + humanHandRect.top,
              width: humanHandRect.width,
              height: humanHandRect.height,
              child: AnimatedBuilder(
                animation: _activeBlindRevealPlayerId == human.id
                    ? Listenable.merge([
                        _destroyController,
                        _blindRevealController,
                      ])
                    : _destroyController,
                builder: (_, _) => _AdaptiveStackedHand(
                  player: human,
                  cards: visualHumanHand,
                  cardWidth: humanCardW,
                  cardHeight: humanCardH,
                  cardGap: cardGap,
                  isHuman: true,
                  animationSpeed: widget.animationSpeed,
                  forceFaceDown: _isBlindOpponentSeat(gameState, human.id),
                  hideEmptyPlaceholder: () {
                    final s = resolveSeatStatus(human, gameState);
                    return s.showOnTabletop;
                  }(),
                  hiddenCardIds: _hiddenCardIdsFor(human.id),
                  stagedCardId: _pendingRetrospectCardFor(human)?.id,
                  visualCardOverrides: visualCardOverrides,
                  destroyProgressForCard: _destroyProgressForCard,
                  blindRevealProgress: _activeBlindRevealPlayerId == human.id
                      ? _blindRevealController.value
                      : null,
                  blindRevealIsSelf:
                      _activeBlindRevealPlayerId == human.id &&
                      _activeBlindRevealIsSelf,
                ),
              ),
            ),
            Positioned(
              left: tableLeft + leftHandRect.left,
              top: tableTop + leftHandRect.top,
              width: leftHandRect.width,
              height: leftHandRect.height,
              child: RotatedBox(
                quarterTurns: 1,
                child: AnimatedBuilder(
                  animation: _activeBlindRevealPlayerId == leftAi.id
                      ? Listenable.merge([
                          _destroyController,
                          _blindRevealController,
                        ])
                      : _destroyController,
                  builder: (_, _) => _AdaptiveStackedHand(
                    player: leftAi,
                    cards: visualLeftHand,
                    cardWidth: sideCardW,
                    cardHeight: sideCardH,
                    cardGap: cardGap,
                    alignSingleRowToBottom: true,
                    animationSpeed: widget.animationSpeed,
                    forceFaceDown: _isBlindOpponentSeat(gameState, leftAi.id),
                    hiddenCardIds: _hiddenCardIdsFor(leftAi.id),
                    stagedCardId: _pendingRetrospectCardFor(leftAi)?.id,
                    visualCardOverrides: visualCardOverrides,
                    destroyProgressForCard: _destroyProgressForCard,
                    blindRevealProgress: _activeBlindRevealPlayerId == leftAi.id
                        ? _blindRevealController.value
                        : null,
                    blindRevealIsSelf:
                        _activeBlindRevealPlayerId == leftAi.id &&
                        _activeBlindRevealIsSelf,
                  ),
                ),
              ),
            ),
            Positioned(
              left: tableLeft + rightHandRect.left,
              top: tableTop + rightHandRect.top,
              width: rightHandRect.width,
              height: rightHandRect.height,
              child: RotatedBox(
                quarterTurns: 3,
                child: AnimatedBuilder(
                  animation: _activeBlindRevealPlayerId == rightAi.id
                      ? Listenable.merge([
                          _destroyController,
                          _blindRevealController,
                        ])
                      : _destroyController,
                  builder: (_, _) => _AdaptiveStackedHand(
                    player: rightAi,
                    cards: visualRightHand,
                    cardWidth: sideCardW,
                    cardHeight: sideCardH,
                    cardGap: cardGap,
                    alignSingleRowToBottom: true,
                    animationSpeed: widget.animationSpeed,
                    forceFaceDown: _isBlindOpponentSeat(gameState, rightAi.id),
                    hiddenCardIds: _hiddenCardIdsFor(rightAi.id),
                    stagedCardId: _pendingRetrospectCardFor(rightAi)?.id,
                    visualCardOverrides: visualCardOverrides,
                    destroyProgressForCard: _destroyProgressForCard,
                    blindRevealProgress:
                        _activeBlindRevealPlayerId == rightAi.id
                        ? _blindRevealController.value
                        : null,
                    blindRevealIsSelf:
                        _activeBlindRevealPlayerId == rightAi.id &&
                        _activeBlindRevealIsSelf,
                  ),
                ),
              ),
            ),

            // 5. Central Graphite Elliptical Dial Liquid-Fill Progress Score Meters
            //    Sort dynamically so seats with active delta badges or pointer highlight
            //    always paint above static neighbor nodes (stable ValueKey preserves animation state).
            ...() {
              final activeEvent = gameState.activePlaybackEvent;
              final entries =
                  <
                    ({
                      int visualSlot,
                      PlayerState player,
                      double left,
                      double top,
                      double width,
                      bool compact,
                      bool isHuman,
                    })
                  >[
                    (
                      visualSlot: 2,
                      player: topAi,
                      left: centerX - 35 * dialScale,
                      top: centerY - dialRy * 0.56 - 21 * dialScale,
                      width: 70 * dialScale,
                      compact: true,
                      isHuman: false,
                    ),
                    (
                      visualSlot: 0,
                      player: human,
                      left: centerX - 38 * dialScale,
                      top: centerY + dialRy * 0.55 - 23 * dialScale,
                      width: 76 * dialScale,
                      compact: false,
                      isHuman: true,
                    ),
                    (
                      visualSlot: 1,
                      player: leftAi,
                      left: centerX - dialRx * 0.56 - 31 * dialScale,
                      top: centerY - 21 * dialScale,
                      width: 62 * dialScale,
                      compact: true,
                      isHuman: false,
                    ),
                    (
                      visualSlot: 3,
                      player: rightAi,
                      left: centerX + dialRx * 0.56 - 31 * dialScale,
                      top: centerY - 21 * dialScale,
                      width: 62 * dialScale,
                      compact: true,
                      isHuman: false,
                    ),
                  ];
              int zPriority(
                ({
                  int visualSlot,
                  PlayerState player,
                  double left,
                  double top,
                  double width,
                  bool compact,
                  bool isHuman,
                })
                e,
              ) {
                final hasDelta =
                    activeEvent?.deltaForPlayer(e.player.id) != null;
                final highlighted =
                    isPointerActive &&
                    gameState.activePointerSeatIndex == e.player.seatIndex;
                return (hasDelta ? 4 : 0) +
                    (highlighted ? 2 : 0) +
                    (e.isHuman ? 1 : 0);
              }

              entries.sort((a, b) => zPriority(a).compareTo(zPriority(b)));
              return [
                for (final e in entries)
                  Positioned(
                    key: ValueKey('center_score_slot_${e.visualSlot}'),
                    left: e.left,
                    top: e.top,
                    width: e.width,
                    child: _CenterScoreNode(
                      player: e.player,
                      gameState: gameState,
                      visualSlot: e.visualSlot,
                      compact: e.compact,
                      isHuman: e.isHuman,
                      isBlindHidden: _isDialScoreBlindHidden(
                        gameState,
                        e.player.id,
                      ),
                      scale: dialScale,
                      animationSpeed: widget.animationSpeed,
                      showHpBadge: widget.showDialHpBadge,
                      isPointsLeader:
                          livePointsStandings?.isLeader(e.player.id) ?? false,
                      isHighlighted:
                          isPointerActive &&
                          gameState.activePointerSeatIndex ==
                              e.player.seatIndex,
                    ),
                  ),
              ];
            }(),

            // 5.5. Upright Horizontal Seat Status Badges (above hands, below flight/consume overlays)
            for (final (seatPlayer, handRect) in [
              (topAi, topHandRect.shift(Offset(tableLeft, tableTop))),
              (human, humanHandRect.shift(Offset(tableLeft, tableTop))),
              (leftAi, leftHandRect.shift(Offset(tableLeft, tableTop))),
              (rightAi, rightHandRect.shift(Offset(tableLeft, tableTop))),
            ])
              if (resolveSeatStatus(seatPlayer, gameState).showOnTabletop)
                Positioned(
                  left: handRect.center.dx - 42 * uiScale,
                  top: handRect.center.dy - 14 * uiScale,
                  width: 84 * uiScale,
                  height: 28 * uiScale,
                  child: IgnorePointer(
                    child: Center(
                      child: _SeatStatusBadge(
                        status: resolveSeatStatus(seatPlayer, gameState),
                        scale: uiScale,
                      ),
                    ),
                  ),
                ),

            // 6. Active Card Deal Flight Overlay (parabolic arc + mid-air flip from right-hand deck!)
            if (_activeFlight != null)
              _buildFlyingCardLayer(
                flight: _activeFlight!,
                gameState: gameState,
                tableOffset: Offset(tableLeft, tableTop),
                handRects: [
                  humanHandRect,
                  leftHandRect,
                  topHandRect,
                  rightHandRect,
                ],
                deckRects: [
                  humanDeckRect,
                  leftDeckRect,
                  topDeckRect,
                  rightDeckRect,
                ],
                cardSizes: [
                  Size(humanCardW, humanCardH),
                  Size(sideCardW, sideCardH),
                  Size(topCardW, topCardH),
                  Size(sideCardW, sideCardH),
                ],
                cardGap: cardGap,
                tableCenter: Offset(centerX, centerY),
              ),

            // 7. One-Shot Enchantment Consume Flip Overlay (黄金 / 王国 / 火种: lift -> flip back -> hold -> flip plain!)
            if (_activeConsumeCardId != null &&
                _activeConsumeSeatIndex != null &&
                _activeConsumeEnchantment != null)
              _buildConsumeFlipLayer(
                cardId: _activeConsumeCardId!,
                seatIndex: _activeConsumeSeatIndex!,
                enchantment: _activeConsumeEnchantment!,
                emberTier: _activeConsumeEmberTier,
                isBlind:
                    _activeConsumeIsBlind ||
                    _isBlindOpponentSeat(
                      gameState,
                      gameState.players[_activeConsumeSeatIndex!].id,
                    ),
                visualCardOverrides: visualCardOverrides,
                gameState: gameState,
                tableOffset: Offset(tableLeft, tableTop),
                tableW: tableW,
                tableH: tableH,
                handRects: [
                  humanHandRect,
                  leftHandRect,
                  topHandRect,
                  rightHandRect,
                ],
                cardSizes: [
                  Size(humanCardW, humanCardH),
                  Size(sideCardW, sideCardH),
                  Size(topCardW, topCardH),
                  Size(sideCardW, sideCardH),
                ],
                cardGap: cardGap,
              ),

            // 7.5. Unified In-Hand Card Morph Overlay (换血 -1, 传承/众魂/7的赠物/昭示赤诚 enchant, etc.)
            if (_activeMorph != null)
              ..._buildCardMorphLayers(
                morph: _activeMorph!,
                gameState: gameState,
                tableOffset: Offset(tableLeft, tableTop),
                handRects: [
                  humanHandRect,
                  leftHandRect,
                  topHandRect,
                  rightHandRect,
                ],
                cardSizes: [
                  Size(humanCardW, humanCardH),
                  Size(sideCardW, sideCardH),
                  Size(topCardW, topCardH),
                  Size(sideCardW, sideCardH),
                ],
                cardGap: cardGap,
                uiScale: uiScale,
              ),

            // 8. Round Discard Overlay (通用本轮弃置如裁军 + 回溯专属翻面退场变体)
            if (_activeDiscard != null)
              _buildDiscardLayer(
                discard: _activeDiscard!,
                gameState: gameState,
                tableOffset: Offset(tableLeft, tableTop),
                handRects: [
                  humanHandRect,
                  leftHandRect,
                  topHandRect,
                  rightHandRect,
                ],
                deckRects: [
                  humanDeckRect,
                  leftDeckRect,
                  topDeckRect,
                  rightDeckRect,
                ],
                cardSizes: [
                  Size(humanCardW, humanCardH),
                  Size(sideCardW, sideCardH),
                  Size(topCardW, topCardH),
                  Size(sideCardW, sideCardH),
                ],
                cardGap: cardGap,
              ),

            // 9. Scheme 1 Ember Transfer / Cooling Tactical Arc & Extinguish Overlay
            if (_activeEmberCoolingEvent != null)
              _buildEmberCoolingLayer(
                event: _activeEmberCoolingEvent!,
                isPhase2: _activeEmberCoolingPhase2,
                gameState: gameState,
                tableRect: Rect.fromLTWH(tableLeft, tableTop, tableW, tableH),
                handRects: [
                  humanHandRect,
                  leftHandRect,
                  topHandRect,
                  rightHandRect,
                ],
                deckRects: [
                  humanDeckRect,
                  leftDeckRect,
                  topDeckRect,
                  rightDeckRect,
                ],
                cardSizes: [
                  Size(humanCardW, humanCardH),
                  Size(sideCardW, sideCardH),
                  Size(topCardW, topCardH),
                  Size(sideCardW, sideCardH),
                ],
                cardGap: cardGap,
                dialCenter: Offset(centerX, centerY),
                dialRx: dialRx,
                dialRy: dialRy,
                uiScale: uiScale,
              ),
          ],
        );

        return AnimatedBuilder(
          animation: _bustFeedbackController,
          child: boardStack,
          builder: (context, child) {
            final t = _bustFeedbackController.value;
            Offset shakeOffset = Offset.zero;
            if (_activeBustSeatIndex != null && t > 0.0 && t < 1.0) {
              final decay = (1.0 - t) * (1.0 - t);
              final amp = _activeBustIsSelf ? 4.5 : 2.2;
              shakeOffset = Offset(
                math.sin(t * math.pi * 5.0) * amp * decay,
                math.cos(t * math.pi * 4.0) * (amp * 0.45) * decay,
              );
            }
            return Transform.translate(offset: shakeOffset, child: child);
          },
        );
      },
    );
  }

  Set<String> _hiddenCardIdsFor(String playerId) {
    final ids = <String>{};
    if (_activeFlight?.playerId == playerId) ids.add(_activeFlight!.card.id);
    if (_activeDiscard?.playerId == playerId) ids.add(_activeDiscard!.card.id);
    if (_activeConsumeCardId != null &&
        _activeConsumeSeatIndex != null &&
        widget.gameState.players[_activeConsumeSeatIndex!].id == playerId) {
      ids.add(_activeConsumeCardId!);
    }
    if (_activeMorph != null && _activeMorph!.playerId == playerId) {
      for (final m in _activeMorph!.mutations) {
        ids.add(m.cardId);
      }
    }
    return ids;
  }

  static Offset _deckEmberBadgeCenter(Rect screenDeckRect, double uiScale) =>
      Offset(
        screenDeckRect.right - 6.0 * uiScale,
        screenDeckRect.top + 1.0 * uiScale,
      );

  Widget _buildEmberCoolingLayer({
    required TriggerEvent event,
    required bool isPhase2,
    required GameState gameState,
    required Rect tableRect,
    required List<Rect> handRects,
    required List<Rect> deckRects,
    required List<Size> cardSizes,
    required double cardGap,
    required Offset dialCenter,
    required double dialRx,
    required double dialRy,
    required double uiScale,
  }) {
    final fromId = event.emberCoolingFromPlayerId;
    if (fromId == null) return const SizedBox.shrink();
    final fromPlayer = gameState.players
        .where((p) => p.id == fromId)
        .firstOrNull;
    if (fromPlayer == null) return const SizedBox.shrink();

    final tableOffset = tableRect.topLeft;
    final fromSlot = _toVisualSlot(fromPlayer.seatIndex);
    final isDrawPass = MatchAnimationTimings.isEmberPassEvent(event);
    // Draw-time upgrade pass launches from the latest drawn card (`hand.last`)
    // center (falling back to hand center if empty); round-end cooling launches
    // from the corner deck badge.
    final Offset fromPos;
    if (isDrawPass) {
      final visualHand = _visualHandFor(fromPlayer);
      if (visualHand.isNotEmpty) {
        fromPos = _resolveSeatCardGeometry(
          seatIndex: fromSlot,
          cardIndex: visualHand.length - 1,
          totalCount: visualHand.length,
          tableOffset: tableOffset,
          handRect: handRects[fromSlot],
          cardSize: cardSizes[fromSlot],
          cardGap: cardGap,
        ).center;
      } else {
        fromPos = handRects[fromSlot].shift(tableOffset).center;
      }
    } else {
      fromPos = _deckEmberBadgeCenter(
        deckRects[fromSlot].shift(tableOffset),
        uiScale,
      );
    }

    Offset? toPos;
    final toId = event.emberCoolingToPlayerId;
    if (toId != null) {
      final toPlayer = gameState.players.where((p) => p.id == toId).firstOrNull;
      if (toPlayer != null) {
        final toSlot = _toVisualSlot(toPlayer.seatIndex);
        toPos = _deckEmberBadgeCenter(
          deckRects[toSlot].shift(tableOffset),
          uiScale,
        );
      }
    }

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _emberCoolingController,
          builder: (context, _) => CustomPaint(
            key: const Key('ember_cooling_vfx_layer'),
            painter: _EmberCoolingPainter(
              fromPoint: fromPos,
              toPoint: toPos,
              fromTier: event.emberCoolingFromTier ?? 1,
              toTier: event.emberCoolingToTier,
              progress: _emberCoolingController.value,
              isPhase2: isPhase2,
              isDrawPass: isDrawPass,
              tableRect: tableRect,
              dialCenter: dialCenter,
              dialRx: dialRx,
              dialRy: dialRy,
              uiScale: uiScale,
            ),
          ),
        ),
      ),
    );
  }

  ({Offset center, double width, double height, double angle})
  _resolveSeatCardGeometry({
    required int seatIndex,
    required int cardIndex,
    required int totalCount,
    required Offset tableOffset,
    required Rect handRect,
    required Size cardSize,
    required double cardGap,
  }) {
    final screenHand = handRect.shift(tableOffset);
    switch (seatIndex) {
      case 0: // Human bottom
        final p = _computeHandCardPlacement(
          index: cardIndex,
          totalCount: totalCount,
          maxW: screenHand.width,
          maxH: screenHand.height,
          cardWidth: cardSize.width,
          cardHeight: cardSize.height,
          cardGap: cardGap,
          isHuman: true,
          alignSingleRowToBottom: false,
        );
        return (
          center: Offset(
            screenHand.left + p.center.dx,
            screenHand.top + p.center.dy,
          ),
          width: p.width,
          height: p.height,
          angle: 0.0,
        );
      case 1: // Left AI (90° CW)
        final p = _computeHandCardPlacement(
          index: cardIndex,
          totalCount: totalCount,
          maxW: screenHand.height,
          maxH: screenHand.width,
          cardWidth: cardSize.width,
          cardHeight: cardSize.height,
          cardGap: cardGap,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        return (
          center: Offset(
            screenHand.left + (screenHand.width - p.center.dy),
            screenHand.top + p.center.dx,
          ),
          width: p.width,
          height: p.height,
          angle: math.pi / 2,
        );
      case 2: // Top AI
        final p = _computeHandCardPlacement(
          index: cardIndex,
          totalCount: totalCount,
          maxW: screenHand.width,
          maxH: screenHand.height,
          cardWidth: cardSize.width,
          cardHeight: cardSize.height,
          cardGap: cardGap,
          isHuman: false,
          alignSingleRowToBottom: false,
        );
        return (
          center: Offset(
            screenHand.left + p.center.dx,
            screenHand.top + p.center.dy,
          ),
          width: p.width,
          height: p.height,
          angle: 0.0,
        );
      default: // Right AI (270° CW)
        final p = _computeHandCardPlacement(
          index: cardIndex,
          totalCount: totalCount,
          maxW: screenHand.height,
          maxH: screenHand.width,
          cardWidth: cardSize.width,
          cardHeight: cardSize.height,
          cardGap: cardGap,
          isHuman: false,
          alignSingleRowToBottom: true,
        );
        return (
          center: Offset(
            screenHand.left + p.center.dy,
            screenHand.top + (screenHand.height - p.center.dx),
          ),
          width: p.width,
          height: p.height,
          angle: -math.pi / 2,
        );
    }
  }

  Widget _buildDiscardLayer({
    required _PendingDiscardCard discard,
    required GameState gameState,
    required Offset tableOffset,
    required List<Rect> handRects,
    required List<Rect> deckRects,
    required List<Size> cardSizes,
    required double cardGap,
  }) {
    final seat = discard.seatIndex;
    final slot = _toVisualSlot(seat);
    final player = gameState.players[seat];
    final visualHand = _visualHandFor(player);
    final cardIdx = visualHand.indexWhere((c) => c.id == discard.card.id);
    if (cardIdx < 0) return const SizedBox.shrink();

    final geom = _resolveSeatCardGeometry(
      seatIndex: slot,
      cardIndex: cardIdx,
      totalCount: visualHand.length,
      tableOffset: tableOffset,
      handRect: handRects[slot],
      cardSize: cardSizes[slot],
      cardGap: cardGap,
    );
    final slotCenter = geom.center;
    final deckCenter = deckRects[slot].shift(tableOffset).center;
    final targetW = geom.width;
    final targetH = geom.height;
    final angle = geom.angle;
    final inwardDir = switch (slot) {
      0 => const Offset(0, -1),
      1 => const Offset(1, 0),
      2 => const Offset(0, 1),
      _ => const Offset(-1, 0),
    };

    final isRetrospect = discard.isRetrospect;
    final isBlind =
        _isBlindOpponentSeat(gameState, discard.playerId) ||
        discard.card.isBlindHidden;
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
          final liftT = t < 0.28
              ? Curves.easeOutCubic.transform(t / 0.28)
              : 1.0;
          final liftedPos = slotCenter + inwardDir * (14.0 * liftT);
          final retractT = t >= 0.58
              ? Curves.easeInCubic.transform((t - 0.58) / 0.42)
              : 0.0;

          pos = Offset.lerp(liftedPos, deckCenter, 0.42 * retractT)!;
          scale = (1.0 + 0.12 * liftT) * (1.0 - 0.44 * retractT);
          rot = angle;
          opacity = (1.0 - retractT).clamp(0.0, 1.0);

          if (isBlind) {
            // Blind Box: stay card-back throughout retrospect discard!
            faceUp = false;
            flipScaleX = 1.0;
            if (t >= 0.28 && t < 0.58) {
              ringProgress = (t - 0.28) / 0.30;
            }
          } else if (t < 0.28) {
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
          final liftT = t < 0.30
              ? Curves.easeOutCubic.transform(t / 0.30)
              : 1.0;
          final slideT = t >= 0.30
              ? Curves.easeInCubic.transform((t - 0.30) / 0.70)
              : 0.0;
          final tangentDir = Offset(-inwardDir.dy, inwardDir.dx);
          pos =
              slotCenter +
              inwardDir * (10.0 * liftT + 14.0 * slideT) -
              tangentDir * (14.0 * slideT);
          scale = (1.0 + 0.08 * liftT) * (1.0 - 0.34 * slideT);
          flipScaleX = 1.0;
          rot = angle - 0.16 * slideT;
          opacity = (1.0 - slideT).clamp(0.0, 1.0);
          faceUp = !isBlind;
        }

        final showBadge = t >= 0.08 && t <= 0.85;
        final discardBackEnch = isRetrospect
            ? CardEnchantment.retrospect
            : (discard.card.enchantment == CardEnchantment.ember
                  ? null
                  : discard.card.enchantment);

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
                          backEnchantment: discardBackEnch,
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
                          color: EndfieldColors.dialDark.withValues(
                            alpha: 0.92,
                          ),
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
    required int emberTier,
    required bool isBlind,
    required Map<String, PlayingCard> visualCardOverrides,
    required GameState gameState,
    required Offset tableOffset,
    required double tableW,
    required double tableH,
    required List<Rect> handRects,
    required List<Size> cardSizes,
    required double cardGap,
  }) {
    final player = gameState.players[seatIndex];
    final slot = _toVisualSlot(seatIndex);
    final visualHand = _visualHandFor(player);
    final cardIdx = visualHand.indexWhere((c) => c.id == cardId);
    if (cardIdx < 0) return const SizedBox.shrink();

    final rawCard = visualCardOverrides[cardId] ?? visualHand[cardIdx];
    final enchantedCard = rawCard.copyWith(
      enchantment: enchantment,
      emberTier: enchantment == CardEnchantment.ember ? emberTier : null,
    );
    final plainCard = rawCard.copyWith(clearEnchantment: true);
    final accent = EndfieldColors.enchantmentColor(enchantment);

    final geom = _resolveSeatCardGeometry(
      seatIndex: slot,
      cardIndex: cardIdx,
      totalCount: visualHand.length,
      tableOffset: tableOffset,
      handRect: handRects[slot],
      cardSize: cardSizes[slot],
      cardGap: cardGap,
    );
    final slotCenter = geom.center;
    final targetW = geom.width;
    final targetH = geom.height;
    final angle = geom.angle;
    final screenHand = handRects[slot].shift(tableOffset);
    final showcaseCenter = switch (slot) {
      0 => Offset(tableOffset.dx + tableW / 2, screenHand.center.dy - 20),
      1 => Offset(screenHand.center.dx + 22, tableOffset.dy + tableH / 2),
      2 => Offset(tableOffset.dx + tableW / 2, screenHand.center.dy + 20),
      _ => Offset(screenHand.center.dx - 22, tableOffset.dy + tableH / 2),
    };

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
        final scale = 1.0 + (isBlind ? 0.24 : 0.30) * posFactor;

        if (isBlind) {
          // Blind Box opponent consume: NEVER reveal card face!
          if (enchantment == CardEnchantment.ember) {
            // Ember pulses scorched flame aura on top of the normal card back.
            final flamePulse = math.sin(t * math.pi * 3.0).abs();
            final glowStrength = posFactor * (0.45 + 0.55 * flamePulse);
            return Positioned(
              left: pos.dx - targetW / 2,
              top: pos.dy - targetH / 2,
              width: targetW,
              height: targetH,
              child: IgnorePointer(
                child: Transform.rotate(
                  angle: angle,
                  child: Transform.scale(
                    scale: scale,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3.0),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withValues(
                                  alpha: (0.78 * glowStrength).clamp(0.0, 0.92),
                                ),
                                blurRadius: 14 * glowStrength + 4,
                                spreadRadius: 2.0 * glowStrength,
                              ),
                            ],
                          ),
                          child: PlayingCardWidget(
                            card: plainCard,
                            faceUp: false,
                            backEnchantment: null,
                            width: targetW,
                            height: targetH,
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _BlindEmberFlashPainter(
                              progress: t,
                              intensity: glowStrength,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          // Gold / Kingdom under Blind Box: enchanted card back -> spin -> plain card back.
          double blindFlipScaleX = 1.0;
          CardEnchantment? activeBack = enchantment;
          if (t >= 0.32 && t < 0.68) {
            final u = (t - 0.32) / 0.36;
            if (u < 0.5) {
              activeBack = enchantment;
              blindFlipScaleX = (1.0 - u * 2.0).clamp(0.05, 1.0);
            } else {
              activeBack = null;
              blindFlipScaleX = ((u - 0.5) * 2.0).clamp(0.05, 1.0);
            }
          } else if (t >= 0.68) {
            activeBack = null;
          }
          final peakGlow = (0.35 + 0.65 * math.sin(t * math.pi)) * posFactor;
          return Positioned(
            left: pos.dx - targetW / 2,
            top: pos.dy - targetH / 2,
            width: targetW,
            height: targetH,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scaleX: scale * blindFlipScaleX,
                  scaleY: scale,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3.0),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(
                            alpha: peakGlow.clamp(0.0, 0.88),
                          ),
                          blurRadius: 12 * posFactor + 3,
                          spreadRadius: activeBack != null ? 1.5 : 0.6,
                        ),
                      ],
                    ),
                    child: PlayingCardWidget(
                      card: plainCard,
                      faceUp: false,
                      backEnchantment: activeBack,
                      width: targetW,
                      height: targetH,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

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

        final haloPulse = showBack
            ? 0.55 + 0.45 * math.sin((t - 0.38) / 0.26 * math.pi)
            : 0.35;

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

  List<Widget> _buildCardMorphLayers({
    required _PendingCardMorph morph,
    required GameState gameState,
    required Offset tableOffset,
    required List<Rect> handRects,
    required List<Size> cardSizes,
    required double cardGap,
    required double uiScale,
  }) {
    final player = gameState.players[morph.seatIndex];
    final slot = _toVisualSlot(morph.seatIndex);
    final visualHand = _visualHandFor(player);
    final inwardDir = switch (slot) {
      0 => const Offset(0, -1),
      1 => const Offset(1, 0),
      2 => const Offset(0, 1),
      _ => const Offset(-1, 0),
    };

    // Match each mutation to its current hand slot and preserve visual order.
    final resolved = <({CardMutationRecord record, int handIdx})>[];
    for (final m in morph.mutations) {
      final idx = visualHand.indexWhere((c) => c.id == m.cardId);
      if (idx >= 0) {
        resolved.add((record: m, handIdx: idx));
      }
    }
    if (resolved.isEmpty) return const [];
    resolved.sort((a, b) => a.handIdx.compareTo(b.handIdx));

    final total = resolved.length;
    final isSingle = total == 1;
    const maxStaggerSpan = 0.28;
    const cardWindow = 1.0 - maxStaggerSpan;
    final forceFaceDown = _isBlindOpponentSeat(gameState, morph.playerId);

    return [
      for (int i = 0; i < total; i++)
        _buildSingleMorphCard(
          record: resolved[i].record,
          handIdx: resolved[i].handIdx,
          totalHandCount: visualHand.length,
          slot: slot,
          inwardDir: inwardDir,
          startFrac: isSingle ? 0.0 : (i / (total - 1)) * maxStaggerSpan,
          windowFrac: isSingle ? 1.0 : cardWindow,
          isSingle: isSingle,
          forceFaceDown: forceFaceDown,
          tableOffset: tableOffset,
          handRect: handRects[slot],
          cardSize: cardSizes[slot],
          cardGap: cardGap,
          uiScale: uiScale,
        ),
    ];
  }

  Widget _buildSingleMorphCard({
    required CardMutationRecord record,
    required int handIdx,
    required int totalHandCount,
    required int slot,
    required Offset inwardDir,
    required double startFrac,
    required double windowFrac,
    required bool isSingle,
    required bool forceFaceDown,
    required Offset tableOffset,
    required Rect handRect,
    required Size cardSize,
    required double cardGap,
    required double uiScale,
  }) {
    final geom = _resolveSeatCardGeometry(
      seatIndex: slot,
      cardIndex: handIdx,
      totalCount: totalHandCount,
      tableOffset: tableOffset,
      handRect: handRect,
      cardSize: cardSize,
      cardGap: cardGap,
    );
    final slotCenter = geom.center;
    final targetW = geom.width;
    final targetH = geom.height;
    final angle = geom.angle;
    final spec = _resolveCardMorphBadge(record);

    return AnimatedBuilder(
      animation: _morphController,
      builder: (context, _) {
        final t = _morphController.value;
        final u = ((t - startFrac) / windowFrac).clamp(0.0, 1.0);

        final double liftT;
        if (u < 0.22) {
          liftT = Curves.easeOutCubic.transform(u / 0.22);
        } else if (u > 0.78) {
          liftT = 1.0 - Curves.easeInCubic.transform((u - 0.78) / 0.22);
        } else {
          liftT = 1.0;
        }

        final liftDist = (isSingle ? 13.0 : 8.5) * uiScale;
        final pos = slotCenter + inwardDir * (liftDist * liftT);
        final scale = 1.0 + (isSingle ? 0.20 : 0.12) * liftT;

        double flipScaleX = 1.0;
        bool showAfter = false;
        if (u >= 0.24 && u < 0.40) {
          final f = Curves.easeInQuad.transform((u - 0.24) / 0.16);
          flipScaleX = (1.0 - f * 0.94).clamp(0.06, 1.0);
        } else if (u >= 0.40 && u < 0.58) {
          showAfter = true;
          final f = Curves.easeOutCubic.transform((u - 0.40) / 0.18);
          flipScaleX = (0.06 + f * 0.94).clamp(0.06, 1.0);
        } else if (u >= 0.58) {
          showAfter = true;
        }

        final glowPhase = ((u - 0.18) / 0.66).clamp(0.0, 1.0);
        final glowStrength = math.sin(glowPhase * math.pi);

        final double badgeOpacity;
        if (u < 0.28 || u > 0.98) {
          badgeOpacity = 0.0;
        } else if (u < 0.42) {
          badgeOpacity = Curves.easeOut.transform((u - 0.28) / 0.14);
        } else if (u > 0.82) {
          badgeOpacity = 1.0 - Curves.easeIn.transform((u - 0.82) / 0.16);
        } else {
          badgeOpacity = 1.0;
        }
        final badgeDrift = ((u - 0.28) / 0.70).clamp(0.0, 1.0) * 6.0 * uiScale;

        final compactBadge = targetW < 38.0 * uiScale && spec.glyph != null;

        return Positioned(
          left: pos.dx - targetW / 2,
          top: pos.dy - targetH / 2,
          width: targetW,
          height: targetH,
          child: IgnorePointer(
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: angle,
                  child: Transform.scale(
                    scaleX: scale * flipScaleX,
                    scaleY: scale,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3.0),
                        boxShadow: glowStrength > 0.01
                            ? [
                                BoxShadow(
                                  color: spec.accent.withValues(
                                    alpha: 0.62 * glowStrength,
                                  ),
                                  blurRadius: 11 * glowStrength + 2,
                                  spreadRadius: 1.4 * glowStrength,
                                ),
                              ]
                            : const [],
                      ),
                      child: Builder(
                        builder: (_) {
                          final activeCard = showAfter
                              ? record.after
                              : record.before;
                          final faceUp =
                              !forceFaceDown && !activeCard.isBlindHidden;
                          return PlayingCardWidget(
                            card: activeCard,
                            faceUp: faceUp,
                            backEnchantment: faceUp
                                ? null
                                : (activeCard.enchantment ==
                                          CardEnchantment.ember
                                      ? null
                                      : activeCard.enchantment),
                            width: targetW,
                            height: targetH,
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if (badgeOpacity > 0.01)
                  OverflowBox(
                    maxWidth: math.max(targetW * 2.2, 88.0 * uiScale),
                    maxHeight: math.max(targetH, 36.0 * uiScale),
                    child: Transform.translate(
                      offset: Offset(0, -badgeDrift),
                      child: Opacity(
                        opacity: badgeOpacity,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: (compactBadge ? 3.5 : 5.0) * uiScale,
                            vertical: 2.0 * uiScale,
                          ),
                          decoration: BoxDecoration(
                            color: EndfieldColors.dialDark.withValues(
                              alpha: 0.94,
                            ),
                            border: Border.all(
                              color: spec.accent,
                              width: 1.1 * uiScale,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (spec.glyph != null)
                                spec.glyph!(11.0 * uiScale),
                              if (spec.glyph != null &&
                                  !compactBadge &&
                                  spec.label.isNotEmpty)
                                SizedBox(width: 2.5 * uiScale),
                              if (!compactBadge && spec.label.isNotEmpty)
                                Text(
                                  spec.label,
                                  style: TextStyle(
                                    fontSize: 9.0 * uiScale,
                                    fontWeight: FontWeight.w900,
                                    color: spec.textColor,
                                    height: 1.0,
                                  ),
                                ),
                            ],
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
    );
  }

  ({
    Color accent,
    Color textColor,
    String label,
    Widget Function(double size)? glyph,
  })
  _resolveCardMorphBadge(CardMutationRecord record) {
    final before = record.before;
    final after = record.after;

    // 1. Enchantment gained or changed (传承 / 众魂 / 7的赠物 / 昭示赤诚)
    if (after.enchantment != null && after.enchantment != before.enchantment) {
      final ench = after.enchantment!;
      final color = EndfieldColors.enchantmentColor(ench);
      return (
        accent: color,
        textColor: Colors.white,
        label: ench.label,
        glyph: (size) =>
            ChangeGlyphIcon.enchantment(ench, size: size, color: color),
      );
    }

    // 2. Number card value shift (换血 -1, etc.)
    if (before.isNumberCard &&
        after.isNumberCard &&
        before.effectiveValue != after.effectiveValue) {
      final delta = after.effectiveValue - before.effectiveValue;
      return (
        accent: delta < 0 ? EndfieldColors.magenta : EndfieldColors.emerald,
        textColor: delta < 0 ? EndfieldColors.yellow : Colors.white,
        label: delta > 0 ? '+$delta' : '$delta',
        glyph: null,
      );
    }

    // 3. Suit changed
    if (before.suit != after.suit) {
      final color = after.suit.isRed ? EndfieldColors.magenta : Colors.white;
      return (
        accent: after.suit.isRed
            ? EndfieldColors.magenta
            : EndfieldColors.yellow,
        textColor: Colors.white,
        label: after.suit.label,
        glyph: (size) =>
            ChangeGlyphIcon.suit(after.suit, size: size, color: color),
      );
    }

    // 4. Generic rank transformation fallback
    return (
      accent: EndfieldColors.yellow,
      textColor: EndfieldColors.yellow,
      label: '→${after.displayLabel}',
      glyph: null,
    );
  }

  Widget _buildFlyingCardLayer({
    required _FlyingDealCard flight,
    required GameState gameState,
    required Offset tableOffset,
    required List<Rect> handRects,
    required List<Rect> deckRects,
    required List<Size> cardSizes,
    required double cardGap,
    required Offset tableCenter,
  }) {
    final seat = flight.seatIndex;
    final slot = _toVisualSlot(seat);
    final player = gameState.players[seat];
    final visualHand = _visualHandFor(player);
    final cardIdx = visualHand.indexWhere((c) => c.id == flight.card.id);
    if (cardIdx < 0) return const SizedBox.shrink();

    final geom = _resolveSeatCardGeometry(
      seatIndex: slot,
      cardIndex: cardIdx,
      totalCount: visualHand.length,
      tableOffset: tableOffset,
      handRect: handRects[slot],
      cardSize: cardSizes[slot],
      cardGap: cardGap,
    );
    final startCenter = deckRects[slot].shift(tableOffset).center;
    final endCenter = geom.center;
    final targetW = geom.width;
    final targetH = geom.height;
    final targetAngle = geom.angle;

    // Pull Bezier midpoint gently toward table center for a natural table-skim curve.
    final mid = Offset.lerp(startCenter, endCenter, 0.5)!;
    final controlPoint = Offset.lerp(mid, tableCenter, 0.20)!;
    final startAngle = targetAngle + (slot.isEven ? 0.22 : -0.22);
    final isBlindFlight =
        flight.isBlindCard ||
        _isBlindOpponentSeat(gameState, flight.playerId) ||
        flight.card.isBlindHidden;
    final safeBackEnch = flight.backEnchantment == CardEnchantment.ember
        ? null
        : flight.backEnchantment;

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

        // Quick face-down -> face-up mid-air flip during first 26% of flight
        // (suppressed under Blind Box for opponents so card stays face-down!).
        const flipPoint = 0.26;
        final bool showFace = !isBlindFlight && rawT >= flipPoint;
        final double flipScaleX = isBlindFlight
            ? 1.0
            : (rawT < flipPoint
                  ? (1.0 - (rawT / flipPoint)).clamp(0.08, 1.0)
                  : ((rawT - flipPoint) / 0.22).clamp(0.08, 1.0));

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
                    backEnchantment: safeBackEnch,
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
    required this.dialRx,
    required this.dialRy,
    required this.dialCenterYOffset,
    required this.pointerAngle,
    required this.isActivePhase,
    required this.handMats,
    required this.deckSlots,
    this.uiScale = 1.0,
    this.seatHps = const [10, 10, 10, 10],
    this.seatMaxHp = 10,
    this.showHpArcs = true,
    this.dangerHpThreshold = 0,
    this.bustPulseStrength = 0.0,
    this.bustSeatIndex,
    this.bustIsSelf = false,
    this.winnerSweepSeats = const [],
    this.winnerSweepProgress = 0.0,
  });

  final double dialRx;
  final double dialRy;
  final double dialCenterYOffset;
  final double pointerAngle;
  final bool isActivePhase;
  final List<Rect> handMats;
  final List<Rect> deckSlots;
  final double uiScale;
  final List<int> seatHps;
  final int seatMaxHp;
  final bool showHpArcs;
  final int dangerHpThreshold;
  final double bustPulseStrength;
  final int? bustSeatIndex;
  final bool bustIsSelf;
  final List<int> winnerSweepSeats;
  final double winnerSweepProgress;

  static double _sectorCenterAngle(int seatIndex) {
    return switch (seatIndex % 4) {
      0 => math.pi / 2,
      1 => math.pi,
      2 => 3 * math.pi / 2,
      _ => 0.0,
    };
  }

  static int _handMatIndexForSeat(int seatIndex) {
    return switch (seatIndex % 4) {
      0 => 1, // human bottom
      1 => 2, // left
      2 => 0, // top
      _ => 3, // right
    };
  }

  Path _buildDialSectorPath({
    required Offset center,
    required double outerRx,
    required double outerRy,
    required double innerRadius,
    required int seatIndex,
  }) {
    final startAngle = _sectorCenterAngle(seatIndex) - math.pi / 4;
    const sweepAngle = math.pi / 2;
    final outerRect = Rect.fromCenter(
      center: center,
      width: outerRx * 2,
      height: outerRy * 2,
    );
    final innerRect = Rect.fromCircle(center: center, radius: innerRadius);
    return Path()
      ..moveTo(
        center.dx + math.cos(startAngle) * innerRadius,
        center.dy + math.sin(startAngle) * innerRadius,
      )
      ..lineTo(
        center.dx + math.cos(startAngle) * outerRx,
        center.dy + math.sin(startAngle) * outerRy,
      )
      ..arcTo(outerRect, startAngle, sweepAngle, false)
      ..lineTo(
        center.dx + math.cos(startAngle + sweepAngle) * innerRadius,
        center.dy + math.sin(startAngle + sweepAngle) * innerRadius,
      )
      ..arcTo(innerRect, startAngle + sweepAngle, -sweepAngle, false)
      ..close();
  }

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
    final rx = dialRx;
    final ry = dialRy;
    final minR = math.min(rx, ry);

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

    // 2b. Subtle concentric blueprint locator ellipses radiating from dial center
    final locatorRingPaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: (rx + 28 * uiScale) * 2,
        height: (ry + 24 * uiScale) * 2,
      ),
      locatorRingPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: (rx + 68 * uiScale) * 2,
        height: (ry + 58 * uiScale) * 2,
      ),
      locatorRingPaint,
    );

    // 2c. Four 45° diagonal dashed sightlines connecting dial to corners
    final sightlinePaint = Paint()
      ..color = const Color(0xFF152331).withValues(alpha: 0.085)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final outerSightLen = math.max(size.width, size.height) * 0.44;
    for (int i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * (math.pi / 2);
      final dir = Offset(math.cos(a), math.sin(a));
      final start = Offset(
        center.dx + math.cos(a) * (rx + 11),
        center.dy + math.sin(a) * (ry + 11),
      );
      _drawDashedLine(
        canvas,
        start,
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
      final matRect = handMats[i]
          .inflate(4.0 * uiScale)
          .intersect(innerRect.deflate(2));
      final rrect = RRect.fromRectAndRadius(
        matRect,
        const Radius.circular(3.0),
      );
      canvas.drawRRect(rrect, matFillPaint);
      canvas.drawRRect(rrect, matStrokePaint);

      // Tiny corner ticks on each tray for precision drafting polish
      final tickPaint = Paint()
        ..color = const Color(0xFF9AA4AF)
        ..strokeWidth = 1.0;
      const t = 4.5;
      // Top-left & bottom-right micro ticks
      canvas.drawLine(
        matRect.topLeft,
        matRect.topLeft + const Offset(t, 0),
        tickPaint,
      );
      canvas.drawLine(
        matRect.topLeft,
        matRect.topLeft + const Offset(0, t),
        tickPaint,
      );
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

      // Vermilion pulse highlight on the busting seat's hand mat tray
      if (bustPulseStrength > 0.001 &&
          bustSeatIndex != null &&
          _handMatIndexForSeat(bustSeatIndex!) == i) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = EndfieldColors.magenta.withValues(
              alpha: (bustIsSelf ? 0.24 : 0.16) * bustPulseStrength,
            ),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = EndfieldColors.magenta.withValues(
              alpha: (bustIsSelf ? 0.88 : 0.65) * bustPulseStrength,
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth = bustIsSelf ? 2.2 : 1.6,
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

    // 2g. Vermilion perimeter edge pulse across inner tabletop on bust
    if (bustPulseStrength > 0.001) {
      final edgeAlpha = (bustIsSelf ? 0.18 : 0.08) * bustPulseStrength;
      final frameAlpha = (bustIsSelf ? 0.82 : 0.48) * bustPulseStrength;
      canvas.drawRect(
        innerRect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.center,
            radius: 0.92,
            colors: [
              EndfieldColors.magenta.withValues(alpha: 0.0),
              EndfieldColors.magenta.withValues(alpha: edgeAlpha * 0.45),
              EndfieldColors.magenta.withValues(alpha: edgeAlpha),
            ],
            stops: const [0.46, 0.78, 1.0],
          ).createShader(innerRect),
      );
      canvas.drawRect(
        innerRect.deflate(1.2),
        Paint()
          ..color = EndfieldColors.magenta.withValues(alpha: frameAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = bustIsSelf ? 2.6 : 1.6,
      );
    }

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

    // 4. Upgraded Center Elliptical Dial (Scheme A): dual-ring precision bezel + elliptical ticks + true-circle needle pod
    final shadowOval = Rect.fromCenter(
      center: center,
      width: (rx + 7) * 2,
      height: (ry + 7) * 2,
    );
    final collarOval = Rect.fromCenter(
      center: center,
      width: (rx + 5.5) * 2,
      height: (ry + 5.5) * 2,
    );
    final coreOval = Rect.fromCenter(
      center: center,
      width: rx * 2,
      height: ry * 2,
    );
    final innerOval = Rect.fromCenter(
      center: center,
      width: rx * 0.84 * 2,
      height: ry * 0.84 * 2,
    );

    canvas.drawOval(
      shadowOval,
      Paint()
        ..color = const Color(0x20152331)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    // Outer metallic-drafting bezel collar
    canvas.drawOval(collarOval, Paint()..color = const Color(0xFFDFE3E6));
    canvas.drawOval(
      collarOval,
      Paint()
        ..color = const Color(0xFF8C97A3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    // Main graphite dial core
    canvas.drawOval(coreOval, Paint()..color = EndfieldColors.dialDark);
    canvas.drawOval(
      coreOval,
      Paint()
        ..color = EndfieldColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Faint inner compass ellipse & 4 diagonal quadrant dividers separating the 4 score nodes
    canvas.drawOval(
      innerOval,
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
        center + Offset(math.cos(a), math.sin(a)) * (minR * 0.25),
        Offset(
          center.dx + math.cos(a) * rx * 0.84,
          center.dy + math.sin(a) * ry * 0.84,
        ),
        quadPaint,
      );
    }

    // 4a. Bust vermilion quadrant pulse inside center dial (underneath needle & ticks)
    if (bustPulseStrength > 0.001 && bustSeatIndex != null) {
      final bustSector = _buildDialSectorPath(
        center: center,
        outerRx: rx - 1.5,
        outerRy: ry - 1.5,
        innerRadius: minR * 0.24,
        seatIndex: bustSeatIndex!,
      );
      canvas.drawPath(
        bustSector,
        Paint()
          ..color = EndfieldColors.magenta.withValues(
            alpha: (bustIsSelf ? 0.42 : 0.30) * bustPulseStrength,
          ),
      );
    }

    // 4b. Settlement 1st-place golden sector sweep inside center dial (underneath needle!)
    if (winnerSweepSeats.isNotEmpty &&
        winnerSweepProgress > 0.0 &&
        winnerSweepProgress < 1.0) {
      final envelope = math.sin(math.pi * winnerSweepProgress);
      final eased = Curves.easeInOutCubic.transform(winnerSweepProgress);
      const beamRect = Rect.fromLTRB(0.0, -0.44, 1.12, 0.44);

      for (final seatIdx in winnerSweepSeats) {
        final sectorPath = _buildDialSectorPath(
          center: center,
          outerRx: rx - 1.5,
          outerRy: ry - 1.5,
          innerRadius: minR * 0.24,
          seatIndex: seatIdx,
        );
        final startAngle = _sectorCenterAngle(seatIdx) - math.pi / 4;
        const sectorSpan = math.pi / 2;
        final beamAngle = startAngle - 0.18 + (sectorSpan + 0.36) * eased;

        canvas.save();
        canvas.clipPath(sectorPath);

        // Soft ambient gold wash across winning sector
        canvas.drawPath(
          sectorPath,
          Paint()
            ..color = EndfieldColors.yellow.withValues(alpha: 0.16 * envelope),
        );

        // Sweeping golden specular band mapped cleanly in normalized ellipse space
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.scale(rx, ry);
        canvas.rotate(beamAngle);
        canvas.drawRect(
          beamRect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                EndfieldColors.gold.withValues(alpha: 0.0),
                EndfieldColors.gold.withValues(alpha: 0.42 * envelope),
                EndfieldColors.yellow.withValues(alpha: 0.78 * envelope),
                Colors.white.withValues(alpha: 0.88 * envelope),
                EndfieldColors.yellow.withValues(alpha: 0.65 * envelope),
                EndfieldColors.gold.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.24, 0.43, 0.50, 0.60, 1.0],
            ).createShader(beamRect),
        );
        canvas.restore();
        canvas.restore();

        // Crisp golden rim highlight arc along the winning sector's elliptical bezel
        final sweepArcRect = Rect.fromCenter(
          center: center,
          width: (rx + 2.8) * 2,
          height: (ry + 2.8) * 2,
        );
        canvas.drawArc(
          sweepArcRect,
          startAngle,
          sectorSpan,
          false,
          Paint()
            ..color = EndfieldColors.gold.withValues(alpha: 0.48 * envelope)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.2
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawArc(
          sweepArcRect,
          startAngle,
          sectorSpan,
          false,
          Paint()
            ..color = EndfieldColors.yellow.withValues(alpha: 0.95 * envelope)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.8
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 36 fine perimeter instrument ticks pointing inward along the exact ellipse normal
    // (skip ticks inside the 4 quadrant HP gauge spans when survival HP arcs are shown)
    final tickPaint = Paint()
      ..color = EndfieldColors.dialRule
      ..strokeWidth = 1.0;
    for (int i = 0; i < 36; i++) {
      final mod9 = i % 9;
      if (showHpArcs && (mod9 <= 2 || mod9 >= 7)) continue;
      final a = (i / 36) * 2 * math.pi;
      final cosA = math.cos(a);
      final sinA = math.sin(a);
      final px = center.dx + cosA * rx;
      final py = center.dy + sinA * ry;
      // Outward normal of ellipse (x/rx)^2 + (y/ry)^2 = 1 is proportional to (cosA/rx, sinA/ry)
      var nx = cosA / rx;
      var ny = sinA / ry;
      final nLen = math.sqrt(nx * nx + ny * ny);
      nx /= nLen;
      ny /= nLen;
      const tickLen = 3.5;
      canvas.drawLine(
        Offset(px - nx * 2.0, py - ny * 2.0),
        Offset(px - nx * (2.0 + tickLen), py - ny * (2.0 + tickLen)),
        tickPaint,
      );
    }

    // 4c. Four-quadrant 10-segment curved HP gauges embedded in the dial's inner instrument track
    // (hidden in MatchFormat.points where numeric carrot-point badges are always displayed).
    if (showHpArcs) {
      final maxPips = seatMaxHp.clamp(1, 20);
      final hpTrackInset = 4.8 * uiScale;
      final hpTrackRect = Rect.fromCenter(
        center: center,
        width: math.max(20.0, (rx - hpTrackInset) * 2),
        height: math.max(20.0, (ry - hpTrackInset) * 2),
      );
      final hpEmptyPaint = Paint()
        ..color = EndfieldColors.dialRule.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 * uiScale
        ..strokeCap = StrokeCap.butt;
      final hpEliminatedPaint = Paint()
        ..color = EndfieldColors.dialRule.withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * uiScale
        ..strokeCap = StrokeCap.butt;
      final hpFilledPaint = Paint()
        ..color = EndfieldColors.magenta.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.1 * uiScale
        ..strokeCap = StrokeCap.butt;
      final hpDangerGlowPaint = Paint()
        ..color = EndfieldColors.magenta.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.8 * uiScale
        ..strokeCap = StrokeCap.butt;
      final hpDangerPaint = Paint()
        ..color = const Color(0xFFFF4A33)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.3 * uiScale
        ..strokeCap = StrokeCap.butt;

      for (int slot = 0; slot < 4; slot++) {
        final hp = (slot < seatHps.length ? seatHps[slot] : 0).clamp(
          0,
          maxPips,
        );
        final alive = hp > 0;
        final isDanger = alive && hp <= dangerHpThreshold;
        final centerAngle = _sectorCenterAngle(slot);
        // Slightly wider angular span on left/right so physical arc lengths feel visually uniform
        final totalSpan = (slot == 1 || slot == 3)
            ? (54.0 * math.pi / 180.0)
            : (50.0 * math.pi / 180.0);
        final segStep = totalSpan / maxPips;
        final gapAngle = segStep * 0.24;
        final segSweep = segStep - gapAngle;
        // Top & Bottom fill left -> right; Left & Right fill bottom -> top
        final reverseDirection = slot == 0 || slot == 3;
        final arcStartBase = reverseDirection
            ? (centerAngle + totalSpan / 2)
            : (centerAngle - totalSpan / 2);

        for (int pip = 0; pip < maxPips; pip++) {
          final segStart = reverseDirection
              ? (arcStartBase - pip * segStep - gapAngle / 2 - segSweep)
              : (arcStartBase + pip * segStep + gapAngle / 2);
          final isFilled = alive && pip < hp;
          if (isFilled) {
            if (isDanger) {
              canvas.drawArc(
                hpTrackRect,
                segStart,
                segSweep,
                false,
                hpDangerGlowPaint,
              );
              canvas.drawArc(
                hpTrackRect,
                segStart,
                segSweep,
                false,
                hpDangerPaint,
              );
            } else {
              canvas.drawArc(
                hpTrackRect,
                segStart,
                segSweep,
                false,
                hpFilledPaint,
              );
            }
          } else {
            canvas.drawArc(
              hpTrackRect,
              segStart,
              segSweep,
              false,
              alive ? hpEmptyPaint : hpEliminatedPaint,
            );
          }
        }
      }
    }

    // Dynamic highlighted bezel arc smoothly tracking pointerAngle along the elliptical rim!
    const arcSweep = 1.18; // ~68° sector highlight
    final arcColor = isActivePhase
        ? EndfieldColors.yellow
        : const Color(0xFF5CB8CC).withValues(alpha: 0.82);
    final arcRect = Rect.fromCenter(
      center: center,
      width: (rx + 2.8) * 2,
      height: (ry + 2.8) * 2,
    );
    canvas.drawArc(
      arcRect,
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
      arcRect,
      pointerAngle - arcSweep / 2,
      arcSweep,
      false,
      Paint()
        ..color = arcColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Bust vermilion rim flash arc on the busting seat's outer bezel
    if (bustPulseStrength > 0.001 && bustSeatIndex != null) {
      final bustStart = _sectorCenterAngle(bustSeatIndex!) - math.pi / 4;
      canvas.drawArc(
        arcRect,
        bustStart,
        math.pi / 2,
        false,
        Paint()
          ..color = EndfieldColors.magenta.withValues(
            alpha: (bustIsSelf ? 0.55 : 0.36) * bustPulseStrength,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawArc(
        arcRect,
        bustStart,
        math.pi / 2,
        false,
        Paint()
          ..color = EndfieldColors.magenta.withValues(
            alpha: (bustIsSelf ? 0.95 : 0.78) * bustPulseStrength,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round,
      );
    }

    // True-circle inner dashed orbit & rotating yellow compass needle
    final innerR = minR * 0.16;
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

    final needleHalfW = 3.5 * uiScale;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(pointerAngle);
    final needle = Path()
      ..moveTo(innerR * 0.30, -needleHalfW)
      ..lineTo(innerR * 1.38, 0)
      ..lineTo(innerR * 0.30, needleHalfW)
      ..close();
    canvas.drawPath(needle, Paint()..color = EndfieldColors.yellow);
    canvas.drawCircle(
      Offset.zero,
      needleHalfW,
      Paint()
        ..color = EndfieldColors.yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TabletopPainter oldDelegate) =>
      oldDelegate.dialRx != dialRx ||
      oldDelegate.dialRy != dialRy ||
      oldDelegate.dialCenterYOffset != dialCenterYOffset ||
      oldDelegate.pointerAngle != pointerAngle ||
      oldDelegate.isActivePhase != isActivePhase ||
      oldDelegate.uiScale != uiScale ||
      oldDelegate.seatMaxHp != seatMaxHp ||
      oldDelegate.showHpArcs != showHpArcs ||
      oldDelegate.dangerHpThreshold != dangerHpThreshold ||
      !_intListsEqual(oldDelegate.seatHps, seatHps) ||
      oldDelegate.bustPulseStrength != bustPulseStrength ||
      oldDelegate.bustSeatIndex != bustSeatIndex ||
      oldDelegate.bustIsSelf != bustIsSelf ||
      oldDelegate.winnerSweepProgress != winnerSweepProgress ||
      !_intListsEqual(oldDelegate.winnerSweepSeats, winnerSweepSeats) ||
      !_rectListsEqual(oldDelegate.handMats, handMats) ||
      !_rectListsEqual(oldDelegate.deckSlots, deckSlots);

  static bool _intListsEqual(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _rectListsEqual(List<Rect> a, List<Rect> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

enum _AnchorAttachSide { top, bottom, left, right }

class _SeatCornerAnchor extends StatelessWidget {
  const _SeatCornerAnchor({
    required this.player,
    required this.stationCode,
    required this.stationColor,
    required this.isStarter,
    required this.attachSide,
    required this.onTapBlessings,
    this.highlight = false,
    this.compact = false,
    this.scale = 1.0,
  });

  final PlayerState player;
  final String stationCode;
  final Color stationColor;
  final bool isStarter;
  final _AnchorAttachSide attachSide;
  final VoidCallback onTapBlessings;
  final bool highlight;
  final bool compact;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final accent = player.isAlive ? stationColor : EndfieldColors.borderBright;
    final thin = BorderSide(
      color: highlight ? EndfieldColors.ink : EndfieldColors.border,
      width: highlight ? 1.0 : 0.85,
    );
    final edge = BorderSide(color: accent, width: 2.2 * (1 + (s - 1) * 0.4));

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: GestureDetector(
        onTap: onTapBlessings,
        child: Container(
          constraints: BoxConstraints(minWidth: (compact ? 42 : 46) * s),
          padding: EdgeInsets.symmetric(
            horizontal: (compact ? 3.5 : 4.0) * s,
            vertical: (compact ? 2.5 : 3.0) * s,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            border: Border(
              top: attachSide == _AnchorAttachSide.top ? edge : thin,
              bottom: attachSide == _AnchorAttachSide.bottom ? edge : thin,
              left: attachSide == _AnchorAttachSide.left ? edge : thin,
              right: attachSide == _AnchorAttachSide.right ? edge : thin,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: (compact ? 3.5 : 4.0) * s,
                      vertical: 1.0 * s,
                    ),
                    decoration: BoxDecoration(
                      color: player.isAlive
                          ? stationColor
                          : EndfieldColors.bgSubtle,
                      border: Border.all(color: EndfieldColors.ink, width: 0.9),
                    ),
                    child: Text(
                      stationCode,
                      style: TextStyle(
                        fontSize: (compact ? 8.5 : 9.0) * s,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.ink,
                        height: 1.05,
                      ),
                    ),
                  ),
                  if (isStarter) ...[
                    SizedBox(width: 2.5 * s),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 2.5 * s,
                        vertical: 1.0 * s,
                      ),
                      decoration: BoxDecoration(
                        color: EndfieldColors.yellow,
                        border: Border.all(
                          color: EndfieldColors.ink,
                          width: 0.8,
                        ),
                      ),
                      child: Icon(
                        Icons.flag,
                        size: (compact ? 8.5 : 9.5) * s,
                        color: EndfieldColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
              SizedBox(height: (compact ? 2.0 : 2.5) * s),
              _BlessingIconChip(
                count: player.blessings.length,
                onTap: onTapBlessings,
                highlight: highlight,
                compact: true,
                scale: s,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlessingIconChip extends StatelessWidget {
  const _BlessingIconChip({
    required this.count,
    required this.onTap,
    this.highlight = false,
    this.compact = false,
    this.scale = 1.0,
  });

  final int count;
  final VoidCallback onTap;
  final bool highlight;
  final bool compact;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final active = count > 0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: (compact ? 3.5 : 5.5) * s,
          vertical: (compact ? 1.5 : 2.0) * s,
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
              size: (compact ? 8.5 : 10.5) * s,
              color: active ? EndfieldColors.yellow : EndfieldColors.textMuted,
            ),
            SizedBox(width: 2 * s),
            Text(
              '$count',
              style: TextStyle(
                fontSize: (compact ? 8.5 : 10.0) * s,
                fontWeight: FontWeight.w900,
                color: active
                    ? EndfieldColors.yellow
                    : EndfieldColors.textSecondary,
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
    required this.playerId,
    required this.count,
    required this.alive,
    required this.quarterTurns,
    required this.deckWidth,
    required this.deckHeight,
    this.uiScale = 1.0,
    this.isHuman = false,
    this.animationSpeed = AnimationSpeed.normal,
    this.topEnchantment,
    this.emberTier,
    this.emberExtinguishAnimation,
    this.onTap,
  });

  final String playerId;
  final int count;
  final bool alive;
  final int quarterTurns;
  final double deckWidth;
  final double deckHeight;
  final double uiScale;
  final bool isHuman;
  final AnimationSpeed animationSpeed;
  final CardEnchantment? topEnchantment;
  final int? emberTier;
  final Animation<double>? emberExtinguishAnimation;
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
      _recoilController.duration = MatchAnimationTimings.deckRecoilDuration(
        widget.animationSpeed,
      );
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
    // Ember cards always disguise themselves as normal backs on top of drawPile.
    final ench =
        widget.count > 0 && widget.topEnchantment != CardEnchantment.ember
        ? widget.topEnchantment
        : null;
    final enchColor = ench != null
        ? EndfieldColors.enchantmentColor(ench)
        : null;
    final deckW = widget.deckWidth;
    final deckH = widget.deckHeight;
    final s = widget.uiScale;
    final emberTier = widget.alive ? widget.emberTier : null;
    final deckOpacity = !widget.alive ? 0.3 : (widget.count == 0 ? 0.52 : 1.0);

    final extinguishAnim = widget.emberExtinguishAnimation;
    final listenable = extinguishAnim != null
        ? Listenable.merge([_recoilController, extinguishAnim])
        : _recoilController;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: listenable,
        builder: (context, child) {
          final extinguishT = extinguishAnim?.value.clamp(0.0, 1.0) ?? 0.0;
          final badgeScale = extinguishAnim != null
              ? (1.0 - 0.58 * Curves.easeInCubic.transform(extinguishT)).clamp(
                  0.2,
                  1.0,
                )
              : 1.0;
          final badgeOpacity = extinguishAnim != null
              ? (1.0 - Curves.easeInQuad.transform(extinguishT)).clamp(0.0, 1.0)
              : 1.0;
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
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: deckOpacity,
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
                              color:
                                  enchColor?.withValues(alpha: 0.55) ??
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
                          color: isHuman
                              ? EndfieldColors.dialDark
                              : Colors.white,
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
                                    color:
                                        (flashYellow
                                                ? EndfieldColors.yellow
                                                : enchColor!)
                                            .withValues(
                                              alpha: flashYellow
                                                  ? 0.45 * pulse
                                                  : 0.35,
                                            ),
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
                                        ? EnchantmentIconWidget.assetPath(ench)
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
                ),
                if (emberTier != null)
                  Positioned(
                    top: -5.0 * s,
                    right: -4.5 * s,
                    child: Opacity(
                      opacity: badgeOpacity,
                      child: Transform.scale(
                        scale: badgeScale,
                        child: _DeckEmberBadge(
                          key: ValueKey('deck_ember_badge_${widget.playerId}'),
                          tier: emberTier,
                          scale: s,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: (widget.count > 0 ? 4.5 : 4.0) * s,
            vertical: (widget.count > 0 ? 1.5 : 1.0) * s,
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
                    fontSize: (isHuman ? 11.0 : 9.0) * s,
                    fontWeight: FontWeight.w900,
                    color: (isHuman || widget.count > 0)
                        ? EndfieldColors.yellow
                        : EndfieldColors.ink,
                  ),
                ),
                SizedBox(width: 2 * s),
                Icon(
                  Icons.style,
                  size: (isHuman ? 9.5 : 8.0) * s,
                  color: (isHuman || widget.count > 0)
                      ? Colors.white
                      : EndfieldColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact upright badge pinned to the upper-right corner of a seat's draw deck
/// whenever that alive player currently holds an Ember card (`1..3` tier).
class _DeckEmberBadge extends StatelessWidget {
  const _DeckEmberBadge({super.key, required this.tier, this.scale = 1.0});

  final int tier;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final clampedTier = tier.clamp(1, 3);
    final bg = EndfieldColors.emberTierColor(clampedTier);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 2.8 * s, vertical: 1.1 * s),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(
          color: EndfieldColors.ink,
          width: clampedTier >= 3 ? 1.15 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: bg.withValues(alpha: 0.25 + clampedTier * 0.10),
            blurRadius: (3.2 + clampedTier * 1.1) * s,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChangeGlyphIcon.enchantment(
            CardEnchantment.ember,
            size: 8.8 * s,
            color: Colors.white,
          ),
          SizedBox(width: 1.2 * s),
          Text(
            '$clampedTier',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 8.5 * s,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              height: 1.0,
            ),
          ),
        ],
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
  required double cardGap,
  required bool isHuman,
  required bool alignSingleRowToBottom,
}) {
  const maxPerRow = 8;
  const maxUnoverlapped = 5;
  const rowOffsetRatio = 0.26;

  final row1Count = math.min(totalCount, maxPerRow);
  final row2Count = math.max(0, totalCount - maxPerRow);
  final hasTwoRows = row2Count > 0;

  // Never shrink cards as hand grows; instead overlap 6..8 right-over-left inside 5-card span
  // and open a centered 2nd row at card 9+.
  final effCardW = cardWidth;
  final effCardH = cardHeight;
  final rowOffset = effCardH * rowOffsetRatio;

  final double row1Top = hasTwoRows
      ? ((maxH - (effCardH + rowOffset)) / 2).clamp(0.0, maxH)
      : ((isHuman || alignSingleRowToBottom)
            ? (maxH - effCardH).clamp(0.0, maxH)
            : 0.0);
  final double row2Top = row1Top + rowOffset;

  final flatSpan = math.min(
    maxW,
    maxUnoverlapped * effCardW + (maxUnoverlapped - 1) * cardGap,
  );

  double computeStep(int count) {
    if (count <= 1) return 0;
    final normalStep = effCardW + cardGap;
    final neededNormalW = effCardW + (count - 1) * normalStep;
    if (neededNormalW <= flatSpan + 0.01) return normalStep;
    final fitStep = (flatSpan - effCardW) / (count - 1);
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
    // Match Row 1's 8-card overlap cadence from card 2 onward so Row 2 (max 7 cards)
    // always stays strictly narrower than Row 1 with clean tiered flanks.
    final step2 = computeStep(maxPerRow);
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
    this.cardGap = 4.0,
    this.isHuman = false,
    this.animationSpeed = AnimationSpeed.normal,
    this.forceFaceDown = false,
    this.hideEmptyPlaceholder = false,
    this.alignSingleRowToBottom = false,
    this.hiddenCardIds = const {},
    this.stagedCardId,
    this.visualCardOverrides = const {},
    this.destroyProgressForCard,
    this.blindRevealProgress,
    this.blindRevealIsSelf = false,
  });

  final PlayerState player;
  final List<PlayingCard> cards;
  final double cardWidth;
  final double cardHeight;
  final double cardGap;
  final bool isHuman;
  final AnimationSpeed animationSpeed;
  final bool forceFaceDown;
  final bool hideEmptyPlaceholder;
  final bool alignSingleRowToBottom;
  final Set<String> hiddenCardIds;
  final String? stagedCardId;
  final Map<String, PlayingCard> visualCardOverrides;
  final double Function(String cardId)? destroyProgressForCard;
  final double? blindRevealProgress;
  final bool blindRevealIsSelf;

  static double _computeBlindRevealLocalT({
    required int index,
    required int total,
    required double progress,
  }) {
    if (total <= 0) return 0.0;
    if (total == 1) return progress.clamp(0.0, 1.0);
    const staggerSpan = 0.35;
    const cardWindow = 1.0 - staggerSpan;
    final startFrac = (index / (total - 1)) * staggerSpan;
    return ((progress - startFrac) / cardWindow).clamp(0.0, 1.0);
  }

  Widget _buildNormalCardSlot({
    required PlayingCard raw,
    required PlayingCard displayCard,
    required bool defaultFaceUp,
    required bool isStaged,
    required double width,
    required double height,
    required int index,
    required int total,
  }) {
    final bool hasBlindWave = blindRevealProgress != null && total > 0;
    double liftY = isStaged ? -4.0 : 0.0;
    Matrix4 flipMatrix = Matrix4.identity();
    bool renderFace = defaultFaceUp;
    List<BoxShadow>? boxShadow;
    Border? fgBorder;

    if (isStaged) {
      boxShadow = [
        BoxShadow(
          color: EndfieldColors.enchantmentColor(CardEnchantment.retrospect)
              .withValues(alpha: 0.45),
          blurRadius: 8,
          spreadRadius: 1.0,
        ),
      ];
    }

    if (hasBlindWave) {
      final localT = _computeBlindRevealLocalT(
        index: index,
        total: total,
        progress: blindRevealProgress!,
      );
      final easedT = Curves.easeInOutCubic.transform(localT);
      final arc = math.sin(easedT * math.pi).clamp(0.0, 1.0);
      liftY = -3.5 * arc;

      if (blindRevealIsSelf) {
        renderFace = defaultFaceUp;
        if (arc > 0.005) {
          boxShadow = [
            BoxShadow(
              color: EndfieldColors.yellow.withValues(alpha: 0.56 * arc),
              blurRadius: 7.0 * arc + 1.5,
              spreadRadius: 0.7 * arc,
            ),
          ];
          fgBorder = Border.all(
            color: EndfieldColors.yellow.withValues(alpha: 0.90 * arc),
            width: 1.5,
          );
        }
      } else {
        // Opponent seat: in-place 3D Y-axis wave flip
        // (first half disguised blind back -> second half un-mirrored real face).
        renderFace = easedT >= 0.5 && defaultFaceUp;
        final rotateY = renderFace
            ? (easedT - 1.0) * math.pi
            : easedT * math.pi;
        flipMatrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(rotateY);
        if (arc > 0.005) {
          final glowColor = renderFace
              ? EndfieldColors.yellow
              : EndfieldColors.cyan;
          boxShadow = [
            BoxShadow(
              color: glowColor.withValues(alpha: 0.50 * arc),
              blurRadius: 6.5 * arc + 1.5,
              spreadRadius: 0.6 * arc,
            ),
          ];
        }
      }
    }

    final CardEnchantment? flipBackEnch = renderFace
        ? null
        : (displayCard.enchantment == CardEnchantment.ember
              ? null
              : displayCard.enchantment);
    // Guard against PlayingCardWidget falling back to card.enchantment when faceUp == false on ember cards.
    final PlayingCard effectiveCard =
        !renderFace && displayCard.enchantment == CardEnchantment.ember
        ? displayCard.copyWith(isBlindHidden: true)
        : displayCard;

    // Invariant wrapper hierarchy keeps PlayingCardWidget mounted across idle <-> reveal transitions,
    // preventing its 240ms entry TweenAnimationBuilder from resetting opacity to 0 mid-flip.
    return Transform.translate(
      offset: Offset(0, liftY),
      child: Transform(
        alignment: Alignment.center,
        transform: flipMatrix,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3.0),
            boxShadow: boxShadow,
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3.0),
              border: fgBorder,
            ),
            child: PlayingCardWidget(
              key: ValueKey('${player.id}_${raw.id}'),
              card: effectiveCard,
              faceUp: renderFace,
              backEnchantment: flipBackEnch,
              width: width,
              height: height,
            ),
          ),
        ),
      ),
    );
  }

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
              cardGap: cardGap,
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
                    final displayCard = visualCardOverrides[raw.id] ?? raw;
                    final faceUp = !forceFaceDown && !displayCard.isBlindHidden;
                    final safeBackEnch = faceUp
                        ? null
                        : (displayCard.enchantment == CardEnchantment.ember
                              ? null
                              : displayCard.enchantment);
                    final dProg = destroyProgressForCard?.call(raw.id) ?? -1.0;

                    if (hiddenCardIds.contains(raw.id)) {
                      return Opacity(
                        opacity: 0.0,
                        child: PlayingCardWidget(
                          key: ValueKey('${player.id}_${raw.id}'),
                          card: displayCard,
                          faceUp: faceUp,
                          backEnchantment: safeBackEnch,
                          width: placements[i].width,
                          height: placements[i].height,
                        ),
                      );
                    }

                    // Normal card (not being destroyed)
                    if (dProg < 0.0) {
                      return _buildNormalCardSlot(
                        raw: raw,
                        displayCard: displayCard,
                        defaultFaceUp: faceUp,
                        isStaged: raw.id == stagedCardId,
                        width: placements[i].width,
                        height: placements[i].height,
                        index: i,
                        total: cards.length,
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
                    final double liftT = dProg < 0.36
                        ? Curves.easeOut.transform(dProg / 0.36)
                        : 1.0;
                    final double vanishT = slashPhase
                        ? Curves.easeInCubic.transform((dProg - 0.36) / 0.64)
                        : 0.0;
                    final double scale =
                        (1.0 + 0.09 * liftT) * (1.0 - 0.38 * vanishT);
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
                                  faceUp: faceUp,
                                  backEnchantment: safeBackEnch,
                                  width: placements[i].width,
                                  height: placements[i].height,
                                ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _DestroyOverlayPainter(
                                        slashProgress: slashPhase
                                            ? ((dProg - 0.36) / 0.32).clamp(
                                                0.0,
                                                1.0,
                                              )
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
enum SeatStatusKind {
  none,
  eliminated,
  bust,
  stand,
  decided,
  draw,
  shopReady,
  shopPreparing;

  /// Whether this status renders an upright badge centered over the player's
  /// tabletop hand tray (hidden for neutral idle/preparing/eliminated states).
  bool get showOnTabletop => switch (this) {
    SeatStatusKind.none ||
    SeatStatusKind.eliminated ||
    SeatStatusKind.shopPreparing => false,
    SeatStatusKind.bust ||
    SeatStatusKind.stand ||
    SeatStatusKind.decided ||
    SeatStatusKind.draw ||
    SeatStatusKind.shopReady => true,
  };
}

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
  if (gameState.phase == GamePhase.shop) {
    return (player.shopState?.ready ?? false)
        ? SeatStatusKind.shopReady
        : SeatStatusKind.shopPreparing;
  }

  final snap = gameState.playbackSeatSnapshots[player.id];
  final effectiveBusted = snap?.busted ?? player.busted;
  final isPendingSelfBust = player.busted && !effectiveBusted;
  final isPlayingSelfDrawBatch =
      gameState.activePlaybackEvent != null &&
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
    SeatStatusKind.shopReady => const SeatStatusStyle(
      label: '已就绪',
      bg: EndfieldColors.emerald,
      border: EndfieldColors.ink,
      fg: Colors.white,
      icon: Icons.check_circle_outline,
    ),
    SeatStatusKind.shopPreparing => const SeatStatusStyle(
      label: '准备中',
      bg: EndfieldColors.bgSubtle,
      border: Colors.transparent,
      fg: EndfieldColors.textSecondary,
      showBorder: false,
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
  const _SeatStatusBadge({required this.status, this.scale = 1.0});

  static const double _bgAlpha = 0.58;
  static const double _borderAlpha = 0.72;
  static const double _fgAlpha = 0.92;

  final SeatStatusKind status;
  final double scale;

  @override
  Widget build(BuildContext context) {
    if (!status.showOnTabletop) {
      return const SizedBox.shrink();
    }

    final sc = scale;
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
      padding: EdgeInsets.symmetric(horizontal: 8 * sc, vertical: 2.5 * sc),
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
            Icon(s.icon, size: 10.5 * sc, color: fgColor, shadows: fgShadows),
            SizedBox(width: 3 * sc),
          ],
          Text(
            s.label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 10 * sc,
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
    required this.visualSlot,
    this.compact = false,
    this.isHuman = false,
    this.isBlindHidden = false,
    this.isHighlighted = false,
    this.showHpBadge = false,
    this.isPointsLeader = false,
    this.scale = 1.0,
    this.animationSpeed = AnimationSpeed.normal,
  });

  final PlayerState player;
  final GameState gameState;

  /// Visual dial slot: 0 = Bottom (local), 1 = Left, 2 = Top, 3 = Right.
  final int visualSlot;
  final bool compact;
  final bool isHuman;
  final bool isBlindHidden;
  final bool isHighlighted;
  final bool showHpBadge;
  final bool isPointsLeader;
  final double scale;
  final AnimationSpeed animationSpeed;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    if (!player.isAlive) {
      final elim = seatStatusStyle(SeatStatusKind.eliminated);
      return Center(
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 2.5 * s),
          decoration: BoxDecoration(
            color: elim.bg,
            border: Border.all(color: elim.border),
          ),
          child: Text(
            elim.label,
            style: TextStyle(
              fontSize: 9.5 * s,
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
    final seatDelta = gameState.playbackEffectApplied
        ? activeEvent?.deltaForPlayer(player.id)
        : null;
    final scoreBadge = isBlindHidden ? null : seatDelta?.resolvedScoreBadge;
    final limitBadge = seatDelta?.resolvedLimitBadge;
    final extraBadge = isBlindHidden ? null : seatDelta?.resolvedExtraBadge;

    final limit =
        snap?.pointLimit ??
        player.pointLimit(gameState.config.defaultPointLimit);
    final busted = snap?.busted ?? player.busted;

    // During sequential playback or settlingEffects, show step-by-step live numbers!
    final spadeBonus = ScoreCalculator.spadeBonusForModifier(
      gameState.activeRoundModifier,
    );
    final liveScore = ScoreCalculator.evaluate(
      hand: player.hand,
      pointLimit: limit,
      pointAdjustment: player.roundPointAdjustment,
      sevenTransgressionCount: player.sevenTransgressionCount,
      spadeBonusPerCard: spadeBonus,
    );
    final displayedPoints = snap != null
        ? snap.currentPoints
        : (settled != null ? settled.basePoints : liveScore.currentPoints);
    final extra = snap != null
        ? snap.extraPoints
        : (settled != null ? settled.extraPoints : player.totalExtraPoints);

    final targetRatio = busted
        ? 1.0
        : (isBlindHidden ? 0.0 : (displayedPoints / limit).clamp(0.0, 1.0));

    final fillColor = busted
        ? EndfieldColors.magenta
        : (isHuman ? EndfieldColors.yellow : EndfieldColors.cyan);
    final filledTextColor = busted ? Colors.white : EndfieldColors.ink;
    final labelText = busted
        ? '爆'
        : (isBlindHidden ? '??' : '$displayedPoints');

    final boxW = (compact ? 34.0 : 40.0) * s;
    final boxH = (compact ? 26.0 : 32.0) * s;
    final fontSize = (compact ? 13.5 : 16.5) * s;

    final scoreDeltaIsNegative = (seatDelta?.scoreDelta ?? 0) < 0;
    final limitDeltaIsNegative = (seatDelta?.limitDelta ?? 0) < 0;
    final extraDeltaIsNegative = (seatDelta?.extraDelta ?? 0) < 0;
    final isTopOrBottom = visualSlot == 0 || visualSlot == 2;
    final isPointsFormat = gameState.config.isPointsFormat;
    final roundPenalty = gameState.config.damageForRound(gameState.roundNumber);
    final isHpDanger = !isPointsFormat && player.hp <= roundPenalty;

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
                                color:
                                    (isHighlighted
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
            // Upper-left corner numeric badge on each dial score box:
            // - Points format: ALWAYS shown as [CarrotPointIcon + carrotPoints]
            //   with yellow/ink highlight for leader(s) when leaderScore > 0.
            // - Survival format: optional ♥N badge controlled by showDialHpBadge.
            if (isPointsFormat)
              Positioned(
                right: boxW - 5.5 * s,
                top: -4.5 * s,
                child: Container(
                  key: ValueKey('dial_points_badge_${player.id}'),
                  padding: EdgeInsets.symmetric(
                    horizontal: 3.0 * s,
                    vertical: 1.0 * s,
                  ),
                  decoration: BoxDecoration(
                    color: isPointsLeader
                        ? EndfieldColors.yellow
                        : const Color(0xF010141A),
                    border: Border.all(
                      color: isPointsLeader
                          ? EndfieldColors.ink
                          : EndfieldColors.dialMuted.withValues(alpha: 0.48),
                      width: isPointsLeader ? 1.1 : 0.85,
                    ),
                    boxShadow: isPointsLeader
                        ? [
                            BoxShadow(
                              color: EndfieldColors.yellow.withValues(
                                alpha: 0.45,
                              ),
                              blurRadius: 5 * s,
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CarrotPointIcon(
                        size: 8.5 * s,
                        color: isPointsLeader ? EndfieldColors.ink : null,
                      ),
                      SizedBox(width: 1.5 * s),
                      Text(
                        '${player.carrotPoints}',
                        style: TextStyle(
                          fontSize: 8.5 * s,
                          fontWeight: FontWeight.w900,
                          color: isPointsLeader
                              ? EndfieldColors.ink
                              : Colors.white,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (showHpBadge)
              Positioned(
                right: boxW - 5.5 * s,
                top: -4.5 * s,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 3.0 * s,
                    vertical: 1.0 * s,
                  ),
                  decoration: BoxDecoration(
                    color: isHpDanger
                        ? EndfieldColors.magenta
                        : const Color(0xF010141A),
                    border: Border.all(
                      color: isHpDanger
                          ? Colors.white.withValues(alpha: 0.92)
                          : EndfieldColors.magenta.withValues(alpha: 0.85),
                      width: isHpDanger ? 1.0 : 0.9,
                    ),
                    boxShadow: isHpDanger
                        ? [
                            BoxShadow(
                              color: EndfieldColors.magenta.withValues(
                                alpha: 0.55,
                              ),
                              blurRadius: 5 * s,
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.favorite,
                        size: 7.5 * s,
                        color: isHpDanger
                            ? Colors.white
                            : EndfieldColors.magenta,
                      ),
                      SizedBox(width: 1.5 * s),
                      Text(
                        '${player.hp}',
                        style: TextStyle(
                          fontSize: 8.5 * s,
                          fontWeight: FontWeight.w900,
                          color: isHpDanger
                              ? Colors.white
                              : EndfieldColors.magenta,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // Extra-points badge (+N) & sector-aware Extra-Score Delta Pill (额外+N):
            // - Top/Bottom seats: place +N and 额外+N side-by-side along the right edge of the
            //   score box so they stay inside the wide 1-2 / 4-5 o'clock dial quadrant without
            //   crossing into the right seat's 点数上限 or the top bezel HP arc.
            // - Left/Right seats: keep +N tucked at the right edge of the score box, and pop
            //   额外+N centered above the score box (10-11 / 1-2 o'clock clear space) to avoid
            //   top seat's 点数上限, the center needle pod, and the right hand zone.
            if ((isBlindHidden && !busted) ||
                (!isBlindHidden && extra > 0 && !busted) ||
                (isTopOrBottom && extraBadge != null && activeEvent != null))
              Positioned(
                left: boxW - 2 * s,
                top: 4 * s,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isBlindHidden && !busted)
                      Container(
                        key: ValueKey('dial_blind_extra_${player.id}'),
                        padding: EdgeInsets.symmetric(
                          horizontal: 3.0 * s,
                          vertical: 1 * s,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xEB181C21),
                          border: Border.all(
                            color: EndfieldColors.dialRule,
                            width: 0.9,
                          ),
                        ),
                        child: Text(
                          '+??',
                          style: TextStyle(
                            fontSize: 8.5 * s,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.dialMuted,
                            height: 1.05,
                          ),
                        ),
                      )
                    else if (extra > 0 && !busted)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 3.5 * s,
                          vertical: 1 * s,
                        ),
                        decoration: BoxDecoration(
                          color: extraBadge != null
                              ? EndfieldColors.yellow
                              : Colors.white,
                          border: Border.all(
                            color: EndfieldColors.ink,
                            width: 1.0,
                          ),
                        ),
                        child: Text(
                          '+$extra',
                          style: TextStyle(
                            fontSize: 9 * s,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                            height: 1.05,
                          ),
                        ),
                      ),
                    if (isTopOrBottom &&
                        extraBadge != null &&
                        activeEvent != null) ...[
                      if ((isBlindHidden && !busted) ||
                          (!isBlindHidden && extra > 0 && !busted))
                        SizedBox(width: 2.5 * s),
                      _DialDeltaBadge(
                        key: ValueKey('${activeEvent.id}_ex_${player.id}'),
                        text: '额外$extraBadge',
                        isNegative: extraDeltaIsNegative,
                        accentColor: EndfieldColors.cyan,
                        scale: s,
                        animationSpeed: animationSpeed,
                      ),
                    ],
                  ],
                ),
              ),
            // Floating Current-Score Delta Pill (e.g. "+8", "+10", "→66", "×2")
            if (scoreBadge != null && activeEvent != null)
              Positioned(
                bottom: -1.5 * s,
                child: _DialDeltaBadge(
                  key: ValueKey('${activeEvent.id}_sc_${player.id}'),
                  text: scoreBadge,
                  isNegative: scoreDeltaIsNegative,
                  scale: s,
                  animationSpeed: animationSpeed,
                ),
              ),
            // Floating Extra-Score Delta Pill for Left/Right seats (centered above score box)
            if (!isTopOrBottom && extraBadge != null && activeEvent != null)
              Positioned(
                top: -19 * s,
                left: -30 * s,
                right: -30 * s,
                child: Center(
                  child: _DialDeltaBadge(
                    key: ValueKey('${activeEvent.id}_ex_${player.id}'),
                    text: '额外$extraBadge',
                    isNegative: extraDeltaIsNegative,
                    accentColor: EndfieldColors.cyan,
                    scale: s,
                    animationSpeed: animationSpeed,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: 3 * s),
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: MatchAnimationTimings.limitBoxDuration(animationSpeed),
              padding: EdgeInsets.symmetric(
                horizontal: 3.5 * s,
                vertical: 1 * s,
              ),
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
                    fontSize: (compact ? 8.5 : 9.5) * s,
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
                right: -24 * s,
                top: -3 * s,
                child: _DialDeltaBadge(
                  key: ValueKey('${activeEvent.id}_lm_${player.id}'),
                  text: limitBadge,
                  isNegative: limitDeltaIsNegative,
                  scale: s,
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
    this.scale = 1.0,
    this.animationSpeed = AnimationSpeed.normal,
  });

  final String text;
  final bool isNegative;
  final Color? accentColor;
  final double scale;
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
          offset: Offset(0, (1.0 - t) * 5.0 * scale),
          child: Transform.scale(scale: 0.72 + 0.28 * t, child: child),
        );
      },
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 4.5 * scale,
          vertical: 1 * scale,
        ),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: EndfieldColors.ink, width: 1.0),
          boxShadow: [
            BoxShadow(color: bg.withValues(alpha: 0.55), blurRadius: 6),
          ],
        ),
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            fontSize: 8.5 * scale,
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
      canvas.drawRRect(rrect, Paint()..color = const Color(0x36FF6947));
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

class _BlindEmberFlashPainter extends CustomPainter {
  const _BlindEmberFlashPainter({
    required this.progress,
    required this.intensity,
    required this.color,
  });

  final double progress;
  final double intensity;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = progress.clamp(0.0, 1.0);
    final env = (math.sin(p * math.pi) * intensity).clamp(0.0, 1.0);
    if (env <= 0.01) return;

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3.0)),
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [
            const Color(0xFFFFD166).withValues(alpha: 0.24 * env),
            color.withValues(alpha: 0.56 * env),
          ],
        ).createShader(rect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.0), const Radius.circular(3.0)),
      Paint()
        ..color = const Color(0xFFFFE066).withValues(alpha: 0.85 * env)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _BlindEmberFlashPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.intensity != intensity ||
      oldDelegate.color != color;
}

/// Scheme 1 YHMX tactical ember cooling overlay:
/// - Drift (`toPoint != null`):
///   * Phase 1: restrained scorched-orange dashed quadratic Bezier arc avoiding
///     the central dial numbers, plus a sharp diamond star-core spark with a
///     short fading trail gliding from origin badge to target badge.
///   * Phase 2: brief scorched-orange tactical impact ripple & bracket pulse at
///     the destination deck badge as the cooled tier lights up.
/// - Extinguish (`toPoint == null`):
///   * Phase 1: contracting/dissipating ember ring and fine drifting sparks at
///     the origin deck badge while the badge shrinks & fades away.
class _EmberCoolingPainter extends CustomPainter {
  const _EmberCoolingPainter({
    required this.fromPoint,
    required this.toPoint,
    required this.fromTier,
    required this.toTier,
    required this.progress,
    required this.isPhase2,
    required this.isDrawPass,
    required this.tableRect,
    required this.dialCenter,
    required this.dialRx,
    required this.dialRy,
    required this.uiScale,
  });

  static const Color _tacticalOrange = Color(0xFFFF5533);
  static const Color _hotCore = Color(0xFFFFF4C8);

  final Offset fromPoint;
  final Offset? toPoint;
  final int fromTier;
  final int? toTier;
  final double progress;
  final bool isPhase2;
  final bool isDrawPass;
  final Rect tableRect;
  final Offset dialCenter;
  final double dialRx;
  final double dialRy;
  final double uiScale;

  Offset _controlPoint(Offset p0, Offset p2) {
    final mid = Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2);
    final delta = p2 - p0;
    final dist = delta.distance;
    if (dist < 1.0) return mid;

    final toMid = mid - dialCenter;
    final midDistToDial = toMid.distance;
    final normX = dialRx > 0 ? toMid.dx / dialRx : 0.0;
    final normY = dialRy > 0 ? toMid.dy / dialRy : 0.0;
    final normDist = math.sqrt(normX * normX + normY * normY);
    final Offset rawControl;
    if (normDist < 0.85 || midDistToDial < 1.0) {
      // Trajectory crosses or grazes the central dial: bow strictly to the side
      // of the dial where `mid` already lies so the Bezier apex clears the bezel.
      var perp = Offset(-delta.dy / dist, delta.dx / dist);
      if (perp.dx * toMid.dx + perp.dy * toMid.dy < 0) {
        perp = Offset(-perp.dx, -perp.dy);
      }
      final dir = normDist < 0.55 || midDistToDial < 1.0
          ? perp
          : Offset(toMid.dx / midDistToDial, toMid.dy / midDistToDial);
      final dirDialRadius = math.sqrt(
        (dir.dx * dialRx) * (dir.dx * dialRx) +
            (dir.dy * dialRy) * (dir.dy * dialRy),
      );
      final midProj = toMid.dx * dir.dx + toMid.dy * dir.dy;
      final neededApexOffset = math.max(
        dist * 0.14,
        dirDialRadius * 1.15 - midProj,
      );
      rawControl = mid + dir * (neededApexOffset * 2.0);
    } else {
      // Perimeter trajectory: curve gently outward along the tabletop rim.
      final outward = Offset(
        toMid.dx / midDistToDial,
        toMid.dy / midDistToDial,
      );
      rawControl = mid + outward * (dist * 0.22);
    }

    final pad = 12.0 * uiScale;
    return Offset(
      rawControl.dx.clamp(tableRect.left + pad, tableRect.right - pad),
      rawControl.dy.clamp(tableRect.top + pad, tableRect.bottom - pad),
    );
  }

  static Offset _quadPoint(Offset p0, Offset p1, Offset p2, double t) {
    final mt = 1.0 - t;
    return Offset(
      mt * mt * p0.dx + 2.0 * mt * t * p1.dx + t * t * p2.dx,
      mt * mt * p0.dy + 2.0 * mt * t * p1.dy + t * t * p2.dy,
    );
  }

  static Offset _quadTangent(Offset p0, Offset p1, Offset p2, double t) {
    final mt = 1.0 - t;
    return Offset(
      2.0 * mt * (p1.dx - p0.dx) + 2.0 * t * (p2.dx - p1.dx),
      2.0 * mt * (p1.dy - p0.dy) + 2.0 * t * (p2.dy - p1.dy),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final s = uiScale;
    final visualTier = toTier != null && toTier! > fromTier
        ? toTier!
        : fromTier;
    final tierAccent = EndfieldColors.emberTierColor(visualTier);

    if (toPoint == null) {
      if (!isPhase2) {
        _paintExtinguish(canvas, p, s, tierAccent);
      }
      return;
    }

    if (isPhase2) {
      _paintLandingRipple(canvas, toPoint!, p, s);
    } else {
      _paintDriftArcAndSpark(canvas, fromPoint, toPoint!, p, s, tierAccent);
    }
  }

  void _paintDriftArcAndSpark(
    Canvas canvas,
    Offset p0,
    Offset p2,
    double p,
    double s,
    Color tierAccent,
  ) {
    final p1 = _controlPoint(p0, p2);
    final u = Curves.easeInOutCubic.transform(p);
    final arcFadeIn = (p / 0.14).clamp(0.0, 1.0);
    final arcFadeOut = p > 0.88
        ? (1.0 - (p - 0.88) / 0.12).clamp(0.0, 1.0)
        : 1.0;
    final arcAlpha = 0.72 * arcFadeIn * arcFadeOut;

    // 1. Tactical dashed Bezier arc (crisp YHMX blueprint trajectory)
    final dashPaint = Paint()
      ..color = _tacticalOrange.withValues(alpha: arcAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45 * s
      ..strokeCap = StrokeCap.square;

    const totalSamples = 42;
    for (int i = 0; i < totalSamples; i += 2) {
      final tA = i / totalSamples;
      final tB = math.min(1.0, (i + 1.15) / totalSamples);
      final ptA = _quadPoint(p0, p1, p2, tA);
      final ptB = _quadPoint(p0, p1, p2, tB);
      canvas.drawLine(ptA, ptB, dashPaint);
    }

    // Origin anchor & destination tactical tick
    final tickPaint = Paint()
      ..color = _tacticalOrange.withValues(alpha: 0.55 * arcFadeIn * arcFadeOut)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1 * s;
    if (isDrawPass) {
      // Compact solid scorched-orange diamond ignition core anchored on hand.last
      final originAlpha = (0.92 * arcFadeIn * arcFadeOut).clamp(0.0, 1.0);
      final coreR = 4.2 * s;
      final originDiamond = Path()
        ..moveTo(p0.dx, p0.dy - coreR)
        ..lineTo(p0.dx + coreR, p0.dy)
        ..lineTo(p0.dx, p0.dy + coreR)
        ..lineTo(p0.dx - coreR, p0.dy)
        ..close();
      canvas.drawPath(
        originDiamond,
        Paint()..color = _tacticalOrange.withValues(alpha: originAlpha),
      );
      canvas.drawPath(
        originDiamond,
        Paint()
          ..color = EndfieldColors.ink.withValues(alpha: 0.55 * originAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8 * s,
      );
      final innerR = 1.8 * s;
      final innerCore = Path()
        ..moveTo(p0.dx, p0.dy - innerR)
        ..lineTo(p0.dx + innerR, p0.dy)
        ..lineTo(p0.dx, p0.dy + innerR)
        ..lineTo(p0.dx - innerR, p0.dy)
        ..close();
      canvas.drawPath(
        innerCore,
        Paint()..color = _hotCore.withValues(alpha: originAlpha),
      );

      // Brief expanding launch ring during early Phase 1 takeoff
      if (p < 0.60) {
        final launchT = Curves.easeOutCubic.transform(
          (p / 0.60).clamp(0.0, 1.0),
        );
        final launchFade = (1.0 - launchT).clamp(0.0, 1.0);
        canvas.drawCircle(
          p0,
          (4.5 + 12.5 * launchT) * s,
          Paint()
            ..color = _tacticalOrange.withValues(alpha: 0.78 * launchFade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = (1.8 - 1.0 * launchT) * s,
        );
      }
    } else {
      canvas.drawCircle(p0, 3.6 * s, tickPaint);
    }
    final targetRingR = (4.8 + 1.6 * math.sin(p * math.pi * 2.0)) * s;
    canvas.drawCircle(p2, targetRingR, tickPaint);

    // 2. Short fading comet tail behind the spark
    const tailLen = 0.22;
    const tailSteps = 10;
    for (int i = 0; i < tailSteps; i++) {
      final frac0 = i / tailSteps;
      final frac1 = (i + 1) / tailSteps;
      final t0 = (u - tailLen * (1.0 - frac0)).clamp(0.0, 1.0);
      final t1 = (u - tailLen * (1.0 - frac1)).clamp(0.0, 1.0);
      if (t1 <= t0) continue;
      final a = _quadPoint(p0, p1, p2, t0);
      final b = _quadPoint(p0, p1, p2, t1);
      final segAlpha = (frac1 * frac1 * 0.85).clamp(0.0, 0.9);
      final segWidth = (0.9 + 2.8 * frac1) * s;
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = Color.lerp(
            tierAccent,
            _tacticalOrange,
            frac1,
          )!.withValues(alpha: segAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = segWidth
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Sharp diamond star-core spark oriented along trajectory tangent
    final head = _quadPoint(p0, p1, p2, u);
    final tangent = _quadTangent(p0, p1, p2, u);
    final angle = math.atan2(tangent.dy, tangent.dx);

    // Soft scorched halo
    canvas.drawCircle(
      head,
      10.5 * s,
      Paint()..color = _tacticalOrange.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      head,
      6.2 * s,
      Paint()..color = _tacticalOrange.withValues(alpha: 0.42),
    );

    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(angle);

    // Outer sharp tactical diamond
    final outerR = 7.4 * s;
    final sideR = 4.3 * s;
    final outerDiamond = Path()
      ..moveTo(outerR, 0)
      ..lineTo(0, sideR)
      ..lineTo(-outerR * 0.82, 0)
      ..lineTo(0, -sideR)
      ..close();
    canvas.drawPath(outerDiamond, Paint()..color = _tacticalOrange);
    canvas.drawPath(
      outerDiamond,
      Paint()
        ..color = EndfieldColors.ink.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9 * s,
    );

    // Inner bright star-core diamond
    final coreR = 3.9 * s;
    final coreSide = 2.1 * s;
    final innerDiamond = Path()
      ..moveTo(coreR, 0)
      ..lineTo(0, coreSide)
      ..lineTo(-coreR * 0.78, 0)
      ..lineTo(0, -coreSide)
      ..close();
    canvas.drawPath(innerDiamond, Paint()..color = _hotCore);
    canvas.restore();

    // 4. Fine trailing ember specks
    for (int k = 1; k <= 3; k++) {
      final speckT = (u - 0.055 * k).clamp(0.0, 1.0);
      if (speckT <= 0.005) continue;
      final base = _quadPoint(p0, p1, p2, speckT);
      final jitter = Offset(
        math.sin((p * 9.0 + k * 2.1) * math.pi) * 2.4 * s,
        math.cos((p * 7.0 + k * 1.7) * math.pi) * 2.4 * s,
      );
      final speckAlpha = (1.0 - k * 0.24).clamp(0.15, 0.85);
      canvas.drawRect(
        Rect.fromCenter(
          center: base + jitter,
          width: (2.2 - k * 0.35) * s,
          height: (2.2 - k * 0.35) * s,
        ),
        Paint()..color = _hotCore.withValues(alpha: speckAlpha),
      );
    }
  }

  void _paintLandingRipple(Canvas canvas, Offset center, double p, double s) {
    final ease = Curves.easeOutCubic.transform(p);
    final fade = (1.0 - ease).clamp(0.0, 1.0);
    if (fade <= 0.01) return;

    // Expanding scorched-orange tactical ring
    final ringR = (6.0 + 19.0 * ease) * s;
    canvas.drawCircle(
      center,
      ringR,
      Paint()
        ..color = _tacticalOrange.withValues(alpha: 0.86 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (2.4 - 1.5 * ease) * s,
    );

    // Secondary crisp signal flash diamond
    if (p < 0.65) {
      final flashT = Curves.easeOut.transform((p / 0.65).clamp(0.0, 1.0));
      final flashFade = (1.0 - flashT).clamp(0.0, 1.0);
      final dR = (5.0 + 10.0 * flashT) * s;
      final diamond = Path()
        ..moveTo(center.dx, center.dy - dR)
        ..lineTo(center.dx + dR, center.dy)
        ..lineTo(center.dx, center.dy + dR)
        ..lineTo(center.dx - dR, center.dy)
        ..close();
      canvas.drawPath(
        diamond,
        Paint()
          ..color = EndfieldColors.yellow.withValues(alpha: 0.78 * flashFade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4 * s,
      );
    }

    // Four crisp tactical tick marks radiating out
    final tickPaint = Paint()
      ..color = _tacticalOrange.withValues(alpha: 0.72 * fade)
      ..strokeWidth = 1.3 * s
      ..strokeCap = StrokeCap.square;
    final r0 = (7.5 + 8.0 * ease) * s;
    final r1 = (11.5 + 12.0 * ease) * s;
    for (int i = 0; i < 4; i++) {
      final a = (i * math.pi / 2) + math.pi / 4;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(center + dir * r0, center + dir * r1, tickPaint);
    }
  }

  void _paintExtinguish(Canvas canvas, double p, double s, Color tierAccent) {
    final ease = Curves.easeOutCubic.transform(p);
    final fade = (1.0 - p).clamp(0.0, 1.0);
    if (fade <= 0.01) return;

    // Dissipating outer ember-to-ash ring
    final ringR = (5.0 + 15.5 * ease) * s;
    final ringColor = Color.lerp(
      _tacticalOrange,
      EndfieldColors.textSecondary,
      ease,
    )!;
    canvas.drawCircle(
      fromPoint,
      ringR,
      Paint()
        ..color = ringColor.withValues(alpha: 0.78 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (1.8 - 1.0 * ease) * s,
    );

    // 6 fine dissipating ember motes drifting outward and shrinking
    for (int i = 0; i < 6; i++) {
      final a = (i / 6.0) * math.pi * 2.0 + 0.35;
      final dist = (4.0 + 14.0 * ease) * s;
      final motePos =
          fromPoint +
          Offset(math.cos(a) * dist, math.sin(a) * dist - 3.5 * ease * s);
      final moteSize = (2.8 * (1.0 - 0.75 * ease)) * s;
      final moteColor = i.isEven ? _tacticalOrange : tierAccent;
      canvas.drawRect(
        Rect.fromCenter(center: motePos, width: moteSize, height: moteSize),
        Paint()..color = moteColor.withValues(alpha: 0.85 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EmberCoolingPainter oldDelegate) =>
      oldDelegate.fromPoint != fromPoint ||
      oldDelegate.toPoint != toPoint ||
      oldDelegate.fromTier != fromTier ||
      oldDelegate.toTier != toTier ||
      oldDelegate.progress != progress ||
      oldDelegate.isPhase2 != isPhase2 ||
      oldDelegate.isDrawPass != isDrawPass ||
      oldDelegate.uiScale != uiScale;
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
