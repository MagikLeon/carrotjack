import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../engine/models/blessing_model.dart';

/// Semantic sound cues backed by crisp offline procedural WAV assets (~70 KB total).
enum GameSfx {
  uiClick('audio/ui_click.wav', 0.38),
  cardDeal('audio/card_deal.wav', 0.56),
  cardFlip('audio/card_flip.wav', 0.52),
  standLock('audio/stand_lock.wav', 0.62),
  lockToggle('audio/lock_toggle.wav', 0.50),
  shopBuy('audio/shop_buy.wav', 0.64),
  shopRefresh('audio/shop_refresh.wav', 0.56),
  blessingTrigger('audio/blessing_trigger.wav', 0.58),
  bustAlarm('audio/bust_alarm.wav', 0.72),
  ultimateCrown('audio/ultimate_crown.wav', 0.78),
  ultimateLiberation('audio/ultimate_liberation.wav', 0.76),
  ultimateGoldCap('audio/ultimate_gold_cap.wav', 0.78),
  ultimateMonochrome('audio/ultimate_monochrome.wav', 0.72),
  ultimateBreaker('audio/ultimate_breaker.wav', 0.76);

  const GameSfx(this.assetPath, this.defaultVolume);
  final String assetPath;
  final double defaultVolume;

  /// Resolves the dedicated offline WAV cue for a signature ultimate blessing.
  static GameSfx? forUltimateBlessing(BlessingId? blessingId) {
    return switch (blessingId) {
      BlessingId.sanWeiMoWang => GameSfx.ultimateCrown,
      BlessingId.qiDeJieFang => GameSfx.ultimateLiberation,
      BlessingId.moWeiZhiJin => GameSfx.ultimateGoldCap,
      BlessingId.jiQun || BlessingId.tongHua => GameSfx.ultimateMonochrome,
      BlessingId.baoJun ||
      BlessingId.qiDeWanGe ||
      BlessingId.mingJie =>
        GameSfx.ultimateBreaker,
      _ => null,
    };
  }
}

/// Lightweight round-robin low-latency SFX player.
/// Gracefully no-ops inside headless tests or unsupported platforms.
class SoundService {
  SoundService._();

  static final SoundService instance = SoundService._();

  static const int _poolSize = 4;
  final List<AudioPlayer> _pool = [];
  int _nextIdx = 0;
  bool _unavailable = false;

  void _ensurePool() {
    if (_pool.isNotEmpty || _unavailable) return;
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        for (int i = 0; i < _poolSize; i++) {
          final player = AudioPlayer(playerId: 'carrotjack_sfx_$i');
          player.setReleaseMode(ReleaseMode.stop);
          player.setPlayerMode(PlayerMode.lowLatency);
          _pool.add(player);
        }
      } catch (_) {
        _unavailable = true;
      }
    } else {
      _unavailable = true;
    }
  }

  /// Plays [sfx] immediately when [enabled] is true. Never throws.
  Future<void> play(
    GameSfx sfx, {
    required bool enabled,
    double volumeScale = 1.0,
  }) async {
    if (!enabled || _unavailable || _isRunningInTest()) return;

    _ensurePool();
    if (_pool.isEmpty) return;

    final player = _pool[_nextIdx];
    _nextIdx = (_nextIdx + 1) % _pool.length;
    final volume = (sfx.defaultVolume * volumeScale).clamp(0.0, 1.0);

    try {
      await player.stop();
      await player.setVolume(volume);
      await player.play(AssetSource(sfx.assetPath));
    } catch (_) {
      // Silently ignore transient audio focus or missing plugin errors.
    }
  }

  bool _isRunningInTest() {
    try {
      final name = WidgetsBinding.instance.runtimeType.toString();
      return name.contains('TestWidgetsFlutterBinding') ||
          name.contains('AutomatedTest');
    } catch (_) {
      return false;
    }
  }
}
