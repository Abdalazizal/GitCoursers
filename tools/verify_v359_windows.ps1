# From project root: powershell -ExecutionPolicy Bypass -File .\tools\verify_v359_windows.ps1
param([switch]$Android)
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$logDir = Join-Path $root 'verification_logs_v359'
New-Item -Path $logDir -ItemType Directory -Force | Out-Null
$doctorLog = Join-Path $logDir 'doctor.txt'
cmd /c "flutter doctor -v > `"$doctorLog`" 2>&1"
Write-Host "Flutter doctor report: $doctorLog" -ForegroundColor Cyan
function Run-Check([string]$name, [string]$command) {
  Write-Host "`n== $name ==" -ForegroundColor Cyan
  $output = Join-Path $logDir "$name.txt"
  cmd /c "$command > `"$output`" 2>&1"
  if ($LASTEXITCODE -ne 0) {
    Write-Host "FAILED: $name; log: $output" -ForegroundColor Red
    Get-Content $output -Tail 45
    exit $LASTEXITCODE
  }
  Write-Host "OK: $name" -ForegroundColor Green
}
Run-Check 'pub_get' 'flutter pub get'
Run-Check 'analyze' 'flutter analyze --no-fatal-infos'
Run-Check 'test' 'flutter test'
Run-Check 'web_build' 'flutter build web'
if ($Android) { Run-Check 'android_debug' 'flutter build apk --debug' }
Write-Host "Verification completed. Full logs: $logDir" -ForegroundColor Green
Write-Host 'To run locally: flutter run -d chrome' -ForegroundColor Green
