$ErrorActionPreference = 'Stop'
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/v421_calendar_navigation_and_preferences_test.dart
if ($LASTEXITCODE -ne 0) { throw 'V4.21 regression test failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'full test suite failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'web build failed' }
Write-Host 'Flutter validation completed successfully.'
