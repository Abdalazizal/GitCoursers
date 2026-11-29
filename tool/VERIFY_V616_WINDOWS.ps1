# Run in PowerShell from any directory; no deploy or production mutation.
param([switch]$WithWebBuild,[switch]$WithAndroidBuild,[switch]$WithEmulator)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
function Require($name) { if (-not (Get-Command $name -ErrorAction SilentlyContinue)) { throw "Missing required tool: $name" } }
Require 'node'; Require 'npm'; Require 'flutter'
Push-Location (Join-Path $root 'backend')
try {
  & npm ci; if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' }
  & npm run check; if ($LASTEXITCODE -ne 0) { throw 'backend check failed' }
  & npm test; if ($LASTEXITCODE -ne 0) { throw 'backend tests failed' }
  if ($WithEmulator) {
    Require 'firebase'
    & npm run test:rules
    if ($LASTEXITCODE -ne 0) { throw 'Firebase rules emulator tests failed' }
  }
} finally { Pop-Location }
Push-Location $root
try {
  & flutter pub get; if ($LASTEXITCODE -ne 0) { throw 'Flutter pub get failed' }
  & flutter analyze; if ($LASTEXITCODE -ne 0) { throw 'Flutter analyze failed' }
  & flutter test test/academy_program_admissions_view_test.dart
  if ($LASTEXITCODE -ne 0) { throw 'Dart programme UI rules test failed' }
  if ($WithWebBuild) {
    & flutter build web --release
    if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
  }
  if ($WithAndroidBuild) {
    & flutter build apk --debug
    if ($LASTEXITCODE -ne 0) { throw 'Android debug APK build failed' }
  }
} finally { Pop-Location }
Write-Host 'Static/automated checks passed in this Windows environment.' -ForegroundColor Green
Write-Host 'Manual on-device and emulator role verification remains mandatory.'
