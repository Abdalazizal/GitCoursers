# V6.39 — Institutional Windows verification. Does not deploy services.
param([switch]$RunFlutter, [switch]$BuildAndroid, [switch]$BuildWeb)
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host "V6.39 verification: $root"
if (!(Test-Path (Join-Path $root 'pubspec.yaml'))) { throw 'Run this script from the extracted full project root.' }
if (!(Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node 20+ is required.' }
if (!(Get-Command npm -ErrorAction SilentlyContinue)) { throw 'npm is required.' }
Push-Location (Join-Path $root 'backend')
try {
  npm run check
  if ($LASTEXITCODE -ne 0) { throw 'Node check failed.' }
  npm run postcheck
  if ($LASTEXITCODE -ne 0) { throw 'Node postcheck failed.' }
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'Node test failed.' }
} finally { Pop-Location }
if ($RunFlutter -or $BuildAndroid -or $BuildWeb) {
  if (!(Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter SDK missing.' }
  Push-Location $root
  try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed.' }
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed.' }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw 'flutter test failed.' }
    if ($BuildAndroid) { flutter build apk; if ($LASTEXITCODE -ne 0) { throw 'Android build failed.' } }
    if ($BuildWeb) { flutter build web; if ($LASTEXITCODE -ne 0) { throw 'Web build failed.' } }
  } finally { Pop-Location }
}
Write-Host 'Local verification passed. Firebase Emulator, deployment and real-world QA are separate steps.'
