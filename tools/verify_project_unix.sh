#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p verification_logs
command -v flutter >/dev/null || { echo 'Flutter SDK missing from PATH'; exit 2; }
flutter doctor -v 2>&1 | tee verification_logs/doctor.log
flutter pub get 2>&1 | tee verification_logs/pub_get.log
flutter analyze 2>&1 | tee verification_logs/analyze.log
flutter test 2>&1 | tee verification_logs/test.log
flutter build apk --debug 2>&1 | tee verification_logs/apk.log
echo 'Success. APK: build/app/outputs/flutter-apk/app-debug.apk'
