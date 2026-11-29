# Run inside the extracted V3.96 project directory; requires Flutter in PATH.
$ErrorActionPreference = 'Continue'
Write-Host '=== Flutter environment ==='
flutter --version
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host '=== Resolve existing dependencies (no data deletion) ==='
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host '=== Analyze: errors and warnings fatal; informational deprecations not fatal ==='
flutter analyze --no-fatal-infos
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host '=== Focused widget tests ==='
flutter test test/horizon_motion_list_test.dart
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
flutter test test/lab_workspace_widget_test.dart
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host '=== Full test suite ==='
flutter test
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host '=== Web build ==='
flutter build web --release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host 'Success: all selected Flutter checks and web build completed.'
