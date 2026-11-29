# Run from the extracted project directory with Flutter SDK in PATH.
# Does not erase browser IndexedDB, Hive, or user files.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/v406_calendar_agenda_paging_test.dart test/v403_calendar_view_preferences_test.dart test/v405_section_grid_lazy_test.dart
if ($LASTEXITCODE -ne 0) { throw 'focused regression tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'full flutter test suite failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
Write-Host 'Checks passed. Manual Chrome/Android visual and performance checks remain required.'
