#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v flutter >/dev/null; then
  echo 'Flutter SDK missing: install it before running tests' >&2
  exit 127
fi
flutter pub get
flutter analyze
flutter test test/v571_studio_enterprise_batch_test.dart
flutter test
flutter build web
flutter build apk --debug
echo 'Build and unit suite finished; real-device tests are still outstanding.'
