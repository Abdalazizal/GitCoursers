param([switch]$SkipFlutter,[switch]$SkipEmulator)
$ErrorActionPreference='Stop'
Set-Location (Split-Path -Parent $MyInvocation.MyCommand.Path)
Write-Host 'V6.45 Institutional Skills Verification - Source only' -ForegroundColor Cyan
if (-not (Get-Command node -ErrorAction SilentlyContinue)) {throw 'Node.js is required'}
if (-not (Test-Path 'backend/node_modules')) {Push-Location backend; try {npm ci; if ($LASTEXITCODE -ne 0) {throw 'npm ci failed'}} finally {Pop-Location}}
Push-Location backend
try {
  npm run check; if ($LASTEXITCODE -ne 0) {throw 'backend check failed'}
  npm run postcheck; if ($LASTEXITCODE -ne 0) {throw 'backend postcheck failed'}
  npm test; if ($LASTEXITCODE -ne 0) {throw 'backend tests failed'}
} finally {Pop-Location}
if (Get-Command python -ErrorAction SilentlyContinue) {
  python tools/verify_flutter_imports.py
  if ($LASTEXITCODE -ne 0) {throw 'Dart local-import check failed'}
}
if (-not $SkipFlutter) {
  if (Get-Command flutter -ErrorAction SilentlyContinue) {
    flutter pub get; if ($LASTEXITCODE -ne 0) {throw 'Flutter pub get failed'}
    flutter analyze; if ($LASTEXITCODE -ne 0) {throw 'Flutter analyzer failed'}
    flutter test; if ($LASTEXITCODE -ne 0) {throw 'Flutter tests failed'}
  } else {Write-Warning 'Flutter SDK not found: Flutter analysis/tests were not run'}
}
if (-not $SkipEmulator) {
  if (Get-Command firebase -ErrorAction SilentlyContinue) {
    Push-Location backend
    try {npm run test:rules; if ($LASTEXITCODE -ne 0) {throw 'Emulator rules failed'}} finally {Pop-Location}
  } else {Write-Warning 'Firebase CLI missing: emulator tests were not run'}
}
Write-Host 'Verified the commands that actually ran. Deployment not performed.' -ForegroundColor Green
