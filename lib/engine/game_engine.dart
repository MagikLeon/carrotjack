import 'dart:math';

import 'catalog/blessing_catalog.dart';
import 'catalog/round_modifier_catalog.dart';
import 'config/game_balance_config.dart';
import 'game_actions.dart';
import 'models/blessing_model.dart';
import 'models/card_model.dart';
import 'models/game_state.dart';
import 'models/player_model.dart';
import 'models/round_modifier_model.dart';
import 'models/shop_model.dart';
import 'models/trigger_event.dart';
import 'rules/blessing_effects.dart';
import 'rules/ember_rules.dart';
import 'rules/points_standings.dart';
import 'rules/round_modifier_scheduler.dart';
import 'rules/score_calculator.dart';
import 'rules/shop_generator.dart';

/// Seat descriptor passed into [GameEngine] for single-player or multiplayer matches.
class SeatSetup {
  const SeatSetup({
    required this.id,
    required this.name,
    required this.seatType,
  });

  final String id;
  final String name;
  final SeatType seatType;
}

/// Pure Dart authoritative state machine for 巫数乱斗：改 (carrotjack).
/// Zero Flutter imports — cleanly reusable for local single-player and future multiplayer servers.
class GameEngine {
  GameEngine({
    this.config = GameBalanceConfig.standard,
    AiDifficulty aiDifficulty = AiDifficulty.normal,
    int? seed,
    String humanName = '管理员',
    List<String> aiNames = const ['塞什卡信使', '卡兹戴尔巫师', '佩丽卡助手'],
    List<SeatSetup>? seats,
  }) : _rng = Random(seed) {
    assert(
      seats == null || seats.length == config.playerCount,
      'seats.length must equal config.playerCount (${config.playerCount})',
    );
    _runtime = BlessingRuntime(
      config: config,
      rng: _rng,
      nextCardId: _nextCardId,
      nextInteractionId: _nextInteractionId,
    );
    _state = _createInitialState(
      aiDifficulty: aiDifficulty,
      humanName: humanName,
      aiNames: aiNames,
      seats: seats,
    );
  }

  /// Creates an engine initialized directly from an explicit [GameState] (useful for tests & replays).
  GameEngine.fromState(GameState initialState, {int? seed})
    : config = initialState.config,
      _rng = Random(seed) {
    _runtime = BlessingRuntime(
      config: config,
      rng: _rng,
      nextCardId: _nextCardId,
      nextInteractionId: _nextInteractionId,
      activeRoundModifier: initialState.activeRoundModifier,
    );
    _state = initialState;
  }

  final GameBalanceConfig config;
  final Random _rng;
  late final BlessingRuntime _runtime;
  late GameState _state;

  int _cardCounter = 0;
  int _interactionCounter = 0;
  int _lootCounter = 0;

  GameState get state => _state;
  Random get rng => _rng;

  String _nextCardId() => 'c_${++_cardCounter}';
  String _nextInteractionId() => 'i_${++_interactionCounter}';
  String _nextLootId(int seatIndex) =>
      'loot_r${_state.roundNumber}_s${seatIndex}_${++_lootCounter}';

  GameState _createInitialState({
    required AiDifficulty aiDifficulty,
    required String humanName,
    required List<String> aiNames,
    List<SeatSetup>? seats,
  }) {
    // Build one standard 52-card deck and deal 10 unique cards to each of the 4 players.
    final fullDeck = <PlayingCard>[
      for (final suit in CardSuit.values)
        for (final rank in CardRank.values)
          PlayingCard(id: _nextCardId(), suit: suit, rank: rank),
    ]..shuffle(_rng);

    final players = <PlayerState>[];
    for (int i = 0; i < config.playerCount; i++) {
      final start = i * config.initialDeckSize;
      final initialCards = fullDeck.sublist(
        start,
        start + config.initialDeckSize,
      );
      final seat = seats != null ? seats[i] : null;
      players.add(
        PlayerState(
          id: seat?.id ?? (i == 0 ? 'human' : 'ai_$i'),
          name:
              seat?.name ??
              (i == 0 ? humanName : aiNames[(i - 1) % aiNames.length]),
          seatIndex: i,
          seatType: seat?.seatType ?? (i == 0 ? SeatType.human : SeatType.ai),
          hp: config.initialHp,
          gold: config.initialGold,
          permanentDeck: initialCards,
          blessings: const [],
        ),
      );
    }

    final initialStart = _rng.nextInt(config.playerCount);
    final scheduledModifierRounds =
        RoundModifierScheduler.schedulePointsModifierRounds(
          config: config,
          rng: _rng,
        );
    final initial = GameState(
      config: config,
      aiDifficulty: aiDifficulty,
      roundNumber: 0,
      stepNumber: 0,
      startingPlayerIndex: initialStart,
      activePointerSeatIndex: initialStart,
      phase: GamePhase.resolvingStep,
      players: players,
      scheduledModifierRounds: scheduledModifierRounds,
      battleLog: [
        '对局开始：4 名玩家各从 52 张牌中分得 ${config.initialDeckSize} 张初始牌库，初始 ${config.initialGold} 巫术金块。',
      ],
    );

    _state = initial;
    _runtime.drainEvents();
    _startNextRound();
    _state = _state.copyWith(lastDispatchEvents: _runtime.drainEvents());
    return _state;
  }

  /// Dispatches any unified [GameAction] into the state machine.
  GameState dispatch(GameAction action) {
    _runtime.drainEvents();
    _runtime.activeRoundModifier = _state.activeRoundModifier;
    switch (action) {
      case DrawCardAction():
        _handleStepDecision(action.playerId, StepDecision.draw);
      case StandAction():
        _handleStepDecision(action.playerId, StepDecision.stand);
      case ResolveRetrospectAction():
        _handleResolveRetrospect(action.playerId, discard: action.discard);
      case ResolveEnlistmentAction():
        _handleResolveEnlistment(action.playerId, action.chosenCardId);
      case ResolveBlessingSuitAction():
        _handleResolveBlessingSuit(action.playerId, action.suit);
      case ResolvePackCardAction():
        _handleResolvePackCard(action.playerId, action.chosenCardId);
      case ResolveChangeAction():
        _handleResolveChange(
          action.playerId,
          targetCardId: action.targetCardId,
          optionId: action.optionId,
          skip: action.skip,
        );
      case ShopBuySlotAction():
        _handleShopBuy(action.playerId, action.slotIndex);
      case ShopToggleLockAction():
        _handleShopToggleLock(action.playerId, action.slotIndex);
      case ShopRefreshAction():
        _handleShopRefresh(action.playerId);
      case ShopReadyAction():
        _handleShopReady(action.playerId);
      case ProceedFromSettlementAction():
        _handleProceedFromSettlement(action.playerId, force: action.force);
      case AdvanceStepRevealAction():
        _handleAdvanceStepReveal();
      case AdvanceSettlementStepAction():
        _handleAdvanceSettlementStep();
      case ConvertSeatToAiAction():
        _handleConvertSeatToAi(action.playerId, aiName: action.aiName);
    }
    _state = _state.copyWith(lastDispatchEvents: _runtime.drainEvents());
    return _state;
  }

