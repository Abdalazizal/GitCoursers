# Verification from the extracted project root on Windows. No clearing storage.
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..'))
$commands = @(
  @('pub', 'get'),
  @('analyze', '--no-fatal-infos'),
  @('test', 'test/v397_visual_navigation_regression_test.dart'),
  @('test', 'test/v397_lab_short_window_test.dart'),
  @('test', 'test/v397_theme_persistence_test.dart'),
  @('test'),
  @('build', 'web', '--release')
)
flutter --version
if ($LASTEXITCODE -ne 0) { throw 'Flutter SDK unavailable' }
foreach ($arguments in $commands) {
  Write-Host "Flutter: $($arguments -join ' ')" -ForegroundColor Cyan
  & flutter @arguments
  if ($LASTEXITCODE -ne 0) { throw "Flutter check failed: $($arguments -join ' ')" }
}
Write-Host 'Build checks completed. Device screenshots and performance profiling still required.' -ForegroundColor Green
