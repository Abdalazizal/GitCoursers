# Runs in the extracted Flutter project on Windows; does not erase app data.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
function RunStep($Name, $Args) {
  Write-Host "=== $Name ==="
  & flutter @Args
  if ($LASTEXITCODE -ne 0) { throw "$Name failed ($LASTEXITCODE)" }
}
RunStep 'Dependencies' @('pub','get')
RunStep 'Analyze' @('analyze')
RunStep 'Calendar reminder tests' @('test','test/v404_calendar_reminders_test.dart')
RunStep 'Calendar preference regression tests' @('test','test/v403_calendar_view_preferences_test.dart')
RunStep 'Full test suite' @('test')
RunStep 'Web release build' @('build','web','--release')
Write-Host 'Static/runtime checks passed. Visually inspect Chrome and Android separately.'
