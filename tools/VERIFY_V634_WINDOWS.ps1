param([switch]$BuildWeb)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Set-Location $root
Write-Host 'SHCA V6.34 — server and Flutter verification'
if(-not (Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js >=20 required' }
Push-Location backend
try {
  npm run check
  if($LASTEXITCODE -ne 0){throw 'JS check failed'}
  npm run postcheck
  if($LASTEXITCODE -ne 0){throw 'JS postcheck failed'}
  npm test
  if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
}finally{Pop-Location}
if(Get-Command python -ErrorAction SilentlyContinue) {
  python tools/verify_flutter_imports.py
  if($LASTEXITCODE -ne 0){throw 'Flutter import preflight failed'}
}
if(-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  Write-Warning 'Flutter not installed: flutter analyze/test/build NOT VERIFIED'
  exit 0
}
flutter pub get
if($LASTEXITCODE -ne 0){throw 'flutter pub get failed'}
flutter analyze
if($LASTEXITCODE -ne 0){throw 'flutter analyze failed'}
flutter test
if($LASTEXITCODE -ne 0){throw 'flutter test failed'}
if($BuildWeb){
  flutter build web
  if($LASTEXITCODE -ne 0){throw 'flutter build web failed'}
}
Write-Host 'Local verification passed. Firebase Emulator & device integration still required.'
