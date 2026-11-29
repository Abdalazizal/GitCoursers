$ErrorActionPreference = 'Stop'
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/v416_dashboard_settings_studio_test.dart
if ($LASTEXITCODE -ne 0) { throw 'settings widget tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'test suite failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'web build failed' }
