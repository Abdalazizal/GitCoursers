# Academy V6.49 source verification. Non-destructive; run in a project extracted from ZIP.
param([switch]$WithFlutter,[switch]$WithFirebaseEmulator)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host "Smart Horizons Academy V6.49 - verification" -ForegroundColor Cyan
if (!(Test-Path (Join-Path $root 'pubspec.yaml'))) { throw 'Run beside pubspec.yaml, inside full source folder.' }
if (!(Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js >=20 is required.' }
Push-Location (Join-Path $root 'backend')
try {
  npm run check
  if ($LASTEXITCODE -ne 0) { throw 'npm run check failed' }
  npm run postcheck
  if ($LASTEXITCODE -ne 0) { throw 'npm run postcheck failed' }
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'npm test failed' }
  if ($WithFirebaseEmulator) {
    if (!(Get-Command firebase -ErrorAction SilentlyContinue)) { throw 'Install Firebase CLI before emulator testing.' }
    if (!(Test-Path 'node_modules')) { npm ci; if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' } }
    npm run test:rules
    if ($LASTEXITCODE -ne 0) { throw 'Firebase emulator rule tests failed' }
  }
} finally { Pop-Location }
if (Get-Command python -ErrorAction SilentlyContinue) {
  python (Join-Path $root 'tools/verify_flutter_imports.py') $root
  if ($LASTEXITCODE -ne 0) { throw 'Dart local import preflight failed' }
}
if ($WithFlutter) {
  if (!(Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter SDK is not installed.' }
  Push-Location $root
  try {
    flutter pub get; if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
    flutter analyze; if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
    flutter test; if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
    flutter build apk --release; if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
    flutter build web --release; if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
  } finally { Pop-Location }
} else { Write-Warning 'Flutter analyzes, Android/Web builds and Firebase emulator did NOT run unless explicitly selected.' }
Write-Host 'Requested verification commands finished without a reported error.' -ForegroundColor Green
