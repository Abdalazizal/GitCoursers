#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v flutter >/dev/null || { echo "Flutter SDK is not installed in PATH" >&2; exit 127; }
mkdir -p verification_logs
flutter pub get 2>&1 | tee verification_logs/V573_pub_get_unix.log
flutter analyze --no-pub 2>&1 | tee verification_logs/V573_flutter_analyze_unix.log
flutter test test/v570_studio_device_order_requirements_test.dart test/v571_studio_enterprise_batch_test.dart test/v572_enterprise_studio_test.dart test/v573_enterprise_studio_test.dart 2>&1 | tee verification_logs/V573_flutter_test_unix.log
if [[ "${1:-}" == "--build-web" ]]; then
  flutter build web 2>&1 | tee verification_logs/V573_flutter_build_web_unix.log
fi
printf '\nValidation completed on this machine. Review logs before release.\n'
