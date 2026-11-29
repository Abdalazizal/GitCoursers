<#[
  SHCA V6.18 — Windows verification. Run from any directory:
  powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V618_PERFORMANCE_WINDOWS.ps1
  Use -FullTests for the complete widget/unit suite; -Build for web/Android builds.
  Tests are not skipped silently: every invoked command checks its exit code.
]#>
param(
  [switch]$FullTests,
  [switch]$Build
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$LogDir = Join-Path $ProjectRoot 'verification_v618'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null

function Invoke-Check {
  param([string]$Label, [string]$Command)
  $Log = Join-Path $LogDir ($Label + '.log')
  Write-Host "RUN: $Label" -ForegroundColor Cyan
  Push-Location $ProjectRoot
  try {
    $cmd = "$Command > `"$Log`" 2>&1"
    & cmd.exe /d /s /c $cmd
    $code = $LASTEXITCODE
  } finally { Pop-Location }
  Get-Content -Path $Log -Tail 8 | ForEach-Object { Write-Host $_ }
  if ($code -ne 0) {
    throw "$Label FAILED (exit $code): $Log"
  }
  Write-Host "PASS: $Label" -ForegroundColor Green
}

Invoke-Check '01_flutter_version' 'flutter --version'
Invoke-Check '02_dependencies' 'flutter pub get'
Invoke-Check '03_analyze' 'flutter analyze'
Invoke-Check '04_performance_tests' 'flutter test test/v618_performance_profile_test.dart test/v618_scroll_and_catalog_widget_test.dart'
if ($FullTests) { Invoke-Check '05_flutter_test_all' 'flutter test' }
if ($Build) {
  Invoke-Check '06_web_release' 'flutter build web --release'
  Invoke-Check '07_android_debug' 'flutter build apk --debug'
}
Write-Host "Checks finished. Logs: $LogDir" -ForegroundColor Green
Write-Host 'For real device profiling: flutter devices; flutter run --profile -d YOUR_DEVICE_ID'
Write-Host 'In the academy: Tools > Performance Center > Start > return to heavy screens > Stop.'
