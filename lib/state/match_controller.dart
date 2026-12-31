import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_service.dart';
import '../engine/config/game_balance_config.dart';
import '../engine/game_actions.dart';
import '../engine/game_engine.dart';
import '../engine/models/blessing_model.dart';
import '../engine/models/card_model.dart';
import '../engine/models/game_state.dart';
import '../engine/models/player_model.dart';
import '../engine/models/trigger_event.dart';
import 'animation_timings.dart';
import 'local_json_store.dart';
import 'local_match_driver.dart';
import 'match_driver.dart';
import 'match_view_state.dart';
import 'remote_match_driver.dart';

class AppSettings {
  const AppSettings({
    this.matchRules = MatchRulesConfig.singlePlayerDefault,
    this.hapticsEnabled = true,
    this.sfxEnabled = true,
    this.fastAi = false,
    this.showDialHpBadge = false,
  });

  /// Shared match-level rules used for single-player matches.
  final MatchRulesConfig matchRules;

  /// Device-local preferences (never synced over multiplayer rooms).
  final bool hapticsEnabled;
  final bool sfxEnabled;
  final bool fastAi;
  final bool showDialHpBadge;

  AiDifficulty get aiDifficulty => matchRules.aiDifficulty;
  AnimationSpeed get animationSpeed => matchRules.animationSpeed;
  ArchetypeBoostPreset get archetypeBoostPreset =>
      matchRules.archetypeBoostPreset;
  CardPoolMode get cardPoolMode => matchRules.cardPoolMode;
  MatchFormat get matchFormat => matchRules.matchFormat;
  bool get enableRoundModifiers => matchRules.enableRoundModifiers;

  AppSettings copyWith({
    MatchRulesConfig? matchRules,
    bool? hapticsEnabled,
    bool? sfxEnabled,
    bool? fastAi,
    bool? showDialHpBadge,
  }) {
    return AppSettings(
      matchRules: matchRules ?? this.matchRules,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      sfxEnabled: sfxEnabled ?? this.sfxEnabled,
      fastAi: fastAi ?? this.fastAi,
      showDialHpBadge: showDialHpBadge ?? this.showDialHpBadge,
    );
  }

  Map<String, dynamic> toJson() => {
    'matchRules': matchRules.toJson(),
    'hapticsEnabled': hapticsEnabled,
    'sfxEnabled': sfxEnabled,
    'fastAi': fastAi,
    'showDialHpBadge': showDialHpBadge,
  };

  static AppSettings fromJson(Map<String, dynamic> m) {
    final rawRules = m['matchRules'];
    final parsedRules = rawRules is Map
        ? MatchRulesConfig.fromJson(Map<String, dynamic>.from(rawRules))
              .copyWith(timerPreset: TurnTimerPreset.unlimited)
        : MatchRulesConfig.singlePlayerDefault;
    return AppSettings(
      matchRules: parsedRules,
      hapticsEnabled: (m['hapticsEnabled'] as bool?) ?? true,
      sfxEnabled: (m['sfxEnabled'] as bool?) ?? true,
      fastAi: (m['fastAi'] as bool?) ?? false,
      showDialHpBadge: (m['showDialHpBadge'] as bool?) ?? false,
    );
  }
}

class AppSettingsNotifier extends Notifier<AppSettings> {
  static const String fileName = 'carrotjack_settings.json';
  bool _loaded = false;
  bool _dirty = false;

  @override
  AppSettings build() {
    if (!_loaded) {
      _loaded = true;
      unawaited(_loadFromDisk());
    }
    return const AppSettings();
  }

  Future<void> _loadFromDisk() async {
    final decoded = await ref.read(localJsonStoreProvider).read(fileName);
    if (!ref.mounted || _dirty || decoded == null) return;
    state = AppSettings.fromJson(decoded);
  }

  void _update(AppSettings next) {
    _dirty = true;
    state = next;
    unawaited(ref.read(localJsonStoreProvider).write(fileName, next.toJson()));
  }

  void updateMatchRules(MatchRulesConfig rules) {
    _update(state.copyWith(matchRules: rules));
  }

