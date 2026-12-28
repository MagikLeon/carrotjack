import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../multiplayer/client/local_server_config.dart';
import '../multiplayer/models/room_models.dart';
import 'local_json_store.dart';

/// Persisted preferred tab on `MultiplayerEntryScreen`.
enum MultiplayerEntryTab { lan, cloud }

/// Locally persisted lightweight player identity & multiplayer host defaults
/// (zero login / zero database).
class PlayerProfile {
  const PlayerProfile({
    required this.deviceToken,
    required this.nickname,
    this.cloudServerUrl = '',
    this.hasBuiltInCloudServer = false,
    this.preferredMultiplayerTab = MultiplayerEntryTab.lan,
    this.lastHostRoomConfig = const RoomConfig(),
  });

  final String deviceToken;
  final String nickname;

  /// User's explicitly entered custom cloud server URL (`''` = use built-in
  /// default silently when [hasBuiltInCloudServer] is true).
  final String cloudServerUrl;

  /// Runtime-only flag indicating a private built-in cloud server URL is
  /// bundled (never displayed in the UI or persisted to disk).
  final bool hasBuiltInCloudServer;

  /// Last selected tab in `MultiplayerEntryScreen` (LAN vs Cloud).
  final MultiplayerEntryTab preferredMultiplayerTab;

  /// Last room rules modified while acting as room host (applied by default
  /// when creating future LAN or Cloud rooms).
  final RoomConfig lastHostRoomConfig;

  PlayerProfile copyWith({
    String? deviceToken,
    String? nickname,
    String? cloudServerUrl,
    bool? hasBuiltInCloudServer,
    MultiplayerEntryTab? preferredMultiplayerTab,
    RoomConfig? lastHostRoomConfig,
  }) {
    return PlayerProfile(
      deviceToken: deviceToken ?? this.deviceToken,
      nickname: nickname ?? this.nickname,
      cloudServerUrl: cloudServerUrl ?? this.cloudServerUrl,
      hasBuiltInCloudServer:
          hasBuiltInCloudServer ?? this.hasBuiltInCloudServer,
      preferredMultiplayerTab:
          preferredMultiplayerTab ?? this.preferredMultiplayerTab,
      lastHostRoomConfig: lastHostRoomConfig ?? this.lastHostRoomConfig,
    );
  }

  Map<String, dynamic> toJson() => {
    'deviceToken': deviceToken,
    'nickname': nickname,
    'cloudServerUrl': cloudServerUrl,
    'preferredMultiplayerTab': preferredMultiplayerTab.name,
    'lastHostRoomConfig': lastHostRoomConfig.toJson(),
  };

  static PlayerProfile? tryFromJson(Map<String, dynamic> m) {
    final token = m['deviceToken'] as String?;
    final nick = m['nickname'] as String?;
    if (token == null || token.isEmpty || nick == null || nick.isEmpty) {
      return null;
    }
    final tabName = m['preferredMultiplayerTab'] as String?;
    final rawRoomConfig = m['lastHostRoomConfig'];
    return PlayerProfile(
      deviceToken: token,
      nickname: nick,
      cloudServerUrl: (m['cloudServerUrl'] as String?) ?? '',
      preferredMultiplayerTab: MultiplayerEntryTab.values.firstWhere(
        (t) => t.name == tabName,
        orElse: () => MultiplayerEntryTab.lan,
      ),
      lastHostRoomConfig: rawRoomConfig is Map
          ? RoomConfig.fromJson(Map<String, dynamic>.from(rawRoomConfig))
          : const RoomConfig(),
    );
  }
}

class PlayerProfileNotifier extends Notifier<PlayerProfile> {
  static const String fileName = 'carrotjack_profile.json';
  bool _loaded = false;
  bool _dirty = false;
  String _builtInCloudServerUrl = '';

  /// Private built-in cloud endpoint (used silently when the input is blank).
  String get builtInCloudServerUrl => _builtInCloudServerUrl;

  @override
  PlayerProfile build() {
    final initial = PlayerProfile(
      deviceToken: _generateToken(),
      nickname: '管理员',
    );
    if (!_loaded) {
      _loaded = true;
      unawaited(_loadFromDisk());
    }
    return initial;
  }

  static String _generateToken() {
    final rng = Random.secure();
    final buf = StringBuffer('cj_');
    for (int i = 0; i < 16; i++) {
      buf.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  Future<void> _loadFromDisk() async {
    if (!DiskLocalJsonStore.isTestBinding) {
      _builtInCloudServerUrl =
          await LocalServerConfig.loadDefaultCloudServerUrl();
    }
    final hasBuiltIn = _builtInCloudServerUrl.isNotEmpty;

    final store = ref.read(localJsonStoreProvider);
    final decoded = await store.read(fileName);
    if (!ref.mounted) return;

    if (decoded != null) {
      final parsed = PlayerProfile.tryFromJson(decoded);
      if (parsed != null && !_dirty) {
        // Never surface the hidden built-in endpoint back into the input box.
        final customUrl =
            hasBuiltIn && parsed.cloudServerUrl == _builtInCloudServerUrl
            ? ''
            : parsed.cloudServerUrl;
        state = parsed.copyWith(
          cloudServerUrl: customUrl,
          hasBuiltInCloudServer: hasBuiltIn,
        );
        return;
      }
    } else if (!_dirty) {
      await _saveToDisk(state);
      if (!ref.mounted) return;
    }

    if (hasBuiltIn && !state.hasBuiltInCloudServer) {
      state = state.copyWith(hasBuiltInCloudServer: true);
    }
  }

  Future<void> _saveToDisk(PlayerProfile profile) async {
    final persisted =
        _builtInCloudServerUrl.isNotEmpty &&
            profile.cloudServerUrl == _builtInCloudServerUrl
        ? profile.copyWith(cloudServerUrl: '')
        : profile;
    await ref.read(localJsonStoreProvider).write(fileName, persisted.toJson());
  }

  Future<void> _update(PlayerProfile next) async {
    _dirty = true;
    state = next;
    await _saveToDisk(next);
  }

  Future<void> setNickname(String nickname) async {
    final clean = nickname.trim();
    if (clean.isEmpty) return;
    await _update(state.copyWith(nickname: clean));
  }

  Future<void> setCloudServerUrl(String url) async {
    final clean = url.trim();
    final stored =
        _builtInCloudServerUrl.isNotEmpty && clean == _builtInCloudServerUrl
        ? ''
        : clean;
    await _update(state.copyWith(cloudServerUrl: stored));
  }

  Future<void> setPreferredMultiplayerTab(MultiplayerEntryTab tab) async {
    if (state.preferredMultiplayerTab == tab) return;
    await _update(state.copyWith(preferredMultiplayerTab: tab));
  }

  Future<void> setLastHostRoomConfig(RoomConfig config) async {
    await _update(state.copyWith(lastHostRoomConfig: config));
  }
}

final playerProfileProvider =
    NotifierProvider<PlayerProfileNotifier, PlayerProfile>(
      PlayerProfileNotifier.new,
    );