  // =========================================================================
  // ROUND LIFECYCLE
  // =========================================================================
  void _startNextRound() {
    final nextRound = _state.roundNumber + 1;
    final nextStartIdx = nextRound == 1
        ? _state.startingPlayerIndex
        : _nextAliveSeat(_state.startingPlayerIndex);

    final modRoll = RoundModifierScheduler.rollForRound(
      config: config,
      nextRound: nextRound,
      scheduledModifierRounds: _state.scheduledModifierRounds,
      usedRoundModifiers: _state.usedRoundModifiers,
      normalRoundsSinceModifier: _state.normalRoundsSinceModifier,
      rng: _rng,
    );
    final activeModifier = modRoll.activeModifier;
    _runtime.activeRoundModifier = activeModifier;

    var nextPlayers = <PlayerState>[];
    for (final p in _state.players) {
      if (!p.isAlive) {
        nextPlayers.add(
          p.copyWith(
            clearShopState: true,
            freeAllPacksUsedThisShop: 0,
            goldTideGoldThisRound: 0,
            roundStartEmberIds: const [],
            guiYiUsedThisRound: false,
            ceFengUsedThisRound: false,
            faceCardsDrawnThisRound: 0,
            xieTongTriggersThisRound: 0,
            stepDecision: StepDecision.none,
            roundBonusCarrotPoints: 0,
          ),
        );
        continue;
      }

      final shuffledPile = [...p.permanentDeck]..shuffle(_rng);
      nextPlayers.add(
        p.copyWith(
          drawPile: shuffledPile,
          hand: const [],
          discardedThisRound: const [],
          roundLimitBonus: 0,
          roundExtraPoints: 0,
          roundPointAdjustment: 0,
          stood: false,
          busted: false,
          stepDecision: StepDecision.none,
          lieWangTriggersThisRound: 0,
          fuShengUsedThisRound: false,
          baoJunUsedThisRound: false,
          qiDeWanGeUsedThisRound: false,
          mingJieUsedThisRound: false,
          colossusOverstepTriggeredThisRound: false,
          freeAllPacksUsedThisShop: 0,
          goldTideGoldThisRound: 0,
          roundStartEmberIds: const [],
          guiYiUsedThisRound: false,
          ceFengUsedThisRound: false,
          faceCardsDrawnThisRound: 0,
          xieTongTriggersThisRound: 0,
          sevenTransgressionCount: 0,
          roundBonusCarrotPoints: 0,
          clearShopState: true,
          pendingInteractions: const [],
          roundLogs: const [],
        ),
      );
    }

    nextPlayers = BlessingEffects.onRoundStartAll(nextPlayers, _runtime);
    nextPlayers = BlessingEffects.onRoundStartModifier(
      players: nextPlayers,
      startingPlayerIndex: nextStartIdx,
      modifier: activeModifier,
      rt: _runtime,
    );

    // Record embers held at round start (after round-start blessings & modifiers,
    // including 《火种空投》) for Scheme A round-end cooling.
    if (config.isEmberEnabled) {
      for (int i = 0; i < nextPlayers.length; i++) {
        final p = nextPlayers[i];
        if (!p.isAlive) continue;
        final startEmbers = EmberRules.playerEmberIds(p)
            .toList(growable: false);
        if (startEmbers.isNotEmpty) {
          nextPlayers[i] = p.copyWith(roundStartEmberIds: startEmbers);
        }
      }
    }

    // Anti-bury shuffle: ensure any ember card in a deck > topWindow sits in indices 0..topWindow-1.
    // Embers already sitting within indices 0..topWindow-1 (e.g. 《火种空投》 leader top-3) are untouched.
    for (int i = 0; i < nextPlayers.length; i++) {
      final p = nextPlayers[i];
      if (!p.isAlive || p.drawPile.isEmpty) continue;
      final adjusted = EmberRules.applyAntiBuryShuffle(
        p.drawPile,
        _rng,
        topWindow: config.emberShuffleTopWindow,
      );
      if (!identical(adjusted, p.drawPile)) {
        nextPlayers[i] = p.copyWith(drawPile: adjusted);
      }
    }

    // Players whose drawPile is empty at round start auto-stand immediately!
    final firstStepQueue = <int>[];
    for (int offset = 0; offset < nextPlayers.length; offset++) {
      final idx = (nextStartIdx + offset) % nextPlayers.length;
      final p = nextPlayers[idx];
      if (!p.isAlive) continue;
      if (p.drawPile.isEmpty) {
        nextPlayers[idx] = p.copyWith(
          stood: true,
          roundLogs: [...p.roundLogs, '牌库为空，自动停牌'],
        );
      } else {
        firstStepQueue.add(idx);
      }
    }

    final starterName = nextPlayers[nextStartIdx].name;
    final modifierSuffix = activeModifier != null
        ? '｜异变：${RoundModifierCatalog.byId(activeModifier).name}'
        : '';
    final roundStartHeader = config.isPointsFormat
        ? '=== 第 $nextRound/${config.pointsMatchTotalRounds} 轮开始（起始标识：$starterName${config.isFinalDoubleRound(nextRound) ? '｜决胜轮积分×2' : ''}$modifierSuffix），自动进入首轮发牌 ==='
        : '=== 第 $nextRound 轮开始（起始标识：$starterName$modifierSuffix），自动进入首轮发牌 ===';
    final roundStartLogs = <String>[
      roundStartHeader,
      for (final p in nextPlayers)
        for (final note in p.roundLogs) '[R$nextRound·开局] ${p.name}：$note',
    ];
    _state = _state.copyWith(
      roundNumber: nextRound,
      stepNumber: 1,
      startingPlayerIndex: nextStartIdx,
      activePointerSeatIndex: firstStepQueue.isNotEmpty
          ? firstStepQueue.first
          : nextStartIdx,
      phase: GamePhase.resolvingStep,
      players: nextPlayers,
      activeRoundModifier: activeModifier,
      clearActiveRoundModifier: activeModifier == null,
      usedRoundModifiers: modRoll.usedModifiers,
      normalRoundsSinceModifier: modRoll.normalRoundsSinceModifier,
      revealDrawQueue: firstStepQueue,
      settleQueue: const [],
      emberCoolingResolvedThisRound: false,
      blindRevealedPlayerIds: const [],
      settledScores: const {},
      clearActiveSettlementBanner: true,
      clearLastSettlement: true,
      settlementReadyPlayerIds: const [],
      battleLog: [..._state.battleLog, ...roundStartLogs],
    );

    if (firstStepQueue.isEmpty) {
      _beginSettlementEffects();
    }
  }

  int _nextAliveSeat(int fromIndex) {
    for (int offset = 1; offset <= _state.players.length; offset++) {
      final idx = (fromIndex + offset) % _state.players.length;
      if (_state.players[idx].isAlive) return idx;
    }
    return fromIndex;
  }

  // =========================================================================
  // STEP DECISION & REVEAL PHASE
  // =========================================================================
  void _handleStepDecision(String playerId, StepDecision decision) {
    if (_state.phase != GamePhase.stepDecision) return;

    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    final p = _state.players[idx];
    if (!p.isAlive || p.stood || p.busted) return;

    final updatedPlayers = [..._state.players];
    updatedPlayers[idx] = p.copyWith(stepDecision: decision);
    _state = _state.copyWith(players: updatedPlayers);

    // Check whether all active (alive & not stood) players have decided.
    final allDecided = _state.players
        .where((pl) => pl.isAlive && !pl.stood && !pl.busted)
        .every((pl) => pl.stepDecision != StepDecision.none);

    if (allDecided) {
      _executeStepReveal();
    }
  }

  void _executeStepReveal() {
    final players = [..._state.players];
    final logs = [..._state.battleLog];
    final drawQueue = <int>[];

    // Process clockwise starting from startingPlayerIndex:
    // Stand players lock immediately; Draw players enter the sequential clockwise queue.
    for (int offset = 0; offset < players.length; offset++) {
      final idx = (_state.startingPlayerIndex + offset) % players.length;
      final p = players[idx];
      if (!p.isAlive || p.stood || p.busted) continue;

      final decision = p.stepDecision;
      if (decision == StepDecision.stand) {
        final limit = p.pointLimit(config.defaultPointLimit);
        final score = ScoreCalculator.evaluate(
          hand: p.hand,
          pointLimit: limit,
          pointAdjustment: p.roundPointAdjustment,
          sevenTransgressionCount: p.sevenTransgressionCount,
          spadeBonusPerCard: ScoreCalculator.spadeBonusForModifier(
            _state.activeRoundModifier,
          ),
        );
        players[idx] = p.copyWith(
          stood: true,
          stepDecision: StepDecision.none,
          roundLogs: [...p.roundLogs, '选择停牌'],
        );
        logs.add(
          '[R${_state.roundNumber}·S${_state.stepNumber}] ${p.name} 选择停牌（${_formatScoreState(p, score, limit)}｜手牌[${_formatCards(p.hand)}]）',
        );
      } else if (decision == StepDecision.draw) {
        players[idx] = p.copyWith(stepDecision: StepDecision.none);
        drawQueue.add(idx);
      }
    }

    _state = _state.copyWith(
      players: players,
      revealDrawQueue: drawQueue,
      activePointerSeatIndex: drawQueue.isNotEmpty
          ? drawQueue.first
          : _state.startingPlayerIndex,
      phase: GamePhase.resolvingStep,
      battleLog: logs,
    );

    if (drawQueue.isEmpty) {
      _checkPostStepState();
    }
  }

  /// Pops and deals 1 seat from [GameState.revealDrawQueue] in clockwise order,
  /// pointing [GameState.activePointerSeatIndex] directly at the seat being dealt.
  void _handleAdvanceStepReveal() {
    if (_state.phase != GamePhase.resolvingStep) return;

    // Pause queue while any player has an unresolved step interaction (回溯 / 入伍检查).
    final anyInteraction = _state.players.any(
      (p) => p.isAlive && p.hasPendingInteraction,
    );
    if (anyInteraction) return;

    if (_state.revealDrawQueue.isEmpty) {
      _checkPostStepState();
      return;
    }

    final seatIdx = _state.revealDrawQueue.first;
    final remainingQueue = _state.revealDrawQueue.sublist(1);
    var players = [..._state.players];
    final stepLogs = <String>[];

    if (players[seatIdx].isAlive &&
        !players[seatIdx].stood &&
        !players[seatIdx].busted) {
      players = _beginDrawForPlayer(
        players,
        seatIdx,
        stepLogs,
        pendingRevealDrawSeats: remainingQueue.toSet(),
      );
    }

    _state = _state.copyWith(
      players: players,
      activePointerSeatIndex: seatIdx,
      revealDrawQueue: remainingQueue,
      battleLog: stepLogs.isEmpty
          ? _state.battleLog
          : [..._state.battleLog, ...stepLogs],
    );

    _checkPostStepState();
  }

