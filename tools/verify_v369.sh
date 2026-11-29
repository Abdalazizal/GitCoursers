#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/build_extension_catalog_v369.py
python3 tools/static_gate_v369.py
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web --release
flutter build apk --debug
