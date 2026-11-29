param(
  [switch]$BuildAndroid,
  [switch]$BuildWeb,
  [switch]$BackendOnly,
  [switch]$Emulator
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
function Run-Checked {
  param([string]$Program, [string[]]$CommandArgs)
  Write-Host ('> ' + $Program + ' ' + ($CommandArgs -join ' ')) -ForegroundColor Cyan
  & $Program @CommandArgs
  if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE" }
}
Push-Location $root
try {
  Run-Checked 'python' @('tools/verify_flutter_imports.py')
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
    if ($Emulator) { Run-Checked 'npm' @('run','test:rules') }
  } finally { Pop-Location }
  Write-Host 'V6.22 selected checks completed.' -ForegroundColor Green
} finally { Pop-Location }
