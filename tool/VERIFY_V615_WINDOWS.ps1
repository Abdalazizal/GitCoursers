# SHCA V6.15 local acceptance gate. Does not deploy or modify production data.
param([switch]$WithEmulator, [switch]$WithAndroidBuild)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
function Required($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "Required tool missing: $name"
  }
}
function MustRun([string] $exe, [string[]] $arguments) {
  & $exe @arguments
  if ($LASTEXITCODE -ne 0) { throw "Command failed ($LASTEXITCODE): $exe $($arguments -join ' ')" }
}
Required node
Required npm
Required flutter
Push-Location (Join-Path $root 'backend')
try {
  MustRun npm @('ci')
  MustRun npm @('run','check')
  MustRun npm @('test')
  if ($WithEmulator) {
    Required java
    MustRun npm @('run','test:rules')
  }
} finally { Pop-Location }
Push-Location $root
try {
  MustRun flutter @('pub','get')
  MustRun flutter @('analyze')
  MustRun flutter @('test','test/academy_program_admissions_view_test.dart')
  MustRun flutter @('build','web','--release')
  if ($WithAndroidBuild) {
    MustRun flutter @('build','apk','--debug')
  }
  Write-Host 'Static and local Flutter checks passed. Manual end-to-end QA is still required.' -ForegroundColor Green
} finally { Pop-Location }
