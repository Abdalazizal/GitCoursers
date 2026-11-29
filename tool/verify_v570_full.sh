#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v flutter >/dev/null || { echo 'Flutter SDK is missing from PATH.' >&2; exit 1; }
flutter pub get
flutter analyze
flutter test test/v570_studio_device_order_requirements_test.dart
flutter test
flutter build web
flutter build apk --debug
printf '%s\n' 'V5.70 FULL LOCAL VALIDATION PASSED - verify real device UI separately.'
