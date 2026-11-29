# Run inside the directory containing pubspec.yaml. Stop on first failed gate.
$ErrorActionPreference = 'Stop'
function Check-Exit([string]$Name) { if ($LASTEXITCODE -ne 0) { throw "$Name failed with exit code $LASTEXITCODE" } }
if (-not (Test-Path 'pubspec.yaml')) { throw 'افتح مجلد مشروع Flutter الذي يحتوي pubspec.yaml أولاً.' }
Write-Host '[1/7] Flutter SDK'
flutter --version; Check-Exit 'Flutter version'
Write-Host '[2/7] Stage-specific structure and migration gate'
python tools/audit_phase01.py; Check-Exit 'Phase 01 structural audit'
python tools/audit_v364.py; Check-Exit 'V3.64 preservation gate'
python tools/check_release_structure.py; Check-Exit 'Structure checker'
Write-Host '[3/7] Packages'
flutter pub get; Check-Exit 'pub get'
Write-Host '[4/7] Dart analyzer'
flutter analyze; Check-Exit 'flutter analyze'
Write-Host '[5/7] Phase 01 focused unit + widget tests'
flutter test test/home_phase01_layout_test.dart test/home_phase01_repository_test.dart test/home_phase01_metrics_test.dart test/home_phase01_schedule_test.dart test/home_phase01_metric_widget_test.dart test/home_phase01_deep_link_test.dart
Check-Exit 'Phase 01 focused tests'
Write-Host '[6/7] All Flutter tests'
flutter test; Check-Exit 'flutter test'
Write-Host '[7/7] Web release compilation'
flutter build web; Check-Exit 'flutter build web'
Write-Host 'Code gates passed locally. Manual Chrome/Android, layout persistence and profile p50/p95 still require separate evidence.'
