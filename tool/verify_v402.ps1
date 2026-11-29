# Read-only source checks followed by Flutter tests/build when the SDK exists.
$ErrorActionPreference='Stop'
Set-Location (Join-Path $PSScriptRoot '..')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/academic_calendar_test.dart
if ($LASTEXITCODE -ne 0) { throw 'calendar tests failed' }
flutter test test/v401_section_calendar_interactions_test.dart
if ($LASTEXITCODE -ne 0) { throw 'UI tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'full test suite failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'release web build failed' }
Write-Host 'Flutter tests and build passed; manual visual acceptance still required.'
