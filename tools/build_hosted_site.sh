#!/usr/bin/env bash
set -euo pipefail
: "${FLUTTER_BIN:=flutter}"
CI=true "$FLUTTER_BIN" --no-version-check build web --release --no-web-resources-cdn
mkdir -p dist
cp -a build/web/. dist/
python3 tools/package_source.py
