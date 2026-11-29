#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
python3 tools/static_gate_v373.py
if command -v flutter >/dev/null 2>&1; then
  echo 'Flutter found: run flutter analyze && flutter test when integration acceptance is scheduled.'
else
  echo 'Flutter/Dart not installed; runtime and widget checks were NOT executed.'
fi