  List<PlayerState> _beginDrawForPlayer(
    List<PlayerState> players,
    int idx,
    List<String> stepLogs, {
    Set<int> pendingRevealDrawSeats = const {},
  }) {
    final all = [...players];
    final p = all[idx];

    // If draw pile is empty, player automatically stands instead of spawning temporary cards.
    if (p.drawPile.isEmpty) {
      all[idx] = p.copyWith(
        stood: true,
        roundLogs: [...p.roundLogs, '牌库已空，自动停牌'],
      );
      stepLogs.add(
        '[R${_state.roundNumber}·S${_state.stepNumber}] ${p.name} 牌库已空，自动停牌',
      );
      return all;
    }

    // Stage 1: On-before-draw hooks (before removing from drawPile, e.g. 入伍检查)
    final beforeRes = BlessingEffects.onBeforeDraw(
      players: all,
      playerIndex: idx,
      rt: _runtime,
    );
    if (beforeRes.intercepted) {
      return beforeRes.players;
    }

    // Standard top-card draw
    final nextPlayers = [...beforeRes.players];
    final current = nextPlayers[idx];
    if (current.drawPile.isEmpty) {
      nextPlayers[idx] = current.copyWith(
        stood: true,
        roundLogs: [...current.roundLogs, '牌库已空，自动停牌'],
      );
      stepLogs.add(
        '[R${_state.roundNumber}·S${_state.stepNumber}] ${current.name} 牌库已空，自动停牌',
      );
      return nextPlayers;
    }
    final nextPile = [...current.drawPile];
    final drawn = nextPile.removeAt(0);
    nextPlayers[idx] = current.copyWith(drawPile: nextPile);

    return _processDrawnCard(
      nextPlayers,
      idx,
      drawn,
      stepLogs,
      pendingRevealDrawSeats: pendingRevealDrawSeats,
    );
  }

  List<PlayerState> _processDrawnCard(
    List<PlayerState> players,
    int idx,
    PlayingCard drawn,
    List<String> stepLogs, {
    String actionLabel = '抽牌',
    Set<int> pendingRevealDrawSeats = const {},
  }) {
    // Stage 2: On-card-revealed hooks (drawn from drawPile, before entering hand/scoring, e.g. 附术·回溯)
    final isActiveDraw = _state.stepNumber >= 2;
    final prevRevealLogCounts = [for (final pl in players) pl.roundLogs.length];
    final revealRes = BlessingEffects.onCardRevealed(
      players: players,
      playerIndex: idx,
      drawnCard: drawn,
      rt: _runtime,
      isActiveDraw: isActiveDraw,
      activeRoundModifier: _state.activeRoundModifier,
    );
    if (revealRes.intercepted) {
      for (int i = 0; i < revealRes.players.length; i++) {
        final pl = revealRes.players[i];
        final prevCount = prevRevealLogCounts[i];
        if (pl.roundLogs.length > prevCount) {
          for (final log in pl.roundLogs.sublist(prevCount)) {
            stepLogs.add(
              '[R${_state.roundNumber}·S${_state.stepNumber}] ${pl.name} $log',
            );
          }
        }
      }
      return revealRes.players;
    }

    // Stage 3: On-card-entered-hand hooks (enters hand & scores, draw effects, 3-tier bust)
    final prevLogCounts = [
      for (final pl in revealRes.players) pl.roundLogs.length,
    ];
    final after = BlessingEffects.onCardEnteredHand(
      players: revealRes.players,
      playerIndex: idx,
      drawnCard: revealRes.card,
      rt: _runtime,
      isActiveDraw: isActiveDraw,
      activeRoundModifier: _state.activeRoundModifier,
      pendingRevealDrawSeats: pendingRevealDrawSeats,
    );
    _recordCardEnteredLogs(
      afterPlayers: after,
      playerIndex: idx,
      drawnCard: revealRes.card,
      prevLogCounts: prevLogCounts,
      actionLabel: actionLabel,
      out: stepLogs,
    );
    return after;
  }

  void _handleResolveEnlistment(String playerId, String chosenCardId) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    final p = _state.players[idx];
    final interaction = p.currentInteraction;
    if (interaction == null ||
        interaction.kind != PendingInteractionKind.enlistmentInspect) {
      return;
    }

    final chosen = interaction.cardCandidates.firstWhere(
      (c) => c.id == chosenCardId,
      orElse: () => interaction.cardCandidates.first,
    );

    final nextPile = [...p.drawPile]..removeWhere((c) => c.id == chosen.id);
    nextPile.shuffle(_rng);

    var all = [..._state.players];
    all[idx] = p.copyWith(
      drawPile: nextPile,
      pendingInteractions: p.pendingInteractions.sublist(1),
    );

