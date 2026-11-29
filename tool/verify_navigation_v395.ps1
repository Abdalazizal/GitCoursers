# V3.95: read-only verification for Windows PowerShell.
# Keeps Hive and the browser's IndexedDB intact. Does not call flutter clean.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
Write-Host '=== Flutter toolchain ==='
flutter --version
if ($LASTEXITCODE -ne 0) { throw 'Flutter SDK unavailable' }
Write-Host '=== Dependencies ==='
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
Write-Host '=== Static analysis ==='
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed: capture and share the output' }
Write-Host '=== Targeted regression tests ==='
flutter test test/home_navigation_v395_test.dart test/learner_dashboard_initial_render_v395_test.dart test/horizon_motion_list_test.dart test/learner_dashboard_live_update_test.dart
if ($LASTEXITCODE -ne 0) { throw 'Regression tests failed: capture and share the output' }
Write-Host '=== Tooling checks passed; start app manually at same browser origin ==='
Write-Host 'flutter run -d chrome --release --web-port 60085'
