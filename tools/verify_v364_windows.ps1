$ErrorActionPreference = 'Stop'
Write-Host 'Smart Horizons V3.64 - Flutter/Chrome quality gate'
flutter --version
if ($LASTEXITCODE -ne 0) { throw 'Flutter SDK not available.' }
python tools/audit_v364.py
if ($LASTEXITCODE -ne 0) { throw 'Structural audit failed.' }
python tools/check_release_structure.py
if ($LASTEXITCODE -ne 0) { throw 'Baseline structure check failed.' }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed.' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'analyze found unresolved issues.' }
flutter test test/library_catalog_test.dart test/project_tracker_test.dart
if ($LASTEXITCODE -ne 0) { throw 'new unit tests failed.' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'test suite failed.' }
flutter build web
if ($LASTEXITCODE -ne 0) { throw 'web build failed.' }
Write-Host 'STATIC + DART/FLUTTER + WEB GATES PASSED (real Android and browser UX still need validation).'
