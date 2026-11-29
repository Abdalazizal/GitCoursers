param([switch]$BuildWeb,[switch]$BuildAndroid)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
if(-not (Test-Path (Join-Path $root 'pubspec.yaml'))) {
  throw 'ضع ملف التحقق في جذر مشروع Flutter بجانب pubspec.yaml.'
}
Set-Location $root
Write-Host 'Smart Horizons V6.37 - Units enterprise verification'
if(-not (Get-Command node -ErrorAction SilentlyContinue)) {throw 'Node.js required'}
Push-Location backend
try {
  if(-not (Test-Path 'node_modules')) {npm ci; if($LASTEXITCODE -ne 0) {throw 'npm ci failed'}}
  npm run check; if($LASTEXITCODE -ne 0){throw 'JavaScript check failed'}
  npm run postcheck; if($LASTEXITCODE -ne 0){throw 'JavaScript postcheck failed'}
  npm test; if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
}finally{Pop-Location}
if(Get-Command python -ErrorAction SilentlyContinue){
  python tools/verify_flutter_imports.py
  if($LASTEXITCODE -ne 0){throw 'Dart import path preflight failed'}
}
if(-not (Get-Command flutter -ErrorAction SilentlyContinue)){
  Write-Warning 'Flutter SDK unavailable: Flutter analyze/tests and builds not run.'
  exit 0
}
flutter pub get; if($LASTEXITCODE -ne 0){throw 'Flutter pub get failed'}
flutter analyze; if($LASTEXITCODE -ne 0){throw 'Flutter analyze failed'}
flutter test; if($LASTEXITCODE -ne 0){throw 'Flutter tests failed'}
if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
if($BuildAndroid){flutter build apk; if($LASTEXITCODE -ne 0){throw 'Android APK build failed'}}
Write-Warning 'Firebase Emulator rule tests, Storage IAM signing, Android/Web QA still required.'
