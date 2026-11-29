param([switch]$BuildWeb,[switch]$BuildAndroid,[switch]$TestFirebaseRules)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
Write-Host 'Smart Horizons V6.43 — Institutional day planning verification'
$version=(Select-String -Path '.\pubspec.yaml' -Pattern '^version:').Line
if($version -notmatch '6\.43\.0\+246'){throw "Unexpected version: $version"}
if(-not (Get-Command node -ErrorAction SilentlyContinue)){throw 'Node.js 20+ required'}
Push-Location '.\backend'
try {
  npm run check; if($LASTEXITCODE -ne 0){throw 'Node check failed'}
  npm run postcheck; if($LASTEXITCODE -ne 0){throw 'Node postcheck failed'}
  npm test; if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
  if($TestFirebaseRules){npm run test:rules; if($LASTEXITCODE -ne 0){throw 'Firebase emulator rule tests failed'}}
} finally {Pop-Location}
if(Get-Command python -ErrorAction SilentlyContinue){
  python tools/verify_flutter_imports.py .
  if($LASTEXITCODE -ne 0){throw 'Dart imports preflight failed'}
}
if(Get-Command flutter -ErrorAction SilentlyContinue){
  flutter pub get; if($LASTEXITCODE -ne 0){throw 'pub get failed'}
  flutter analyze; if($LASTEXITCODE -ne 0){throw 'flutter analyze failed'}
  flutter test; if($LASTEXITCODE -ne 0){throw 'flutter test failed'}
  if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
  if($BuildAndroid){flutter build apk; if($LASTEXITCODE -ne 0){throw 'Android build failed'}}
} else {Write-Warning 'Flutter SDK unavailable: no Analyzer, Flutter tests or builds verified.'}
Write-Host 'Review Firebase deployment, App Check, auth claims and live resource-conflict and XLSX policy before production.'
