/// Application version and public repository metadata.
///
/// Keep [version] and [buildNumber] in sync with `pubspec.yaml` (`version:`).
/// Both can be overridden at build time via `--dart-define=APP_VERSION=...`
/// and `--dart-define=APP_BUILD_NUMBER=...`.
class AppInfo {
  AppInfo._();

  static const String version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.4.0',
  );

  static const String buildNumber = String.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: '4',
  );

  /// Short version tag with `v` prefix, e.g. `v0.4.0`.
  static String get versionTag => 'v$version';

  /// Full version label including build number, e.g. `v0.4.0+4`.
  static String get fullVersion => 'v$version+$buildNumber';

  static const String author = 'Magik Leon（神奇小凉）';
  static const String githubRepoLabel = 'github.com/MagikLeon/carrotjack';
  static const String githubRepoUrl = 'https://github.com/MagikLeon/carrotjack';
  static const String githubLatestReleaseUrl =
      'https://github.com/MagikLeon/carrotjack/releases/latest';
}
