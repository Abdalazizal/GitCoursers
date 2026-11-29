# Windows PowerShell 5+/PowerShell 7: invoke from any directory.
# Creates logs for each step and stops on the first non-zero exit status.
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
Set-Location $project
$logDir = Join-Path $project 'verification_logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  Write-Host 'Flutter SDK was not found. Install Flutter, add its bin directory to PATH, and restart PowerShell.'
  exit 2
}
$steps = @(
  @{ Name='doctor'; Arguments=@('doctor','-v') },
  @{ Name='pub_get'; Arguments=@('pub','get') },
  @{ Name='analyze'; Arguments=@('analyze') },
  @{ Name='test'; Arguments=@('test') },
  @{ Name='apk'; Arguments=@('build','apk','--debug') }
)
foreach ($step in $steps) {
  $name = [string]$step.Name
  [string[]]$arguments = $step.Arguments
  $log = Join-Path $logDir "$name.log"
  Write-Host "Running flutter $($arguments -join ' ') ..."
  Start-Transcript -Path $log -Force | Out-Null
  try {
    & flutter @arguments
    $exitStatus = $LASTEXITCODE
  } finally {
    Stop-Transcript | Out-Null
  }
  if ($exitStatus -ne 0) {
    Write-Host "FAILED: $name (exit $exitStatus). Share verification_logs/$name.log for debugging."
    exit $exitStatus
  }
}
Write-Host 'Success. Debug APK: build/app/outputs/flutter-apk/app-debug.apk'
