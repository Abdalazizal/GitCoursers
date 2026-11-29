$ErrorActionPreference = 'Stop'
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/v420_calendar_shortcuts_and_task_editor_test.dart
if ($LASTEXITCODE -ne 0) { throw 'V4.20 widget tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'full flutter test failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'web release build failed' }
Write-Host 'Flutter checks passed.'
