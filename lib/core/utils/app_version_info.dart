/// Lightweight application version metadata abstraction (kept dependency-free;
/// keep [currentVersion] aligned with `pubspec.yaml`).
class AppVersionInfo {
  /// Creates an [AppVersionInfo].
  const AppVersionInfo({
    this.appName = 'SuvaMove',
    this.version = currentVersion,
  });

  /// Canonical version constant matching `pubspec.yaml`.
  static const String currentVersion = '1.0.0+1';

  /// Display application name.
  final String appName;

  /// Human-readable version string.
  final String version;
}
