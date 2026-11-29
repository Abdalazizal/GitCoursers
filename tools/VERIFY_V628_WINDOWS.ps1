param(
  [switch]$BackendOnly,
  [switch]$BuildWeb,
  [switch]$BuildAndroid,
  [switch]$RunRulesEmulator
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
function Run-Checked {
  param([string]$Executable,[string[]]$Arguments)
  Write-Host ('> '+ $Executable +' '+($Arguments -join ' ')) -ForegroundColor Cyan
  & $Executable @Arguments
  if($LASTEXITCODE -ne 0){throw "$Executable exited with $LASTEXITCODE"}
}
Push-Location $root
try {
  if(-not $BackendOnly){
    Run-Checked 'flutter' @('pub','get')
    Run-Checked 'flutter' @('analyze')
    Run-Checked 'flutter' @('test','test/v628_course_progress_contract_test.dart')
    Run-Checked 'flutter' @('test')
    if($BuildWeb){Run-Checked 'flutter' @('build','web','--release')}
    if($BuildAndroid){Run-Checked 'flutter' @('build','apk','--debug')}
  }
  Push-Location (Join-Path $root 'backend')
  try {
    Run-Checked 'npm' @('ci')
    Run-Checked 'npm' @('run','check')
    Run-Checked 'npm' @('run','postcheck')
    Run-Checked 'npm' @('test')
  } finally {Pop-Location}
  if($RunRulesEmulator){
    Run-Checked 'firebase' @('emulators:exec','--only','firestore,storage',
      '--project','demo-shca-rules',
      'node --test backend/emulator-tests/firestore_rules.test.cjs backend/emulator-tests/storage_rules.test.cjs')
  }
  Write-Host 'V6.28 selected verification checks passed.' -ForegroundColor Green
} finally {Pop-Location}
