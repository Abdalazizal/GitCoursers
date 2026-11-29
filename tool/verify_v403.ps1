# Run in Windows PowerShell from the extracted V4.03 project.
$ErrorActionPreference='Stop'
Set-Location (Join-Path $PSScriptRoot '..')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'Analyzer failed' }
flutter test test/academic_calendar_test.dart test/v401_section_calendar_interactions_test.dart test/v403_calendar_view_preferences_test.dart
if ($LASTEXITCODE -ne 0) { throw 'Calendar tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'Full Flutter tests failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'Web release build failed' }
Write-Host 'Analyzer, tests and release web build passed. Compare actual UI to approved references manually.'
