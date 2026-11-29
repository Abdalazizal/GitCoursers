param([switch]$BuildWeb)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
if(-not (Test-Path (Join-Path $root 'pubspec.yaml'))) {
  throw 'Copy this script into the extracted project root (beside pubspec.yaml).'
}
Set-Location $root
Write-Host 'SHCA V6.35 — Lesson transfer governance checks'
if(-not (Get-Command node -ErrorAction SilentlyContinue)) {throw 'Node.js >=20 required'}
Push-Location backend
try {
  npm run check; if($LASTEXITCODE -ne 0){throw 'JS syntax check failed'}
  npm run postcheck; if($LASTEXITCODE -ne 0){throw 'JS postcheck failed'}
  npm test; if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
}finally{Pop-Location}
if(Get-Command python -ErrorAction SilentlyContinue){
  python tools/verify_flutter_imports.py
  if($LASTEXITCODE -ne 0){throw 'Dart import preflight failed'}
}
if(-not (Get-Command flutter -ErrorAction SilentlyContinue)){
  Write-Warning 'Flutter SDK unavailable: analyzer, widget tests and builds are NOT verified.'
  exit 0
}
flutter pub get; if($LASTEXITCODE -ne 0){throw 'pub get failed'}
flutter analyze; if($LASTEXITCODE -ne 0){throw 'Flutter analyze failed'}
flutter test; if($LASTEXITCODE -ne 0){throw 'Flutter test failed'}
if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
Write-Host 'Node and Flutter checks passed. Firebase Emulator and device QA still required.'
