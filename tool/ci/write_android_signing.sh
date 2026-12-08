#!/usr/bin/env bash
# Writes android/key.properties and the keystore from CI secrets, when set.
# Without them Gradle signs release builds with the debug key (testing only).
# The key never enters the repository; both files are ignored by git.
set -euo pipefail
if [ -z "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  echo 'Android release key: not provided (debug-signed test build)'
  exit 0
fi
printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 --decode > android/app/upload-keystore.jks
cat > android/key.properties <<PROPS
storeFile=upload-keystore.jks
storePassword=${ANDROID_STORE_PASSWORD}
keyAlias=${ANDROID_KEY_ALIAS}
keyPassword=${ANDROID_KEY_PASSWORD}
PROPS
echo 'Android release key: provided'
