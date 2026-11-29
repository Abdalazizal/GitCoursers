$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/v424_unified_selection_test.dart test/v423_global_dropdown_theme_test.dart
if ($LASTEXITCODE -ne 0) { throw 'selection tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
Write-Host 'Analyzer, tests and web build passed. Manual design acceptance remains.'
