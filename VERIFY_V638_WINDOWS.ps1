param([switch]$BuildWeb,[switch]$BuildAndroid,[switch]$TestFirebaseRules)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
if(-not (Test-Path (Join-Path $root 'pubspec.yaml'))) {
  throw 'ضع ملف التحقق في جذر المشروع بجانب pubspec.yaml.'
}
Set-Location $root
Write-Host 'Smart Horizons V6.38 - large unit proofs and institutional evidence analytics'
if(-not (Get-Command node -ErrorAction SilentlyContinue)) {throw 'Node.js 20+ required'}
Push-Location backend
try {
  if(-not (Test-Path 'node_modules')) {npm ci; if($LASTEXITCODE -ne 0) {throw 'npm ci failed'}}
  npm run check; if($LASTEXITCODE -ne 0) {throw 'JavaScript check failed'}
  npm run postcheck; if($LASTEXITCODE -ne 0) {throw 'JavaScript postcheck failed'}
  npm test; if($LASTEXITCODE -ne 0) {throw 'Node tests failed'}
  if($TestFirebaseRules) {
    if(-not (Get-Command firebase -ErrorAction SilentlyContinue)) {
      throw 'Firebase CLI is required for emulator tests'
    }
    npm run test:rules; if($LASTEXITCODE -ne 0){throw 'Firebase rules failed'}
  }
} finally {Pop-Location}
if(Get-Command python -ErrorAction SilentlyContinue) {
  python tools/verify_flutter_imports.py
  if($LASTEXITCODE -ne 0) {throw 'Dart imports preflight failed'}
}
if(-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  Write-Warning 'Flutter SDK missing. Flutter analyze/test/build NOT run.'
  exit 0
}
flutter pub get; if($LASTEXITCODE -ne 0){throw 'flutter pub get failed'}
flutter analyze; if($LASTEXITCODE -ne 0){throw 'flutter analyze failed'}
flutter test; if($LASTEXITCODE -ne 0){throw 'flutter test failed'}
if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
if($BuildAndroid){flutter build apk; if($LASTEXITCODE -ne 0){throw 'Android build failed'}}
Write-Warning 'Still verify App Check, active enrollment, Cloud Storage IAM and actual Firestore load before production.'
