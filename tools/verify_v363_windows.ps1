$ErrorActionPreference = 'Stop'
Write-Host 'Smart Horizons V3.63 — independent quality checks'
flutter --version
python tools/audit_v363.py
flutter pub get
flutter analyze
flutter test test/knowledge_studio_test.dart test/academic_calendar_test.dart
flutter test
flutter build web
Write-Host 'PASS: V3.63 preliminary Flutter test and web build checks completed.'
Write-Host 'Android APK and real device interactions still need their own test run.'
