#!/usr/bin/env bash
# Writes config/firebase.json from the FIREBASE_CONFIG_JSON secret, when set,
# and build/dart_defines.txt with the flag that passes it to `flutter build`.
# Without the secret the flag file is empty and the build has no accounts
# configuration (it then works on the device only and says so at sign-in).
set -euo pipefail
mkdir -p build config
if [ -n "${FIREBASE_CONFIG_JSON:-}" ]; then
  printf '%s' "$FIREBASE_CONFIG_JSON" > config/firebase.json
  # Windows runners name the interpreter `python`, the others `python3`.
  PY=$(command -v python3 || command -v python)
  "$PY" -c "import json; json.load(open('config/firebase.json'))" \
    || { echo 'FIREBASE_CONFIG_JSON is not valid JSON' >&2; exit 1; }
  printf '%s' '--dart-define-from-file=config/firebase.json' > build/dart_defines.txt
  echo 'Firebase configuration: provided'
else
  : > build/dart_defines.txt
  echo 'Firebase configuration: not provided (device-only build)'
fi
