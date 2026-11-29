# Windows PowerShell: run from an extracted V3.98 Flutter project.
# No flutter clean; no Hive/IndexedDB/browser data deletion.
param([switch]$BuildWeb)
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..'))
function RunFlutter([string]$Step, [string[]]$Parameters) {
  Write-Host "`n=== $Step ===" -ForegroundColor Cyan
  & flutter @Parameters
  if ($LASTEXITCODE -ne 0) { throw "$Step failed with exit code $LASTEXITCODE" }
}
RunFlutter 'Dependencies' @('pub','get')
RunFlutter 'Full analyzer' @('analyze')
RunFlutter 'Media back navigation regression test' @('test','test/v398_media_exit_test.dart')
RunFlutter 'Full test suite' @('test')
if ($BuildWeb) { RunFlutter 'Build production web' @('build','web','--release') }
Write-Host 'Flutter verification passed. Compare Chrome/Android behavior manually.' -ForegroundColor Green
