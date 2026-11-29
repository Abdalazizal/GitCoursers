param([switch]$BuildWeb,[switch]$RunEmulator)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root
Write-Host 'V6.46 Skills/Competencies QA' -ForegroundColor Cyan
if (!(Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js is missing' }
Push-Location backend
try {
  npm ci; if($LASTEXITCODE -ne 0){throw 'npm ci failed'}
  npm run check; if($LASTEXITCODE -ne 0){throw 'backend check failed'}
  npm run postcheck; if($LASTEXITCODE -ne 0){throw 'postcheck failed'}
  npm test; if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
} finally {Pop-Location}
if (!(Get-Command flutter -ErrorAction SilentlyContinue)) {
  Write-Warning 'Flutter SDK not found: analysis/build NOT verified.'; exit 1
}
flutter pub get; if($LASTEXITCODE -ne 0){throw 'flutter pub get failed'}
flutter analyze; if($LASTEXITCODE -ne 0){throw 'flutter analyze failed'}
flutter test; if($LASTEXITCODE -ne 0){throw 'flutter test failed'}
if ($RunEmulator) {
  if (!(Get-Command firebase -ErrorAction SilentlyContinue)) {throw 'firebase-tools not found'}
  firebase emulators:exec --only firestore,storage --project demo-shca-rules 'node --test backend/emulator-tests/firestore_rules.test.cjs backend/emulator-tests/storage_rules.test.cjs'
  if ($LASTEXITCODE -ne 0) {throw 'emulator tests failed'}
}
if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'flutter web build failed'}}
Write-Host 'Local verification completed. Physical device and live OAuth/FCM still require acceptance.' -ForegroundColor Green