  void setDifficulty(AiDifficulty difficulty) {
    _update(
      state.copyWith(
        matchRules: state.matchRules.copyWith(aiDifficulty: difficulty),
      ),
    );
  }

  void setHaptics(bool enabled) {
    _update(state.copyWith(hapticsEnabled: enabled));
  }

  void setSfx(bool enabled) {
    _update(state.copyWith(sfxEnabled: enabled));
  }

  void setFastAi(bool enabled) {
    _update(state.copyWith(fastAi: enabled));
  }

  void setAnimationSpeed(AnimationSpeed speed) {
    _update(
      state.copyWith(
        matchRules: state.matchRules.copyWith(animationSpeed: speed),
      ),
    );
  }

  void setArchetypeBoostPreset(ArchetypeBoostPreset preset) {
    _update(
      state.copyWith(
        matchRules: state.matchRules.copyWith(archetypeBoostPreset: preset),
      ),
    );
  }

  void setCardPoolMode(CardPoolMode mode) {
    final poolChanged = mode != state.cardPoolMode;
    _update(
      state.copyWith(
        matchRules: state.matchRules.copyWith(
          cardPoolMode: mode,
          enableRoundModifiers: poolChanged
              ? mode == CardPoolMode.reverie
              : state.enableRoundModifiers,
        ),
      ),
    );
  }

  void setEnableRoundModifiers(bool enabled) {
    _update(
      state.copyWith(
        matchRules: state.matchRules.copyWith(enableRoundModifiers: enabled),
      ),
    );
  }

  void setMatchFormat(MatchFormat format) {
    _update(
      state.copyWith(
        matchRules: state.matchRules.copyWith(matchFormat: format),
      ),
    );
  }

  void setShowDialHpBadge(bool enabled) {
    _update(state.copyWith(showDialHpBadge: enabled));
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);

class MatchUiMetaNotifier extends Notifier<MatchUiMeta> {
  @override
  MatchUiMeta build() => const MatchUiMeta();

  void update(MatchUiMeta meta) {
    state = meta;
  }

  void reset() {
    state = const MatchUiMeta();
  }
}

final matchUiMetaProvider = NotifierProvider<MatchUiMetaNotifier, MatchUiMeta>(
  MatchUiMetaNotifier.new,
);

/// Unified perspective-aware view state for in-match UI.
/// Works seamlessly with both live matches and widget tests overriding
/// [matchControllerProvider] alone.
final matchViewStateProvider = Provider<MatchViewState?>((ref) {
  final gameState = ref.watch(matchControllerProvider);
  if (gameState == null) return null;

  final meta = ref.watch(matchUiMetaProvider);
  final localPlayer = meta.localPlayerId != null
      ? gameState.playerByIdOrFallback(meta.localPlayerId!)
      : gameState.humanPlayer;

  return MatchViewState(
    gameState: gameState,
    localPlayerId: localPlayer.id,
    localSeatIndex: localPlayer.seatIndex,
    phaseDeadline: meta.phaseDeadline,
    seatPresence: meta.seatPresence,
    rematchLabel: meta.rematchLabel,
    quitWarningText: meta.quitWarningText,
    hostRulesOverride: meta.hostRulesOverride,
    sessionNonce: meta.sessionNonce,
  );
});

/// Riverpod facade for active matches (single-player offline or multiplayer).
/// Delegates session execution and sequential [TriggerEvent] playback to the
/// active [MatchSessionDriver] ([LocalMatchDriver] or [RemoteMatchDriver]),
/// while owning player-facing action APIs, audio/haptics feedback, and state.
class MatchController extends Notifier<GameState?> {
  MatchSessionDriver? _driver;
  int _sessionNonce = 0;
  late final MatchDriverHost _host = _MatchControllerHost(this);

  String get localPlayerId => _driver?.localPlayerId ?? 'human';
  bool get hasRemoteSession => _driver?.isRemote ?? false;

  @override
  GameState? build() {
    ref.onDispose(() {
      _driver?.dispose();
      _driver = null;
    });
    return null;
  }

