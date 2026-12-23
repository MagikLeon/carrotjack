import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../multiplayer/client/local_server_config.dart';

/// Locally persisted lightweight player identity (zero login / zero database).
class PlayerProfile {
  const PlayerProfile({
    required this.deviceToken,
    required this.nickname,
    this.cloudServerUrl = '',
    this.hasBuiltInCloudServer = false,
  });

  final String deviceToken;
  final String nickname;

  /// User's explicitly entered custom cloud server URL (`''` = use built-in
  /// default silently when [hasBuiltInCloudServer] is true).
  final String cloudServerUrl;

  /// Runtime-only flag indicating a private built-in cloud server URL is
  /// bundled (never displayed in the UI or persisted to disk).
  final bool hasBuiltInCloudServer;

  PlayerProfile copyWith({
    String? deviceToken,
    String? nickname,
    String? cloudServerUrl,
    bool? hasBuiltInCloudServer,
  }) {
    return PlayerProfile(
      deviceToken: deviceToken ?? this.deviceToken,
      nickname: nickname ?? this.nickname,
      cloudServerUrl: cloudServerUrl ?? this.cloudServerUrl,
      hasBuiltInCloudServer:
          hasBuiltInCloudServer ?? this.hasBuiltInCloudServer,
    );
  }

  Map<String, dynamic> toJson() => {
    'deviceToken': deviceToken,
    'nickname': nickname,
    'cloudServerUrl': cloudServerUrl,
  };

  static PlayerProfile? tryFromJson(Map<String, dynamic> m) {
    final token = m['deviceToken'] as String?;
    final nick = m['nickname'] as String?;
    if (token == null || token.isEmpty || nick == null || nick.isEmpty) {
      return null;
    }
    return PlayerProfile(
      deviceToken: token,
      nickname: nick,
      cloudServerUrl: (m['cloudServerUrl'] as String?) ?? '',
    );
  }
}

class PlayerProfileNotifier extends Notifier<PlayerProfile> {
  static const String _fileName = 'wushu_brawl_profile.json';
  bool _loaded = false;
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

  static bool get _isTestBinding {
    if (kIsWeb) return false;
    final bindingType = WidgetsBinding.instance.runtimeType.toString();
    return bindingType.contains('TestWidgetsFlutterBinding') ||
        bindingType.contains('AutomatedTest');
  }

  static String _generateToken() {
    final rng = Random.secure();
    final buf = StringBuffer('wb_');
    for (int i = 0; i < 16; i++) {
      buf.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  Future<File?> _profileFile() async {
    if (kIsWeb || _isTestBinding) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadFromDisk() async {
    if (_isTestBinding) return;

    _builtInCloudServerUrl =
        await LocalServerConfig.loadDefaultCloudServerUrl();
    final hasBuiltIn = _builtInCloudServerUrl.isNotEmpty;

    final file = await _profileFile();
    if (file == null) {
      if (hasBuiltIn) {
        state = state.copyWith(hasBuiltInCloudServer: true);
      }
      return;
    }
    try {
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = PlayerProfile.tryFromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (parsed != null) {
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
        }
      }
      await _saveToDisk(state);
      if (hasBuiltIn) {
        state = state.copyWith(hasBuiltInCloudServer: true);
      }
    } catch (_) {
      // Keep in-memory generated profile if local storage is unavailable.
      if (hasBuiltIn) {
        state = state.copyWith(hasBuiltInCloudServer: true);
      }
    }
  }

  Future<void> _saveToDisk(PlayerProfile profile) async {
    final file = await _profileFile();
    if (file == null) return;
    try {
      final persisted =
          _builtInCloudServerUrl.isNotEmpty &&
              profile.cloudServerUrl == _builtInCloudServerUrl
          ? profile.copyWith(cloudServerUrl: '')
          : profile;
      await file.writeAsString(jsonEncode(persisted.toJson()));
    } catch (_) {}
  }

  Future<void> setNickname(String nickname) async {
    final clean = nickname.trim();
    if (clean.isEmpty) return;
    final next = state.copyWith(nickname: clean);
    state = next;
    await _saveToDisk(next);
  }

  Future<void> setCloudServerUrl(String url) async {
    final clean = url.trim();
    final stored =
        _builtInCloudServerUrl.isNotEmpty && clean == _builtInCloudServerUrl
        ? ''
        : clean;
    final next = state.copyWith(cloudServerUrl: stored);
    state = next;
    await _saveToDisk(next);
  }
}

final playerProfileProvider =
    NotifierProvider<PlayerProfileNotifier, PlayerProfile>(
      PlayerProfileNotifier.new,
    );
