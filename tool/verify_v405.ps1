# Read-only checks. Do not clear local website data / IndexedDB.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'analyze failed' }
flutter test test/v405_section_grid_lazy_test.dart test/v403_calendar_view_preferences_test.dart
if ($LASTEXITCODE -ne 0) { throw 'focused tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'full tests failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'web release build failed' }
Write-Host 'Flutter checks passed. Manual performance and visual acceptance still required.'