  void startNewMatch({
    AiDifficulty? difficulty,
    List<SeatSetup>? seats,
    String? localPlayerId,
  }) {
    _driver?.dispose();

    final settings = ref.read(appSettingsProvider);
    final diff = difficulty ?? settings.aiDifficulty;

    final engine = GameEngine(
      config: settings.matchRules.toGameBalanceConfig(),
      aiDifficulty: diff,
      seats: seats,
    );
    final nextNonce = ++_sessionNonce;
    final driver = LocalMatchDriver(
      host: _host,
      engine: engine,
      localPlayerId: localPlayerId ?? engine.state.humanPlayer.id,
      sessionNonce: nextNonce,
    );
    _driver = driver;
    driver.start();
    _hapticLight();
    _playSfx(GameSfx.uiClick);
  }

  /// Attaches a server-authoritative remote session (LAN or Cloud) so the exact
  /// same `MatchScreen` and event playback queue drive multiplayer matches.
  void attachRemoteSession({
    required String localPlayerId,
    required void Function(GameAction action) onDispatchAction,
    required VoidCallback onRematch,
    required VoidCallback onLeave,
    String rematchLabel = '返回房间',
    MatchRulesConfig hostRules = const MatchRulesConfig(),
  }) {
    _driver?.dispose();
    final nextNonce = ++_sessionNonce;
    final driver = RemoteMatchDriver(
      host: _host,
      localPlayerId: localPlayerId,
      onDispatchAction: onDispatchAction,
      onRematch: onRematch,
      onLeave: onLeave,
      rematchLabel: rematchLabel,
      hostRules: hostRules,
      sessionNonce: nextNonce,
    );
    _driver = driver;
    driver.start();
  }

  /// Applies an authoritative snapshot + event batch pushed by the server.
  void applyRemoteMatchUpdate({
    required int seq,
    required GameState authoritativeState,
    required List<TriggerEvent> events,
    required Map<String, SeatPresence> seatPresence,
    DateTime? phaseDeadline,
    String? rematchLabel,
    MatchRulesConfig? hostRules,
  }) {
    final driver = _driver;
    if (driver is! RemoteMatchDriver) return;
    driver.applyMatchUpdate(
      seq: seq,
      authoritativeState: authoritativeState,
      events: events,
      seatPresence: seatPresence,
      phaseDeadline: phaseDeadline,
      rematchLabel: rematchLabel,
      hostRules: hostRules,
    );
  }

  /// Detaches a remote session cleanly (e.g. when returning to lobby for a rematch).
  void detachRemoteSession({bool invokeLeaveCallback = false}) {
    final driver = _driver;
    _driver = null;
    if (driver is RemoteMatchDriver) {
      driver.detach(invokeLeaveCallback: invokeLeaveCallback);
      return;
    }
    driver?.dispose();
    ref.read(matchUiMetaProvider.notifier).reset();
    state = null;
  }

  void playAgainOrRematch() {
    final driver = _driver;
    if (driver == null) {
      startNewMatch();
      return;
    }
    driver.requestRematch();
  }

  void quitMatch() {
    final driver = _driver;
    _driver = null;
    if (driver == null) {
      ref.read(matchUiMetaProvider.notifier).reset();
      state = null;
      return;
    }
    driver.quit();
  }

  void draw() {
    _hapticMedium();
    _playSfx(GameSfx.uiClick);
    _dispatchHuman(DrawCardAction(playerId: localPlayerId));
  }

  void stand() {
    _hapticHeavy();
    _playSfx(GameSfx.standLock);
    _dispatchHuman(StandAction(playerId: localPlayerId));
  }

  void resolveRetrospect({required bool discard}) {
    _hapticLight();
    _playSfx(GameSfx.uiClick);
    _dispatchHuman(
      ResolveRetrospectAction(playerId: localPlayerId, discard: discard),
    );
  }

  void resolveEnlistment(String cardId) {
    _hapticLight();
    _playSfx(GameSfx.cardFlip);
    _dispatchHuman(
      ResolveEnlistmentAction(playerId: localPlayerId, chosenCardId: cardId),
    );
  }

