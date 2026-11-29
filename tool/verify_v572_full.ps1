$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
python tool/verify_v572_static.py
if ($LASTEXITCODE -ne 0) { throw 'Static source checks failed' }
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK not found; source checks are NOT operational verification'
}
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'analyze failed' }
flutter test test/v572_enterprise_studio_test.dart
if ($LASTEXITCODE -ne 0) { throw 'V5.72 tests failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw 'APK build failed' }
Write-Host 'Compilation and tests finished. Manual UI/device verification still required.'
