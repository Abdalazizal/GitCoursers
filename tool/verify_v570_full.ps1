# Full local validation on a Windows machine with Flutter and Android SDK.
# Stops on the first failure. No test or build is marked successful beforehand.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter SDK is not installed or not in PATH.'
}
$steps = @(
    @('pub', 'get'),
    @('analyze'),
    @('test', 'test/v570_studio_device_order_requirements_test.dart'),
    @('test'),
    @('build', 'web'),
    @('build', 'apk', '--debug')
)
foreach ($args in $steps) {
    Write-Host ("RUN flutter " + ($args -join ' ')) -ForegroundColor Cyan
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "Flutter step failed with exit $LASTEXITCODE" }
}
Write-Host 'V5.70 FULL LOCAL VALIDATION PASSED - verify real device UI separately.' -ForegroundColor Green
