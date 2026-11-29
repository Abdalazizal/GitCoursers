# Run from inside the extracted Smart Horizons V3.99 project on Windows.
# Does not delete any Hive or browser data.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
function Verify($title,[string[]]$arguments) {
    Write-Host "`n=== $title ===" -ForegroundColor Cyan
    & flutter @arguments
    if ($LASTEXITCODE -ne 0) { throw "$title failed: Flutter exit code $LASTEXITCODE" }
}
Verify 'Dependencies' @('pub','get')
Verify 'Flutter analyzer' @('analyze')
Verify 'New dashboard tests' @('test','test/student_dashboard_v399_test.dart')
Verify 'Historical dashboard tests' @('test','test/learner_dashboard_initial_render_v395_test.dart','test/learner_dashboard_live_update_test.dart')
Verify 'All project tests' @('test')
Verify 'Web build' @('build','web','--release')
Write-Host 'Static, widget and web build checks completed. Device screenshots still require visual inspection.' -ForegroundColor Green
