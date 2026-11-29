<# SHCA V6.19 — verify real Flutter/Android/Web execution on Windows.
   Run from project root. No silent skips in the commands selected below.
   -FullTests: run complete Dart suite; -Build: compile web + Android debug.
   -Backend: check and test Node server (Node 20+ required).
#>
param(
  [switch]$FullTests,
  [switch]$Build,
  [switch]$Backend
)
$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$LogDir = Join-Path $ProjectRoot 'verification_v619'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null

function Invoke-Check {
  param([string]$Label, [string]$Command)
  $log = Join-Path $LogDir ("$Label.log")
  Write-Host "RUN: $Label" -ForegroundColor Cyan
  Push-Location $ProjectRoot
  try {
    & cmd.exe /d /s /c "$Command > `"$log`" 2>&1"
    $code = $LASTEXITCODE
  } finally { Pop-Location }
  Get-Content -Path $log -Tail 12 | ForEach-Object { Write-Host $_ }
  if ($code -ne 0) { throw "$Label failed (exit $code); inspect $log" }
  Write-Host "PASS: $Label" -ForegroundColor Green
}

Invoke-Check '01_flutter_version' 'flutter --version'
Invoke-Check '02_dependencies' 'flutter pub get'
Invoke-Check '03_analyze' 'flutter analyze'
Invoke-Check '04_directory_tests' 'flutter test test/v619_program_directory_view_test.dart test/academy_program_admissions_view_test.dart'
if ($FullTests) {
  Invoke-Check '05_all_flutter_tests' 'flutter test'
}
if ($Backend) {
  Invoke-Check '06_backend_syntax' 'npm --prefix backend run check'
  Invoke-Check '07_backend_tests' 'npm --prefix backend test'
}
if ($Build) {
  Invoke-Check '08_web_release' 'flutter build web --release'
  Invoke-Check '09_android_debug' 'flutter build apk --debug'
}
Write-Host "Done; full logs: $LogDir" -ForegroundColor Green
Write-Host 'Check frame performance on a real device in Profile mode:'
Write-Host '  flutter devices'
Write-Host '  flutter run --profile -d YOUR_DEVICE_ID'
Write-Host 'Visit: Academy > Programmes, scroll and open programme details.'
