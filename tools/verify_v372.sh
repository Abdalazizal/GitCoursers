#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/static_gate_v372.py
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --release
