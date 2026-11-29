param([switch]$RunFlutter,[switch]$BuildAndroid,[switch]$BuildWeb,[switch]$TestFirebaseRules)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $root
try {
  $version=(Select-String -Path 'pubspec.yaml' -Pattern '^version:').Line
  if ($version -ne 'version: 6.41.3+247') { throw "Incorrect source version: $version" }
  if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js required' }
  Push-Location backend
  try {
    npm run check
    if($LASTEXITCODE -ne 0){throw 'Node check failed'}
    npm run postcheck
    if($LASTEXITCODE -ne 0){throw 'Node postcheck failed'}
    npm test
    if($LASTEXITCODE -ne 0){throw 'Node tests failed'}
  } finally {Pop-Location}
  python tools/verify_flutter_imports.py
  if($LASTEXITCODE -ne 0){throw 'Dart local import check failed'}
  if ($RunFlutter -or $BuildAndroid -or $BuildWeb) {
    if(-not (Get-Command flutter -ErrorAction SilentlyContinue)){throw 'Flutter SDK not installed'}
    flutter pub get
    if($LASTEXITCODE -ne 0){throw 'Flutter pub get failed'}
    flutter analyze
    if($LASTEXITCODE -ne 0){throw 'Flutter analyzer failed'}
    flutter test
    if($LASTEXITCODE -ne 0){throw 'Flutter tests failed'}
    if($BuildAndroid){flutter build apk;if($LASTEXITCODE -ne 0){throw 'Android build failed'}}
    if($BuildWeb){flutter build web;if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
  }
  if ($TestFirebaseRules) {
    if(-not (Get-Command firebase -ErrorAction SilentlyContinue)){throw 'Firebase CLI required'}
    Push-Location backend
    try { npm run test:rules;if($LASTEXITCODE -ne 0){throw 'Firebase emulator rules failed'} }
    finally {Pop-Location}
  }
  Write-Host 'Local checks passed. Cloud deployment and production acceptance are SEPARATE.'
} finally {Pop-Location}
