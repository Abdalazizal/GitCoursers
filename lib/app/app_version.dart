/// Application version, kept equal to `version:` in pubspec.yaml (a test
/// enforces it), so the About and Support pages never show a stale number.
abstract final class AppVersion {
  static const name = '6.206.0';
  static const build = 412;
  static const label = '$name+$build';
}
