import 'dart:convert';

import 'package:flutter/services.dart';

/// Loads optional local-only multiplayer client defaults bundled from
/// `assets/config/multiplayer.local.json` (gitignored).
///
/// Priority:
/// 1. Compile-time `--dart-define=CLOUD_SERVER_URL=...` (useful for CI/release)
/// 2. Optional local asset `assets/config/multiplayer.local.json`
/// 3. Empty string (user enters server URL manually)
abstract final class LocalServerConfig {
  static const String localAssetPath = 'assets/config/multiplayer.local.json';

  static const String _dartDefineCloudServerUrl = String.fromEnvironment(
    'CLOUD_SERVER_URL',
  );

  static String? _cachedDefaultUrl;

  /// Loads the built-in default cloud server URL, returning `''` if unconfigured.
  static Future<String> loadDefaultCloudServerUrl({
    AssetBundle? bundle,
  }) async {
    if (bundle == null && _cachedDefaultUrl != null) {
      return _cachedDefaultUrl!;
    }

    final fromDefine = _dartDefineCloudServerUrl.trim();
    if (fromDefine.isNotEmpty) {
      if (bundle == null) _cachedDefaultUrl = fromDefine;
      return fromDefine;
    }

    String resolved = '';
    try {
      final raw = await (bundle ?? rootBundle).loadString(localAssetPath);
      resolved = parseDefaultCloudServerUrl(raw);
    } catch (_) {
      // Missing or malformed local config is expected on fresh clones.
      resolved = '';
    }

    if (bundle == null) _cachedDefaultUrl = resolved;
    return resolved;
  }

  /// Extracts `defaultCloudServerUrl` from JSON content safely.
  static String parseDefaultCloudServerUrl(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        final raw = decoded['defaultCloudServerUrl'];
        if (raw is String) {
          return raw.trim();
        }
      }
    } catch (_) {}
    return '';
  }
}
