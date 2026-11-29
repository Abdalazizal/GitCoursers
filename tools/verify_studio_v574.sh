#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v flutter >/dev/null || { echo "Flutter SDK not on PATH"; exit 2; }
flutter --version
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --debug
echo 'V5.74 Flutter quality gates passed locally.'
