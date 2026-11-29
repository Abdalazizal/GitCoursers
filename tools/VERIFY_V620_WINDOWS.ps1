param(
  [switch]$BuildAndroid,
  [switch]$BuildWeb,
  [switch]$BackendOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
function Run-Checked {
  param([string]$Program, [string[]]$Args)
  Write-Host ('> ' + $Program + ' ' + ($Args -join ' ')) -ForegroundColor Cyan
  & $Program @Args
  if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE" }
}
Push-Location $root
try {
  if (-not $BackendOnly) {
    Run-Checked 'flutter' @('pub','get')
    Run-Checked 'flutter' @('analyze')
    Run-Checked 'flutter' @('test')
    if ($BuildWeb) { Run-Checked 'flutter' @('build','web','--release') }
    if ($BuildAndroid) { Run-Checked 'flutter' @('build','apk','--debug') }
  }
  Push-Location (Join-Path $root 'backend')
  try {
    Run-Checked 'npm' @('run','check')
    Run-Checked 'npm' @('test')
  } finally { Pop-Location }
  Write-Host 'V6.20 verification passed for all selected checks.' -ForegroundColor Green
} finally { Pop-Location }
