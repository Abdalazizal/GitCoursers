param([switch]$BuildWeb)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
if(-not (Test-Path (Join-Path $root 'pubspec.yaml'))) {
  throw 'Copy this script to the extracted project root beside pubspec.yaml.'
}
Set-Location $root
Write-Host 'Smart Horizons V6.36 — Unit availability & publishing checks'
if(-not (Get-Command node -ErrorAction SilentlyContinue)) {throw 'Node.js >=20 required'}
Push-Location backend
try {
  npm run check; if($LASTEXITCODE -ne 0){throw 'JavaScript syntax failed'}
  npm run postcheck; if($LASTEXITCODE -ne 0){throw 'JavaScript postcheck failed'}
  npm test; if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
}finally{Pop-Location}
if(Get-Command python -ErrorAction SilentlyContinue){
  python tools/verify_flutter_imports.py
  if($LASTEXITCODE -ne 0){throw 'Dart import preflight failed'}
}
if(-not (Get-Command flutter -ErrorAction SilentlyContinue)){
  Write-Warning 'Flutter SDK missing. Flutter tests and Android/Web builds not verified.'
  exit 0
}
flutter pub get; if($LASTEXITCODE -ne 0){throw 'pub get failed'}
flutter analyze; if($LASTEXITCODE -ne 0){throw 'Flutter analyze failed'}
flutter test; if($LASTEXITCODE -ne 0){throw 'Flutter test failed'}
if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
Write-Warning 'Firebase Emulator rules tests, mobile QA and real Firebase deployment remain required.'
