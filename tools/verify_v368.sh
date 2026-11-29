#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
echo '[1/5] Offline structural/source check'
python3 tools/static_gate_v368.py
echo '[2/5] Flutter dependency resolution'
flutter pub get
echo '[3/5] Flutter static analysis'
flutter analyze
echo '[4/5] Full unit and widget tests'
flutter test
echo '[5/5] Web production bundle'
flutter build web --release
printf '\nFor an Android debug APK (requires Android SDK): flutter build apk --debug\n'