    final stepLogs = <String>[];
    all = _processDrawnCard(
      all,
      idx,
      chosen,
      stepLogs,
      actionLabel: '入伍检查选抽',
      pendingRevealDrawSeats: _state.revealDrawQueue.toSet(),
    );
    _state = _state.copyWith(
      players: all,
      battleLog: stepLogs.isEmpty
          ? _state.battleLog
          : [..._state.battleLog, ...stepLogs],
    );
    _checkPostStepState();
  }

  void _handleResolveRetrospect(String playerId, {required bool discard}) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    final p = _state.players[idx];
    final interaction = p.currentInteraction;
    if (interaction == null ||
        interaction.kind != PendingInteractionKind.retrospectDiscard) {
      return;
    }

    final card = interaction.cardCandidates.first;
    var all = [..._state.players];
    all[idx] = p.copyWith(
      pendingInteractions: p.pendingInteractions.sublist(1),
    );

    final stepLogs = <String>[];
    if (discard) {
      final prevLogCounts = [for (final pl in all) pl.roundLogs.length];
      all = BlessingEffects.completeRetrospectDiscard(
        players: all,
        playerIndex: idx,
        discardedCard: card,
        rt: _runtime,
        activeRoundModifier: _state.activeRoundModifier,
      );
      stepLogs.add(
        '[R${_state.roundNumber}·S${_state.stepNumber}] ${all[idx].name} 回溯丢弃 $card',
      );
      for (int i = 0; i < all.length; i++) {
        final pl = all[i];
        final prevCount = prevLogCounts[i];
        if (pl.roundLogs.length > prevCount) {
          for (final log in pl.roundLogs.sublist(prevCount)) {
            if (i == idx && log.startsWith('回溯：丢弃了')) continue;
            stepLogs.add(
              '[R${_state.roundNumber}·S${_state.stepNumber}] ${pl.name} $log',
            );
          }
        }
      }
    } else {
      final prevLogCounts = [for (final pl in all) pl.roundLogs.length];
      all = BlessingEffects.completeRetrospectKeep(
        players: all,
        playerIndex: idx,
        drawnCard: card,
        rt: _runtime,
        activeRoundModifier: _state.activeRoundModifier,
      );
      _recordCardEnteredLogs(
        afterPlayers: all,
        playerIndex: idx,
        drawnCard: card,
        prevLogCounts: prevLogCounts,
        actionLabel: '回溯保留',
        out: stepLogs,
      );
    }

    _state = _state.copyWith(
      players: all,
      battleLog: stepLogs.isEmpty
          ? _state.battleLog
          : [..._state.battleLog, ...stepLogs],
    );
    _checkPostStepState();
  }

  void _checkPostStepState() {
    final anyStepInteraction = _state.players.any(
      (p) => p.isAlive && p.hasPendingInteraction,
    );
    if (anyStepInteraction) {
      _state = _state.copyWith(phase: GamePhase.resolvingStep);
      return;
    }

    // Still more players queued to draw sequentially in this step!
    if (_state.revealDrawQueue.isNotEmpty) {
      _state = _state.copyWith(phase: GamePhase.resolvingStep);
      return;
    }

    // Entering a new step: any active player whose drawPile is now empty auto-stands immediately!
    final players = [..._state.players];
    final autoStandLogs = <String>[];
    for (int i = 0; i < players.length; i++) {
      final p = players[i];
      if (p.isAlive && !p.stood && !p.busted && p.drawPile.isEmpty) {
        players[i] = p.copyWith(
          stood: true,
          roundLogs: [...p.roundLogs, '牌库已空，自动停牌'],
        );
        autoStandLogs.add(
          '[R${_state.roundNumber}·S${_state.stepNumber}] ${p.name} 牌库已空，自动停牌',
        );
      }
    }
    if (autoStandLogs.isNotEmpty) {
      _state = _state.copyWith(
        players: players,
        battleLog: [..._state.battleLog, ...autoStandLogs],
      );
    }

    final anyStillActive = _state.players.any(
      (p) => p.isAlive && !p.stood && !p.busted,
    );

    if (anyStillActive) {
      if (_state.stepNumber >= config.maxStepsPerRound) {
        final cap = config.maxStepsPerRound;
        final forcedPlayers = [..._state.players];
        for (int i = 0; i < forcedPlayers.length; i++) {
          final p = forcedPlayers[i];
          if (p.isAlive && !p.stood && !p.busted) {
            forcedPlayers[i] = p.copyWith(
              stood: true,
              stepDecision: StepDecision.none,
              roundLogs: [...p.roundLogs, '达到单轮 $cap 回合上限，强制停牌'],
            );
          }
        }
        _state = _state.copyWith(
          players: forcedPlayers,
          battleLog: [
            ..._state.battleLog,
            '[R${_state.roundNumber}·S${_state.stepNumber}] 达到单轮 $cap 回合上限，全员强制停牌进入结算',
          ],
        );
        _beginSettlementEffects();
        return;
      }
      _state = _state.copyWith(
        phase: GamePhase.stepDecision,
        stepNumber: _state.stepNumber + 1,
        activePointerSeatIndex: _state.startingPlayerIndex,
      );
    } else {
      _beginSettlementEffects();
    }
  }

  // =========================================================================
  // CLOCKWISE SETTLEMENT EFFECTS PLAYBACK -> FINAL ROUND SETTLEMENT
  // =========================================================================
  void _beginSettlementEffects() {
    final queue = <int>[];
    for (int offset = 0; offset < _state.players.length; offset++) {
      final idx = (_state.startingPlayerIndex + offset) % _state.players.length;
      if (_state.players[idx].isAlive) {
        queue.add(idx);
      }
    }

    _state = _state.copyWith(
      phase: GamePhase.settlingEffects,
      settleQueue: queue,
      emberCoolingResolvedThisRound: false,
      blindRevealedPlayerIds: const [],
      settledScores: const {},
      activePointerSeatIndex: queue.isNotEmpty
          ? queue.first
          : _state.startingPlayerIndex,
      clearActiveSettlementBanner: true,
    );

    if (queue.isEmpty) {
      _finalizeRoundSettlement();
    }
  }

  void _handleAdvanceSettlementStep() {
    if (_state.phase != GamePhase.settlingEffects) return;

    // All alive seats have finished playing their settlement effects ->
    // resolve Scheme A round-end ember cooling finale (if applicable), else open ranking modal!
    if (_state.settleQueue.isEmpty) {
      _resolveEmberCoolingOrFinalize();
      return;
    }

    final seatIdx = _state.settleQueue.first;
    final remaining = _state.settleQueue.sublist(1);
    final players = [..._state.players];
    final p = players[seatIdx];

    if (!p.isAlive) {
      _state = _state.copyWith(settleQueue: remaining);
      if (remaining.isEmpty) _resolveEmberCoolingOrFinalize();
      return;
    }

    var nextRevealedIds = _state.blindRevealedPlayerIds;
    if (_state.activeRoundModifier == RoundModifierId.blindBoxTable &&
        !nextRevealedIds.contains(p.id)) {
      nextRevealedIds = List<String>.unmodifiable([...nextRevealedIds, p.id]);
      final limit = p.pointLimit(config.defaultPointLimit);
      final score = ScoreCalculator.evaluate(
        hand: p.hand,
        pointLimit: limit,
        pointAdjustment: p.roundPointAdjustment,
        sevenTransgressionCount: p.sevenTransgressionCount,
        spadeBonusPerCard: ScoreCalculator.spadeBonusForModifier(
          _state.activeRoundModifier,
        ),
      );
      final initialBasePoints = p.busted ? 0 : score.currentPoints;
      final initialExtra = p.busted ? 0 : p.totalExtraPoints;
      final revealEffects = p.busted
          ? <TriggerEffectItem>[
              TriggerEffectItem(
                icon: TriggerEffectIcon.bust,
                label: '本轮已爆牌 · 翻开 ${p.hand.length} 张手牌',
              ),
            ]
          : <TriggerEffectItem>[
              TriggerEffectItem(
                icon: TriggerEffectIcon.scoreSet,
                label: '亮牌基础点数 $initialBasePoints / 上限 $limit',
              ),
              if (initialExtra > 0)
                TriggerEffectItem(
                  icon: TriggerEffectIcon.extraUp,
                  label: '已有额外点数 +$initialExtra',
                ),
            ];
      _runtime.emit(
        TriggerEvent(
          id: _runtime.nextEventId(),
          seatIndex: p.seatIndex,
          playerId: p.id,
          playerName: p.name,
          timing: TriggerTiming.settlement,
          sourceName: '盲盒揭晓',
          sourceSubtitle: '异变 · 逐席亮牌',
          modifierId: RoundModifierId.blindBoxTable,
          effects: List<TriggerEffectItem>.unmodifiable(revealEffects),
          seatDeltas: [
            TriggerSeatDelta(
              seatIndex: p.seatIndex,
              playerId: p.id,
              snapshot: VisualSeatSnapshot(
                currentPoints: initialBasePoints,
                pointLimit: limit,
                extraPoints: initialExtra,
                busted: p.busted,
              ),
            ),
          ],
        ),
      );
    }

    final prevLogCount = p.roundLogs.length;
    final res = BlessingEffects.onSettlePlayer(
      p,
      _runtime,
      activeRoundModifier: _state.activeRoundModifier,
    );
    players[seatIdx] = res.player;

    final triggeredNotes = res.player.roundLogs.length > prevLogCount
        ? res.player.roundLogs.sublist(prevLogCount)
        : const <String>[];

    final nextSettled =
        Map<String, SettledScoreSnapshot>.from(_state.settledScores)
          ..[p.id] = SettledScoreSnapshot(
            basePoints: res.basePoints,
            extraPoints: res.extraPoints,
            finalPoints: res.finalPoints,
            triggeredNotes: triggeredNotes,
            handSnapshot: res.settledHand,
          );

    final banner = triggeredNotes.isNotEmpty
        ? '${p.name} 结算触发：${triggeredNotes.join(' · ')}'
        : (res.extraPoints > 0 && !res.player.busted
              ? '${p.name} 结算：${res.basePoints} + 额外 ${res.extraPoints} = ${res.finalPoints} 点'
              : null);

    final settleLogs = <String>[
      for (final note in triggeredNotes)
        '[R${_state.roundNumber}·结算] ${p.name}：$note',
      if (!res.player.busted &&
          (triggeredNotes.isNotEmpty || res.extraPoints > 0))
        '[R${_state.roundNumber}·结算] ${p.name} 最终点数 ${res.basePoints}+额外${res.extraPoints}=${res.finalPoints}｜手牌[${_formatCards(res.settledHand)}]',
    ];

    _state = _state.copyWith(
      players: players,
      settleQueue: remaining,
      blindRevealedPlayerIds: nextRevealedIds,
      settledScores: nextSettled,
      activePointerSeatIndex: seatIdx,
      activeSettlementBanner: banner,
      clearActiveSettlementBanner: banner == null,
      battleLog: settleLogs.isEmpty
          ? _state.battleLog
          : [..._state.battleLog, ...settleLogs],
    );
  }

  ({bool isTerminal, Set<String> survivingAfterRoundIds})
  _predictRoundSurvival() {
    final alive = _state.players.where((p) => p.isAlive).toList();
    if (config.isPointsFormat) {
      return (
        isTerminal: _state.roundNumber >= config.pointsMatchTotalRounds,
        survivingAfterRoundIds: {for (final p in alive) p.id},
      );
    }

    final scores = <String, int>{};
    for (final p in alive) {
      final settled = _state.settledScores[p.id];
      if (settled != null) {
        scores[p.id] = settled.finalPoints;
      } else {
        final limit = p.pointLimit(config.defaultPointLimit);
        final eval = ScoreCalculator.evaluate(
          hand: p.hand,
          pointLimit: limit,
          pointAdjustment: p.roundPointAdjustment,
          sevenTransgressionCount: p.sevenTransgressionCount,
          spadeBonusPerCard: ScoreCalculator.spadeBonusForModifier(
            _state.activeRoundModifier,
          ),
        );
        scores[p.id] = p.busted ? 0 : eval.currentPoints + p.totalExtraPoints;
      }
    }

    int? bestScore;
    for (final p in alive) {
      if (p.busted) continue;
      final sc = scores[p.id]!;
      if (bestScore == null || sc > bestScore) {
        bestScore = sc;
      }
    }

    final roundDamage = config.damageForRound(_state.roundNumber);
    final surviving = <String>{};
    for (final p in alive) {
      final isFirst =
          !p.busted && bestScore != null && scores[p.id] == bestScore;
      final hpAfter = isFirst
          ? p.hp
          : (p.hp - roundDamage).clamp(0, config.maxHp);
      if (hpAfter > 0) {
        surviving.add(p.id);
      }
    }

    return (
      isTerminal: surviving.length <= 1,
      survivingAfterRoundIds: surviving,
    );
  }

  void _resolveEmberCoolingOrFinalize() {
    if (!_state.emberCoolingResolvedThisRound && config.isEmberEnabled) {
      final survival = _predictRoundSurvival();
      if (!survival.isTerminal) {
        final cooling = EmberRules.resolveRoundEndCooling(
          players: _state.players,
          startingPlayerIndex: _state.startingPlayerIndex,
          config: config,
          rng: _rng,
          eligibleTargetPlayerIds: survival.survivingAfterRoundIds,
        );
        if (cooling.entries.isNotEmpty) {
          for (final entry in cooling.entries) {
            _runtime.emit(
              EmberRules.buildCoolingEvent(
                entry,
                eventId: _runtime.nextEventId(),
              ),
            );
          }
          _state = _state.copyWith(
            phase: GamePhase.settlingEffects,
            players: cooling.players,
            settleQueue: const [],
            emberCoolingResolvedThisRound: true,
            activePointerSeatIndex: cooling.entries.first.fromSeatIndex,
            clearActiveSettlementBanner: true,
            battleLog: [..._state.battleLog, ...cooling.battleLogs],
          );
          return;
        }
        _state = _state.copyWith(
          players: cooling.players,
          emberCoolingResolvedThisRound: true,
        );
      }
    }
    _finalizeRoundSettlement();
  }

  void _finalizeRoundSettlement() {
    final players = [..._state.players];
    final settledScores = Map<String, SettledScoreSnapshot>.from(
      _state.settledScores,
    );

    // Ensure every alive player has a settled snapshot (safety fallback).
    for (int offset = 0; offset < players.length; offset++) {
      final idx = (_state.startingPlayerIndex + offset) % players.length;
      final p = players[idx];
      if (!p.isAlive || settledScores.containsKey(p.id)) continue;
      final res = BlessingEffects.onSettlePlayer(
        p,
        _runtime,
        activeRoundModifier: _state.activeRoundModifier,
      );
      players[idx] = res.player;
      settledScores[p.id] = SettledScoreSnapshot(
        basePoints: res.basePoints,
        extraPoints: res.extraPoints,
        finalPoints: res.finalPoints,
        triggeredNotes: const [],
        handSnapshot: res.settledHand,
      );
    }

    // Rank alive players: non-busted by finalPoints desc, busted at bottom.
    final alive = players.where((p) => p.isAlive).toList();
    final nonBusted = alive.where((p) => !p.busted).toList()
      ..sort(
        (a, b) => settledScores[b.id]!.finalPoints.compareTo(
          settledScores[a.id]!.finalPoints,
        ),
      );

    final bestScore = nonBusted.isEmpty
        ? null
        : settledScores[nonBusted.first.id]!.finalPoints;

    final rankById = <String, int>{};
    int currentRank = 1;
    for (int i = 0; i < nonBusted.length; i++) {
      if (i > 0 &&
          settledScores[nonBusted[i].id]!.finalPoints <
              settledScores[nonBusted[i - 1].id]!.finalPoints) {
        currentRank = i + 1;
      }
      rankById[nonBusted[i].id] = currentRank;
    }
    final bustedRank = nonBusted.length + 1;
    for (final p in alive.where((p) => p.busted)) {
      rankById[p.id] = bustedRank;
    }

    final isPointsFormat = config.isPointsFormat;
    final roundDamage = config.damageForRound(_state.roundNumber);
    final results = <PlayerRoundResult>[];
    final logs = [..._state.battleLog];

    for (final p in alive) {
      final idx = players.indexWhere((x) => x.id == p.id);
      var updated = players[idx];
      final rank = rankById[p.id]!;
      final sc = settledScores[p.id]!;
      final isFirst =
          !updated.busted && bestScore != null && sc.finalPoints == bestScore;

      final hpDelta = isPointsFormat ? 0 : (isFirst ? 0 : -roundDamage);
      final hpAfter = isPointsFormat
          ? updated.hp
          : (updated.hp + hpDelta).clamp(0, config.maxHp);

      final rawGoldReward = config.goldForRank(
        rank,
        busted: updated.busted,
        roundNumber: _state.roundNumber,
      );
      final goldBefore = updated.gold;
      updated = BlessingEffects.addGold(updated, rawGoldReward);
      final actualGoldDelta = updated.gold - goldBefore;

      final eliminatedNow = !isPointsFormat && hpAfter <= 0;
      final nextBestRoundPoints =
          !updated.busted &&
              (updated.bestRoundPoints == null ||
                  sc.finalPoints > updated.bestRoundPoints!)
          ? sc.finalPoints
          : updated.bestRoundPoints;

      final rankPointsDelta = isPointsFormat
          ? config.pointsForRank(
              rank,
              busted: updated.busted,
              roundNumber: _state.roundNumber,
            )
          : 0;
      final bonusPointsDelta = isPointsFormat
          ? updated.roundBonusCarrotPoints
          : 0;
      final pointsDelta = rankPointsDelta + bonusPointsDelta;
      // NOTE: bonusPointsDelta was already added into updated.carrotPoints by
      // BlessingEffects.healHpDetailed() during draw/settlement, so only add
      // rankPointsDelta here to avoid double-counting!
      final pointsAfter = isPointsFormat
          ? updated.carrotPoints + rankPointsDelta
          : updated.carrotPoints;
      final nextRoundWinCount =
          updated.roundWinCount + (!updated.busted && rank == 1 ? 1 : 0);
      final nextBustCount = updated.bustCount + (updated.busted ? 1 : 0);

      updated = updated.copyWith(
        hp: hpAfter,
        eliminated: eliminatedNow ? true : updated.eliminated,
        eliminatedRound: eliminatedNow
            ? _state.roundNumber
            : updated.eliminatedRound,
        bestRoundPoints: nextBestRoundPoints,
        carrotPoints: pointsAfter,
        roundWinCount: nextRoundWinCount,
        bustCount: nextBustCount,
      );
      players[idx] = updated;

      results.add(
        PlayerRoundResult(
          playerId: updated.id,
          playerName: updated.name,
          rank: rank,
          busted: updated.busted,
          basePoints: sc.basePoints,
          extraPoints: sc.extraPoints,
          finalPoints: sc.finalPoints,
          pointLimit: updated.pointLimit(config.defaultPointLimit),
          hpDelta: hpDelta,
          goldDelta: actualGoldDelta,
          hpAfter: hpAfter,
          pointsDelta: pointsDelta,
          rankPointsDelta: rankPointsDelta,
          bonusPointsDelta: bonusPointsDelta,
          pointsAfter: pointsAfter,
          handSnapshot: [...(sc.handSnapshot ?? updated.hand)],
          notes: [...updated.roundLogs],
        ),
      );
    }

    results.sort((a, b) => a.rank.compareTo(b.rank));
    for (final r in results) {
      final status = r.busted ? '爆牌' : '${r.finalPoints}点';
      if (isPointsFormat) {
        final pointsDetail = r.bonusPointsDelta > 0
            ? '萝卜积分 +${r.pointsDelta}[名次+${r.rankPointsDelta}/祝福+${r.bonusPointsDelta}]（总计${r.pointsAfter}）'
            : '萝卜积分 +${r.pointsDelta}（总计${r.pointsAfter}）';
        logs.add(
          '第${r.rank}名 ${r.playerName}：$status｜$pointsDetail｜+${r.goldDelta}金',
        );
      } else {
        logs.add(
          '第${r.rank}名 ${r.playerName}：$status｜萝卜点 ${r.hpDelta == 0 ? '保住' : r.hpDelta}（剩${r.hpAfter}）｜+${r.goldDelta}金',
        );
      }
    }

    final settlement = RoundSettlementRecord(
      roundNumber: _state.roundNumber,
      results: results,
    );

    String? winnerId;
    if (isPointsFormat) {
      if (_state.roundNumber >= config.pointsMatchTotalRounds) {
        final standings = PointsStandingsCalculator.rankFinalStandings(
          _state.copyWith(players: players, lastSettlement: settlement),
        );
        if (standings.isNotEmpty) {
          winnerId = standings.first.player.id;
        }
      }
    } else {
      final remainingAlive = players.where((p) => p.isAlive).toList();
      if (remainingAlive.length == 1) {
        winnerId = remainingAlive.first.id;
      } else if (remainingAlive.isEmpty) {
        winnerId = results.first.playerId;
      }
    }

    _state = _state.copyWith(
      phase: GamePhase.roundSettlement,
      players: players,
      settleQueue: const [],
      clearActiveSettlementBanner: true,
      lastSettlement: settlement,
      settlementReadyPlayerIds: const [],
      winnerId: winnerId,
      battleLog: logs,
    );
  }

  void _handleProceedFromSettlement(String playerId, {required bool force}) {
    if (_state.phase != GamePhase.roundSettlement) return;

    if (!force) {
      final idx = _playerIndex(playerId);
      if (idx < 0) return;
      final readyIds = <String>{..._state.settlementReadyPlayerIds, playerId};

      // Only alive human seats can block round/match settlement progression;
      // eliminated humans never stall the table!
      final requiredHumans = _state.players.where(
        (p) => p.seatType == SeatType.human && p.isAlive,
      );
      final allConfirmed =
          requiredHumans.isEmpty ||
          requiredHumans.every((p) => readyIds.contains(p.id));

      if (!allConfirmed) {
        _state = _state.copyWith(
          settlementReadyPlayerIds: List<String>.unmodifiable(readyIds),
        );
        return;
      }
    }

    _advanceFromSettlementNow();
  }

  void _advanceFromSettlementNow() {
    if (_state.winnerId != null ||
        _state.alivePlayers.length <= 1 ||
        (config.isPointsFormat &&
            _state.roundNumber >= config.pointsMatchTotalRounds)) {
      String? resolvedWinnerId = _state.winnerId;
      if (resolvedWinnerId == null && config.isPointsFormat) {
        final standings = PointsStandingsCalculator.rankFinalStandings(_state);
        if (standings.isNotEmpty) {
          resolvedWinnerId = standings.first.player.id;
        }
      }
      _state = _state.copyWith(
        phase: GamePhase.matchOver,
        settlementReadyPlayerIds: const [],
        winnerId: resolvedWinnerId,
      );
      return;
    }

    // Enter Witch Shop for all alive players!
    final players = [..._state.players];
    final isNightMarket =
        _state.activeRoundModifier == RoundModifierId.nightMarket;
    final enterShopLogs = <String>[
      '--- 进入第 ${_state.roundNumber} 轮巫术商店 ---',
      if (isNightMarket)
        '--- 异变·狂欢夜市生效：前 ${config.nightMarketFreeRefreshes} 次刷新免费，变化包特价 ${config.nightMarketChangePackPrice} 金 ---',
    ];
    for (int i = 0; i < players.length; i++) {
      if (!players[i].isAlive) continue;
      final prevLogCount = players[i].roundLogs.length;
      var p = BlessingEffects.onEnterShop(players[i], _runtime);
      for (final note in p.roundLogs.sublist(prevLogCount)) {
        enterShopLogs.add('[R${_state.roundNumber}·进店] ${p.name}：$note');
      }
      final shop = ShopGenerator.generateShop(
        player: p,
        roundNumber: _state.roundNumber,
        config: config,
        rng: _rng,
        freeRefreshesRemaining: isNightMarket
            ? config.nightMarketFreeRefreshes
            : 0,
        changePackPriceOverride: isNightMarket
            ? config.nightMarketChangePackPrice
            : null,
        lockedSlots: p.lockedShopSlots,
      );
      final keptLocked = shop.slots
          .where((s) => s.locked && !s.purchased)
          .toList(growable: false);
      final nextSeenCounts = _recordNewlyGeneratedShopBlessings(
        p.shopSeenBlessingCounts,
        shop,
      );
      p = p.copyWith(
        shopState: shop,
        lockedShopSlots: keptLocked,
        shopSeenBlessingCounts: nextSeenCounts,
        freeAllPacksUsedThisShop: 0,
      );
      players[i] = p;
    }

    _state = _state.copyWith(
      phase: GamePhase.shop,
      players: players,
      settlementReadyPlayerIds: const [],
      battleLog: [..._state.battleLog, ...enterShopLogs],
    );
  }

  void _handleConvertSeatToAi(String playerId, {String? aiName}) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    final p = _state.players[idx];
    if (p.seatType == SeatType.ai) return;

    final nextName = aiName ?? '${p.name}[AI]';
    final players = [..._state.players];
    players[idx] = p.copyWith(seatType: SeatType.ai, name: nextName);
    _state = _state.copyWith(
      players: players,
      battleLog: [..._state.battleLog, '${p.name} 主动离场，席位由 AI（$nextName）接管'],
    );

    // If roundSettlement was only waiting on this departing player, proceed immediately.
    if (_state.phase == GamePhase.roundSettlement) {
      final remainingAliveHumans = _state.players.where(
        (pl) => pl.seatType == SeatType.human && pl.isAlive,
      );
      final allConfirmed =
          remainingAliveHumans.isEmpty ||
          remainingAliveHumans.every(
            (pl) => _state.settlementReadyPlayerIds.contains(pl.id),
          );
      if (allConfirmed) {
        _advanceFromSettlementNow();
      }
    }
  }

  // =========================================================================
  // WITCH SHOP PHASE
  // =========================================================================
  void _handleShopBuy(String playerId, int slotIndex) {
    if (_state.phase != GamePhase.shop) return;
    final idx = _playerIndex(playerId);
    if (idx < 0) return;

    var p = _state.players[idx];
    final shop = p.shopState;
    if (!p.isAlive || shop == null || shop.ready || p.hasPendingInteraction) {
      return;
    }
    if (slotIndex < 0 || slotIndex >= shop.slots.length) return;

    final slot = shop.slots[slotIndex];
    if (slot.purchased) return;

    // Enforce 4-slot normal blessing cap.
    if (slot.kind == ShopItemKind.blessing &&
        !slot.isExtraBlessing &&
        ShopGenerator.normalBlessingCount(p) >= config.maxNormalBlessings) {
      return;
    }

    // Block purchasing blessings mutually exclusive with any owned blessing
    // before deducting gold or consuming the first-purchase discount.
    if (slot.kind == ShopItemKind.blessing) {
      final bId = slot.blessingId;
      if (bId == null ||
          ShopGenerator.hasMutualExclusion(bId, p.blessings.map((b) => b.id))) {
        return;
      }
    }

    final remainingFreeAllPacks = p.remainingFreeAllPacks(config);
    final freeAllPackActive = remainingFreeAllPacks > 0;
    final basePrice = slot.effectivePrice(
      blessingDiscountActive: shop.blessingDiscountActive,
      normalDiscount: config.normalBlessingDiscountPrice,
      extraDiscount: config.extraBlessingDiscountPrice,
      freeCardPackActive: freeAllPackActive,
    );
    final price =
        slot.kind == ShopItemKind.changePack &&
            shop.changePackPriceOverride != null
        ? shop.changePackPriceOverride!
        : basePrice;
    if (p.gold < price) return;

    final triggeredFreeAllPack =
        slot.kind == ShopItemKind.cardPack && freeAllPackActive;

    // Deduct gold, mark slot purchased, and clear its lock automatically.
    p = p.copyWith(
      gold: p.gold - price,
      freeAllPacksUsedThisShop: triggeredFreeAllPack
          ? p.freeAllPacksUsedThisShop + 1
          : p.freeAllPacksUsedThisShop,
    );
    final nextSlots = [...shop.slots];
    nextSlots[slotIndex] = slot.copyWith(purchased: true, locked: false);
    final nextLocked = nextSlots
        .where((s) => s.locked && !s.purchased)
        .toList(growable: false);

    // Consuming first-purchase blessing discount reverts all other blessings to full price!
    final nextDiscountActive = slot.kind == ShopItemKind.blessing
        ? false
        : shop.blessingDiscountActive;

    p = p.copyWith(
      shopState: shop.copyWith(
        slots: nextSlots,
        blessingDiscountActive: nextDiscountActive,
        clearLastPackLoot: true,
      ),
      lockedShopSlots: nextLocked,
    );

    final prevLogCount = p.roundLogs.length;
    final shopLogs = <String>[];

    // Trigger 消费主义 on purchase (only once even for 全员征召 3-card pack haul)
    p = BlessingEffects.onShopPurchase(p, _runtime);

    // Apply purchased item effect
    switch (slot.kind) {
      case ShopItemKind.blessing:
        final bId = slot.blessingId!;
        final def = BlessingCatalog.byId(bId);
        p = BlessingEffects.onObtainBlessing(p, bId, _runtime);
        shopLogs.add(
          '[R${_state.roundNumber}·商店] ${p.name} 购买祝福「${def.name}」（-$price金，剩${p.gold}金）',
        );
        break;
      case ShopItemKind.cardPack:
        final packType = slot.cardPackType!;
        final canGainEmber = EmberRules.canPlayerGainEmber(
          player: p,
          allPlayers: _state.players,
          config: config,
        );
        final candidates = ShopGenerator.generatePackCandidates(
          packType: packType,
          count: config.packChoiceCount,
          rng: _rng,
          nextId: _nextCardId,
          allowEmber: canGainEmber,
          maxEmberCards: 1,
        );
        if (triggeredFreeAllPack) {
          final hadKuoJun = p.hasBlessing(BlessingId.kuoJun);
          final workingPlayers = [..._state.players];
          workingPlayers[idx] = p;
          final addedCards = <PlayingCard>[];
          for (final rawCard in candidates) {
            var card = rawCard;
            if (card.isEmber &&
                !EmberRules.canPlayerGainEmber(
                  player: p,
                  allPlayers: workingPlayers,
                  config: config,
                )) {
              card = card.copyWith(clearEnchantment: true);
            }
            p = BlessingEffects.gainCard(p, card, _runtime);
            workingPlayers[idx] = p;
            addedCards.add(card);
          }
          final loot = ShopPackLoot(
            id: _nextLootId(p.seatIndex),
            packType: packType,
            cards: List<PlayingCard>.unmodifiable(addedCards),
            doubledByKuoJun: hadKuoJun,
          );
          p = p.copyWith(shopState: p.shopState!.copyWith(lastPackLoot: loot));
          shopLogs.add(
            '[R${_state.roundNumber}·商店] ${p.name} 触发全员征召（${p.freeAllPacksUsedThisShop}/${config.quanYuanZhengZhaoFreePacksPerShop}）免费购买${packType.label}（0金，剩${p.gold}金），全部获得 ${addedCards.length} 张牌：[${_formatCards(addedCards)}]${hadKuoJun ? '（扩军翻倍）' : ''}',
          );
        } else {
          shopLogs.add(
            '[R${_state.roundNumber}·商店] ${p.name} 购买${packType.label}（-$price金，剩${p.gold}金）',
          );
          final interaction = PendingInteraction(
            id: _nextInteractionId(),
            kind: PendingInteractionKind.choosePackCard,
            title: '打开 ${packType.label}',
            subtitle: '从以下 3 张牌中选择 1 张加入你的牌库（也可跳过）。',
            cardCandidates: candidates,
          );
          p = p.copyWith(
            pendingInteractions: [...p.pendingInteractions, interaction],
          );
        }
        break;
      case ShopItemKind.changePack:
        final changeType = slot.changePackType!;
        shopLogs.add(
          '[R${_state.roundNumber}·商店] ${p.name} 购买${changeType.label}（-$price金，剩${p.gold}金）',
        );
        if (p.permanentDeck.isNotEmpty) {
          final sample = [...p.permanentDeck]..shuffle(_rng);
          final candidates = sample.take(config.changeInspectCount).toList();
          final options = ShopGenerator.generateChangeOptions(
            changePackType: changeType,
            randomChoiceCount: config.randomChangeEffectChoices,
            rng: _rng,
            enableEmber: config.isEmberEnabled,
            emberDisabledReason: EmberRules.shopEmberDisabledReason(
              player: p,
              allPlayers: _state.players,
              config: config,
            ),
          );
          final interaction = PendingInteraction(
            id: _nextInteractionId(),
            kind: PendingInteractionKind.chooseChangeCardAndEffect,
            title: '${changeType.label}：同时选择变化效果与卡牌',
            subtitle: '左侧选择 1 项变化效果，右侧选择 1 张牌库卡牌并确认（也可放弃）。',
            cardCandidates: candidates,
            changePackType: changeType,
            changeOptions: options,
          );
          p = p.copyWith(
            pendingInteractions: [...p.pendingInteractions, interaction],
          );
        }
        break;
    }

    for (final note in p.roundLogs.sublist(prevLogCount)) {
      shopLogs.add('  ↳ ${p.name}：$note');
    }

    final players = [..._state.players];
    players[idx] = p;
    _state = _state.copyWith(
      players: players,
      battleLog: [..._state.battleLog, ...shopLogs],
    );
  }

  void _handleShopToggleLock(String playerId, int slotIndex) {
    if (_state.phase != GamePhase.shop) return;
    final idx = _playerIndex(playerId);
    if (idx < 0) return;

    final p = _state.players[idx];
    final shop = p.shopState;
    if (!p.isAlive || shop == null || shop.ready || p.hasPendingInteraction) {
      return;
    }
    if (slotIndex < 0 || slotIndex >= shop.slots.length) return;

    final slot = shop.slots[slotIndex];
    if (slot.purchased) return;

    final nextSlots = [...shop.slots];
    nextSlots[slotIndex] = slot.copyWith(locked: !slot.locked);
    final nextLocked = nextSlots
        .where((s) => s.locked && !s.purchased)
        .toList(growable: false);

    final players = [..._state.players];
    players[idx] = p.copyWith(
      shopState: shop.copyWith(slots: nextSlots, clearLastPackLoot: true),
      lockedShopSlots: nextLocked,
    );
    _state = _state.copyWith(players: players);
  }

  void _handleShopRefresh(String playerId) {
    if (_state.phase != GamePhase.shop) return;
    final idx = _playerIndex(playerId);
    if (idx < 0) return;

    var p = _state.players[idx];
    final shop = p.shopState;
    if (!p.isAlive || shop == null || shop.ready || p.hasPendingInteraction) {
      return;
    }

    final usedFreeRefresh = shop.freeRefreshesRemaining > 0;
    final cost = usedFreeRefresh
        ? 0
        : config.refreshCostForCount(shop.refreshesDone);
    if (p.gold < cost) return;

    final nextFreeRefreshes = usedFreeRefresh
        ? shop.freeRefreshesRemaining - 1
        : 0;
    p = p.copyWith(gold: p.gold - cost);
    final keptLocked = shop.slots
        .where((s) => s.locked && !s.purchased)
        .toList(growable: false);
    final excludeOnRefresh = {
      for (final s in shop.slots)
        if (!s.locked &&
            !s.purchased &&
            s.kind == ShopItemKind.blessing &&
            s.blessingId != null)
          s.blessingId!,
    };
    final newShop = ShopGenerator.generateShop(
      player: p,
      roundNumber: _state.roundNumber,
      config: config,
      rng: _rng,
      preserveDiscountActive: shop.blessingDiscountActive,
      refreshesDone: shop.refreshesDone + 1,
      freeRefreshesRemaining: nextFreeRefreshes,
      changePackPriceOverride: shop.changePackPriceOverride,
      lockedSlots: keptLocked,
      excludeOnRefresh: excludeOnRefresh,
    );
    final nextSeenCounts = _recordNewlyGeneratedShopBlessings(
      p.shopSeenBlessingCounts,
      newShop,
    );

    final players = [..._state.players];
    players[idx] = p.copyWith(
      shopState: newShop.copyWith(clearLastPackLoot: true),
      lockedShopSlots: newShop.slots
          .where((s) => s.locked && !s.purchased)
          .toList(growable: false),
      shopSeenBlessingCounts: nextSeenCounts,
    );
    _state = _state.copyWith(
      players: players,
      battleLog: [
        ..._state.battleLog,
        '[R${_state.roundNumber}·商店] ${p.name} 刷新商店（-$cost金，剩${p.gold}金）',
      ],
    );
  }

  Map<BlessingId, int> _recordNewlyGeneratedShopBlessings(
    Map<BlessingId, int> current,
    ShopState shop,
  ) {
    Map<BlessingId, int>? next;
    for (final slot in shop.slots) {
      if (slot.locked ||
          slot.kind != ShopItemKind.blessing ||
          slot.blessingId == null) {
        continue;
      }
      next ??= Map<BlessingId, int>.from(current);
      final id = slot.blessingId!;
      next[id] = (next[id] ?? 0) + 1;
    }
    return next == null ? current : Map<BlessingId, int>.unmodifiable(next);
  }

  void _handleResolveBlessingSuit(String playerId, CardSuit suit) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    var p = _state.players[idx];
    final interaction = p.currentInteraction;
    if (interaction == null ||
        interaction.kind != PendingInteractionKind.chooseBlessingSuit) {
      return;
    }

    final bId = interaction.blessingId!;
    final def = BlessingCatalog.byId(bId);
    final prevLogCount = p.roundLogs.length;
    p = p.copyWith(pendingInteractions: p.pendingInteractions.sublist(1));
    p = BlessingEffects.onObtainBlessing(p, bId, _runtime, chosenSuit: suit);

    final shopLogs = <String>[
      '[R${_state.roundNumber}·商店] ${p.name} 为「${def.name}」选定花色 ${suit.symbol}${suit.label}',
      for (final note in p.roundLogs.sublist(prevLogCount))
        '  ↳ ${p.name}：$note',
    ];
    final players = [..._state.players];
    players[idx] = p;
    _state = _state.copyWith(
      players: players,
      battleLog: [..._state.battleLog, ...shopLogs],
    );
  }

  void _handleResolvePackCard(String playerId, String? chosenCardId) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    var p = _state.players[idx];
    final interaction = p.currentInteraction;
    if (interaction == null ||
        interaction.kind != PendingInteractionKind.choosePackCard) {
      return;
    }

    final prevLogCount = p.roundLogs.length;
    final shopLogs = <String>[];
    p = p.copyWith(pendingInteractions: p.pendingInteractions.sublist(1));
    if (chosenCardId != null) {
      final chosen = interaction.cardCandidates.where(
        (c) => c.id == chosenCardId,
      );
      if (chosen.isNotEmpty) {
        var cardToGain = chosen.first;
        if (cardToGain.isEmber &&
            !EmberRules.canPlayerGainEmber(
              player: p,
              allPlayers: _state.players,
              config: config,
            )) {
          cardToGain = cardToGain.copyWith(clearEnchantment: true);
          shopLogs.add(
            '[R${_state.roundNumber}·商店] ${p.name} 火种已达上限，${chosen.first} 的附术·火种自动熄灭',
          );
        }
        p = BlessingEffects.gainCard(p, cardToGain, _runtime);
        shopLogs.add('[R${_state.roundNumber}·商店] ${p.name} 卡包加入 $cardToGain');
      }
    } else {
      shopLogs.add('[R${_state.roundNumber}·商店] ${p.name} 跳过卡包选牌');
    }
    for (final note in p.roundLogs.sublist(prevLogCount)) {
      shopLogs.add('  ↳ ${p.name}：$note');
    }

    final players = [..._state.players];
    players[idx] = p;
    _state = _state.copyWith(
      players: players,
      battleLog: [..._state.battleLog, ...shopLogs],
    );
  }

  void _handleResolveChange(
    String playerId, {
    String? targetCardId,
    String? optionId,
    bool skip = false,
  }) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return;
    var p = _state.players[idx];
    final interaction = p.currentInteraction;
    if (interaction == null ||
        interaction.kind != PendingInteractionKind.chooseChangeCardAndEffect) {
      return;
    }

    if (skip || targetCardId == null || optionId == null) {
      p = p.copyWith(pendingInteractions: p.pendingInteractions.sublist(1));
      final players = [..._state.players];
      players[idx] = p;
      _state = _state.copyWith(
        players: players,
        battleLog: [
          ..._state.battleLog,
          '[R${_state.roundNumber}·商店] ${p.name} 放弃变化包操作',
        ],
      );
      return;
    }

    final matchingOptions = interaction.changeOptions.where(
      (o) => o.id == optionId,
    );
    if (matchingOptions.isEmpty) return;
    final option = matchingOptions.first;
    if (option.isDisabled) return;

    // Live authoritative cap guard for 「赋予附术·火种」 (defends against bypass or MP race).
    if (option.kind == ChangeEffectKind.toEnchantment &&
        option.enchantment == CardEnchantment.ember &&
        !EmberRules.canPlayerGainEmber(
          player: p,
          allPlayers: _state.players,
          config: config,
        )) {
      final reason =
          EmberRules.shopEmberDisabledReason(
            player: p,
            allPlayers: _state.players,
            config: config,
          ) ??
          '当前模式不可用';
      final refreshedOptions = [
        for (final o in interaction.changeOptions)
          o.id == option.id
              ? ChangeOption(
                  id: o.id,
                  kind: o.kind,
                  label: o.label,
                  suit: o.suit,
                  enchantment: o.enchantment,
                  disabledReason: reason,
                )
              : o,
      ];
      final updatedInteraction = PendingInteraction(
        id: interaction.id,
        kind: interaction.kind,
        title: interaction.title,
        subtitle: interaction.subtitle,
        cardCandidates: interaction.cardCandidates,
        blessingId: interaction.blessingId,
        changePackType: interaction.changePackType,
        targetCardId: interaction.targetCardId,
        changeOptions: refreshedOptions,
      );
      final players = [..._state.players];
      players[idx] = p.copyWith(
        pendingInteractions: [
          updatedInteraction,
          ...p.pendingInteractions.sublist(1),
        ],
      );
      _state = _state.copyWith(players: players);
      return;
    }

    PlayingCard? targetBefore;
    for (final c in p.permanentDeck) {
      if (c.id == targetCardId) {
        targetBefore = c;
        break;
      }
    }

    List<PlayingCard> nextDeck;
    switch (option.kind) {
      case ChangeEffectKind.deleteCard:
        nextDeck = p.permanentDeck.where((c) => c.id != targetCardId).toList();
        break;
      case ChangeEffectKind.toSeven:
        nextDeck = [
          for (final c in p.permanentDeck)
            c.id == targetCardId
                ? c.copyWith(
                    rank: CardRank.seven,
                    clearNumberValueOverride: true,
                  )
                : c,
        ];
        break;
      case ChangeEffectKind.toAce:
        nextDeck = [
          for (final c in p.permanentDeck)
            c.id == targetCardId
                ? c.copyWith(rank: CardRank.ace, clearNumberValueOverride: true)
                : c,
        ];
        break;
      case ChangeEffectKind.toSuit:
        nextDeck = [
          for (final c in p.permanentDeck)
            c.id == targetCardId ? c.copyWith(suit: option.suit) : c,
        ];
        break;
      case ChangeEffectKind.toEnchantment:
        nextDeck = [
          for (final c in p.permanentDeck)
            c.id == targetCardId
                ? c.copyWith(
                    enchantment: option.enchantment,
                    emberTier: option.enchantment == CardEnchantment.ember
                        ? 1
                        : null,
                  )
                : c,
        ];
        break;
    }

    PlayingCard? targetAfter;
    for (final c in nextDeck) {
      if (c.id == targetCardId) {
        targetAfter = c;
        break;
      }
    }
    final changeDesc = option.kind == ChangeEffectKind.deleteCard
        ? '删除 ${targetBefore ?? targetCardId}'
        : '${option.label}（${targetBefore ?? targetCardId} → ${targetAfter ?? '?'}）';

    p = p.copyWith(
      permanentDeck: nextDeck,
      pendingInteractions: p.pendingInteractions.sublist(1),
    );

    final players = [..._state.players];
    players[idx] = p;
    _state = _state.copyWith(
      players: players,
      battleLog: [
        ..._state.battleLog,
        '[R${_state.roundNumber}·商店] ${p.name} 变化包：$changeDesc',
      ],
    );
  }

  void _handleShopReady(String playerId) {
    if (_state.phase != GamePhase.shop) return;
    final idx = _playerIndex(playerId);
    if (idx < 0) return;

    final p = _state.players[idx];
    final shop = p.shopState;
    if (!p.isAlive || shop == null || p.hasPendingInteraction) return;

    final players = [..._state.players];
    players[idx] = p.copyWith(
      shopState: shop.copyWith(ready: true, clearLastPackLoot: true),
    );
    _state = _state.copyWith(players: players);

    final allReady = _state.alivePlayers.every(
      (pl) => pl.shopState?.ready ?? true,
    );
    if (allReady) {
      _startNextRound();
    }
  }

  void _recordCardEnteredLogs({
    required List<PlayerState> afterPlayers,
    required int playerIndex,
    required PlayingCard drawnCard,
    required List<int> prevLogCounts,
    required String actionLabel,
    required List<String> out,
  }) {
    final p = afterPlayers[playerIndex];
    final limit = p.pointLimit(config.defaultPointLimit);
    final score = ScoreCalculator.evaluate(
      hand: p.hand,
      pointLimit: limit,
      pointAdjustment: p.roundPointAdjustment,
      sevenTransgressionCount: p.sevenTransgressionCount,
      spadeBonusPerCard: ScoreCalculator.spadeBonusForModifier(
        _state.activeRoundModifier,
      ),
    );
    final statusSuffix = p.busted ? ' [爆牌]' : (p.stood ? ' [停牌]' : '');
    out.add(
      '[R${_state.roundNumber}·S${_state.stepNumber}] ${p.name} $actionLabel $drawnCard → ${_formatScoreState(p, score, limit)}$statusSuffix｜手牌[${_formatCards(p.hand)}]',
    );
    for (int i = 0; i < afterPlayers.length; i++) {
      final pl = afterPlayers[i];
      final prevCount = i < prevLogCounts.length ? prevLogCounts[i] : 0;
      if (pl.roundLogs.length > prevCount) {
        for (final note in pl.roundLogs.sublist(prevCount)) {
          out.add('  ↳ ${pl.name}：$note');
        }
      }
    }
  }

  String _formatScoreState(PlayerState p, HandScoreResult score, int limit) {
    final adj = p.roundPointAdjustment == 0
        ? ''
        : ' (修正${p.roundPointAdjustment > 0 ? '+' : ''}${p.roundPointAdjustment})';
    final extra = p.totalExtraPoints == 0 ? '' : ' +额外${p.totalExtraPoints}';
    return '${score.currentPoints}/$limit$adj$extra';
  }

  String _formatCards(List<PlayingCard> cards) {
    if (cards.isEmpty) return '空';
    return cards.map((c) => c.toString()).join(' ');
  }

  int _playerIndex(String playerId) =>
      _state.players.indexWhere((p) => p.id == playerId);

  /// Helper for tests & custom setups: grant a blessing directly to a player.
  GameState debugGrantBlessing(
    String playerId,
    BlessingId id, {
    CardSuit? suit,
  }) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return _state;
    final players = [..._state.players];
    players[idx] = BlessingEffects.onObtainBlessing(
      players[idx],
      id,
      _runtime,
      chosenSuit: suit,
    );
    _state = _state.copyWith(players: players);
    return _state;
  }

  /// Helper for tests: check whether a player can currently buy a normal blessing.
  bool canBuyNormalBlessing(String playerId) {
    final idx = _playerIndex(playerId);
    if (idx < 0) return false;
    return ShopGenerator.normalBlessingCount(_state.players[idx]) <
        config.maxNormalBlessings;
  }

  /// Helper to look up blessing metadata.
  static BlessingDef blessingDef(BlessingId id) => BlessingCatalog.byId(id);
}
