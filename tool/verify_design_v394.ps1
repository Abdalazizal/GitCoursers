# Read-only validation and build outputs; does not erase user data.
# Run from the project root in PowerShell with Flutter installed:
#   powershell -ExecutionPolicy Bypass -File .\tool\verify_design_v394.ps1
param([switch]$BuildWeb)
$ErrorActionPreference = 'Stop'
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter SDK was not found in PATH. Install Flutter before testing.'
}
function RunFlutter([string]$Name, [string[]]$Arguments) {
    Write-Host "`n=== $Name ===" -ForegroundColor Cyan
    & flutter @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Name failed with exit code $LASTEXITCODE"
    }
}
RunFlutter 'Dependencies' @('pub','get')
RunFlutter 'Dart analyzer' @('analyze')
RunFlutter 'Responsive design widget tests' @('test','test/v394_responsive_ui_test.dart')
RunFlutter 'Full Flutter test suite' @('test')
if ($BuildWeb) {
    RunFlutter 'Web release build' @('build','web','--release')
}
Write-Host 'Code checks passed. Visual/device acceptance still requires screenshots.' -ForegroundColor Green
