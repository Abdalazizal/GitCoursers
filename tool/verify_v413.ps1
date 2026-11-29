$ErrorActionPreference = 'Stop'
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'analyze failed' }
flutter test test/v413_refresh_dropdown_regression_test.dart
if ($LASTEXITCODE -ne 0) { throw 'targeted test failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'full test suite failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'web build failed' }
Write-Host 'All Flutter checks passed.'
