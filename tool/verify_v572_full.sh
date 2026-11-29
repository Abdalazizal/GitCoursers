#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
python3 tool/verify_v572_static.py
if ! command -v flutter >/dev/null 2>&1; then
  echo 'FAIL: Flutter SDK is required for operational verification. Source checks alone do not certify the app.' >&2
  exit 2
fi
flutter pub get
flutter analyze
flutter test test/v572_enterprise_studio_test.dart
flutter test
flutter build web --release
flutter build apk --release
printf 'Flutter source, tests and builds completed. Manual device/UI tests remain required.\n'
