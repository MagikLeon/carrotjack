import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Locally persisted lightweight player identity (zero login / zero database).
class PlayerProfile {
  const PlayerProfile({
    required this.deviceToken,
    required this.nickname,
    this.cloudServerUrl = '',
  });

  final String deviceToken;
  final String nickname;
  final String cloudServerUrl;

  PlayerProfile copyWith({
    String? deviceToken,
    String? nickname,
    String? cloudServerUrl,
  }) {
    return PlayerProfile(
      deviceToken: deviceToken ?? this.deviceToken,
      nickname: nickname ?? this.nickname,
      cloudServerUrl: cloudServerUrl ?? this.cloudServerUrl,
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
    final file = await _profileFile();
    if (file == null) return;
    try {
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = PlayerProfile.tryFromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (parsed != null) {
            state = parsed;
            return;
          }
        }
      }
      await _saveToDisk(state);
    } catch (_) {
      // Keep in-memory generated profile if local storage is unavailable.
    }
  }

  Future<void> _saveToDisk(PlayerProfile profile) async {
    final file = await _profileFile();
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(profile.toJson()));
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
    final next = state.copyWith(cloudServerUrl: url.trim());
    state = next;
    await _saveToDisk(next);
  }
}

final playerProfileProvider =
    NotifierProvider<PlayerProfileNotifier, PlayerProfile>(
      PlayerProfileNotifier.new,
    );
