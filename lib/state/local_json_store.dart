import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Minimal key-file JSON persistence abstraction shared by local state
/// notifiers (`PlayerProfileNotifier`, `AppSettingsNotifier`).
///
/// Overridable via [localJsonStoreProvider] in tests with an in-memory store.
abstract interface class LocalJsonStore {
  Future<Map<String, dynamic>?> read(String fileName);
  Future<void> write(String fileName, Map<String, dynamic> data);
}

class DiskLocalJsonStore implements LocalJsonStore {
  const DiskLocalJsonStore();

  /// True under Flutter's test bindings so widget tests never read/write real
  /// application-support files on the developer machine.
  static bool get isTestBinding {
    if (kIsWeb) return false;
    try {
      final bindingType = WidgetsBinding.instance.runtimeType.toString();
      return bindingType.contains('TestWidgetsFlutterBinding') ||
          bindingType.contains('AutomatedTest');
    } catch (_) {
      return false;
    }
  }

  Future<File?> _resolveFile(String fileName) async {
    if (kIsWeb || isTestBinding) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}${Platform.pathSeparator}$fileName');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, dynamic>?> read(String fileName) async {
    final file = await _resolveFile(fileName);
    if (file == null) return null;
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String fileName, Map<String, dynamic> data) async {
    final file = await _resolveFile(fileName);
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(data));
    } catch (_) {}
  }
}

final localJsonStoreProvider = Provider<LocalJsonStore>(
  (ref) => const DiskLocalJsonStore(),
);
