# Run in PowerShell from the extracted Flutter project. Does not delete local data.
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..'))
function Check([string]$Name, [string[]]$Args) {
  Write-Host "`n=== $Name ===" -ForegroundColor Cyan
  & flutter @Args
  if ($LASTEXITCODE -ne 0) { throw "$Name failed (exit $LASTEXITCODE)" }
}
Check 'Flutter dependencies' @('pub','get')
Check 'Flutter analyzer' @('analyze')
Check 'Section designer / calendar / navigation widget tests' @('test','test/v400_premium_navigation_calendar_test.dart')
Check 'Existing section preference tests' @('test','test/section_view_preferences_v387_test.dart')
Check 'Calendar logic tests' @('test','test/academic_calendar_test.dart')
Check 'Navigation regression tests' @('test','test/home_navigation_v395_test.dart')
Check 'Full test suite' @('test')
Check 'Release web build' @('build','web','--release')
Write-Host 'Analyzer, targeted tests, full tests and Web release build completed.' -ForegroundColor Green