  void resolveBlessingSuit(CardSuit suit) {
    _hapticLight();
    _playSfx(GameSfx.blessingTrigger);
    _dispatchHuman(
      ResolveBlessingSuitAction(playerId: localPlayerId, suit: suit),
    );
  }

  void resolvePackCard(String? cardId) {
    _hapticLight();
    _playSfx(cardId == null ? GameSfx.uiClick : GameSfx.cardFlip);
    _dispatchHuman(
      ResolvePackCardAction(playerId: localPlayerId, chosenCardId: cardId),
    );
  }

  void resolveChange({
    String? targetCardId,
    String? optionId,
    bool skip = false,
  }) {
    _hapticMedium();
    _playSfx(skip ? GameSfx.uiClick : GameSfx.blessingTrigger);
    _dispatchHuman(
      ResolveChangeAction(
        playerId: localPlayerId,
        targetCardId: targetCardId,
        optionId: optionId,
        skip: skip,
      ),
    );
  }

  void buyShopSlot(int slotIndex) {
    _hapticMedium();
    _playSfx(GameSfx.shopBuy);
    _dispatchHuman(
      ShopBuySlotAction(playerId: localPlayerId, slotIndex: slotIndex),
    );
  }

  void toggleShopSlotLock(int slotIndex) {
    _hapticLight();
    _playSfx(GameSfx.lockToggle);
    _dispatchHuman(
      ShopToggleLockAction(playerId: localPlayerId, slotIndex: slotIndex),
    );
  }

  void refreshShop() {
    _hapticLight();
    _playSfx(GameSfx.shopRefresh);
    _dispatchHuman(ShopRefreshAction(playerId: localPlayerId));
  }

  void shopReady() {
    _hapticMedium();
    _playSfx(GameSfx.uiClick);
    _dispatchHuman(ShopReadyAction(playerId: localPlayerId));
  }

  void proceedFromSettlement() {
    _hapticLight();
    _dispatchHuman(ProceedFromSettlementAction(playerId: localPlayerId));
  }

  void skipRoundStartBanner() {
    _driver?.skipRoundStartBanner();
  }

  void _dispatchHuman(GameAction action) {
    _driver?.dispatchAction(action);
  }

  void _playEventAudioAndHaptics(
    TriggerEvent ev, {
    required String localPlayerId,
    bool playCardDrawSfx = true,
  }) {
    final isSelfEvent = ev.playerId == localPlayerId;
    if (MatchAnimationTimings.isUltimateEvent(ev)) {
      final isHeavyUltimate =
          ev.blessingId == BlessingId.sanWeiMoWang ||
          ev.blessingId == BlessingId.moWeiZhiJin;
      if (isHeavyUltimate) {
        if (isSelfEvent) {
          _hapticBust();
        } else {
          _hapticMedium();
        }
      } else {
        if (isSelfEvent) {
          _hapticHeavy();
        } else {
          _hapticLight();
        }
      }
      final sfx =
          GameSfx.forUltimateBlessing(ev.blessingId) ?? GameSfx.blessingTrigger;
      _playSfx(sfx, volumeScale: isSelfEvent ? 1.0 : 0.82);
    } else if (MatchAnimationTimings.isBlindSeatRevealEvent(ev)) {
      _hapticLight();
      _playSfx(GameSfx.cardFlip, volumeScale: isSelfEvent ? 0.95 : 0.78);
    } else if (MatchAnimationTimings.isEmberTransferEvent(ev)) {
      _hapticLight();
      _playSfx(GameSfx.cardFlip, volumeScale: isSelfEvent ? 0.85 : 0.65);
    } else if (ev.timing == TriggerTiming.bust) {
      if (isSelfEvent) _hapticBust();
      _playSfx(GameSfx.bustAlarm, volumeScale: isSelfEvent ? 1.0 : 0.65);
    } else if (ev.discardedCard != null) {
      _hapticLight();
      _playSfx(GameSfx.cardFlip, volumeScale: isSelfEvent ? 0.95 : 0.68);
    } else if (ev.subjectCardId != null) {
      _hapticLight();
      _playSfx(GameSfx.cardFlip, volumeScale: isSelfEvent ? 1.0 : 0.72);
    } else if (ev.timing == TriggerTiming.cardDraw) {
      if (playCardDrawSfx) {
        _hapticLight();
        _playSfx(GameSfx.cardDeal, volumeScale: isSelfEvent ? 0.85 : 0.65);
      }
    } else {
      _hapticLight();
      _playSfx(GameSfx.blessingTrigger, volumeScale: isSelfEvent ? 0.92 : 0.62);
    }
  }

