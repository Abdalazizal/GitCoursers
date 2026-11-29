# Non-destructive verification for the user's Windows laptop.
$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)
$folder = Join-Path (Get-Location) "verification_logs_v362"
New-Item -ItemType Directory -Force -Path $folder | Out-Null
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  Write-Error "Flutter SDK was not found. Add flutter/bin to PATH before running." 
  exit 127
}
function Run-Check($name, [string[]]$arguments) {
  Write-Host "Running $name ..."
  $log = Join-Path $folder "$name.txt"
  & flutter @arguments 2>&1 | Tee-Object -FilePath $log
  if ($LASTEXITCODE -ne 0) {
    Write-Host "FAILED: $name -- see $log"
    exit $LASTEXITCODE
  }
}
Run-Check "doctor" @("doctor", "-v")
Run-Check "pub_get" @("pub", "get")
Run-Check "analyze" @("analyze")
Run-Check "tests" @("test")
Run-Check "build_web" @("build", "web")
# Android SDK is not necessarily installed on every laptop; run explicitly
# after verifying flutter doctor and opening the Android SDK manager:
# flutter build apk --debug
Write-Host "Dart/Flutter checks completed. See logs. Android build not attempted."