  void _playEventApplyAudioAndHaptics(
    TriggerEvent ev, {
    required String localPlayerId,
  }) {
    if (MatchAnimationTimings.isEmberTransferEvent(ev) &&
        ev.emberCoolingToPlayerId != null) {
      final isSelfTarget = ev.emberCoolingToPlayerId == localPlayerId;
      _hapticLight();
      _playSfx(
        GameSfx.blessingTrigger,
        volumeScale: isSelfTarget ? 0.68 : 0.45,
      );
      return;
    }
    if (!MatchAnimationTimings.isUltimateEvent(ev)) return;
    final isSelfEvent = ev.playerId == localPlayerId;
    _hapticLight();
    _playSfx(GameSfx.blessingTrigger, volumeScale: isSelfEvent ? 0.72 : 0.48);
  }

  void _playSfx(GameSfx sfx, {double volumeScale = 1.0}) {
    final enabled = ref.read(appSettingsProvider).sfxEnabled;
    if (!enabled) return;
    unawaited(
      SoundService.instance.play(sfx, enabled: true, volumeScale: volumeScale),
    );
  }

  void _hapticLight() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
  }

  void _hapticMedium() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
  }

  void _hapticHeavy() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
  }

  void _hapticBust() {
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.heavyImpact();
    }
  }

  GameState? _readHostState() => state;

  void _writeHostState(GameState? nextState) {
    state = nextState;
  }

  MatchUiMeta _readHostUiMeta() => ref.read(matchUiMetaProvider);

  void _writeHostUiMeta(MatchUiMeta meta) {
    ref.read(matchUiMetaProvider.notifier).update(meta);
  }

  void _resetHostUiMeta() {
    ref.read(matchUiMetaProvider.notifier).reset();
  }

  AnimationSpeed _readLocalAnimationSpeed() =>
      ref.read(appSettingsProvider).animationSpeed;

  bool _readFastAi() => ref.read(appSettingsProvider).fastAi;
}

class _MatchControllerHost implements MatchDriverHost {
  _MatchControllerHost(this._controller);

  final MatchController _controller;

  @override
  GameState? get currentState => _controller._readHostState();

  @override
  void emitState(GameState? state) {
    _controller._writeHostState(state);
  }

  @override
  MatchUiMeta get uiMeta => _controller._readHostUiMeta();

  @override
  void updateUiMeta(MatchUiMeta meta) {
    _controller._writeHostUiMeta(meta);
  }

  @override
  void resetUiMeta() {
    _controller._resetHostUiMeta();
  }

  @override
  AnimationSpeed get localAnimationSpeed =>
      _controller._readLocalAnimationSpeed();

  @override
  bool get fastAi => _controller._readFastAi();

  @override
  void playEventFeedback(
    TriggerEvent event, {
    required String localPlayerId,
    bool playCardDrawSfx = true,
  }) {
    _controller._playEventAudioAndHaptics(
      event,
      localPlayerId: localPlayerId,
      playCardDrawSfx: playCardDrawSfx,
    );
  }

  @override
  void playEventApplyFeedback(
    TriggerEvent event, {
    required String localPlayerId,
  }) {
    _controller._playEventApplyAudioAndHaptics(
      event,
      localPlayerId: localPlayerId,
    );
  }

  @override
  void playDealFeedback() {
    _controller._hapticLight();
    _controller._playSfx(GameSfx.cardDeal, volumeScale: 0.72);
  }

  @override
  void playUiClickFeedback() {
    _controller._hapticLight();
    _controller._playSfx(GameSfx.uiClick);
  }

  @override
  void restartLocalMatch() {
    _controller.startNewMatch();
  }
}

final matchControllerProvider = NotifierProvider<MatchController, GameState?>(
  MatchController.new,
);
